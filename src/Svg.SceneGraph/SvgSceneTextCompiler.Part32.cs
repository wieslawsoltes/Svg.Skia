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

    private static SKPoint RotateTextPathTangent(SKPoint tangent, float rotationDegrees)
    {
        if (Math.Abs(rotationDegrees) <= 0.001f)
        {
            return tangent;
        }

        var rotationRadians = rotationDegrees * ((float)Math.PI / 180f);
        var cos = (float)Math.Cos(rotationRadians);
        var sin = (float)Math.Sin(rotationRadians);
        return new SKPoint(
            (tangent.X * cos) - (tangent.Y * sin),
            (tangent.X * sin) + (tangent.Y * cos));
    }

    private static string CreateCodepointRangeText(IReadOnlyList<string> codepoints, int startIndex, int count)
    {
        if (count <= 0 || startIndex < 0)
        {
            return string.Empty;
        }

        if (count == 1)
        {
            return codepoints[startIndex];
        }

        var length = 0;
        for (var i = 0; i < count; i++)
        {
            length += codepoints[startIndex + i].Length;
        }

        var builder = new StringBuilder(length);
        for (var i = 0; i < count; i++)
        {
            builder.Append(codepoints[startIndex + i]);
        }

        return builder.ToString();
    }

    private static IReadOnlyList<float> CreateTextPathPlacementAdvances(
        string text,
        IReadOnlyList<string> codepoints,
        IReadOnlyList<float> naturalAdvances)
    {
        if (naturalAdvances.Count >= codepoints.Count &&
            (codepoints.Count <= 1 || IsSimpleAsciiSequentialCompileText(text) || !MayNeedClusteredNaturalCodepointAdvances(codepoints)))
        {
            return naturalAdvances;
        }

        var advances = new float[codepoints.Count];
        for (var i = 0; i < codepoints.Count && i < naturalAdvances.Count; i++)
        {
            advances[i] = naturalAdvances[i];
        }

        if (string.IsNullOrEmpty(text) || codepoints.Count <= 1)
        {
            return advances;
        }

        var clusterStarts = SvgTextBoundaryResolver.Default.GetGraphemeClusterStartCharIndexes(text);
        if (clusterStarts.Count == 0)
        {
            return advances;
        }

        if (clusterStarts.Count >= codepoints.Count)
        {
            return advances;
        }

        var codepointCharOffsets = CreateCodepointCharOffsets(codepoints);
        for (var clusterIndex = 0; clusterIndex < clusterStarts.Count; clusterIndex++)
        {
            var clusterStart = clusterStarts[clusterIndex];
            var clusterEnd = clusterIndex + 1 < clusterStarts.Count
                ? clusterStarts[clusterIndex + 1]
                : text.Length;
            var firstCodepointIndex = GetCodepointIndexFromCharOffset(codepointCharOffsets, clusterStart);
            var endCodepointIndex = GetTextPathCodepointBoundaryIndex(codepointCharOffsets, clusterEnd);
            if (firstCodepointIndex < 0 || endCodepointIndex < 0)
            {
                continue;
            }

            var codepointCount = endCodepointIndex - firstCodepointIndex;
            if (codepointCount <= 1)
            {
                continue;
            }

            var clusterAdvance = 0f;
            for (var i = firstCodepointIndex; i < endCodepointIndex && i < naturalAdvances.Count; i++)
            {
                clusterAdvance += naturalAdvances[i];
            }

            if (!IsValidPositiveAdvance(clusterAdvance))
            {
                continue;
            }

            var codepointAdvance = clusterAdvance / codepointCount;
            for (var i = firstCodepointIndex; i < endCodepointIndex; i++)
            {
                advances[i] = codepointAdvance;
            }
        }

        return advances;
    }

    private static int GetTextPathCodepointBoundaryIndex(IReadOnlyList<int> codepointCharOffsets, int charOffset)
    {
        for (var i = 0; i < codepointCharOffsets.Count; i++)
        {
            if (codepointCharOffsets[i] == charOffset)
            {
                return i;
            }
        }

        return -1;
    }

    private static float GetTextPathCursorDistance(SvgTextPath svgTextPath, float pathLength, float textEndOffset)
        => IsVerticalWritingMode(svgTextPath) ? textEndOffset : pathLength;

    private static void AdvanceTextPathPosition(
        IReadOnlyList<PathSample> pathSamples,
        float distance,
        float endVOffset,
        bool isClosedLoop,
        ref float currentX,
        ref float currentY)
    {
        if (pathSamples.Count > 1 && isClosedLoop)
        {
            var pathLength = pathSamples[pathSamples.Count - 1].Distance;
            distance = NormalizeClosedPathDistance(distance, pathLength);
        }

        if (!TryGetTextPathCurrentPosition(pathSamples, distance, endVOffset, out var endPoint))
        {
            return;
        }

        currentX = endPoint.X;
        currentY = endPoint.Y;
    }

    private static bool TryGetTextPathCurrentPosition(
        IReadOnlyList<PathSample> pathSamples,
        float distance,
        float vOffset,
        out SKPoint point)
    {
        var plannerSamples = GetTextPathPlannerSamples(pathSamples);
        return SvgTextPathLayoutPlanner.TryGetCurrentPosition(plannerSamples, distance, vOffset, isClosedLoop: false, out point, out _);
    }

    private static bool TryProjectPointOntoTextPath(
        IReadOnlyList<PathSample> pathSamples,
        SKPoint targetPoint,
        out float distance,
        out float vOffset)
    {
        var plannerSamples = GetTextPathPlannerSamples(pathSamples);
        if (SvgTextPathLayoutPlanner.TryProjectPointOntoPath(plannerSamples, targetPoint, out distance, out vOffset))
        {
            return true;
        }

        distance = pathSamples.Count > 0 ? pathSamples[0].Distance : 0f;
        vOffset = pathSamples.Count > 0 ? Distance(pathSamples[0].Point, targetPoint) : 0f;
        return pathSamples.Count > 0;
    }

    private static bool TryGetTextPathPoint(
        float distance,
        float vOffset,
        IReadOnlyList<PathSample> pathSamples,
        out SKPoint point,
        out SKPoint tangent)
    {
        point = default;
        tangent = new SKPoint(1f, 0f);
        if (!TryGetPathPointAndTangent(pathSamples, distance, out var rawPoint, out tangent))
        {
            return false;
        }

        var normal = Normalize(new SKPoint(-tangent.Y, tangent.X));
        point = new SKPoint(rawPoint.X + (normal.X * vOffset), rawPoint.Y + (normal.Y * vOffset));
        return true;
    }

    private static bool TryGetTextPathPoint(
        float distance,
        float vOffset,
        IReadOnlyList<PathSample> pathSamples,
        out SKPoint point)
    {
        return TryGetTextPathPoint(distance, vOffset, pathSamples, out point, out _);
    }

    private static float NormalizeClosedPathDistance(float distance, float pathLength)
    {
        if (pathLength <= 0f)
        {
            return distance;
        }

        var normalized = distance % pathLength;
        return normalized < 0f
            ? normalized + pathLength
            : normalized;
    }

    private static void ResolveTextPathChunkOffsets(
        SvgTextPath svgTextPath,
        bool useCurrentPositionOffset,
        float currentX,
        float currentY,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        IReadOnlyList<PathSample> pathSamples,
        out float horizontalOffset,
        out float verticalOffset)
    {
        horizontalOffset = 0f;
        verticalOffset = 0f;

        if (svgTextPath.Parent is SvgTextBase parentTextBase &&
            !IsVerticalWritingMode(svgTextPath) &&
            parentTextBase.Dy.Count > 0)
        {
            verticalOffset = ResolveTextUnitValue(parentTextBase.Dy[0], UnitRenderingType.VerticalOffset, parentTextBase, viewport, assetLoader);
        }

        if (useCurrentPositionOffset)
        {
            horizontalOffset = currentX;
            return;
        }
    }

    private static int EstimatePathSampleCapacity(SKPath path, float samplingScale)
    {
        if (path.Commands is null || path.Commands.Count == 0)
        {
            return 0;
        }

        samplingScale = NormalizeTextPathSamplingScale(samplingScale);
        var capacity = 0;
        var current = default(SKPoint);
        var figureStart = default(SKPoint);
        var hasCurrent = false;

        void AddCapacity(int count)
        {
            if (count <= 0)
            {
                return;
            }

            capacity = capacity > int.MaxValue - count
                ? int.MaxValue
                : capacity + count;
        }

        void CloseCurrentSample()
        {
            current = figureStart;
            AddCapacity(1);
        }

        void AppendEllipseSamples(float cx, float cy, float rx, float ry)
        {
            if (rx <= 0f || ry <= 0f)
            {
                return;
            }

            var steps = ResolveTextPathFixedSteps(MaxEllipseSteps, samplingScale, MaxEllipseSteps, MaxTextPathCurveSteps);
            AddCapacity(steps + 1);
            current = new SKPoint(cx + rx, cy);
            figureStart = current;
            hasCurrent = true;
        }

        void AppendRoundRectSamples(SKRect rect, float rx, float ry)
        {
            if (rect.Width <= 0f || rect.Height <= 0f)
            {
                return;
            }

            rx = Math.Min(Math.Abs(rx), rect.Width / 2f);
            ry = Math.Min(Math.Abs(ry), rect.Height / 2f);
            if (rx <= 0f || ry <= 0f)
            {
                AddCapacity(5);
                current = rect.TopLeft;
                figureStart = current;
                hasCurrent = true;
                return;
            }

            var arcSteps = ResolveTextPathFixedSteps(32, samplingScale, 32, MaxTextPathCurveSteps);
            AddCapacity(6 + (4 * arcSteps));
            current = new SKPoint(rect.Left + rx, rect.Top);
            figureStart = current;
            hasCurrent = true;
        }

        for (var i = 0; i < path.Commands.Count; i++)
        {
            switch (path.Commands[i])
            {
                case MoveToPathCommand moveTo:
                    current = new SKPoint(moveTo.X, moveTo.Y);
                    figureStart = current;
                    hasCurrent = true;
                    AddCapacity(1);
                    break;

                case LineToPathCommand lineTo when hasCurrent:
                    current = new SKPoint(lineTo.X, lineTo.Y);
                    AddCapacity(1);
                    break;

                case QuadToPathCommand quadTo when hasCurrent:
                    {
                        var control = new SKPoint(quadTo.X0, quadTo.Y0);
                        var end = new SKPoint(quadTo.X1, quadTo.Y1);
                        AddCapacity(ResolveTextPathCurveSteps(ApproximateQuadraticLength(current, control, end), samplingScale, 96));
                        current = end;
                    }
                    break;

                case CubicToPathCommand cubicTo when hasCurrent:
                    {
                        var control1 = new SKPoint(cubicTo.X0, cubicTo.Y0);
                        var control2 = new SKPoint(cubicTo.X1, cubicTo.Y1);
                        var end = new SKPoint(cubicTo.X2, cubicTo.Y2);
                        AddCapacity(ResolveTextPathCurveSteps(ApproximateCubicLength(current, control1, control2, end), samplingScale, 128));
                        current = end;
                    }
                    break;

                case ArcToPathCommand arcTo when hasCurrent:
                    {
                        var end = new SKPoint(arcTo.X, arcTo.Y);
                        AddCapacity(TryGetArcParameters(current, end, arcTo.Rx, arcTo.Ry, arcTo.XAxisRotate, arcTo.LargeArc, arcTo.Sweep, out var parameters)
                            ? ResolveArcSampleSteps(parameters, samplingScale)
                            : 1);
                        current = end;
                    }
                    break;

                case ClosePathCommand _ when hasCurrent:
                    CloseCurrentSample();
                    break;

                case AddRectPathCommand addRect:
                    if (addRect.Rect.Width > 0f && addRect.Rect.Height > 0f)
                    {
                        AddCapacity(5);
                        current = addRect.Rect.TopLeft;
                        figureStart = current;
                        hasCurrent = true;
                    }

                    break;

                case AddRoundRectPathCommand addRoundRect:
                    AppendRoundRectSamples(addRoundRect.Rect, addRoundRect.Rx, addRoundRect.Ry);
                    break;

                case AddOvalPathCommand addOval:
                    AppendEllipseSamples(
                        (addOval.Rect.Left + addOval.Rect.Right) / 2f,
                        (addOval.Rect.Top + addOval.Rect.Bottom) / 2f,
                        addOval.Rect.Width / 2f,
                        addOval.Rect.Height / 2f);
                    break;

                case AddCirclePathCommand addCircle:
                    AppendEllipseSamples(addCircle.X, addCircle.Y, Math.Abs(addCircle.Radius), Math.Abs(addCircle.Radius));
                    break;

                case AddPolyPathCommand addPoly when addPoly.Points is { Count: > 0 } points:
                    AddCapacity(points.Count + (addPoly.Close ? 1 : 0));
                    current = addPoly.Close ? points[0] : points[points.Count - 1];
                    figureStart = points[0];
                    hasCurrent = true;
                    break;
            }
        }

        return capacity;
    }
}
