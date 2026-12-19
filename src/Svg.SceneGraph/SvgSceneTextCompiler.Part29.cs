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

    private static bool TryDrawFilteredStretchedTextPathRun(
        StretchedTextPathRun run,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        SvgSceneContextPaint? contextPaint)
    {
        if (ignoreAttributes.Has(DrawAttributes.Filter) ||
            run.FilterSource is not SvgVisualElement visualElement ||
            !SvgSceneFilterContext.HasFilterDeclaration(visualElement))
        {
            return false;
        }

        var runBounds = MeasureStretchedTextPathRunBounds(run);
        if (runBounds.IsEmpty)
        {
            return true;
        }

        using var commandSource = PushTextCommandSource(canvas, run.CommandSource, getElementAddressKey);
        if (TryCreateSimpleTextPathRunFilterPaint(visualElement, runBounds, viewport, out var simpleFilterPaint, out var simpleFilterClip))
        {
            if (simpleFilterPaint is null)
            {
                return true;
            }

            canvas.Save();
            if (simpleFilterClip is { } resolvedSimpleFilterClip)
            {
                canvas.ClipRect(resolvedSimpleFilterClip, SKClipOperation.Intersect);
                canvas.SaveLayer(resolvedSimpleFilterClip, simpleFilterPaint);
            }
            else
            {
                canvas.SaveLayer(simpleFilterPaint);
            }
            DrawStretchedTextPathRun(run, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, includeFill: true, includeStroke: true, includeDecorations: true, contextPaint);
            canvas.Restore();
            canvas.Restore();
            return true;
        }

        var sourceGraphic = RecordStretchedTextPathRunPicture(run, geometryBounds, ignoreAttributes, assetLoader, runBounds, getElementAddressKey, includeFill: true, includeStroke: true, includeDecorations: true, contextPaint);
        if (sourceGraphic is null)
        {
            return true;
        }

        var fillPaint = SvgScenePaintingService.IsValidFill(run.StyleSource)
            ? RecordStretchedTextPathRunPicture(run, geometryBounds, ignoreAttributes, assetLoader, runBounds, getElementAddressKey, includeFill: true, includeStroke: false, includeDecorations: false, contextPaint)
            : null;
        var strokePaint = SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds)
            ? RecordStretchedTextPathRunPicture(run, geometryBounds, ignoreAttributes, assetLoader, runBounds, getElementAddressKey, includeFill: false, includeStroke: true, includeDecorations: false, contextPaint)
            : null;

        var filterContext = new SvgSceneFilterContext(
            CreateAdHocSceneDocument(visualElement.OwnerDocument, viewport, assetLoader, ignoreAttributes),
            visualElement,
            runBounds,
            viewport,
            new PictureFilterSource(sourceGraphic, fillPaint, strokePaint),
            assetLoader,
            CreateFilterReferences(visualElement, references));

        if (!filterContext.IsValid)
        {
            return true;
        }

        if (filterContext.FilterPaint is null)
        {
            return false;
        }

        canvas.Save();
        if (filterContext.FilterClip is { } filterClip)
        {
            canvas.ClipRect(filterClip, SKClipOperation.Intersect);
            canvas.SaveLayer(filterClip, filterContext.FilterPaint);
        }
        else
        {
            canvas.SaveLayer(filterContext.FilterPaint);
        }
        canvas.DrawPicture(sourceGraphic);
        canvas.Restore();
        canvas.Restore();
        return true;
    }

    private static bool TryDrawFilteredPositionedTextPathRun(
        PositionedTextPathRun run,
        SKRect viewport,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        HashSet<Uri>? references,
        Func<SvgElement?, string?>? getElementAddressKey,
        FallbackCodepointResolver fallbackResolver,
        SvgSceneContextPaint? contextPaint)
    {
        if (ignoreAttributes.Has(DrawAttributes.Filter) ||
            run.StyleSource is not SvgVisualElement visualElement ||
            !SvgSceneFilterContext.HasFilterDeclaration(visualElement))
        {
            return false;
        }

        var runBounds = MeasureCodepointPlacementBounds(run.StyleSource, run.Text, run.Placements, geometryBounds, assetLoader, out _, fallbackResolver);
        if (runBounds.IsEmpty)
        {
            return true;
        }

        using var commandSource = PushTextCommandSource(canvas, run.StyleSource, getElementAddressKey);
        if (TryCreateSimpleTextPathRunFilterPaint(visualElement, runBounds, viewport, out var simpleFilterPaint, out var simpleFilterClip))
        {
            if (simpleFilterPaint is null)
            {
                return true;
            }

            canvas.Save();
            if (simpleFilterClip is { } resolvedSimpleFilterClip)
            {
                canvas.ClipRect(resolvedSimpleFilterClip, SKClipOperation.Intersect);
                canvas.SaveLayer(resolvedSimpleFilterClip, simpleFilterPaint);
            }
            else
            {
                canvas.SaveLayer(simpleFilterPaint);
            }
            DrawPositionedTextPathRun(run, geometryBounds, ignoreAttributes, canvas, assetLoader, getElementAddressKey, includeFill: true, includeStroke: true, includeDecorations: true, fallbackResolver, contextPaint);
            canvas.Restore();
            canvas.Restore();
            return true;
        }

        var sourceGraphic = RecordPositionedTextPathRunPicture(run, geometryBounds, ignoreAttributes, assetLoader, runBounds, getElementAddressKey, includeFill: true, includeStroke: true, includeDecorations: true, fallbackResolver, contextPaint);
        if (sourceGraphic is null)
        {
            return true;
        }

        var fillPaint = SvgScenePaintingService.IsValidFill(run.StyleSource)
            ? RecordPositionedTextPathRunPicture(run, geometryBounds, ignoreAttributes, assetLoader, runBounds, getElementAddressKey, includeFill: true, includeStroke: false, includeDecorations: false, fallbackResolver, contextPaint)
            : null;
        var strokePaint = SvgScenePaintingService.IsValidStroke(run.StyleSource, geometryBounds)
            ? RecordPositionedTextPathRunPicture(run, geometryBounds, ignoreAttributes, assetLoader, runBounds, getElementAddressKey, includeFill: false, includeStroke: true, includeDecorations: false, fallbackResolver, contextPaint)
            : null;

        var filterContext = new SvgSceneFilterContext(
            CreateAdHocSceneDocument(visualElement.OwnerDocument, viewport, assetLoader, ignoreAttributes),
            visualElement,
            runBounds,
            viewport,
            new PictureFilterSource(sourceGraphic, fillPaint, strokePaint),
            assetLoader,
            CreateFilterReferences(visualElement, references));

        if (!filterContext.IsValid)
        {
            return true;
        }

        if (filterContext.FilterPaint is null)
        {
            return false;
        }

        canvas.Save();
        if (filterContext.FilterClip is { } filterClip)
        {
            canvas.ClipRect(filterClip, SKClipOperation.Intersect);
            canvas.SaveLayer(filterClip, filterContext.FilterPaint);
        }
        else
        {
            canvas.SaveLayer(filterContext.FilterPaint);
        }
        canvas.DrawPicture(sourceGraphic);
        canvas.Restore();
        canvas.Restore();
        return true;
    }

    private static bool TryCreateSimpleTextPathRunFilterPaint(
        SvgVisualElement visualElement,
        SKRect runBounds,
        SKRect viewport,
        out SKPaint? filterPaint,
        out SKRect? filterClip)
    {
        filterPaint = null;
        filterClip = null;

        if (!TryGetLinkedFilters(visualElement, out var linkedFilters) ||
            linkedFilters.Count == 0)
        {
            return false;
        }

        Svg.FilterEffects.SvgFilter? firstChildren = null;
        Svg.FilterEffects.SvgFilter? firstX = null;
        Svg.FilterEffects.SvgFilter? firstY = null;
        Svg.FilterEffects.SvgFilter? firstWidth = null;
        Svg.FilterEffects.SvgFilter? firstHeight = null;
        Svg.FilterEffects.SvgFilter? firstFilterUnits = null;
        Svg.FilterEffects.SvgFilter? firstPrimitiveUnits = null;

        for (var i = 0; i < linkedFilters.Count; i++)
        {
            var filter = linkedFilters[i];
            if (firstChildren is null && filter.Children.Count > 0)
            {
                firstChildren = filter;
            }

            if (firstX is null && SvgService.TryGetAttribute(filter, "x", out _))
            {
                firstX = filter;
            }

            if (firstY is null && SvgService.TryGetAttribute(filter, "y", out _))
            {
                firstY = filter;
            }

            if (firstWidth is null && SvgService.TryGetAttribute(filter, "width", out _))
            {
                firstWidth = filter;
            }

            if (firstHeight is null && SvgService.TryGetAttribute(filter, "height", out _))
            {
                firstHeight = filter;
            }

            if (firstFilterUnits is null && SvgService.TryGetAttribute(filter, "filterUnits", out _))
            {
                firstFilterUnits = filter;
            }

            if (firstPrimitiveUnits is null && SvgService.TryGetAttribute(filter, "primitiveUnits", out _))
            {
                firstPrimitiveUnits = filter;
            }
        }

        if (firstChildren is null)
        {
            return false;
        }

        var primitives = firstChildren.Children.OfType<Svg.FilterEffects.SvgFilterPrimitive>().ToList();
        if (primitives.Count != 1 ||
            primitives[0] is not Svg.FilterEffects.SvgGaussianBlur gaussianBlur)
        {
            return false;
        }

        if (!string.IsNullOrWhiteSpace(gaussianBlur.Input) &&
            !string.Equals(gaussianBlur.Input, Svg.FilterEffects.SvgFilterPrimitive.SourceGraphic, StringComparison.Ordinal))
        {
            return false;
        }

        var xUnit = firstX?.X ?? new SvgUnit(SvgUnitType.Percentage, -10f);
        var yUnit = firstY?.Y ?? new SvgUnit(SvgUnitType.Percentage, -10f);
        var widthUnit = firstWidth?.Width ?? new SvgUnit(SvgUnitType.Percentage, 120f);
        var heightUnit = firstHeight?.Height ?? new SvgUnit(SvgUnitType.Percentage, 120f);
        var filterUnits = firstFilterUnits?.FilterUnits ?? SvgCoordinateUnits.ObjectBoundingBox;
        var primitiveUnits = firstPrimitiveUnits?.PrimitiveUnits ?? SvgCoordinateUnits.UserSpaceOnUse;

        var filterRegion = TransformsService.CalculateRect(xUnit, yUnit, widthUnit, heightUnit, filterUnits, runBounds, viewport, firstChildren);
        if (filterRegion is null)
        {
            return false;
        }

        gaussianBlur.StdDeviation.GetOptionalNumbers(0f, 0f, out var sigmaX, out var sigmaY);
        if (primitiveUnits == SvgCoordinateUnits.ObjectBoundingBox)
        {
            var value = TransformsService.CalculateOtherPercentageValue(runBounds);
            sigmaX *= value;
            sigmaY *= value;
        }

        if (sigmaX < 0f || sigmaY < 0f)
        {
            return false;
        }

        filterPaint = new SKPaint
        {
            Style = SKPaintStyle.StrokeAndFill,
            ImageFilter = SKImageFilter.CreateBlur(sigmaX, sigmaY, null, filterRegion)
        };
        filterClip = filterRegion;
        return true;
    }

    private static bool TryGetLinkedFilters(SvgVisualElement visualElement, out List<Svg.FilterEffects.SvgFilter> filters)
    {
        filters = new List<Svg.FilterEffects.SvgFilter>();

        var currentFilter = SvgService.GetReference<Svg.FilterEffects.SvgFilter>(visualElement, SvgSceneFilterContext.GetFilterReferenceUri(visualElement));
        if (currentFilter is null)
        {
            return false;
        }

        var uris = new HashSet<Uri>();
        do
        {
            filters.Add(currentFilter);
            if (SvgService.HasRecursiveReference(currentFilter, static e => SvgService.GetEffectiveReferenceUri(e, e.Href), uris))
            {
                return filters.Count > 0;
            }

            currentFilter = SvgService.GetReference<Svg.FilterEffects.SvgFilter>(currentFilter, SvgService.GetEffectiveReferenceUri(currentFilter, currentFilter.Href));
        } while (currentFilter is not null);

        return filters.Count > 0;
    }

    private static SKPicture? RecordPositionedTextPathRunPicture(
        PositionedTextPathRun run,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        SKRect runBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool includeFill,
        bool includeStroke,
        bool includeDecorations,
        FallbackCodepointResolver fallbackResolver,
        SvgSceneContextPaint? contextPaint)
    {
        if (runBounds.IsEmpty)
        {
            return null;
        }

        var recorder = new SKPictureRecorder();
        var pictureCanvas = recorder.BeginRecording(runBounds);
        DrawPositionedTextPathRun(run, geometryBounds, ignoreAttributes | DrawAttributes.Filter, pictureCanvas, assetLoader, getElementAddressKey, includeFill, includeStroke, includeDecorations, fallbackResolver, contextPaint);
        return recorder.EndRecording();
    }

    private static SKRect MeasureStretchedTextPathRunBounds(StretchedTextPathRun run)
    {
        var bounds = run.Path.Bounds;
        for (var i = 0; i < run.Decorations.Count; i++)
        {
            UnionBounds(ref bounds, run.Decorations[i].Path.Bounds);
        }

        return bounds;
    }

    private static SKPicture? RecordStretchedTextPathRunPicture(
        StretchedTextPathRun run,
        SKRect geometryBounds,
        DrawAttributes ignoreAttributes,
        ISvgAssetLoader assetLoader,
        SKRect runBounds,
        Func<SvgElement?, string?>? getElementAddressKey,
        bool includeFill,
        bool includeStroke,
        bool includeDecorations,
        SvgSceneContextPaint? contextPaint)
    {
        if (runBounds.IsEmpty)
        {
            return null;
        }

        var recorder = new SKPictureRecorder();
        var pictureCanvas = recorder.BeginRecording(runBounds);
        DrawStretchedTextPathRun(run, geometryBounds, ignoreAttributes | DrawAttributes.Filter, pictureCanvas, assetLoader, getElementAddressKey, includeFill, includeStroke, includeDecorations, contextPaint);
        return recorder.EndRecording();
    }

    private static SvgSceneDocument CreateAdHocSceneDocument(
        SvgDocument? sourceDocument,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        DrawAttributes ignoreAttributes)
    {
        var root = new SvgSceneNode(
            SvgSceneNodeKind.Fragment,
            sourceDocument,
            elementAddressKey: null,
            elementTypeName: sourceDocument is null ? nameof(SvgDocument) : SvgSceneCompiler.GetElementTypeName(sourceDocument),
            compilationRootKey: null,
            isCompilationRootBoundary: false)
        {
            IsRenderable = false,
            IsVisible = true,
            Transform = SKMatrix.Identity,
            TotalTransform = SKMatrix.Identity,
            GeometryBounds = viewport,
            TransformedBounds = viewport
        };

        return new SvgSceneDocument(sourceDocument, viewport, viewport, root, assetLoader, ignoreAttributes);
    }

    private static HashSet<Uri>? CreateFilterReferences(SvgVisualElement visualElement, HashSet<Uri>? references)
    {
        return SvgService.ExtendImageReferences(references, visualElement.OwnerDocument);
    }

    private static bool TryCreateTextPathRunPlacements(
        IReadOnlyList<TextPathRun> runs,
        IReadOnlyList<PathSample> pathSamples,
        bool isClosedLoop,
        float startOffset,
        float baseVOffset,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out List<PositionedTextPathRun> positionedRuns,
        out float endOffset,
        out float endVOffset,
        float? specifiedLengthOverride = null)
    {
        positionedRuns = new List<PositionedTextPathRun>();
        endOffset = startOffset;
        endVOffset = baseVOffset;

        if (runs.Count == 0 || pathSamples.Count < 2)
        {
            return false;
        }

        var currentOffset = startOffset;
        var currentVOffset = baseVOffset;
        var runLengthOverrides = CreateTextPathRunLengthOverrides(runs, viewport, geometryBounds, assetLoader, isVertical: false, specifiedLengthOverride);
        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            ApplyTextPathAbsolutePosition(pathSamples, startOffset, baseVOffset, run.X, run.Y, ref currentOffset, ref currentVOffset);
            currentOffset += run.Dx;
            currentVOffset += run.Dy;

            var lengthSource = ResolveTextPathLengthSource(run);
            var lengthOverride = ResolveTextPathRunLengthOverride(runs.Count, i, run, lengthSource, runLengthOverrides, specifiedLengthOverride);
            if (TryCreateTextPathCodepointPlacements(run.StyleSource, lengthSource, run.Text, currentOffset, currentVOffset, pathSamples, isClosedLoop, viewport, geometryBounds, assetLoader, out var renderedText, out var placements, out var advance, out var fastBounds, specifiedLengthOverride: lengthOverride))
            {
                positionedRuns.Add(new PositionedTextPathRun(run.StyleSource, renderedText, placements, fastBounds, !fastBounds.IsEmpty));
            }

            currentOffset += advance;
        }

        endOffset = currentOffset;
        endVOffset = currentVOffset;
        return positionedRuns.Count > 0;
    }

    private static float?[]? CreateTextPathRunLengthOverrides(
        IReadOnlyList<TextPathRun> runs,
        SKRect viewport,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        bool isVertical,
        float? specifiedLengthOverride = null)
    {
        if (runs.Count <= 1)
        {
            return null;
        }

        var specifiedLength = specifiedLengthOverride.GetValueOrDefault();
        if (!specifiedLengthOverride.HasValue)
        {
            var textPathSource = runs[0].TextPathSource;
            if (!TryGetOwnTextLength(textPathSource, viewport, isVertical, out specifiedLength))
            {
                return null;
            }
        }

        if (specifiedLength <= 0f)
        {
            return null;
        }

        var naturalAdvances = new float[runs.Count];
        var adjustableAdvance = 0f;
        var lastAdjustableRunIndex = -1;
        for (var i = 0; i < runs.Count; i++)
        {
            var run = runs[i];
            if (!ReferenceEquals(ResolveTextPathLengthSource(run), run.TextPathSource))
            {
                continue;
            }

            var advance = MeasureTextAdvance(run.StyleSource, run.Text, geometryBounds, assetLoader);
            if (!IsValidPositiveAdvance(advance))
            {
                continue;
            }

            naturalAdvances[i] = advance;
            adjustableAdvance += advance;
            lastAdjustableRunIndex = i;
        }

        if (adjustableAdvance <= TextLengthTolerance ||
            lastAdjustableRunIndex < 0)
        {
            return null;
        }

        var overrides = new float?[runs.Count];
        var assignedLength = 0f;
        for (var i = 0; i < runs.Count; i++)
        {
            if (naturalAdvances[i] <= 0f)
            {
                continue;
            }

            var targetLength = i == lastAdjustableRunIndex
                ? Math.Max(0f, specifiedLength - assignedLength)
                : specifiedLength * (naturalAdvances[i] / adjustableAdvance);
            overrides[i] = targetLength;
            assignedLength += targetLength;
        }

        return overrides;
    }

    private static float? ResolveTextPathRunLengthOverride(
        int runCount,
        int runIndex,
        TextPathRun run,
        SvgTextBase lengthSource,
        IReadOnlyList<float?>? runLengthOverrides,
        float? specifiedLengthOverride)
    {
        if (!ReferenceEquals(lengthSource, run.TextPathSource))
        {
            return null;
        }

        if (runCount == 1 && specifiedLengthOverride.HasValue)
        {
            return specifiedLengthOverride;
        }

        return runLengthOverrides is not null && runIndex >= 0 && runIndex < runLengthOverrides.Count
            ? runLengthOverrides[runIndex]
            : null;
    }
}
