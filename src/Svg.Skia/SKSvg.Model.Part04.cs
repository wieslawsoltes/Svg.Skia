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

    private sealed class SvgJavaScriptTextContentHostAdapter : ISKSvgJavaScriptTextContentHost, ISKSvgJavaScriptTextSelectionHost
    {
        private readonly SKSvg _owner;
        private readonly Dictionary<SvgTextBase, SvgSceneTextCompiler.SvgTextContentMetrics> _metricsByElement = new();
        private int _mutationVersion = -1;

        public SvgJavaScriptTextContentHostAdapter(SKSvg owner)
        {
            _owner = owner;
        }

        public double GetComputedTextLength(SvgTextBase textContentElement)
        {
            return GetMetrics(textContentElement).ComputedTextLength;
        }

        public int GetNumberOfChars(SvgTextBase textContentElement)
        {
            return GetMetrics(textContentElement).NumberOfChars;
        }

        public double GetSubStringLength(SvgTextBase textContentElement, int charnum, int nchars)
        {
            return GetMetrics(textContentElement).GetSubStringLength(charnum, nchars);
        }

        public SKPoint GetStartPositionOfChar(SvgTextBase textContentElement, int charnum)
        {
            return GetMetrics(textContentElement).GetStartPositionOfChar(charnum);
        }

        public SKPoint GetEndPositionOfChar(SvgTextBase textContentElement, int charnum)
        {
            return GetMetrics(textContentElement).GetEndPositionOfChar(charnum);
        }

        public SKRect GetExtentOfChar(SvgTextBase textContentElement, int charnum)
        {
            return GetMetrics(textContentElement).GetExtentOfChar(charnum);
        }

        public double GetRotationOfChar(SvgTextBase textContentElement, int charnum)
        {
            return GetMetrics(textContentElement).GetRotationOfChar(charnum);
        }

        public int GetCharNumAtPosition(SvgTextBase textContentElement, SKPoint point)
        {
            return GetMetrics(textContentElement).GetCharNumAtPosition(point);
        }

        public void SelectSubString(SvgTextBase textContentElement, int charnum, int nchars)
        {
            var metrics = GetMetrics(textContentElement);
            _ = metrics.GetSubStringLength(charnum, nchars);
            _owner.SetTextSelection(textContentElement, charnum, nchars, metrics);
        }

        public bool TryBeginTextSelection(SvgTextBase textContentElement, int anchorCharnum)
        {
            return _owner.TryBeginTextSelection(textContentElement, anchorCharnum);
        }

        public bool TryExtendTextSelection(SvgTextBase textContentElement, int focusCharnum)
        {
            return _owner.TryExtendTextSelection(textContentElement, focusCharnum);
        }

        public bool TrySelectTextRange(SvgTextBase textContentElement, int anchorCharnum, int focusCharnum)
        {
            return _owner.TrySelectTextRange(textContentElement, anchorCharnum, focusCharnum);
        }

        public void ClearTextSelection()
        {
            _owner.ClearTextSelection();
        }

        public bool TryGetTextSelection(SvgTextBase? textContentElement, out SvgTextSelectionRange selection)
        {
            return textContentElement is null
                ? _owner.TryGetTextSelection(out selection)
                : _owner.TryGetTextSelection(textContentElement, out selection);
        }

        private SvgSceneTextCompiler.SvgTextContentMetrics GetMetrics(SvgTextBase textContentElement)
        {
            var mutationVersion = _owner._javaScriptRuntime?.MutationVersion ?? 0;
            if (_mutationVersion != mutationVersion)
            {
                _metricsByElement.Clear();
                _mutationVersion = mutationVersion;
            }

            if (_metricsByElement.TryGetValue(textContentElement, out var metrics))
            {
                return metrics;
            }

            if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, _owner.GetStandaloneViewport(), _owner.AssetLoader, out metrics))
            {
                metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
            }

            _metricsByElement[textContentElement] = metrics;
            return metrics;
        }

    }

    private void SetTextSelection(
        SvgTextBase textContentElement,
        int charnum,
        int nchars,
        SvgSceneTextCompiler.SvgTextContentMetrics metrics)
    {
        SetTextSelection(
            textContentElement,
            charnum,
            nchars,
            anchorCharnum: charnum,
            focusCharnum: nchars <= 0 ? charnum : GetBoundedFocusCharnum(charnum, nchars, metrics.NumberOfChars),
            direction: SvgTextSelectionDirection.Forward,
            metrics);
    }

    private void SetTextSelection(
        SvgTextBase textContentElement,
        int charnum,
        int nchars,
        int anchorCharnum,
        int focusCharnum,
        SvgTextSelectionDirection direction,
        SvgSceneTextCompiler.SvgTextContentMetrics metrics)
    {
        var shouldRefresh = false;
        var extents = nchars > 0 ? metrics.GetSelectionExtents(charnum, nchars) : Array.Empty<SKRect>();
        lock (Sync)
        {
            _textSelections.Clear();
            if (nchars > 0 || direction == SvgTextSelectionDirection.None)
            {
                _textSelections.Add(SvgTextSelectionRange.Create(
                    textContentElement,
                    charnum,
                    nchars,
                    anchorCharnum,
                    focusCharnum,
                    direction,
                    metrics,
                    extents));
            }

            shouldRefresh = !_suspendTextSelectionRefresh && Model is not null;
        }

        if (shouldRefresh)
        {
            RefreshTextSelectionRendering();
        }
    }

    public bool TryGetTextSelection(out SvgTextSelectionRange selection)
    {
        lock (Sync)
        {
            if (_textSelections.Count == 0)
            {
                selection = default;
                return false;
            }

            selection = _textSelections[0];
            return true;
        }
    }

    public bool TryGetTextSelection(SvgTextBase textContentElement, out SvgTextSelectionRange selection)
    {
        if (textContentElement is null)
        {
            selection = default;
            return false;
        }

        lock (Sync)
        {
            for (var i = 0; i < _textSelections.Count; i++)
            {
                if (IsTextSelectionForElement(_textSelections[i], textContentElement))
                {
                    selection = _textSelections[i];
                    return true;
                }
            }
        }

        selection = default;
        return false;
    }

    /// <summary>
    /// Selects a logical character range in a text content element and refreshes retained static selection rendering.
    /// </summary>
    /// <param name="textContentElement">The text content element to select from.</param>
    /// <param name="charnum">The zero-based character index where the range starts.</param>
    /// <param name="nchars">The requested number of characters in the range. Zero clears the active selection.</param>
    public void SelectTextSubString(SvgTextBase textContentElement, int charnum, int nchars)
    {
        if (textContentElement is null)
        {
            throw new ArgumentNullException(nameof(textContentElement));
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        _ = metrics.GetSubStringLength(charnum, nchars);
        SetTextSelection(textContentElement, charnum, nchars, metrics);
    }

    public bool TrySelectTextSubString(SvgTextBase textContentElement, int charnum, int nchars)
    {
        if (textContentElement is null)
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        try
        {
            _ = metrics.GetSubStringLength(charnum, nchars);
            SetTextSelection(textContentElement, charnum, nchars, metrics);
            return true;
        }
        catch (ArgumentOutOfRangeException)
        {
            return false;
        }
    }

    public bool TryBeginTextSelection(SvgTextBase textContentElement, int anchorCharnum)
    {
        if (textContentElement is null)
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        if (!metrics.TryGetCaretMetadata(anchorCharnum, out _, out _))
        {
            return false;
        }

        SetTextSelection(
            textContentElement,
            anchorCharnum,
            nchars: 0,
            anchorCharnum,
            focusCharnum: anchorCharnum,
            direction: SvgTextSelectionDirection.None,
            metrics);
        return true;
    }

    public bool TryBeginTextSelection(SvgTextBase textContentElement, SKPoint anchorPoint)
    {
        if (textContentElement is null)
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        var anchorCharnum = metrics.GetCharNumAtPosition(anchorPoint);
        return anchorCharnum >= 0 && TryBeginTextSelection(textContentElement, anchorCharnum);
    }

    public bool TryExtendTextSelection(SvgTextBase textContentElement, int focusCharnum)
    {
        if (textContentElement is null)
        {
            return false;
        }

        SvgTextSelectionRange currentSelection;
        lock (Sync)
        {
            if (_textSelections.Count == 0 ||
                !IsTextSelectionForElement(_textSelections[0], textContentElement))
            {
                return false;
            }

            currentSelection = _textSelections[0];
        }

        if (focusCharnum == currentSelection.AnchorCharnum)
        {
            return TryBeginTextSelection(textContentElement, currentSelection.AnchorCharnum);
        }

        return TrySelectTextRange(textContentElement, currentSelection.AnchorCharnum, focusCharnum);
    }

    public bool TryExtendTextSelection(SvgTextBase textContentElement, SKPoint focusPoint)
    {
        if (textContentElement is null)
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        var focusCharnum = metrics.GetCharNumAtPosition(focusPoint);
        return focusCharnum >= 0 && TryExtendTextSelection(textContentElement, focusCharnum);
    }

    public bool TrySelectTextRange(SvgTextBase textContentElement, int anchorCharnum, int focusCharnum)
    {
        if (textContentElement is null)
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        if (!TryCreateTextRangeSelection(
            textContentElement,
            anchorCharnum,
            focusCharnum,
            metrics,
            out var charnum,
            out var nchars,
            out var direction))
        {
            return false;
        }

        SetTextSelection(
            textContentElement,
            charnum,
            nchars,
            anchorCharnum,
            focusCharnum,
            direction,
            metrics);
        return true;
    }

    public bool TrySelectTextRange(SvgTextBase textContentElement, SKPoint anchorPoint, SKPoint focusPoint)
    {
        if (textContentElement is null)
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        var anchorCharnum = metrics.GetCharNumAtPosition(anchorPoint);
        var focusCharnum = metrics.GetCharNumAtPosition(focusPoint);
        if (anchorCharnum < 0 || focusCharnum < 0)
        {
            return false;
        }

        return TrySelectTextRange(textContentElement, anchorCharnum, focusCharnum);
    }

    public void ClearTextSelection()
    {
        var hadSelection = false;
        lock (Sync)
        {
            hadSelection = _textSelections.Count > 0;
            ClearTextSelectionCore();
        }

        if (hadSelection && TryEnsureRetainedSceneGraph(out var sceneDocument) && sceneDocument is not null)
        {
            _ = RenderRetainedSceneDocument(sceneDocument);
        }
    }

    private void ClearTextSelectionCore()
    {
        _textSelections.Clear();
    }

    private void RefreshTextSelectionMetrics()
    {
        SvgTextSelectionRange[] selections;
        lock (Sync)
        {
            if (_textSelections.Count == 0)
            {
                return;
            }

            selections = _textSelections.ToArray();
        }

        var refreshedSelections = new List<SvgTextSelectionRange>(selections.Length);
        for (var i = 0; i < selections.Length; i++)
        {
            var selection = selections[i];
            if (!TryRefreshTextSelectionMetrics(selection, out var refreshedSelection))
            {
                continue;
            }

            refreshedSelections.Add(refreshedSelection);
        }

        lock (Sync)
        {
            _textSelections.Clear();
            _textSelections.AddRange(refreshedSelections);
        }
    }

    private bool TryRefreshTextSelectionMetrics(SvgTextSelectionRange selection, out SvgTextSelectionRange refreshedSelection)
    {
        refreshedSelection = default;
        if (!TryResolveTextSelectionElement(selection, out var textContentElement))
        {
            return false;
        }

        if (!SvgSceneTextCompiler.TryCreateTextContentMetrics(textContentElement, GetStandaloneViewport(), AssetLoader, out var metrics))
        {
            metrics = SvgSceneTextCompiler.SvgTextContentMetrics.Empty;
        }

        try
        {
            if (selection.NChars > 0)
            {
                _ = metrics.GetSubStringLength(selection.Charnum, selection.NChars);
            }
            else if (!metrics.TryGetCaretMetadata(selection.Charnum, out _, out _))
            {
                return false;
            }

            refreshedSelection = SvgTextSelectionRange.Create(
                textContentElement,
                selection.Charnum,
                selection.NChars,
                selection.AnchorCharnum,
                selection.FocusCharnum,
                selection.Direction,
                metrics,
                metrics.GetSelectionExtents(selection.Charnum, selection.NChars));
            return true;
        }
        catch (ArgumentOutOfRangeException)
        {
            return false;
        }
    }

    private bool TryResolveTextSelectionElement(SvgTextSelectionRange selection, out SvgTextBase textContentElement)
    {
        if (selection.TextContentElement is { } existing)
        {
            textContentElement = existing;
            return true;
        }

        if (!string.IsNullOrWhiteSpace(selection.ElementId) &&
            SourceDocument?.GetElementById(selection.ElementId!) is SvgTextBase textElement)
        {
            textContentElement = textElement;
            return true;
        }

        textContentElement = default!;
        return false;
    }

    private static bool IsTextSelectionForElement(SvgTextSelectionRange selection, SvgTextBase textContentElement)
    {
        if (selection.TextContentElement is { } existing)
        {
            return ReferenceEquals(existing, textContentElement);
        }

        if (!string.IsNullOrWhiteSpace(selection.ElementAddress) &&
            string.Equals(selection.ElementAddress, SvgSceneCompiler.TryGetElementAddressKey(textContentElement), StringComparison.Ordinal))
        {
            return true;
        }

        return !string.IsNullOrWhiteSpace(selection.ElementId) &&
               string.Equals(selection.ElementId, textContentElement.ID, StringComparison.Ordinal);
    }

    private static bool TryCreateTextRangeSelection(
        SvgTextBase textContentElement,
        int anchorCharnum,
        int focusCharnum,
        SvgSceneTextCompiler.SvgTextContentMetrics metrics,
        out int charnum,
        out int nchars,
        out SvgTextSelectionDirection direction)
    {
        charnum = 0;
        nchars = 0;
        direction = SvgTextSelectionDirection.None;

        if (anchorCharnum < 0 ||
            focusCharnum < 0 ||
            anchorCharnum >= metrics.NumberOfChars ||
            focusCharnum >= metrics.NumberOfChars)
        {
            return false;
        }

        direction = ResolveTextSelectionDirection(textContentElement, metrics, anchorCharnum, focusCharnum);
        charnum = Math.Min(anchorCharnum, focusCharnum);
        var endCharnum = Math.Max(anchorCharnum, focusCharnum) + 1;
        nchars = endCharnum - charnum;
        return true;
    }

    private static SvgTextSelectionDirection ResolveTextSelectionDirection(
        SvgTextBase textContentElement,
        SvgSceneTextCompiler.SvgTextContentMetrics metrics,
        int anchorCharnum,
        int focusCharnum)
    {
        if (anchorCharnum == focusCharnum)
        {
            return SvgTextSelectionDirection.None;
        }

        if (TryCompareTextSelectionVisualOrder(textContentElement, metrics, anchorCharnum, focusCharnum, out var comparison) &&
            comparison != 0)
        {
            return comparison < 0 ? SvgTextSelectionDirection.Forward : SvgTextSelectionDirection.Backward;
        }

        return anchorCharnum < focusCharnum ? SvgTextSelectionDirection.Forward : SvgTextSelectionDirection.Backward;
    }
}
