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

    private static bool TryFindDeclarationEnd(string declarationsText, ref int index, out int declarationEnd)
    {
        var quote = '\0';
        var escape = false;
        var parentheses = 0;
        var current = index;

        while (current < declarationsText.Length)
        {
            var character = declarationsText[current];
            if (quote != '\0')
            {
                if (escape)
                {
                    escape = false;
                }
                else if (character == '\\')
                {
                    escape = true;
                }
                else if (character == quote)
                {
                    quote = '\0';
                }

                current++;
                continue;
            }

            if (character == '/' && current + 1 < declarationsText.Length && declarationsText[current + 1] == '*')
            {
                current += 2;
                if (!TrySkipDeclarationComment(declarationsText, ref current))
                {
                    declarationEnd = 0;
                    return false;
                }

                continue;
            }

            switch (character)
            {
                case '\'':
                case '"':
                    quote = character;
                    break;
                case '(':
                    parentheses++;
                    break;
                case ')':
                    if (parentheses > 0)
                    {
                        parentheses--;
                    }

                    break;
                case ';' when parentheses == 0:
                    declarationEnd = current;
                    current++;
                    index = current;
                    return true;
            }

            current++;
        }

        declarationEnd = current;
        index = current;
        return quote == '\0' && parentheses == 0;
    }

    private static bool TryFindDeclarationSeparator(string declarationsText, int startIndex, int endIndex, out int separatorIndex)
    {
        var quote = '\0';
        var escape = false;
        var parentheses = 0;

        for (var i = startIndex; i < endIndex; i++)
        {
            var character = declarationsText[i];
            if (quote != '\0')
            {
                if (escape)
                {
                    escape = false;
                }
                else if (character == '\\')
                {
                    escape = true;
                }
                else if (character == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (character == '/' && i + 1 < endIndex && declarationsText[i + 1] == '*')
            {
                i += 2;
                if (!TrySkipDeclarationComment(declarationsText, ref i, endIndex))
                {
                    separatorIndex = -1;
                    return false;
                }

                i--;
                continue;
            }

            switch (character)
            {
                case '\'':
                case '"':
                    quote = character;
                    break;
                case '(':
                    parentheses++;
                    break;
                case ')':
                    if (parentheses > 0)
                    {
                        parentheses--;
                    }

                    break;
                case ':' when parentheses == 0:
                    separatorIndex = i;
                    return true;
            }
        }

        separatorIndex = -1;
        return false;
    }

    private static bool SkipIgnorableDeclarationContent(string declarationsText, ref int index)
    {
        while (index < declarationsText.Length)
        {
            var character = declarationsText[index];
            if (char.IsWhiteSpace(character) || character == ';')
            {
                index++;
                continue;
            }

            if (character == '/' && index + 1 < declarationsText.Length && declarationsText[index + 1] == '*')
            {
                index += 2;
                if (!TrySkipDeclarationComment(declarationsText, ref index))
                {
                    return false;
                }

                continue;
            }

            break;
        }

        return true;
    }

    private static bool TrySkipDeclarationComment(string declarationsText, ref int index)
    {
        return TrySkipDeclarationComment(declarationsText, ref index, declarationsText.Length);
    }

    private static bool TrySkipDeclarationComment(string declarationsText, ref int index, int endIndex)
    {
        while (index + 1 < endIndex)
        {
            if (declarationsText[index] == '*' && declarationsText[index + 1] == '/')
            {
                index += 2;
                return true;
            }

            index++;
        }

        return false;
    }

    private static string NormalizeDeclarationSegment(string declarationsText, int startIndex, int length)
    {
        if (!TryTrimDeclarationSegment(declarationsText, startIndex, length, out var trimmedStart, out var trimmedLength))
        {
            return string.Empty;
        }

        StringBuilder? builder = null;
        var quote = '\0';
        var escape = false;
        var segmentEnd = trimmedStart + trimmedLength;

        for (var i = trimmedStart; i < segmentEnd; i++)
        {
            var character = declarationsText[i];
            if (quote != '\0')
            {
                builder?.Append(character);
                if (escape)
                {
                    escape = false;
                }
                else if (character == '\\')
                {
                    escape = true;
                }
                else if (character == quote)
                {
                    quote = '\0';
                }

                continue;
            }

            if (character == '/' && i + 1 < segmentEnd && declarationsText[i + 1] == '*')
            {
                builder ??= new StringBuilder(trimmedLength);
                if (builder.Length == 0 && i > trimmedStart)
                {
                    builder.Append(declarationsText, trimmedStart, i - trimmedStart);
                }

                i += 2;
                if (!TrySkipDeclarationComment(declarationsText, ref i, segmentEnd))
                {
                    return declarationsText.Substring(trimmedStart, trimmedLength);
                }

                i--;
                continue;
            }

            if (character is '\'' or '"')
            {
                quote = character;
            }

            builder?.Append(character);
        }

        return builder is null
            ? declarationsText.Substring(trimmedStart, trimmedLength)
            : builder.ToString().Trim();
    }

    private static bool TryTrimDeclarationSegment(
        string declarationsText,
        int startIndex,
        int length,
        out int trimmedStart,
        out int trimmedLength)
    {
        if (length <= 0)
        {
            trimmedStart = 0;
            trimmedLength = 0;
            return false;
        }

        var endIndex = startIndex + length - 1;
        while (startIndex <= endIndex && char.IsWhiteSpace(declarationsText[startIndex]))
        {
            startIndex++;
        }

        while (endIndex >= startIndex && char.IsWhiteSpace(declarationsText[endIndex]))
        {
            endIndex--;
        }

        if (startIndex > endIndex)
        {
            trimmedStart = 0;
            trimmedLength = 0;
            return false;
        }

        trimmedStart = startIndex;
        trimmedLength = endIndex - startIndex + 1;
        return true;
    }

    public static bool ShouldApplyStyleElement(SvgElement styleElement)
    {
        if (!styleElement.TryGetAttribute("type", out var styleType))
        {
            return true;
        }

        // Browsers ignore non-CSS <style> payloads for CSS selector matching. Restricting the
        // loader here avoids feeding script/data blocks into ExCSS and accidentally producing
        // selectors or declarations from content Chrome would never treat as CSS.
        var mediaType = styleType.AsSpan();
        var parameterSeparatorIndex = mediaType.IndexOf(';');
        if (parameterSeparatorIndex >= 0)
        {
            mediaType = mediaType.Slice(0, parameterSeparatorIndex);
        }

        return TrimWhitespace(mediaType).Equals(CssMimeType.AsSpan(), StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryGetLinkTextContainer(SvgElement element, out SvgTextBase textContainer)
    {
        textContainer = null!;

        if (element is not SvgAnchor anchor ||
            string.IsNullOrWhiteSpace(anchor.Href) ||
            anchor.Parent is not SvgTextBase parentTextBase)
        {
            return false;
        }

        var preservesWhitespace = parentTextBase.SpaceHandling == XmlSpaceHandling.Preserve;

        foreach (var node in parentTextBase.Nodes)
        {
            if (ReferenceEquals(node, anchor))
            {
                continue;
            }

            if (!preservesWhitespace &&
                node is SvgContentNode contentNode &&
                string.IsNullOrWhiteSpace(contentNode.Content))
            {
                continue;
            }

            // If the surrounding text container has any other meaningful content, projecting the
            // link rule onto it would leak styles onto non-link glyphs. In that case the rule must
            // stay anchored to the matched <a> only.
            return false;
        }

        // The renderer draws raw text children through the surrounding text container rather than
        // through the <a> node itself. When the anchor is the only meaningful child of that text
        // container, mirroring the fully matched rule onto the container reproduces Chrome's link
        // styling without widening selector matching.
        textContainer = parentTextBase;
        return true;
    }

    private static bool ContainsLinkPseudoClass(ISelector selector)
    {
        switch (selector)
        {
            case PseudoClassSelector pseudoClassSelector:
                return string.Equals(pseudoClassSelector.Class, LinkPseudoClass, StringComparison.OrdinalIgnoreCase);

            case CompoundSelector compoundSelector:
                foreach (var compoundPart in compoundSelector)
                {
                    if (ContainsLinkPseudoClass(compoundPart))
                    {
                        return true;
                    }
                }

                return false;

            case ComplexSelector complexSelector:
                foreach (var part in complexSelector)
                {
                    if (ContainsLinkPseudoClass(part.Selector))
                    {
                        return true;
                    }
                }

                return false;

            case ListSelector listSelector:
                foreach (var listPart in listSelector)
                {
                    if (ContainsLinkPseudoClass(listPart))
                    {
                        return true;
                    }
                }

                return false;

            default:
                return false;
        }
    }

    private static string ExpandImportedStyles(IReadOnlyCollection<SvgCssStyleSource> sources, CssMediaContext mediaContext, SvgDocumentLoadOptions? loadOptions)
    {
        var initialCapacity = 0;
        foreach (var source in sources)
        {
            initialCapacity = SaturatingAddCapacity(initialCapacity, source.Content.Length);
            initialCapacity = SaturatingAddCapacity(initialCapacity, Environment.NewLine.Length);
        }

        var builder = initialCapacity > 0
            ? new StringBuilder(initialCapacity)
            : new StringBuilder();

        foreach (var source in sources)
        {
            // Each top-level stylesheet source gets its own active import chain. That still breaks
            // cycles, but it avoids globally deduping imports across sibling <style> blocks, which
            // would erase valid source-order effects from later imports of the same stylesheet.
            AppendExpandedStyles(builder, source.Content, source.BaseUri, source.BaseUri, mediaContext, loadOptions, CreateImportChain());
            builder.AppendLine();
        }

        return builder.ToString();
    }

    internal static IEnumerable<SvgCssStyleSource> EnumerateExpandedStyleSources(
        IReadOnlyCollection<SvgCssStyleSource> sources,
        SvgDocument svgDocument,
        SvgDocumentLoadOptions? loadOptions)
    {
        if (sources.Count == 0)
        {
            yield break;
        }

        var mediaContext = ResolveMediaContext(svgDocument);
        foreach (var source in sources)
        {
            foreach (var expanded in EnumerateExpandedStyleSource(
                         source.Content,
                         source.BaseUri,
                         source.BaseUri,
                         mediaContext,
                         loadOptions,
                         CreateImportChain(),
                         allowLeadingImports: true))
            {
                yield return expanded;
            }
        }
    }

    private static IEnumerable<SvgCssStyleSource> EnumerateExpandedStyleSource(
        string cssText,
        Uri? baseUri,
        Uri? policyBaseUri,
        CssMediaContext mediaContext,
        SvgDocumentLoadOptions? loadOptions,
        HashSet<string> importChain,
        bool allowLeadingImports,
        int depth = 0)
    {
        // This method is an iterator. Keep its budget in iterator state rather
        // than holding a thread-local processing scope across a yield boundary.
        SvgProcessingLimits.CheckDepth(depth, SvgProcessingLimits.MaximumCssDepth + SvgProcessingLimits.MaximumCssImportDepth, "CSS source expansion");
        SvgCssInputGuard.ValidateStylesheet(cssText);
        var index = 0;
        var isInLeadingImportSection = allowLeadingImports;

        while (TryReadNextTopLevelStatement(cssText, ref index, out var statement))
        {
            var atRuleKind = GetAtRuleKind(cssText, statement);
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
                            foreach (var expanded in EnumerateExpandedStyleSource(
                                         imported.Content,
                                         imported.BaseUri,
                                         policyBaseUri,
                                         mediaContext,
                                         loadOptions,
                                         importChain,
                                         allowLeadingImports: true,
                                         depth: depth + 1))
                            {
                                yield return expanded;
                            }
                        }
                        finally
                        {
                            importChain.Remove(imported.BaseUri!.AbsoluteUri);
                        }
                    }
                }

                continue;
            }

            if (atRuleKind == CssAtRuleKind.Media)
            {
                isInLeadingImportSection = false;
                if (TryGetMediaRuleParts(cssText, statement, out var mediaCondition, out var nestedCssText) &&
                    ShouldApplyMediaForCurrentContext(mediaCondition, mediaContext))
                {
                    foreach (var expanded in EnumerateExpandedStyleSource(
                                 nestedCssText,
                                 baseUri,
                                 policyBaseUri,
                                 mediaContext,
                                 loadOptions,
                                 importChain,
                                 allowLeadingImports: false,
                                 depth: depth + 1))
                    {
                        yield return expanded;
                    }
                }

                continue;
            }

            if (atRuleKind != CssAtRuleKind.Charset)
            {
                isInLeadingImportSection = false;
            }

            if (atRuleKind == CssAtRuleKind.Import || statement.Length <= 0)
            {
                continue;
            }

            yield return new SvgCssStyleSource(cssText.Substring(statement.Start, statement.Length), baseUri);
        }
    }

    internal static HashSet<string> CreateImportChain()
    {
        // Import cycle detection should compare the fully resolved URI text exactly. Folding case
        // here breaks legitimate imports on case-sensitive filesystems where `A.css` and `a.css`
        // are different resources that browsers would load independently.
        return new HashSet<string>(StringComparer.Ordinal);
    }
}
