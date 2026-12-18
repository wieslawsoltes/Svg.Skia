using System;
using System.Collections.Generic;
using System.Globalization;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgSceneClipCompiler
{

    private static bool TryCreatePolygonClipPath(SvgElement owner, string arguments, SKRect referenceBox, out SKPath? path)
    {
        path = null;
        var fillType = SKPathFillType.Winding;
        var values = arguments.Trim();
        if (values.StartsWith("evenodd,", StringComparison.OrdinalIgnoreCase))
        {
            fillType = SKPathFillType.EvenOdd;
            values = values.Substring("evenodd,".Length).Trim();
        }
        else if (values.StartsWith("nonzero,", StringComparison.OrdinalIgnoreCase))
        {
            values = values.Substring("nonzero,".Length).Trim();
        }

        path = new SKPath { FillType = fillType };
        var pointCount = 0;
        var pointStart = 0;
        for (var i = 0; i <= values.Length; i++)
        {
            if (i < values.Length && values[i] != ',')
            {
                continue;
            }

            var pointToken = values.Substring(pointStart, i - pointStart).Trim();
            pointStart = i + 1;
            if (pointToken.Length == 0)
            {
                continue;
            }

            if (!TryResolvePosition(pointToken, owner, referenceBox, out var x, out var y))
            {
                path = null;
                return false;
            }

            if (pointCount == 0)
            {
                path.MoveTo(x, y);
            }
            else
            {
                path.LineTo(x, y);
            }

            pointCount++;
        }

        if (pointCount < 3)
        {
            path = null;
            return false;
        }

        path.Close();
        return true;
    }

    private static bool TryCreatePathClipPath(string arguments, out SKPath? path)
    {
        path = null;
        var pathData = arguments.Trim();
        var fillRule = SvgFillRule.NonZero;
        if (TryConsumePathFillRule(ref pathData, out var parsedFillRule))
        {
            fillRule = parsedFillRule;
        }

        if (pathData.Length >= 2 &&
            ((pathData[0] == '\'' && pathData[pathData.Length - 1] == '\'') ||
             (pathData[0] == '"' && pathData[pathData.Length - 1] == '"')))
        {
            pathData = pathData.Substring(1, pathData.Length - 2);
        }

        if (string.IsNullOrWhiteSpace(pathData))
        {
            return false;
        }

        var segments = SvgPathBuilder.Parse(pathData.AsSpan());
        path = segments.ToPath(fillRule);
        return path is not null && !path.IsEmpty;
    }

    private static bool TryConsumePathFillRule(ref string pathData, out SvgFillRule fillRule)
    {
        fillRule = SvgFillRule.NonZero;

        if (!TryConsumePathFillRule(pathData, "evenodd", SvgFillRule.EvenOdd, out var consumedPathData, out fillRule) &&
            !TryConsumePathFillRule(pathData, "nonzero", SvgFillRule.NonZero, out consumedPathData, out fillRule))
        {
            return false;
        }

        pathData = consumedPathData;
        return true;
    }

    private static bool TryConsumePathFillRule(
        string pathData,
        string keyword,
        SvgFillRule keywordFillRule,
        out string consumedPathData,
        out SvgFillRule fillRule)
    {
        consumedPathData = pathData;
        fillRule = SvgFillRule.NonZero;

        if (!pathData.StartsWith(keyword, StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var index = keyword.Length;
        while (index < pathData.Length && char.IsWhiteSpace(pathData[index]))
        {
            index++;
        }

        if (index >= pathData.Length || pathData[index] != ',')
        {
            return false;
        }

        fillRule = keywordFillRule;
        consumedPathData = pathData.Substring(index + 1).Trim();
        return true;
    }

    private static int IndexOfAtKeyword(string value)
    {
        var tokens = SplitShapeTokens(value);
        var offset = 0;
        foreach (var token in tokens)
        {
            var index = value.IndexOf(token, offset, StringComparison.Ordinal);
            if (index < 0)
            {
                return -1;
            }

            if (string.Equals(token, "at", StringComparison.OrdinalIgnoreCase))
            {
                return index;
            }

            offset = index + token.Length;
        }

        return -1;
    }

    private static string[] SplitShapeTokens(string value)
    {
        List<string>? tokens = null;
        var tokenStart = -1;
        for (var i = 0; i <= value.Length; i++)
        {
            if (i < value.Length && !char.IsWhiteSpace(value[i]))
            {
                if (tokenStart < 0)
                {
                    tokenStart = i;
                }

                continue;
            }

            if (tokenStart < 0)
            {
                continue;
            }

            tokens ??= new List<string>();
            tokens.Add(value.Substring(tokenStart, i - tokenStart));
            tokenStart = -1;
        }

        return tokens?.ToArray() ?? Array.Empty<string>();
    }

    private static bool TryGetFirstToken(string value, int start, out int tokenStart, out int tokenLength)
    {
        tokenStart = -1;
        tokenLength = 0;

        while (start < value.Length && char.IsWhiteSpace(value[start]))
        {
            start++;
        }

        if (start >= value.Length)
        {
            return false;
        }

        var end = start;
        while (end < value.Length && !char.IsWhiteSpace(value[end]))
        {
            end++;
        }

        tokenStart = start;
        tokenLength = end - start;
        return tokenLength > 0;
    }

    private static bool TryResolvePosition(string value, SvgElement owner, SKRect referenceBox, out float x, out float y)
    {
        var tokens = SplitShapeTokens(value);
        if (tokens.Length != 2)
        {
            x = 0f;
            y = 0f;
            return false;
        }

        if (!TryResolveLength(tokens[0], owner, referenceBox, UnitRenderingType.Horizontal, out var xOffset) ||
            !TryResolveLength(tokens[1], owner, referenceBox, UnitRenderingType.Vertical, out var yOffset))
        {
            x = 0f;
            y = 0f;
            return false;
        }

        x = referenceBox.Left + xOffset;
        y = referenceBox.Top + yOffset;
        return true;
    }

    // CSS Values 4 <position> for circle()/ellipse() centres: one or two keywords/lengths (keywords
    // in either order), or two keyword-offset pairs such as `right 10px top 5px`.
    private static bool TryResolveShapePosition(string value, SvgElement owner, SKRect referenceBox, out float x, out float y)
    {
        x = referenceBox.Left + (referenceBox.Width * 0.5f);
        y = referenceBox.Top + (referenceBox.Height * 0.5f);
        var tokens = SplitShapeTokens(value);
        float offset;
        switch (tokens.Length)
        {
            case 1:
                if (IsVerticalPositionKeyword(tokens[0]))
                {
                    if (!TryResolvePositionComponent(tokens[0], owner, referenceBox, vertical: true, out offset))
                    {
                        return false;
                    }

                    y = referenceBox.Top + offset;
                    return true;
                }

                if (!TryResolvePositionComponent(tokens[0], owner, referenceBox, vertical: false, out offset))
                {
                    return false;
                }

                x = referenceBox.Left + offset;
                return true;
            case 2:
                var first = tokens[0];
                var second = tokens[1];
                if (IsVerticalPositionKeyword(first) || IsHorizontalPositionKeyword(second))
                {
                    (first, second) = (second, first);
                }

                if (!TryResolvePositionComponent(first, owner, referenceBox, vertical: false, out var xOffset) ||
                    !TryResolvePositionComponent(second, owner, referenceBox, vertical: true, out var yOffset))
                {
                    return false;
                }

                x = referenceBox.Left + xOffset;
                y = referenceBox.Top + yOffset;
                return true;
            case 4:
                var horizontalEdge = tokens[0];
                var horizontalOffset = tokens[1];
                var verticalEdge = tokens[2];
                var verticalOffset = tokens[3];
                if (IsVerticalPositionKeyword(horizontalEdge))
                {
                    (horizontalEdge, horizontalOffset, verticalEdge, verticalOffset) = (verticalEdge, verticalOffset, horizontalEdge, horizontalOffset);
                }

                if (!IsHorizontalPositionKeyword(horizontalEdge) ||
                    !IsVerticalPositionKeyword(verticalEdge) ||
                    !TryResolveLength(horizontalOffset, owner, referenceBox, UnitRenderingType.Horizontal, out var dx) ||
                    !TryResolveLength(verticalOffset, owner, referenceBox, UnitRenderingType.Vertical, out var dy))
                {
                    return false;
                }

                x = horizontalEdge.Equals("left", StringComparison.OrdinalIgnoreCase) ? referenceBox.Left + dx : referenceBox.Right - dx;
                y = verticalEdge.Equals("top", StringComparison.OrdinalIgnoreCase) ? referenceBox.Top + dy : referenceBox.Bottom - dy;
                return true;
            default:
                return false;
        }
    }

    private static bool TryResolvePositionComponent(string token, SvgElement owner, SKRect referenceBox, bool vertical, out float offset)
    {
        var size = vertical ? referenceBox.Height : referenceBox.Width;
        if (token.Equals("center", StringComparison.OrdinalIgnoreCase))
        {
            offset = size * 0.5f;
            return true;
        }

        if (vertical ? IsHorizontalPositionKeyword(token) : IsVerticalPositionKeyword(token))
        {
            offset = 0f;
            return false;
        }

        if (token.Equals("left", StringComparison.OrdinalIgnoreCase) || token.Equals("top", StringComparison.OrdinalIgnoreCase))
        {
            offset = 0f;
            return true;
        }

        if (token.Equals("right", StringComparison.OrdinalIgnoreCase) || token.Equals("bottom", StringComparison.OrdinalIgnoreCase))
        {
            offset = size;
            return true;
        }

        return TryResolveLength(token, owner, referenceBox, vertical ? UnitRenderingType.Vertical : UnitRenderingType.Horizontal, out offset);
    }

    private static bool IsHorizontalPositionKeyword(string token)
    {
        return token.Equals("left", StringComparison.OrdinalIgnoreCase) ||
               token.Equals("right", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsVerticalPositionKeyword(string token)
    {
        return token.Equals("top", StringComparison.OrdinalIgnoreCase) ||
               token.Equals("bottom", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryResolveLength(
        string value,
        SvgElement owner,
        SKRect referenceBox,
        UnitRenderingType renderType,
        out float resolvedValue)
    {
        resolvedValue = 0f;
        SvgUnit unit;
        try
        {
            unit = SvgUnitConverter.Parse(value.AsSpan().Trim());
        }
        catch (FormatException)
        {
            return false;
        }

        resolvedValue = unit.ToDeviceValue(renderType, owner, referenceBox);
        return !float.IsNaN(resolvedValue) && !float.IsInfinity(resolvedValue);
    }

    private static bool HasClipGeometry(ClipPath? clipPath)
    {
        using var processingScope = SvgProcessingLimits.Enter("clip path processing");
        if (clipPath is null)
        {
            return false;
        }

        if (clipPath.Clips is { Count: > 0 })
        {
            return true;
        }

        return HasClipGeometry(clipPath.Clip);
    }

    private static void PopulateClipChildren(
        SvgElementCollection children,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath,
        SvgClipRule? svgClipPathClipRule)
    {
        foreach (var child in children)
        {
            if (child is not SvgVisualElement visualChild ||
                !visualChild.PassesConditionalProcessing(DrawAttributes.None) ||
                !MaskingService.CanDraw(visualChild, DrawAttributes.None))
            {
                continue;
            }

            PopulateVisualClip(visualChild, targetBounds, assetLoader, new HashSet<SvgService.ReferenceKey>(uris), clipPath, svgClipPathClipRule);
        }
    }

    private static void PopulateVisualClip(
        SvgVisualElement visualElement,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath,
        SvgClipRule? svgClipPathClipRule)
    {
        using var processingScope = SvgProcessingLimits.Enter("clip path processing");
        switch (visualElement)
        {
            case SvgPath svgPath:
                AddVisualPathClip(svgPath, svgPath.PathData?.ToPath(ToFillRule(svgPath, svgClipPathClipRule)), assetLoader, uris, clipPath);
                break;
            case SvgRectangle svgRectangle:
                AddVisualPathClip(svgRectangle, svgRectangle.ToPath(ToFillRule(svgRectangle, svgClipPathClipRule), targetBounds), assetLoader, uris, clipPath);
                break;
            case SvgCircle svgCircle:
                AddVisualPathClip(svgCircle, svgCircle.ToPath(ToFillRule(svgCircle, svgClipPathClipRule), targetBounds), assetLoader, uris, clipPath);
                break;
            case SvgEllipse svgEllipse:
                AddVisualPathClip(svgEllipse, svgEllipse.ToPath(ToFillRule(svgEllipse, svgClipPathClipRule), targetBounds), assetLoader, uris, clipPath);
                break;
            case SvgLine svgLine:
                AddVisualPathClip(svgLine, svgLine.ToPath(ToFillRule(svgLine, svgClipPathClipRule), targetBounds), assetLoader, uris, clipPath);
                break;
            case SvgPolyline svgPolyline:
                AddVisualPathClip(svgPolyline, svgPolyline.Points?.ToPath(ToFillRule(svgPolyline, svgClipPathClipRule), false, targetBounds), assetLoader, uris, clipPath);
                break;
            case SvgPolygon svgPolygon:
                AddVisualPathClip(svgPolygon, svgPolygon.Points?.ToPath(ToFillRule(svgPolygon, svgClipPathClipRule), true, targetBounds), assetLoader, uris, clipPath);
                break;
            case SvgUse svgUse:
                PopulateUseClip(svgUse, targetBounds, assetLoader, uris, clipPath, svgClipPathClipRule);
                break;
            case SvgText svgText:
                AddTextClip(svgText, targetBounds, assetLoader, uris, clipPath);
                break;
        }
    }

    private static void AddVisualPathClip(
        SvgVisualElement visualElement,
        SKPath? path,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath)
    {
        if (path is null)
        {
            return;
        }

        var pathClip = new PathClip
        {
            Path = path,
            Transform = TransformsService.ToMatrix(visualElement.Transforms, visualElement, path.Bounds, path.Bounds),
            Clip = new ClipPath
            {
                Clip = new ClipPath()
            }
        };

        clipPath.Clips?.Add(pathClip);
        PopulateNestedClipPath(visualElement, path.Bounds, assetLoader, uris, pathClip.Clip!);
    }

    private static void PopulateUseClip(
        SvgUse svgUse,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath,
        SvgClipRule? svgClipPathClipRule)
    {
        if (SvgService.HasRecursiveReference(svgUse, static e => SvgService.GetEffectiveReferenceUri(e, e.ReferencedElement), new HashSet<Uri>()))
        {
            return;
        }

        var referencedVisualElement = SvgService.GetReference<SvgVisualElement>(svgUse, SvgService.GetEffectiveReferenceUri(svgUse, svgUse.ReferencedElement));
        // SVG 1.1 14.3.5 (masking.EstablishingANewClippingPath#1): a use inside clipPath must
        // directly reference a path, text or basic shape. A use of a use contributes nothing, as
        // in Chrome (symbols and groups were already excluded).
        if (referencedVisualElement is null ||
            referencedVisualElement is SvgSymbol ||
            referencedVisualElement is SvgUse ||
            !referencedVisualElement.PassesConditionalProcessing(DrawAttributes.None))
        {
            return;
        }

        WithUseInstanceStyleScope(referencedVisualElement, svgUse, () =>
        {
            if (!referencedVisualElement.PassesConditionalProcessing(DrawAttributes.None) ||
                !MaskingService.CanDraw(referencedVisualElement, DrawAttributes.None))
            {
                return;
            }

            var previousClipCount = clipPath.Clips?.Count ?? 0;
            PopulateVisualClip(referencedVisualElement, targetBounds, assetLoader, uris, clipPath, svgClipPathClipRule);
            if (clipPath.Clips is { Count: > 0 } populatedClips &&
                populatedClips.Count > previousClipCount)
            {
                var useTransform = CreateUseClipTransform(svgUse, targetBounds);
                ApplyUseClipTransform(populatedClips, previousClipCount, useTransform);
            }

            if (clipPath.Clips is { Count: > 0 } clips &&
                clips.Count > previousClipCount &&
                clips[clips.Count - 1].Clip is { } lastClip)
            {
                PopulateNestedClipPath(svgUse, targetBounds, assetLoader, uris, lastClip);
            }
        });
    }

    private static SKMatrix CreateUseClipTransform(SvgUse svgUse, SKRect targetBounds)
    {
        var mayHaveGeometryLengthCssDeclarations = svgUse.MayHaveGeometryLengthCssDeclarations();
        var x = SvgGeometryService.GetComputedUnit(svgUse, "x", svgUse.X, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Horizontal, svgUse, targetBounds);
        var y = SvgGeometryService.GetComputedUnit(svgUse, "y", svgUse.Y, mayHaveGeometryLengthCssDeclarations).ToDeviceValue(UnitRenderingType.Vertical, svgUse, targetBounds);
        var useBounds = SKRect.Create(x, y, targetBounds.Width, targetBounds.Height);
        return TransformsService.ToMatrix(svgUse.Transforms, svgUse, useBounds, targetBounds).PreConcat(SKMatrix.CreateTranslation(x, y));
    }

    private static void ApplyUseClipTransform(IList<PathClip> clips, int startIndex, SKMatrix useTransform)
    {
        if (useTransform.IsIdentity)
        {
            return;
        }

        for (var i = startIndex; i < clips.Count; i++)
        {
            var clip = clips[i];
            clip.Transform = useTransform.PreConcat(clip.Transform ?? SKMatrix.CreateIdentity());
        }
    }

    private static void WithUseInstanceStyleScope(SvgElement element, SvgUse useElement, Action action)
    {
        _ = element.WithUseInstanceStyleScope(useElement, () =>
        {
            action();
            return true;
        });
    }

    private static void AddTextClip(
        SvgText svgText,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath)
    {
        var path = SvgSceneTextCompiler.CreateClipPath(svgText, targetBounds, assetLoader);
        if (path is null || path.IsEmpty)
        {
            return;
        }

        var pathClip = new PathClip
        {
            Path = path,
            Transform = TransformsService.ToMatrix(svgText.Transforms, svgText, path.Bounds, path.Bounds),
            Clip = new ClipPath
            {
                Clip = new ClipPath()
            }
        };

        clipPath.Clips?.Add(pathClip);
        PopulateNestedClipPath(svgText, path.Bounds, assetLoader, uris, pathClip.Clip!);
    }

    private static void PopulateNestedClipPath(
        SvgVisualElement visualElement,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath)
    {
        var referenceUri = GetReferenceUri(visualElement, "clip-path");
        if (referenceUri is null ||
            !uris.Add(SvgService.GetReferenceKey(referenceUri, visualElement)))
        {
            return;
        }

        var referencedClipPath = SvgService.GetReference<SvgClipPath>(visualElement, referenceUri);
        if (referencedClipPath?.Children is null ||
            !referencedClipPath.PassesConditionalProcessing(DrawAttributes.None))
        {
            return;
        }

        PopulateClipPath(referencedClipPath, targetBounds, assetLoader, uris, clipPath, svgClipPathClipRule: null);
    }

    private static SvgFillRule ToFillRule(SvgVisualElement visualElement, SvgClipRule? svgClipPathClipRule)
    {
        // clip-rule is inherited: a value on the child itself wins over the <clipPath> element's.
        var svgClipRule = TryGetOwnClipRule(visualElement, out var ownClipRule)
            ? ownClipRule
            : svgClipPathClipRule ?? visualElement.ClipRule;
        return svgClipRule == SvgClipRule.EvenOdd
            ? SvgFillRule.EvenOdd
            : SvgFillRule.NonZero;
    }

    private static SvgClipRule? GetSvgClipRule(SvgClipPath svgClipPath)
    {
        return SvgService.TryGetAttribute(svgClipPath, "clip-rule", out var clipRuleString)
            ? ParseExplicitClipRule(clipRuleString)
            : null;
    }

    private static bool TryGetOwnClipRule(SvgVisualElement visualElement, out SvgClipRule clipRule)
    {
        if (SvgService.TryGetAttribute(visualElement, "clip-rule", out var clipRuleString) &&
            ParseExplicitClipRule(clipRuleString) is { } explicitClipRule)
        {
            clipRule = explicitClipRule;
            return true;
        }

        clipRule = SvgClipRule.NonZero;
        return false;
    }

    // `inherit` and unknown values are not explicit: the inherited value applies.
    private static SvgClipRule? ParseExplicitClipRule(string? value)
    {
        return value?.Trim().ToLowerInvariant() switch
        {
            "nonzero" => SvgClipRule.NonZero,
            "evenodd" => SvgClipRule.EvenOdd,
            _ => null
        };
    }
}
