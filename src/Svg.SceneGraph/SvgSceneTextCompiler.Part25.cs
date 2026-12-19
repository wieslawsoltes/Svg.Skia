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

    private static void SplitShapeAtKeyword(string value, string keyword, out string before, out string after)
    {
        var marker = " " + keyword + " ";
        var index = value.IndexOf(marker, StringComparison.OrdinalIgnoreCase);
        if (index < 0)
        {
            before = value;
            after = string.Empty;
            return;
        }

        before = value.Substring(0, index);
        after = value.Substring(index + marker.Length);
    }

    private static List<string> SplitCssShapeTokens(string value)
    {
        return value
            .Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries)
            .Select(static token => token.Trim())
            .Where(static token => token.Length > 0)
            .ToList();
    }

    private static string[] SplitCssShapeList(string value)
    {
        return value
            .Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries)
            .Select(static part => part.Trim())
            .Where(static part => part.Length > 0)
            .ToArray();
    }

    private static string[] SplitCssShapeReferenceList(string value)
    {
        var parts = new List<string>();
        var start = 0;
        var depth = 0;
        var quote = '\0';

        void AddPart(int end)
        {
            if (end <= start)
            {
                return;
            }

            var part = value.Substring(start, end - start).Trim();
            if (part.Length > 0)
            {
                if (IsCssShapeBoxKeyword(part) &&
                    parts.Count > 0 &&
                    (IsCssBasicShapeFunction(parts[parts.Count - 1]) ||
                     IsCssImageShapeFunction(parts[parts.Count - 1])))
                {
                    parts[parts.Count - 1] = parts[parts.Count - 1] + " " + part;
                }
                else if ((IsCssBasicShapeFunction(part) ||
                          IsCssImageShapeFunction(part)) &&
                    parts.Count > 0 &&
                    IsCssShapeBoxKeyword(parts[parts.Count - 1]))
                {
                    parts[parts.Count - 1] = parts[parts.Count - 1] + " " + part;
                }
                else
                {
                    parts.Add(part);
                }
            }
        }

        for (var i = 0; i < value.Length; i++)
        {
            var ch = value[i];
            if (quote != '\0')
            {
                if (ch == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (ch == '\'' || ch == '"')
            {
                quote = ch;
                continue;
            }

            if (ch == '(')
            {
                depth++;
                continue;
            }

            if (ch == ')' && depth > 0)
            {
                depth--;
                continue;
            }

            if (depth == 0 && (char.IsWhiteSpace(ch) || ch == ','))
            {
                AddPart(i);
                start = i + 1;
            }
        }

        AddPart(value.Length);
        return parts.ToArray();
    }

    private static bool IsCssBasicShapeFunction(string value)
    {
        var trimmed = value.Trim();
        return (trimmed.StartsWith("inset(", StringComparison.OrdinalIgnoreCase) ||
                trimmed.StartsWith("circle(", StringComparison.OrdinalIgnoreCase) ||
                trimmed.StartsWith("ellipse(", StringComparison.OrdinalIgnoreCase) ||
                trimmed.StartsWith("polygon(", StringComparison.OrdinalIgnoreCase)) &&
               trimmed.EndsWith(")", StringComparison.Ordinal);
    }

    private static bool IsCssImageShapeFunction(string value)
    {
        var trimmed = value.Trim();
        return trimmed.StartsWith("url(", StringComparison.OrdinalIgnoreCase) &&
               trimmed.EndsWith(")", StringComparison.Ordinal);
    }

    private static bool TryResolveCssShapeCenter(
        string value,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        ref float centerX,
        ref float centerY)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            return true;
        }

        var tokens = SplitCssShapeTokens(value);
        if (tokens.Count == 1)
        {
            if (tokens[0].Equals("center", StringComparison.OrdinalIgnoreCase))
            {
                centerX = (viewport.Left + viewport.Right) * 0.5f;
                centerY = (viewport.Top + viewport.Bottom) * 0.5f;
                return true;
            }

            if (tokens[0].Equals("left", StringComparison.OrdinalIgnoreCase) ||
                tokens[0].Equals("right", StringComparison.OrdinalIgnoreCase))
            {
                if (!TryResolveCssShapeLength(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, out var resolvedX))
                {
                    return false;
                }

                centerX = viewport.Left + resolvedX;
                return true;
            }

            if (tokens[0].Equals("top", StringComparison.OrdinalIgnoreCase) ||
                tokens[0].Equals("bottom", StringComparison.OrdinalIgnoreCase))
            {
                if (!TryResolveCssShapeLength(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Vertical, out var resolvedY))
                {
                    return false;
                }

                centerY = viewport.Top + resolvedY;
                return true;
            }

            if (!TryResolveCssShapeLength(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, out var singleX))
            {
                return false;
            }

            centerX = viewport.Left + singleX;
            return true;
        }

        if (tokens.Count == 2 && IsCssVerticalFirstKeywordPair(tokens[0], tokens[1]))
        {
            (tokens[0], tokens[1]) = (tokens[1], tokens[0]);
        }
        else if (tokens.Count == 4 && IsCssVerticalPositionKeyword(tokens[0]) && IsCssHorizontalPositionKeyword(tokens[2]))
        {
            (tokens[0], tokens[1], tokens[2], tokens[3]) = (tokens[2], tokens[3], tokens[0], tokens[1]);
        }

        if (tokens.Count != 2)
        {
            return tokens.Count == 4 &&
                   TryResolveCssPositionPair(tokens[0], tokens[1], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, viewport.Left, viewport.Right, out centerX) &&
                   TryResolveCssPositionPair(tokens[2], tokens[3], svgTextBase, viewport, assetLoader, UnitRenderingType.Vertical, viewport.Top, viewport.Bottom, out centerY);
        }

        if (!TryResolveCssShapeLength(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, out var x) ||
            !TryResolveCssShapeLength(tokens[1], svgTextBase, viewport, assetLoader, UnitRenderingType.Vertical, out var y))
        {
            return false;
        }

        centerX = viewport.Left + x;
        centerY = viewport.Top + y;
        return true;
    }

    // CSS Values 4 <position>: two keywords may be given in either order ("top right" means
    // right/top), so a vertical keyword first or a horizontal keyword second is swapped.
    private static bool IsCssVerticalFirstKeywordPair(string first, string second)
    {
        return (IsCssVerticalPositionKeyword(first) && IsCssPositionKeyword(second)) ||
               (IsCssHorizontalPositionKeyword(second) && IsCssPositionKeyword(first));
    }

    private static bool IsCssVerticalPositionKeyword(string token)
    {
        return token.Equals("top", StringComparison.OrdinalIgnoreCase) ||
               token.Equals("bottom", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsCssHorizontalPositionKeyword(string token)
    {
        return token.Equals("left", StringComparison.OrdinalIgnoreCase) ||
               token.Equals("right", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsCssPositionKeyword(string token)
    {
        return IsCssVerticalPositionKeyword(token) ||
               IsCssHorizontalPositionKeyword(token) ||
               token.Equals("center", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryResolveCssPositionPair(
        string side,
        string offset,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        UnitRenderingType renderingType,
        float nearSide,
        float farSide,
        out float coordinate)
    {
        coordinate = 0f;
        if (!TryResolveCssShapeLength(offset, svgTextBase, viewport, assetLoader, renderingType, out var resolvedOffset))
        {
            return false;
        }

        if (side.Equals("left", StringComparison.OrdinalIgnoreCase) ||
            side.Equals("top", StringComparison.OrdinalIgnoreCase))
        {
            coordinate = nearSide + resolvedOffset;
            return true;
        }

        if (side.Equals("right", StringComparison.OrdinalIgnoreCase) ||
            side.Equals("bottom", StringComparison.OrdinalIgnoreCase))
        {
            coordinate = farSide - resolvedOffset;
            return true;
        }

        return false;
    }

    private static bool TryResolveCssShapeLength(
        string token,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        UnitRenderingType renderingType,
        out float value)
    {
        value = 0f;
        if (string.IsNullOrWhiteSpace(token))
        {
            return false;
        }

        if (token.EndsWith("%", StringComparison.Ordinal))
        {
            var raw = token.Substring(0, token.Length - 1);
            if (!float.TryParse(raw, NumberStyles.Float, CultureInfo.InvariantCulture, out var percentage))
            {
                return false;
            }

            var basis = renderingType == UnitRenderingType.Vertical
                ? viewport.Height
                : renderingType == UnitRenderingType.Horizontal
                    ? viewport.Width
                    : Math.Min(viewport.Width, viewport.Height);
            value = basis * percentage / 100f;
            return true;
        }

        if (token.Equals("center", StringComparison.OrdinalIgnoreCase))
        {
            value = renderingType == UnitRenderingType.Vertical ? viewport.Height * 0.5f : viewport.Width * 0.5f;
            return true;
        }

        if (token.Equals("left", StringComparison.OrdinalIgnoreCase) ||
            token.Equals("top", StringComparison.OrdinalIgnoreCase))
        {
            value = 0f;
            return true;
        }

        if (token.Equals("right", StringComparison.OrdinalIgnoreCase))
        {
            value = viewport.Width;
            return true;
        }

        if (token.Equals("bottom", StringComparison.OrdinalIgnoreCase))
        {
            value = viewport.Height;
            return true;
        }

        try
        {
            var unit = SvgUnitConverter.Parse(token.AsSpan().Trim());
            value = ResolveTextUnitValue(unit, renderingType, svgTextBase, viewport, assetLoader);
            return true;
        }
        catch (Exception exception) when (exception is not SvgProcessingLimitException)
        {
            return false;
        }
    }

    private static bool TryCreateCssReferenceUris(string? value, out List<Uri> uris)
    {
        uris = new List<Uri>();
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        var matches = s_cssUrlReferences.Matches(value);
        if (matches.Count == 0)
        {
            if (!TryCreateCssReferenceUri(value, out var singleUri))
            {
                return false;
            }

            uris.Add(singleUri);
            return true;
        }

        for (var i = 0; i < matches.Count; i++)
        {
            var rawUri = matches[i].Groups[1].Value.Trim();
            if (rawUri.Length >= 2 &&
                ((rawUri[0] == '\'' && rawUri[rawUri.Length - 1] == '\'') ||
                 (rawUri[0] == '"' && rawUri[rawUri.Length - 1] == '"')))
            {
                rawUri = rawUri.Substring(1, rawUri.Length - 2);
            }

            if (string.IsNullOrWhiteSpace(rawUri) ||
                !Uri.TryCreate(rawUri, UriKind.RelativeOrAbsolute, out var parsedUri))
            {
                return false;
            }

            uris.Add(parsedUri);
        }

        return uris.Count > 0;
    }

    private static bool TryCreateCssReferenceUri(string? value, out Uri uri)
    {
        return TryCreateCssReferenceUriText(value, out uri, out _);
    }

    private static bool TryCreateCssReferenceUriText(string? value, out Uri uri, out string normalizedValue)
    {
        uri = default!;
        normalizedValue = string.Empty;
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        normalizedValue = value!.Trim();
        if (normalizedValue.StartsWith("url(", StringComparison.OrdinalIgnoreCase) &&
            normalizedValue.EndsWith(")", StringComparison.Ordinal))
        {
            normalizedValue = normalizedValue.Substring(4, normalizedValue.Length - 5).Trim();
        }

        if (normalizedValue.Length >= 2 &&
            ((normalizedValue[0] == '\'' && normalizedValue[normalizedValue.Length - 1] == '\'') ||
             (normalizedValue[0] == '"' && normalizedValue[normalizedValue.Length - 1] == '"')))
        {
            normalizedValue = normalizedValue.Substring(1, normalizedValue.Length - 2);
        }

        if (string.IsNullOrWhiteSpace(normalizedValue) ||
            !Uri.TryCreate(normalizedValue, UriKind.RelativeOrAbsolute, out var parsedUri))
        {
            return false;
        }

        uri = parsedUri;
        return true;
    }

    private static bool TryGetInlineSize(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool isVertical,
        out float inlineSize)
    {
        inlineSize = 0f;
        var rawInlineSize = svgTextBase.InlineSize;
        if (string.IsNullOrWhiteSpace(rawInlineSize) ||
            rawInlineSize.Trim().Equals("auto", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        try
        {
            var unit = SvgUnitConverter.Parse(rawInlineSize.AsSpan().Trim());
            inlineSize = ResolveTextUnitValue(unit, isVertical ? UnitRenderingType.Vertical : UnitRenderingType.Horizontal, svgTextBase, viewport, assetLoader);
            return inlineSize >= 0f;
        }
        catch (Exception exception) when (exception is not SvgProcessingLimitException)
        {
            inlineSize = 0f;
            return false;
        }
    }

    private static string? ResolveTextOverflowMarker(SvgTextBase svgTextBase)
    {
        var textOverflow = svgTextBase.TextOverflow;
        if (string.IsNullOrWhiteSpace(textOverflow) ||
            textOverflow.Trim().Equals("clip", StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }

        textOverflow = textOverflow.Trim();
        if (textOverflow.Equals("ellipsis", StringComparison.OrdinalIgnoreCase))
        {
            return "\u2026";
        }

        return TryUnquoteCssString(textOverflow, out var marker)
            ? marker
            : null;
    }

    private static bool TryUnquoteCssString(string value, out string marker)
    {
        marker = string.Empty;
        if (value.Length < 2)
        {
            return false;
        }

        var quote = value[0];
        if ((quote != '"' && quote != '\'') || value[value.Length - 1] != quote)
        {
            return false;
        }

        marker = value.Substring(1, value.Length - 2);
        return true;
    }

    private static InlineSizeTextRun[] CreateInlineSizeTextRuns(IReadOnlyList<PreparedSequentialRun> runs)
    {
        var result = new List<InlineSizeTextRun>(runs.Count);
        for (var i = 0; i < runs.Count; i++)
        {
            if (!string.IsNullOrEmpty(runs[i].Text))
            {
                result.Add(new InlineSizeTextRun(runs[i].StyleSource, runs[i].Text, runs[i].Advance));
            }
        }

        return result.ToArray();
    }

    private static InlineSizeTextRun[] CreateEllipsizedInlineSizeTextRuns(
        IReadOnlyList<PreparedSequentialRun> runs,
        float inlineSize,
        string marker,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var markerStyle = GetLastTextRunStyle(runs);
        var markerAdvance = string.IsNullOrEmpty(marker)
            ? 0f
            : MeasureTextAdvance(markerStyle, marker, geometryBounds, assetLoader);
        var availableTextAdvance = Math.Max(0f, inlineSize - markerAdvance);
        var result = new List<InlineSizeTextRun>(runs.Count + 1);
        var usedAdvance = 0f;

        for (var i = 0; i < runs.Count; i++)
        {
            var remainingAdvance = availableTextAdvance - usedAdvance;
            if (remainingAdvance <= 0f)
            {
                break;
            }

            var trimmedText = TakeTextByAdvance(runs[i].StyleSource, runs[i].Text, remainingAdvance, geometryBounds, assetLoader, out var trimmedAdvance);
            if (!string.IsNullOrEmpty(trimmedText))
            {
                result.Add(new InlineSizeTextRun(runs[i].StyleSource, trimmedText, trimmedAdvance));
                usedAdvance += trimmedAdvance;
            }

            if (trimmedText.Length < runs[i].Text.Length)
            {
                break;
            }
        }

        if (!string.IsNullOrEmpty(marker))
        {
            result.Add(new InlineSizeTextRun(markerStyle, marker, markerAdvance));
        }

        return result.ToArray();
    }

    private static InlineSizeTextRun[] CreateEllipsizedInlineSizeTextRuns(
        IReadOnlyList<InlineSizeTextRun> runs,
        float inlineSize,
        string marker,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        return CreateEllipsizedInlineSizeTextRuns(
            runs,
            GetLastTextRunStyle(runs),
            inlineSize,
            marker,
            geometryBounds,
            assetLoader);
    }

    private static InlineSizeTextRun[] CreateEllipsizedInlineSizeTextRuns(
        IReadOnlyList<InlineSizeTextRun> runs,
        SvgTextBase markerStyle,
        float inlineSize,
        string marker,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader)
    {
        var markerAdvance = string.IsNullOrEmpty(marker)
            ? 0f
            : MeasureTextAdvance(markerStyle, marker, geometryBounds, assetLoader);
        var availableTextAdvance = Math.Max(0f, inlineSize - markerAdvance);
        var result = new List<InlineSizeTextRun>(runs.Count + 1);
        var usedAdvance = 0f;

        for (var i = 0; i < runs.Count; i++)
        {
            var remainingAdvance = availableTextAdvance - usedAdvance;
            if (remainingAdvance <= 0f)
            {
                break;
            }

            var trimmedText = TakeTextByAdvance(runs[i].StyleSource, runs[i].Text, remainingAdvance, geometryBounds, assetLoader, out var trimmedAdvance);
            if (!string.IsNullOrEmpty(trimmedText))
            {
                result.Add(new InlineSizeTextRun(runs[i].StyleSource, trimmedText, trimmedAdvance));
                usedAdvance += trimmedAdvance;
            }

            if (trimmedText.Length < runs[i].Text.Length)
            {
                break;
            }
        }

        if (!string.IsNullOrEmpty(marker))
        {
            result.Add(new InlineSizeTextRun(markerStyle, marker, markerAdvance));
        }

        return result.ToArray();
    }
}
