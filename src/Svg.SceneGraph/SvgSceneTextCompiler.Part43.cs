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

    private static float GetFlattenedTextLengthRangeAdvance(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        IReadOnlyList<float> naturalAdvances,
        IReadOnlyList<float> stepAdvances,
        IReadOnlyList<float> glyphScales,
        int start,
        int count)
    {
        if (count <= 0 || start < 0 || start >= codepoints.Count)
        {
            return 0f;
        }

        var end = Math.Min(codepoints.Count, start + count);
        var advance = 0f;
        for (var i = start; i < end; i++)
        {
            if (i < end - 1)
            {
                advance += i < stepAdvances.Count ? stepAdvances[i] : 0f;
            }
            else
            {
                advance += naturalAdvances[i] * glyphScales[i];
            }
        }

        return Math.Max(0f, advance);
    }

    private static int CountFlattenedTextLengthGaps(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        int start,
        int count)
    {
        var gapCount = 0;
        var end = Math.Min(codepoints.Count, start + count);
        for (var i = start; i < end - 1; i++)
        {
            if (IsEffectiveFlattenedTextLengthGap(codepoints, i))
            {
                gapCount++;
            }
        }

        return gapCount;
    }

    private static void AddFlattenedTextLengthGapAdvance(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        float[] stepAdvances,
        int start,
        int count,
        float extraGapAdvance)
    {
        var end = Math.Min(codepoints.Count, start + count);
        for (var i = start; i < end - 1; i++)
        {
            if (IsEffectiveFlattenedTextLengthGap(codepoints, i))
            {
                stepAdvances[i] += extraGapAdvance;
            }
        }
    }

    private static bool IsEffectiveFlattenedTextLengthGap(
        IReadOnlyList<FlattenedTextCodepoint> codepoints,
        int stepIndex)
    {
        return stepIndex >= 0 &&
               stepIndex + 1 < codepoints.Count &&
               !codepoints[stepIndex + 1].X.HasValue;
    }

    private static bool TryCollectFlattenedTextCodepoints(
        SvgTextBase svgTextBase,
        bool trimLeadingWhitespaceAtStart,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out List<FlattenedTextCodepoint> codepoints)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        return TryCollectFlattenedTextCodepoints(
            svgTextBase,
            trimLeadingWhitespaceAtStart,
            viewport,
            assetLoader,
            applyRootPositions: true,
            preservePreLineBreaks: false,
            out codepoints);
    }

    private static bool TryCollectFlattenedTextCodepointsWithRotations(
        SvgTextBase svgTextBase,
        bool trimLeadingWhitespaceAtStart,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        out List<FlattenedTextCodepoint> codepoints)
    {
        codepoints = new List<FlattenedTextCodepoint>();
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        var rotationState = ResolveRotationState(svgTextBase, null);
        if (!TryCollectFlattenedTextCodepoints(
                GetContentNodeList(svgTextBase),
                svgTextBase,
                codepoints,
                ref trimLeadingWhitespace,
                ref previousEndedWithSpace,
                viewport,
                assetLoader,
                preservePreLineBreaks: false,
                assignRotations: true,
                rotationState))
        {
            return false;
        }

        ApplyExplicitPositionsToFlattenedRange(svgTextBase, codepoints, 0, codepoints.Count, viewport, assetLoader);
        return codepoints.Count > 0;
    }

    private static bool TryCollectFlattenedTextCodepoints(
        SvgTextBase svgTextBase,
        bool trimLeadingWhitespaceAtStart,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool applyRootPositions,
        bool preservePreLineBreaks,
        out List<FlattenedTextCodepoint> codepoints)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        codepoints = new List<FlattenedTextCodepoint>();
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        if (!TryCollectFlattenedTextCodepoints(GetContentNodeList(svgTextBase), svgTextBase, codepoints, ref trimLeadingWhitespace, ref previousEndedWithSpace, viewport, assetLoader, preservePreLineBreaks))
        {
            return false;
        }

        InjectCollapsedSiblingSpaces(svgTextBase, codepoints);
        if (applyRootPositions)
        {
            ApplyExplicitPositionsToFlattenedRange(svgTextBase, codepoints, 0, codepoints.Count, viewport, assetLoader);
        }

        return codepoints.Count > 0;
    }

    private static bool TryCollectFlattenedTextCodepoints(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase styleSource,
        List<FlattenedTextCodepoint> codepoints,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace,
        SKRect viewport,
        ISvgAssetLoader assetLoader,
        bool preservePreLineBreaks,
        bool assignRotations = false,
        RotationState? rotationState = null)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var contentNodeList = ToContentNodeList(contentNodes);
        for (var nodeIndex = 0; nodeIndex < contentNodeList.Count; nodeIndex++)
        {
            var node = contentNodeList[nodeIndex];
            switch (node)
            {
                case SvgAnchor svgAnchor:
                    if (!CanRenderTextSubtree(svgAnchor))
                    {
                        break;
                    }

                    if (!TryCollectFlattenedTextCodepoints(GetContentNodeList(svgAnchor), CreateAnchorTextStyleSource(svgAnchor), codepoints, ref trimLeadingWhitespace, ref previousEndedWithSpace, viewport, assetLoader, preservePreLineBreaks, assignRotations, rotationState))
                    {
                        return false;
                    }

                    break;

                case SvgTextSpan svgTextSpan:
                    {
                        if (!CanRenderTextSubtree(svgTextSpan))
                        {
                            break;
                        }

                        var childStart = codepoints.Count;
                        var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace;
                        var childPreviousEndedWithSpace = false;
                        var childRotationState = assignRotations ? ResolveRotationState(svgTextSpan, rotationState) : null;
                        if (!TryCollectFlattenedTextCodepoints(GetContentNodeList(svgTextSpan), svgTextSpan, codepoints, ref childTrimLeadingWhitespace, ref childPreviousEndedWithSpace, viewport, assetLoader, preservePreLineBreaks, assignRotations, childRotationState))
                        {
                            return false;
                        }

                        var childCount = codepoints.Count - childStart;
                        ApplyExplicitPositionsToFlattenedRange(svgTextSpan, codepoints, childStart, childCount, viewport, assetLoader);
                        if (assignRotations &&
                            rotationState is not null &&
                            HasRotateValues(svgTextSpan) &&
                            childCount > 0)
                        {
                            rotationState.Consume(childCount);
                        }

                        if (childCount > 0 || childPreviousEndedWithSpace)
                        {
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = childPreviousEndedWithSpace;
                        }

                        break;
                    }

                case SvgTextPath:
                case SvgTextRef:
                    return false;

                case not SvgTextBase:
                    var rawContent = node.Content;
                    if (string.IsNullOrEmpty(node.Content))
                    {
                        break;
                    }

                    string? text;
                    if (!string.IsNullOrWhiteSpace(rawContent) &&
                        HasRenderableTextBaseSibling(contentNodeList, nodeIndex, -1) &&
                        HasRenderableTextBaseSibling(contentNodeList, nodeIndex, 1) &&
                        CollapsesTextWhitespace(styleSource))
                    {
                        text = " ";
                    }
                    else if (!string.IsNullOrWhiteSpace(rawContent) &&
                        CollapsesTextWhitespace(styleSource) &&
                        HasRenderableTextContentBefore(contentNodeList, nodeIndex) &&
                        HasRenderableTextContentAfter(contentNodeList, nodeIndex))
                    {
                        text = " ";
                    }
                    else
                    {
                        text = PrepareText(
                            styleSource,
                            node.Content,
                            trimLeadingWhitespace: trimLeadingWhitespace,
                            trimTrailingWhitespace: IsTerminalContentNode(contentNodeList, nodeIndex),
                            preservePreLineBreaks: preservePreLineBreaks);
                    }

                    if (previousEndedWithSpace &&
                        CollapsesTextWhitespace(styleSource) &&
                        !string.IsNullOrEmpty(text) &&
                        text![0] == ' ')
                    {
                        text = text.TrimStart(' ');
                    }

                    if (string.IsNullOrEmpty(text))
                    {
                        break;
                    }

                    var charIndex = 0;
                    var rotationIndex = 0;
                    var rotations = assignRotations ? ConsumeRotations(rotationState, text!) : null;
                    while (TryReadNextCodepoint(text!, ref charIndex, out var codepoint))
                    {
                        var flattenedCodepoint = new FlattenedTextCodepoint(styleSource, codepoint);
                        if (rotations is not null && rotationIndex < rotations.Length)
                        {
                            flattenedCodepoint.Rotation = rotations[rotationIndex];
                        }

                        codepoints.Add(flattenedCodepoint);
                        rotationIndex++;
                    }

                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    break;
            }
        }

        return true;
    }

    private static void InjectCollapsedSiblingSpaces(SvgTextBase svgTextBase, List<FlattenedTextCodepoint> codepoints, bool assignRotations = false)
    {
        if (PreservesTextWhitespace(svgTextBase))
        {
            return;
        }

        var contentNodes = GetContentNodeList(svgTextBase);
        var insertionIndex = 0;
        for (var nodeIndex = 0; nodeIndex < contentNodes.Count; nodeIndex++)
        {
            switch (contentNodes[nodeIndex])
            {
                case SvgTextBase childTextBase:
                    insertionIndex += CountRenderedTextCodepoints(childTextBase, StartsPositionedTextChunk(childTextBase));
                    break;

                default:
                    {
                        var contentNode = contentNodes[nodeIndex];
                        if (contentNode is SvgTextBase)
                        {
                            break;
                        }

                        if (!string.IsNullOrEmpty(contentNode.Content) &&
                            string.IsNullOrWhiteSpace(contentNode.Content) &&
                            HasRenderableTextBaseSibling(contentNodes, nodeIndex, -1) &&
                            HasRenderableTextBaseSibling(contentNodes, nodeIndex, 1))
                        {
                            var flattenedSpace = new FlattenedTextCodepoint(svgTextBase, " ");
                            if (assignRotations)
                            {
                                flattenedSpace.Rotation = GetFlattenedRotationAt(svgTextBase, insertionIndex);
                            }

                            codepoints.Insert(insertionIndex++, flattenedSpace);
                            break;
                        }

                        var prepared = PrepareText(
                            svgTextBase,
                            contentNode.Content,
                            trimLeadingWhitespace: false,
                            trimTrailingWhitespace: IsTerminalContentNode(contentNodes, nodeIndex));
                        if (!string.IsNullOrEmpty(prepared))
                        {
                            insertionIndex += CountCodepoints(prepared!);
                        }

                        break;
                    }
            }
        }
    }

    private static float GetFlattenedRotationAt(SvgTextBase svgTextBase, int index)
    {
        var rotations = GetPositionedRotations(svgTextBase, index + 1);
        return GetRotationDegrees(rotations, index);
    }

    private static void ApplyExplicitPositionsToFlattenedRange(
        SvgTextBase svgTextBase,
        List<FlattenedTextCodepoint> codepoints,
        int startIndex,
        int count,
        SKRect viewport,
        ISvgAssetLoader assetLoader)
    {
        if (count <= 0)
        {
            return;
        }

        for (var i = 0; i < count && i < svgTextBase.X.Count; i++)
        {
            var index = startIndex + i;
            var codepoint = codepoints[index];
            codepoint.X = ResolveTextUnitValue(svgTextBase.X[i], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader);
            codepoints[index] = codepoint;
        }

        for (var i = 0; i < count && i < svgTextBase.Y.Count; i++)
        {
            var index = startIndex + i;
            var codepoint = codepoints[index];
            codepoint.Y = ResolveTextUnitValue(svgTextBase.Y[i], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader);
            codepoints[index] = codepoint;
        }

        for (var i = 0; i < count && i < svgTextBase.Dx.Count; i++)
        {
            var index = startIndex + i;
            var codepoint = codepoints[index];
            codepoint.Dx = ResolveTextUnitValue(svgTextBase.Dx[i], UnitRenderingType.HorizontalOffset, svgTextBase, viewport, assetLoader);
            codepoints[index] = codepoint;
        }

        for (var i = 0; i < count && i < svgTextBase.Dy.Count; i++)
        {
            var index = startIndex + i;
            var codepoint = codepoints[index];
            codepoint.Dy = ResolveTextUnitValue(svgTextBase.Dy[i], UnitRenderingType.VerticalOffset, svgTextBase, viewport, assetLoader);
            codepoints[index] = codepoint;
        }
    }

    private static int CountRenderedTextCodepoints(SvgTextBase svgTextBase, bool trimLeadingWhitespaceAtStart)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var trimLeadingWhitespace = trimLeadingWhitespaceAtStart;
        var previousEndedWithSpace = false;
        return CountRenderedTextCodepoints(GetContentNodeList(svgTextBase), svgTextBase, ref trimLeadingWhitespace, ref previousEndedWithSpace);
    }

    private static int CountRenderedTextCodepoints(
        IEnumerable<ISvgNode> contentNodes,
        SvgTextBase svgTextBase,
        ref bool trimLeadingWhitespace,
        ref bool previousEndedWithSpace)
    {
        using var processingScope = SvgProcessingLimits.Enter("text traversal");
        var count = 0;
        var contentNodeList = ToContentNodeList(contentNodes);
        for (var nodeIndex = 0; nodeIndex < contentNodeList.Count; nodeIndex++)
        {
            var node = contentNodeList[nodeIndex];
            switch (node)
            {
                case SvgAnchor svgAnchor:
                    if (!CanRenderTextSubtree(svgAnchor))
                    {
                        break;
                    }

                    count += CountRenderedTextCodepoints(GetContentNodeList(svgAnchor), CreateAnchorTextStyleSource(svgAnchor), ref trimLeadingWhitespace, ref previousEndedWithSpace);
                    break;

                case SvgTextSpan svgTextSpan:
                    {
                        if (!CanRenderTextSubtree(svgTextSpan))
                        {
                            break;
                        }

                        var childTrimLeadingWhitespace = trimLeadingWhitespace || previousEndedWithSpace;
                        var childPreviousEndedWithSpace = false;
                        count += CountRenderedTextCodepoints(GetContentNodeList(svgTextSpan), svgTextSpan, ref childTrimLeadingWhitespace, ref childPreviousEndedWithSpace);
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = childPreviousEndedWithSpace;
                        break;
                    }

                case SvgTextRef svgTextRef when TryResolveTextReferenceContent(svgTextRef, out var rawReferencedText):
                    {
                        if (!CanRenderTextSubtree(svgTextRef))
                        {
                            break;
                        }

                        if (ShouldSuppressInlineTextReferenceContent(contentNodeList, nodeIndex))
                        {
                            break;
                        }

                        var prepared = PrepareResolvedContent(svgTextRef, rawReferencedText!, trimLeadingWhitespace, previousEndedWithSpace);
                        if (!string.IsNullOrEmpty(prepared))
                        {
                            count += CountCodepoints(prepared!);
                            trimLeadingWhitespace = false;
                            previousEndedWithSpace = prepared!.EndsWith(" ", StringComparison.Ordinal);
                        }

                        break;
                    }

                case SvgTextPath:
                    trimLeadingWhitespace = false;
                    previousEndedWithSpace = false;
                    break;

                case not SvgTextBase:
                    if (string.IsNullOrEmpty(node.Content))
                    {
                        break;
                    }

                    var text = PrepareText(
                        svgTextBase,
                        node.Content,
                        trimLeadingWhitespace: trimLeadingWhitespace,
                        trimTrailingWhitespace: IsTerminalContentNode(contentNodeList, nodeIndex));
                    if (previousEndedWithSpace &&
                        CollapsesTextWhitespace(svgTextBase) &&
                        !string.IsNullOrEmpty(text) &&
                        text![0] == ' ')
                    {
                        text = text.TrimStart(' ');
                    }

                    if (!string.IsNullOrEmpty(text))
                    {
                        count += CountCodepoints(text!);
                        trimLeadingWhitespace = false;
                        previousEndedWithSpace = text!.EndsWith(" ", StringComparison.Ordinal);
                    }

                    break;
            }
        }

        return count;
    }

    private static bool EndsWithCollapsedSpace(SvgElement element)
    {
        if (element is not SvgTextBase textBase)
        {
            return false;
        }

        var contentNodes = GetContentNodeList(element);
        for (var i = contentNodes.Count - 1; i >= 0; i--)
        {
            switch (contentNodes[i])
            {
                case SvgAnchor svgAnchor when CanRenderTextSubtree(svgAnchor) && EndsWithCollapsedSpace(svgAnchor):
                    return true;

                case SvgTextBase childTextBase when CanRenderTextSubtree(childTextBase) && EndsWithCollapsedSpace(childTextBase):
                    return true;

                case not SvgTextBase:
                    if (string.IsNullOrEmpty(contentNodes[i].Content))
                    {
                        continue;
                    }

                    var text = PrepareText(
                        textBase,
                        contentNodes[i].Content,
                        trimLeadingWhitespace: false,
                        trimTrailingWhitespace: IsTerminalContentNode(contentNodes, i));
                    if (string.IsNullOrEmpty(text))
                    {
                        continue;
                    }

                    return text!.EndsWith(" ", StringComparison.Ordinal);
            }
        }

        return false;
    }

    /// <summary>
    /// Whether nothing renderable follows the content node in the whole text element. A node that ends its own tspan or
    /// anchor is terminal only when every enclosing tspan, anchor or textPath also ends its parent: trailing white space
    /// in <c>a &lt;tspan&gt; b &lt;/tspan&gt;c</c> separates b from c, as in Chrome.
    /// </summary>
    private static bool IsTerminalContentNode(IReadOnlyList<ISvgNode> contentNodes, int index)
    {
        if (!IsLastContentNode(contentNodes, index))
        {
            return false;
        }

        if (!s_contentNodeListOwners.TryGetValue(contentNodes, out var current))
        {
            return true;
        }

        while (current is not SvgText &&
               current.Parent is { } parent &&
               parent is SvgTextBase or SvgAnchor)
        {
            var siblings = GetContentNodeList(parent);
            var position = -1;
            for (var i = 0; i < siblings.Count; i++)
            {
                if (ReferenceEquals(siblings[i], current))
                {
                    position = i;
                    break;
                }
            }

            if (position < 0)
            {
                return true;
            }

            if (!IsLastContentNode(siblings, position))
            {
                return false;
            }

            current = parent;
        }

        return true;
    }

    private static bool IsLastContentNode(IReadOnlyList<ISvgNode> contentNodes, int index)
    {
        for (var i = index + 1; i < contentNodes.Count; i++)
        {
            if (contentNodes[i] is SvgTextBase textBase)
            {
                return false;
            }

            // White space alone after the node collapses into the trailing white space that is trimmed.
            if (!string.IsNullOrWhiteSpace(contentNodes[i].Content))
            {
                return false;
            }
        }

        return true;
    }
}
