// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
//#define USE_DISPOSE_TYPEFACE
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using ShimSkiaSharp;

namespace Svg.CodeGen.Skia;

public static partial class SkiaCSharpModelExtensions
{
    private static string s_srgbLinear = "SKColorSpace.CreateRgb(SKColorSpaceTransferFn.Linear, SKColorSpaceXyz.Srgb)";

    private static string s_srgb = "SKColorSpace.CreateRgb(SKColorSpaceTransferFn.Srgb, SKColorSpaceXyz.Srgb)";

    private static readonly CultureInfo s_ci = CultureInfo.InvariantCulture;

    private static readonly char[] s_fontFamilyTrim = { '\'' };

    public static string ToBoolString(this bool value) => value ? "true" : "false";

    public static string ToByteString(this byte value)
    {
        return value.ToString(s_ci);
    }

    public static string ToIntString(this int value)
    {
        return value.ToString(s_ci);
    }

    public static string ToFloatString(this float value)
    {
        if (float.IsNaN(value))
        {
            return "float.NaN";
        }
        if (float.IsNegativeInfinity(value))
        {
            return "float.NegativeInfinity";
        }
        if (float.IsPositiveInfinity(value))
        {
            return "float.PositiveInfinity";
        }
        return string.Concat(value.ToString(s_ci), "f");
    }

    private static string? EspaceString(string? text)
    {
        return text is null ? null : EscapeCSharpStringLiteral(text);
    }

    /// <summary>
    /// Escapes text for a regular C# string literal: backslashes, quotes and every character that
    /// may not appear in a regular literal (controls and line terminators) are written as escapes,
    /// so the emitted literal always ends at the closing quote the generator writes.
    /// </summary>
    internal static string EscapeCSharpStringLiteral(string text)
    {
        StringBuilder? sb = null;
        for (var i = 0; i < text.Length; i++)
        {
            var ch = text[i];
            string? escape = ch switch
            {
                '\\' => "\\\\",
                '"' => "\\\"",
                '\0' => "\\0",
                '\a' => "\\a",
                '\b' => "\\b",
                '\f' => "\\f",
                '\n' => "\\n",
                '\r' => "\\r",
                '\t' => "\\t",
                '\v' => "\\v",
                _ when ch < ' ' || ch == '\u007F' || ch == '\u0085' || ch == '\u2028' || ch == '\u2029'
                    => "\\u" + ((int)ch).ToString("X4", s_ci),
                _ => null
            };

            if (escape is null)
            {
                sb?.Append(ch);
                continue;
            }

            sb ??= new StringBuilder(text.Length + 8).Append(text, 0, i);
            sb.Append(escape);
        }

        return sb?.ToString() ?? text;
    }

    public static StringBuilder ToByteArray(this byte[] array)
    {
        // Each byte is 1 to 3 chars. Add trailing comma and space, then 5 char is expected for each byte in the array.
        // Around the bytes are 15 constant chars, plus an unknown array size - let's do 7 for good measure.
        var sb = new StringBuilder("new byte[", array.Length * 5 + 22).AppendFormat(s_ci, "{0}] {{ ", array.Length);

        for (int i = 0; i < array.Length; i++)
        {
            sb.AppendFormat(s_ci, "{0}, ", array[i]); // C# allows trailing , on end element
        }

        sb.Append(" }");

        return sb;
    }

    public static StringBuilder ToFloatArray(this float[] array)
    {
        var sb = new StringBuilder("new float[").AppendFormat(s_ci, "{0}] {{ ", array.Length);

        for (int i = 0; i < array.Length; i++)
        {
            sb.Append(array[i].ToFloatString()).Append(", "); // C# allows trailing , on end element
        }

        sb.Append(" }");

        return sb;
    }

    public static StringBuilder ToStringArray(this string[] array)
    {
        var sb = new StringBuilder("new string[").AppendFormat(s_ci, "{0}] {{ ", array.Length);

        for (int i = 0; i < array.Length; i++)
        {
            sb.AppendFormat(s_ci, "@\"{0}\", ", array[i].Replace("\"", "\"\"")); // C# allows trailing , on end element
        }

        sb.Append(" }");

        return sb;
    }

    private static string ToGradientColorPositions(float[]? array)
    {
        if (array is null || array.Any(static value => float.IsNaN(value) || float.IsNegativeInfinity(value) || float.IsPositiveInfinity(value)))
        {
            return "null";
        }

        return array.ToFloatArray().ToString();
    }

    public static string ToSKPoint(this SKPoint point)
    {
        return $"new SKPoint({point.X.ToFloatString()}, {point.Y.ToFloatString()})";
    }

    public static string ToSKPoint3(this SKPoint3 point3)
    {
        return $"new SKPoint3({point3.X.ToFloatString()}, {point3.Y.ToFloatString()}, {point3.Z.ToFloatString()})";
    }

    public static string ToSKPoints(this IList<SKPoint> points)
    {
        var result = $"new SKPoint[{points.Count}] {{ ";

        for (int i = 0; i < points.Count; i++)
        {
            result += points[i].ToSKPoint();

            if (points.Count > 0 && i < points.Count - 1)
            {
                result += $", ";
            }
        }

        result += $" }}";

        return result;
    }

    public static string ToSKPointI(this SKPointI pointI)
    {
        return $"new SKPointI({pointI.X.ToIntString()}, {pointI.Y.ToIntString()})";
    }

    public static string ToSKSize(this SKSize size)
    {
        return $"new SKSize({size.Width.ToFloatString()}, {size.Height.ToFloatString()})";
    }

    public static string ToSKSizeI(this SKSizeI sizeI)
    {
        return $"new SKSizeI({sizeI.Width.ToIntString()}, {sizeI.Height.ToIntString()})";
    }

    public static string ToSKRect(this SKRect rect)
    {
        return $"new SKRect({rect.Left.ToFloatString()}, {rect.Top.ToFloatString()}, {rect.Right.ToFloatString()}, {rect.Bottom.ToFloatString()})";
    }

    public static string ToSKMatrix(this SKMatrix matrix)
    {
        return $"new SKMatrix({matrix.ScaleX.ToFloatString()}, {matrix.SkewX.ToFloatString()}, {matrix.TransX.ToFloatString()}, {matrix.SkewY.ToFloatString()}, {matrix.ScaleY.ToFloatString()}, {matrix.TransY.ToFloatString()}, {matrix.Persp0.ToFloatString()}, {matrix.Persp1.ToFloatString()}, {matrix.Persp2.ToFloatString()})";
    }

    public static void ToSKImage(this SKImage image, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterImage = counter.Image;

        if (image.Data is null)
        {
            sb.AppendLine($"{indent}var {counter.ImageVarName}{counterImage} = default(SKImage);");
            return;
        }

        sb.Append($"{indent}var {counter.ImageVarName}{counterImage} = ");
        sb.AppendLine($"SKImage.FromEncodedData({image.Data.ToByteArray()});");
    }

    public static string ToSKPaintStyle(this SKPaintStyle paintStyle)
    {
        switch (paintStyle)
        {
            default:
            case SKPaintStyle.Fill:
                return "SKPaintStyle.Fill";
            case SKPaintStyle.Stroke:
                return "SKPaintStyle.Stroke";
            case SKPaintStyle.StrokeAndFill:
                return "SKPaintStyle.StrokeAndFill";
        }
    }

    public static string ToSKStrokeCap(this SKStrokeCap strokeCap)
    {
        switch (strokeCap)
        {
            default:
            case SKStrokeCap.Butt:
                return "SKStrokeCap.Butt";
            case SKStrokeCap.Round:
                return "SKStrokeCap.Round";
            case SKStrokeCap.Square:
                return "SKStrokeCap.Square";
        }
    }

    public static string ToSKStrokeJoin(this SKStrokeJoin strokeJoin)
    {
        switch (strokeJoin)
        {
            default:
            case SKStrokeJoin.Miter:
                return "SKStrokeJoin.Miter";
            case SKStrokeJoin.Round:
                return "SKStrokeJoin.Round";
            case SKStrokeJoin.Bevel:
                return "SKStrokeJoin.Bevel";
        }
    }

    public static string ToSKTextAlign(this SKTextAlign textAlign)
    {
        switch (textAlign)
        {
            default:
            case SKTextAlign.Left:
                return "SKTextAlign.Left";
            case SKTextAlign.Center:
                return "SKTextAlign.Center";
            case SKTextAlign.Right:
                return "SKTextAlign.Right";
        }
    }

    public static string ToSKTextEncoding(this SKTextEncoding textEncoding)
    {
        switch (textEncoding)
        {
            default:
            case SKTextEncoding.Utf8:
                return "SKTextEncoding.Utf8";
            case SKTextEncoding.Utf16:
                return "SKTextEncoding.Utf16";
            case SKTextEncoding.Utf32:
                return "SKTextEncoding.Utf32";
            case SKTextEncoding.GlyphId:
                return "SKTextEncoding.GlyphId";
        }
    }

    public static string ToSKFontEdging(this SKFontEdging edging)
    {
        switch (edging)
        {
            default:
            case SKFontEdging.Antialias:
                return "SKFontEdging.Antialias";
            case SKFontEdging.Alias:
                return "SKFontEdging.Alias";
            case SKFontEdging.SubpixelAntialias:
                return "SKFontEdging.SubpixelAntialias";
        }
    }

    public static string ToSKFontStyleWeight(this SKFontStyleWeight fontStyleWeight)
    {
        switch (fontStyleWeight)
        {
            default:
            case SKFontStyleWeight.Invisible:
                return "SKFontStyleWeight.Invisible";
            case SKFontStyleWeight.Thin:
                return "SKFontStyleWeight.Thin";
            case SKFontStyleWeight.ExtraLight:
                return "SKFontStyleWeight.ExtraLight";
            case SKFontStyleWeight.Light:
                return "SKFontStyleWeight.Light";
            case SKFontStyleWeight.Normal:
                return "SKFontStyleWeight.Normal";
            case SKFontStyleWeight.Medium:
                return "SKFontStyleWeight.Medium";
            case SKFontStyleWeight.SemiBold:
                return "SKFontStyleWeight.SemiBold";
            case SKFontStyleWeight.Bold:
                return "SKFontStyleWeight.Bold";
            case SKFontStyleWeight.ExtraBold:
                return "SKFontStyleWeight.ExtraBold";
            case SKFontStyleWeight.Black:
                return "SKFontStyleWeight.Black";
            case SKFontStyleWeight.ExtraBlack:
                return "SKFontStyleWeight.ExtraBlack";
        }
    }

    public static string ToSKFontStyleWidth(this SKFontStyleWidth fontStyleWidth)
    {
        switch (fontStyleWidth)
        {
            default:
            case SKFontStyleWidth.UltraCondensed:
                return "SKFontStyleWidth.UltraCondensed";
            case SKFontStyleWidth.ExtraCondensed:
                return "SKFontStyleWidth.ExtraCondensed";
            case SKFontStyleWidth.Condensed:
                return "SKFontStyleWidth.Condensed";
            case SKFontStyleWidth.SemiCondensed:
                return "SKFontStyleWidth.SemiCondensed";
            case SKFontStyleWidth.Normal:
                return "SKFontStyleWidth.Normal";
            case SKFontStyleWidth.SemiExpanded:
                return "SKFontStyleWidth.SemiExpanded";
            case SKFontStyleWidth.Expanded:
                return "SKFontStyleWidth.Expanded";
            case SKFontStyleWidth.ExtraExpanded:
                return "SKFontStyleWidth.ExtraExpanded";
            case SKFontStyleWidth.UltraExpanded:
                return "SKFontStyleWidth.UltraExpanded";
        }
    }

    public static string ToSKFontStyleSlant(this SKFontStyleSlant fontStyleSlant)
    {
        switch (fontStyleSlant)
        {
            default:
            case SKFontStyleSlant.Upright:
                return "SKFontStyleSlant.Upright";
            case SKFontStyleSlant.Italic:
                return "SKFontStyleSlant.Italic";
            case SKFontStyleSlant.Oblique:
                return "SKFontStyleSlant.Oblique";
        }
    }

    public static void ToSKTypeface(this SKTypeface? typeface, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterTypeface = counter.Typeface;

        if (typeface is null || typeface.FamilyName is null)
        {
            sb.AppendLine($"{indent}var {counter.TypefaceVarName}{counterTypeface} = SKTypeface.Default;");
            return;
        }

        var fontFamily = typeface.FamilyName;
        var fontWeight = typeface.FontWeight.ToSKFontStyleWeight();
        var fontWidth = typeface.FontWidth.ToSKFontStyleWidth();
        var fontStyle = typeface.FontSlant.ToSKFontStyleSlant();

        var fontFamilyNames = fontFamily?.Split(',')?.Select(x => x.Trim().Trim(s_fontFamilyTrim))?.ToArray();
        if (fontFamilyNames is null || fontFamilyNames.Length == 0)
        {
            sb.AppendLine($"{indent}var {counter.TypefaceVarName}{counterTypeface} = SKTypeface.Default;");
            return;
        }

        sb.AppendLine($"{indent}var {counter.TypefaceVarName}{counterTypeface} = default(SKTypeface);");
        sb.AppendLine($"{indent}var fontFamilyNames{counterTypeface} = {fontFamilyNames?.ToStringArray()};");
        sb.AppendLine($"{indent}var defaultName{counterTypeface} = SKTypeface.Default.FamilyName;");
        sb.AppendLine($"{indent}var {counter.FontManagerVarName}{counterTypeface} = SKFontManager.Default;");
        sb.AppendLine($"{indent}var {counter.FontStyleVarName}{counterTypeface} = new SKFontStyle({fontWeight}, {fontWidth}, {fontStyle});");
        sb.AppendLine($"{indent}foreach (var fontFamilyName{counterTypeface} in fontFamilyNames{counterTypeface})");
        sb.AppendLine($"{indent}{{");
        sb.AppendLine($"{indent}    var {counter.FontStyleSetVarName}{counterTypeface} = {counter.FontManagerVarName}{counterTypeface}.GetFontStyles(fontFamilyName{counterTypeface});");
        sb.AppendLine($"{indent}    if ({counter.FontStyleSetVarName}{counterTypeface}.Count > 0)");
        sb.AppendLine($"{indent}    {{");
        sb.AppendLine($"{indent}        {counter.TypefaceVarName}{counterTypeface} = {counter.FontManagerVarName}{counterTypeface}.MatchFamily(fontFamilyName{counterTypeface}, {counter.FontStyleVarName}{counterTypeface});");
        sb.AppendLine($"{indent}        if ({counter.TypefaceVarName}{counterTypeface} is {{ }})");
        sb.AppendLine($"{indent}        {{");
        sb.AppendLine($"{indent}            if (!defaultName{counterTypeface}.Equals(fontFamilyName{counterTypeface}, StringComparison.Ordinal)");
        sb.AppendLine($"{indent}                && defaultName{counterTypeface}.Equals({counter.TypefaceVarName}{counterTypeface}.FamilyName, StringComparison.Ordinal))");
        sb.AppendLine($"{indent}            {{");
#if USE_DISPOSE_TYPEFACE
            sb.AppendLine($"{indent}                {counter.TypefaceVarName}{counterTypeface}?.Dispose();");  
#endif
        sb.AppendLine($"{indent}                {counter.TypefaceVarName}{counterTypeface} = null;");
        sb.AppendLine($"{indent}                continue;");
        sb.AppendLine($"{indent}            }}");
        sb.AppendLine($"{indent}            break;");
        sb.AppendLine($"{indent}        }}");
        sb.AppendLine($"{indent}    }}");
        sb.AppendLine($"{indent}}}");
    }

    public static string ToSKColor(this SKColor color)
    {
        return $"new SKColor({color.Red}, {color.Green}, {color.Blue}, {color.Alpha})";
    }

    public static string ToSKColor(this SKColorF color)
    {
        return $"new SKColorF({color.Red.ToFloatString()}, {color.Green.ToFloatString()}, {color.Blue.ToFloatString()}, {color.Alpha.ToFloatString()})";
    }

    public static string ToSKColors(this SKColor[] colors)
    {
        var skColors = $"new SKColor[{colors.Length}] {{ ";

        for (int i = 0; i < colors.Length; i++)
        {
            skColors += colors[i].ToSKColor();

            if (colors.Length > 0 && i < colors.Length - 1)
            {
                skColors += $", ";
            }
        }

        skColors += $" }}";

        return skColors;
    }

    public static string ToSKColorF(this SKColorF color)
    {
        return $"new SKColorF({color.Red.ToFloatString()}, {color.Green.ToFloatString()}, {color.Blue.ToFloatString()}, {color.Alpha.ToFloatString()})";
    }

    public static string ToSKColors(this SKColorF[] colors)
    {
        var skColors = $"new SKColorF[{colors.Length}] {{ ";

        for (int i = 0; i < colors.Length; i++)
        {
            skColors += colors[i].ToSKColorF();

            if (colors.Length > 0 && i < colors.Length - 1)
            {
                skColors += $", ";
            }
        }

        skColors += $" }}";

        return skColors;
    }

    public static string ToSKShaderTileMode(this SKShaderTileMode shaderTileMode)
    {
        switch (shaderTileMode)
        {
            default:
            case SKShaderTileMode.Clamp:
                return "SKShaderTileMode.Clamp";
            case SKShaderTileMode.Repeat:
                return "SKShaderTileMode.Repeat";
            case SKShaderTileMode.Mirror:
                return "SKShaderTileMode.Mirror";
            case SKShaderTileMode.Decal:
                return "SKShaderTileMode.Decal";
        }
    }
}
