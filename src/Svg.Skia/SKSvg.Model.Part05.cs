using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Xml;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public partial class SKSvg
{

    private static bool TryCompareTextSelectionVisualOrder(
        SvgTextBase textContentElement,
        SvgSceneTextCompiler.SvgTextContentMetrics metrics,
        int leftCharnum,
        int rightCharnum,
        out int comparison)
    {
        comparison = 0;
        var leftExtent = metrics.GetExtentOfChar(leftCharnum);
        var rightExtent = metrics.GetExtentOfChar(rightCharnum);
        if (leftExtent.IsEmpty || rightExtent.IsEmpty)
        {
            return false;
        }

        if (!AreSameVisualSelectionLine(leftExtent, rightExtent))
        {
            comparison = leftExtent.Top.CompareTo(rightExtent.Top);
            return comparison != 0;
        }

        comparison = IsRightToLeftTextSelection(textContentElement)
            ? rightExtent.Right.CompareTo(leftExtent.Right)
            : leftExtent.Left.CompareTo(rightExtent.Left);
        return true;
    }

    private static bool IsRightToLeftTextSelection(SvgTextBase textContentElement)
    {
        for (SvgElement? current = textContentElement; current is not null; current = current.Parent)
        {
            if (!current.TryGetOwnCascadedStyleValue("direction", out var direction) ||
                string.IsNullOrWhiteSpace(direction))
            {
                continue;
            }

            var normalized = direction.AsSpan().Trim();
            if (normalized.Equals("rtl".AsSpan(), StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }

            if (normalized.Equals("ltr".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
                normalized.Equals("initial".AsSpan(), StringComparison.OrdinalIgnoreCase))
            {
                return false;
            }
        }

        return false;
    }

    private static bool AreSameVisualSelectionLine(SKRect left, SKRect right)
    {
        var verticalOverlap = Math.Min(left.Bottom, right.Bottom) - Math.Max(left.Top, right.Top);
        var minHeight = Math.Min(Math.Abs(left.Height), Math.Abs(right.Height));
        return minHeight > 0f && verticalOverlap >= minHeight * 0.5f;
    }

    private static int GetBoundedFocusCharnum(int charnum, int nchars, int numberOfChars)
    {
        if (nchars <= 0)
        {
            return charnum;
        }

        var requestedEnd = (long)charnum + nchars;
        return requestedEnd >= numberOfChars ? numberOfChars - 1 : (int)requestedEnd - 1;
    }

    private void RefreshTextSelectionRendering()
    {
        if (AnimationController is { })
        {
            RefreshCurrentAnimationFrame(bypassThrottle: true);
            return;
        }

        if (TryEnsureRetainedSceneGraph(out var sceneDocument) && sceneDocument is not null)
        {
            _ = RenderRetainedSceneDocument(sceneDocument);
        }
    }

    private bool DispatchAnimationTimelineCallbacks(ref SvgAnimationFrameState frameState)
    {
        if (SourceDocument is null ||
            AnimationController is null ||
            _javaScriptRuntime is not { } runtime)
        {
            return false;
        }

        var previousTime = _lastRenderedAnimationTime != TimeSpan.MinValue
            ? _lastRenderedAnimationTime
            : (TimeSpan?)null;
        var callbacks = AnimationController.GetTimelineCallbacks(frameState.Time, previousTime);
        if (callbacks.Count == 0)
        {
            return false;
        }

        var mutated = false;
        _animationTimelineChangedDuringDispatch = false;
        _isDispatchingAnimationTimelineCallbacks = true;
        try
        {
            for (var index = 0; index < callbacks.Count; index++)
            {
                var callback = callbacks[index];
                if (callback.AnimationAddress.Resolve(SourceDocument) is not SvgAnimationElement animation)
                {
                    continue;
                }

                _animationTimelineCallbackTime = callback.Time;
                try
                {
                    var result = runtime.ExecuteEventHandlerAndListeners(
                        animation,
                        runtime.GetElement(animation),
                        relatedTargetNode: null,
                        callback.EventType,
                        callback.AttributeName,
                        input: null);
                    mutated |= result.Mutated;
                }
                finally
                {
                    _animationTimelineCallbackTime = null;
                }
            }
        }
        finally
        {
            _isDispatchingAnimationTimelineCallbacks = false;
            _animationTimelineCallbackTime = null;
        }

        if (!mutated && !_animationTimelineChangedDuringDispatch)
        {
            return false;
        }

        frameState = AnimationController.EvaluateFrameState(frameState.Time);
        if (!mutated)
        {
            return false;
        }

        InvalidateRetainedSceneGraph();
        DisableAnimationLayerCaching();
        InvalidateNativeCompositionState();
        _animatedDocument = null;
        _lastRenderedAnimationFrameState = null;
        _pendingAnimationFrameState = null;
        return true;
    }

    private bool RenderAnimationFrame(TimeSpan time, bool raiseInvalidation, bool bypassThrottle)
    {
        if (SourceDocument is null || AnimationController is null)
        {
            return false;
        }

        using var systemColorScope = CreateSystemColorProviderScope();
        return RenderAnimationFrame(AnimationController.EvaluateFrameState(time), raiseInvalidation, bypassThrottle);
    }

    private bool RenderAnimationFrame(SvgAnimationFrameState frameState, bool raiseInvalidation, bool bypassThrottle)
    {
        using var processingScope = SvgProcessingLimits.Enter("SVG animation frame");
        if (SourceDocument is null || AnimationController is null)
        {
            return false;
        }

        using var systemColorScope = CreateSystemColorProviderScope();
        var forceRender = DispatchAnimationTimelineCallbacks(ref frameState);

        if (!forceRender &&
            _lastRenderedAnimationFrameState is { } lastRenderedFrameState &&
            frameState.IsEquivalentTo(lastRenderedFrameState))
        {
            _pendingAnimationFrameState = null;
            LastAnimationDirtyTargetCount = 0;
            return false;
        }

        if (!bypassThrottle &&
            AnimationMinimumRenderInterval > TimeSpan.Zero &&
            _lastRenderedAnimationFrameState is not null &&
            _lastRenderedAnimationTime != TimeSpan.MinValue &&
            (frameState.Time - _lastRenderedAnimationTime).Duration() < AnimationMinimumRenderInterval)
        {
            _pendingAnimationFrameState = frameState;
            LastAnimationDirtyTargetCount = frameState.GetDirtyTargetCount(_lastRenderedAnimationFrameState);
            return false;
        }

        if (_animatedDocument is null)
        {
            _animatedDocument = AnimationController.CreateAnimatedDocument(frameState);
            LastAnimationDirtyTargetCount = frameState.Count;
        }
        else
        {
            LastAnimationDirtyTargetCount = frameState.GetDirtyTargetCount(_lastRenderedAnimationFrameState);
            AnimationController.ApplyFrameState(_animatedDocument, frameState, _lastRenderedAnimationFrameState);
        }

        var retainedSceneReady = TryPrepareRetainedSceneGraphForAnimationFrame(frameState, _lastRenderedAnimationFrameState, out var retainedSceneDocument);
        var rendered = false;
        if (retainedSceneReady &&
            retainedSceneDocument is not null &&
            (UsesAnimationLayerCaching || TryInitializeAnimationLayerCaching(retainedSceneDocument)))
        {
            rendered = TryRenderAnimationLayerFrame(retainedSceneDocument, frameState, _lastRenderedAnimationFrameState);
            if (!rendered)
            {
                DisableAnimationLayerCaching();
            }
        }

        if (!rendered)
        {
            rendered = retainedSceneReady &&
                       retainedSceneDocument is not null &&
                       RenderRetainedSceneDocument(retainedSceneDocument);
        }

        if (!rendered)
        {
            rendered = TryRenderCurrentAnimatedDocumentRetained();
        }

        if (!rendered)
        {
            return false;
        }

        _lastRenderedAnimationFrameState = frameState;
        _lastRenderedAnimationTime = frameState.Time;
        _pendingAnimationFrameState = null;

        if (raiseInvalidation)
        {
            RaiseAnimationInvalidated(new SvgAnimationFrameChangedEventArgs(frameState.Time));
        }

        return true;
    }

    private SKRect GetStandaloneViewport()
    {
        return GetStandaloneViewport(Settings);
    }

    private static SKRect GetStandaloneViewport(SKSvgSettings settings)
    {
        var standaloneViewport = settings.StandaloneViewport;
        if (standaloneViewport is null || standaloneViewport.Value.Width <= 0f || standaloneViewport.Value.Height <= 0f)
        {
            return SKRect.Empty;
        }

        return SKRect.Create(
            standaloneViewport.Value.Left,
            standaloneViewport.Value.Top,
            standaloneViewport.Value.Width,
            standaloneViewport.Value.Height);
    }
}
