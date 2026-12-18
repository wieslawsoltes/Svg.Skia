using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.RegularExpressions;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;
using Svg.Pathing;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static bool TryResolveTextReferenceContent(SvgTextRef svgTextRef, out string? content)
    {
        content = null;
        var referenceUri = SvgService.GetEffectiveReferenceUri(svgTextRef, svgTextRef.ReferencedElement);
        if (!IsSameDocumentTextReference(referenceUri))
        {
            return false;
        }

        var referencedElement = SvgService.GetReference<SvgElement>(svgTextRef, referenceUri);
        if (referencedElement is null ||
            referencedElement is SvgUnknownElement or NonSvgElement)
        {
            return false;
        }

        var builder = new StringBuilder();
        if (!TryAppendReferencedElementContent(referencedElement, builder, new HashSet<SvgElement>()))
        {
            return false;
        }

        content = builder.ToString();
        return !string.IsNullOrEmpty(content);
    }

    private static bool IsSameDocumentTextReference(Uri? referenceUri)
    {
        if (referenceUri is null || referenceUri.IsAbsoluteUri)
        {
            return false;
        }

        var rawReference = referenceUri.OriginalString;
        if (string.IsNullOrWhiteSpace(rawReference))
        {
            return false;
        }

        var fragmentIndex = rawReference.IndexOf('#');
        if (fragmentIndex < 0)
        {
            return false;
        }

        return string.IsNullOrWhiteSpace(rawReference.Substring(0, fragmentIndex));
    }

    private static bool TryAppendReferencedElementContent(SvgElement referencedElement, StringBuilder builder, HashSet<SvgElement> visited)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        if (referencedElement is SvgUnknownElement or NonSvgElement)
        {
            return false;
        }

        if (!visited.Add(referencedElement))
        {
            return false;
        }

        foreach (var node in GetContentNodes(referencedElement))
        {
            switch (node)
            {
                case SvgTextRef:
                    visited.Remove(referencedElement);
                    return false;

                case SvgElement nestedChildElement:
                    if (!TryAppendReferencedElementContent(nestedChildElement, builder, visited))
                    {
                        visited.Remove(referencedElement);
                        return false;
                    }

                    break;

                default:
                    if (!string.IsNullOrEmpty(node.Content))
                    {
                        builder.Append(node.Content);
                    }

                    break;
            }
        }

        visited.Remove(referencedElement);
        return true;
    }

    private static string GetBrowserCompatibleFallbackText(SvgTextBase svgTextBase, string text, ISvgAssetLoader assetLoader)
    {
        return text;
    }

    private static string ApplyBrowserCompatibleBidiControls(SvgTextBase svgTextBase, string text)
    {
        return SvgTextBidiResolver.ApplyBrowserCompatibleControls(svgTextBase, text);
    }

    private static bool TryGetBrowserCompatibleVisualText(SvgTextBase svgTextBase, string text, out string visualText)
    {
        return SvgTextBidiResolver.TryGetVisualText(
            text,
            SvgTextBidiResolver.ResolveDirection(svgTextBase),
            SvgTextBidiResolver.ResolveUnicodeBidi(svgTextBase),
            out visualText);
    }

    private static bool TryGetVisualBidiText(string text, string? direction, string? unicodeBidi, out string visualText)
    {
        var baseDirection = string.Equals(direction, "rtl", StringComparison.OrdinalIgnoreCase)
            ? SvgTextDirection.RightToLeft
            : SvgTextDirection.LeftToRight;
        var mode = unicodeBidi?.Trim().ToLowerInvariant() switch
        {
            "embed" => SvgUnicodeBidiMode.Embed,
            "isolate" => SvgUnicodeBidiMode.Isolate,
            "bidi-override" => SvgUnicodeBidiMode.BidiOverride,
            "isolate-override" => SvgUnicodeBidiMode.IsolateOverride,
            "plaintext" => SvgUnicodeBidiMode.PlainText,
            _ => SvgUnicodeBidiMode.Normal
        };
        return SvgTextBidiResolver.TryGetVisualText(text, baseDirection, mode, out visualText);
    }

    private static bool ContainsMixedStrongDirections(string text)
    {
        return SvgTextBidiResolver.ContainsMixedStrongDirections(text);
    }

    private static bool ContainsRightToLeftStrongDirection(string text)
    {
        return SvgTextBidiResolver.ContainsRightToLeftStrongDirection(text);
    }

    private static bool CanUseInlineSizeBidiOrdering(SvgTextBase svgTextBase, string text)
    {
        if (string.IsNullOrEmpty(text) ||
            !SvgTextBidiResolver.NeedsVisualOrdering(svgTextBase, text) ||
            IsVerticalWritingMode(svgTextBase))
        {
            return false;
        }

        return true;
    }

    private static bool CanUseSimpleInlineSizeBidiOrdering(SvgTextBase svgTextBase, string text)
    {
        return CanUseInlineSizeBidiOrdering(svgTextBase, text);
    }

    private static bool ContainsExplicitBidiControlCodepoint(string text)
    {
        return SvgTextBidiResolver.ContainsExplicitBidiControlCodepoint(text);
    }

    private static bool IsExplicitBidiControlCodepoint(string codepoint)
    {
        return SvgTextBidiResolver.IsExplicitBidiControlCodepoint(codepoint);
    }

    private static string ReverseByCodepoint(string text)
    {
        var codepoints = SplitCodepoints(text);
        codepoints.Reverse();
        return string.Concat(codepoints);
    }

    private static string ReorderRunsForRightToLeftBase(string text)
    {
        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0)
        {
            return text;
        }

        var resolvedDirections = ResolveBidiDirections(codepoints, baseDirection: -1);
        var runs = new List<(int Direction, string Text)>();
        var builder = new StringBuilder();
        var currentDirection = resolvedDirections[0];

        for (var i = 0; i < codepoints.Count; i++)
        {
            if (i > 0 && resolvedDirections[i] != currentDirection)
            {
                runs.Add((currentDirection, builder.ToString()));
                builder.Clear();
                currentDirection = resolvedDirections[i];
            }

            builder.Append(codepoints[i]);
        }

        if (builder.Length > 0)
        {
            runs.Add((currentDirection, builder.ToString()));
        }

        runs.Reverse();
        return string.Concat(runs.Select(run => run.Text));
    }

    private static int[] ResolveBidiDirections(IReadOnlyList<string> codepoints, int baseDirection)
    {
        var directions = new int[codepoints.Count];
        for (var i = 0; i < codepoints.Count; i++)
        {
            directions[i] = GetBidiStrongDirection(codepoints[i]);
        }

        for (var i = 0; i < directions.Length; i++)
        {
            if (directions[i] != 0)
            {
                continue;
            }

            var previousDirection = 0;
            for (var previousIndex = i - 1; previousIndex >= 0; previousIndex--)
            {
                if (directions[previousIndex] != 0)
                {
                    previousDirection = directions[previousIndex];
                    break;
                }
            }

            var nextDirection = 0;
            for (var nextIndex = i + 1; nextIndex < directions.Length; nextIndex++)
            {
                if (directions[nextIndex] != 0)
                {
                    nextDirection = directions[nextIndex];
                    break;
                }
            }

            directions[i] = nextDirection == 0 && previousDirection != 0
                ? baseDirection
                : previousDirection != 0 && previousDirection == nextDirection
                ? previousDirection
                : baseDirection == -1 && (previousDirection == -1 || nextDirection == -1)
                    ? -1
                    : previousDirection != 0
                        ? previousDirection
                    : nextDirection != 0
                        ? nextDirection
                        : baseDirection;
        }

        return directions;
    }

    private static int GetBidiStrongDirection(string codepoint)
    {
        return SvgTextBidiResolver.GetStrongDirection(codepoint);
    }

    private static bool IsRightToLeftCodepoint(int scalar)
    {
        return scalar switch
        {
            >= 0x0590 and <= 0x08FF => true,
            >= 0xFB1D and <= 0xFDFF => true,
            >= 0xFE70 and <= 0xFEFF => true,
            >= 0x10800 and <= 0x10FFF => true,
            >= 0x1E800 and <= 0x1EEFF => true,
            _ => false
        };
    }

    private static bool IsLeftToRightCodepoint(int scalar)
    {
        return scalar switch
        {
            >= 'A' and <= 'Z' => true,
            >= 'a' and <= 'z' => true,
            >= '0' and <= '9' => true,
            _ => char.IsLetterOrDigit(char.ConvertFromUtf32(scalar), 0)
        };
    }

    private static string? GetInheritedTextAttribute(SvgTextBase svgTextBase, string attributeName)
    {
        return GetInheritedTextAttribute(svgTextBase, attributeName, out _);
    }

    /// <summary>
    /// Returns the nearest cascaded or presentation-attribute value; <paramref name="fromStyleSheet"/>
    /// is true when it comes from a style sheet or 'style' attribute, whose CSS syntax rules differ
    /// from attribute syntax (for example case-insensitive units).
    /// </summary>
    private static string? GetInheritedTextAttribute(SvgTextBase svgTextBase, string attributeName, out bool fromStyleSheet)
    {
        for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
        {
            if (current.TryGetOwnCascadedStyleValue(attributeName, out var cascadedValue) &&
                !string.IsNullOrWhiteSpace(cascadedValue))
            {
                // The highest cascaded value is a CSS declaration whenever one exists.
                fromStyleSheet = current.TryGetOwnCascadedCssDeclarationValue(attributeName, out var cssValue) &&
                                 string.Equals(cssValue, cascadedValue, StringComparison.Ordinal);
                return cascadedValue;
            }

            if (current.TryGetAttribute(attributeName, out var value) &&
                !string.IsNullOrWhiteSpace(value))
            {
                fromStyleSheet = false;
                return value;
            }
        }

        fromStyleSheet = false;
        return null;
    }

    private static string GetCodepointStableUpperInvariant(string codepoint)
    {
        var upper = codepoint.ToUpperInvariant();
        return CountCodepoints(upper) == CountCodepoints(codepoint)
            ? upper
            : codepoint;
    }

    private static string? ApplyTransformation(SvgTextBase svgTextBase, string? value)
    {
        if (value is null)
        {
            return null;
        }

        return svgTextBase.TextTransformation switch
        {
            SvgTextTransformation.Capitalize => CultureInfo.CurrentCulture.TextInfo.ToTitleCase(value),
            SvgTextTransformation.Uppercase => value.ToUpper(CultureInfo.CurrentCulture),
            SvgTextTransformation.Lowercase => value.ToLower(CultureInfo.CurrentCulture),
            _ => value
        };
    }

    private static bool RequiresSyntheticSmallCaps(SvgTextBase svgTextBase, string text)
    {
        if (svgTextBase.FontVariant != SvgFontVariant.SmallCaps || string.IsNullOrEmpty(text))
        {
            return false;
        }

        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            if (!string.Equals(codepoint, GetCodepointStableUpperInvariant(codepoint), StringComparison.Ordinal))
            {
                return true;
            }
        }

        return false;
    }

    private static ResolvedFallbackCodepoint ResolveFallbackCodepoint(
        SvgTextBase svgTextBase,
        string codepoint,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        var resolvedText = codepoint;
        var resolvedPaint = paint.Clone();

        if (svgTextBase.FontVariant == SvgFontVariant.SmallCaps)
        {
            var upper = GetCodepointStableUpperInvariant(codepoint);
            if (!string.Equals(codepoint, upper, StringComparison.Ordinal))
            {
                resolvedText = upper;
                resolvedPaint.TextSize *= SyntheticSmallCapsScale;
            }
        }

        var spans = assetLoader.FindTypefaces(resolvedText, resolvedPaint);
        if (spans.Count > 0)
        {
            resolvedPaint.Typeface = spans[0].Typeface;
            return new ResolvedFallbackCodepoint(spans[0].Text, resolvedPaint, spans[0].Advance);
        }

        var bounds = new SKRect();
        var advance = assetLoader.MeasureText(resolvedText, resolvedPaint, ref bounds);
        return new ResolvedFallbackCodepoint(resolvedText, resolvedPaint, advance);
    }

    private static float DrawSyntheticSmallCapsRuns(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKTextAlign textAlign,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader)
    {
        var totalAdvance = MeasureSyntheticSmallCapsAdvance(svgTextBase, text, paint, assetLoader);
        var currentX = textAlign switch
        {
            SKTextAlign.Center => anchorX - (totalAdvance * 0.5f),
            SKTextAlign.Right => anchorX - totalAdvance,
            _ => anchorX
        };

        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var resolved = ResolveFallbackCodepoint(svgTextBase, codepoint, paint, assetLoader);
            canvas.DrawText(resolved.Text, currentX, anchorY, resolved.Paint);
            currentX += resolved.Advance;
        }

        return totalAdvance;
    }

    private static float MeasureSyntheticSmallCapsAdvance(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        var totalAdvance = 0f;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            totalAdvance += ResolveFallbackCodepoint(svgTextBase, codepoint, paint, assetLoader).Advance;
        }

        return totalAdvance;
    }

    private static SKRect MeasureSyntheticSmallCapsBounds(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKTextAlign textAlign,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out float advance)
    {
        advance = MeasureSyntheticSmallCapsAdvance(svgTextBase, text, paint, assetLoader);
        var currentX = textAlign switch
        {
            SKTextAlign.Center => anchorX - (advance * 0.5f),
            SKTextAlign.Right => anchorX - advance,
            _ => anchorX
        };

        var bounds = SKRect.Empty;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var resolved = ResolveFallbackCodepoint(svgTextBase, codepoint, paint, assetLoader);
            var metrics = assetLoader.GetFontMetrics(resolved.Paint);
            UnionBounds(ref bounds, new SKRect(currentX, anchorY + metrics.Ascent, currentX + resolved.Advance, anchorY + metrics.Descent));
            currentX += resolved.Advance;
        }

        return bounds;
    }

    private static bool HasRotateValues(SvgTextBase svgTextBase)
    {
        return !string.IsNullOrWhiteSpace(svgTextBase.Rotate);
    }

    private static bool HasNonBaselineShift(SvgTextBase svgTextBase)
    {
        var baselineShift = svgTextBase.BaselineShift;
        return !string.IsNullOrWhiteSpace(baselineShift) &&
               !baselineShift.Trim().Equals("baseline", StringComparison.OrdinalIgnoreCase);
    }

    private static float GetBaselineOffset(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader)
    {
        return GetDominantBaselineOffset(svgTextBase, viewport, assetLoader) + GetBaselineShift(svgTextBase, viewport);
    }

    private static float GetDominantBaselineOffset(SvgTextBase svgTextBase, SKRect viewport, ISvgAssetLoader assetLoader)
    {
        var baseline = ResolveBaselineIdentifier(svgTextBase);
        if (baseline == SvgDominantBaseline.Auto || baseline == SvgDominantBaseline.Inherit)
        {
            baseline = GetDefaultDominantBaseline(svgTextBase);
        }

        if (baseline == SvgDominantBaseline.Alphabetic)
        {
            return 0f;
        }

        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, viewport, paint);
        var metrics = assetLoader.GetFontMetrics(paint);
        EnsureUsableFontMetrics(ref metrics, paint.TextSize);

        if (TryGetSvgFontFaceBaselineOffset(svgTextBase, baseline, paint.TextSize, out var svgFontBaselineOffset))
        {
            return svgFontBaselineOffset;
        }

        return -SvgTextBaselineResolver.GetNativeBaselineLineOffset(metrics, baseline);
    }

    private static SvgDominantBaseline ResolveBaselineIdentifier(SvgTextBase svgTextBase)
    {
        if (TryGetAlignmentBaseline(svgTextBase, out var alignmentBaseline))
        {
            return alignmentBaseline;
        }

        var baseline = svgTextBase.DominantBaseline;
        if (baseline == SvgDominantBaseline.Inherit)
        {
            return ResolveInheritedDominantBaseline(svgTextBase);
        }

#pragma warning disable CS0618
        return baseline switch
        {
            SvgDominantBaseline.UseScript => ResolveScriptDominantBaseline(svgTextBase),
            SvgDominantBaseline.NoChange or SvgDominantBaseline.ResetSize => ResolveInheritedDominantBaseline(svgTextBase),
            _ => baseline
        };
#pragma warning restore CS0618
    }
}
