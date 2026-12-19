using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using ShimSkiaSharp;

namespace Svg.CodeGen.Skia;

public static partial class SkiaCSharpModelExtensions
{

    public static void ToSKPicture(this SKPicture? picture, SkiaCSharpCodeGenCounter counter, StringBuilder sb, string indent)
    {
        var counterPicture = counter.Picture;

        if (picture is null)
        {
            sb.AppendLine($"{indent}var {counter.PictureVarName}{counterPicture} = default(SKPicture);");
            return;
        }

        var counterPictureRecorder = ++counter.PictureRecorder;
        var counterCanvas = ++counter.Canvas;

        sb.AppendLine($"{indent}var {counter.PictureRecorderVarName}{counterPictureRecorder} = new SKPictureRecorder();");
        sb.AppendLine($"{indent}var {counter.CanvasVarName}{counterCanvas} = {counter.PictureRecorderVarName}{counterPictureRecorder}.BeginRecording({picture.CullRect.ToSKRect()});");

        if (picture.Commands is null)
        {
            sb.AppendLine($"{indent}var {counter.PictureVarName}{counterPicture} = {counter.PictureRecorderVarName}{counterPictureRecorder}.EndRecording();");
            sb.AppendLine($"{indent}{counter.PictureRecorderVarName}{counterPictureRecorder}?.Dispose();");
            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}?.Dispose();");
            return;
        }

        foreach (var canvasCommand in picture.Commands)
        {
            switch (canvasCommand)
            {
                case ClipPathCanvasCommand clipPathCanvasCommand:
                    {
                        if (clipPathCanvasCommand.ClipPath is { })
                        {
                            var counterPath = ++counter.Path;
                            clipPathCanvasCommand.ClipPath.ToSKPath(counter, sb, indent, out var isDefault);
                            if (!isDefault)
                            {
                                var operation = clipPathCanvasCommand.Operation.ToSKClipOperation();
                                var antialias = clipPathCanvasCommand.Antialias.ToBoolString();
                                sb.AppendLine(
                                    $"{indent}{counter.CanvasVarName}{counterCanvas}.ClipPath({counter.PathVarName}{counterPath}, {operation}, {antialias});");
                            }
                        }
                        break;
                    }
                case ClipRectCanvasCommand clipRectCanvasCommand:
                    {
                        var rect = clipRectCanvasCommand.Rect.ToSKRect();
                        var operation = clipRectCanvasCommand.Operation.ToSKClipOperation();
                        var antialias = clipRectCanvasCommand.Antialias.ToBoolString();
                        sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.ClipRect({rect}, {operation}, {antialias});");
                        break;
                    }
                case SaveCanvasCommand _:
                    {
                        sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.Save();");
                        break;
                    }
                case RestoreCanvasCommand _:
                    {
                        sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.Restore();");
                        break;
                    }
                case SetMatrixCanvasCommand setMatrixCanvasCommand:
                    {
                        sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.SetMatrix({setMatrixCanvasCommand.TotalMatrix.ToSKMatrix()});");
                        break;
                    }
                case SaveLayerCanvasCommand saveLayerCanvasCommand:
                    {
                        var bounds = saveLayerCanvasCommand.Bounds?.ToSKRect();
                        if (saveLayerCanvasCommand.Paint is { })
                        {
                            var counterPaint = ++counter.Paint;
                            saveLayerCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                            if (bounds is { })
                            {
                                sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.SaveLayer({bounds}, {counter.PaintVarName}{counterPaint});");
                            }
                            else
                            {
                                sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.SaveLayer({counter.PaintVarName}{counterPaint});");
                            }

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (saveLayerCanvasCommand.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        } 
#endif
                            if (saveLayerCanvasCommand.Paint.Shader is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                            }
                            if (saveLayerCanvasCommand.Paint.ColorFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                            }
                            if (saveLayerCanvasCommand.Paint.ImageFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                            }
                            if (saveLayerCanvasCommand.Paint.PathEffect is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                            }

                            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                        }
                        else if (bounds is { })
                        {
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.SaveLayer({bounds}, null);");
                        }
                        else
                        {
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.SaveLayer();");
                        }
                        break;
                    }
                case DrawImageCanvasCommand drawImageCanvasCommand:
                    {
                        if (drawImageCanvasCommand.Image is { })
                        {
                            var counterImage = ++counter.Image;
                            drawImageCanvasCommand.Image.ToSKImage(counter, sb, indent);
                            var source = drawImageCanvasCommand.Source.ToSKRect();
                            var dest = drawImageCanvasCommand.Dest.ToSKRect();
                            var paintExpression = "null";
                            var counterPaint = -1;
                            if (drawImageCanvasCommand.Paint is { })
                            {
                                counterPaint = ++counter.Paint;
                                drawImageCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                                paintExpression = $"{counter.PaintVarName}{counterPaint}";
                            }
                            var samplingOptions = drawImageCanvasCommand.Sampling?.ToSKSamplingOptions() ?? drawImageCanvasCommand.Paint?.FilterQuality.ToSKSamplingOptions() ?? "SKSamplingOptions.Default";
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawImage({counter.ImageVarName}{counterImage}, {source}, {dest}, {samplingOptions}, {paintExpression});");
                            sb.AppendLine($"{indent}{counter.ImageVarName}{counterImage}?.Dispose();");

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (drawImageCanvasCommand.Paint?.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        } 
#endif
                            if (drawImageCanvasCommand.Paint is { })
                            {
                                if (drawImageCanvasCommand.Paint.Shader is { })
                                {
                                    sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                                }
                                if (drawImageCanvasCommand.Paint.ColorFilter is { })
                                {
                                    sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                                }
                                if (drawImageCanvasCommand.Paint.ImageFilter is { })
                                {
                                    sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                                }
                                if (drawImageCanvasCommand.Paint.PathEffect is { })
                                {
                                    sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                                }

                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                            }
                        }
                        break;
                    }
                case DrawPictureCanvasCommand drawPictureCanvasCommand:
                    {
                        if (drawPictureCanvasCommand.Picture is { })
                        {
                            var counterChildPicture = ++counter.Picture;
                            drawPictureCanvasCommand.Picture.ToSKPicture(counter, sb, indent);
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawPicture({counter.PictureVarName}{counterChildPicture});");
                            sb.AppendLine($"{indent}{counter.PictureVarName}{counterChildPicture}?.Dispose();");
                        }
                        break;
                    }
                case DrawPathCanvasCommand drawPathCanvasCommand:
                    {
                        if (drawPathCanvasCommand.Path is { } && drawPathCanvasCommand.Paint is { })
                        {
                            var counterPath = ++counter.Path;
                            drawPathCanvasCommand.Path.ToSKPath(counter, sb, indent);
                            var counterPaint = ++counter.Paint;
                            drawPathCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                            if (drawPathCanvasCommand.Paint.IsStrokeNonScaling &&
                                drawPathCanvasCommand.Paint.Style == SKPaintStyle.Stroke)
                            {
                                var counterNonScalingPath = ++counter.Path;
                                sb.AppendLine($"{indent}var matrix{counterNonScalingPath} = {counter.CanvasVarName}{counterCanvas}.TotalMatrix;");
                                sb.AppendLine($"{indent}if (matrix{counterNonScalingPath}.IsIdentity)");
                                sb.AppendLine($"{indent}{{");
                                sb.AppendLine($"{indent}    {counter.CanvasVarName}{counterCanvas}.DrawPath({counter.PathVarName}{counterPath}, {counter.PaintVarName}{counterPaint});");
                                sb.AppendLine($"{indent}}}");
                                sb.AppendLine($"{indent}else");
                                sb.AppendLine($"{indent}{{");
                                sb.AppendLine($"{indent}    using var {counter.PathVarName}{counterNonScalingPath} = new SKPath({counter.PathVarName}{counterPath});");
                                sb.AppendLine($"{indent}    {counter.PathVarName}{counterNonScalingPath}.Transform(matrix{counterNonScalingPath});");
                                sb.AppendLine($"{indent}    {counter.CanvasVarName}{counterCanvas}.Save();");
                                sb.AppendLine($"{indent}    {counter.CanvasVarName}{counterCanvas}.ResetMatrix();");
                                sb.AppendLine($"{indent}    {counter.CanvasVarName}{counterCanvas}.DrawPath({counter.PathVarName}{counterNonScalingPath}, {counter.PaintVarName}{counterPaint});");
                                sb.AppendLine($"{indent}    {counter.CanvasVarName}{counterCanvas}.Restore();");
                                sb.AppendLine($"{indent}}}");
                            }
                            else
                            {
                                sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawPath({counter.PathVarName}{counterPath}, {counter.PaintVarName}{counterPaint});");
                            }

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (drawPathCanvasCommand.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        } 
#endif
                            if (drawPathCanvasCommand.Paint.Shader is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                            }
                            if (drawPathCanvasCommand.Paint.ColorFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                            }
                            if (drawPathCanvasCommand.Paint.ImageFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                            }
                            if (drawPathCanvasCommand.Paint.PathEffect is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                            }

                            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}?.Dispose();");
                        }
                        break;
                    }
                case DrawPositionedTextRunCanvasCommand drawPositionedTextRunCanvasCommand:
                    {
                        if (drawPositionedTextRunCanvasCommand.Fragments is { Count: > 0 } && drawPositionedTextRunCanvasCommand.Paint is { })
                        {
                            var counterPaint = ++counter.Paint;
                            drawPositionedTextRunCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                            var counterFont = ++counter.Font;
                            if (drawPositionedTextRunCanvasCommand.Font is { } textRunFont)
                            {
                                textRunFont.ToSKFont(counter, sb, indent);
                            }
                            else
                            {
                                drawPositionedTextRunCanvasCommand.Paint.ToSKFont(counter, sb, indent);
                            }
                            var textAlign = (drawPositionedTextRunCanvasCommand.TextAlign ?? drawPositionedTextRunCanvasCommand.Paint.TextAlign).ToSKTextAlign();

                            foreach (var fragment in drawPositionedTextRunCanvasCommand.Fragments)
                            {
                                var text = EspaceString(fragment.Text);
                                var x = fragment.Point.X;
                                var y = fragment.Point.Y;
                                if (fragment.RotationDegrees == 0f && fragment.ScaleX == 1f)
                                {
                                    sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawText(\"{text}\", {x.ToFloatString()}, {y.ToFloatString()}, {textAlign}, {counter.FontVarName}{counterFont}, {counter.PaintVarName}{counterPaint});");
                                    continue;
                                }

                                sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.Save();");
                                if (fragment.RotationDegrees != 0f)
                                {
                                    var counterMatrix = ++counter.Matrix;
                                    sb.AppendLine($"{indent}var {counter.MatrixVarName}{counterMatrix} = SKMatrix.CreateRotationDegrees({fragment.RotationDegrees.ToFloatString()}, {x.ToFloatString()}, {y.ToFloatString()});");
                                    sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.Concat(ref {counter.MatrixVarName}{counterMatrix});");
                                }

                                if (fragment.ScaleX != 1f)
                                {
                                    var counterMatrix = ++counter.Matrix;
                                    sb.AppendLine($"{indent}var {counter.MatrixVarName}{counterMatrix} = SKMatrix.CreateScale({fragment.ScaleX.ToFloatString()}, 1f, {fragment.ScaleOriginX.ToFloatString()}, {y.ToFloatString()});");
                                    sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.Concat(ref {counter.MatrixVarName}{counterMatrix});");
                                }

                                sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawText(\"{text}\", {x.ToFloatString()}, {y.ToFloatString()}, {textAlign}, {counter.FontVarName}{counterFont}, {counter.PaintVarName}{counterPaint});");
                                sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.Restore();");
                            }

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (drawPositionedTextRunCanvasCommand.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        }
#endif
                            if (drawPositionedTextRunCanvasCommand.Paint.Shader is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                            }
                            if (drawPositionedTextRunCanvasCommand.Paint.ColorFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                            }
                            if (drawPositionedTextRunCanvasCommand.Paint.ImageFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                            }
                            if (drawPositionedTextRunCanvasCommand.Paint.PathEffect is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                            }

                            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}?.Dispose();");
                        }
                        break;
                    }
                case DrawTextBlobCanvasCommand drawPositionedTextCanvasCommand:
                    {
                        if (drawPositionedTextCanvasCommand.TextBlob is { } && drawPositionedTextCanvasCommand.TextBlob.Points is { } && drawPositionedTextCanvasCommand.Paint is { })
                        {
                            var text = EspaceString(drawPositionedTextCanvasCommand.TextBlob.Text);
                            var points = drawPositionedTextCanvasCommand.TextBlob.Points.ToSKPoints();
                            var counterPaint = ++counter.Paint;
                            drawPositionedTextCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                            var counterFont = ++counter.Font;
                            if (drawPositionedTextCanvasCommand.TextBlob.Font is { } textBlobFont)
                            {
                                textBlobFont.ToSKFont(counter, sb, indent);
                            }
                            else
                            {
                                drawPositionedTextCanvasCommand.Paint.ToSKFont(counter, sb, indent);
                            }
                            var counterTextBlob = ++counter.TextBlob;
                            sb.AppendLine($"{indent}var {counter.TextBlobVarName}{counterTextBlob} = SKTextBlob.CreatePositioned(\"{text}\", {counter.FontVarName}{counterFont}, {points});");
                            var x = drawPositionedTextCanvasCommand.X;
                            var y = drawPositionedTextCanvasCommand.Y;
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawText({counter.TextBlobVarName}{counterTextBlob}, {x.ToFloatString()}, {y.ToFloatString()}, {counter.PaintVarName}{counterPaint});");

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (drawPositionedTextCanvasCommand.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        } 
#endif
                            if (drawPositionedTextCanvasCommand.Paint.Shader is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                            }
                            if (drawPositionedTextCanvasCommand.Paint.ColorFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                            }
                            if (drawPositionedTextCanvasCommand.Paint.ImageFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                            }
                            if (drawPositionedTextCanvasCommand.Paint.PathEffect is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                            }

                            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.TextBlobVarName}{counterTextBlob}?.Dispose();");
                        }
                        break;
                    }
                case DrawTextCanvasCommand drawTextCanvasCommand:
                    {
                        if (drawTextCanvasCommand.Paint is { })
                        {
                            var text = EspaceString(drawTextCanvasCommand.Text);
                            var x = drawTextCanvasCommand.X;
                            var y = drawTextCanvasCommand.Y;
                            var counterPaint = ++counter.Paint;
                            drawTextCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                            var counterFont = ++counter.Font;
                            if (drawTextCanvasCommand.Font is { } textFont)
                            {
                                textFont.ToSKFont(counter, sb, indent);
                            }
                            else
                            {
                                drawTextCanvasCommand.Paint.ToSKFont(counter, sb, indent);
                            }
                            var textAlign = (drawTextCanvasCommand.TextAlign ?? drawTextCanvasCommand.Paint.TextAlign).ToSKTextAlign();
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawText(\"{text}\", {x.ToFloatString()}, {y.ToFloatString()}, {textAlign}, {counter.FontVarName}{counterFont}, {counter.PaintVarName}{counterPaint});");

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (drawTextCanvasCommand.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        } 
#endif
                            if (drawTextCanvasCommand.Paint.Shader is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                            }
                            if (drawTextCanvasCommand.Paint.ColorFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                            }
                            if (drawTextCanvasCommand.Paint.ImageFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                            }
                            if (drawTextCanvasCommand.Paint.PathEffect is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                            }

                            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}?.Dispose();");
                        }
                        break;
                    }
                case DrawTextOnPathCanvasCommand drawTextOnPathCanvasCommand:
                    {
                        if (drawTextOnPathCanvasCommand.Path is { } && drawTextOnPathCanvasCommand.Paint is { })
                        {
                            var text = EspaceString(drawTextOnPathCanvasCommand.Text);
                            var counterPath = ++counter.Path;
                            drawTextOnPathCanvasCommand.Path.ToSKPath(counter, sb, indent);
                            var hOffset = drawTextOnPathCanvasCommand.HOffset;
                            var vOffset = drawTextOnPathCanvasCommand.VOffset;
                            var counterPaint = ++counter.Paint;
                            drawTextOnPathCanvasCommand.Paint.ToSKPaint(counter, sb, indent);
                            var counterFont = ++counter.Font;
                            if (drawTextOnPathCanvasCommand.Font is { } textOnPathFont)
                            {
                                textOnPathFont.ToSKFont(counter, sb, indent);
                            }
                            else
                            {
                                drawTextOnPathCanvasCommand.Paint.ToSKFont(counter, sb, indent);
                            }
                            var textAlign = (drawTextOnPathCanvasCommand.TextAlign ?? drawTextOnPathCanvasCommand.Paint.TextAlign).ToSKTextAlign();
                            sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}.DrawTextOnPath(\"{text}\", {counter.PathVarName}{counterPath}, {hOffset.ToFloatString()}, {vOffset.ToFloatString()}, {textAlign}, {counter.FontVarName}{counterFont}, {counter.PaintVarName}{counterPaint});");

                            // NOTE: Do not dispose created SKTypeface by font manager.
#if USE_DISPOSE_TYPEFACE
                        if (drawTextOnPathCanvasCommand.Paint.Typeface is { })
                        {
                            sb.AppendLine($"{indent}if ({counter.PaintVarName}{counterPaint}.Typeface != SKTypeface.Default)");
                            sb.AppendLine($"{indent}{{");
                            sb.AppendLine($"{indent}    {counter.PaintVarName}{counterPaint}.Typeface?.Dispose();");
                            sb.AppendLine($"{indent}}}");
                        }
#endif
                            if (drawTextOnPathCanvasCommand.Paint.Shader is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Shader?.Dispose();");
                            }
                            if (drawTextOnPathCanvasCommand.Paint.ColorFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ColorFilter?.Dispose();");
                            }
                            if (drawTextOnPathCanvasCommand.Paint.ImageFilter is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.ImageFilter?.Dispose();");
                            }
                            if (drawTextOnPathCanvasCommand.Paint.PathEffect is { })
                            {
                                sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.PathEffect?.Dispose();");
                            }

                            sb.AppendLine($"{indent}{counter.PaintVarName}{counterPaint}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.FontVarName}{counterFont}?.Dispose();");
                            sb.AppendLine($"{indent}{counter.PathVarName}{counterPath}?.Dispose();");
                        }
                        break;
                    }
                default:
                    {
                        break;
                    }
            }
        }

        sb.AppendLine($"{indent}var {counter.PictureVarName}{counterPicture} = {counter.PictureRecorderVarName}{counterPictureRecorder}.EndRecording();");

        sb.AppendLine($"{indent}{counter.PictureRecorderVarName}{counterPictureRecorder}?.Dispose();");
        sb.AppendLine($"{indent}{counter.CanvasVarName}{counterCanvas}?.Dispose();");
    }
}
