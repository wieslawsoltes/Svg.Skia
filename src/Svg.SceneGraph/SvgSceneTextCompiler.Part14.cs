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

    private static bool TryGetUniformRunRotation(SvgTextBase svgTextBase, string text, float[]? rotations, out float rotation)
    {
        rotation = 0f;
        if (string.IsNullOrEmpty(text) ||
            rotations is null ||
            rotations.Length == 0 ||
            IsVerticalWritingMode(svgTextBase) ||
            HasMultipleTextPositionValues(svgTextBase) ||
            HasEffectiveSpacingAdjustments(svgTextBase, text) ||
            HasOwnTextLengthAdjustment(svgTextBase) ||
            HasNonBaselineShift(svgTextBase) ||
            !ContainsCursiveTrackingCodepoint(text))
        {
            return false;
        }

        rotation = rotations[0];
        if (NearlyEquals(rotation, 0f))
        {
            return false;
        }

        for (var i = 1; i < rotations.Length; i++)
        {
            if (!NearlyEquals(rotations[i], rotation))
            {
                return false;
            }
        }

        return true;
    }

    private static bool HasMultipleTextPositionValues(SvgTextBase svgTextBase)
    {
        return svgTextBase.X.Count > 1 ||
               svgTextBase.Y.Count > 1 ||
               svgTextBase.Dx.Count > 1 ||
               svgTextBase.Dy.Count > 1;
    }

    private static bool TryParseRotateValues(SvgTextBase svgTextBase, out float[]? values)
    {
        values = null;
        if (string.IsNullOrWhiteSpace(svgTextBase.Rotate))
        {
            return false;
        }

        var tokens = svgTextBase.Rotate.Split(new[] { ',', ' ', '\r', '\n', '\t' }, StringSplitOptions.RemoveEmptyEntries);
        if (tokens.Length == 0)
        {
            return false;
        }

        var parsed = new List<float>(tokens.Length);
        for (var i = 0; i < tokens.Length; i++)
        {
            if (TryParseRotateToken(tokens[i], out var rotation))
            {
                parsed.Add(rotation);
            }
        }

        if (parsed.Count == 0)
        {
            return false;
        }

        values = parsed.ToArray();
        return true;
    }

    private static bool TryParseRotateToken(string token, out float value)
    {
        if (float.TryParse(token, NumberStyles.Float, CultureInfo.InvariantCulture, out value))
        {
            return true;
        }

        var match = s_numberPrefix.Match(token);
        return match.Success &&
               float.TryParse(match.Value, NumberStyles.Float, CultureInfo.InvariantCulture, out value);
    }

    private static float[] ExpandRotateValues(float[] values, int codepointCount)
    {
        var rotations = new float[codepointCount];
        var lastRotation = values[0];
        for (var i = 0; i < codepointCount; i++)
        {
            if (i < values.Length)
            {
                lastRotation = values[i];
            }

            rotations[i] = lastRotation;
        }

        return rotations;
    }

    private static float GetRotationDegrees(float[]? rotations, int index)
    {
        return rotations is not null && index >= 0 && index < rotations.Length
            ? rotations[index]
            : 0f;
    }

    private static RotationState? ResolveRotationState(SvgTextBase svgTextBase, RotationState? inheritedRotationState)
    {
        return TryParseRotateValues(svgTextBase, out var values)
            ? new RotationState(values!)
            : inheritedRotationState;
    }

    private static AbsolutePositionState? ResolveAbsolutePositionState(SvgTextBase svgTextBase, AbsolutePositionState? inheritedAbsolutePositionState, SKRect viewport)
    {
        float[]? inheritedXs = inheritedAbsolutePositionState?.GetRemainingXValues();
        float[]? inheritedYs = inheritedAbsolutePositionState?.GetRemainingYValues();
        var ownXs = CreateAbsolutePositionArray(svgTextBase.X, UnitRenderingType.HorizontalOffset, svgTextBase, viewport);
        var ownYs = CreateAbsolutePositionArray(svgTextBase.Y, UnitRenderingType.VerticalOffset, svgTextBase, viewport);

        var effectiveXs = ownXs ?? inheritedXs;
        var effectiveYs = ownYs ?? inheritedYs;
        if (ownXs is not null && inheritedXs is not null && ownXs.Length < inheritedXs.Length)
        {
            effectiveXs = new float[inheritedXs.Length];
            Array.Copy(ownXs, effectiveXs, ownXs.Length);
            Array.Copy(inheritedXs, ownXs.Length, effectiveXs, ownXs.Length, inheritedXs.Length - ownXs.Length);
        }

        if (ownYs is not null && inheritedYs is not null && ownYs.Length < inheritedYs.Length)
        {
            effectiveYs = new float[inheritedYs.Length];
            Array.Copy(ownYs, effectiveYs, ownYs.Length);
            Array.Copy(inheritedYs, ownYs.Length, effectiveYs, ownYs.Length, inheritedYs.Length - ownYs.Length);
        }

        var state = new AbsolutePositionState(effectiveXs, effectiveYs);
        return state.HasAnyPositions ? state : null;
    }

    private static float[]? CreateAbsolutePositionArray(SvgUnitCollection units, UnitRenderingType renderingType, SvgTextBase svgTextBase, SKRect viewport)
    {
        if (units.Count == 0)
        {
            return null;
        }

        var values = new float[units.Count];
        for (var i = 0; i < units.Count; i++)
        {
            values[i] = units[i].ToDeviceValue(renderingType, svgTextBase, viewport);
        }

        return values;
    }

    private static float[]? ConsumeRotations(RotationState? rotationState, string text)
    {
        return rotationState?.Consume(CountCodepoints(text));
    }

    private static void AdvanceInheritedRotationState(RotationState? inheritedRotationState, SvgTextSpan svgTextSpan, bool trimLeadingWhitespaceAtStart)
    {
        if (inheritedRotationState is null || !HasRotateValues(svgTextSpan))
        {
            return;
        }

        var consumedCodepoints = CountRenderedTextCodepoints(svgTextSpan, trimLeadingWhitespaceAtStart);
        if (consumedCodepoints > 0)
        {
            inheritedRotationState.Consume(consumedCodepoints);
        }
    }

    private static void AdvanceInheritedAbsolutePositionState(AbsolutePositionState? inheritedAbsolutePositionState, SvgTextBase svgTextBase, bool trimLeadingWhitespaceAtStart)
    {
        var consumedCodepoints = CountRenderedTextCodepoints(svgTextBase, trimLeadingWhitespaceAtStart);
        if (consumedCodepoints > 0)
        {
            inheritedAbsolutePositionState?.Consume(consumedCodepoints);
        }
    }

    private static void DrawPositionedLayout(
        SvgFontTextRenderer.SvgFontLayout svgFontLayout,
        SKPoint point,
        float rotationDegrees,
        SKPaint paint,
        SKCanvas canvas)
    {
        DrawPositionedLayout(svgFontLayout, new PositionedCodepointPlacement(point, rotationDegrees, 1f, point.X), paint, canvas);
    }

    private static void DrawPositionedLayout(
        SvgFontTextRenderer.SvgFontLayout svgFontLayout,
        PositionedCodepointPlacement placement,
        SKPaint paint,
        SKCanvas canvas)
    {
        if (placement.RotationDegrees == 0f && placement.ScaleX == 1f)
        {
            svgFontLayout.Draw(canvas, paint, placement.Point.X, placement.Point.Y);
            return;
        }

        canvas.Save();
        if (placement.RotationDegrees != 0f)
        {
            canvas.SetMatrix(SKMatrix.CreateRotationDegrees(placement.RotationDegrees, placement.Point.X, placement.Point.Y));
        }

        if (placement.ScaleX != 1f)
        {
            var scalePivot = GetScalePivot(placement);
            canvas.SetMatrix(SKMatrix.CreateScale(placement.ScaleX, 1f, scalePivot.X, scalePivot.Y));
        }

        svgFontLayout.Draw(canvas, paint, placement.Point.X, placement.Point.Y);
        canvas.Restore();
    }

    private static void DrawPositionedText(
        string text,
        SKPoint point,
        float rotationDegrees,
        SKPaint paint,
        SKCanvas canvas)
    {
        DrawPositionedText(text, new PositionedCodepointPlacement(point, rotationDegrees, 1f, point.X), paint, canvas);
    }

    private static void DrawPositionedText(
        string text,
        PositionedCodepointPlacement placement,
        SKPaint paint,
        SKCanvas canvas)
    {
        if (placement.RotationDegrees == 0f && placement.ScaleX == 1f)
        {
            canvas.DrawText(text, placement.Point.X, placement.Point.Y, paint);
            return;
        }

        canvas.Save();
        if (placement.RotationDegrees != 0f)
        {
            canvas.SetMatrix(SKMatrix.CreateRotationDegrees(placement.RotationDegrees, placement.Point.X, placement.Point.Y));
        }

        if (placement.ScaleX != 1f)
        {
            var scalePivot = GetScalePivot(placement);
            canvas.SetMatrix(SKMatrix.CreateScale(placement.ScaleX, 1f, scalePivot.X, scalePivot.Y));
        }

        canvas.DrawText(text, placement.Point.X, placement.Point.Y, paint);
        canvas.Restore();
    }

    private static void AppendPositionedLayoutPath(
        SKPath targetPath,
        SvgFontTextRenderer.SvgFontLayout svgFontLayout,
        SKPoint point,
        float rotationDegrees)
    {
        AppendPositionedLayoutPath(targetPath, svgFontLayout, new PositionedCodepointPlacement(point, rotationDegrees, 1f, point.X));
    }

    private static void AppendPositionedLayoutPath(
        SKPath targetPath,
        SvgFontTextRenderer.SvgFontLayout svgFontLayout,
        PositionedCodepointPlacement placement)
    {
        if (placement.RotationDegrees == 0f && placement.ScaleX == 1f)
        {
            svgFontLayout.AppendPath(targetPath, placement.Point.X, placement.Point.Y);
            return;
        }

        var rotatedPath = new SKPath();
        svgFontLayout.AppendPath(rotatedPath, placement.Point.X, placement.Point.Y);
        if (placement.ScaleX != 1f)
        {
            ScalePathX(rotatedPath, GetScalePivot(placement), placement.ScaleX);
        }

        if (placement.RotationDegrees != 0f)
        {
            RotatePath(rotatedPath, placement.Point, placement.RotationDegrees);
        }

        AppendPathCommands(targetPath, rotatedPath);
    }

    private static void AppendPositionedTextPath(
        SKPath targetPath,
        string text,
        SKPoint point,
        float rotationDegrees,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        AppendPositionedTextPath(targetPath, text, new PositionedCodepointPlacement(point, rotationDegrees, 1f, point.X), paint, assetLoader);
    }

    private static void AppendPositionedTextPath(
        SKPath targetPath,
        string text,
        PositionedCodepointPlacement placement,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        var textPath = assetLoader.GetTextPath(text, paint, placement.Point.X, placement.Point.Y);
        if (textPath is null)
        {
            return;
        }

        if (placement.ScaleX != 1f)
        {
            ScalePathX(textPath, GetScalePivot(placement), placement.ScaleX);
        }

        if (placement.RotationDegrees != 0f)
        {
            RotatePath(textPath, placement.Point, placement.RotationDegrees);
        }

        AppendPathCommands(targetPath, textPath);
    }

    private static SKRect ScaleBoundsX(SKRect bounds, SKPoint pivot, float scaleX)
    {
        if (scaleX == 1f || bounds.IsEmpty)
        {
            return bounds;
        }

        var matrix = SKMatrix.CreateScale(scaleX, 1f, pivot.X, pivot.Y);
        return matrix.MapRect(bounds);
    }

    private static SKPoint GetScalePivot(PositionedCodepointPlacement placement)
    {
        return new SKPoint(placement.ScaleOriginX, placement.Point.Y);
    }

    private static SKRect RotateBounds(SKRect bounds, SKPoint pivot, float rotationDegrees)
    {
        if (rotationDegrees == 0f || bounds.IsEmpty)
        {
            return bounds;
        }

        var radians = rotationDegrees * ((float)Math.PI / 180f);
        var cos = (float)Math.Cos(radians);
        var sin = (float)Math.Sin(radians);

        var topLeft = RotatePoint(new SKPoint(bounds.Left, bounds.Top), pivot, cos, sin);
        var topRight = RotatePoint(new SKPoint(bounds.Right, bounds.Top), pivot, cos, sin);
        var bottomLeft = RotatePoint(new SKPoint(bounds.Left, bounds.Bottom), pivot, cos, sin);
        var bottomRight = RotatePoint(new SKPoint(bounds.Right, bounds.Bottom), pivot, cos, sin);

        var left = Math.Min(Math.Min(topLeft.X, topRight.X), Math.Min(bottomLeft.X, bottomRight.X));
        var top = Math.Min(Math.Min(topLeft.Y, topRight.Y), Math.Min(bottomLeft.Y, bottomRight.Y));
        var right = Math.Max(Math.Max(topLeft.X, topRight.X), Math.Max(bottomLeft.X, bottomRight.X));
        var bottom = Math.Max(Math.Max(topLeft.Y, topRight.Y), Math.Max(bottomLeft.Y, bottomRight.Y));
        return new SKRect(left, top, right, bottom);
    }

    private static SKPoint RotatePoint(SKPoint point, SKPoint pivot, float cos, float sin)
    {
        var dx = point.X - pivot.X;
        var dy = point.Y - pivot.Y;
        return new SKPoint(
            pivot.X + (dx * cos) - (dy * sin),
            pivot.Y + (dx * sin) + (dy * cos));
    }

    private static void RotatePath(SKPath path, SKPoint pivot, float rotationDegrees)
    {
        if (rotationDegrees == 0f || path.Commands is null || path.Commands.Count == 0)
        {
            return;
        }

        var radians = rotationDegrees * ((float)Math.PI / 180f);
        var cos = (float)Math.Cos(radians);
        var sin = (float)Math.Sin(radians);

        // Rect, round-rect and oval commands are axis-aligned by construction, so they are first spelled out as
        // lines and arcs, which rotate exactly (#660).
        ExpandAxisAlignedShapeCommands(path);

        for (var i = 0; i < path.Commands.Count; i++)
        {
            path.Commands[i] = path.Commands[i] switch
            {
                MoveToPathCommand moveTo => new MoveToPathCommand(
                    RotatePoint(new SKPoint(moveTo.X, moveTo.Y), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(moveTo.X, moveTo.Y), pivot, cos, sin).Y),
                LineToPathCommand lineTo => new LineToPathCommand(
                    RotatePoint(new SKPoint(lineTo.X, lineTo.Y), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(lineTo.X, lineTo.Y), pivot, cos, sin).Y),
                QuadToPathCommand quadTo => new QuadToPathCommand(
                    RotatePoint(new SKPoint(quadTo.X0, quadTo.Y0), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(quadTo.X0, quadTo.Y0), pivot, cos, sin).Y,
                    RotatePoint(new SKPoint(quadTo.X1, quadTo.Y1), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(quadTo.X1, quadTo.Y1), pivot, cos, sin).Y),
                CubicToPathCommand cubicTo => new CubicToPathCommand(
                    RotatePoint(new SKPoint(cubicTo.X0, cubicTo.Y0), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(cubicTo.X0, cubicTo.Y0), pivot, cos, sin).Y,
                    RotatePoint(new SKPoint(cubicTo.X1, cubicTo.Y1), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(cubicTo.X1, cubicTo.Y1), pivot, cos, sin).Y,
                    RotatePoint(new SKPoint(cubicTo.X2, cubicTo.Y2), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(cubicTo.X2, cubicTo.Y2), pivot, cos, sin).Y),
                ArcToPathCommand arcTo => new ArcToPathCommand(
                    arcTo.Rx,
                    arcTo.Ry,
                    arcTo.XAxisRotate + rotationDegrees,
                    arcTo.LargeArc,
                    arcTo.Sweep,
                    RotatePoint(new SKPoint(arcTo.X, arcTo.Y), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(arcTo.X, arcTo.Y), pivot, cos, sin).Y),
                AddPolyPathCommand poly => new AddPolyPathCommand(RotatePoints(poly.Points, pivot, cos, sin), poly.Close),
                AddCirclePathCommand circle => new AddCirclePathCommand(
                    RotatePoint(new SKPoint(circle.X, circle.Y), pivot, cos, sin).X,
                    RotatePoint(new SKPoint(circle.X, circle.Y), pivot, cos, sin).Y,
                    circle.Radius),
                _ => path.Commands[i]
            };
        }
    }

    /// <summary>
    /// Replaces <see cref="AddRectPathCommand"/>, <see cref="AddRoundRectPathCommand"/> and <see cref="AddOvalPathCommand"/>
    /// with the equivalent closed contour of move, line and arc commands (clockwise from the same start points Skia
    /// uses), so that a rotation can map every command.
    /// </summary>
    internal static void ExpandAxisAlignedShapeCommands(SKPath path)
    {
        for (var i = path.Count - 1; i >= 0; i--)
        {
            List<PathCommand>? contour = path[i] switch
            {
                AddRectPathCommand rect => CreateRectContour(rect.Rect),
                AddRoundRectPathCommand roundRect => CreateRoundRectContour(roundRect.Rect, roundRect.Rx, roundRect.Ry),
                AddOvalPathCommand oval => CreateOvalContour(oval.Rect),
                _ => null
            };

            if (contour is null)
            {
                continue;
            }

            path.RemoveAt(i);
            for (var j = 0; j < contour.Count; j++)
            {
                path.Insert(i + j, contour[j]);
            }
        }
    }

    private static List<PathCommand> CreateRectContour(SKRect rect)
    {
        return new List<PathCommand>
        {
            new MoveToPathCommand(rect.Left, rect.Top),
            new LineToPathCommand(rect.Right, rect.Top),
            new LineToPathCommand(rect.Right, rect.Bottom),
            new LineToPathCommand(rect.Left, rect.Bottom),
            new ClosePathCommand()
        };
    }

    private static List<PathCommand> CreateOvalContour(SKRect rect)
    {
        var rx = rect.Width / 2f;
        var ry = rect.Height / 2f;
        var cx = rect.Left + rx;
        var cy = rect.Top + ry;
        return new List<PathCommand>
        {
            new MoveToPathCommand(rect.Right, cy),
            new ArcToPathCommand(rx, ry, 0f, SKPathArcSize.Small, SKPathDirection.Clockwise, rect.Left, cy),
            new ArcToPathCommand(rx, ry, 0f, SKPathArcSize.Small, SKPathDirection.Clockwise, rect.Right, cy),
            new ClosePathCommand()
        };
    }

    private static List<PathCommand> CreateRoundRectContour(SKRect rect, float rx, float ry)
    {
        rx = Math.Min(Math.Abs(rx), rect.Width / 2f);
        ry = Math.Min(Math.Abs(ry), rect.Height / 2f);
        if (!(rx > 0f) || !(ry > 0f))
        {
            return CreateRectContour(rect);
        }

        const SKPathArcSize small = SKPathArcSize.Small;
        const SKPathDirection clockwise = SKPathDirection.Clockwise;
        return new List<PathCommand>
        {
            new MoveToPathCommand(rect.Left + rx, rect.Top),
            new LineToPathCommand(rect.Right - rx, rect.Top),
            new ArcToPathCommand(rx, ry, 0f, small, clockwise, rect.Right, rect.Top + ry),
            new LineToPathCommand(rect.Right, rect.Bottom - ry),
            new ArcToPathCommand(rx, ry, 0f, small, clockwise, rect.Right - rx, rect.Bottom),
            new LineToPathCommand(rect.Left + rx, rect.Bottom),
            new ArcToPathCommand(rx, ry, 0f, small, clockwise, rect.Left, rect.Bottom - ry),
            new LineToPathCommand(rect.Left, rect.Top + ry),
            new ArcToPathCommand(rx, ry, 0f, small, clockwise, rect.Left + rx, rect.Top),
            new ClosePathCommand()
        };
    }

    private static void ScalePathX(SKPath path, SKPoint pivot, float scaleX)
    {
        if (scaleX == 1f || path.Commands is null || path.Commands.Count == 0)
        {
            return;
        }

        static float ScaleCoordinate(float value, float pivotCoordinate, float scale)
        {
            return pivotCoordinate + ((value - pivotCoordinate) * scale);
        }

        for (var i = 0; i < path.Commands.Count; i++)
        {
            path.Commands[i] = path.Commands[i] switch
            {
                MoveToPathCommand moveTo => new MoveToPathCommand(
                    ScaleCoordinate(moveTo.X, pivot.X, scaleX),
                    moveTo.Y),
                LineToPathCommand lineTo => new LineToPathCommand(
                    ScaleCoordinate(lineTo.X, pivot.X, scaleX),
                    lineTo.Y),
                QuadToPathCommand quadTo => new QuadToPathCommand(
                    ScaleCoordinate(quadTo.X0, pivot.X, scaleX),
                    quadTo.Y0,
                    ScaleCoordinate(quadTo.X1, pivot.X, scaleX),
                    quadTo.Y1),
                CubicToPathCommand cubicTo => new CubicToPathCommand(
                    ScaleCoordinate(cubicTo.X0, pivot.X, scaleX),
                    cubicTo.Y0,
                    ScaleCoordinate(cubicTo.X1, pivot.X, scaleX),
                    cubicTo.Y1,
                    ScaleCoordinate(cubicTo.X2, pivot.X, scaleX),
                    cubicTo.Y2),
                ArcToPathCommand arcTo => new ArcToPathCommand(
                    arcTo.Rx * Math.Abs(scaleX),
                    arcTo.Ry,
                    arcTo.XAxisRotate,
                    arcTo.LargeArc,
                    arcTo.Sweep,
                    ScaleCoordinate(arcTo.X, pivot.X, scaleX),
                    arcTo.Y),
                AddPolyPathCommand poly => new AddPolyPathCommand(ScalePointsX(poly.Points, pivot.X, scaleX), poly.Close),
                AddCirclePathCommand circle => new AddOvalPathCommand(SKRect.Create(
                    ScaleCoordinate(circle.X - circle.Radius, pivot.X, scaleX),
                    circle.Y - circle.Radius,
                    circle.Radius * 2f * Math.Abs(scaleX),
                    circle.Radius * 2f)),
                AddRectPathCommand rect => new AddRectPathCommand(SKRect.Create(
                    ScaleCoordinate(rect.Rect.Left, pivot.X, scaleX),
                    rect.Rect.Top,
                    rect.Rect.Width * Math.Abs(scaleX),
                    rect.Rect.Height)),
                AddRoundRectPathCommand roundRect => new AddRoundRectPathCommand(
                    SKRect.Create(
                        ScaleCoordinate(roundRect.Rect.Left, pivot.X, scaleX),
                        roundRect.Rect.Top,
                        roundRect.Rect.Width * Math.Abs(scaleX),
                        roundRect.Rect.Height),
                    roundRect.Rx * Math.Abs(scaleX),
                    roundRect.Ry),
                AddOvalPathCommand oval => new AddOvalPathCommand(SKRect.Create(
                    ScaleCoordinate(oval.Rect.Left, pivot.X, scaleX),
                    oval.Rect.Top,
                    oval.Rect.Width * Math.Abs(scaleX),
                    oval.Rect.Height)),
                _ => path.Commands[i]
            };
        }
    }
}
