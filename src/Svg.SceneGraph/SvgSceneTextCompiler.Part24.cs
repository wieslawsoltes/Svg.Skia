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

    private static bool TryParseInsetOffsets(
        string value,
        SvgTextBase svgTextBase,
        SKRect referenceBox,
        ISvgAssetLoader assetLoader,
        out SKRect rect)
    {
        rect = SKRect.Empty;
        var tokens = SplitCssShapeTokens(value);
        if (tokens.Count is < 1 or > 4)
        {
            return false;
        }

        if (!TryResolveCssShapeLength(tokens[0], svgTextBase, referenceBox, assetLoader, UnitRenderingType.Vertical, out var top))
        {
            return false;
        }

        var right = top;
        var bottom = top;
        var left = top;
        if (tokens.Count >= 2 &&
            !TryResolveCssShapeLength(tokens[1], svgTextBase, referenceBox, assetLoader, UnitRenderingType.Horizontal, out right))
        {
            return false;
        }

        if (tokens.Count >= 3 &&
            !TryResolveCssShapeLength(tokens[2], svgTextBase, referenceBox, assetLoader, UnitRenderingType.Vertical, out bottom))
        {
            return false;
        }

        if (tokens.Count >= 4 &&
            !TryResolveCssShapeLength(tokens[3], svgTextBase, referenceBox, assetLoader, UnitRenderingType.Horizontal, out left))
        {
            return false;
        }

        if (tokens.Count == 2)
        {
            bottom = top;
            left = right;
        }
        else if (tokens.Count == 3)
        {
            left = right;
        }

        rect = new SKRect(referenceBox.Left + left, referenceBox.Top + top, referenceBox.Right - right, referenceBox.Bottom - bottom);
        return rect.Width > 0f && rect.Height > 0f;
    }

    private static bool TryParseInsetRoundRadii(
        string value,
        SvgTextBase svgTextBase,
        SKRect referenceBox,
        ISvgAssetLoader assetLoader,
        out CssCornerRadii cornerRadii)
    {
        cornerRadii = default;
        if (string.IsNullOrWhiteSpace(value))
        {
            return false;
        }

        string horizontalArguments;
        string verticalArguments;
        if (TrySplitCssShapeSlash(value, out horizontalArguments, out verticalArguments))
        {
            if (string.IsNullOrWhiteSpace(horizontalArguments) ||
                string.IsNullOrWhiteSpace(verticalArguments))
            {
                return false;
            }
        }
        else
        {
            horizontalArguments = value;
            verticalArguments = value;
        }

        if (!TryResolveCssCornerRadiusValues(horizontalArguments, svgTextBase, referenceBox, assetLoader, UnitRenderingType.Horizontal, out var topLeftX, out var topRightX, out var bottomRightX, out var bottomLeftX) ||
            !TryResolveCssCornerRadiusValues(verticalArguments, svgTextBase, referenceBox, assetLoader, UnitRenderingType.Vertical, out var topLeftY, out var topRightY, out var bottomRightY, out var bottomLeftY))
        {
            return false;
        }

        cornerRadii = NormalizeCssCornerRadii(
            referenceBox,
            new CssCornerRadii(topLeftX, topLeftY, topRightX, topRightY, bottomRightX, bottomRightY, bottomLeftX, bottomLeftY));
        return true;
    }

    private static bool TryResolveCssCornerRadiusValues(
        string value,
        SvgTextBase svgTextBase,
        SKRect referenceBox,
        ISvgAssetLoader assetLoader,
        UnitRenderingType renderingType,
        out float topLeft,
        out float topRight,
        out float bottomRight,
        out float bottomLeft)
    {
        topLeft = 0f;
        topRight = 0f;
        bottomRight = 0f;
        bottomLeft = 0f;

        var tokens = SplitCssShapeTokens(value);
        if (tokens.Count is < 1 or > 4)
        {
            return false;
        }

        var resolved = new float[tokens.Count];
        for (var i = 0; i < tokens.Count; i++)
        {
            if (!TryResolveCssShapeLength(tokens[i], svgTextBase, referenceBox, assetLoader, renderingType, out resolved[i]) ||
                resolved[i] < 0f)
            {
                return false;
            }
        }

        topLeft = resolved[0];
        topRight = tokens.Count >= 2 ? resolved[1] : resolved[0];
        bottomRight = tokens.Count >= 3 ? resolved[2] : resolved[0];
        bottomLeft = tokens.Count >= 4
            ? resolved[3]
            : tokens.Count >= 2
                ? resolved[1]
                : resolved[0];
        return true;
    }

    private static CssCornerRadii NormalizeCssCornerRadii(SKRect rect, CssCornerRadii radii)
    {
        var factor = 1f;

        void Reduce(float sum, float basis)
        {
            if (sum > 0f && sum > basis)
            {
                factor = Math.Min(factor, basis / sum);
            }
        }

        Reduce(radii.TopLeftX + radii.TopRightX, rect.Width);
        Reduce(radii.BottomLeftX + radii.BottomRightX, rect.Width);
        Reduce(radii.TopLeftY + radii.BottomLeftY, rect.Height);
        Reduce(radii.TopRightY + radii.BottomRightY, rect.Height);

        return factor < 1f
            ? new CssCornerRadii(
                radii.TopLeftX * factor,
                radii.TopLeftY * factor,
                radii.TopRightX * factor,
                radii.TopRightY * factor,
                radii.BottomRightX * factor,
                radii.BottomRightY * factor,
                radii.BottomLeftX * factor,
                radii.BottomLeftY * factor)
            : radii;
    }

    private static bool TrySplitCssShapeKeyword(string value, string keyword, out string before, out string after)
    {
        before = value;
        after = string.Empty;
        var depth = 0;
        var quote = '\0';
        for (var i = 0; i <= value.Length - keyword.Length; i++)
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

            if (depth == 0 &&
                IsCssIdentifierBoundary(value, i - 1) &&
                IsCssIdentifierBoundary(value, i + keyword.Length) &&
                string.Compare(value, i, keyword, 0, keyword.Length, StringComparison.OrdinalIgnoreCase) == 0)
            {
                before = value.Substring(0, i).Trim();
                after = value.Substring(i + keyword.Length).Trim();
                return true;
            }
        }

        return false;
    }

    private static bool TrySplitCssShapeSlash(string value, out string before, out string after)
    {
        before = value;
        after = string.Empty;
        var depth = 0;
        var quote = '\0';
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

            if (depth == 0 && ch == '/')
            {
                before = value.Substring(0, i).Trim();
                after = value.Substring(i + 1).Trim();
                return true;
            }
        }

        return false;
    }

    private static bool IsCssIdentifierBoundary(string value, int index)
    {
        return index < 0 ||
               index >= value.Length ||
               char.IsWhiteSpace(value[index]) ||
               value[index] is ',' or '/';
    }

    private static void AppendInsetShapePath(SKPath path, SKRect rect, CssCornerRadii radii)
    {
        if (radii.IsEmpty)
        {
            path.AddRect(rect);
            return;
        }

        const float arcKappa = 0.552284749831f;

        path.MoveTo(rect.Left + radii.TopLeftX, rect.Top);
        path.LineTo(rect.Right - radii.TopRightX, rect.Top);
        if (radii.TopRightX > 0f && radii.TopRightY > 0f)
        {
            var cx = rect.Right - radii.TopRightX;
            var cy = rect.Top + radii.TopRightY;
            path.CubicTo(
                cx + (arcKappa * radii.TopRightX),
                rect.Top,
                rect.Right,
                cy - (arcKappa * radii.TopRightY),
                rect.Right,
                cy);
        }
        else
        {
            path.LineTo(rect.Right, rect.Top);
        }

        path.LineTo(rect.Right, rect.Bottom - radii.BottomRightY);
        if (radii.BottomRightX > 0f && radii.BottomRightY > 0f)
        {
            var cx = rect.Right - radii.BottomRightX;
            var cy = rect.Bottom - radii.BottomRightY;
            path.CubicTo(
                rect.Right,
                cy + (arcKappa * radii.BottomRightY),
                cx + (arcKappa * radii.BottomRightX),
                rect.Bottom,
                cx,
                rect.Bottom);
        }
        else
        {
            path.LineTo(rect.Right, rect.Bottom);
        }

        path.LineTo(rect.Left + radii.BottomLeftX, rect.Bottom);
        if (radii.BottomLeftX > 0f && radii.BottomLeftY > 0f)
        {
            var cx = rect.Left + radii.BottomLeftX;
            var cy = rect.Bottom - radii.BottomLeftY;
            path.CubicTo(
                cx - (arcKappa * radii.BottomLeftX),
                rect.Bottom,
                rect.Left,
                cy + (arcKappa * radii.BottomLeftY),
                rect.Left,
                cy);
        }
        else
        {
            path.LineTo(rect.Left, rect.Bottom);
        }

        path.LineTo(rect.Left, rect.Top + radii.TopLeftY);
        if (radii.TopLeftX > 0f && radii.TopLeftY > 0f)
        {
            var cx = rect.Left + radii.TopLeftX;
            var cy = rect.Top + radii.TopLeftY;
            path.CubicTo(
                rect.Left,
                cy - (arcKappa * radii.TopLeftY),
                cx - (arcKappa * radii.TopLeftX),
                rect.Top,
                cx,
                rect.Top);
        }
        else
        {
            path.LineTo(rect.Left, rect.Top);
        }

        path.Close();
    }

    private static bool TryParseCircleShape(
        string value,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out float centerX,
        out float centerY,
        out float radius)
    {
        centerX = (viewport.Left + viewport.Right) * 0.5f;
        centerY = (viewport.Top + viewport.Bottom) * 0.5f;
        radius = 0f;
        if (!TryGetCssFunctionArguments(value, "circle", out var arguments))
        {
            return false;
        }

        SplitShapeAtKeyword(arguments, "at", out var radiusPart, out var centerPart);
        if (!TryResolveCssShapeCenter(centerPart, svgTextBase, viewport, assetLoader, ref centerX, ref centerY))
        {
            return false;
        }

        radiusPart = radiusPart.Trim();
        if (string.IsNullOrWhiteSpace(radiusPart))
        {
            radius = GetCircleShapeRadius(centerX, centerY, viewport, closestSide: true);
        }
        else if (radiusPart.Equals("closest-side", StringComparison.OrdinalIgnoreCase))
        {
            radius = GetCircleShapeRadius(centerX, centerY, viewport, closestSide: true);
        }
        else if (radiusPart.Equals("farthest-side", StringComparison.OrdinalIgnoreCase))
        {
            radius = GetCircleShapeRadius(centerX, centerY, viewport, closestSide: false);
        }
        else if (!TryResolveCssShapeLength(radiusPart, svgTextBase, viewport, assetLoader, UnitRenderingType.Other, out radius))
        {
            return false;
        }

        return radius > 0f;
    }

    private static float GetCircleShapeRadius(float centerX, float centerY, SKRect viewport, bool closestSide)
    {
        var left = Math.Abs(centerX - viewport.Left);
        var right = Math.Abs(viewport.Right - centerX);
        var top = Math.Abs(centerY - viewport.Top);
        var bottom = Math.Abs(viewport.Bottom - centerY);
        return closestSide
            ? Math.Min(Math.Min(left, right), Math.Min(top, bottom))
            : Math.Max(Math.Max(left, right), Math.Max(top, bottom));
    }

    private static bool TryParseEllipseShape(
        string value,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SKRect rect)
    {
        rect = SKRect.Empty;
        if (!TryGetCssFunctionArguments(value, "ellipse", out var arguments))
        {
            return false;
        }

        SplitShapeAtKeyword(arguments, "at", out var radiusPart, out var centerPart);
        var centerX = (viewport.Left + viewport.Right) * 0.5f;
        var centerY = (viewport.Top + viewport.Bottom) * 0.5f;
        if (!TryResolveCssShapeCenter(centerPart, svgTextBase, viewport, assetLoader, ref centerX, ref centerY))
        {
            return false;
        }

        var tokens = SplitCssShapeTokens(radiusPart);
        float rx;
        float ry;
        if (tokens.Count == 0)
        {
            rx = GetEllipseShapeRadius(centerX, viewport.Left, viewport.Right, closestSide: true);
            ry = GetEllipseShapeRadius(centerY, viewport.Top, viewport.Bottom, closestSide: true);
        }
        else if (tokens.Count == 1)
        {
            if (!TryResolveCssEllipseRadius(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, centerX, viewport.Left, viewport.Right, out rx) ||
                !TryResolveCssEllipseRadius(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Vertical, centerY, viewport.Top, viewport.Bottom, out ry))
            {
                return false;
            }
        }
        else if (tokens.Count == 2)
        {
            if (!TryResolveCssEllipseRadius(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, centerX, viewport.Left, viewport.Right, out rx) ||
                !TryResolveCssEllipseRadius(tokens[1], svgTextBase, viewport, assetLoader, UnitRenderingType.Vertical, centerY, viewport.Top, viewport.Bottom, out ry))
            {
                return false;
            }
        }
        else
        {
            return false;
        }

        rect = new SKRect(centerX - rx, centerY - ry, centerX + rx, centerY + ry);
        return rect.Width > 0f && rect.Height > 0f;
    }

    private static bool TryResolveCssEllipseRadius(
        string token,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        UnitRenderingType renderingType,
        float center,
        float nearSide,
        float farSide,
        out float radius)
    {
        radius = 0f;
        if (token.Equals("closest-side", StringComparison.OrdinalIgnoreCase))
        {
            radius = GetEllipseShapeRadius(center, nearSide, farSide, closestSide: true);
            return radius > 0f;
        }

        if (token.Equals("farthest-side", StringComparison.OrdinalIgnoreCase))
        {
            radius = GetEllipseShapeRadius(center, nearSide, farSide, closestSide: false);
            return radius > 0f;
        }

        return TryResolveCssShapeLength(token, svgTextBase, viewport, assetLoader, renderingType, out radius) &&
               radius > 0f;
    }

    private static float GetEllipseShapeRadius(float center, float nearSide, float farSide, bool closestSide)
    {
        var nearDistance = Math.Abs(center - nearSide);
        var farDistance = Math.Abs(farSide - center);
        return closestSide
            ? Math.Min(nearDistance, farDistance)
            : Math.Max(nearDistance, farDistance);
    }

    private static bool TryParsePolygonShape(
        string value,
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SKPoint[] points,
        out SKPathFillType fillType)
    {
        points = Array.Empty<SKPoint>();
        fillType = SKPathFillType.Winding;
        if (!TryGetCssFunctionArguments(value, "polygon", out var arguments))
        {
            return false;
        }

        var parts = SplitCssShapeList(arguments);
        var resolvedPoints = new List<SKPoint>(parts.Length);
        var startIndex = 0;
        if (parts.Length > 0)
        {
            if (parts[0].Equals("evenodd", StringComparison.OrdinalIgnoreCase))
            {
                fillType = SKPathFillType.EvenOdd;
                startIndex = 1;
            }
            else if (parts[0].Equals("nonzero", StringComparison.OrdinalIgnoreCase))
            {
                fillType = SKPathFillType.Winding;
                startIndex = 1;
            }
        }

        for (var i = startIndex; i < parts.Length; i++)
        {
            var tokens = SplitCssShapeTokens(parts[i]);
            if (tokens.Count != 2 ||
                !TryResolveCssShapeLength(tokens[0], svgTextBase, viewport, assetLoader, UnitRenderingType.Horizontal, out var x) ||
                !TryResolveCssShapeLength(tokens[1], svgTextBase, viewport, assetLoader, UnitRenderingType.Vertical, out var y))
            {
                return false;
            }

            resolvedPoints.Add(new SKPoint(viewport.Left + x, viewport.Top + y));
        }

        points = resolvedPoints.ToArray();
        return resolvedPoints.Count >= 3;
    }

    private static bool TryGetCssFunctionArguments(string value, string functionName, out string arguments)
    {
        arguments = string.Empty;
        var prefix = functionName + "(";
        if (!value.StartsWith(prefix, StringComparison.OrdinalIgnoreCase) ||
            !value.EndsWith(")", StringComparison.Ordinal))
        {
            return false;
        }

        arguments = value.Substring(prefix.Length, value.Length - prefix.Length - 1).Trim();
        return true;
    }
}
