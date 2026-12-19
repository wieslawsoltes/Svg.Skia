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

        private sealed class SvgFontEntry
        {
            private readonly IReadOnlyList<SvgGlyphDefinition> _glyphs;
            private readonly Dictionary<char, List<SvgGlyphDefinition>> _glyphsByFirstChar;
            private readonly IReadOnlyList<SvgKernRule> _kernRules;

            public SvgFontEntry(int order, SvgFont font, SvgFontFace metricsFace, SvgFontDescriptor descriptor)
            {
                Order = order;
                Font = font;
                MetricsFace = metricsFace;
                Descriptor = descriptor;
                _glyphs = CreateGlyphs(font);
                _glyphsByFirstChar = CreateGlyphLookup(_glyphs);
                _kernRules = font.Descendants().OfType<SvgKern>().Select(rule => SvgKernRule.Create(rule)).Where(rule => rule is not null).Cast<SvgKernRule>().ToList();
                MissingGlyph = font.Children.OfType<SvgMissingGlyph>().FirstOrDefault() is { } missingGlyph
                    ? SvgGlyphDefinition.Create(missingGlyph, font.HorizOriginX)
                    : null;
                UnitsPerEm = metricsFace.UnitsPerEm > 0f ? metricsFace.UnitsPerEm : 1000f;
                Ascent = metricsFace.Ascent;
                Descent = Math.Abs(metricsFace.Descent);
                Alphabetic = metricsFace.Alphabetic;
            }

            public int Order { get; }
            public SvgFont Font { get; }
            public SvgFontFace MetricsFace { get; }
            public SvgFontDescriptor Descriptor { get; }
            public SvgGlyphDefinition? MissingGlyph { get; }
            public IReadOnlyList<SvgGlyphDefinition> Glyphs => _glyphs;
            public float UnitsPerEm { get; }
            public float Ascent { get; }
            public float Descent { get; }
            public float Alphabetic { get; }

            public bool SupportsText(string text)
            {
                return Descriptor.UnicodeRange is null || Descriptor.UnicodeRange.Supports(text);
            }

            public bool SupportsAnyText(string text)
            {
                return Descriptor.UnicodeRange is null || Descriptor.UnicodeRange.SupportsAny(text);
            }

            public bool TryResolveGlyphName(string glyphName, out SvgGlyphDefinition glyph)
            {
                for (var i = 0; i < _glyphs.Count; i++)
                {
                    var candidate = _glyphs[i];
                    if (candidate.MatchesGlyphName(glyphName))
                    {
                        glyph = candidate;
                        return true;
                    }
                }

                glyph = null!;
                return false;
            }

            public bool IsVariantCompatible(SvgFontRequest request)
            {
                return Descriptor.Variant == request.Variant;
            }

            public bool IsStyleCompatible(SvgFontRequest request)
            {
                return request.Style switch
                {
                    SvgFontStyle.Normal => Descriptor.Style == SvgFontStyle.Normal,
                    SvgFontStyle.Italic => Descriptor.Style == SvgFontStyle.Italic || Descriptor.Style == SvgFontStyle.Oblique,
                    SvgFontStyle.Oblique => Descriptor.Style == SvgFontStyle.Oblique,
                    _ => Descriptor.Style == SvgFontStyle.Normal
                };
            }

            public int GetStyleDistance(SvgFontRequest request)
            {
                if (Descriptor.Style == request.Style)
                {
                    return 0;
                }

                return request.Style switch
                {
                    SvgFontStyle.Italic when Descriptor.Style == SvgFontStyle.Oblique => 1,
                    _ => 10
                };
            }

            public int GetWeightDistance(SvgFontRequest request)
            {
                return Math.Abs(Descriptor.Weight - request.Weight);
            }

            public bool TryCreateLayout(
                SvgFontRequest request,
                SKPaint paint,
                ISvgAssetLoader? assetLoader,
                bool includeGlyphTexts,
                out SvgFontLayout? layout)
            {
                layout = null;

                var codepoints = CodepointInfo.Parse(request.Text);
                if (codepoints.Count == 0)
                {
                    return false;
                }

                var logicalItems = new List<SvgResolvedItem>(codepoints.Count);
                var hasSvgGlyph = false;
                for (var codepointIndex = 0; codepointIndex < codepoints.Count;)
                {
                    var start = codepoints[codepointIndex];
                    if (!SupportsCodepoint(start))
                    {
                        logicalItems.Add(new SvgFallbackTextItem(start.GetText(request.Text)));
                        codepointIndex++;
                        continue;
                    }

                    if (!TryResolveGlyph(request.Text, codepoints, codepointIndex, request.Language, out var glyph, out var consumedCodepoints, out var requiresFontFallback))
                    {
                        var fallbackText = start.GetText(request.Text);
                        if (requiresFontFallback ||
                            MissingGlyph is null ||
                            HasUsableFallbackText(fallbackText, paint, assetLoader))
                        {
                            logicalItems.Add(new SvgFallbackTextItem(fallbackText));
                            codepointIndex++;
                            continue;
                        }

                        glyph = MissingGlyph;
                        consumedCodepoints = 1;
                    }

                    var endCharIndex = codepointIndex + consumedCodepoints < codepoints.Count
                        ? codepoints[codepointIndex + consumedCodepoints].CharIndex
                        : request.Text.Length;
                    var consumedText = CreateResolvedGlyphText(request.Text, start.CharIndex, endCharIndex, glyph);
                    logicalItems.Add(new SvgResolvedGlyphItem(glyph, consumedText, consumedText));
                    hasSvgGlyph = true;
                    codepointIndex += consumedCodepoints;
                }

                if (!hasSvgGlyph)
                {
                    return false;
                }

                var visualItems = request.Direction == SvgTextDirection.RightToLeft
                    ? logicalItems.AsEnumerable().Reverse().ToList()
                    : logicalItems;
                layout = CreateLayout(visualItems, request, paint, assetLoader, includeGlyphTexts);
                return true;
            }

            public SvgFontLayout CreateAltGlyphLayout(
                SvgFontRequest request,
                IReadOnlyList<SvgGlyphDefinition> glyphs,
                SKPaint paint,
                ISvgAssetLoader? assetLoader,
                bool includeGlyphTexts)
            {
                var logicalItems = new List<SvgResolvedItem>(glyphs.Count);
                IReadOnlyList<SvgGlyphDefinition> orderedGlyphs = request.Direction == SvgTextDirection.RightToLeft
                    ? glyphs.Reverse().ToArray()
                    : glyphs;
                var logicalText = request.Text == EmptyAltGlyphLookupText
                    ? string.Empty
                    : request.Text;
                var baselineText = string.IsNullOrEmpty(logicalText)
                    ? CreateAltGlyphBaselineText(orderedGlyphs)
                    : logicalText;
                for (var i = 0; i < orderedGlyphs.Count; i++)
                {
                    logicalItems.Add(new SvgResolvedGlyphItem(
                        orderedGlyphs[i],
                        i == 0 ? logicalText : string.Empty,
                        baselineText));
                }

                return CreateLayout(logicalItems, request, paint, assetLoader, includeGlyphTexts);
            }

            private static string CreateAltGlyphBaselineText(IReadOnlyList<SvgGlyphDefinition> glyphs)
            {
                for (var i = 0; i < glyphs.Count; i++)
                {
                    if (!string.IsNullOrEmpty(glyphs[i].Unicode))
                    {
                        return glyphs[i].Unicode!;
                    }
                }

                for (var i = 0; i < glyphs.Count; i++)
                {
                    if (!string.IsNullOrEmpty(glyphs[i].GlyphName))
                    {
                        return glyphs[i].GlyphName!;
                    }
                }

                return string.Empty;
            }

            private static bool HasUsableFallbackText(string text, SKPaint paint, ISvgAssetLoader? assetLoader)
            {
                if (assetLoader is null || string.IsNullOrEmpty(text))
                {
                    return false;
                }

                var spans = assetLoader.FindTypefaces(text, paint);
                if (spans.Count == 0)
                {
                    return false;
                }

                for (var i = 0; i < spans.Count; i++)
                {
                    if (string.IsNullOrEmpty(spans[i].Text))
                    {
                        continue;
                    }

                    if (spans[i].Typeface is not null && spans[i].Advance > 0f)
                    {
                        return true;
                    }
                }

                return false;
            }

            private bool SupportsCodepoint(CodepointInfo codepoint)
            {
                return Descriptor.UnicodeRange is null || Descriptor.UnicodeRange.SupportsCodepoint(codepoint.Scalar);
            }

            private SvgFontLayout CreateLayout(
                IReadOnlyList<SvgResolvedItem> resolvedItems,
                SvgFontRequest request,
                SKPaint paint,
                ISvgAssetLoader? assetLoader,
                bool includeGlyphTexts)
            {
                var textSize = request.TextSize;
                var scale = textSize / UnitsPerEm;
                var ascent = Ascent * scale;
                var descent = Descent * scale;
                var placements = new List<SvgGlyphPlacementResult>(resolvedItems.Count);
                List<string>? placementTexts = includeGlyphTexts ? new List<string>(resolvedItems.Count) : null;
                var bounds = SKRect.Empty;
                var currentX = 0f;
                SvgResolvedGlyphItem? previousSvgGlyph = null;
                var previousAdvance = 0f;
                var hasPrevious = false;

                for (var i = 0; i < resolvedItems.Count; i++)
                {
                    var resolvedItem = resolvedItems[i];
                    if (hasPrevious)
                    {
                        currentX += previousAdvance;
                        if (previousSvgGlyph is not null && resolvedItem is SvgResolvedGlyphItem currentSvgGlyph)
                        {
                            currentX -= GetKerning(
                                new SvgResolvedGlyph(previousSvgGlyph.Definition, previousSvgGlyph.Text),
                                new SvgResolvedGlyph(currentSvgGlyph.Definition, currentSvgGlyph.Text)) * scale;
                        }
                    }

                    SvgGlyphDefinition? glyphDefinition = null;
                    SKPath? relativePath = null;
                    SKRect glyphBounds;
                    float advance;

                    if (resolvedItem is SvgResolvedGlyphItem svgGlyphItem)
                    {
                        glyphDefinition = svgGlyphItem.Definition;
                        var glyphOriginX = currentX;
                        advance = svgGlyphItem.Definition.HorizAdvX * scale;
                        var pathX = glyphOriginX - (svgGlyphItem.Definition.HorizOriginX * scale);
                        var transY = GetGlyphTransY(svgGlyphItem.BaselineText, request.StyleSource, textSize);
                        // SVG 1.1 §10.15: a glyph for a whitespace character is displayed only as a visible
                        // but blank space, even when the font's glyph has an outline; it keeps its advance.
                        if (svgGlyphItem.Definition.PathTemplate is { IsEmpty: false } pathTemplate &&
                            !IsWhitespaceGlyphText(svgGlyphItem.Text))
                        {
                            relativePath = pathTemplate.DeepClone();
                            var transform = new SKMatrix
                            {
                                ScaleX = scale,
                                SkewX = 0f,
                                TransX = pathX,
                                SkewY = 0f,
                                ScaleY = -scale,
                                TransY = transY,
                                Persp0 = 0f,
                                Persp1 = 0f,
                                Persp2 = 1f
                            };
                            relativePath.Transform(transform);
                        }

                        glyphBounds = relativePath is { IsEmpty: false }
                            ? relativePath.Bounds
                            : new SKRect(glyphOriginX, transY - ascent, glyphOriginX + advance, transY + descent);
                        previousSvgGlyph = svgGlyphItem;
                    }
                    else
                    {
                        if (assetLoader is null)
                        {
                            if (placements.Count > 0)
                            {
                                var lastPlacement = placements[placements.Count - 1];
                                return new SvgFontLayout(placements, lastPlacement.RelativeX + lastPlacement.Advance, bounds, placementTexts);
                            }

                            return new SvgFontLayout(placements, 0f, bounds, placementTexts);
                        }

                        var fallbackPlacement = CreateFallbackPlacement(resolvedItem.Text, currentX, paint, assetLoader);
                        relativePath = fallbackPlacement.RelativePath;
                        glyphBounds = fallbackPlacement.RelativeBounds;
                        advance = fallbackPlacement.Advance;
                        previousSvgGlyph = null;
                    }

                    bounds = bounds.IsEmpty ? glyphBounds : SKRect.Union(bounds, glyphBounds);
                    placements.Add(new SvgGlyphPlacementResult(glyphDefinition, currentX, advance, relativePath, glyphBounds));
                    placementTexts?.Add(resolvedItem.Text);
                    previousAdvance = advance;
                    hasPrevious = true;
                }

                var totalAdvance = 0f;
                if (placements.Count > 0)
                {
                    var lastPlacement = placements[placements.Count - 1];
                    totalAdvance = lastPlacement.RelativeX + lastPlacement.Advance;
                }

                return new SvgFontLayout(placements, totalAdvance, bounds, placementTexts);
            }

            internal static bool IsWhitespaceGlyphText(string? text)
            {
                if (string.IsNullOrEmpty(text))
                {
                    return false;
                }

                foreach (var c in text!)
                {
                    if (!char.IsWhiteSpace(c))
                    {
                        return false;
                    }
                }

                return true;
            }

            private static SvgGlyphPlacementResult CreateFallbackPlacement(string text, float currentX, SKPaint paint, ISvgAssetLoader assetLoader)
            {
                var relativePath = new SKPath();
                var totalAdvance = 0f;
                var localX = currentX;
                var spans = assetLoader.FindTypefaces(text, paint);
                if (spans.Count == 0)
                {
                    AppendPathCommands(relativePath, assetLoader.GetTextPath(text, paint, currentX, 0f));
                    var measuredBounds = new SKRect();
                    totalAdvance = assetLoader.MeasureText(text, paint, ref measuredBounds);
                    var fallbackBounds = relativePath.IsEmpty
                        ? new SKRect(currentX, measuredBounds.Top, currentX + totalAdvance, measuredBounds.Bottom)
                        : relativePath.Bounds;
                    return new SvgGlyphPlacementResult(null, currentX, totalAdvance, relativePath.IsEmpty ? null : relativePath, fallbackBounds);
                }

                for (var i = 0; i < spans.Count; i++)
                {
                    var localPaint = paint.Clone();
                    localPaint.TextAlign = SKTextAlign.Left;
                    localPaint.Typeface = spans[i].Typeface;
                    AppendPathCommands(relativePath, assetLoader.GetTextPath(spans[i].Text, localPaint, localX, 0f));
                    localX += spans[i].Advance;
                    totalAdvance += spans[i].Advance;
                }

                var metrics = assetLoader.GetFontMetrics(paint);
                var bounds = relativePath.IsEmpty
                    ? new SKRect(currentX, metrics.Ascent, currentX + totalAdvance, metrics.Descent)
                    : relativePath.Bounds;
                return new SvgGlyphPlacementResult(null, currentX, totalAdvance, relativePath.IsEmpty ? null : relativePath, bounds);
            }

            private float GetKerning(SvgResolvedGlyph left, SvgResolvedGlyph right)
            {
                for (var i = 0; i < _kernRules.Count; i++)
                {
                    if (_kernRules[i].Matches(left, right))
                    {
                        return _kernRules[i].Kerning;
                    }
                }

                return 0f;
            }

            private float GetGlyphTransY(string text, SvgTextBase styleSource, float textSize)
            {
                var scriptBaseline = ResolveScriptBaseline(text);
                var scriptCoordinate = GetBaselineCoordinate(MetricsFace, scriptBaseline);
                var dominantCoordinate = GetBaselineCoordinate(MetricsFace, ResolveDominantBaseline(styleSource, text));
                var tableTextSize = ResolveBaselineTableTextSize(styleSource, textSize);
                var glyphScale = textSize / UnitsPerEm;
                var tableScale = tableTextSize / UnitsPerEm;
                return (scriptCoordinate * glyphScale) + ((dominantCoordinate - scriptCoordinate) * tableScale);
            }

            private static float ResolveBaselineTableTextSize(SvgTextBase styleSource, float fallbackTextSize)
            {
                if (CreatesOwnBaselineTable(styleSource))
                {
                    return fallbackTextSize;
                }

                for (SvgElement? current = styleSource.Parent; current is not null; current = current.Parent)
                {
                    if (current is not SvgTextBase parentText)
                    {
                        continue;
                    }

                    return ResolveTextSize(parentText, fallbackTextSize);
                }

                return fallbackTextSize;
            }

            private static bool CreatesOwnBaselineTable(SvgTextBase styleSource)
            {
                if (!TryReadSpecifiedDominantBaseline(styleSource, out var value))
                {
                    return styleSource.Parent is not SvgTextBase;
                }

                value = value.Trim();
                return !value.Equals("inherit", StringComparison.OrdinalIgnoreCase) &&
                       !value.Equals("no-change", StringComparison.OrdinalIgnoreCase);
            }

            private static float ResolveTextSize(SvgTextBase svgTextBase, float fallbackTextSize)
            {
                if (!svgTextBase.FontSize.IsEmpty &&
                    !svgTextBase.FontSize.IsNone &&
                    svgTextBase.FontSize.Value > 0f &&
                    svgTextBase.FontSize.Type is SvgUnitType.User or SvgUnitType.Pixel)
                {
                    return svgTextBase.FontSize.Value;
                }

                var fontSize = svgTextBase.FontSize.ToDeviceValue(UnitRenderingType.Vertical, svgTextBase, SKRect.Empty);
                if (fontSize > 0f)
                {
                    return fontSize;
                }

                var paint = new SKPaint();
                PaintingService.SetPaintText(svgTextBase, SKRect.Empty, paint);
                return paint.TextSize > 0f ? paint.TextSize : fallbackTextSize;
            }

            private static SvgDominantBaseline ResolveDominantBaseline(SvgTextBase styleSource, string text)
            {
                if (TryReadAlignmentBaseline(styleSource, out var alignmentBaseline))
                {
                    return alignmentBaseline;
                }

                if (TryReadSpecifiedDominantBaseline(styleSource, out var value))
                {
                    return value.Trim().ToLowerInvariant() switch
                    {
                        "ideographic" => SvgDominantBaseline.Ideographic,
                        "alphabetic" => SvgDominantBaseline.Alphabetic,
                        "hanging" => SvgDominantBaseline.Hanging,
                        "mathematical" => SvgDominantBaseline.Mathematical,
                        "central" => SvgDominantBaseline.Central,
                        "middle" => SvgDominantBaseline.Middle,
                        "text-after-edge" or "after-edge" or "text-bottom" => SvgDominantBaseline.TextAfterEdge,
                        "text-before-edge" or "before-edge" or "text-top" => SvgDominantBaseline.TextBeforeEdge,
                        "use-script" => ResolveScriptBaseline(text),
                        "inherit" or "no-change" => ResolveInheritedDominantBaseline(styleSource),
                        _ => GetDefaultDominantBaseline(styleSource)
                    };
                }

                return styleSource.Parent is SvgTextBase
                    ? ResolveInheritedDominantBaseline(styleSource)
                    : GetDefaultDominantBaseline(styleSource);
            }

            private static bool TryReadAlignmentBaseline(SvgTextBase styleSource, out SvgDominantBaseline baseline)
            {
                baseline = SvgDominantBaseline.Auto;
                if ((!styleSource.ComputedStyle.TryGetPropertyValue("alignment-baseline", out var value) ||
                     string.IsNullOrWhiteSpace(value)) &&
                    (!styleSource.TryGetAttribute("alignment-baseline", out value) ||
                     string.IsNullOrWhiteSpace(value)))
                {
                    return false;
                }

                baseline = value.Trim().ToLowerInvariant() switch
                {
                    "baseline" or "alphabetic" => SvgDominantBaseline.Alphabetic,
                    "middle" or "center" => SvgDominantBaseline.Middle,
                    "central" => SvgDominantBaseline.Central,
                    "mathematical" => SvgDominantBaseline.Mathematical,
                    "ideographic" => SvgDominantBaseline.Ideographic,
                    "hanging" => SvgDominantBaseline.Hanging,
                    "text-before-edge" or "before-edge" or "text-top" => SvgDominantBaseline.TextBeforeEdge,
                    "text-after-edge" or "after-edge" or "text-bottom" => SvgDominantBaseline.TextAfterEdge,
                    "inherit" => ResolveInheritedDominantBaseline(styleSource),
                    _ => SvgDominantBaseline.Auto
                };
                return baseline != SvgDominantBaseline.Auto;
            }

            private static bool TryReadSpecifiedDominantBaseline(SvgTextBase styleSource, out string value)
            {
                if (styleSource.ComputedStyle.TryGetPropertyValue("dominant-baseline", out value) &&
                    !string.IsNullOrWhiteSpace(value))
                {
                    return true;
                }

                if (styleSource.TryGetAttribute("dominant-baseline", out value) &&
                    !string.IsNullOrWhiteSpace(value))
                {
                    return true;
                }

                value = string.Empty;
                return false;
            }

            private static SvgDominantBaseline ResolveInheritedDominantBaseline(SvgTextBase styleSource)
            {
                for (SvgElement? current = styleSource.Parent; current is not null; current = current.Parent)
                {
                    if (current is not SvgTextBase parentText)
                    {
                        continue;
                    }

                    return ResolveDominantBaseline(parentText, string.Empty);
                }

                return GetDefaultDominantBaseline(styleSource);
            }

            private static SvgDominantBaseline GetDefaultDominantBaseline(SvgTextBase styleSource)
                => IsVerticalWritingMode(styleSource) ? SvgDominantBaseline.Central : SvgDominantBaseline.Alphabetic;

            private static bool IsVerticalWritingMode(SvgTextBase styleSource)
            {
                if ((!styleSource.ComputedStyle.TryGetPropertyValue("writing-mode", out var value) ||
                     string.IsNullOrWhiteSpace(value)) &&
                    (!styleSource.TryGetAttribute("writing-mode", out value) ||
                     string.IsNullOrWhiteSpace(value)))
                {
                    return false;
                }

                return value.IndexOf("vertical", StringComparison.OrdinalIgnoreCase) >= 0 ||
                       value.IndexOf("tb", StringComparison.OrdinalIgnoreCase) >= 0;
            }

            private static SvgDominantBaseline ResolveScriptBaseline(string text)
            {
                return SvgTextBaselineResolver.ResolveScriptBaseline(text);
            }

            private static bool HasBaselineCoordinate(float value)
            {
                return value != float.MinValue &&
                       !float.IsNaN(value) &&
                       !float.IsInfinity(value);
            }

            private static float ResolveBaselineCoordinate(float value, float fallback)
            {
                return HasBaselineCoordinate(value) ? value : fallback;
            }

            private static float GetBaselineCoordinate(SvgFontFace fontFace, SvgDominantBaseline baseline)
            {
                var ascent = ResolveBaselineCoordinate(fontFace.Ascent, 0f);
                var descent = ResolveBaselineCoordinate(fontFace.Descent, 0f);
                var alphabetic = ResolveBaselineCoordinate(fontFace.Alphabetic, 0f);
                var central = (ascent - descent) * 0.5f;

                return baseline switch
                {
                    SvgDominantBaseline.Ideographic => ResolveBaselineCoordinate(fontFace.Ideographic, -Math.Abs(descent)),
                    SvgDominantBaseline.Hanging => ResolveBaselineCoordinate(fontFace.Hanging, ascent),
                    SvgDominantBaseline.Mathematical => ResolveBaselineCoordinate(fontFace.Mathematical, central),
                    SvgDominantBaseline.Middle when HasBaselineCoordinate(fontFace.XHeight) => fontFace.XHeight * 0.5f,
                    SvgDominantBaseline.Middle when HasBaselineCoordinate(fontFace.CapHeight) => fontFace.CapHeight * 0.5f,
                    SvgDominantBaseline.Middle or SvgDominantBaseline.Central => central,
                    SvgDominantBaseline.TextBeforeEdge or SvgDominantBaseline.TextTop => ascent,
                    SvgDominantBaseline.TextAfterEdge or SvgDominantBaseline.TextBottom => -Math.Abs(descent),
                    _ => alphabetic
                };
            }

            private bool TryResolveGlyph(
                string text,
                IReadOnlyList<CodepointInfo> codepoints,
                int currentCodepointIndex,
                string? language,
                out SvgGlyphDefinition glyph,
                out int consumedCodepoints,
                out bool requiresFontFallback)
            {
                var current = codepoints[currentCodepointIndex];
                if (!_glyphsByFirstChar.TryGetValue(text[current.CharIndex], out var firstCharCandidates))
                {
                    glyph = null!;
                    consumedCodepoints = 1;
                    requiresFontFallback = false;
                    return false;
                }

                var requiredForm = GetArabicForm(codepoints, currentCodepointIndex);
                var matchingLanguageCandidates = new SvgGlyphCandidateBucket();
                var genericLanguageCandidates = new SvgGlyphCandidateBucket();
                var hasCandidate = false;
                for (var i = 0; i < firstCharCandidates.Count; i++)
                {
                    var candidate = firstCharCandidates[i];
                    if (current.CharIndex + candidate.Unicode.Length > text.Length ||
                        string.CompareOrdinal(text, current.CharIndex, candidate.Unicode, 0, candidate.Unicode.Length) != 0 ||
                        !SupportsText(candidate.Unicode))
                    {
                        continue;
                    }

                    hasCandidate = true;
                    if (string.IsNullOrWhiteSpace(candidate.Language))
                    {
                        genericLanguageCandidates.Add(candidate, requiredForm);
                    }
                    else if (!string.IsNullOrWhiteSpace(language) && LanguageMatches(language!, candidate.Language!))
                    {
                        matchingLanguageCandidates.Add(candidate, requiredForm);
                    }
                }

                if (!hasCandidate)
                {
                    glyph = null!;
                    consumedCodepoints = 1;
                    requiresFontFallback = false;
                    return false;
                }

                var selectedCandidates = matchingLanguageCandidates.HasCandidates
                    ? matchingLanguageCandidates
                    : genericLanguageCandidates;
                if (!selectedCandidates.TryGetBest(out glyph))
                {
                    glyph = null!;
                    consumedCodepoints = 1;
                    requiresFontFallback = true;
                    return false;
                }

                consumedCodepoints = glyph.CodepointCount;
                requiresFontFallback = false;
                return true;
            }

            private static SvgArabicForm GetArabicForm(IReadOnlyList<CodepointInfo> codepoints, int currentIndex)
            {
                var currentType = codepoints[currentIndex].JoiningType;
                var joinsPrevious =
                    TryGetJoiningNeighbor(codepoints, currentIndex, -1, out var previousType) &&
                    CanJoinToNext(previousType) &&
                    CanJoinToPrevious(currentType);
                var joinsNext =
                    TryGetJoiningNeighbor(codepoints, currentIndex, 1, out var nextType) &&
                    CanJoinToNext(currentType) &&
                    CanJoinToPrevious(nextType);

                if (joinsPrevious && joinsNext)
                {
                    return SvgArabicForm.Medial;
                }
                if (joinsPrevious)
                {
                    return SvgArabicForm.Terminal;
                }
                if (joinsNext)
                {
                    return SvgArabicForm.Initial;
                }

                return SvgArabicForm.Isolated;
            }

            private static bool TryGetJoiningNeighbor(IReadOnlyList<CodepointInfo> codepoints, int currentIndex, int step, out ArabicJoiningType joiningType)
            {
                for (var i = currentIndex + step; i >= 0 && i < codepoints.Count; i += step)
                {
                    joiningType = codepoints[i].JoiningType;
                    if (joiningType != ArabicJoiningType.Transparent)
                    {
                        return true;
                    }
                }

                joiningType = ArabicJoiningType.NonJoining;
                return false;
            }

            private static bool CanJoinToPrevious(ArabicJoiningType joiningType)
                => joiningType is ArabicJoiningType.RightJoining or ArabicJoiningType.DualJoining or ArabicJoiningType.JoinCausing;

            private static bool CanJoinToNext(ArabicJoiningType joiningType)
                => joiningType is ArabicJoiningType.DualJoining or ArabicJoiningType.JoinCausing;

            private static bool LanguageMatches(string requestedLanguage, string glyphLanguage)
            {
                requestedLanguage = requestedLanguage.Replace('_', '-');
                glyphLanguage = glyphLanguage.Replace('_', '-');
                return requestedLanguage.Equals(glyphLanguage, StringComparison.OrdinalIgnoreCase) ||
                       (requestedLanguage.Length > glyphLanguage.Length &&
                        requestedLanguage.StartsWith(glyphLanguage, StringComparison.OrdinalIgnoreCase) &&
                        requestedLanguage[glyphLanguage.Length] == '-');
            }

            private static int CountCodepoints(string text)
            {
                var count = 0;
                for (var i = 0; i < text.Length; i++)
                {
                    count++;
                    if (char.IsHighSurrogate(text[i]) && i + 1 < text.Length && char.IsLowSurrogate(text[i + 1]))
                    {
                        i++;
                    }
                }

                return count;
            }

            private static IReadOnlyList<SvgGlyphDefinition> CreateGlyphs(SvgFont font)
            {
                var glyphs = new List<SvgGlyphDefinition>();
                foreach (var child in font.Children)
                {
                    if (child is SvgGlyph glyph && child is not SvgMissingGlyph)
                    {
                        glyphs.Add(SvgGlyphDefinition.Create(glyph, font.HorizOriginX));
                    }
                }

                return glyphs;
            }

            private static Dictionary<char, List<SvgGlyphDefinition>> CreateGlyphLookup(IReadOnlyList<SvgGlyphDefinition> glyphs)
            {
                var lookup = new Dictionary<char, List<SvgGlyphDefinition>>();
                for (var i = 0; i < glyphs.Count; i++)
                {
                    var glyph = glyphs[i];
                    if (string.IsNullOrEmpty(glyph.Unicode))
                    {
                        continue;
                    }

                    var firstChar = glyph.Unicode[0];
                    if (!lookup.TryGetValue(firstChar, out var matches))
                    {
                        matches = new List<SvgGlyphDefinition>();
                        lookup[firstChar] = matches;
                    }

                    matches.Add(glyph);
                }

                return lookup;
            }

            private static string CreateResolvedGlyphText(string text, int startCharIndex, int endCharIndex, SvgGlyphDefinition glyph)
            {
                var length = endCharIndex - startCharIndex;
                return glyph.Unicode.Length == length &&
                       string.CompareOrdinal(text, startCharIndex, glyph.Unicode, 0, length) == 0
                    ? glyph.Unicode
                    : text.Substring(startCharIndex, length);
            }

            private struct SvgGlyphCandidateBucket
            {
                private SvgGlyphDefinition? _any;
                private SvgGlyphDefinition? _matchingForm;
                private SvgGlyphDefinition? _genericForm;
                private bool _hasSpecificForms;

                public bool HasCandidates { get; private set; }

                public void Add(SvgGlyphDefinition candidate, SvgArabicForm requiredForm)
                {
                    HasCandidates = true;
                    AddBetter(ref _any, candidate);
                    if (candidate.ArabicForm == SvgArabicForm.None)
                    {
                        AddBetter(ref _genericForm, candidate);
                        return;
                    }

                    _hasSpecificForms = true;
                    if (candidate.ArabicForm == requiredForm)
                    {
                        AddBetter(ref _matchingForm, candidate);
                    }
                }

                public bool TryGetBest(out SvgGlyphDefinition glyph)
                {
                    glyph = _hasSpecificForms
                        ? _matchingForm ?? _genericForm!
                        : _any!;
                    return glyph is not null;
                }

                private static void AddBetter(ref SvgGlyphDefinition? current, SvgGlyphDefinition candidate)
                {
                    if (current is null || candidate.CodepointCount > current.CodepointCount)
                    {
                        current = candidate;
                    }
                }
            }
        }
    }
}
