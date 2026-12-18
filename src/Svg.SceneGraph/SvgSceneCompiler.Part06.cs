using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg;
using Svg.DataTypes;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public static partial class SvgSceneCompiler
{

    private static void AddMarkerSegment(
        List<MarkerVertex> vertices,
        SKPoint start,
        SKPoint end,
        SKPoint startTangent,
        SKPoint endTangent)
    {
        if (vertices.Count <= 0 || !AreSamePoint(vertices[vertices.Count - 1].Point, start))
        {
            AddMarkerVertex(vertices, start, startsSubpath: true);
        }

        SetOutgoingTangent(vertices[vertices.Count - 1], startTangent);
        var endVertex = AddMarkerVertex(vertices, end, startsSubpath: false);
        SetIncomingTangent(endVertex, endTangent);
    }

    private static MarkerVertex AddMarkerVertex(List<MarkerVertex> vertices, SKPoint point, bool startsSubpath)
    {
        var vertex = new MarkerVertex(point, startsSubpath);
        vertices.Add(vertex);
        return vertex;
    }

    private static void SetIncomingTangent(MarkerVertex vertex, SKPoint tangent)
    {
        if (IsUsableVector(tangent))
        {
            vertex.IncomingTangent = tangent;
        }
    }

    private static void SetOutgoingTangent(MarkerVertex vertex, SKPoint tangent)
    {
        if (IsUsableVector(tangent))
        {
            vertex.OutgoingTangent = tangent;
        }
    }

    private static float GetMarkerAngle(IReadOnlyList<MarkerVertex> vertices, int index, MarkerPlacement placement)
    {
        var hasIncoming = TryGetIncomingTangent(vertices, index, out var incoming);
        var hasOutgoing = TryGetOutgoingTangent(vertices, index, out var outgoing);

        return placement switch
        {
            MarkerPlacement.Start when hasOutgoing => GetVectorAngle(outgoing),
            MarkerPlacement.Start when hasIncoming => GetVectorAngle(incoming),
            MarkerPlacement.End when hasIncoming => GetVectorAngle(incoming),
            MarkerPlacement.End when hasOutgoing => GetVectorAngle(outgoing),
            MarkerPlacement.Mid when hasIncoming && hasOutgoing => AverageAngles(GetVectorAngle(incoming), GetVectorAngle(outgoing)),
            MarkerPlacement.Mid when hasOutgoing => GetVectorAngle(outgoing),
            MarkerPlacement.Mid when hasIncoming => GetVectorAngle(incoming),
            _ => 0f
        };
    }

    private static bool TryGetIncomingTangent(IReadOnlyList<MarkerVertex> vertices, int index, out SKPoint tangent)
    {
        if (IsUsableVector(vertices[index].IncomingTangent, out tangent))
        {
            return true;
        }

        for (var i = index - 1; i >= 0 && !vertices[i + 1].StartsSubpath; i--)
        {
            if (IsUsableVector(vertices[i].IncomingTangent, out tangent) ||
                IsUsableVector(vertices[i].OutgoingTangent, out tangent))
            {
                return true;
            }
        }

        tangent = default;
        return false;
    }

    private static bool TryGetOutgoingTangent(IReadOnlyList<MarkerVertex> vertices, int index, out SKPoint tangent)
    {
        if (IsUsableVector(vertices[index].OutgoingTangent, out tangent))
        {
            return true;
        }

        for (var i = index + 1; i < vertices.Count && !vertices[i].StartsSubpath; i++)
        {
            if (IsUsableVector(vertices[i].OutgoingTangent, out tangent) ||
                IsUsableVector(vertices[i].IncomingTangent, out tangent))
            {
                return true;
            }
        }

        tangent = default;
        return false;
    }

    private static SKPoint FirstUsableVector(params SKPoint[] vectors)
    {
        for (var i = 0; i < vectors.Length; i++)
        {
            if (IsUsableVector(vectors[i]))
            {
                return vectors[i];
            }
        }

        return default;
    }

    private static bool IsUsableVector(SKPoint vector)
    {
        return Math.Abs(vector.X) > 0.001f ||
               Math.Abs(vector.Y) > 0.001f;
    }

    private static bool IsUsableVector(SKPoint? vector, out SKPoint value)
    {
        if (vector is { } candidate && IsUsableVector(candidate))
        {
            value = candidate;
            return true;
        }

        value = default;
        return false;
    }

    private static SKPoint Subtract(SKPoint point, SKPoint origin)
    {
        return new SKPoint(point.X - origin.X, point.Y - origin.Y);
    }

    private static float GetVectorAngle(SKPoint vector)
    {
        return (float)(Math.Atan2(vector.Y, vector.X) * 180.0 / Math.PI);
    }

    private static float AverageAngles(float angle1, float angle2)
    {
        return angle1 + (NormalizeSignedAngle(angle2 - angle1) / 2f);
    }

    private static float NormalizeSignedAngle(float angle)
    {
        angle %= 360f;
        if (angle > 180f)
        {
            angle -= 360f;
        }
        else if (angle <= -180f)
        {
            angle += 360f;
        }

        return angle;
    }

    private static bool TryGetArcTangents(SKPoint start, ArcToPathCommand arcTo, out SKPoint startTangent, out SKPoint endTangent)
    {
        var end = new SKPoint(arcTo.X, arcTo.Y);
        if (!TryGetArcParameters(start, end, arcTo.Rx, arcTo.Ry, arcTo.XAxisRotate, arcTo.LargeArc, arcTo.Sweep, out var parameters))
        {
            startTangent = default;
            endTangent = default;
            return false;
        }

        var direction = parameters.DeltaAngle < 0f ? -1f : 1f;
        startTangent = GetArcTangent(parameters, parameters.StartAngle, direction);
        endTangent = GetArcTangent(parameters, parameters.StartAngle + parameters.DeltaAngle, direction);
        return true;
    }

    private static SKPoint GetArcTangent(ArcParameters parameters, float angle, float direction)
    {
        var cosTheta = (float)Math.Cos(angle);
        var sinTheta = (float)Math.Sin(angle);
        return new SKPoint(
            ((-parameters.Rx * sinTheta * parameters.CosPhi) - (parameters.Ry * cosTheta * parameters.SinPhi)) * direction,
            ((-parameters.Rx * sinTheta * parameters.SinPhi) + (parameters.Ry * cosTheta * parameters.CosPhi)) * direction);
    }

    private static bool TryGetArcParameters(
        SKPoint start,
        SKPoint end,
        float rx,
        float ry,
        float angle,
        SKPathArcSize largeArc,
        SKPathDirection sweep,
        out ArcParameters parameters)
    {
        parameters = default;

        rx = Math.Abs(rx);
        ry = Math.Abs(ry);
        if (rx <= float.Epsilon || ry <= float.Epsilon || AreSamePoint(start, end))
        {
            return false;
        }

        var phi = angle * (float)Math.PI / 180f;
        var cosPhi = (float)Math.Cos(phi);
        var sinPhi = (float)Math.Sin(phi);

        var dx2 = (start.X - end.X) / 2f;
        var dy2 = (start.Y - end.Y) / 2f;
        var x1p = (cosPhi * dx2) + (sinPhi * dy2);
        var y1p = (-sinPhi * dx2) + (cosPhi * dy2);

        var rxsq = rx * rx;
        var rysq = ry * ry;
        var x1psq = x1p * x1p;
        var y1psq = y1p * y1p;

        var lambda = (x1psq / rxsq) + (y1psq / rysq);
        if (lambda > 1f)
        {
            var factor = (float)Math.Sqrt(lambda);
            rx *= factor;
            ry *= factor;
            rxsq = rx * rx;
            rysq = ry * ry;
        }

        var denominator = (rxsq * y1psq) + (rysq * x1psq);
        if (denominator <= float.Epsilon)
        {
            return false;
        }

        var sign = (largeArc == SKPathArcSize.Large) == (sweep == SKPathDirection.Clockwise) ? -1f : 1f;
        var sq = ((rxsq * rysq) - (rxsq * y1psq) - (rysq * x1psq)) / denominator;
        sq = Math.Max(sq, 0f);
        var coef = sign * (float)Math.Sqrt(sq);
        var cxp = coef * (rx * y1p / ry);
        var cyp = coef * (-ry * x1p / rx);

        var center = new SKPoint(
            (cosPhi * cxp) - (sinPhi * cyp) + ((start.X + end.X) / 2f),
            (sinPhi * cxp) + (cosPhi * cyp) + ((start.Y + end.Y) / 2f));

        var startAngle = (float)Math.Atan2((y1p - cyp) / ry, (x1p - cxp) / rx);
        var endAngle = (float)Math.Atan2((-y1p - cyp) / ry, (-x1p - cxp) / rx);
        var deltaAngle = endAngle - startAngle;
        if (sweep != SKPathDirection.Clockwise && deltaAngle > 0f)
        {
            deltaAngle -= (float)Math.PI * 2f;
        }
        else if (sweep == SKPathDirection.Clockwise && deltaAngle < 0f)
        {
            deltaAngle += (float)Math.PI * 2f;
        }

        parameters = new ArcParameters(center, rx, ry, startAngle, deltaAngle, cosPhi, sinPhi);
        return true;
    }

    private readonly record struct ArcParameters(
        SKPoint Center,
        float Rx,
        float Ry,
        float StartAngle,
        float DeltaAngle,
        float CosPhi,
        float SinPhi);

    private static bool AreSamePoint(SKPoint point1, SKPoint point2)
    {
        return Math.Abs(point1.X - point2.X) <= 0.001f &&
               Math.Abs(point1.Y - point2.Y) <= 0.001f;
    }

    private static bool TryCompileDirectMarkerNode(
        SvgMarker svgMarker,
        SvgVisualElement owner,
        SKPoint referencePoint,
        SKPoint markerPoint1,
        SKPoint markerPoint2,
        bool isStartMarker,
        SKRect contextPaintBounds,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? node)
    {
        var angle = 0f;
        if (svgMarker.Orient.IsAuto)
        {
            var xDiff = markerPoint2.X - markerPoint1.X;
            var yDiff = markerPoint2.Y - markerPoint1.Y;
            angle = (float)(Math.Atan2(yDiff, xDiff) * 180.0 / Math.PI);
            if (isStartMarker && svgMarker.Orient.IsAutoStartReverse)
            {
                angle += 180f;
            }
        }

        return TryCompileDirectMarkerNode(
            svgMarker,
            owner,
            referencePoint,
            angle,
            contextPaintBounds,
            viewport,
            parentTotalTransform,
            assetLoader,
            ignoreAttributes,
            compilationRootKey,
            compileContext,
            out node);
    }

    private static bool TryCompileDirectMarkerNode(
        SvgMarker svgMarker,
        SvgVisualElement owner,
        SKPoint referencePoint,
        SKPoint markerPoint1,
        SKPoint markerPoint2,
        SKPoint markerPoint3,
        SKRect contextPaintBounds,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? node)
    {
        var xDiff = markerPoint2.X - markerPoint1.X;
        var yDiff = markerPoint2.Y - markerPoint1.Y;
        var angle1 = (float)(Math.Atan2(yDiff, xDiff) * 180.0 / Math.PI);
        xDiff = markerPoint3.X - markerPoint2.X;
        yDiff = markerPoint3.Y - markerPoint2.Y;
        var angle2 = (float)(Math.Atan2(yDiff, xDiff) * 180.0 / Math.PI);

        return TryCompileDirectMarkerNode(
            svgMarker,
            owner,
            referencePoint,
            AverageAngles(angle1, angle2),
            contextPaintBounds,
            viewport,
            parentTotalTransform,
            assetLoader,
            ignoreAttributes,
            compilationRootKey,
            compileContext,
            out node);
    }

    private static bool TryCompileDirectMarkerNode(
        SvgMarker svgMarker,
        SvgVisualElement owner,
        SKPoint referencePoint,
        float angle,
        SKRect contextPaintBounds,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        string? compilationRootKey,
        SvgSceneCompileContext compileContext,
        out SvgSceneNode? node)
    {
        node = null;

        if (!HasMarkerVisualChildren(svgMarker))
        {
            return false;
        }

        var strokeWidth = owner.StrokeWidth.ToDeviceValue(UnitRenderingType.Other, svgMarker, viewport);
        var refX = svgMarker.RefX.ToDeviceValue(UnitRenderingType.Horizontal, svgMarker, viewport);
        var refY = svgMarker.RefY.ToDeviceValue(UnitRenderingType.Vertical, svgMarker, viewport);
        var markerWidth = svgMarker.MarkerWidth.ToDeviceValue(UnitRenderingType.Other, svgMarker, viewport);
        var markerHeight = svgMarker.MarkerHeight.ToDeviceValue(UnitRenderingType.Other, svgMarker, viewport);
        if (markerWidth <= 0f || markerHeight <= 0f)
        {
            return false;
        }

        var markerViewport = SKRect.Create(0f, 0f, markerWidth, markerHeight);
        var viewBoxTransform = HasValidViewBox(svgMarker.ViewBox)
            ? TransformsService.ToMatrix(svgMarker.ViewBox, svgMarker.AspectRatio, 0f, 0f, markerWidth, markerHeight)
            : SKMatrix.Identity;
        var mappedReferencePoint = viewBoxTransform.MapPoint(new SKPoint(refX, refY));

        var markerMatrix = SKMatrix.Identity;
        markerMatrix = markerMatrix.PreConcat(SKMatrix.CreateTranslation(referencePoint.X, referencePoint.Y));
        markerMatrix = markerMatrix.PreConcat(SKMatrix.CreateRotationDegrees(svgMarker.Orient.IsAuto ? angle : svgMarker.Orient.Angle));

        switch (svgMarker.MarkerUnits)
        {
            case SvgMarkerUnits.StrokeWidth:
                markerMatrix = markerMatrix.PreConcat(SKMatrix.CreateScale(strokeWidth, strokeWidth));
                markerMatrix = markerMatrix.PreConcat(SKMatrix.CreateTranslation(-mappedReferencePoint.X, -mappedReferencePoint.Y));
                markerMatrix = markerMatrix.PreConcat(viewBoxTransform);
                break;
            case SvgMarkerUnits.UserSpaceOnUse:
                markerMatrix = markerMatrix.PreConcat(SKMatrix.CreateTranslation(-mappedReferencePoint.X, -mappedReferencePoint.Y));
                markerMatrix = markerMatrix.PreConcat(viewBoxTransform);
                break;
        }

        var transform = TransformsService.ToMatrix(svgMarker.Transforms);
        transform = transform.PreConcat(markerMatrix);

        node = new SvgSceneNode(
            SvgSceneNodeKind.Marker,
            svgMarker,
            compileContext.GetElementAddressKey(svgMarker),
            GetElementTypeName(svgMarker),
            compilationRootKey,
            isCompilationRootBoundary: false)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsRenderable = true,
            IsAntialias = PaintingService.IsAntialias(svgMarker),
            Transform = transform,
            TotalTransform = parentTotalTransform.PreConcat(transform),
            Fill = null,
            Stroke = null
        };
        var ownFeatureFlags = svgMarker.GetOwnCascadedStyleFeatureFlags(GetRequestedCascadedStyleFeatureFlags(svgMarker));
        AssignRetainedVisualState(
            node,
            svgMarker,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));
        AssignRetainedResourceKeys(node, svgMarker, compileContext);
        node.IsVisible = true;
        node.IsDisplayNone = false;

        switch (GetMarkerOverflow(svgMarker))
        {
            case SvgOverflow.Auto:
            case SvgOverflow.Visible:
            case SvgOverflow.Inherit:
                break;
            default:
                node.InnerClip = GetMarkerInnerClip(markerViewport, viewBoxTransform);
                break;
        }

        var hasCompiledChild = false;
        using (compileContext.PushContextPaint(owner, contextPaintBounds))
        {
            for (var i = 0; i < svgMarker.Children.Count; i++)
            {
                if (svgMarker.Children[i] is not SvgVisualElement markerChild)
                {
                    continue;
                }

                _ = compileContext.GetChildElementAddressKey(svgMarker, i);
                var childNode = CompileElementNode(
                    markerChild,
                    viewport,
                    node.TotalTransform,
                    assetLoader,
                    DrawAttributes.Display | DrawAttributes.Markers | ignoreAttributes,
                    compilationRootKey,
                    createOwnCompilationRootBoundary: false,
                    compileContext);

                if (childNode is null)
                {
                    continue;
                }

                ResetGeneratedDisplayState(childNode);
                node.AddChild(childNode, svgMarker.Children.Count);
                hasCompiledChild = true;
            }
        }

        if (!hasCompiledChild)
        {
            node = null;
            return false;
        }

        FinalizeDirectStructuralBounds(node, parentTotalTransform);
        return true;
    }

    private static SvgOverflow GetMarkerOverflow(SvgMarker svgMarker)
    {
        return TryGetSpecifiedOverflow(svgMarker, out var overflow)
            ? overflow
            : svgMarker.Overflow;
    }

    private static bool TryGetSpecifiedOverflow(SvgElement element, out SvgOverflow overflow)
    {
        if (element.TryGetOwnCascadedStyleDeclarationValue("overflow", out var styleOverflow) &&
            TryParseOverflow(styleOverflow, out overflow))
        {
            return true;
        }

        if (SvgService.TryGetAttribute(element, "overflow", out var attributeOverflow) &&
            TryParseOverflow(attributeOverflow, out overflow))
        {
            return true;
        }

        overflow = SvgOverflow.Hidden;
        return false;
    }

    private static bool TryParseOverflow(string value, out SvgOverflow overflow)
    {
        try
        {
            if (new SvgOverflowConverter().ConvertFromString(value) is SvgOverflow parsedOverflow)
            {
                overflow = parsedOverflow;
                return true;
            }
        }
        catch (Exception ex) when (ex is ArgumentException or FormatException or NotSupportedException)
        {
        }

        overflow = SvgOverflow.Hidden;
        return false;
    }

    private static bool HasValidViewBox(SvgViewBox viewBox)
    {
        return viewBox != SvgViewBox.Empty &&
               viewBox.Width > 0f &&
               viewBox.Height > 0f;
    }

    private static SKRect GetMarkerInnerClip(SKRect markerViewport, SKMatrix viewBoxTransform)
    {
        return viewBoxTransform.TryInvert(out var inverse)
            ? inverse.MapRect(markerViewport)
            : markerViewport;
    }

    private static void ResetGeneratedDisplayState(SvgSceneNode node)
    {
        using var processingScope = SvgProcessingLimits.Enter("scene traversal");
        node.IsDisplayNone = false;

        for (var i = 0; i < node.Children.Count; i++)
        {
            ResetGeneratedDisplayState(node.Children[i]);
        }
    }
}
