using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using ShimSkiaSharp;
using ShimSkiaSharp.Editing;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia
{
    internal static partial class SvgFontTextRenderer
    {

        private sealed class SvgFontRegistry
        {
            private readonly Dictionary<string, List<SvgFontEntry>> _entriesByFamily = new(StringComparer.OrdinalIgnoreCase);
            private readonly Dictionary<SvgGlyph, SvgGlyphEntry> _entriesByGlyph = new();
            private int _nextOrder;

            private SvgFontRegistry()
            {
            }

            public bool HasEntries => _entriesByFamily.Count > 0;

            public bool TryGetEntries(string family, out IReadOnlyList<SvgFontEntry> entries)
            {
                if (_entriesByFamily.TryGetValue(family, out var list))
                {
                    entries = list;
                    return true;
                }

                entries = Array.Empty<SvgFontEntry>();
                return false;
            }

            public bool TryResolveGlyph(SvgGlyph glyph, out SvgGlyphEntry entry)
                => _entriesByGlyph.TryGetValue(glyph, out entry);

            public bool TryResolveGlyphName(SvgFontRequest request, string glyphName, out SvgGlyphEntry entry)
            {
                foreach (var family in request.Families)
                {
                    if (!_entriesByFamily.TryGetValue(family, out var familyEntries))
                    {
                        continue;
                    }

                    for (var i = 0; i < familyEntries.Count; i++)
                    {
                        var fontEntry = familyEntries[i];
                        if (!fontEntry.IsVariantCompatible(request) ||
                            !fontEntry.IsStyleCompatible(request))
                        {
                            continue;
                        }

                        if (fontEntry.TryResolveGlyphName(glyphName, out var glyph))
                        {
                            entry = new SvgGlyphEntry(fontEntry, glyph);
                            return true;
                        }
                    }
                }

                entry = default;
                return false;
            }

            public static SvgFontRegistry Create(SvgDocument document)
            {
                var registry = new SvgFontRegistry();
                registry.AddEmbeddedFonts(document);
                registry.AddExternalFontFaces(document);
                registry.AddCssFontFaces(document);
                return registry;
            }

            private void AddEmbeddedFonts(SvgDocument document)
            {
                foreach (var font in document.Descendants().OfType<SvgFont>())
                {
                    var metricsFace = font.Children.OfType<SvgFontFace>().FirstOrDefault();
                    if (metricsFace is null)
                    {
                        continue;
                    }

                    if (!TryReadAttribute(metricsFace, "font-family", out var family) || string.IsNullOrWhiteSpace(family))
                    {
                        continue;
                    }

                    var descriptor = SvgFontDescriptor.FromSvgFontFace(metricsFace, family, uri: null);
                    AddEntry(new SvgFontEntry(_nextOrder++, font, metricsFace, descriptor));
                }
            }

            private void AddExternalFontFaces(SvgDocument document)
            {
                foreach (var fontFace in document.Descendants().OfType<SvgFontFace>())
                {
                    if (fontFace.Parent is SvgFont)
                    {
                        continue;
                    }

                    var uri = fontFace.Descendants().OfType<SvgFontFaceUri>().FirstOrDefault()?.ReferencedElement;
                    if (uri is null)
                    {
                        continue;
                    }

                    var font = document.GetElementById<SvgFont>(uri);
                    var metricsFace = font?.Children.OfType<SvgFontFace>().FirstOrDefault();
                    if (font is null || metricsFace is null)
                    {
                        continue;
                    }

                    var family = TryReadAttribute(fontFace, "font-family", out var declaredFamily) && !string.IsNullOrWhiteSpace(declaredFamily)
                        ? declaredFamily
                        : TryReadAttribute(metricsFace, "font-family", out var actualFamily) ? actualFamily : null;
                    if (string.IsNullOrWhiteSpace(family))
                    {
                        continue;
                    }

                    var descriptor = SvgFontDescriptor.FromSvgFontFace(fontFace, family!, uri);
                    AddEntry(new SvgFontEntry(_nextOrder++, font, metricsFace, descriptor));
                }
            }

            private void AddCssFontFaces(SvgDocument document)
            {
                foreach (var unknown in document.Descendants().OfType<SvgUnknownElement>())
                {
                    if (string.IsNullOrWhiteSpace(unknown.Content) ||
                        unknown.Content.IndexOf("@font-face", StringComparison.OrdinalIgnoreCase) < 0)
                    {
                        continue;
                    }

                    foreach (var cssFace in ParseCssFontFaces(unknown.Content))
                    {
                        if (!CanResolveSvgFontReference(cssFace.SourceUri))
                        {
                            continue;
                        }

                        var font = document.GetElementById<SvgFont>(cssFace.SourceUri);
                        var metricsFace = font?.Children.OfType<SvgFontFace>().FirstOrDefault();
                        if (font is null || metricsFace is null)
                        {
                            continue;
                        }

                        AddEntry(new SvgFontEntry(_nextOrder++, font, metricsFace, cssFace));
                    }
                }
            }

            private static bool CanResolveSvgFontReference(Uri? sourceUri)
            {
                if (sourceUri is null)
                {
                    return false;
                }

                if (sourceUri.IsAbsoluteUri)
                {
                    return !string.IsNullOrWhiteSpace(sourceUri.Fragment);
                }

                return sourceUri.OriginalString.IndexOf('#') >= 0;
            }

            private void AddEntry(SvgFontEntry entry)
            {
                if (!_entriesByFamily.TryGetValue(entry.Descriptor.Family, out var list))
                {
                    list = new List<SvgFontEntry>();
                    _entriesByFamily[entry.Descriptor.Family] = list;
                }

                list.Add(entry);

                foreach (var glyph in entry.Glyphs)
                {
                    if (glyph.SourceGlyph is not null && !_entriesByGlyph.ContainsKey(glyph.SourceGlyph))
                    {
                        _entriesByGlyph[glyph.SourceGlyph] = new SvgGlyphEntry(entry, glyph);
                    }
                }
            }

            private static IEnumerable<SvgFontDescriptor> ParseCssFontFaces(string css)
            {
                foreach (Match blockMatch in s_fontFaceBlockRegex.Matches(css))
                {
                    var body = blockMatch.Groups["body"].Value;
                    var values = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
                    foreach (Match declarationMatch in s_fontFaceDeclarationRegex.Matches(body))
                    {
                        values[declarationMatch.Groups["name"].Value.Trim()] = declarationMatch.Groups["value"].Value.Trim();
                    }

                    if (!values.TryGetValue("font-family", out var family) || string.IsNullOrWhiteSpace(family) ||
                        !values.TryGetValue("src", out var src))
                    {
                        continue;
                    }

                    var urlMatch = s_cssUrlRegex.Match(src);
                    if (!urlMatch.Success)
                    {
                        continue;
                    }

                    family = family.Trim().Trim('"', '\'');
                    var uriValue = urlMatch.Groups["url"].Value.Trim().Trim('"', '\'');
                    if (!Uri.TryCreate(uriValue, UriKind.RelativeOrAbsolute, out var sourceUri) || string.IsNullOrWhiteSpace(family))
                    {
                        continue;
                    }

                    yield return SvgFontDescriptor.FromCssFontFace(
                        family,
                        sourceUri,
                        values.TryGetValue("font-style", out var style) ? style : null,
                        values.TryGetValue("font-variant", out var variant) ? variant : null,
                        values.TryGetValue("font-weight", out var weight) ? weight : null,
                        values.TryGetValue("unicode-range", out var unicodeRange) ? unicodeRange : null);
                }
            }

            private static readonly Regex s_fontFaceBlockRegex = new(@"@font-face\s*\{(?<body>.*?)\}", RegexOptions.Compiled | RegexOptions.IgnoreCase | RegexOptions.Singleline);
            private static readonly Regex s_fontFaceDeclarationRegex = new(@"(?<name>[a-zA-Z-]+)\s*:\s*(?<value>[^;]+)", RegexOptions.Compiled | RegexOptions.IgnoreCase);
            private static readonly Regex s_cssUrlRegex = new(@"url\((?<url>[^\)]+)\)", RegexOptions.Compiled | RegexOptions.IgnoreCase);
        }
    }
}
