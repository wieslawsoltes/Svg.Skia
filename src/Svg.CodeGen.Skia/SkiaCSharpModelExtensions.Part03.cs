using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using ShimSkiaSharp;

namespace Svg.CodeGen.Skia;

public static partial class SkiaCSharpModelExtensions
{

    public static string ToSKBlendMode(this SKBlendMode blendMode)
    {
        switch (blendMode)
        {
            case SKBlendMode.Clear:
                return "SKBlendMode.Clear";
            case SKBlendMode.Src:
                return "SKBlendMode.Src";
            case SKBlendMode.Dst:
                return "SKBlendMode.Dst";
            default:
            case SKBlendMode.SrcOver:
                return "SKBlendMode.SrcOver";
            case SKBlendMode.DstOver:
                return "SKBlendMode.DstOver";
            case SKBlendMode.SrcIn:
                return "SKBlendMode.SrcIn";
            case SKBlendMode.DstIn:
                return "SKBlendMode.DstIn";
            case SKBlendMode.SrcOut:
                return "SKBlendMode.SrcOut";
            case SKBlendMode.DstOut:
                return "SKBlendMode.DstOut";
            case SKBlendMode.SrcATop:
                return "SKBlendMode.SrcATop";
            case SKBlendMode.DstATop:
                return "SKBlendMode.DstATop";
            case SKBlendMode.Xor:
                return "SKBlendMode.Xor";
            case SKBlendMode.Plus:
                return "SKBlendMode.Plus";
            case SKBlendMode.Modulate:
                return "SKBlendMode.Modulate";
            case SKBlendMode.Screen:
                return "SKBlendMode.Screen";
            case SKBlendMode.Overlay:
                return "SKBlendMode.Overlay";
            case SKBlendMode.Darken:
                return "SKBlendMode.Darken";
            case SKBlendMode.Lighten:
                return "SKBlendMode.Lighten";
            case SKBlendMode.ColorDodge:
                return "SKBlendMode.ColorDodge";
            case SKBlendMode.ColorBurn:
                return "SKBlendMode.ColorBurn";
            case SKBlendMode.HardLight:
                return "SKBlendMode.HardLight";
            case SKBlendMode.SoftLight:
                return "SKBlendMode.SoftLight";
            case SKBlendMode.Difference:
                return "SKBlendMode.Difference";
            case SKBlendMode.Exclusion:
                return "SKBlendMode.Exclusion";
            case SKBlendMode.Multiply:
                return "SKBlendMode.Multiply";
            case SKBlendMode.Hue:
                return "SKBlendMode.Hue";
            case SKBlendMode.Saturation:
                return "SKBlendMode.Saturation";
            case SKBlendMode.Color:
                return "SKBlendMode.Color";
            case SKBlendMode.Luminosity:
                return "SKBlendMode.Luminosity";
        }
    }

    public static string ToSKSamplingOptions(this SKFilterQuality filterQuality)
    {
        switch (filterQuality)
        {
            default:
            case SKFilterQuality.None:
                return "new SKSamplingOptions(SKFilterMode.Nearest, SKMipmapMode.None)";
            case SKFilterQuality.Low:
                return "new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.None)";
            case SKFilterQuality.Medium:
                return "new SKSamplingOptions(SKFilterMode.Linear, SKMipmapMode.Linear)";
            case SKFilterQuality.High:
                return "new SKSamplingOptions(SKCubicResampler.Mitchell)";
        }
    }

    public static string ToSKFilterMode(this SKFilterMode filterMode)
    {
        switch (filterMode)
        {
            default:
            case SKFilterMode.Nearest:
                return "SKFilterMode.Nearest";
            case SKFilterMode.Linear:
                return "SKFilterMode.Linear";
        }
    }

    public static string ToSKMipmapMode(this SKMipmapMode mipmapMode)
    {
        switch (mipmapMode)
        {
            default:
            case SKMipmapMode.None:
                return "SKMipmapMode.None";
            case SKMipmapMode.Nearest:
                return "SKMipmapMode.Nearest";
            case SKMipmapMode.Linear:
                return "SKMipmapMode.Linear";
        }
    }

    public static string ToSKCubicResampler(this SKCubicResampler cubic)
    {
        if (cubic.Equals(SKCubicResampler.Mitchell))
        {
            return "SKCubicResampler.Mitchell";
        }

        if (cubic.Equals(SKCubicResampler.CatmullRom))
        {
            return "SKCubicResampler.CatmullRom";
        }

        return $"new SKCubicResampler({cubic.B.ToFloatString()}, {cubic.C.ToFloatString()})";
    }

    public static string ToSKSamplingOptions(this SKSamplingOptions samplingOptions)
    {
        return samplingOptions.UseCubic
            ? $"new SKSamplingOptions({samplingOptions.Cubic.ToSKCubicResampler()})"
            : $"new SKSamplingOptions({samplingOptions.Filter.ToSKFilterMode()}, {samplingOptions.Mipmap.ToSKMipmapMode()})";
    }

    public static void ToSKPaint(this SKPaint paint, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterPaint = counter.Paint;

        sb.AppendLine($"{indent}var {counter.PaintVarName}{counterPaint} = new SKPaint();");

        // SKPaint defaults:
        // Style=Fill
        // IsAntialias=false
        // StrokeWidth=0
        // StrokeCap=Butt
        // StrokeJoin=Miter
        // StrokeMiter=4
        // Color=#ff000000
        // BlendMode=SrcOver

        if (paint.Style != SKPaintStyle.Fill)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.Style = {paint.Style.ToSKPaintStyle()};");
        }

        if (paint.IsAntialias != false)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.IsAntialias = {paint.IsAntialias.ToBoolString()};");
        }

        if (paint.StrokeWidth != 0f)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.StrokeWidth = {paint.StrokeWidth.ToFloatString()};");
        }

        if (paint.StrokeCap != SKStrokeCap.Butt)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.StrokeCap = {paint.StrokeCap.ToSKStrokeCap()};");
        }

        if (paint.StrokeJoin != SKStrokeJoin.Miter)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.StrokeJoin = {paint.StrokeJoin.ToSKStrokeJoin()};");
        }

        if (paint.StrokeMiter != 4f)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.StrokeMiter = {paint.StrokeMiter.ToFloatString()};");
        }

        if (paint.Color is { })
        {
            // Skip default color
            if (paint.Color.Value is not { Alpha: 255, Red: 0, Green: 0, Blue: 0 })
            {
                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.Color = {(paint.Color is null ? "SKColor.Empty" : ToSKColor(paint.Color.Value))};");
            }
        }

        if (paint.Shader is { })
        {
            var counterShader = ++counter.Shader;
            paint.Shader.ToSKShader(counter, sb, indent);
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.Shader = {counter.ShaderVarName}{counterShader};");
        }

        if (paint.ColorFilter is { })
        {
            var counterColorFilter = ++counter.ColorFilter;
            paint.ColorFilter.ToSKColorFilter(counter, sb, indent);
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.ColorFilter = {counter.ColorFilterVarName}{counterColorFilter};");
        }

        if (paint.ImageFilter is { })
        {
            var counterImageFilter = ++counter.ImageFilter;
            paint.ImageFilter.ToSKImageFilter(counter, sb, indent);
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.ImageFilter = {counter.ImageFilterVarName}{counterImageFilter};");
        }

        if (paint.PathEffect is { })
        {
            var counterPathEffect = ++counter.PathEffect;
            paint.PathEffect.ToSKPathEffect(counter, sb, indent);
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.PathEffect = {counter.PathEffectVarName}{counterPathEffect};");
        }

        if (paint.BlendMode != SKBlendMode.SrcOver)
        {
            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}.BlendMode = {paint.BlendMode.ToSKBlendMode()};");
        }
    }

    public static void ToSKFont(this SKPaint paint, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterFont = counter.Font;
        var typefaceExpression = "SKTypeface.Default";

        if (paint.Typeface is { })
        {
            var counterTypeface = ++counter.Typeface;
            paint.Typeface?.ToSKTypeface(counter, sb, indent);
            sb.AppendLine($"{indent}if ({counter.TypefaceVarName}{counterTypeface} is null)");
            sb.AppendLine($"{indent}{{");
            sb.AppendLine($"{indent}    {counter.TypefaceVarName}{counterTypeface} = SKTypeface.Default;");
            sb.AppendLine($"{indent}}}");
            typefaceExpression = $"{counter.TypefaceVarName}{counterTypeface}";
        }

        sb.AppendLine($"{indent}var {counter.FontVarName}{counterFont} = new SKFont({typefaceExpression}, {paint.TextSize.ToFloatString()});");

        if (!paint.IsAntialias)
        {
            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}.Edging = SKFontEdging.Alias;");
        }
        else if (paint.LcdRenderText != false)
        {
            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}.Edging = SKFontEdging.SubpixelAntialias;");
        }

        if (paint.SubpixelText != false)
        {
            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}.Subpixel = {paint.SubpixelText.ToBoolString()};");
        }
    }

    public static void ToSKFont(this SKFont font, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterFont = counter.Font;
        var typefaceExpression = "SKTypeface.Default";

        if (font.Typeface is { })
        {
            var counterTypeface = ++counter.Typeface;
            font.Typeface?.ToSKTypeface(counter, sb, indent);
            sb.AppendLine($"{indent}if ({counter.TypefaceVarName}{counterTypeface} is null)");
            sb.AppendLine($"{indent}{{");
            sb.AppendLine($"{indent}    {counter.TypefaceVarName}{counterTypeface} = SKTypeface.Default;");
            sb.AppendLine($"{indent}}}");
            typefaceExpression = $"{counter.TypefaceVarName}{counterTypeface}";
        }

        sb.AppendLine($"{indent}var {counter.FontVarName}{counterFont} = new SKFont({typefaceExpression}, {font.Size.ToFloatString()}, {font.ScaleX.ToFloatString()}, {font.SkewX.ToFloatString()});");

        if (font.Edging != SKFontEdging.Antialias)
        {
            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}.Edging = {font.Edging.ToSKFontEdging()};");
        }

        if (font.Subpixel != false)
        {
            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}.Subpixel = {font.Subpixel.ToBoolString()};");
        }

        if (font.Embolden != false)
        {
            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}.Embolden = {font.Embolden.ToBoolString()};");
        }
    }

    public static string ToSKClipOperation(this SKClipOperation clipOperation)
    {
        switch (clipOperation)
        {
            default:
            case SKClipOperation.Difference:
                return "SKClipOperation.Difference";
            case SKClipOperation.Intersect:
                return "SKClipOperation.Intersect";
        }
    }

    public static string ToSKPathFillType(this SKPathFillType pathFillType)
    {
        switch (pathFillType)
        {
            default:
            case SKPathFillType.Winding:
                return "SKPathFillType.Winding";
            case SKPathFillType.EvenOdd:
                return "SKPathFillType.EvenOdd";
        }
    }

    public static string ToSKPathArcSize(this SKPathArcSize pathArcSize)
    {
        switch (pathArcSize)
        {
            default:
            case SKPathArcSize.Small:
                return "SKPathArcSize.Small";
            case SKPathArcSize.Large:
                return "SKPathArcSize.Large";
        }
    }

    public static string ToSKPathDirection(this SKPathDirection pathDirection)
    {
        switch (pathDirection)
        {
            default:
            case SKPathDirection.Clockwise:
                return "SKPathDirection.Clockwise";
            case SKPathDirection.CounterClockwise:
                return "SKPathDirection.CounterClockwise";
        }
    }

    public static string ToSKPathOp(this SKPathOp pathOp)
    {
        switch (pathOp)
        {
            default:
            case SKPathOp.Difference:
                return "SKPathOp.Difference";
            case SKPathOp.Intersect:
                return "SKPathOp.Intersect";
            case SKPathOp.Union:
                return "SKPathOp.Union";
            case SKPathOp.Xor:
                return "SKPathOp.Xor";
            case SKPathOp.ReverseDifference:
                return "SKPathOp.ReverseDifference";
        }
    }

    public static void ToSKPath(this SKPath path, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterPath = counter.Path;

        sb.AppendLine($"{indent}var {counter.PathVarName}{counterPath} = new SKPath();");
        if (path.FillType != SKPathFillType.Winding)
        {
            sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.FillType = {path.FillType.ToSKPathFillType()};");
        }

        if (path.Commands is null)
        {
            return;
        }

        foreach (var pathCommand in path.Commands)
        {
            switch (pathCommand)
            {
                case MoveToPathCommand moveToPathCommand:
                    {
                        var x = moveToPathCommand.X;
                        var y = moveToPathCommand.Y;
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.MoveTo({x.ToFloatString()}, {y.ToFloatString()});");
                    }
                    break;
                case LineToPathCommand lineToPathCommand:
                    {
                        var x = lineToPathCommand.X;
                        var y = lineToPathCommand.Y;
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.LineTo({x.ToFloatString()}, {y.ToFloatString()});");
                    }
                    break;
                case ArcToPathCommand arcToPathCommand:
                    {
                        var rx = arcToPathCommand.Rx;
                        var ry = arcToPathCommand.Ry;
                        var xAxisRotate = arcToPathCommand.XAxisRotate;
                        var largeArc = arcToPathCommand.LargeArc.ToSKPathArcSize();
                        var sweep = arcToPathCommand.Sweep.ToSKPathDirection();
                        var x = arcToPathCommand.X;
                        var y = arcToPathCommand.Y;
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.ArcTo({rx.ToFloatString()}, {ry.ToFloatString()}, {xAxisRotate.ToFloatString()}, {largeArc}, {sweep}, {x.ToFloatString()}, {y.ToFloatString()});");
                    }
                    break;
                case QuadToPathCommand quadToPathCommand:
                    {
                        var x0 = quadToPathCommand.X0;
                        var y0 = quadToPathCommand.Y0;
                        var x1 = quadToPathCommand.X1;
                        var y1 = quadToPathCommand.Y1;
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.QuadTo({x0.ToFloatString()}, {y0.ToFloatString()}, {x1.ToFloatString()}, {y1.ToFloatString()});");
                    }
                    break;
                case CubicToPathCommand cubicToPathCommand:
                    {
                        var x0 = cubicToPathCommand.X0;
                        var y0 = cubicToPathCommand.Y0;
                        var x1 = cubicToPathCommand.X1;
                        var y1 = cubicToPathCommand.Y1;
                        var x2 = cubicToPathCommand.X2;
                        var y2 = cubicToPathCommand.Y2;
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.CubicTo({x0.ToFloatString()}, {y0.ToFloatString()}, {x1.ToFloatString()}, {y1.ToFloatString()}, {x2.ToFloatString()}, {y2.ToFloatString()});");
                    }
                    break;
                case ClosePathCommand _:
                    {
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.Close();");
                    }
                    break;
                case AddRectPathCommand addRectPathCommand:
                    {
                        var rect = addRectPathCommand.Rect.ToSKRect();
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.AddRect({rect});");
                    }
                    break;
                case AddRoundRectPathCommand addRoundRectPathCommand:
                    {
                        var rect = addRoundRectPathCommand.Rect.ToSKRect();
                        var rx = addRoundRectPathCommand.Rx;
                        var ry = addRoundRectPathCommand.Ry;
                        // Same start point as the runtime renderer: (x + rx, y), clockwise (SVG 1.1 §9.2), so dashes match.
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.AddRoundRect(new SKRoundRect({rect}, {rx.ToFloatString()}, {ry.ToFloatString()}), SKPathDirection.Clockwise, 0);");
                    }
                    break;
                case AddOvalPathCommand addOvalPathCommand:
                    {
                        var rect = addOvalPathCommand.Rect.ToSKRect();
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.AddOval({rect});");
                    }
                    break;
                case AddCirclePathCommand addCirclePathCommand:
                    {
                        var x = addCirclePathCommand.X;
                        var y = addCirclePathCommand.Y;
                        var radius = addCirclePathCommand.Radius;
                        sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.AddCircle({x.ToFloatString()}, {y.ToFloatString()}, {radius.ToFloatString()});");
                    }
                    break;
                case AddPolyPathCommand addPolyPathCommand:
                    {
                        if (addPolyPathCommand.Points is { })
                        {
                            var points = addPolyPathCommand.Points.ToSKPoints();
                            var close = addPolyPathCommand.Close.ToBoolString();
                            sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.AddPoly({points}, {close});");
                        }
                    }
                    break;
                default:
                    break;
            }
        }
    }

    public static void ToSKPath(this ClipPath clipPath, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent, out bool isDefault)
    {
        var counterPathResult = counter.Path;
        var isDefaultPathResult = true;

        if (clipPath.Clips is null)
        {
            isDefault = isDefaultPathResult;
            return;
        }

        foreach (var clip in clipPath.Clips)
        {
            var counterPath = ++counter.Path;

            if (clip.Path is null)
            {
                isDefault = true;
                return;
            }

            clip.Path.ToSKPath(counter, sb, indent);

            if (clip.Clip is { })
            {
                var counterPathClip = ++counter.Path;

                clip.Clip.ToSKPath(counter, sb, indent, out var isDefaultPathClip);

                if (!isDefaultPathClip)
                {
                    sb.AppendLine($"{indent}{counter.PathVarName}{counterPath} = {counter.PathVarName}{counterPath}.Op({counter.PathVarName}{counterPathClip}, SKPathOp.Intersect);");
                }
            }

            if (clip.Transform is { })
            {
                sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}.Transform({clip.Transform.Value.ToSKMatrix()});");
            }

            if (isDefaultPathResult)
            {
                sb.AppendLine($"{indent}var {counter.PathVarName}{counterPathResult} = {counter.PathVarName}{counterPath};");
                isDefaultPathResult = false;
            }
            else
            {
                sb.AppendLine($"{indent}{counter.PathVarName}{counterPathResult} = {counter.PathVarName}{counterPathResult}.Op({counter.PathVarName}{counterPath}, SKPathOp.Union);");
            }
        }

        if (clipPath.Clip is { } && clipPath.Clip.Clips is { })
        {
            var counterPathClip = ++counter.Path;

            clipPath.Clip.ToSKPath(counter, sb, indent, out var isDefaultPathClip);

            if (!isDefaultPathClip)
            {
                if (isDefaultPathResult)
                {
                    sb.AppendLine($"{indent}var {counter.PathVarName}{counterPathResult} = {counter.PathVarName}{counterPathClip};");
                    isDefaultPathResult = false;
                }
                else
                {
                    sb.AppendLine($"{indent}{counter.PathVarName}{counterPathResult} = {counter.PathVarName}{counterPathResult}.Op({counter.PathVarName}{counterPathClip}, SKPathOp.Intersect);");
                }
            }
        }

        if (!isDefaultPathResult && clipPath.Transform is { })
        {
            sb.AppendLine($"{indent}{counter.PathVarName}{counterPathResult}.Transform({clipPath.Transform.Value.ToSKMatrix()});");
        }

        isDefault = isDefaultPathResult;
    }
}
