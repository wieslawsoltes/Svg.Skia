#nullable enable

using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Text;
using Svg.Model;

namespace Svg.Skia;

internal enum SvgTextDirection
{
    LeftToRight = 1,
    RightToLeft = -1
}

internal enum SvgUnicodeBidiMode
{
    Normal,
    Embed,
    Isolate,
    BidiOverride,
    IsolateOverride,
    PlainText
}

internal readonly record struct SvgTextBidiRun(
    int StartCharIndex,
    int Length,
    SvgTextDirection Direction,
    int Level);

internal readonly record struct SvgTextBidiSpan(
    int StartCharIndex,
    int Length,
    SvgTextDirection Direction,
    SvgUnicodeBidiMode Mode)
{
    public int EndCharIndex => StartCharIndex + Length;
}

internal static partial class SvgTextBidiResolver
{
    private const int MaxExplicitDepth = 125;

    private enum BidiClass
    {
        L,
        R,
        AL,
        EN,
        AN,
        ES,
        ET,
        CS,
        NSM,
        BN,
        B,
        S,
        WS,
        ON,
        LRE,
        RLE,
        LRO,
        RLO,
        PDF,
        LRI,
        RLI,
        FSI,
        PDI
    }

    private sealed class BidiCodepoint
    {
        public BidiCodepoint(string text, int scalar, int charIndex, BidiClass bidiClass, int charLength = -1)
        {
            Text = text;
            Scalar = scalar;
            CharIndex = charIndex;
            CharLength = charLength >= 0 ? charLength : text.Length;
            BidiClass = bidiClass;
            ResolvedClass = bidiClass;
        }

        public string Text { get; }

        public int Scalar { get; }

        public int CharIndex { get; }

        public int CharLength { get; }

        public BidiClass BidiClass { get; }

        public BidiClass ResolvedClass { get; set; }

        public int Level { get; set; }

        public int IsolateDepth { get; set; }

        public bool ForcedOverride { get; set; }

        public bool IsBoundaryNeutral => ResolvedClass is BidiClass.B or BidiClass.S or BidiClass.WS or BidiClass.ON or BidiClass.BN;

        public BidiCodepoint Clone() => new(Text, Scalar, CharIndex, BidiClass, CharLength)
        {
            ResolvedClass = ResolvedClass,
            Level = Level,
            IsolateDepth = IsolateDepth,
            ForcedOverride = ForcedOverride
        };
    }

    private readonly record struct EmbeddingState(int Level, BidiClass? OverrideClass, bool Isolate, int IsolateDepth);

    private readonly record struct BracketPair(int OpenIndex, int CloseIndex);

    public static bool IsRightToLeft(SvgTextBase svgTextBase)
    {
        return ResolveDirection(svgTextBase) == SvgTextDirection.RightToLeft;
    }

    public static SvgTextDirection ResolveDirection(SvgTextBase svgTextBase)
    {
        if (HasDeclaredTextProperty(svgTextBase, "direction"))
        {
            var value = ResolveComputedTextProperty(svgTextBase, "direction", "ltr");
            return value.Equals("rtl", StringComparison.OrdinalIgnoreCase)
                ? SvgTextDirection.RightToLeft
                : SvgTextDirection.LeftToRight;
        }

        return HasRightToLeftWritingMode(svgTextBase)
            ? SvgTextDirection.RightToLeft
            : SvgTextDirection.LeftToRight;
    }

    public static SvgUnicodeBidiMode ResolveUnicodeBidi(SvgTextBase svgTextBase)
    {
        if (!HasDeclaredTextProperty(svgTextBase, "unicode-bidi"))
        {
            return SvgUnicodeBidiMode.Normal;
        }

        var value = ResolveComputedTextProperty(svgTextBase, "unicode-bidi", "normal");
        return ParseUnicodeBidiMode(value);
    }

    public static bool NeedsVisualOrdering(SvgTextBase svgTextBase, string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        var mode = ResolveUnicodeBidi(svgTextBase);
        return mode is SvgUnicodeBidiMode.BidiOverride or SvgUnicodeBidiMode.IsolateOverride or SvgUnicodeBidiMode.PlainText ||
               ContainsMixedStrongDirections(text) ||
               ContainsExplicitBidiControlCodepoint(text);
    }

    public static string ApplyBrowserCompatibleControls(SvgTextBase svgTextBase, string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return text;
        }

        var direction = ResolveDirection(svgTextBase);
        var mode = ResolveUnicodeBidi(svgTextBase);
        if (TryGetVisualText(text, direction, mode, out var visualText))
        {
            return visualText;
        }

        return mode switch
        {
            SvgUnicodeBidiMode.BidiOverride when direction == SvgTextDirection.RightToLeft => "\u202E" + text + "\u202C",
            SvgUnicodeBidiMode.BidiOverride => "\u202D" + text + "\u202C",
            SvgUnicodeBidiMode.IsolateOverride when direction == SvgTextDirection.RightToLeft => "\u2067\u202E" + text + "\u202C\u2069",
            SvgUnicodeBidiMode.IsolateOverride => "\u2066\u202D" + text + "\u202C\u2069",
            SvgUnicodeBidiMode.Embed when direction == SvgTextDirection.RightToLeft => "\u202B" + text + "\u202C",
            SvgUnicodeBidiMode.Embed => "\u202A" + text + "\u202C",
            SvgUnicodeBidiMode.Isolate when direction == SvgTextDirection.RightToLeft => "\u2067" + text + "\u2069",
            SvgUnicodeBidiMode.Isolate => "\u2066" + text + "\u2069",
            _ when direction == SvgTextDirection.RightToLeft => "\u202B" + text + "\u202C",
            _ => text
        };
    }

    public static bool TryGetVisualText(
        string text,
        SvgTextDirection baseDirection,
        SvgUnicodeBidiMode mode,
        out string visualText)
    {
        visualText = text;
        if (string.IsNullOrEmpty(text))
        {
            return false;
        }

        if (mode is SvgUnicodeBidiMode.BidiOverride or SvgUnicodeBidiMode.IsolateOverride)
        {
            if (baseDirection == SvgTextDirection.RightToLeft)
            {
                visualText = ReverseByCodepoint(text);
                return !visualText.Equals(text, StringComparison.Ordinal);
            }

            return false;
        }

        if (!ContainsMixedStrongDirections(text) && !ContainsExplicitBidiControlCodepoint(text))
        {
            return false;
        }

        var visualRuns = CreateVisualRuns(text, baseDirection, mode);
        if (visualRuns.Count <= 1)
        {
            return false;
        }

        visualText = string.Concat(visualRuns.Select(run => text.Substring(run.StartCharIndex, run.Length)));
        return !visualText.Equals(text, StringComparison.Ordinal);
    }

    public static List<SvgTextBidiRun> CreateVisualRuns(
        string text,
        SvgTextDirection baseDirection,
        SvgUnicodeBidiMode mode)
    {
        var codepoints = CreateCodepoints(text);
        return CreateVisualRuns(codepoints, baseDirection, mode);
    }

    public static List<SvgTextBidiRun> CreateVisualRuns(
        string text,
        SvgTextDirection baseDirection,
        SvgUnicodeBidiMode mode,
        IReadOnlyList<SvgTextBidiSpan> spans)
    {
        if (spans.Count == 0)
        {
            return CreateVisualRuns(text, baseDirection, mode);
        }

        var codepoints = CreateCodepoints(text, baseDirection, mode, spans);
        return CreateVisualRuns(codepoints, baseDirection, mode);
    }

    public static List<SvgTextBidiRun> CreateLineVisualRuns(
        IReadOnlyList<SvgTextBidiRun> paragraphRuns,
        int lineStartCharIndex,
        int lineLength,
        SvgTextDirection baseDirection)
    {
        if (paragraphRuns.Count == 0 || lineLength <= 0)
        {
            return new List<SvgTextBidiRun>();
        }

        var lineEndCharIndex = lineStartCharIndex + lineLength;
        var lineRuns = new List<SvgTextBidiRun>();
        for (var i = 0; i < paragraphRuns.Count; i++)
        {
            var run = paragraphRuns[i];
            var runEndCharIndex = run.StartCharIndex + run.Length;
            var start = Math.Max(lineStartCharIndex, run.StartCharIndex);
            var end = Math.Min(lineEndCharIndex, runEndCharIndex);
            if (end <= start)
            {
                continue;
            }

            lineRuns.Add(new SvgTextBidiRun(start, end - start, run.Direction, run.Level));
        }

        return lineRuns.Count <= 1
            ? lineRuns
            : ReorderRunsVisually(lineRuns, baseDirection);
    }

    private static List<SvgTextBidiRun> CreateVisualRuns(
        List<BidiCodepoint> codepoints,
        SvgTextDirection baseDirection,
        SvgUnicodeBidiMode mode)
    {
        if (codepoints.Count == 0)
        {
            return new List<SvgTextBidiRun>();
        }

        if (mode == SvgUnicodeBidiMode.PlainText && HasParagraphSeparators(codepoints))
        {
            return CreatePlainTextVisualRuns(codepoints, baseDirection);
        }

        var paragraphDirection = mode == SvgUnicodeBidiMode.PlainText
            ? ResolvePlainTextDirection(codepoints, baseDirection)
            : baseDirection;
        return CreateParagraphVisualRuns(codepoints, paragraphDirection, mode);
    }

    public static bool ContainsMixedStrongDirections(string text)
    {
        if (IsAsciiText(text))
        {
            return false;
        }

        var hasLeftToRight = false;
        var hasRightToLeft = false;
        foreach (var codepoint in CreateCodepoints(text))
        {
            var direction = GetStrongDirection(codepoint.BidiClass);
            if (direction == SvgTextDirection.LeftToRight)
            {
                hasLeftToRight = true;
            }
            else if (direction == SvgTextDirection.RightToLeft)
            {
                hasRightToLeft = true;
            }

            if (hasLeftToRight && hasRightToLeft)
            {
                return true;
            }
        }

        return false;
    }

    public static bool ContainsRightToLeftStrongDirection(string text)
    {
        if (IsAsciiText(text))
        {
            return false;
        }

        foreach (var codepoint in CreateCodepoints(text))
        {
            if (GetStrongDirection(codepoint.BidiClass) == SvgTextDirection.RightToLeft)
            {
                return true;
            }
        }

        return false;
    }

    public static bool ContainsExplicitBidiControlCodepoint(string text)
    {
        if (IsAsciiText(text))
        {
            return false;
        }

        foreach (var codepoint in CreateCodepoints(text))
        {
            if (IsExplicitBidiClass(codepoint.BidiClass))
            {
                return true;
            }
        }

        return false;
    }

    private static bool IsAsciiText(string text)
    {
        if (string.IsNullOrEmpty(text))
        {
            return true;
        }

        for (var i = 0; i < text.Length; i++)
        {
            if (text[i] > 0x7F)
            {
                return false;
            }
        }

        return true;
    }

    public static bool IsExplicitBidiControlCodepoint(string codepoint)
    {
        return !string.IsNullOrEmpty(codepoint) &&
               IsExplicitBidiClass(GetBidiClass(char.ConvertToUtf32(codepoint, 0)));
    }

    public static int GetStrongDirection(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return 0;
        }

        return GetStrongDirection(GetBidiClass(char.ConvertToUtf32(codepoint, 0))) switch
        {
            SvgTextDirection.LeftToRight => 1,
            SvgTextDirection.RightToLeft => -1,
            _ => 0
        };
    }

    private static string ResolveComputedTextProperty(SvgTextBase svgTextBase, string propertyName, string fallback)
    {
        return svgTextBase.ComputedStyle.TryGetPropertyValue(propertyName, out var value) &&
               !string.IsNullOrWhiteSpace(value)
            ? value
            : fallback;
    }

    private static SvgUnicodeBidiMode ParseUnicodeBidiMode(string value)
    {
        var normalized = value.AsSpan().Trim();
        if (normalized.Equals("embed".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return SvgUnicodeBidiMode.Embed;
        }

        if (normalized.Equals("isolate".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return SvgUnicodeBidiMode.Isolate;
        }

        if (normalized.Equals("bidi-override".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return SvgUnicodeBidiMode.BidiOverride;
        }

        if (normalized.Equals("isolate-override".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return SvgUnicodeBidiMode.IsolateOverride;
        }

        return normalized.Equals("plaintext".AsSpan(), StringComparison.OrdinalIgnoreCase)
            ? SvgUnicodeBidiMode.PlainText
            : SvgUnicodeBidiMode.Normal;
    }

    private static bool HasDeclaredTextProperty(SvgTextBase svgTextBase, string propertyName)
    {
        for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
        {
            if (current.TryGetOwnCascadedStyleValue(propertyName, out var value) &&
                !string.IsNullOrWhiteSpace(value))
            {
                return true;
            }
        }

        return false;
    }

    private static bool HasRightToLeftWritingMode(SvgTextBase svgTextBase)
    {
        for (SvgElement? current = svgTextBase; current is not null; current = current.Parent)
        {
            if (current is SvgTextSpan &&
                current.TryGetAttribute("writing-mode", out _))
            {
                continue;
            }

            if (current.TryGetOwnCascadedStyleValue("writing-mode", out var writingMode) &&
                !string.IsNullOrWhiteSpace(writingMode))
            {
                var normalized = writingMode.AsSpan().Trim();
                return normalized.Equals("rl".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
                       normalized.Equals("rl-tb".AsSpan(), StringComparison.OrdinalIgnoreCase);
            }
        }

        return false;
    }

    private static List<BidiCodepoint> CreateCodepoints(string text)
    {
        var codepoints = new List<BidiCodepoint>();
        var charIndex = 0;
        while (charIndex < text.Length)
        {
            var start = charIndex;
            var scalar = char.ConvertToUtf32(text, charIndex);
            charIndex += scalar > 0xFFFF ? 2 : 1;
            codepoints.Add(new BidiCodepoint(char.ConvertFromUtf32(scalar), scalar, start, GetBidiClass(scalar)));
        }

        return codepoints;
    }

    private static List<BidiCodepoint> CreateCodepoints(
        string text,
        SvgTextDirection baseDirection,
        SvgUnicodeBidiMode paragraphMode,
        IReadOnlyList<SvgTextBidiSpan> spans)
    {
        var codepoints = new List<BidiCodepoint>();
        var orderedSpans = spans
            .Where(static span => span.Length > 0)
            .OrderBy(static span => span.StartCharIndex)
            .ToArray();
        var charIndex = 0;
        for (var i = 0; i < orderedSpans.Length; i++)
        {
            var span = orderedSpans[i];
            var spanStart = Clamp(span.StartCharIndex, 0, text.Length);
            var spanEnd = Clamp(span.EndCharIndex, spanStart, text.Length);
            if (spanEnd <= charIndex)
            {
                continue;
            }

            if (spanStart > charIndex)
            {
                AddSourceCodepoints(text, charIndex, spanStart, codepoints);
            }

            var wrapped = TryGetSpanBoundaryControls(span, baseDirection, paragraphMode, out var openControls, out var closeControls);
            if (wrapped)
            {
                AddSyntheticControls(openControls, spanStart, codepoints);
            }

            AddSourceCodepoints(text, spanStart, spanEnd, codepoints);

            if (wrapped)
            {
                AddSyntheticControls(closeControls, spanEnd, codepoints);
            }

            charIndex = spanEnd;
        }

        if (charIndex < text.Length)
        {
            AddSourceCodepoints(text, charIndex, text.Length, codepoints);
        }

        return codepoints;
    }

    private static void AddSourceCodepoints(string text, int startCharIndex, int endCharIndex, List<BidiCodepoint> codepoints)
    {
        var charIndex = startCharIndex;
        while (charIndex < endCharIndex)
        {
            var scalar = char.ConvertToUtf32(text, charIndex);
            var codepointText = char.ConvertFromUtf32(scalar);
            codepoints.Add(new BidiCodepoint(codepointText, scalar, charIndex, GetBidiClass(scalar)));
            charIndex += scalar > 0xFFFF ? 2 : 1;
        }
    }

    private static void AddSyntheticControls(string controls, int sourceCharIndex, List<BidiCodepoint> codepoints)
    {
        for (var i = 0; i < controls.Length;)
        {
            var scalar = char.ConvertToUtf32(controls, i);
            var codepointText = char.ConvertFromUtf32(scalar);
            codepoints.Add(new BidiCodepoint(codepointText, scalar, sourceCharIndex, GetBidiClass(scalar), charLength: 0));
            i += scalar > 0xFFFF ? 2 : 1;
        }
    }
}
