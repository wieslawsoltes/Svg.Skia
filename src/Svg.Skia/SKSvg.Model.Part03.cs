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

    private bool TryRenderCurrentAnimatedDocumentRetained()
    {
        SvgDocument? currentDocument;

        lock (Sync)
        {
            currentDocument = _animatedDocument ?? SourceDocument;
        }

        if (currentDocument is null)
        {
            return false;
        }

        if (!SvgSceneRuntime.TryCompile(currentDocument, AssetLoader, IgnoreAttributes, GetStandaloneViewport(), out var sceneDocument) ||
            sceneDocument is null)
        {
            return false;
        }

        lock (Sync)
        {
            _retainedSceneGraph = sceneDocument;
            _retainedSceneGraphDirty = false;
        }

        return RenderRetainedSceneDocument(sceneDocument);
    }

    private void ReplaceAnimationController(SvgAnimationController? controller)
    {
        if (AnimationController is { } existing)
        {
            existing.FrameChanged -= OnAnimationFrameChanged;
            existing.Dispose();
        }

        AnimationController = controller;
        if (_javaScriptRuntime is { } runtime)
        {
            runtime.SetAnimationHost(controller is null ? null : new SvgJavaScriptAnimationHostAdapter(this, controller));
        }

        if (controller is { })
        {
            controller.FrameChanged += OnAnimationFrameChanged;
        }
    }

    private void OnAnimationFrameChanged(object? sender, SvgAnimationFrameChangedEventArgs e)
    {
        if (!ReferenceEquals(sender, AnimationController) || SourceDocument is null || AnimationController is null)
        {
            return;
        }

        _ = RenderAnimationFrame(e.Time, raiseInvalidation: true, bypassThrottle: false);
    }

    internal bool RecordAnimationPointerEvent(SvgElement? element, SvgPointerEventType eventType)
    {
        return RecordAnimationPointerEvent(element, hitNode: null, eventType, presentationTime: null);
    }

    internal bool RecordAnimationPointerEvent(SvgElement? element, SvgPointerEventType eventType, TimeSpan presentationTime)
    {
        return RecordAnimationPointerEvent(element, hitNode: null, eventType, presentationTime);
    }

    internal bool RecordAnimationPointerEvent(SvgElement? element, SvgSceneNode? hitNode, SvgPointerEventType eventType)
    {
        return RecordAnimationPointerEvent(element, hitNode, eventType, presentationTime: null);
    }

    private bool RecordAnimationPointerEvent(SvgElement? element, SvgSceneNode? hitNode, SvgPointerEventType eventType, TimeSpan? presentationTime)
    {
        if (AnimationController is null)
        {
            return false;
        }

        var recorded = false;
        var recordedAddressKeys = new HashSet<string>(StringComparer.Ordinal);

        foreach (var eventElement in EnumerateAnimationEventElements(element, hitNode))
        {
            var normalizedElement = NormalizeAnimationEventElement(eventElement);
            if (normalizedElement is null ||
                !TryMarkAnimationEventElement(recordedAddressKeys, normalizedElement))
            {
                continue;
            }

            recorded |= presentationTime.HasValue
                ? AnimationController.RecordPointerEvent(normalizedElement, eventType, presentationTime.Value)
                : AnimationController.RecordPointerEvent(normalizedElement, eventType);
        }

        return recorded;
    }

    private static bool TryMarkAnimationEventElement(HashSet<string> recordedAddressKeys, SvgElement element)
    {
        var key = SvgElementAddress.Create(element).Key;
        return recordedAddressKeys.Add(key);
    }

    private static IEnumerable<SvgElement> EnumerateAnimationEventElements(SvgElement? targetElement, SvgSceneNode? hitNode)
    {
        if (targetElement is not null)
        {
            foreach (var instanceElement in EnumerateUseInstanceAnimationEventElements(targetElement, hitNode))
            {
                yield return instanceElement;
            }

            yield return targetElement;
        }
    }

    private static IEnumerable<SvgElement> EnumerateUseInstanceAnimationEventElements(SvgElement targetElement, SvgSceneNode? hitNode)
    {
        if (targetElement is not SvgUse ||
            hitNode is null ||
            !ReferenceEquals(hitNode.HitTestTargetElement, targetElement))
        {
            yield break;
        }

        for (var current = hitNode; current is not null; current = current.Parent)
        {
            if (ReferenceEquals(current.Element, targetElement))
            {
                yield break;
            }

            if (!ReferenceEquals(current.HitTestTargetElement, targetElement))
            {
                yield break;
            }

            if (current.Element is SvgElement instanceElement)
            {
                yield return instanceElement;
            }
        }
    }

    internal bool RecordAnimationAccessKey(string? accessKey)
    {
        return AnimationController?.RecordAccessKey(accessKey) == true;
    }

    internal bool RecordAnimationAccessKey(string? accessKey, TimeSpan presentationTime)
    {
        return AnimationController?.RecordAccessKey(accessKey, presentationTime) == true;
    }

    internal void RefreshCurrentAnimationFrame(bool bypassThrottle = false)
    {
        _ = RenderAnimationFrame(AnimationTime, raiseInvalidation: true, bypassThrottle: bypassThrottle);
    }

    private void NotifyAnimationTimelineMutation()
    {
        if (AnimationController is null)
        {
            return;
        }

        if (_isDispatchingAnimationTimelineCallbacks)
        {
            _animationTimelineChangedDuringDispatch = true;
            return;
        }

        RefreshCurrentAnimationFrame(bypassThrottle: true);
    }

    private void ClearAnimationRenderState()
    {
        DisableAnimationLayerCaching();
        InvalidateNativeCompositionState();
        _animatedDocument = null;
        _lastRenderedAnimationFrameState = null;
        _pendingAnimationFrameState = null;
        _lastRenderedAnimationTime = TimeSpan.MinValue;
        LastAnimationDirtyTargetCount = 0;
    }

    private void InitializeJavaScriptRuntime(
        SvgDocument svgDocument,
        bool executeDocumentScripts = true,
        bool dispatchLoadEvent = true)
    {
        _javaScriptRuntime = null;
        if (!Settings.EnableJavaScript)
        {
            return;
        }

        var factory = Settings.JavaScriptRuntimeFactory ?? SKSvgSettings.DefaultJavaScriptRuntimeFactory;
        if (factory is null)
        {
            throw new InvalidOperationException(
                "SVG JavaScript support is not registered. Reference the Svg.Skia.JavaScript package and call SKSvgJavaScriptRuntime.Register() before loading JavaScript-enabled SVG content.");
        }

        var runtime = factory.Create(svgDocument, CreateJavaScriptSettings());
        _javaScriptRuntime = runtime;
        if (runtime is ISKSvgJavaScriptViewerRuntime viewerRuntime)
        {
            viewerRuntime.SetViewerHost(this);
        }

        runtime.SetTextContentHost(new SvgJavaScriptTextContentHostAdapter(this));
        if (AnimationController is { } controller)
        {
            runtime.SetAnimationHost(new SvgJavaScriptAnimationHostAdapter(this, controller));
        }

        if (executeDocumentScripts)
        {
            runtime.ExecuteDocumentScripts(dispatchLoadEvent);
        }
    }

    internal SKSvgJavaScriptEventResult DispatchJavaScriptEvent(
        SvgElement element,
        SvgElement targetElement,
        SvgElement? relatedElement,
        string eventType,
        string attributeName,
        SvgPointerInput input)
    {
        object? eventFacade = null;
        return DispatchJavaScriptEvent(
            element,
            targetElement,
            relatedElement,
            eventType,
            attributeName,
            input,
            ref eventFacade);
    }

    internal SKSvgJavaScriptEventResult DispatchJavaScriptEvent(
        SvgElement element,
        SvgElement targetElement,
        SvgElement? relatedElement,
        string eventType,
        string attributeName,
        SvgPointerInput input,
        ref object? eventFacade)
    {
        var runtime = _javaScriptRuntime;
        if (runtime is null || SourceDocument is null)
        {
            return SKSvgJavaScriptEventResult.NotExecuted;
        }

        var handlerElement = NormalizeJavaScriptEventElement(element);
        var sourceTargetElement = NormalizeJavaScriptEventElement(targetElement);
        var sourceRelatedElement = relatedElement is null ? null : NormalizeJavaScriptEventElement(relatedElement);
        var hasUseInstanceTarget = TryResolveJavaScriptUseInstanceTarget(
            runtime,
            sourceTargetElement,
            input.PicturePoint,
            out var resolvedTargetNode,
            out var correspondingElement);
        var resolvedRelatedTargetNode = sourceRelatedElement is null ? null : runtime.GetElement(sourceRelatedElement);
        eventFacade ??= runtime.CreateEvent(
            eventType,
            resolvedTargetNode,
            resolvedRelatedTargetNode,
            CreateJavaScriptEventInput(input));

        var mutationVersion = runtime.MutationVersion;
        var result = ExecuteJavaScriptEventHandlerAndListeners(
            runtime,
            handlerElement,
            sourceTargetElement,
            correspondingElement,
            hasUseInstanceTarget,
            eventFacade,
            eventType,
            attributeName);
        if (runtime.MutationVersion == mutationVersion)
        {
            return result;
        }

        InvalidateRetainedSceneGraph();
        if (AnimationController is { } controller)
        {
            // SMIL animations run on the current base value: re-read the bindings so a base value
            // the script changed feeds to/by/additive animations from this frame on (#643).
            controller.RefreshBindings();
            ClearAnimationRenderState();
            RefreshCurrentAnimationFrame(bypassThrottle: true);
        }
        else
        {
            _ = RenderSvgDocument(SourceDocument);
        }

        return result;
    }

    private static SKSvgJavaScriptEventResult ExecuteJavaScriptEventHandlerAndListeners(
        ISKSvgJavaScriptRuntime runtime,
        SvgElement handlerElement,
        SvgElement targetElement,
        SvgElement? correspondingElement,
        bool hasUseInstanceTarget,
        object eventFacade,
        string eventType,
        string attributeName)
    {
        if (!hasUseInstanceTarget ||
            correspondingElement is null ||
            !ReferenceEquals(handlerElement, targetElement))
        {
            return runtime.ExecuteEventHandlerAndListeners(
                handlerElement,
                eventFacade,
                eventType,
                attributeName);
        }

        var correspondingResult = runtime.ExecuteEventHandlerAndListeners(
            correspondingElement,
            eventFacade,
            eventType,
            attributeName);

        if (correspondingResult.CancelBubble)
        {
            return correspondingResult;
        }

        var useResult = runtime.ExecuteEventHandlerAndListeners(
            handlerElement,
            eventFacade,
            eventType,
            attributeName);

        return CombineJavaScriptEventResults(correspondingResult, useResult);
    }

    private static SKSvgJavaScriptEventResult CombineJavaScriptEventResults(
        SKSvgJavaScriptEventResult first,
        SKSvgJavaScriptEventResult second)
    {
        if (!first.Executed)
        {
            return second;
        }

        if (!second.Executed)
        {
            return first;
        }

        return new SKSvgJavaScriptEventResult(
            executed: true,
            mutated: first.Mutated || second.Mutated,
            cancelBubble: first.CancelBubble || second.CancelBubble,
            defaultPrevented: first.DefaultPrevented || second.DefaultPrevented);
    }

    private bool TryResolveJavaScriptUseInstanceTarget(
        ISKSvgJavaScriptRuntime runtime,
        SvgElement targetElement,
        SKPoint picturePoint,
        out object targetNode,
        out SvgElement? correspondingElement)
    {
        if (targetElement is SvgUse use &&
            HitTestTopmostSceneNode(picturePoint) is { } hitNode)
        {
            var hitTargetElement = hitNode.HitTestTargetElement is null
                ? null
                : NormalizeJavaScriptEventElement(hitNode.HitTestTargetElement);
            var hitElement = hitNode.Element is SvgElement element
                ? NormalizeJavaScriptEventElement(element)
                : null;

            if (ReferenceEquals(hitTargetElement, targetElement) &&
                hitElement is not null &&
                !ReferenceEquals(hitElement, targetElement))
            {
                var instance = runtime.FindUseInstance(use, hitElement);
                if (instance is not null)
                {
                    correspondingElement = hitElement;
                    targetNode = instance;
                    return true;
                }
            }
        }

        correspondingElement = null;
        targetNode = runtime.GetElement(targetElement);
        return false;
    }

    private SvgElement NormalizeJavaScriptEventElement(SvgElement element)
    {
        return NormalizeSourceDocumentElement(element);
    }

    private SvgElement? NormalizeAnimationEventElement(SvgElement? element)
    {
        return element is null ? null : NormalizeSourceDocumentElement(element);
    }

    private SvgElement NormalizeSourceDocumentElement(SvgElement element)
    {
        if (SourceDocument is null ||
            ReferenceEquals(element.OwnerDocument, SourceDocument))
        {
            return element;
        }

        var resolved = SvgElementAddress.Create(element).Resolve(SourceDocument);
        return resolved ?? element;
    }

    private SKSvgJavaScriptRuntimeSettings CreateJavaScriptSettings()
    {
        return new SKSvgJavaScriptRuntimeSettings
        {
            EnableExternalJavaScript = Settings.EnableExternalJavaScript,
            TimeoutMilliseconds = Settings.JavaScriptTimeoutMilliseconds,
            MaxStatements = Settings.JavaScriptMaxStatements,
            ThrowOnError = Settings.ThrowOnJavaScriptError
        };
    }

    private static SKSvgJavaScriptEventInput CreateJavaScriptEventInput(SvgPointerInput input)
    {
        return new SKSvgJavaScriptEventInput(
            input.PicturePoint.X,
            input.PicturePoint.Y,
            ToJavaScriptMouseButton(input.Button),
            input.ClickCount,
            input.WheelDelta,
            input.AltKey,
            input.ShiftKey,
            input.CtrlKey);
    }

    private static SKSvgJavaScriptMouseButton ToJavaScriptMouseButton(SvgMouseButton button)
    {
        return button switch
        {
            SvgMouseButton.Left => SKSvgJavaScriptMouseButton.Left,
            SvgMouseButton.Middle => SKSvgJavaScriptMouseButton.Middle,
            SvgMouseButton.Right => SKSvgJavaScriptMouseButton.Right,
            SvgMouseButton.XButton1 => SKSvgJavaScriptMouseButton.XButton1,
            SvgMouseButton.XButton2 => SKSvgJavaScriptMouseButton.XButton2,
            _ => SKSvgJavaScriptMouseButton.None
        };
    }

    private sealed class SvgJavaScriptAnimationHostAdapter : ISKSvgJavaScriptAnimationHost
    {
        private readonly SKSvg _owner;
        private readonly SvgAnimationController _controller;

        public SvgJavaScriptAnimationHostAdapter(SKSvg owner, SvgAnimationController controller)
        {
            _owner = owner;
            _controller = controller;
        }

        public TimeSpan CurrentTime => _owner._animationTimelineCallbackTime ?? _controller.Clock.CurrentTime;

        public void Seek(TimeSpan time)
        {
            _controller.Clock.Seek(time);
        }

        public bool BeginElement(SvgAnimationElement animation, TimeSpan offset)
        {
            var scheduled = _controller.BeginElement(animation, TranslateOffset(offset));
            if (scheduled)
            {
                _owner.NotifyAnimationTimelineMutation();
            }

            return scheduled;
        }

        public bool EndElement(SvgAnimationElement animation, TimeSpan offset)
        {
            var scheduled = _controller.EndElement(animation, TranslateOffset(offset));
            if (scheduled)
            {
                _owner.NotifyAnimationTimelineMutation();
            }

            return scheduled;
        }

        public bool TryGetStartTime(SvgAnimationElement animation, out TimeSpan startTime)
        {
            return _controller.TryGetStartTime(animation, CurrentTime, out startTime);
        }

        public bool TryGetBaseAttributeValue(SvgElement element, string attributeName, out string value)
        {
            return _controller.TryGetBaseAttributeValue(element, attributeName, out value);
        }

        private TimeSpan TranslateOffset(TimeSpan offset)
        {
            if (_owner._animationTimelineCallbackTime is not { } callbackTime)
            {
                return offset;
            }

            return callbackTime - _controller.Clock.CurrentTime + offset;
        }
    }
}
