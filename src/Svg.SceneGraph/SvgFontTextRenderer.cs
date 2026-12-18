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
    /// <summary>
    /// Provides repo-owned SVG font rendering on top of the parsed Svg.Custom model so Skia text can
    /// consume embedded/external SVG glyph outlines without modifying the upstream externals/SVG sources.
    /// </summary>
    internal static partial class SvgFontTextRenderer
    {
        private const string EmptyAltGlyphLookupText = "\uFFFC";

        private static readonly ConditionalWeakTable<SvgDocument, SvgFontRegistry> s_registryCache = new();

        internal static bool TryGetLayout(
            SvgTextBase svgTextBase,
            string text,
            SKPaint paint,
            out SvgFontLayout? layout)
            => TryGetLayout(svgTextBase, text, paint, assetLoader: null, out layout);

        internal static bool TryGetLayout(
            SvgTextBase svgTextBase,
            string text,
            SKPaint paint,
            ISvgAssetLoader? assetLoader,
            out SvgFontLayout? layout)
            => TryGetLayout(svgTextBase, text, paint, assetLoader, includeGlyphTexts: false, out layout);

        internal static bool TryGetLayout(
            SvgTextBase svgTextBase,
            string text,
            SKPaint paint,
            ISvgAssetLoader? assetLoader,
            bool includeGlyphTexts,
            out SvgFontLayout? layout)
        {
            layout = null;

            if (assetLoader is { EnableSvgFonts: false })
            {
                return false;
            }

            var isAltGlyph = svgTextBase is SvgAltGlyph;
            var isEmptyAltGlyph = isAltGlyph && string.IsNullOrEmpty(text);
            if (paint.TextSize <= 0f ||
                (string.IsNullOrEmpty(text) && !isEmptyAltGlyph))
            {
                return false;
            }

            var document = svgTextBase.OwnerDocument;
            if (document is null || string.IsNullOrWhiteSpace(svgTextBase.FontFamily))
            {
                return false;
            }

            var registry = s_registryCache.GetValue(document, static doc => SvgFontRegistry.Create(doc));
            if (!registry.HasEntries)
            {
                return false;
            }

            var request = SvgFontRequest.Create(
                svgTextBase,
                isEmptyAltGlyph ? EmptyAltGlyphLookupText : text,
                paint.TextSize);
            if (TryCreateAltGlyphLayout(registry, request, paint, assetLoader, includeGlyphTexts, out layout))
            {
                return true;
            }

            if (isEmptyAltGlyph)
            {
                return false;
            }

            foreach (var family in request.Families)
            {
                if (!registry.TryGetEntries(family, out var familyEntries))
                {
                    continue;
                }

                if (familyEntries.Count == 1)
                {
                    var entry = familyEntries[0];
                    if (IsCompatibleLayoutCandidate(entry, request) &&
                        entry.TryCreateLayout(request, paint, assetLoader, includeGlyphTexts, out layout) &&
                        layout is not null)
                    {
                        return true;
                    }

                    continue;
                }

                var compatibleEntries = new List<SvgFontEntry>(familyEntries.Count);
                for (var i = 0; i < familyEntries.Count; i++)
                {
                    var entry = familyEntries[i];
                    if (IsCompatibleLayoutCandidate(entry, request))
                    {
                        compatibleEntries.Add(entry);
                    }
                }

                compatibleEntries.Sort((left, right) => CompareCompatibleLayoutCandidates(left, right, request));
                for (var i = 0; i < compatibleEntries.Count; i++)
                {
                    if (compatibleEntries[i].TryCreateLayout(request, paint, assetLoader, includeGlyphTexts, out layout) && layout is not null)
                    {
                        return true;
                    }
                }
            }

            return false;
        }

        internal static bool HasFontEntries(SvgTextBase svgTextBase, ISvgAssetLoader? assetLoader)
        {
            if (assetLoader is { EnableSvgFonts: false })
            {
                return false;
            }

            var document = svgTextBase.OwnerDocument;
            if (document is null || string.IsNullOrWhiteSpace(svgTextBase.FontFamily))
            {
                return false;
            }

            return s_registryCache.GetValue(document, static doc => SvgFontRegistry.Create(doc)).HasEntries;
        }

        private static bool IsCompatibleLayoutCandidate(SvgFontEntry entry, SvgFontRequest request)
        {
            return entry.IsVariantCompatible(request) &&
                   entry.IsStyleCompatible(request) &&
                   entry.SupportsAnyText(request.Text);
        }

        private static int CompareCompatibleLayoutCandidates(SvgFontEntry left, SvgFontEntry right, SvgFontRequest request)
        {
            var styleDistance = left.GetStyleDistance(request).CompareTo(right.GetStyleDistance(request));
            if (styleDistance != 0)
            {
                return styleDistance;
            }

            var weightDistance = left.GetWeightDistance(request).CompareTo(right.GetWeightDistance(request));
            return weightDistance != 0
                ? weightDistance
                : left.Order.CompareTo(right.Order);
        }

        private static bool TryCreateAltGlyphLayout(
            SvgFontRegistry registry,
            SvgFontRequest request,
            SKPaint paint,
            ISvgAssetLoader? assetLoader,
            bool includeGlyphTexts,
            out SvgFontLayout? layout)
        {
            layout = null;
            if (request.StyleSource is not SvgAltGlyph altGlyph)
            {
                return false;
            }

            if (!TryResolveAltGlyphEntries(registry, request, altGlyph, out var glyphEntries) ||
                glyphEntries.Count == 0)
            {
                return false;
            }

            var entry = glyphEntries[0].Entry;
            var glyphs = new SvgGlyphDefinition[glyphEntries.Count];
            for (var i = 0; i < glyphEntries.Count; i++)
            {
                if (!ReferenceEquals(glyphEntries[i].Entry, entry))
                {
                    return false;
                }

                glyphs[i] = glyphEntries[i].Glyph;
            }

            layout = entry.CreateAltGlyphLayout(request, glyphs, paint, assetLoader, includeGlyphTexts);
            return layout.GlyphPlacements.Count > 0;
        }

        private static bool TryResolveAltGlyphEntries(
            SvgFontRegistry registry,
            SvgFontRequest request,
            SvgAltGlyph altGlyph,
            out IReadOnlyList<SvgGlyphEntry> glyphEntries)
        {
            var visited = new HashSet<SvgElement>();
            if (TryResolveReferencedAltGlyphTarget(registry, request, altGlyph, altGlyph.ReferencedElement, visited, out glyphEntries))
            {
                return true;
            }

            if (!string.IsNullOrWhiteSpace(altGlyph.GlyphRef) &&
                registry.TryResolveGlyphName(request, altGlyph.GlyphRef, out var glyphEntry))
            {
                glyphEntries = new[] { glyphEntry };
                return true;
            }

            glyphEntries = Array.Empty<SvgGlyphEntry>();
            return false;
        }

        private static bool TryResolveReferencedAltGlyphTarget(
            SvgFontRegistry registry,
            SvgFontRequest request,
            SvgElement owner,
            Uri? reference,
            ISet<SvgElement> visited,
            out IReadOnlyList<SvgGlyphEntry> glyphEntries)
        {
            glyphEntries = Array.Empty<SvgGlyphEntry>();
            var uri = SvgService.GetEffectiveReferenceUri(owner, reference);
            if (uri is null)
            {
                return false;
            }

            var referencedElement = SvgService.GetReference<SvgElement>(owner, uri);
            if (referencedElement is null || !visited.Add(referencedElement))
            {
                return false;
            }

            // SVG 1.1 10.14 / 5.3.1 (linking.processingIRI#3): altGlyph must reference an altGlyphDef
            // or a glyph. Any other target is an invalid reference, so the altGlyph's own text is
            // rendered instead.
            if (owner is SvgAltGlyph && referencedElement is not (SvgGlyph or SvgAltGlyphDef))
            {
                return false;
            }

            try
            {
                return referencedElement switch
                {
                    SvgGlyph glyph when registry.TryResolveGlyph(glyph, out var glyphEntry) => ReturnSingle(glyphEntry, out glyphEntries),
                    SvgGlyphRef glyphRef => TryResolveGlyphRef(registry, request, glyphRef, visited, out var glyphRefEntry) && ReturnSingle(glyphRefEntry, out glyphEntries),
                    SvgAltGlyphDef altGlyphDef => TryResolveAltGlyphDef(registry, request, altGlyphDef, visited, out glyphEntries),
                    SvgAltGlyphItem altGlyphItem => TryResolveGlyphRefSequence(registry, request, altGlyphItem.Children.OfType<SvgGlyphRef>(), visited, out glyphEntries),
                    _ => false
                };
            }
            finally
            {
                _ = visited.Remove(referencedElement);
            }
        }

        private static bool ReturnSingle(SvgGlyphEntry glyphEntry, out IReadOnlyList<SvgGlyphEntry> glyphEntries)
        {
            glyphEntries = new[] { glyphEntry };
            return true;
        }

        private static bool TryResolveAltGlyphDef(
            SvgFontRegistry registry,
            SvgFontRequest request,
            SvgAltGlyphDef altGlyphDef,
            ISet<SvgElement> visited,
            out IReadOnlyList<SvgGlyphEntry> glyphEntries)
        {
            var directGlyphRefs = altGlyphDef.Children.OfType<SvgGlyphRef>().ToArray();
            if (directGlyphRefs.Length > 0 &&
                TryResolveGlyphRefSequence(registry, request, directGlyphRefs, visited, out glyphEntries))
            {
                return true;
            }

            foreach (var item in altGlyphDef.Children.OfType<SvgAltGlyphItem>())
            {
                if (TryResolveGlyphRefSequence(registry, request, item.Children.OfType<SvgGlyphRef>(), visited, out glyphEntries))
                {
                    return true;
                }
            }

            glyphEntries = Array.Empty<SvgGlyphEntry>();
            return false;
        }

        private static bool TryResolveGlyphRefSequence(
            SvgFontRegistry registry,
            SvgFontRequest request,
            IEnumerable<SvgGlyphRef> glyphRefs,
            ISet<SvgElement> visited,
            out IReadOnlyList<SvgGlyphEntry> glyphEntries)
        {
            var resolved = new List<SvgGlyphEntry>();
            foreach (var glyphRef in glyphRefs)
            {
                if (!TryResolveGlyphRef(registry, request, glyphRef, visited, out var glyphEntry))
                {
                    glyphEntries = Array.Empty<SvgGlyphEntry>();
                    return false;
                }

                resolved.Add(glyphEntry);
            }

            glyphEntries = resolved;
            return resolved.Count > 0;
        }

        private static bool TryResolveGlyphRef(
            SvgFontRegistry registry,
            SvgFontRequest request,
            SvgGlyphRef glyphRef,
            ISet<SvgElement> visited,
            out SvgGlyphEntry glyphEntry)
        {
            if (TryResolveReferencedAltGlyphTarget(registry, request, glyphRef, glyphRef.ReferencedElement, visited, out var referencedEntries) &&
                referencedEntries.Count == 1)
            {
                glyphEntry = referencedEntries[0];
                return true;
            }

            if (!string.IsNullOrWhiteSpace(glyphRef.GlyphRef) &&
                registry.TryResolveGlyphName(request, glyphRef.GlyphRef, out glyphEntry))
            {
                return true;
            }

            glyphEntry = default;
            return false;
        }

        private enum SvgTextDirection
        {
            LeftToRight,
            RightToLeft
        }

        internal enum SvgArabicForm
        {
            None,
            Isolated,
            Initial,
            Medial,
            Terminal
        }

        private enum ArabicJoiningType
        {
            NonJoining,
            RightJoining,
            DualJoining,
            JoinCausing,
            Transparent
        }

        private readonly record struct SvgFontRequest(
            SvgTextBase StyleSource,
            string Text,
            float TextSize,
            string[] Families,
            string? Language,
            SvgFontStyle Style,
            SvgFontVariant Variant,
            int Weight,
            SvgTextDirection Direction)
        {
            public static SvgFontRequest Create(SvgTextBase svgTextBase, string text, float textSize)
            {
                return new SvgFontRequest(
                    svgTextBase,
                    text,
                    textSize,
                    SplitFamilies(svgTextBase.FontFamily),
                    GetLanguage(svgTextBase),
                    NormalizeFontStyle(svgTextBase.FontStyle),
                    NormalizeFontVariant(svgTextBase.FontVariant),
                    NormalizeFontWeight(svgTextBase),
                    GetDirection(svgTextBase));
            }

            private static string[] SplitFamilies(string? fontFamily)
            {
                return (fontFamily ?? string.Empty)
                    .Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries)
                    .Select(value => value.Trim().Trim('"', '\''))
                    .Where(value => !string.IsNullOrWhiteSpace(value))
                    .ToArray();
            }

            private static string? GetLanguage(SvgTextBase svgTextBase)
            {
                for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
                {
                    if (TryGetLanguage(current, out var language))
                    {
                        return NormalizeLanguageTag(language);
                    }
                }

                return null;
            }

            private static bool TryGetLanguage(SvgElement element, out string language)
            {
                if (element.TryGetAttribute("xml:lang", out language) && !string.IsNullOrWhiteSpace(language) ||
                    element.TryGetAttribute("lang", out language) && !string.IsNullOrWhiteSpace(language))
                {
                    return true;
                }

                if (element.CustomAttributes.TryGetValue(
                        "http://www.w3.org/XML/1998/namespace:lang",
                        out var namespacedLanguage) &&
                    !string.IsNullOrWhiteSpace(namespacedLanguage))
                {
                    language = namespacedLanguage ?? string.Empty;
                    return true;
                }

                foreach (var attribute in element.CustomAttributes)
                {
                    if (attribute.Key.EndsWith(":lang", StringComparison.Ordinal) &&
                        !string.IsNullOrWhiteSpace(attribute.Value))
                    {
                        language = attribute.Value;
                        return true;
                    }
                }

                language = string.Empty;
                return false;
            }

            private static string NormalizeLanguageTag(string value)
            {
                return value.Trim().Replace('_', '-');
            }

            private static SvgTextDirection GetDirection(SvgTextBase svgTextBase)
            {
                if (svgTextBase.TryGetAttribute("direction", out var direction) &&
                    direction.Equals("rtl", StringComparison.OrdinalIgnoreCase))
                {
                    return SvgTextDirection.RightToLeft;
                }

                return SvgTextDirection.LeftToRight;
            }

            private static SvgFontStyle NormalizeFontStyle(SvgFontStyle style)
            {
                return style switch
                {
                    SvgFontStyle.Italic => SvgFontStyle.Italic,
                    SvgFontStyle.Oblique => SvgFontStyle.Oblique,
                    _ => SvgFontStyle.Normal
                };
            }

            private static SvgFontVariant NormalizeFontVariant(SvgFontVariant variant)
            {
                return variant == SvgFontVariant.SmallCaps
                    ? SvgFontVariant.SmallCaps
                    : SvgFontVariant.Normal;
            }

            private static int NormalizeFontWeight(SvgTextBase svgTextBase)
            {
                var weight = PaintingService.ResolveFontWeight(svgTextBase, svgTextBase.FontWeight);
                if (weight.HasFlag(SvgFontWeight.W900))
                {
                    return 900;
                }
                if (weight.HasFlag(SvgFontWeight.W800))
                {
                    return 800;
                }
                if (weight.HasFlag(SvgFontWeight.W700) || weight == SvgFontWeight.Bold)
                {
                    return 700;
                }
                if (weight.HasFlag(SvgFontWeight.W600))
                {
                    return 600;
                }
                if (weight.HasFlag(SvgFontWeight.W500))
                {
                    return 500;
                }
                if (weight.HasFlag(SvgFontWeight.W400) || weight == SvgFontWeight.Normal)
                {
                    return 400;
                }
                if (weight.HasFlag(SvgFontWeight.W300))
                {
                    return 300;
                }
                if (weight.HasFlag(SvgFontWeight.W200))
                {
                    return 200;
                }
                if (weight.HasFlag(SvgFontWeight.W100))
                {
                    return 100;
                }

                return 400;
            }
        }

        internal sealed class SvgFontLayout
        {
            private readonly IReadOnlyList<SvgGlyphPlacementResult> _glyphs;
            private readonly IReadOnlyList<string>? _glyphTexts;
            private readonly SKRect _relativeBounds;

            internal SvgFontLayout(
                IReadOnlyList<SvgGlyphPlacementResult> glyphs,
                float advance,
                SKRect relativeBounds,
                IReadOnlyList<string>? glyphTexts = null)
            {
                _glyphs = glyphs;
                _glyphTexts = glyphTexts;
                Advance = advance;
                _relativeBounds = relativeBounds;
            }

            public float Advance { get; }

            public IReadOnlyList<SvgGlyphPlacementResult> GlyphPlacements => _glyphs;

            public IReadOnlyList<string>? GlyphTexts => _glyphTexts;

            public SKRect GetBounds(float startX, float baselineY)
            {
                if (_relativeBounds.IsEmpty)
                {
                    return SKRect.Empty;
                }

                return new SKRect(
                    _relativeBounds.Left + startX,
                    _relativeBounds.Top + baselineY,
                    _relativeBounds.Right + startX,
                    _relativeBounds.Bottom + baselineY);
            }

            public void AppendPath(SKPath targetPath, float startX, float baselineY)
            {
                for (var i = 0; i < _glyphs.Count; i++)
                {
                    var glyph = _glyphs[i];
                    if (glyph.RelativePath is null || glyph.RelativePath.IsEmpty)
                    {
                        continue;
                    }

                    var translated = glyph.RelativePath.DeepClone();
                    translated.Transform(SKMatrix.CreateTranslation(startX, baselineY));
                    SvgFontTextRenderer.AppendPathCommands(targetPath, translated);
                }
            }

            public void Draw(SKCanvas canvas, SKPaint paint, float startX, float baselineY)
            {
                var path = new SKPath();
                AppendPath(path, startX, baselineY);
                if (!path.IsEmpty)
                {
                    canvas.DrawPath(path, paint);
                }
            }

        }

        internal sealed record SvgGlyphPlacementResult(SvgGlyphDefinition? Glyph, float RelativeX, float Advance, SKPath? RelativePath, SKRect RelativeBounds);
    }
}
