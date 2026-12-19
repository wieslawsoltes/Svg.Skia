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

    private readonly record struct ResolvedFallbackCodepoint(string Text, SKPaint Paint, float Advance, SKRect LocalBounds, bool HasLocalBounds)
    {
        public ResolvedFallbackCodepoint(string text, SKPaint paint, float advance)
            : this(text, paint, advance, default, false)
        {
        }
    }

    private readonly record struct PositionedCodepointPlacement(SKPoint Point, float RotationDegrees, float ScaleX, float ScaleOriginX, float InlineOffset = float.NaN);

    private readonly record struct VerticalTextRunPlacement(string Text, PositionedCodepointPlacement Placement, float Advance);

    private readonly record struct TextDecorationLayer(SvgVisualElement PaintSource, SvgTextBase MetricsSource, SvgTextDecoration Decorations);

    private sealed class TextPathPlannerSampleCacheEntry
    {
        public TextPathPlannerSampleCacheEntry(
            int count,
            float firstDistance,
            float lastDistance,
            SvgTextPathLayoutPlanner.PathSample[] samples)
        {
            Count = count;
            FirstDistance = firstDistance;
            LastDistance = lastDistance;
            Samples = samples;
        }

        public int Count { get; }

        public float FirstDistance { get; }

        public float LastDistance { get; }

        public SvgTextPathLayoutPlanner.PathSample[] Samples { get; }
    }

    private readonly struct TextRunAdvanceCacheKey : IEquatable<TextRunAdvanceCacheKey>
    {
        private readonly SvgTextBase _styleSource;
        private readonly string _text;

        public TextRunAdvanceCacheKey(SvgTextBase styleSource, string text)
        {
            _styleSource = styleSource;
            _text = text;
        }

        public bool Equals(TextRunAdvanceCacheKey other)
        {
            return ReferenceEquals(_styleSource, other._styleSource) &&
                   string.Equals(_text, other._text, StringComparison.Ordinal);
        }

        public override bool Equals(object? obj)
        {
            return obj is TextRunAdvanceCacheKey other && Equals(other);
        }

        public override int GetHashCode()
        {
            unchecked
            {
                return (RuntimeHelpers.GetHashCode(_styleSource) * 397) ^ StringComparer.Ordinal.GetHashCode(_text);
            }
        }
    }

    private static SvgTextPathLayoutPlanner.PathSample[] CreateTextPathPlannerSamples(IReadOnlyList<PathSample> pathSamples)
    {
        var plannerSamples = new SvgTextPathLayoutPlanner.PathSample[pathSamples.Count];
        for (var i = 0; i < pathSamples.Count; i++)
        {
            plannerSamples[i] = new SvgTextPathLayoutPlanner.PathSample(
                pathSamples[i].Point,
                pathSamples[i].Distance,
                pathSamples[i].StartsSubpath,
                pathSamples[i].ClosesSubpath);
        }

        return plannerSamples;
    }

    private static SvgTextPathLayoutPlanner.PathSample[] GetTextPathPlannerSamples(IReadOnlyList<PathSample> pathSamples)
    {
        if (pathSamples is not List<PathSample> sampleList)
        {
            return CreateTextPathPlannerSamples(pathSamples);
        }

        var firstDistance = sampleList.Count > 0 ? sampleList[0].Distance : 0f;
        var lastDistance = sampleList.Count > 0 ? sampleList[sampleList.Count - 1].Distance : 0f;
        lock (s_textPathPlannerSampleCacheLock)
        {
            if (s_textPathPlannerSampleCache.TryGetValue(sampleList, out var cached) &&
                cached.Count == sampleList.Count &&
                cached.FirstDistance == firstDistance &&
                cached.LastDistance == lastDistance)
            {
                return cached.Samples;
            }

            var plannerSamples = CreateTextPathPlannerSamples(sampleList);
            s_textPathPlannerSampleCache.Remove(sampleList);
            s_textPathPlannerSampleCache.Add(
                sampleList,
                new TextPathPlannerSampleCacheEntry(
                    sampleList.Count,
                    firstDistance,
                    lastDistance,
                    plannerSamples));
            return plannerSamples;
        }
    }

    private sealed class PictureFilterSource : ISvgSceneFilterSource
    {
        private readonly SKPicture? _sourceGraphic;
        private readonly SKPicture? _fillPaint;
        private readonly SKPicture? _strokePaint;
        private readonly SKPicture? _backgroundImage;

        public PictureFilterSource(SKPicture? sourceGraphic, SKPicture? fillPaint, SKPicture? strokePaint, SKPicture? backgroundImage = null)
        {
            _sourceGraphic = sourceGraphic;
            _fillPaint = fillPaint;
            _strokePaint = strokePaint;
            _backgroundImage = backgroundImage;
        }

        public SKPicture? SourceGraphic(SKRect? clip) => _sourceGraphic;

        public SKPicture? BackgroundImage(SKRect? clip) => _backgroundImage;

        public SKPicture? FillPaint(SKRect? clip) => _fillPaint;

        public SKPicture? StrokePaint(SKRect? clip) => _strokePaint;
    }

    private struct FlattenedTextCodepoint
    {
        public FlattenedTextCodepoint(SvgTextBase styleSource, string codepoint)
        {
            StyleSource = styleSource;
            Codepoint = codepoint;
        }

        public SvgTextBase StyleSource { get; }
        public string Codepoint { get; }
        public float? X { get; set; }
        public float? Y { get; set; }
        public float Dx { get; set; }
        public float Dy { get; set; }
        public float? Rotation { get; set; }
    }

    private sealed class RotationState
    {
        private readonly float[] _values;
        private int _index;
        private float _currentValue;

        public RotationState(float[] values)
        {
            _values = values;
            _index = 0;
            _currentValue = values[0];
        }

        public float[]? Consume(int count)
        {
            if (count <= 0)
            {
                return null;
            }

            var rotations = new float[count];
            for (var i = 0; i < count; i++)
            {
                if (_index < _values.Length)
                {
                    _currentValue = _values[_index];
                }

                rotations[i] = _currentValue;
                _index++;
            }

            return rotations;
        }
    }

    private sealed class AbsolutePositionState
    {
        private readonly float[] _xs;
        private readonly float[] _ys;
        private int _xIndex;
        private int _yIndex;

        public AbsolutePositionState(float[]? xs, float[]? ys)
        {
            _xs = xs ?? Array.Empty<float>();
            _ys = ys ?? Array.Empty<float>();
        }

        public bool HasAnyPositions => _xs.Length > 0 || _ys.Length > 0;

        public float[]? GetRemainingXValues()
        {
            return GetRemainingValues(_xs, _xIndex);
        }

        public float[]? GetRemainingYValues()
        {
            return GetRemainingValues(_ys, _yIndex);
        }

        public void BuildEffectiveAbsolutePositions(int codepointCount, List<float> xs, List<float> ys)
        {
            BuildEffectiveValues(_xs, _xIndex, codepointCount, xs);
            BuildEffectiveValues(_ys, _yIndex, codepointCount, ys);
        }

        public void Consume(int count)
        {
            if (count <= 0)
            {
                return;
            }

            _xIndex = Math.Min(_xs.Length, _xIndex + count);
            _yIndex = Math.Min(_ys.Length, _yIndex + count);
        }

        private static void BuildEffectiveValues(float[] values, int index, int count, List<float> target)
        {
            if (values.Length <= index || count <= 0)
            {
                return;
            }

            var available = Math.Min(count, values.Length - index);
            for (var i = 0; i < available; i++)
            {
                target.Add(values[index + i]);
            }
        }

        private static float[]? GetRemainingValues(float[] values, int index)
        {
            if (values.Length <= index)
            {
                return null;
            }

            var remaining = new float[values.Length - index];
            Array.Copy(values, index, remaining, 0, remaining.Length);
            return remaining;
        }
    }

    internal static bool TryMeasureGeometryBounds(
        SvgTextBase svgTextBase,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out SKRect geometryBounds)
    {
        geometryBounds = EstimateGeometryBounds(svgTextBase, viewport, assetLoader);
        return !geometryBounds.IsEmpty;
    }

    public static bool TryCompile(
        SvgTextBase svgTextBase,
        SKRect viewport,
        SKMatrix parentTotalTransform,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        DrawAttributes ignoreAttributes,
        string? elementAddressKey,
        string? compilationRootKey,
        bool isCompilationRootBoundary,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool mayContainMixBlendModeDeclaration,
        bool mayContainIsolationDeclaration,
        bool mayContainCursorDeclaration,
        bool mayContainEnableBackgroundDeclaration,
        SvgSceneContextPaint? contextPaint,
        out SvgSceneNode? node)
    {
        node = new SvgSceneNode(
            SvgSceneNodeKindExtensions.FromElement(svgTextBase),
            svgTextBase,
            elementAddressKey,
            SvgSceneCompiler.GetElementTypeName(svgTextBase),
            compilationRootKey,
            isCompilationRootBoundary)
        {
            CompilationStrategy = SvgSceneCompilationStrategy.DirectRetained,
            IsAntialias = PaintingService.IsAntialias(svgTextBase),
            Transform = TransformsService.ToMatrix(svgTextBase.Transforms)
        };

        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.IsRenderable = HasFeatures(svgTextBase, ignoreAttributes) && MaskingService.CanDraw(svgTextBase, ignoreAttributes);
        node.HitTestTargetElement = svgTextBase;
        SvgSceneCompiler.AssignRetainedVisualState(
            node,
            svgTextBase,
            mayContainMixBlendModeDeclaration,
            mayContainIsolationDeclaration,
            mayContainCursorDeclaration,
            mayContainEnableBackgroundDeclaration);
        SvgSceneCompiler.AssignRetainedResourceKeys(node, svgTextBase, getElementAddressKey);
        node.SupportsFillHitTest = SvgScenePaintingService.IsValidFill(svgTextBase);
        node.SupportsStrokeHitTest = SvgScenePaintingService.IsValidStroke(svgTextBase, SKRect.Empty);

        if (TryCompileSimpleScaledTextLengthText(svgTextBase, viewport, ignoreAttributes, assetLoader, getElementAddressKey, contextPaint, out var simpleScaledTextLengthGeometryBounds, out var simpleScaledTextLengthModel))
        {
            node.GeometryBounds = simpleScaledTextLengthGeometryBounds;
            node.Transform = TransformsService.ToMatrix(svgTextBase.Transforms, svgTextBase, simpleScaledTextLengthGeometryBounds, viewport);
            node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
            node.TransformedBounds = node.TotalTransform.MapRect(simpleScaledTextLengthGeometryBounds);
            AssignTextContentMetrics(node);
            node.LocalModel = simpleScaledTextLengthModel;
            if (node.LocalModel is null)
            {
                node.IsRenderable = false;
            }

            return true;
        }

        if (TryCompileSimpleTextLengthSpacingText(svgTextBase, viewport, ignoreAttributes, assetLoader, getElementAddressKey, contextPaint, out var simpleTextLengthGeometryBounds, out var simpleTextLengthModel))
        {
            node.GeometryBounds = simpleTextLengthGeometryBounds;
            node.Transform = TransformsService.ToMatrix(svgTextBase.Transforms, svgTextBase, simpleTextLengthGeometryBounds, viewport);
            node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
            node.TransformedBounds = node.TotalTransform.MapRect(simpleTextLengthGeometryBounds);
            AssignTextContentMetrics(node);
            node.LocalModel = simpleTextLengthModel;
            if (node.LocalModel is null)
            {
                node.IsRenderable = false;
            }

            return true;
        }

        if (TryCompileSequentialText(svgTextBase, viewport, ignoreAttributes, assetLoader, getElementAddressKey, contextPaint, out var compiledGeometryBounds, out var sequentialModel))
        {
            node.GeometryBounds = compiledGeometryBounds;
            node.Transform = TransformsService.ToMatrix(svgTextBase.Transforms, svgTextBase, compiledGeometryBounds, viewport);
            node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
            node.TransformedBounds = node.TotalTransform.MapRect(compiledGeometryBounds);
            AssignTextContentMetrics(node);
            node.LocalModel = sequentialModel;
            if (node.LocalModel is null)
            {
                node.IsRenderable = false;
            }

            return true;
        }

        if (TryCompileDirectTextPathText(svgTextBase, viewport, ignoreAttributes, assetLoader, references, getElementAddressKey, contextPaint, out var textPathGeometryBounds, out var textPathModel))
        {
            node.GeometryBounds = textPathGeometryBounds;
            node.Transform = TransformsService.ToMatrix(svgTextBase.Transforms, svgTextBase, textPathGeometryBounds, viewport);
            node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
            node.TransformedBounds = node.TotalTransform.MapRect(textPathGeometryBounds);
            AssignTextContentMetrics(node);
            node.LocalModel = textPathModel;
            if (node.LocalModel is null)
            {
                node.IsRenderable = false;
            }

            return true;
        }

        var geometryBounds = EstimateGeometryBounds(svgTextBase, viewport, assetLoader);
        node.GeometryBounds = geometryBounds;
        node.Transform = TransformsService.ToMatrix(svgTextBase.Transforms, svgTextBase, geometryBounds, viewport);
        node.TotalTransform = parentTotalTransform.PreConcat(node.Transform);
        node.TransformedBounds = node.TotalTransform.MapRect(geometryBounds);
        AssignTextContentMetrics(node);

        if (!node.IsRenderable)
        {
            return true;
        }

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            node.IsRenderable = false;
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        DrawText(
            svgTextBase,
            viewport,
            ignoreAttributes | DrawAttributes.ClipPath | DrawAttributes.Mask | DrawAttributes.Opacity,
            canvas,
            assetLoader,
            references,
            geometryBounds,
            getElementAddressKey,
            contextPaint);
        var localModel = recorder.EndRecording();
        node.LocalModel = localModel.Commands is { Count: > 0 } ? localModel : null;

        if (node.LocalModel is null)
        {
            node.IsRenderable = false;
        }

        return true;
    }

    private static bool TryCompileSimpleScaledTextLengthText(
        SvgTextBase svgTextBase,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (!HasOwnTextLengthAdjustment(svgTextBase) ||
            HasInlineSizeLayout(svgTextBase) ||
            HasSequentialTextRunBarriers(svgTextBase) ||
            GetOwnLengthAdjust(svgTextBase) != SvgTextLengthAdjust.SpacingAndGlyphs ||
            !TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart: true, out var runs) ||
            runs.Count == 0)
        {
            return false;
        }

        if (!TryCompileSimpleScaledTextLengthSequentialText(
                svgTextBase,
                runs,
                viewport,
                ignoreAttributes,
                assetLoader,
                getElementAddressKey,
                contextPaint,
                out geometryBounds,
                out localModel))
        {
            return false;
        }

        return true;
    }

    private static bool TryCompileSimpleTextLengthSpacingText(
        SvgTextBase svgTextBase,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (!HasOwnTextLengthAdjustment(svgTextBase) ||
            HasInlineSizeLayout(svgTextBase) ||
            HasSequentialTextRunBarriers(svgTextBase) ||
            GetOwnLengthAdjust(svgTextBase) != SvgTextLengthAdjust.Spacing ||
            !TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart: true, out var runs) ||
            runs.Count == 0)
        {
            return false;
        }

        return TryCompileSimpleAlignedTextLengthSpacingSequentialText(
            svgTextBase,
            runs,
            viewport,
            ignoreAttributes,
            assetLoader,
            getElementAddressKey,
            contextPaint,
            out geometryBounds,
            out localModel);
    }

    private static void AssignTextContentMetrics(SvgSceneNode node)
    {
        node.SetLazyTextContentMetrics();
    }

    private static bool TryCompileSequentialText(
        SvgTextBase svgTextBase,
        SKRect viewport,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint,
        out SKRect geometryBounds,
        out SKPicture? localModel)
    {
        geometryBounds = SKRect.Empty;
        localModel = null;

        if (HasInlineSizeLayout(svgTextBase) ||
            HasPreparedSequentialTextContainerBarriers(svgTextBase) ||
            !TryCollectSequentialTextRuns(svgTextBase, requireAnchorContent: false, IsTextReferenceRenderingEnabled(assetLoader), trimLeadingWhitespaceAtStart: true, out var runs) ||
            runs.Count == 0)
        {
            return false;
        }

        if (!CanUseSequentialCompileFastPath(runs) ||
            (MayUseSvgFontSequentialTextRuns(runs, assetLoader) &&
             !CanPrepareSequentialTextRuns(runs, viewport, assetLoader)) ||
            !TryResolveSequentialCompileRuns(runs, viewport, assetLoader, out var resolvedRuns))
        {
            return TryCompileAlignedSequentialText(
                svgTextBase,
                runs,
                viewport,
                ignoreAttributes,
                assetLoader,
                getElementAddressKey,
                contextPaint,
                out geometryBounds,
                out localModel);
        }

        var x = svgTextBase.X.Count >= 1
            ? svgTextBase.X[0].ToDeviceValue(UnitRenderingType.HorizontalOffset, svgTextBase, viewport)
            : 0f;
        var y = svgTextBase.Y.Count >= 1
            ? svgTextBase.Y[0].ToDeviceValue(UnitRenderingType.VerticalOffset, svgTextBase, viewport)
            : 0f;
        var baselineShift = GetBaselineShiftVector(svgTextBase, viewport, assetLoader);
        var currentX = x + baselineShift.X;
        var currentY = y + baselineShift.Y;
        ApplyInitialSequentialOffsets(svgTextBase, viewport, ref currentX, ref currentY);

        var textAlign = GetTextAnchorAlign(svgTextBase, viewport);
        var totalAdvance = 0f;
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            totalAdvance += resolvedRuns[i].Advance;
        }

        var inlineOrigin = GetAlignedStartCoordinate(currentX, totalAdvance, textAlign);
        var runX = inlineOrigin;
        for (var i = 0; i < resolvedRuns.Count; i++)
        {
            UnionBounds(ref geometryBounds, OffsetRect(resolvedRuns[i].RelativeBounds, runX, currentY));
            ApplyInlineAdvance(resolvedRuns[i].StyleSource, ref runX, ref currentY, resolvedRuns[i].Advance);
        }

        var cullRect = CreateTextLocalCullRect(geometryBounds);
        if (cullRect.IsEmpty)
        {
            return true;
        }

        var recorder = new SKPictureRecorder();
        var canvas = recorder.BeginRecording(cullRect);
        DrawResolvedSequentialCompileRuns(resolvedRuns, inlineOrigin, currentY, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, contextPaint);
        var recordedModel = recorder.EndRecording();
        localModel = recordedModel.Commands is { Count: > 0 } ? recordedModel : null;
        return true;
    }
}
