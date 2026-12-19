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

    private static SvgElement? GetResolvedPaintServerElement(SvgElement owner, SvgPaintServer? server)
    {
        if (!MayResolvePaintServerResource(server))
        {
            return null;
        }

        var resolvedServer = server is SvgDeferredPaintServer
            ? SvgDeferredPaintServer.TryGet<SvgPaintServer>(server, owner)
            : server;
        var paintServerElement = resolvedServer as SvgElement;
        return IsPaintServerResource(resolvedServer) &&
               paintServerElement is not null &&
               paintServerElement.PassesConditionalProcessing(DrawAttributes.None)
            ? paintServerElement
            : null;
    }

    private static bool MayResolvePaintServerResource(SvgPaintServer? server)
    {
        if (server is null ||
            server == SvgPaintServer.None ||
            server == SvgPaintServer.Inherit ||
            server == SvgPaintServer.NotSet ||
            server is SvgColourServer ||
            server is SvgContextPaintServer)
        {
            return false;
        }

        return server is not SvgDeferredPaintServer deferredServer ||
               IsDeferredPaintServerReference(deferredServer);
    }

    private static bool IsPaintServerResource(SvgPaintServer? server)
    {
        return server is SvgGradientServer or SvgPatternServer;
    }

    private static bool IsDeferredPaintServerReference(SvgDeferredPaintServer deferredServer)
    {
        var value = deferredServer.DeferredId;
        if (string.IsNullOrEmpty(value) ||
            !TryGetTrimmedRange(value, out var start, out var length))
        {
            return false;
        }

        return value[start] == '#' ||
               StartsWithRange(value, start, length, "url(");
    }

    private static bool HasPaintServerReference(SvgElement owner, SvgPaintServer? server)
    {
        return GetResolvedPaintServerElement(owner, server) is not null;
    }

    private static SvgElement? ResolveReference(SvgElement owner, Uri? uri)
    {
        if (uri is null)
        {
            return null;
        }

        SvgElement? referencedElement;
        if (uri.IsAbsoluteUri)
        {
            referencedElement = SvgService.GetReference<SvgElement>(owner, uri);
        }
        else
        {
            using var processingScope = SvgProcessingLimits.Enter("reference resolution");
            SvgProcessingLimits.CountReferenceResolution();
            referencedElement = owner.OwnerDocument?.GetElementById(uri.ToString());
        }

        return referencedElement is not null &&
               referencedElement.PassesConditionalProcessing(DrawAttributes.None)
            ? referencedElement
            : null;
    }

    private static string? TryGetResourceKey(SvgElement owner, Uri? uri, Func<SvgElement?, string?>? getElementAddressKey = null)
    {
        return (getElementAddressKey ?? TryGetElementAddressKey)(ResolveReference(owner, uri));
    }

    private static string? TryGetClipResourceKey(SvgElement? element, Func<SvgElement?, string?>? getElementAddressKey = null)
    {
        if (element is null ||
            !IsClipPathApplicableElement(element))
        {
            return null;
        }

        var clipUri = GetClipPathReferenceUri(element);
        if (clipUri is null)
        {
            return null;
        }

        var svgClipPath = SvgService.GetReference<SvgClipPath>(element, clipUri);
        return svgClipPath is not null &&
               svgClipPath.PassesConditionalProcessing(DrawAttributes.None)
            ? (getElementAddressKey ?? TryGetElementAddressKey)(svgClipPath)
            : null;
    }

    private static string? TryGetMaskResourceKey(SvgElement element, Func<SvgElement?, string?>? getElementAddressKey = null)
    {
        var maskUri = GetReferenceUri(element, "mask");
        if (maskUri is null)
        {
            return null;
        }

        var svgMask = SvgService.GetReference<SvgMask>(element, maskUri);
        return svgMask is not null &&
               svgMask.PassesConditionalProcessing(DrawAttributes.None)
            ? (getElementAddressKey ?? TryGetElementAddressKey)(svgMask)
            : null;
    }

    private static bool HasMaskReference(SvgElement element)
    {
        return GetReferenceUri(element, "mask") is not null;
    }

    internal static void AssignRetainedResourceKeys(SvgSceneNode node, SvgElement? element, Func<SvgElement?, string?>? getElementAddressKey = null)
    {
        node.ClipResourceKey = null;
        node.MaskResourceKey = null;
        node.FilterResourceKey = null;

        if (element is not null &&
            IsClipPathApplicableElement(element))
        {
            node.ClipResourceKey = TryGetClipResourceKey(element, getElementAddressKey);
        }

        if (element is SvgMask)
        {
            node.MaskResourceKey = TryGetMaskResourceKey(element, getElementAddressKey);
            return;
        }

        if (element is not SvgVisualElement visualElement)
        {
            return;
        }

        node.MaskResourceKey = TryGetMaskResourceKey(visualElement, getElementAddressKey);
        node.FilterResourceKey = TryGetResourceKey(visualElement, SvgSceneFilterContext.GetFilterReferenceUri(visualElement), getElementAddressKey);
    }

    private static void AssignRetainedResourceKeys(
        SvgSceneNode node,
        SvgElement? element,
        SvgSceneCompileContext compileContext)
    {
        node.ClipResourceKey = null;
        node.MaskResourceKey = null;
        node.FilterResourceKey = null;

        if (compileContext.ActiveDocumentMayContainClipPathDeclarations &&
            element is not null &&
            IsClipPathApplicableElement(element))
        {
            node.ClipResourceKey = compileContext.GetClipResourceKey(element);
        }

        if (element is SvgMask)
        {
            if (compileContext.ActiveDocumentMayContainMaskDeclarations)
            {
                node.MaskResourceKey = compileContext.GetMaskResourceKey(element);
            }

            return;
        }

        if (element is not SvgVisualElement visualElement)
        {
            return;
        }

        if (compileContext.ActiveDocumentMayContainMaskDeclarations)
        {
            node.MaskResourceKey = compileContext.GetMaskResourceKey(visualElement);
        }

        if (compileContext.ActiveDocumentMayContainFilterDeclarations)
        {
            node.FilterResourceKey = compileContext.GetFilterResourceKey(visualElement);
        }
    }

    internal static void AssignRetainedVisualState(
        SvgSceneNode node,
        SvgElement? element,
        bool mayContainMixBlendModeDeclarations = true,
        bool mayContainIsolationDeclarations = true,
        bool mayContainCursorDeclarations = true,
        bool mayContainEnableBackgroundDeclarations = true)
    {
        node.PointerEvents = SvgPointerEvents.VisiblePainted;
        node.IsVisible = true;
        node.IsDisplayNone = false;
        node.Cursor = null;
        node.CreatesBackgroundLayer = false;
        node.BackgroundClip = null;
        node.IsIsolationGroup = false;
        node.BlendModePaint = null;

        if (mayContainCursorDeclarations &&
            element is not null &&
            TryGetCursorAttribute(element, out var cursor))
        {
            node.Cursor = cursor;
        }

        if (element is SvgVisualElement visualElement)
        {
            node.PointerEvents = visualElement.PointerEvents;
            node.IsVisible = visualElement.Visible;
            node.IsDisplayNone = string.Equals(visualElement.Display?.Trim(), "none", StringComparison.OrdinalIgnoreCase);
        }

        if (mayContainEnableBackgroundDeclarations &&
            element is not null &&
            element.IsContainerElement() &&
            TryParseEnableBackground(element, out var backgroundClip))
        {
            node.CreatesBackgroundLayer = true;
            node.BackgroundClip = backgroundClip;
        }

        if (mayContainMixBlendModeDeclarations &&
            element is not null &&
            TryParseMixBlendMode(element, out var blendMode))
        {
            node.BlendModePaint = new SKPaint
            {
                BlendMode = blendMode
            };
        }

        if (mayContainIsolationDeclarations &&
            element is not null &&
            element.IsContainerElement() &&
            TryParseIsolation(element))
        {
            node.IsIsolationGroup = true;
        }
    }

    private static bool TryParseIsolation(SvgElement element)
    {
        return TryGetDeclaredComputedStyleValue(element, SvgComputedStyleMetadata.Isolation, out var rawValue) &&
               SvgComputedStyleMetadata.TryParseIsolation(rawValue, out var isolation) &&
               isolation == SvgIsolation.Isolate;
    }

    private static bool TryParseMixBlendMode(SvgElement element, out SKBlendMode blendMode)
    {
        blendMode = SKBlendMode.SrcOver;
        if (!TryGetDeclaredComputedStyleValue(element, SvgComputedStyleMetadata.MixBlendMode, out var rawValue) ||
            !SvgComputedStyleMetadata.TryParseMixBlendMode(rawValue, out var value))
        {
            return false;
        }

        switch (value)
        {
            case SvgMixBlendMode.Multiply:
                blendMode = SKBlendMode.Multiply;
                return true;
            case SvgMixBlendMode.Screen:
                blendMode = SKBlendMode.Screen;
                return true;
            case SvgMixBlendMode.Overlay:
                blendMode = SKBlendMode.Overlay;
                return true;
            case SvgMixBlendMode.Darken:
                blendMode = SKBlendMode.Darken;
                return true;
            case SvgMixBlendMode.Lighten:
                blendMode = SKBlendMode.Lighten;
                return true;
            case SvgMixBlendMode.ColorDodge:
                blendMode = SKBlendMode.ColorDodge;
                return true;
            case SvgMixBlendMode.ColorBurn:
                blendMode = SKBlendMode.ColorBurn;
                return true;
            case SvgMixBlendMode.HardLight:
                blendMode = SKBlendMode.HardLight;
                return true;
            case SvgMixBlendMode.SoftLight:
                blendMode = SKBlendMode.SoftLight;
                return true;
            case SvgMixBlendMode.Difference:
                blendMode = SKBlendMode.Difference;
                return true;
            case SvgMixBlendMode.Exclusion:
                blendMode = SKBlendMode.Exclusion;
                return true;
            case SvgMixBlendMode.Hue:
                blendMode = SKBlendMode.Hue;
                return true;
            case SvgMixBlendMode.Saturation:
                blendMode = SKBlendMode.Saturation;
                return true;
            case SvgMixBlendMode.Color:
                blendMode = SKBlendMode.Color;
                return true;
            case SvgMixBlendMode.Luminosity:
                blendMode = SKBlendMode.Luminosity;
                return true;
            default:
                return false;
        }
    }

    private static bool TryGetDeclaredComputedStyleValue(
        SvgElement element,
        SvgComputedStyleMetadata metadata,
        out string value)
    {
        value = string.Empty;
        if (!element.TryGetOwnCascadedStyleValue(metadata.Name, out var rawValue))
        {
            return false;
        }

        var normalizedValue = rawValue.Trim();
        if (normalizedValue.Length == 0)
        {
            return false;
        }

        if (string.Equals(normalizedValue, "inherit", StringComparison.OrdinalIgnoreCase))
        {
            return element.ComputedStyle.TryGetPropertyValue(metadata.Name, out value) &&
                   !IsInitialComputedStyleValue(metadata, value);
        }

        if (string.Equals(normalizedValue, "initial", StringComparison.OrdinalIgnoreCase) ||
            string.Equals(normalizedValue, "unset", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        if (!metadata.IsValid(normalizedValue) ||
            IsInitialComputedStyleValue(metadata, normalizedValue))
        {
            return false;
        }

        value = normalizedValue;
        return true;
    }

    private static bool IsInitialComputedStyleValue(SvgComputedStyleMetadata metadata, string value)
    {
        return metadata.InitialValue is not null &&
               string.Equals(value, metadata.InitialValue, StringComparison.OrdinalIgnoreCase);
    }

    private static Uri? GetUriAttribute(SvgElement element, string name)
    {
        return GetReferenceUri(element, name);
    }

    private static Uri? GetClipPathReferenceUri(SvgElement element)
    {
        if ((!element.TryGetOwnCascadedStyleValue("clip-path", out var value) &&
             !element.TryGetAttribute("clip-path", out value)) ||
            string.IsNullOrEmpty(value) ||
            !TryGetTrimmedRange(value, out var start, out var length))
        {
            return null;
        }

        if (StartsWithRange(value, start, length, "url(") ||
            value[start] == '#')
        {
            return TryCreateMarkerReferenceUri(value);
        }

        return null;
    }

    private static bool IsClipPathApplicableElement(SvgElement element)
    {
        return element is SvgVisualElement || element.IsContainerElement();
    }

    private static Uri? GetReferenceUri(SvgElement element, string name)
    {
        if ((!element.TryGetOwnCascadedStyleValue(name, out var value) &&
             !element.TryGetAttribute(name, out value)) ||
            string.IsNullOrWhiteSpace(value))
        {
            return null;
        }

        return TryCreateMarkerReferenceUri(value);
    }

    private static bool TryGetTrimmedRange(string value, out int start, out int length)
    {
        start = 0;
        var end = value.Length - 1;

        while (start <= end && char.IsWhiteSpace(value[start]))
        {
            start++;
        }

        while (end >= start && char.IsWhiteSpace(value[end]))
        {
            end--;
        }

        length = end - start + 1;
        return length > 0;
    }

    private static bool StartsWithRange(string value, int start, int length, string expected)
    {
        return length >= expected.Length &&
               string.Compare(value, start, expected, 0, expected.Length, StringComparison.OrdinalIgnoreCase) == 0;
    }

    private static bool TryGetCursorAttribute(SvgElement element, out string? cursor)
    {
        cursor = null;
        if (!element.TryGetAttribute("cursor", out var cursorValue) ||
            string.IsNullOrWhiteSpace(cursorValue))
        {
            return false;
        }

        var normalizedCursor = cursorValue.Trim();
        if (string.Equals(normalizedCursor, "inherit", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        cursor = normalizedCursor;
        return true;
    }

    private static bool TryParseEnableBackground(SvgElement element, out SKRect? clip)
    {
        clip = null;
        if ((!element.TryGetOwnCascadedStyleValue("enable-background", out var enableBackground) &&
             !element.TryGetAttribute("enable-background", out enableBackground)) ||
            string.IsNullOrWhiteSpace(enableBackground))
        {
            return false;
        }

        enableBackground = enableBackground.Trim();
        if (enableBackground.Equals("accumulate", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        if (!enableBackground.StartsWith("new", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        if (enableBackground.Length <= 3)
        {
            return true;
        }

        if (!char.IsWhiteSpace(enableBackground[3]) && enableBackground[3] != ',')
        {
            return false;
        }

        var parts = enableBackground.Substring(4, enableBackground.Length - 4)
            .Split(new[] { ' ', '\t', '\r', '\n', ',' }, StringSplitOptions.RemoveEmptyEntries);

        if (parts.Length != 4)
        {
            return false;
        }

        var values = new float[4];
        for (var i = 0; i < parts.Length; i++)
        {
            if (!float.TryParse(parts[i].Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out var value) ||
                !IsFinite(value))
            {
                return false;
            }

            values[i] = value;
        }

        if (values[2] < 0f || values[3] < 0f)
        {
            return false;
        }

        clip = SKRect.Create(values[0], values[1], values[2], values[3]);
        return true;
    }

    private static bool IsFinite(float value)
        => !float.IsNaN(value) && !float.IsInfinity(value);

    private static List<string> PruneCompilationRoots(SvgSceneDocument sceneDocument, IReadOnlyCollection<string> compilationRootKeys)
    {
        var nodes = new List<SvgSceneNode>(compilationRootKeys.Count);
        foreach (var compilationRootKey in compilationRootKeys)
        {
            if (sceneDocument.TryGetCompilationRoot(compilationRootKey, out var node) && node is not null)
            {
                nodes.Add(node);
            }
        }

        // Depths are computed once per node (#605): the comparator used to walk to the root on every call.
        // The stable index keeps equal-depth roots in their original order, like the former sort's inputs.
        var depthOrder = new (int Depth, int Index, SvgSceneNode Node)[nodes.Count];
        for (var i = 0; i < nodes.Count; i++)
        {
            depthOrder[i] = (GetDepth(nodes[i]), i, nodes[i]);
        }

        Array.Sort(depthOrder, static (left, right) =>
        {
            var byDepth = left.Depth.CompareTo(right.Depth);
            return byDepth != 0 ? byDepth : left.Index.CompareTo(right.Index);
        });

        for (var i = 0; i < depthOrder.Length; i++)
        {
            nodes[i] = depthOrder[i].Node;
        }

        var result = new List<string>(nodes.Count);
        var selected = new HashSet<string>(StringComparer.Ordinal);

        foreach (var node in nodes)
        {
            var skip = false;
            for (var current = node.Parent; current is not null; current = current.Parent)
            {
                if (current.IsCompilationRootBoundary &&
                    !string.IsNullOrWhiteSpace(current.CompilationRootKey) &&
                    selected.Contains(current.CompilationRootKey!))
                {
                    skip = true;
                    break;
                }
            }

            if (skip || string.IsNullOrWhiteSpace(node.CompilationRootKey) || !selected.Add(node.CompilationRootKey!))
            {
                continue;
            }

            result.Add(node.CompilationRootKey!);
        }

        return result;
    }

    private static int GetDepth(SvgSceneNode node)
    {
        var depth = 0;
        for (var current = node.Parent; current is not null; current = current.Parent)
        {
            depth++;
        }

        return depth;
    }
}
