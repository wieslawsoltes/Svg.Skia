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

    private static SKRect CreateLocalCullRect(SKRect bounds)
    {
        if (bounds.IsEmpty)
        {
            return SKRect.Empty;
        }

        return SKRect.Create(
            0f,
            0f,
            Math.Abs(bounds.Left) + bounds.Width,
            Math.Abs(bounds.Top) + bounds.Height);
    }

    internal static SvgSceneNode? CompileMaskNode(
        SvgMask svgMask,
        SKRect targetBounds,
        SKRect compilationViewport,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes)
    {
        using var processingScope = SvgProcessingLimits.Enter("mask compilation");
        SvgProcessingLimits.ValidateElementTree(svgMask);
        var maskRect = TransformsService.CalculateRect(
            svgMask.X,
            svgMask.Y,
            svgMask.Width,
            svgMask.Height,
            svgMask.MaskUnits,
            targetBounds,
            targetBounds,
            svgMask);

        if (maskRect is null)
        {
            return null;
        }

        var childViewport = svgMask.MaskContentUnits == SvgCoordinateUnits.ObjectBoundingBox
            ? SKRect.Create(0f, 0f, 1f, 1f)
            : (compilationViewport.IsEmpty ? targetBounds : compilationViewport);

        var transform = SKMatrix.Identity;
        if (svgMask.MaskContentUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            transform = transform.PreConcat(SKMatrix.CreateTranslation(targetBounds.Left, targetBounds.Top));
            transform = transform.PreConcat(SKMatrix.CreateScale(targetBounds.Width, targetBounds.Height));
        }
        var localMaskClip = CreateLocalMaskClip(maskRect.Value, transform);

        var compileContext = new SvgSceneCompileContext();
        _ = compileContext.TryEnter(svgMask.OwnerDocument, out var documentKey);

        var node = new SvgSceneNode(
            SvgSceneNodeKind.Mask,
            svgMask,
            compileContext.GetElementAddressKey(svgMask),
            GetElementTypeName(svgMask),
            compilationRootKey: null,
            isCompilationRootBoundary: false)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsRenderable = true,
            IsAntialias = PaintingService.IsAntialias(svgMask),
            GeometryBounds = maskRect.Value,
            Clip = localMaskClip,
            Transform = transform,
            TotalTransform = transform,
            TransformedBounds = transform.MapRect(localMaskClip)
        };
        var ownFeatureFlags = svgMask.GetOwnCascadedStyleFeatureFlags(GetRequestedCascadedStyleFeatureFlags(svgMask));
        AssignRetainedVisualState(
            node,
            svgMask,
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.MixBlendMode),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Isolation),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.Cursor),
            HasFeatureFlag(ownFeatureFlags, SvgCascadedStyleFeatureFlags.EnableBackground));
        AssignRetainedResourceKeys(node, svgMask, compileContext);

        try
        {
            for (var i = 0; i < svgMask.Children.Count; i++)
            {
                var childElement = svgMask.Children[i];
                _ = compileContext.GetChildElementAddressKey(svgMask, i);
                if (CompileElementNode(
                        childElement,
                        childViewport,
                        node.TotalTransform,
                        assetLoader,
                        ignoreAttributes,
                        compilationRootKey: null,
                        createOwnCompilationRootBoundary: false,
                        compileContext) is { } childNode)
                {
                    node.AddChild(childNode, svgMask.Children.Count);
                }
            }
        }
        finally
        {
            compileContext.Exit(documentKey);
        }

        return node;
    }

    private static SKRect CreateLocalMaskClip(SKRect maskRect, SKMatrix maskContentTransform)
    {
        if (maskContentTransform.IsIdentity)
        {
            return maskRect;
        }

        return maskContentTransform.TryInvert(out var inverse)
            ? inverse.MapRect(maskRect)
            : maskRect;
    }
}
