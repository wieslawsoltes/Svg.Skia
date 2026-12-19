using System;
using System.Collections.Generic;
using ShimSkiaSharp;

namespace Svg.Skia;

public sealed partial class SvgInteractionDispatcher
{

    private bool DispatchRoutedEvent(
        SKSvg? svg,
        SvgPointerEventType eventType,
        SvgElement? target,
        SvgSceneNode? targetNode,
        SvgElement? relatedElement,
        SvgPointerInput input,
        string svgEventName,
        ref bool animationFrameDirty,
        ref bool pointerRetestDirty)
    {
        return DispatchRoutedEventCore(svg, eventType, target, targetNode, relatedElement, input, svgEventName, ref animationFrameDirty, ref pointerRetestDirty).Handled;
    }

    private SvgRoutedEventDispatchResult DispatchRoutedEventCore(
        SKSvg? svg,
        SvgPointerEventType eventType,
        SvgElement? target,
        SvgSceneNode? targetNode,
        SvgElement? relatedElement,
        SvgPointerInput input,
        string svgEventName,
        ref bool animationFrameDirty,
        ref bool pointerRetestDirty)
    {
        var cursor = ResolveCursor(target);
        if (target is null)
        {
            return new SvgRoutedEventDispatchResult(
                DispatchShared(
                    eventType,
                    null,
                    null,
                    relatedElement,
                    SvgPointerEventRoutePhase.Target,
                    input,
                    cursor),
                defaultPrevented: false);
        }

        if (DispatchTunnelEvent(
                eventType,
                target,
                relatedElement,
                input,
                cursor))
        {
            return new SvgRoutedEventDispatchResult(handled: true, defaultPrevented: false);
        }

        var handled = false;
        var defaultPrevented = false;
        object? javaScriptEvent = null;
        foreach (var element in BuildRoute(target))
        {
            var animationTriggered = ReferenceEquals(element, target)
                ? svg?.RecordAnimationPointerEvent(element, targetNode, eventType) == true
                : svg?.RecordAnimationPointerEvent(element, eventType) == true;
            animationFrameDirty |= animationTriggered;
            pointerRetestDirty |= animationTriggered;
            var javaScriptResult = svg?.DispatchJavaScriptEvent(element, target, relatedElement, ToJavaScriptEventType(svgEventName), svgEventName, input, ref javaScriptEvent);
            pointerRetestDirty |= javaScriptResult?.Mutated == true;
            var javaScriptDefaultPrevented = javaScriptResult?.DefaultPrevented == true;
            defaultPrevented |= javaScriptDefaultPrevented;
            handled |= javaScriptDefaultPrevented;
            DispatchSvgMouseEvent(element, svgEventName, input);
            var routePhase = ReferenceEquals(element, target)
                ? SvgPointerEventRoutePhase.Target
                : SvgPointerEventRoutePhase.Bubble;

            if (DispatchShared(eventType, element, target, relatedElement, routePhase, input, cursor) ||
                javaScriptResult?.CancelBubble == true)
            {
                return new SvgRoutedEventDispatchResult(handled: true, defaultPrevented: defaultPrevented);
            }
        }

        return new SvgRoutedEventDispatchResult(handled, defaultPrevented);
    }

    private bool DispatchTunnelEvent(
        SvgPointerEventType eventType,
        SvgElement target,
        SvgElement? relatedElement,
        SvgPointerInput input,
        string? cursor)
    {
        var route = BuildRoute(target);
        for (var index = route.Count - 1; index > 0; index--)
        {
            if (DispatchShared(
                    eventType,
                    route[index],
                    target,
                    relatedElement,
                    SvgPointerEventRoutePhase.Tunnel,
                    input,
                    cursor))
            {
                return true;
            }
        }

        return false;
    }

    private static void RefreshAnimationFrame(SKSvg? svg, bool animationFrameDirty)
    {
        if (animationFrameDirty)
        {
            svg?.RefreshCurrentAnimationFrame(bypassThrottle: true);
        }
    }

    private static List<SvgElement> BuildRoute(SvgElement target)
    {
        var route = new List<SvgElement>();
        for (var current = target; current is not null; current = current.Parent)
        {
            route.Add(current);
        }

        return route;
    }

    private bool DispatchShared(
        SvgPointerEventType eventType,
        SvgElement? element,
        SvgElement? targetElement,
        SvgElement? relatedElement,
        SvgPointerEventRoutePhase routePhase,
        SvgPointerInput input,
        string? cursor)
    {
        var dispatched = Dispatched;
        if (dispatched is null)
        {
            return false;
        }

        var args = new SvgPointerEventArgs(
            eventType,
            element,
            targetElement,
            relatedElement,
            routePhase,
            input,
            cursor);

        dispatched(this, args);
        return args.Handled;
    }

    private void DispatchSvgMouseEvent(SvgElement? element, string eventName, SvgPointerInput input)
    {
        var elementId = element?.ID;
        if (!RaiseSvgElementEvents || string.IsNullOrWhiteSpace(elementId))
        {
            return;
        }

        var registeredElementId = elementId!;
        _eventCallerRegistry.Invoke(
            registeredElementId + "/" + eventName,
            input.PicturePoint.X,
            input.PicturePoint.Y,
            ToSvgMouseButtonValue(input.Button),
            input.ClickCount,
            input.AltKey,
            input.ShiftKey,
            input.CtrlKey,
            input.SessionId);
    }

    private void DispatchSvgMouseScroll(SvgElement? element, SvgPointerInput input)
    {
        var elementId = element?.ID;
        if (!RaiseSvgElementEvents || string.IsNullOrWhiteSpace(elementId))
        {
            return;
        }

        var registeredElementId = elementId!;
        _eventCallerRegistry.Invoke(
            registeredElementId + "/onmousescroll",
            input.WheelDelta,
            input.AltKey,
            input.ShiftKey,
            input.CtrlKey,
            input.SessionId);
    }

    private void EnsureEventBridge(SKSvg? svg)
    {
        if (!RaiseSvgElementEvents)
        {
            return;
        }

        var root = GetRootElement(svg);
        if (ReferenceEquals(root, _registeredRoot))
        {
            return;
        }

        _eventCallerRegistry.Clear();
        _registeredRoot = root;

        if (root is { })
        {
            RegisterTree(root);
        }
    }

    private static SvgElement? GetRootElement(SKSvg? svg)
    {
        return svg?.SourceDocument ?? svg?.RetainedSceneGraph?.SourceDocument;
    }

    private void RegisterTree(SvgElement element)
    {
        if (!string.IsNullOrWhiteSpace(element.ID))
        {
            element.RegisterEvents(_eventCallerRegistry);
        }

        foreach (var child in element.Children)
        {
            RegisterTree(child);
        }
    }

    private static string? ResolveCursor(SvgElement? target)
    {
        for (var current = target; current is not null; current = current.Parent)
        {
            if (current.TryGetAttribute("cursor", out var cursor) &&
                !string.IsNullOrWhiteSpace(cursor))
            {
                var normalizedCursor = cursor.Trim();
                if (string.Equals(normalizedCursor, "inherit", StringComparison.OrdinalIgnoreCase))
                {
                    continue;
                }

                return normalizedCursor;
            }
        }

        return null;
    }

    private static SvgElement? ResolveFocusableElement(SvgElement? target)
    {
        for (var current = target; current is not null; current = current.Parent)
        {
            if (IsFocusableElement(current))
            {
                return current;
            }
        }

        return null;
    }

    private static bool IsFocusableElement(SvgElement element)
    {
        if (TryGetBooleanAttribute(element, "focusable", out var focusable))
        {
            return focusable;
        }

        if (TryGetTabIndex(element, out var tabIndex))
        {
            return tabIndex >= 0;
        }

        return element is SvgAnchor anchor &&
               anchor.TryGetEffectiveHrefString(out var href) &&
               !string.IsNullOrWhiteSpace(href);
    }

    private static bool TryGetBooleanAttribute(SvgElement element, string attributeName, out bool value)
    {
        value = false;
        if (!element.TryGetAttribute(attributeName, out var rawValue) ||
            string.IsNullOrWhiteSpace(rawValue))
        {
            return false;
        }

        var normalized = rawValue.Trim();
        if (string.Equals(normalized, "true", StringComparison.OrdinalIgnoreCase))
        {
            value = true;
            return true;
        }

        if (string.Equals(normalized, "false", StringComparison.OrdinalIgnoreCase))
        {
            value = false;
            return true;
        }

        return false;
    }

    private static bool TryGetTabIndex(SvgElement element, out int tabIndex)
    {
        tabIndex = 0;
        return element.TryGetAttribute("tabindex", out var rawValue) &&
               int.TryParse(rawValue?.Trim(), out tabIndex);
    }

    private static int ToSvgMouseButtonValue(SvgMouseButton button)
    {
        return button switch
        {
            SvgMouseButton.Left => 1,
            SvgMouseButton.Middle => 2,
            SvgMouseButton.Right => 3,
            SvgMouseButton.XButton1 => 4,
            SvgMouseButton.XButton2 => 5,
            _ => 0
        };
    }

    private static string ToJavaScriptEventType(string svgEventName)
    {
        return svgEventName.StartsWith("on", StringComparison.Ordinal)
            ? svgEventName.Substring(2)
            : svgEventName;
    }
}
