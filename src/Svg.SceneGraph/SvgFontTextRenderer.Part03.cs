using System;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text.RegularExpressions;
using ShimSkiaSharp;
using ShimSkiaSharp.Editing;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia
{
    internal static partial class SvgFontTextRenderer
    {

        private abstract record SvgResolvedItem(string Text);
        private sealed record SvgResolvedGlyphItem(SvgGlyphDefinition Definition, string Text, string BaselineText) : SvgResolvedItem(Text);
        private sealed record SvgFallbackTextItem(string Text) : SvgResolvedItem(Text);
        private sealed record SvgResolvedGlyph(SvgGlyphDefinition Definition, string Text);
        private readonly record struct SvgGlyphEntry(SvgFontEntry Entry, SvgGlyphDefinition Glyph);

        private static void AppendPathCommands(SKPath targetPath, SKPath? sourcePath)
        {
            if (sourcePath is null || sourcePath.IsEmpty)
            {
                return;
            }

            if (sourcePath.Commands is not { Count: > 0 } commands)
            {
                return;
            }

            if (targetPath.Commands is not { } targetCommands)
            {
                return;
            }

            for (var i = 0; i < commands.Count; i++)
            {
                targetCommands.Add(commands[i].DeepClone());
            }
        }

        internal sealed class SvgGlyphDefinition
        {
            public SvgGlyphDefinition(
                string? unicode,
                string glyphName,
                float horizAdvX,
                float horizOriginX,
                string? language,
                SvgArabicForm arabicForm,
                SKPath? pathTemplate,
                SvgGlyph? sourceGlyph)
            {
                Unicode = unicode ?? string.Empty;
                GlyphName = glyphName;
                HorizAdvX = horizAdvX;
                HorizOriginX = horizOriginX;
                Language = language;
                ArabicForm = arabicForm;
                PathTemplate = pathTemplate;
                SourceGlyph = sourceGlyph;
                CodepointCount = CountCodepoints(Unicode);
            }

            public string Unicode { get; }
            public string GlyphName { get; }
            public float HorizAdvX { get; }
            public float HorizOriginX { get; }
            public string? Language { get; }
            public SvgArabicForm ArabicForm { get; }
            public SKPath? PathTemplate { get; }
            public SvgGlyph? SourceGlyph { get; }
            public int CodepointCount { get; }

            public bool MatchesGlyphName(string glyphName)
            {
                return !string.IsNullOrWhiteSpace(glyphName) &&
                       (string.Equals(GlyphName, glyphName, StringComparison.Ordinal) ||
                        string.Equals(SourceGlyph?.ID, glyphName, StringComparison.Ordinal));
            }

            public static SvgGlyphDefinition Create(SvgGlyph glyph, float defaultHorizOriginX)
            {
                TryReadAttribute(glyph, "lang", out var language);
                TryReadAttribute(glyph, "horiz-origin-x", out var glyphOriginXRaw);
                var glyphOriginX = TryParseFloat(glyphOriginXRaw, out var parsedOriginX) ? parsedOriginX : defaultHorizOriginX;
                var arabicForm = TryReadAttribute(glyph, "arabic-form", out var arabicFormValue)
                    ? ParseArabicForm(arabicFormValue)
                    : SvgArabicForm.None;
                return new SvgGlyphDefinition(
                    glyph.Unicode,
                    string.IsNullOrWhiteSpace(glyph.GlyphName) ? glyph.ID ?? glyph.Unicode ?? string.Empty : glyph.GlyphName,
                    glyph.HorizAdvX,
                    glyphOriginX,
                    language,
                    arabicForm,
                    glyph.PathData?.ToPath(glyph.FillRule),
                    glyph);
            }

            private static SvgArabicForm ParseArabicForm(string? value)
            {
                return value?.Trim().ToLowerInvariant() switch
                {
                    "isolated" => SvgArabicForm.Isolated,
                    "initial" => SvgArabicForm.Initial,
                    "medial" => SvgArabicForm.Medial,
                    "terminal" => SvgArabicForm.Terminal,
                    _ => SvgArabicForm.None
                };
            }

            private static int CountCodepoints(string text)
            {
                var count = 0;
                for (var i = 0; i < text.Length; i++)
                {
                    count++;
                    if (char.IsHighSurrogate(text[i]) && i + 1 < text.Length && char.IsLowSurrogate(text[i + 1]))
                    {
                        i++;
                    }
                }

                return count;
            }
        }

        private sealed class SvgFontDescriptor
        {
            private SvgFontDescriptor(string family, SvgFontStyle style, SvgFontVariant variant, int weight, SvgUnicodeRangeMatcher? unicodeRange, Uri? sourceUri)
            {
                Family = family;
                Style = style;
                Variant = variant;
                Weight = weight;
                UnicodeRange = unicodeRange;
                SourceUri = sourceUri;
            }

            public string Family { get; }
            public SvgFontStyle Style { get; }
            public SvgFontVariant Variant { get; }
            public int Weight { get; }
            public SvgUnicodeRangeMatcher? UnicodeRange { get; }
            public Uri? SourceUri { get; }

            public static SvgFontDescriptor FromSvgFontFace(SvgFontFace fontFace, string family, Uri? uri)
            {
                TryReadAttribute(fontFace, "font-style", out var styleValue);
                TryReadAttribute(fontFace, "font-variant", out var variantValue);
                TryReadAttribute(fontFace, "font-weight", out var weightValue);
                TryReadAttribute(fontFace, "unicode-range", out var unicodeRangeValue);
                return new SvgFontDescriptor(
                    family.Trim().Trim('"', '\''),
                    ParseFontStyle(styleValue),
                    ParseFontVariant(variantValue),
                    ParseFontWeight(weightValue),
                    SvgUnicodeRangeMatcher.TryCreate(unicodeRangeValue, out var matcher) ? matcher : null,
                    uri);
            }

            public static SvgFontDescriptor FromCssFontFace(string family, Uri sourceUri, string? styleValue, string? variantValue, string? weightValue, string? unicodeRangeValue)
            {
                return new SvgFontDescriptor(
                    family.Trim().Trim('"', '\''),
                    ParseFontStyle(styleValue),
                    ParseFontVariant(variantValue),
                    ParseFontWeight(weightValue),
                    SvgUnicodeRangeMatcher.TryCreate(unicodeRangeValue, out var matcher) ? matcher : null,
                    sourceUri);
            }

            private static SvgFontStyle ParseFontStyle(string? value)
            {
                return value?.Trim().ToLowerInvariant() switch
                {
                    "italic" => SvgFontStyle.Italic,
                    "oblique" => SvgFontStyle.Oblique,
                    _ => SvgFontStyle.Normal
                };
            }

            private static SvgFontVariant ParseFontVariant(string? value)
            {
                return value?.Trim().Equals("small-caps", StringComparison.OrdinalIgnoreCase) == true
                    ? SvgFontVariant.SmallCaps
                    : SvgFontVariant.Normal;
            }

            private static int ParseFontWeight(string? value)
            {
                if (string.IsNullOrWhiteSpace(value))
                {
                    return 400;
                }

                var trimmedValue = value!.Trim();
                if (int.TryParse(trimmedValue, NumberStyles.Integer, CultureInfo.InvariantCulture, out var numericWeight))
                {
                    return numericWeight;
                }

                return trimmedValue.Equals("bold", StringComparison.OrdinalIgnoreCase) ? 700 : 400;
            }
        }

        private sealed class SvgUnicodeRangeMatcher
        {
            private readonly IReadOnlyList<SvgUnicodeRangeToken> _tokens;

            private SvgUnicodeRangeMatcher(IReadOnlyList<SvgUnicodeRangeToken> tokens)
            {
                _tokens = tokens;
            }

            public bool Supports(string text)
            {
                if (_tokens.Count == 0)
                {
                    return true;
                }

                for (var i = 0; i < text.Length; i++)
                {
                    var codepoint = char.ConvertToUtf32(text, i);
                    if (!Supports(codepoint))
                    {
                        return false;
                    }

                    if (char.IsHighSurrogate(text[i]))
                    {
                        i++;
                    }
                }

                return true;
            }

            public bool SupportsAny(string text)
            {
                if (_tokens.Count == 0)
                {
                    return true;
                }

                for (var i = 0; i < text.Length; i++)
                {
                    if (Supports(char.ConvertToUtf32(text, i)))
                    {
                        return true;
                    }

                    if (char.IsHighSurrogate(text[i]))
                    {
                        i++;
                    }
                }

                return false;
            }

            public bool SupportsCodepoint(int codepoint)
            {
                return _tokens.Count == 0 || Supports(codepoint);
            }

            private bool Supports(int codepoint)
            {
                for (var tokenIndex = 0; tokenIndex < _tokens.Count; tokenIndex++)
                {
                    if (_tokens[tokenIndex].Matches(codepoint))
                    {
                        return true;
                    }
                }

                return false;
            }

            public static bool TryCreate(string? value, out SvgUnicodeRangeMatcher? matcher)
            {
                matcher = null;
                if (string.IsNullOrWhiteSpace(value))
                {
                    return false;
                }

                var tokens = value!.Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries)
                    .Select(token => SvgUnicodeRangeToken.TryCreate(token.Trim(), out var parsed) ? parsed : null)
                    .Where(token => token is not null)
                    .Cast<SvgUnicodeRangeToken>()
                    .ToList();
                if (tokens.Count == 0)
                {
                    return false;
                }

                matcher = new SvgUnicodeRangeMatcher(tokens);
                return true;
            }
        }

        private sealed class SvgUnicodeRangeToken
        {
            private SvgUnicodeRangeToken(int start, int end)
            {
                Start = start;
                End = end;
            }

            public int Start { get; }
            public int End { get; }

            public bool Matches(int codepoint)
            {
                return codepoint >= Start && codepoint <= End;
            }

            public static bool TryCreate(string token, out SvgUnicodeRangeToken? rangeToken)
            {
                rangeToken = null;
                if (string.IsNullOrWhiteSpace(token))
                {
                    return false;
                }

                if (token.StartsWith("U+", StringComparison.OrdinalIgnoreCase))
                {
                    var raw = token.Substring(2);
                    if (raw.Contains('?'))
                    {
                        var start = raw.Replace('?', '0');
                        var end = raw.Replace('?', 'F');
                        if (int.TryParse(start, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var startValue) &&
                            int.TryParse(end, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var endValue))
                        {
                            rangeToken = new SvgUnicodeRangeToken(startValue, endValue);
                            return true;
                        }
                    }

                    var parts = raw.Split(new[] { '-' }, StringSplitOptions.RemoveEmptyEntries);
                    if (parts.Length == 1 && int.TryParse(parts[0], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var singleValue))
                    {
                        rangeToken = new SvgUnicodeRangeToken(singleValue, singleValue);
                        return true;
                    }

                    if (parts.Length == 2 &&
                        int.TryParse(parts[0], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var startValue2) &&
                        int.TryParse(parts[1], NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var endValue2))
                    {
                        rangeToken = new SvgUnicodeRangeToken(startValue2, endValue2);
                        return true;
                    }
                }
                else if (token.Length > 0)
                {
                    var codepoint = char.ConvertToUtf32(token, 0);
                    rangeToken = new SvgUnicodeRangeToken(codepoint, codepoint);
                    return true;
                }

                return false;
            }
        }

        private sealed class SvgKernRule
        {
            private SvgKernRule(SvgGlyphTokenMatcher? leftGlyphMatcher, SvgGlyphTokenMatcher? rightGlyphMatcher, SvgUnicodeTokenMatcher? leftUnicodeMatcher, SvgUnicodeTokenMatcher? rightUnicodeMatcher, float kerning)
            {
                LeftGlyphMatcher = leftGlyphMatcher;
                RightGlyphMatcher = rightGlyphMatcher;
                LeftUnicodeMatcher = leftUnicodeMatcher;
                RightUnicodeMatcher = rightUnicodeMatcher;
                Kerning = kerning;
            }

            public SvgGlyphTokenMatcher? LeftGlyphMatcher { get; }
            public SvgGlyphTokenMatcher? RightGlyphMatcher { get; }
            public SvgUnicodeTokenMatcher? LeftUnicodeMatcher { get; }
            public SvgUnicodeTokenMatcher? RightUnicodeMatcher { get; }
            public float Kerning { get; }

            public bool Matches(SvgResolvedGlyph left, SvgResolvedGlyph right)
            {
                return MatchesSide(left, LeftGlyphMatcher, LeftUnicodeMatcher) && MatchesSide(right, RightGlyphMatcher, RightUnicodeMatcher);
            }

            private static bool MatchesSide(SvgResolvedGlyph glyph, SvgGlyphTokenMatcher? glyphMatcher, SvgUnicodeTokenMatcher? unicodeMatcher)
            {
                var matchesGlyph = glyphMatcher?.Matches(glyph.Definition.GlyphName) ?? false;
                var matchesUnicode = unicodeMatcher?.Matches(glyph.Text) ?? false;
                if (glyphMatcher is null && unicodeMatcher is null)
                {
                    return false;
                }

                if (glyphMatcher is not null && unicodeMatcher is not null)
                {
                    return matchesGlyph || matchesUnicode;
                }

                return matchesGlyph || matchesUnicode;
            }

            public static SvgKernRule? Create(SvgKern kern)
            {
                var leftGlyphMatcher = SvgGlyphTokenMatcher.TryCreate(kern.Glyph1, out var g1Matcher) ? g1Matcher : null;
                var rightGlyphMatcher = SvgGlyphTokenMatcher.TryCreate(kern.Glyph2, out var g2Matcher) ? g2Matcher : null;
                var leftUnicodeMatcher = SvgUnicodeTokenMatcher.TryCreate(kern.Unicode1, out var u1Matcher) ? u1Matcher : null;
                var rightUnicodeMatcher = SvgUnicodeTokenMatcher.TryCreate(kern.Unicode2, out var u2Matcher) ? u2Matcher : null;
                // SVG 1.1 20.7 (fonts.KernElements#1): k is required. A kern element without it is
                // in error and contributes no rule (it used to become a 0 rule that shadowed later
                // matching rules).
                if (!kern.TryGetAttribute("k", out var kerningText) || string.IsNullOrWhiteSpace(kerningText))
                {
                    return null;
                }

                if (leftGlyphMatcher is null && rightGlyphMatcher is null && leftUnicodeMatcher is null && rightUnicodeMatcher is null)
                {
                    return null;
                }

                return new SvgKernRule(leftGlyphMatcher, rightGlyphMatcher, leftUnicodeMatcher, rightUnicodeMatcher, kern.Kerning);
            }
        }

        private sealed class SvgGlyphTokenMatcher
        {
            private readonly HashSet<string> _glyphNames;

            private SvgGlyphTokenMatcher(HashSet<string> glyphNames)
            {
                _glyphNames = glyphNames;
            }

            public bool Matches(string glyphName)
            {
                return _glyphNames.Contains(glyphName);
            }

            public static bool TryCreate(string? value, out SvgGlyphTokenMatcher? matcher)
            {
                matcher = null;
                if (string.IsNullOrWhiteSpace(value))
                {
                    return false;
                }

                var glyphNames = new HashSet<string>(
                    value!.Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries)
                        .Select(token => token.Trim())
                        .Where(token => !string.IsNullOrWhiteSpace(token)),
                    StringComparer.Ordinal);
                if (glyphNames.Count == 0)
                {
                    return false;
                }

                matcher = new SvgGlyphTokenMatcher(glyphNames);
                return true;
            }
        }

        private sealed class SvgUnicodeTokenMatcher
        {
            private readonly IReadOnlyList<SvgUnicodeRangeToken> _ranges;
            private readonly HashSet<string> _literals;

            private SvgUnicodeTokenMatcher(IReadOnlyList<SvgUnicodeRangeToken> ranges, HashSet<string> literals)
            {
                _ranges = ranges;
                _literals = literals;
            }

            public bool Matches(string text)
            {
                if (_literals.Contains(text))
                {
                    return true;
                }

                if (CountCodepoints(text) != 1)
                {
                    return false;
                }

                var codepoint = char.ConvertToUtf32(text, 0);
                for (var i = 0; i < _ranges.Count; i++)
                {
                    if (_ranges[i].Matches(codepoint))
                    {
                        return true;
                    }
                }

                return false;
            }

            public static bool TryCreate(string? value, out SvgUnicodeTokenMatcher? matcher)
            {
                matcher = null;
                if (string.IsNullOrWhiteSpace(value))
                {
                    return false;
                }

                var ranges = new List<SvgUnicodeRangeToken>();
                var literals = new HashSet<string>(StringComparer.Ordinal);
                foreach (var token in value!.Split(new[] { ',' }, StringSplitOptions.RemoveEmptyEntries))
                {
                    var trimmed = token.Trim();
                    if (trimmed.StartsWith("U+", StringComparison.OrdinalIgnoreCase))
                    {
                        if (SvgUnicodeRangeToken.TryCreate(trimmed, out var range) && range is not null)
                        {
                            ranges.Add(range);
                        }
                    }
                    else if (!string.IsNullOrEmpty(trimmed))
                    {
                        literals.Add(trimmed);
                    }
                }

                if (ranges.Count == 0 && literals.Count == 0)
                {
                    return false;
                }

                matcher = new SvgUnicodeTokenMatcher(ranges, literals);
                return true;
            }

            private static int CountCodepoints(string text)
            {
                var count = 0;
                for (var i = 0; i < text.Length; i++)
                {
                    count++;
                    if (char.IsHighSurrogate(text[i]) && i + 1 < text.Length && char.IsLowSurrogate(text[i + 1]))
                    {
                        i++;
                    }
                }

                return count;
            }
        }
    }
}
