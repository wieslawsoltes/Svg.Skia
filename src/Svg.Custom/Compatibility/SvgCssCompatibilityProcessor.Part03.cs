using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using ExCSS;
using Svg.Css;

namespace Svg;

internal static partial class SvgCssCompatibilityProcessor
{

    private static void AppendExpandedStyles(
        StringBuilder builder,
        string cssText,
        Uri? baseUri,
        Uri? policyBaseUri,
        CssMediaContext mediaContext,
        SvgDocumentLoadOptions? loadOptions,
        HashSet<string> importChain)
    {
        using var processingScope = SvgProcessingLimits.Enter("CSS import expansion");
        SvgCssInputGuard.ValidateStylesheet(cssText);
        var index = 0;
        var isInLeadingImportSection = true;

        while (TryReadNextTopLevelStatement(cssText, ref index, out var statement))
        {
            var atRuleKind = GetAtRuleKind(cssText, statement);

            // CSS only honors @import rules while the stylesheet is still in its leading import
            // section. As soon as a normal rule or another at-rule appears, later imports are
            // invalid and must be ignored even if they are otherwise well-formed.
            if (isInLeadingImportSection && atRuleKind == CssAtRuleKind.Import)
            {
                if (TryParseKnownImportRule(cssText, statement, out var href, out var mediaCondition) &&
                    ShouldApplyMediaForCurrentContext(mediaCondition, mediaContext))
                {
                    var imported = TryLoadImportedStylesheet(href, baseUri, policyBaseUri, loadOptions, importChain);
                    if (imported is not null)
                    {
                        try
                        {
                            AppendExpandedStyles(builder, imported.Content, imported.BaseUri, policyBaseUri, mediaContext, loadOptions, importChain);
                            builder.AppendLine();
                        }
                        finally
                        {
                            importChain.Remove(imported.BaseUri!.AbsoluteUri);
                        }
                    }
                }

                continue;
            }

            if (atRuleKind != CssAtRuleKind.Charset)
            {
                isInLeadingImportSection = false;
            }

            if (atRuleKind == CssAtRuleKind.Import)
            {
                continue;
            }

            AppendStatement(builder, cssText, statement);
        }
    }

    private static bool ShouldApplyMediaForCurrentContext(ReadOnlySpan<char> mediaCondition, CssMediaContext mediaContext)
    {
        var mediaList = TrimWhitespace(mediaCondition);
        if (mediaList.IsEmpty)
        {
            return true;
        }

        var segmentStart = 0;
        var index = 0;
        var parenthesisDepth = 0;

        while (index < mediaList.Length)
        {
            if (TrySkipComment(mediaList, ref index))
            {
                continue;
            }

            var current = mediaList[index];
            switch (current)
            {
                case '\'':
                case '"':
                    SkipQuotedString(mediaList, ref index, current);
                    continue;

                case '(':
                    parenthesisDepth++;
                    index++;
                    continue;

                case ')' when parenthesisDepth > 0:
                    parenthesisDepth--;
                    index++;
                    continue;

                case ',' when parenthesisDepth == 0:
                    if (MatchesCurrentMedia(mediaList.Slice(segmentStart, index - segmentStart), mediaContext))
                    {
                        return true;
                    }

                    index++;
                    segmentStart = index;
                    continue;

                default:
                    index++;
                    break;
            }
        }

        return MatchesCurrentMedia(mediaList.Slice(segmentStart), mediaContext);
    }

    private static bool MatchesCurrentMedia(ReadOnlySpan<char> mediaQuery, CssMediaContext mediaContext)
    {
        var normalized = TrimWhitespace(mediaQuery);
        if (normalized.IsEmpty)
        {
            return false;
        }

        ConsumeLeadingKeyword(ref normalized, OnlyKeyword);

        var isNegated = ConsumeLeadingKeyword(ref normalized, NotKeyword);
        if (!TryParseMediaQuery(normalized, mediaContext, out var mediaType, out var matchesFeatures))
        {
            return false;
        }

        // Treat Svg.Skia's document-loading CSS context as "screen". Imports scoped to other media
        // such as "print" should not leak into the static image output.
        var matchesScreen = mediaType.IsEmpty ||
            mediaType.Equals(AllMediaType.AsSpan(), StringComparison.OrdinalIgnoreCase) ||
            mediaType.Equals(ScreenMediaType.AsSpan(), StringComparison.OrdinalIgnoreCase);

        // Once a media query adds feature predicates, matching the type alone is no longer enough.
        // Evaluate those predicates against the SVG document's declared viewport when it exists,
        // and only fall back to the historical W3C default when the document provides no usable
        // size of its own. Unsupported features stay conservative non-matches so imports are not
        // inlined on predicates we cannot validate.
        var matchesMediaQuery = matchesScreen && matchesFeatures;
        return isNegated ? !matchesMediaQuery : matchesMediaQuery;
    }

    private static bool TryParseMediaQuery(
        ReadOnlySpan<char> mediaQuery,
        CssMediaContext mediaContext,
        out ReadOnlySpan<char> mediaType,
        out bool matchesFeatures)
    {
        mediaType = default;
        matchesFeatures = true;

        var index = 0;
        SkipWhitespaceAndComments(mediaQuery, ref index);

        if (index < mediaQuery.Length && mediaQuery[index] != '(')
        {
            var typeStart = index;
            while (index < mediaQuery.Length && !char.IsWhiteSpace(mediaQuery[index]) && mediaQuery[index] != '(')
            {
                index++;
            }

            mediaType = TrimWhitespace(mediaQuery.Slice(typeStart, index - typeStart));
            SkipWhitespaceAndComments(mediaQuery, ref index);
        }

        var expectsFeatureAfterAnd = false;
        var hasPrecedingTerm = !mediaType.IsEmpty;
        while (index < mediaQuery.Length)
        {
            if (mediaQuery[index] == '(')
            {
                // Media Queries 3: every feature after the first term must follow "and";
                // "(a) (b)" is invalid, as is "screen (a)".
                if (hasPrecedingTerm && !expectsFeatureAfterAnd)
                {
                    return false;
                }

                if (!TryReadMediaFeature(mediaQuery, ref index, out var mediaFeature) || mediaFeature.IsEmpty)
                {
                    return false;
                }

                matchesFeatures &= EvaluateMediaFeature(mediaFeature, mediaContext);
                expectsFeatureAfterAnd = false;
                hasPrecedingTerm = true;
                SkipWhitespaceAndComments(mediaQuery, ref index);
                continue;
            }

            if (!TryConsumeMediaAnd(mediaQuery, ref index))
            {
                return false;
            }

            expectsFeatureAfterAnd = true;
            SkipWhitespaceAndComments(mediaQuery, ref index);
        }

        return !expectsFeatureAfterAnd;
    }

    private static bool TryConsumeMediaAnd(ReadOnlySpan<char> mediaQuery, ref int index)
    {
        if (!mediaQuery.Slice(index).StartsWith(AndKeyword.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var endIndex = index + AndKeyword.Length;
        if (endIndex < mediaQuery.Length && !char.IsWhiteSpace(mediaQuery[endIndex]) && mediaQuery[endIndex] != '(')
        {
            return false;
        }

        index = endIndex;
        return true;
    }

    private static bool TryReadMediaFeature(ReadOnlySpan<char> mediaQuery, ref int index, out ReadOnlySpan<char> mediaFeature)
    {
        mediaFeature = default;

        if (index >= mediaQuery.Length || mediaQuery[index] != '(')
        {
            return false;
        }

        index++;
        var featureStart = index;
        var depth = 1;

        while (index < mediaQuery.Length)
        {
            if (TrySkipComment(mediaQuery, ref index))
            {
                continue;
            }

            var current = mediaQuery[index];
            switch (current)
            {
                case '\'':
                case '"':
                    SkipQuotedString(mediaQuery, ref index, current);
                    continue;

                case '(':
                    depth++;
                    index++;
                    continue;

                case ')':
                    depth--;
                    if (depth == 0)
                    {
                        mediaFeature = TrimWhitespace(mediaQuery.Slice(featureStart, index - featureStart));
                        index++;
                        return true;
                    }

                    index++;
                    continue;

                default:
                    index++;
                    break;
            }
        }

        return false;
    }

    private static bool EvaluateMediaFeature(ReadOnlySpan<char> mediaFeature, CssMediaContext mediaContext)
    {
        var separatorIndex = mediaFeature.IndexOf(':');
        if (separatorIndex < 0)
        {
            return false;
        }

        var name = TrimWhitespace(mediaFeature.Slice(0, separatorIndex));
        var value = TrimWhitespace(mediaFeature.Slice(separatorIndex + 1));
        if (name.IsEmpty || value.IsEmpty)
        {
            return false;
        }

        if (name.Equals(WidthFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesExactDimension(value, mediaContext.WidthPixels);
        }

        if (name.Equals(MinWidthFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesMinimumDimension(value, mediaContext.WidthPixels);
        }

        if (name.Equals(MaxWidthFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesMaximumDimension(value, mediaContext.WidthPixels);
        }

        if (name.Equals(HeightFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesExactDimension(value, mediaContext.HeightPixels);
        }

        if (name.Equals(MinHeightFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesMinimumDimension(value, mediaContext.HeightPixels);
        }

        if (name.Equals(MaxHeightFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesMaximumDimension(value, mediaContext.HeightPixels);
        }

        if (name.Equals(OrientationFeature.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return MatchesOrientation(value, mediaContext);
        }

        return false;
    }

    private static bool MatchesExactDimension(ReadOnlySpan<char> value, double currentPixels)
    {
        return TryParsePixelLength(value, out var requestedPixels) &&
               Math.Abs(requestedPixels - currentPixels) < 0.001d;
    }

    private static bool MatchesMinimumDimension(ReadOnlySpan<char> value, double currentPixels)
    {
        return TryParsePixelLength(value, out var requestedPixels) &&
               currentPixels + 0.001d >= requestedPixels;
    }

    private static bool MatchesMaximumDimension(ReadOnlySpan<char> value, double currentPixels)
    {
        return TryParsePixelLength(value, out var requestedPixels) &&
               currentPixels - 0.001d <= requestedPixels;
    }

    private static bool MatchesOrientation(ReadOnlySpan<char> value, CssMediaContext mediaContext)
    {
        var orientation = TrimWhitespace(value);
        if (orientation.Equals(LandscapeOrientation.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return mediaContext.WidthPixels >= mediaContext.HeightPixels;
        }

        if (orientation.Equals(PortraitOrientation.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return mediaContext.HeightPixels > mediaContext.WidthPixels;
        }

        return false;
    }

    private static bool TryParsePixelLength(ReadOnlySpan<char> value, out double pixels)
    {
        pixels = 0d;

        var normalized = TrimWhitespace(value);
        if (normalized.SequenceEqual("0".AsSpan()))
        {
            return true;
        }

        if (normalized.Length < 2 ||
            !IsAsciiLetter(normalized[normalized.Length - 2], 'p') ||
            !IsAsciiLetter(normalized[normalized.Length - 1], 'x'))
        {
            return false;
        }

        var numericPart = TrimWhitespace(normalized.Slice(0, normalized.Length - 2));
        return TryParseDoubleInvariant(numericPart, out pixels);
    }

    private static bool TryParseDoubleInvariant(ReadOnlySpan<char> value, out double parsed)
    {
#if NETSTANDARD20
        return double.TryParse(value.ToString(), NumberStyles.Float, CultureInfo.InvariantCulture, out parsed);
#else
        return double.TryParse(value, NumberStyles.Float, CultureInfo.InvariantCulture, out parsed);
#endif
    }

    private static bool TryReadNextTopLevelStatement(string cssText, ref int index, out CssStatement statement)
    {
        SkipWhitespaceAndComments(cssText.AsSpan(), ref index);

        if (index >= cssText.Length)
        {
            statement = default;
            return false;
        }

        var start = index;
        var parenthesisDepth = 0;
        var cssSpan = cssText.AsSpan();

        while (index < cssText.Length)
        {
            if (TrySkipComment(cssSpan, ref index))
            {
                continue;
            }

            var current = cssText[index];
            switch (current)
            {
                case '\'':
                case '"':
                    SkipQuotedString(cssSpan, ref index, current);
                    continue;

                case '(':
                    parenthesisDepth++;
                    index++;
                    continue;

                case ')' when parenthesisDepth > 0:
                    parenthesisDepth--;
                    index++;
                    continue;

                case ';' when parenthesisDepth == 0:
                    statement = new CssStatement(start, index, index + 1, CssStatementTerminator.Semicolon);
                    index++;
                    return true;

                case '{' when parenthesisDepth == 0:
                    index++;
                    SkipBlock(cssText, ref index);
                    statement = new CssStatement(start, index, index, CssStatementTerminator.Block);
                    return true;

                default:
                    index++;
                    break;
            }
        }

        statement = new CssStatement(start, index, index, CssStatementTerminator.EndOfFile);
        return true;
    }

    private static CssAtRuleKind GetAtRuleKind(string cssText, CssStatement statement)
    {
        if (statement.Length <= 0 || cssText[statement.Start] != '@')
        {
            return CssAtRuleKind.None;
        }

        var statementSpan = cssText.AsSpan(statement.Start, statement.Length);
        if (HasAtRuleKeyword(statementSpan, ImportAtRule))
        {
            return CssAtRuleKind.Import;
        }

        if (HasAtRuleKeyword(statementSpan, CharsetAtRule))
        {
            return CssAtRuleKind.Charset;
        }

        if (HasAtRuleKeyword(statementSpan, MediaAtRule))
        {
            return CssAtRuleKind.Media;
        }

        return CssAtRuleKind.Other;
    }

    private static bool HasAtRuleKeyword(ReadOnlySpan<char> statement, string atKeyword)
    {
        if (!statement.StartsWith(atKeyword.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        return statement.Length == atKeyword.Length || !IsCssIdentifierCharacter(statement[atKeyword.Length]);
    }

    private static bool TryParseKnownImportRule(string cssText, CssStatement statement, out string href, out ReadOnlySpan<char> mediaCondition)
    {
        href = string.Empty;
        mediaCondition = default;

        if (statement.Terminator != CssStatementTerminator.Semicolon &&
            statement.Terminator != CssStatementTerminator.EndOfFile)
        {
            return false;
        }

        var statementContent = cssText.AsSpan(0, statement.ContentEndExclusive);
        var index = statement.Start + ImportAtRule.Length;
        SkipWhitespaceAndComments(statementContent, ref index);

        if (!TryReadImportHref(cssText, ref index, statement.ContentEndExclusive, out href))
        {
            return false;
        }

        SkipWhitespaceAndComments(statementContent, ref index);
        mediaCondition = TrimWhitespace(cssText.AsSpan(index, statement.ContentEndExclusive - index));
        return !string.IsNullOrWhiteSpace(href);
    }
}
