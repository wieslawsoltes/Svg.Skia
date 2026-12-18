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
    private enum BasicShapeRadiusMode
    {
        Length,
        ClosestSide,
        FarthestSide
    }

    public static ClipPath? CompileClipPath(SvgClipPath svgClipPath, SKRect targetBounds, ISvgAssetLoader assetLoader)
    {
        if (!svgClipPath.PassesConditionalProcessing(DrawAttributes.None))
        {
            return null;
        }

        var clipPath = new ClipPath
        {
            Clip = new ClipPath()
        };

        PopulateClipPath(svgClipPath, targetBounds, assetLoader, new HashSet<SvgService.ReferenceKey>(), clipPath, svgClipPathClipRule: null);
        return HasClipGeometry(clipPath)
            ? clipPath
            : null;
    }

    public static ClipPath? CompileBasicShapeClipPath(SvgElement svgElement, SKRect targetBounds, SKRect viewport)
    {
        if (!TryGetBasicShapeClipPathValue(svgElement, out var clipPathValue))
        {
            return null;
        }

        return TryCreateBasicShapePath(svgElement, clipPathValue, targetBounds, viewport, out var path) && path is not null
            ? new ClipPath
            {
                Clips = new List<PathClip>
                {
                    new()
                    {
                        Path = path,
                        Transform = SKMatrix.CreateIdentity()
                    }
                }
            }
            : null;
    }

    internal static bool HasBasicShapeClipPath(SvgElement svgElement)
    {
        return TryGetBasicShapeClipPathValue(svgElement, out _);
    }

    private static void PopulateClipPath(
        SvgClipPath svgClipPath,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath,
        SvgClipRule? svgClipPathClipRule)
    {
        using var processingScope = SvgProcessingLimits.Enter("clip path processing");
        PopulateClipPathReference(svgClipPath, targetBounds, assetLoader, uris, clipPath);

        var clipRule = GetSvgClipRule(svgClipPath) ?? svgClipPathClipRule;
        PopulateClipChildren(svgClipPath.Children, targetBounds, assetLoader, uris, clipPath, clipRule);

        var transform = SKMatrix.CreateIdentity();
        if (svgClipPath.ClipPathUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            transform = transform.PostConcat(SKMatrix.CreateScale(targetBounds.Width, targetBounds.Height));
            transform = transform.PostConcat(SKMatrix.CreateTranslation(targetBounds.Left, targetBounds.Top));
        }

        transform = transform.PostConcat(TransformsService.ToMatrix(svgClipPath.Transforms, svgClipPath, targetBounds, targetBounds));
        clipPath.Transform = transform;

        if (clipPath.Clips is { Count: 0 } && !HasClipGeometry(clipPath.Clip))
        {
            clipPath.Clips.Add(new PathClip
            {
                Path = new SKPath(),
                Transform = SKMatrix.CreateIdentity()
            });
        }
    }

    private static void PopulateClipPathReference(
        SvgClipPath svgClipPath,
        SKRect targetBounds,
        ISvgAssetLoader assetLoader,
        HashSet<SvgService.ReferenceKey> uris,
        ClipPath clipPath)
    {
        if (clipPath.Clip is null)
        {
            clipPath.Clip = new ClipPath();
        }

        var referenceUri = GetReferenceUri(svgClipPath, "clip-path");
        if (referenceUri is not null && !uris.Add(SvgService.GetReferenceKey(referenceUri, svgClipPath)))
        {
            return;
        }

        var referencedClipPath = referenceUri is null
            ? null
            : SvgService.GetReference<SvgClipPath>(svgClipPath, referenceUri);
        if (referencedClipPath?.Children is null ||
            !referencedClipPath.PassesConditionalProcessing(DrawAttributes.None))
        {
            return;
        }

        PopulateClipPath(referencedClipPath, targetBounds, assetLoader, uris, clipPath.Clip, svgClipPathClipRule: null);

        var transform = SKMatrix.CreateIdentity();
        if (referencedClipPath.ClipPathUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            transform = transform.PostConcat(SKMatrix.CreateScale(targetBounds.Width, targetBounds.Height));
            transform = transform.PostConcat(SKMatrix.CreateTranslation(targetBounds.Left, targetBounds.Top));
        }

        transform = transform.PostConcat(TransformsService.ToMatrix(referencedClipPath.Transforms, referencedClipPath, targetBounds, targetBounds));
        clipPath.Clip.Transform = transform;
    }

    private static Uri? GetReferenceUri(SvgElement element, string name)
    {
        if ((!element.TryGetOwnCascadedStyleValue(name, out var value) &&
             !element.TryGetAttribute(name, out value)) ||
            string.IsNullOrWhiteSpace(value))
        {
            return null;
        }

        var normalizedValue = value.Trim();
        if (string.Equals(normalizedValue, "none", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(normalizedValue, "inherit", StringComparison.OrdinalIgnoreCase))
        {
            return null;
        }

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

        return string.IsNullOrWhiteSpace(normalizedValue)
            ? null
            : new Uri(normalizedValue, UriKind.RelativeOrAbsolute);
    }

    private static bool TryGetBasicShapeClipPathValue(SvgElement element, out string value)
    {
        value = string.Empty;
        if (!TryGetRawClipPathValue(element, out var rawValue) ||
            !TryGetTrimmedRange(rawValue, out var start, out var length) ||
            IsCssWideClipPathValue(rawValue, start, length) ||
            IsUrlClipPathValue(rawValue, start, length) ||
            !StartsWithBasicShapeFunction(rawValue, start, length))
        {
            return false;
        }

        value = start == 0 && length == rawValue.Length
            ? rawValue
            : rawValue.Substring(start, length);
        return true;
    }

    private static bool TryGetRawClipPathValue(SvgElement element, out string value)
    {
        if (element.TryGetOwnCascadedStyleValue("clip-path", out value) ||
            element.TryGetAttribute("clip-path", out value))
        {
            return !string.IsNullOrEmpty(value);
        }

        value = string.Empty;
        return false;
    }

    private static bool TryGetTrimmedRange(string value, out int start, out int length)
    {
        start = 0;
        var end = value.Length - 1;

        while (start <= end && char.IsWhiteSpace(value[start]))
        {
            start++;
        }

        while (end >= start && char.IsWhiteSpace(value[end]))
        {
            end--;
        }

        length = end - start + 1;
        return length > 0;
    }

    private static bool IsCssWideClipPathValue(string value, int start, int length)
    {
        return EqualsRange(value, start, length, "none") ||
               EqualsRange(value, start, length, "inherit") ||
               EqualsRange(value, start, length, "initial") ||
               EqualsRange(value, start, length, "unset");
    }

    private static bool IsUrlClipPathValue(string value, int start, int length)
    {
        return StartsWithRange(value, start, length, "url(") ||
               value[start] == '#';
    }

    private static bool StartsWithBasicShapeFunction(string value, int start, int length)
    {
        return StartsWithRange(value, start, length, "circle(") ||
               StartsWithRange(value, start, length, "ellipse(") ||
               StartsWithRange(value, start, length, "inset(") ||
               StartsWithRange(value, start, length, "polygon(") ||
               StartsWithRange(value, start, length, "path(");
    }

    private static bool EqualsRange(string value, int start, int length, string expected)
    {
        return length == expected.Length &&
               string.Compare(value, start, expected, 0, expected.Length, StringComparison.OrdinalIgnoreCase) == 0;
    }

    private static bool StartsWithRange(string value, int start, int length, string expected)
    {
        return length >= expected.Length &&
               string.Compare(value, start, expected, 0, expected.Length, StringComparison.OrdinalIgnoreCase) == 0;
    }

    private static bool TryCreateBasicShapePath(
        SvgElement svgElement,
        string clipPathValue,
        SKRect targetBounds,
        SKRect viewport,
        out SKPath? path)
    {
        path = null;
        if (!TrySplitBasicShape(clipPathValue, out var shapeName, out var arguments, out var geometryBox))
        {
            return false;
        }

        var referenceBox = ResolveBasicShapeReferenceBox(svgElement, targetBounds, viewport, geometryBox);
        if (referenceBox.Width <= 0f || referenceBox.Height <= 0f)
        {
            return false;
        }

        return shapeName switch
        {
            "circle" => TryCreateCircleClipPath(svgElement, arguments, referenceBox, out path),
            "ellipse" => TryCreateEllipseClipPath(svgElement, arguments, referenceBox, out path),
            "inset" => TryCreateInsetClipPath(svgElement, arguments, referenceBox, out path),
            "polygon" => TryCreatePolygonClipPath(svgElement, arguments, referenceBox, out path),
            "path" => TryCreatePathClipPath(arguments, out path),
            _ => false
        };
    }

    private static bool TrySplitBasicShape(string value, out string shapeName, out string arguments, out string? geometryBox)
    {
        shapeName = string.Empty;
        arguments = string.Empty;
        geometryBox = null;

        var openParen = value.IndexOf('(');
        if (openParen <= 0)
        {
            return false;
        }

        var closeParen = FindMatchingParen(value, openParen);
        if (closeParen <= openParen)
        {
            return false;
        }

        shapeName = value.Substring(0, openParen).Trim().ToLowerInvariant();
        arguments = value.Substring(openParen + 1, closeParen - openParen - 1).Trim();

        if (TryGetFirstToken(value, closeParen + 1, out var tokenStart, out var tokenLength))
        {
            geometryBox = value.Substring(tokenStart, tokenLength);
        }

        return shapeName.Length > 0;
    }

    private static int FindMatchingParen(string value, int openParen)
    {
        var depth = 0;
        var quote = '\0';
        for (var i = openParen; i < value.Length; i++)
        {
            var c = value[i];
            if (quote != '\0')
            {
                if (c == quote)
                {
                    quote = '\0';
                }
                continue;
            }

            if (c is '\'' or '"')
            {
                quote = c;
                continue;
            }

            if (c == '(')
            {
                depth++;
                continue;
            }

            if (c == ')' && --depth == 0)
            {
                return i;
            }
        }

        return -1;
    }

    private static SKRect ResolveBasicShapeReferenceBox(SvgElement svgElement, SKRect targetBounds, SKRect viewport, string? geometryBox)
    {
        if (geometryBox is not null && string.Equals(geometryBox, "view-box", StringComparison.OrdinalIgnoreCase))
        {
            return viewport.Width > 0f && viewport.Height > 0f ? viewport : targetBounds;
        }

        if (geometryBox is not null &&
            string.Equals(geometryBox, "stroke-box", StringComparison.OrdinalIgnoreCase) &&
            svgElement is SvgVisualElement visualElement &&
            SvgScenePaintingService.IsValidStroke(visualElement, targetBounds))
        {
            var strokeWidth = visualElement.StrokeWidth.ToDeviceValue(UnitRenderingType.Other, visualElement, targetBounds);
            var inflation = Math.Max(0f, strokeWidth / 2f);
            return new SKRect(
                targetBounds.Left - inflation,
                targetBounds.Top - inflation,
                targetBounds.Right + inflation,
                targetBounds.Bottom + inflation);
        }

        return targetBounds;
    }

    private static bool TryCreateCircleClipPath(SvgElement owner, string arguments, SKRect referenceBox, out SKPath? path)
    {
        path = null;
        var centerX = referenceBox.Left + (referenceBox.Width / 2f);
        var centerY = referenceBox.Top + (referenceBox.Height / 2f);
        var radius = 0f;
        var radiusMode = BasicShapeRadiusMode.ClosestSide;

        if (!string.IsNullOrWhiteSpace(arguments))
        {
            var atIndex = IndexOfAtKeyword(arguments);
            var radiusText = atIndex >= 0 ? arguments.Substring(0, atIndex).Trim() : arguments.Trim();
            var centerText = atIndex >= 0 ? arguments.Substring(atIndex + 2).Trim() : string.Empty;

            if (radiusText.Length > 0)
            {
                if (string.Equals(radiusText, "closest-side", StringComparison.OrdinalIgnoreCase))
                {
                    radiusMode = BasicShapeRadiusMode.ClosestSide;
                }
                else if (string.Equals(radiusText, "farthest-side", StringComparison.OrdinalIgnoreCase))
                {
                    radiusMode = BasicShapeRadiusMode.FarthestSide;
                }
                else if (!TryResolveLength(radiusText, owner, referenceBox, UnitRenderingType.Other, out radius))
                {
                    return false;
                }
                else
                {
                    radiusMode = BasicShapeRadiusMode.Length;
                }
            }

            if (centerText.Length > 0 && !TryResolveShapePosition(centerText, owner, referenceBox, out centerX, out centerY))
            {
                return false;
            }
        }

        if (radiusMode != BasicShapeRadiusMode.Length)
        {
            radius = ResolveCircleRadiusKeyword(radiusMode, centerX, centerY, referenceBox);
        }

        if (radius <= 0f)
        {
            return false;
        }

        path = new SKPath { FillType = SKPathFillType.Winding };
        path.AddOval(SKRect.Create(centerX - radius, centerY - radius, radius + radius, radius + radius));
        return true;
    }

    private static bool TryCreateEllipseClipPath(SvgElement owner, string arguments, SKRect referenceBox, out SKPath? path)
    {
        path = null;
        var centerX = referenceBox.Left + (referenceBox.Width / 2f);
        var centerY = referenceBox.Top + (referenceBox.Height / 2f);
        var rx = 0f;
        var ry = 0f;
        var rxMode = BasicShapeRadiusMode.ClosestSide;
        var ryMode = BasicShapeRadiusMode.ClosestSide;

        if (!string.IsNullOrWhiteSpace(arguments))
        {
            var atIndex = IndexOfAtKeyword(arguments);
            var radiusText = atIndex >= 0 ? arguments.Substring(0, atIndex).Trim() : arguments.Trim();
            var centerText = atIndex >= 0 ? arguments.Substring(atIndex + 2).Trim() : string.Empty;
            if (radiusText.Length > 0)
            {
                var radiusTokens = SplitShapeTokens(radiusText);
                if (radiusTokens.Length > 0)
                {
                    if (!TryResolveEllipseRadius(radiusTokens[0], owner, referenceBox, UnitRenderingType.Horizontal, out rx, out rxMode))
                    {
                        return false;
                    }

                    var ryToken = radiusTokens.Length > 1 ? radiusTokens[1] : radiusTokens[0];
                    if (!TryResolveEllipseRadius(ryToken, owner, referenceBox, UnitRenderingType.Vertical, out ry, out ryMode))
                    {
                        return false;
                    }
                }
            }

            if (centerText.Length > 0 && !TryResolveShapePosition(centerText, owner, referenceBox, out centerX, out centerY))
            {
                return false;
            }
        }

        if (rxMode != BasicShapeRadiusMode.Length)
        {
            rx = ResolveEllipseRadiusKeyword(rxMode, centerX, referenceBox.Left, referenceBox.Right);
        }

        if (ryMode != BasicShapeRadiusMode.Length)
        {
            ry = ResolveEllipseRadiusKeyword(ryMode, centerY, referenceBox.Top, referenceBox.Bottom);
        }

        if (rx <= 0f || ry <= 0f)
        {
            return false;
        }

        path = new SKPath { FillType = SKPathFillType.Winding };
        path.AddOval(SKRect.Create(centerX - rx, centerY - ry, rx + rx, ry + ry));
        return true;
    }

    private static bool TryResolveEllipseRadius(
        string token,
        SvgElement owner,
        SKRect referenceBox,
        UnitRenderingType renderType,
        out float radius,
        out BasicShapeRadiusMode radiusMode)
    {
        radius = 0f;
        radiusMode = BasicShapeRadiusMode.Length;

        if (string.Equals(token, "closest-side", StringComparison.OrdinalIgnoreCase))
        {
            radiusMode = BasicShapeRadiusMode.ClosestSide;
            return true;
        }

        if (string.Equals(token, "farthest-side", StringComparison.OrdinalIgnoreCase))
        {
            radiusMode = BasicShapeRadiusMode.FarthestSide;
            return true;
        }

        return TryResolveLength(token, owner, referenceBox, renderType, out radius);
    }

    private static float ResolveCircleRadiusKeyword(BasicShapeRadiusMode radiusMode, float centerX, float centerY, SKRect referenceBox)
    {
        var left = Math.Abs(centerX - referenceBox.Left);
        var right = Math.Abs(referenceBox.Right - centerX);
        var top = Math.Abs(centerY - referenceBox.Top);
        var bottom = Math.Abs(referenceBox.Bottom - centerY);

        return radiusMode == BasicShapeRadiusMode.FarthestSide
            ? Math.Max(Math.Max(left, right), Math.Max(top, bottom))
            : Math.Min(Math.Min(left, right), Math.Min(top, bottom));
    }

    private static float ResolveEllipseRadiusKeyword(BasicShapeRadiusMode radiusMode, float center, float start, float end)
    {
        var startDistance = Math.Abs(center - start);
        var endDistance = Math.Abs(end - center);

        return radiusMode == BasicShapeRadiusMode.FarthestSide
            ? Math.Max(startDistance, endDistance)
            : Math.Min(startDistance, endDistance);
    }

    private static bool TryCreateInsetClipPath(SvgElement owner, string arguments, SKRect referenceBox, out SKPath? path)
    {
        path = null;
        var roundIndex = arguments.IndexOf("round", StringComparison.OrdinalIgnoreCase);
        var insetText = roundIndex >= 0 ? arguments.Substring(0, roundIndex).Trim() : arguments.Trim();
        var tokens = SplitShapeTokens(insetText);
        if (tokens.Length == 0 || tokens.Length > 4)
        {
            return false;
        }

        if (!TryResolveLength(tokens[0], owner, referenceBox, UnitRenderingType.Vertical, out var top))
        {
            return false;
        }

        var rightToken = tokens.Length > 1 ? tokens[1] : tokens[0];
        var bottomToken = tokens.Length > 2 ? tokens[2] : tokens[0];
        var leftToken = tokens.Length > 3 ? tokens[3] : rightToken;

        if (!TryResolveLength(rightToken, owner, referenceBox, UnitRenderingType.Horizontal, out var right) ||
            !TryResolveLength(bottomToken, owner, referenceBox, UnitRenderingType.Vertical, out var bottom) ||
            !TryResolveLength(leftToken, owner, referenceBox, UnitRenderingType.Horizontal, out var left))
        {
            return false;
        }

        var rect = new SKRect(
            referenceBox.Left + left,
            referenceBox.Top + top,
            referenceBox.Right - right,
            referenceBox.Bottom - bottom);
        if (rect.Width <= 0f || rect.Height <= 0f)
        {
            return false;
        }

        var radii = new float[8];
        if (roundIndex >= 0 &&
            !TryResolveInsetRadii(owner, arguments.Substring(roundIndex + "round".Length), referenceBox, rect, radii))
        {
            return false;
        }

        path = new SKPath { FillType = SKPathFillType.Winding };
        AddInsetRoundRect(path, rect, radii);
        return true;
    }

    // CSS Shapes 1 inset(): `round <border-radius>`, i.e. one to four horizontal radii, optionally
    // followed by `/` and one to four vertical radii, expanded like border-radius and scaled down
    // together when adjacent radii exceed the box (CSS Backgrounds 3 §5.5).
    private static bool TryResolveInsetRadii(SvgElement owner, string text, SKRect referenceBox, SKRect rect, float[] radii)
    {
        var slashIndex = text.IndexOf('/');
        var horizontalText = slashIndex >= 0 ? text.Substring(0, slashIndex) : text;
        var verticalText = slashIndex >= 0 ? text.Substring(slashIndex + 1) : text;
        if (!TryResolveCornerRadii(owner, horizontalText, referenceBox, UnitRenderingType.Horizontal, radii, 0) ||
            !TryResolveCornerRadii(owner, verticalText, referenceBox, UnitRenderingType.Vertical, radii, 1))
        {
            return false;
        }

        var factor = 1f;
        ReduceRadiusFactor(ref factor, radii[0] + radii[2], rect.Width);
        ReduceRadiusFactor(ref factor, radii[6] + radii[4], rect.Width);
        ReduceRadiusFactor(ref factor, radii[1] + radii[7], rect.Height);
        ReduceRadiusFactor(ref factor, radii[3] + radii[5], rect.Height);
        if (factor < 1f)
        {
            for (var i = 0; i < radii.Length; i++)
            {
                radii[i] *= factor;
            }
        }

        return true;
    }

    // Fills radii[offset], radii[offset + 2], ... for top-left, top-right, bottom-right, bottom-left.
    private static bool TryResolveCornerRadii(SvgElement owner, string text, SKRect referenceBox, UnitRenderingType renderType, float[] radii, int offset)
    {
        var tokens = SplitShapeTokens(text);
        if (tokens.Length is < 1 or > 4)
        {
            return false;
        }

        var values = new float[tokens.Length];
        for (var i = 0; i < tokens.Length; i++)
        {
            if (!TryResolveLength(tokens[i], owner, referenceBox, renderType, out values[i]) || values[i] < 0f)
            {
                return false;
            }
        }

        radii[offset] = values[0];
        radii[offset + 2] = values.Length >= 2 ? values[1] : values[0];
        radii[offset + 4] = values.Length >= 3 ? values[2] : values[0];
        radii[offset + 6] = values.Length >= 4 ? values[3] : radii[offset + 2];
        return true;
    }

    private static void ReduceRadiusFactor(ref float factor, float sum, float available)
    {
        if (sum > 0f && sum > available)
        {
            factor = Math.Min(factor, available / sum);
        }
    }

    private static void AddInsetRoundRect(SKPath path, SKRect rect, float[] radii)
    {
        var uniform = true;
        for (var i = 2; i < radii.Length; i++)
        {
            if (radii[i] != radii[i % 2])
            {
                uniform = false;
                break;
            }
        }

        if (uniform)
        {
            if (radii[0] <= 0f || radii[1] <= 0f)
            {
                path.AddRect(rect);
            }
            else
            {
                path.AddRoundRect(rect, radii[0], radii[1]);
            }

            return;
        }

        // Quarter ellipses approximated by cubic Béziers.
        const float k = 0.5522848f;
        float tlx = radii[0], tly = radii[1], trx = radii[2], tr_y = radii[3];
        float brx = radii[4], bry = radii[5], blx = radii[6], bly = radii[7];
        path.MoveTo(rect.Left + tlx, rect.Top);
        path.LineTo(rect.Right - trx, rect.Top);
        path.CubicTo(rect.Right - trx + (k * trx), rect.Top, rect.Right, rect.Top + tr_y - (k * tr_y), rect.Right, rect.Top + tr_y);
        path.LineTo(rect.Right, rect.Bottom - bry);
        path.CubicTo(rect.Right, rect.Bottom - bry + (k * bry), rect.Right - brx + (k * brx), rect.Bottom, rect.Right - brx, rect.Bottom);
        path.LineTo(rect.Left + blx, rect.Bottom);
        path.CubicTo(rect.Left + blx - (k * blx), rect.Bottom, rect.Left, rect.Bottom - bly + (k * bly), rect.Left, rect.Bottom - bly);
        path.LineTo(rect.Left, rect.Top + tly);
        path.CubicTo(rect.Left, rect.Top + tly - (k * tly), rect.Left + tlx - (k * tlx), rect.Top, rect.Left + tlx, rect.Top);
        path.Close();
    }
}
