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

    private static void ResolveImageAutoSize(SKRect srcRect, bool hasExplicitWidth, bool hasExplicitHeight, ref float width, ref float height)
    {
        if (srcRect.Width <= 0f || srcRect.Height <= 0f)
        {
            return;
        }

        if (!hasExplicitWidth && !hasExplicitHeight)
        {
            width = srcRect.Width;
            height = srcRect.Height;
            return;
        }

        if (!hasExplicitWidth && height > 0f)
        {
            width = height * srcRect.Width / srcRect.Height;
            return;
        }

        if (!hasExplicitHeight && width > 0f)
        {
            height = width * srcRect.Height / srcRect.Width;
        }
    }

    /// <summary>
    /// <c>image-rendering: pixelated | crisp-edges</c> (CSS Images 3, SVG 2) scales raster images with
    /// nearest-neighbour sampling, as Chrome does; every other value, including the SVG 1.1
    /// <c>optimizeSpeed</c>/<c>optimizeQuality</c> keywords (smooth in Chrome too), keeps smooth resampling.
    /// </summary>
    internal static SKFilterQuality GetImageFilterQuality(SvgElement element)
        => element.ComputedStyle.TryGetPropertyValue("image-rendering", out var value) && IsNearestNeighbourImageRendering(value)
            ? SKFilterQuality.None
            : SKFilterQuality.High;

    internal static bool IsNearestNeighbourImageRendering(string? value)
    {
        var keyword = value?.Trim();
        return string.Equals(keyword, "pixelated", StringComparison.OrdinalIgnoreCase) ||
               string.Equals(keyword, "crisp-edges", StringComparison.OrdinalIgnoreCase);
    }

    private static SKPicture? CreateDirectImageModel(SKImage image, SKRect srcRect, SKRect destRect, SKFilterQuality filterQuality = SKFilterQuality.High)
    {
        var cullRect = CreateLocalCullRect(destRect);
        if (cullRect.IsEmpty)
        {
            return null;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        canvas.DrawImage(
            image,
            srcRect,
            destRect,
            new SKPaint
            {
                IsAntialias = true,
                FilterQuality = filterQuality
            });

        var picture = recorder.EndRecording();
        return picture.Commands is { Count: > 0 } ? picture : null;
    }

    private static bool TryUseBrokenImagePlaceholder(
        SvgSceneNode node,
        SvgImage svgImage,
        SKRect destRect,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader)
    {
        if (assetLoader is not ISvgBrokenImagePlaceholderOptions { EnableBrokenImagePlaceholders: true } ||
            destRect.IsEmpty ||
            destRect.Width <= 0f ||
            destRect.Height <= 0f)
        {
            return false;
        }

        node.GeometryBounds = destRect;
        node.Transform = TransformsService.ToMatrix(svgImage.Transforms, svgImage, destRect, viewport);
        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(destRect);
        node.Clip = MaskingService.GetClipRect(svgImage.Clip, destRect) ?? destRect;
        node.LocalModel = CreateBrokenImagePlaceholderModel(destRect);
        node.IsRenderable = node.LocalModel is not null;
        return node.IsRenderable;
    }

    private static SKPicture? CreateBrokenImagePlaceholderModel(SKRect destRect)
    {
        var cullRect = CreateLocalCullRect(destRect);
        if (cullRect.IsEmpty)
        {
            return null;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        var background = new SKPath();
        background.AddRect(destRect);
        canvas.DrawPath(
            background,
            new SKPaint
            {
                Style = SKPaintStyle.Fill,
                Color = new SKColor(0xF8, 0xF8, 0xF8, 0xFF)
            });

        var border = new SKPath();
        border.AddRect(destRect);
        canvas.DrawPath(
            border,
            new SKPaint
            {
                Style = SKPaintStyle.Stroke,
                StrokeWidth = 1f,
                IsAntialias = false,
                Color = new SKColor(0x66, 0x66, 0x66, 0xFF)
            });

        var diagonal = new SKPath();
        diagonal.MoveTo(destRect.Left, destRect.Top);
        diagonal.LineTo(destRect.Right, destRect.Bottom);
        diagonal.MoveTo(destRect.Right, destRect.Top);
        diagonal.LineTo(destRect.Left, destRect.Bottom);
        canvas.DrawPath(
            diagonal,
            new SKPaint
            {
                Style = SKPaintStyle.Stroke,
                StrokeWidth = 1f,
                IsAntialias = false,
                Color = new SKColor(0x99, 0x99, 0x99, 0xFF)
            });

        var picture = recorder.EndRecording();
        return picture.Commands is { Count: > 0 } ? picture : null;
    }

    private static SKRect CreateSourceRect(SvgDocument svgDocument, SKRect imageViewport)
    {
        var size = SvgService.GetDimensions(svgDocument);
        if ((size.Width <= 0f || size.Height <= 0f) && imageViewport.Width > 0f && imageViewport.Height > 0f)
        {
            size = SvgService.GetDimensions(svgDocument, imageViewport);
        }

        return size.Width > 0f && size.Height > 0f
            ? SKRect.Create(0f, 0f, size.Width, size.Height)
            : SKRect.Empty;
    }

    private static bool TryGetActiveSwitchChild(SvgSwitch svgSwitch, out SvgElement? activeChild)
    {
        foreach (var child in svgSwitch.Children)
        {
            if (!child.IsKnownElement())
            {
                continue;
            }

            if (child.PassesConditionalProcessing(DrawAttributes.None))
            {
                activeChild = child;
                return true;
            }
        }

        activeChild = null;
        return false;
    }

    private static T WithUseInstanceStyleScope<T>(SvgElement element, SvgUse useElement, Func<T> factory)
    {
        return element.WithUseInstanceStyleScope(useElement, factory);
    }

    private static void AppendDirectMarkers(
        SvgSceneNode node,
        SvgVisualElement markerElement,
        SKPath path,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes,
        SvgSceneCompileContext compileContext)
    {
        var markerVertices = CreateMarkerVertices(path);
        var markerVertexCount = markerVertices.Count;
        if (markerVertexCount <= 0)
        {
            return;
        }

        var markerParentTotalTransform = node.TotalTransform.IsIdentity ? parentTotalTransform : node.TotalTransform;
        var hitTestTarget = node.HitTestTargetElement ?? node.Element;

        var markerStart = GetEffectiveMarkerReferenceUri(markerElement, "marker-start", static element => element.MarkerStart);
        if (markerStart is not null &&
            !HasRecursiveMarkerReference(markerElement, static element => element.MarkerStart))
        {
            var marker = SvgService.GetReference<SvgMarker>(markerElement, markerStart);
            if (marker is not null)
            {
                var angle = GetMarkerAngle(markerVertices, 0, MarkerPlacement.Start);
                if (marker.Orient.IsAuto && marker.Orient.IsAutoStartReverse)
                {
                    angle += 180f;
                }

                if (TryCompileDirectMarkerNode(
                        marker,
                        markerElement,
                        markerVertices[0].Point,
                        angle,
                        node.GeometryBounds,
                        viewport,
                        markerParentTotalTransform,
                        assetLoader,
                        ignoreAttributes,
                        node.CompilationRootKey,
                        compileContext,
                        out var startMarkerNode) &&
                    startMarkerNode is not null)
                {
                    AssignGeneratedHitTestTarget(startMarkerNode, hitTestTarget);
                    node.AddChild(startMarkerNode);
                }
            }
        }

        var markerMid = GetEffectiveMarkerReferenceUri(markerElement, "marker-mid", static element => element.MarkerMid);
        if (markerMid is not null &&
            markerVertexCount > 2 &&
            !HasRecursiveMarkerReference(markerElement, static element => element.MarkerMid))
        {
            var marker = SvgService.GetReference<SvgMarker>(markerElement, markerMid);
            if (marker is not null)
            {
                for (var i = 1; i <= markerVertexCount - 2; i++)
                {
                    if (TryCompileDirectMarkerNode(
                            marker,
                            markerElement,
                            markerVertices[i].Point,
                            GetMarkerAngle(markerVertices, i, MarkerPlacement.Mid),
                            node.GeometryBounds,
                            viewport,
                            markerParentTotalTransform,
                            assetLoader,
                            ignoreAttributes,
                            node.CompilationRootKey,
                            compileContext,
                            out var midMarkerNode) &&
                        midMarkerNode is not null)
                    {
                        AssignGeneratedHitTestTarget(midMarkerNode, hitTestTarget);
                        node.AddChild(midMarkerNode);
                    }
                }
            }
        }

        var markerEnd = GetEffectiveMarkerReferenceUri(markerElement, "marker-end", static element => element.MarkerEnd);
        if (markerEnd is not null &&
            !HasRecursiveMarkerReference(markerElement, static element => element.MarkerEnd))
        {
            var marker = SvgService.GetReference<SvgMarker>(markerElement, markerEnd);
            if (marker is not null)
            {
                var lastIndex = markerVertexCount - 1;
                if (TryCompileDirectMarkerNode(
                        marker,
                        markerElement,
                        markerVertices[lastIndex].Point,
                        GetMarkerAngle(markerVertices, lastIndex, MarkerPlacement.End),
                        node.GeometryBounds,
                        viewport,
                        markerParentTotalTransform,
                        assetLoader,
                        ignoreAttributes,
                        node.CompilationRootKey,
                        compileContext,
                        out var endMarkerNode) &&
                    endMarkerNode is not null)
                {
                    AssignGeneratedHitTestTarget(endMarkerNode, hitTestTarget);
                    node.AddChild(endMarkerNode);
                }
            }
        }
    }

    private enum MarkerPlacement
    {
        Start,
        Mid,
        End
    }

    private sealed class MarkerVertex
    {
        public MarkerVertex(SKPoint point, bool startsSubpath)
        {
            Point = point;
            StartsSubpath = startsSubpath;
        }

        public SKPoint Point { get; }

        public bool StartsSubpath { get; }

        public SKPoint? IncomingTangent { get; set; }

        public SKPoint? OutgoingTangent { get; set; }
    }

    private static List<MarkerVertex> CreateMarkerVertices(SKPath path)
    {
        var vertices = new List<MarkerVertex>();
        if (path.Commands is not { } commands)
        {
            return vertices;
        }

        var current = default(SKPoint);
        var subpathStart = default(SKPoint);
        var haveCurrent = false;

        foreach (var command in commands)
        {
            switch (command)
            {
                case MoveToPathCommand moveTo:
                    current = new SKPoint(moveTo.X, moveTo.Y);
                    subpathStart = current;
                    haveCurrent = true;
                    AddMarkerVertex(vertices, current, startsSubpath: true);
                    break;

                case LineToPathCommand lineTo when haveCurrent:
                    {
                        var end = new SKPoint(lineTo.X, lineTo.Y);
                        var tangent = Subtract(end, current);
                        AddMarkerSegment(vertices, current, end, tangent, tangent);
                        current = end;
                        break;
                    }

                case QuadToPathCommand quadTo when haveCurrent:
                    {
                        var control = new SKPoint(quadTo.X0, quadTo.Y0);
                        var end = new SKPoint(quadTo.X1, quadTo.Y1);
                        var startTangent = FirstUsableVector(Subtract(control, current), Subtract(end, current));
                        var endTangent = FirstUsableVector(Subtract(end, control), Subtract(end, current));
                        AddMarkerSegment(vertices, current, end, startTangent, endTangent);
                        current = end;
                        break;
                    }

                case CubicToPathCommand cubicTo when haveCurrent:
                    {
                        var control1 = new SKPoint(cubicTo.X0, cubicTo.Y0);
                        var control2 = new SKPoint(cubicTo.X1, cubicTo.Y1);
                        var end = new SKPoint(cubicTo.X2, cubicTo.Y2);
                        var startTangent = FirstUsableVector(
                            Subtract(control1, current),
                            Subtract(control2, current),
                            Subtract(end, current));
                        var endTangent = FirstUsableVector(
                            Subtract(end, control2),
                            Subtract(end, control1),
                            Subtract(end, current));
                        AddMarkerSegment(vertices, current, end, startTangent, endTangent);
                        current = end;
                        break;
                    }

                case ArcToPathCommand arcTo when haveCurrent:
                    {
                        var end = new SKPoint(arcTo.X, arcTo.Y);
                        if (!TryGetArcTangents(current, arcTo, out var startTangent, out var endTangent))
                        {
                            startTangent = Subtract(end, current);
                            endTangent = startTangent;
                        }

                        AddMarkerSegment(vertices, current, end, startTangent, endTangent);
                        current = end;
                        break;
                    }

                case ClosePathCommand when haveCurrent:
                    AddCloseMarkerSegment(vertices, current, subpathStart);
                    current = subpathStart;
                    break;

                case AddPolyPathCommand addPoly:
                    AppendPolyMarkerVertices(vertices, addPoly.Points, addPoly.Close, ref current, ref subpathStart, ref haveCurrent);
                    break;

                case AddRectPathCommand addRect:
                    AppendRectMarkerVertices(vertices, addRect.Rect, ref current, ref subpathStart, ref haveCurrent);
                    break;

                case AddRoundRectPathCommand addRoundRect:
                    AppendRoundRectMarkerVertices(vertices, addRoundRect.Rect, addRoundRect.Rx, addRoundRect.Ry, ref current, ref subpathStart, ref haveCurrent);
                    break;

                case AddOvalPathCommand addOval:
                    AppendOvalMarkerVertices(vertices, addOval.Rect, ref current, ref subpathStart, ref haveCurrent);
                    break;

                case AddCirclePathCommand addCircle:
                    {
                        var radius = addCircle.Radius;
                        AppendOvalMarkerVertices(
                            vertices,
                            SKRect.Create(addCircle.X - radius, addCircle.Y - radius, radius * 2f, radius * 2f),
                            ref current,
                            ref subpathStart,
                            ref haveCurrent);
                        break;
                    }
            }
        }

        return vertices;
    }

    private static void AppendPolyMarkerVertices(
        List<MarkerVertex> vertices,
        IList<SKPoint>? points,
        bool close,
        ref SKPoint current,
        ref SKPoint subpathStart,
        ref bool haveCurrent)
    {
        if (points is not { Count: > 0 })
        {
            return;
        }

        current = points[0];
        subpathStart = current;
        haveCurrent = true;
        AddMarkerVertex(vertices, current, startsSubpath: true);

        for (var i = 1; i < points.Count; i++)
        {
            var end = points[i];
            var tangent = Subtract(end, current);
            AddMarkerSegment(vertices, current, end, tangent, tangent);
            current = end;
        }

        if (close)
        {
            AddCloseMarkerSegment(vertices, current, subpathStart);
            current = subpathStart;
        }
    }

    private static void AppendRectMarkerVertices(
        List<MarkerVertex> vertices,
        SKRect rect,
        ref SKPoint current,
        ref SKPoint subpathStart,
        ref bool haveCurrent)
    {
        if (rect.Width <= 0f || rect.Height <= 0f)
        {
            return;
        }

        var points = new[]
        {
            rect.TopLeft,
            new SKPoint(rect.Right, rect.Top),
            rect.BottomRight,
            new SKPoint(rect.Left, rect.Bottom)
        };
        AppendPolyMarkerVertices(vertices, points, close: true, ref current, ref subpathStart, ref haveCurrent);
    }

    private static void AppendRoundRectMarkerVertices(
        List<MarkerVertex> vertices,
        SKRect rect,
        float rx,
        float ry,
        ref SKPoint current,
        ref SKPoint subpathStart,
        ref bool haveCurrent)
    {
        if (rect.Width <= 0f || rect.Height <= 0f)
        {
            return;
        }

        rx = Math.Min(Math.Abs(rx), rect.Width / 2f);
        ry = Math.Min(Math.Abs(ry), rect.Height / 2f);
        if (rx <= 0f || ry <= 0f)
        {
            AppendRectMarkerVertices(vertices, rect, ref current, ref subpathStart, ref haveCurrent);
            return;
        }

        var kx = rx * 0.55228475f;
        var ky = ry * 0.55228475f;
        current = new SKPoint(rect.Left + rx, rect.Top);
        subpathStart = current;
        haveCurrent = true;
        AddMarkerVertex(vertices, current, startsSubpath: true);

        AddLineMarkerSegment(vertices, ref current, new SKPoint(rect.Right - rx, rect.Top));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(rect.Right - rx + kx, rect.Top), new SKPoint(rect.Right, rect.Top + ry - ky), new SKPoint(rect.Right, rect.Top + ry));
        AddLineMarkerSegment(vertices, ref current, new SKPoint(rect.Right, rect.Bottom - ry));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(rect.Right, rect.Bottom - ry + ky), new SKPoint(rect.Right - rx + kx, rect.Bottom), new SKPoint(rect.Right - rx, rect.Bottom));
        AddLineMarkerSegment(vertices, ref current, new SKPoint(rect.Left + rx, rect.Bottom));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(rect.Left + rx - kx, rect.Bottom), new SKPoint(rect.Left, rect.Bottom - ry + ky), new SKPoint(rect.Left, rect.Bottom - ry));
        AddLineMarkerSegment(vertices, ref current, new SKPoint(rect.Left, rect.Top + ry));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(rect.Left, rect.Top + ry - ky), new SKPoint(rect.Left + rx - kx, rect.Top), subpathStart);
    }

    private static void AppendOvalMarkerVertices(
        List<MarkerVertex> vertices,
        SKRect rect,
        ref SKPoint current,
        ref SKPoint subpathStart,
        ref bool haveCurrent)
    {
        if (rect.Width <= 0f || rect.Height <= 0f)
        {
            return;
        }

        var cx = (rect.Left + rect.Right) / 2f;
        var cy = (rect.Top + rect.Bottom) / 2f;
        var rx = rect.Width / 2f;
        var ry = rect.Height / 2f;
        var kx = rx * 0.55228475f;
        var ky = ry * 0.55228475f;

        current = new SKPoint(cx + rx, cy);
        subpathStart = current;
        haveCurrent = true;
        AddMarkerVertex(vertices, current, startsSubpath: true);

        AddCubicMarkerSegment(vertices, ref current, new SKPoint(cx + rx, cy + ky), new SKPoint(cx + kx, cy + ry), new SKPoint(cx, cy + ry));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(cx - kx, cy + ry), new SKPoint(cx - rx, cy + ky), new SKPoint(cx - rx, cy));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(cx - rx, cy - ky), new SKPoint(cx - kx, cy - ry), new SKPoint(cx, cy - ry));
        AddCubicMarkerSegment(vertices, ref current, new SKPoint(cx + kx, cy - ry), new SKPoint(cx + rx, cy - ky), subpathStart);
    }

    private static void AddLineMarkerSegment(List<MarkerVertex> vertices, ref SKPoint current, SKPoint end)
    {
        var tangent = Subtract(end, current);
        AddMarkerSegment(vertices, current, end, tangent, tangent);
        current = end;
    }

    private static void AddCubicMarkerSegment(List<MarkerVertex> vertices, ref SKPoint current, SKPoint control1, SKPoint control2, SKPoint end)
    {
        var startTangent = FirstUsableVector(
            Subtract(control1, current),
            Subtract(control2, current),
            Subtract(end, current));
        var endTangent = FirstUsableVector(
            Subtract(end, control2),
            Subtract(end, control1),
            Subtract(end, current));
        AddMarkerSegment(vertices, current, end, startTangent, endTangent);
        current = end;
    }

    private static void AddCloseMarkerSegment(List<MarkerVertex> vertices, SKPoint current, SKPoint subpathStart)
    {
        if (vertices.Count <= 0)
        {
            return;
        }

        var tangent = Subtract(subpathStart, current);
        SetOutgoingTangent(vertices[vertices.Count - 1], tangent);
        if (!AreSamePoint(current, subpathStart))
        {
            var closeVertex = AddMarkerVertex(vertices, subpathStart, startsSubpath: false);
            SetIncomingTangent(closeVertex, tangent);
        }
    }
}
