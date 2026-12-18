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

    private static bool TryGetSvgRootSelectorSuffix(
        ReadOnlySpan<char> selector,
        string rootSelector,
        out ReadOnlySpan<char> suffix)
    {
        suffix = default;
        if (!selector.StartsWith(rootSelector.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        suffix = selector.Slice(rootSelector.Length);
        if (suffix.Length > 0 &&
            suffix[0] is not ('.' or '#' or '['))
        {
            return false;
        }

        return IsSimpleSelectorSuffix(suffix);
    }

    private static bool IsSimpleSelectorSuffix(ReadOnlySpan<char> selector)
    {
        var parenthesisDepth = 0;
        var bracketDepth = 0;
        var index = 0;
        while (index < selector.Length)
        {
            var current = selector[index];
            switch (current)
            {
                case '\'':
                case '"':
                    SkipQuotedString(selector, ref index, current);
                    continue;

                case '[':
                    bracketDepth++;
                    index++;
                    continue;

                case ']' when bracketDepth > 0:
                    bracketDepth--;
                    index++;
                    continue;

                case '(':
                    parenthesisDepth++;
                    index++;
                    continue;

                case ')' when parenthesisDepth > 0:
                    parenthesisDepth--;
                    index++;
                    continue;

                case '>' or '+' or '~' or ',' when parenthesisDepth == 0 && bracketDepth == 0:
                    return false;

                default:
                    if (char.IsWhiteSpace(current) && parenthesisDepth == 0 && bracketDepth == 0)
                    {
                        return false;
                    }

                    index++;
                    break;
            }
        }

        return parenthesisDepth == 0 && bracketDepth == 0;
    }

    private static bool SvgRootSelectorSuffixMatches(SvgDocument svgDocument, ReadOnlySpan<char> selector)
    {
        var index = 0;
        while (index < selector.Length)
        {
            switch (selector[index])
            {
                case '.':
                    index++;
                    if (!TryReadSimpleSelectorIdentifier(selector, ref index, out var className) ||
                        !SvgRootHasClass(svgDocument, className))
                    {
                        return false;
                    }

                    break;

                case '#':
                    index++;
                    if (!TryReadSimpleSelectorIdentifier(selector, ref index, out var id) ||
                        !string.Equals(svgDocument.ID, id, StringComparison.Ordinal))
                    {
                        return false;
                    }

                    break;

                case '[':
                    if (!TryReadAttributeSelector(selector, ref index, out var attributeName, out var attributeValue) ||
                        !svgDocument.TryGetAttribute(attributeName, out var actualValue))
                    {
                        return false;
                    }

                    if (attributeValue is not null &&
                        !string.Equals(actualValue, attributeValue, StringComparison.Ordinal))
                    {
                        return false;
                    }

                    break;

                default:
                    return false;
            }
        }

        return true;
    }

    private static bool SvgRootHasClass(SvgDocument svgDocument, string className)
    {
        if (!svgDocument.TryGetAttribute("class", out var classAttribute) ||
            string.IsNullOrWhiteSpace(classAttribute))
        {
            return false;
        }

        foreach (var token in classAttribute.Split(new[] { ' ', '\t', '\r', '\n', '\f' }, StringSplitOptions.RemoveEmptyEntries))
        {
            if (string.Equals(token, className, StringComparison.Ordinal))
            {
                return true;
            }
        }

        return false;
    }

    private static bool TryReadSimpleSelectorIdentifier(ReadOnlySpan<char> selector, ref int index, out string identifier)
    {
        var start = index;
        while (index < selector.Length && IsSimpleSelectorIdentifierCharacter(selector[index]))
        {
            index++;
        }

        if (index == start)
        {
            identifier = string.Empty;
            return false;
        }

        identifier = selector.Slice(start, index - start).ToString();
        return true;
    }

    private static bool IsSimpleSelectorIdentifierCharacter(char character)
    {
        return char.IsLetterOrDigit(character) ||
               character is '_' or '-';
    }

    private static bool TryReadAttributeSelector(
        ReadOnlySpan<char> selector,
        ref int index,
        out string name,
        out string? value)
    {
        name = string.Empty;
        value = null;
        var start = index;
        var current = index + 1;
        var quote = '\0';
        while (current < selector.Length)
        {
            var character = selector[current];
            if (quote != '\0')
            {
                if (character == quote)
                {
                    quote = '\0';
                }

                current++;
                continue;
            }

            if (character is '\'' or '"')
            {
                quote = character;
                current++;
                continue;
            }

            if (character == ']')
            {
                var content = TrimWhitespace(selector.Slice(start + 1, current - start - 1));
                if (!TryReadAttributeSelectorContent(content, out name, out value))
                {
                    return false;
                }

                index = current + 1;
                return true;
            }

            current++;
        }

        return false;
    }

    private static bool TryReadAttributeSelectorContent(ReadOnlySpan<char> content, out string name, out string? value)
    {
        name = string.Empty;
        value = null;
        var separatorIndex = content.IndexOf('=');
        if (separatorIndex < 0)
        {
            name = content.ToString();
            return name.Length > 0;
        }

        if (separatorIndex > 0 &&
            content[separatorIndex - 1] is '~' or '|' or '^' or '$' or '*')
        {
            return false;
        }

        name = TrimWhitespace(content.Slice(0, separatorIndex)).ToString();
        value = UnquoteCssAttributeValue(TrimWhitespace(content.Slice(separatorIndex + 1)));
        return name.Length > 0;
    }

    private static string UnquoteCssAttributeValue(ReadOnlySpan<char> value)
    {
        if (value.Length >= 2 &&
            ((value[0] == '"' && value[value.Length - 1] == '"') ||
             (value[0] == '\'' && value[value.Length - 1] == '\'')))
        {
            return value.Slice(1, value.Length - 2).ToString();
        }

        return value.ToString();
    }

    private static void ApplyDeclaration(SvgElement element, AppliedDeclaration declaration, int specificity)
    {
        if (SvgCssVariableResolver.IsCustomPropertyName(declaration.Name))
        {
            // Custom properties are already applied from raw CSS text so ExCSS does not
            // duplicate partial parser output with a newer source order.
            return;
        }

        var value = declaration.Value;
        var effectiveSpecificity = SvgCssDeclarationPriority.NormalizePriority(ref value, specificity, declaration.Important);

        if (SvgCssPaintDeclarationValidator.ShouldIgnoreInvalidPaintDeclaration(
                element,
                declaration.Name,
                value))
        {
            return;
        }

        if (SvgComputedStyleMetadata.ShouldIgnoreInvalidDeclaration(declaration.Name, value) ||
            IsUnitlessCss2Length(declaration.Name, value))
        {
            return;
        }

        element.AddCompatibilityStyle(declaration.Name, NormalizeReferenceUrl(declaration.Name, value), effectiveSpecificity);
    }

    /// <summary>
    /// SVG 1.1 4.2 (types.BasicDataTypes#5, #6): in a style sheet, a length for a property defined
    /// in CSS2 needs a unit identifier unless it is zero, so <c>font-size: 13</c> is an invalid
    /// declaration and is dropped. SVG-specific properties (stroke-width, baseline-shift, ...) take
    /// unitless lengths. Chrome behaves the same in style sheets; in a 'style' attribute it accepts
    /// unitless values, and so does SvgInlineStyleAttributeParser.
    /// </summary>
    internal static bool IsUnitlessCss2Length(string propertyName, string value)
    {
        if (!propertyName.Equals("font-size", StringComparison.OrdinalIgnoreCase) &&
            !propertyName.Equals("letter-spacing", StringComparison.OrdinalIgnoreCase) &&
            !propertyName.Equals("word-spacing", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var trimmed = value.Trim();
        return double.TryParse(trimmed, NumberStyles.Float, CultureInfo.InvariantCulture, out var number) &&
               number != 0d;
    }

    private static string NormalizeReferenceUrl(string name, string value)
    {
        if (!IsReferenceStyleProperty(name))
        {
            return value;
        }

        var trimmed = value.Trim();
        if (trimmed.Length >= 8 &&
            trimmed.StartsWith("url(", StringComparison.OrdinalIgnoreCase) &&
            trimmed.EndsWith(")", StringComparison.Ordinal))
        {
            var inner = trimmed.Substring(4, trimmed.Length - 5).Trim();
            if (inner.Length >= 2 &&
                ((inner[0] == '"' && inner[inner.Length - 1] == '"') ||
                 (inner[0] == '\'' && inner[inner.Length - 1] == '\'')))
            {
                return "url(" + inner.Substring(1, inner.Length - 2) + ")";
            }
        }

        return value;
    }

    private static bool IsReferenceStyleProperty(string name)
    {
        return name.Equals("clip-path", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("filter", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("marker", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("marker-end", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("marker-mid", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("marker-start", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("mask", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryGetStyleRuleParts(
        string cssText,
        CssStatement statement,
        out string selectorText,
        out string declarationsText)
    {
        selectorText = string.Empty;
        declarationsText = string.Empty;

        if (!TryFindTopLevelBlockOpen(cssText, statement.Start, statement.EndExclusive, out var openBraceIndex))
        {
            return false;
        }

        var closeBraceIndex = statement.EndExclusive - 1;
        if (closeBraceIndex <= openBraceIndex || cssText[closeBraceIndex] != '}')
        {
            return false;
        }

        selectorText = TrimWhitespace(cssText.AsSpan(statement.Start, openBraceIndex - statement.Start)).ToString();
        declarationsText = cssText.Substring(openBraceIndex + 1, closeBraceIndex - openBraceIndex - 1);
        return !string.IsNullOrWhiteSpace(selectorText);
    }

    private static bool TryGetMediaRuleParts(
        string cssText,
        CssStatement statement,
        out ReadOnlySpan<char> mediaCondition,
        out string nestedCssText)
    {
        mediaCondition = default;
        nestedCssText = string.Empty;

        if (!TryFindTopLevelBlockOpen(cssText, statement.Start, statement.EndExclusive, out var openBraceIndex))
        {
            return false;
        }

        var closeBraceIndex = statement.EndExclusive - 1;
        if (closeBraceIndex <= openBraceIndex || cssText[closeBraceIndex] != '}')
        {
            return false;
        }

        var conditionStart = statement.Start + MediaAtRule.Length;
        mediaCondition = TrimWhitespace(cssText.AsSpan(conditionStart, openBraceIndex - conditionStart));
        nestedCssText = cssText.Substring(openBraceIndex + 1, closeBraceIndex - openBraceIndex - 1);
        return true;
    }

    private static bool TryFindTopLevelBlockOpen(string cssText, int startIndex, int endExclusive, out int openBraceIndex)
    {
        openBraceIndex = -1;
        var cssSpan = cssText.AsSpan(0, endExclusive);
        var parenthesisDepth = 0;
        var index = startIndex;

        while (index < endExclusive)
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

                case '{' when parenthesisDepth == 0:
                    openBraceIndex = index;
                    return true;

                default:
                    index++;
                    break;
            }
        }

        return false;
    }

    private static List<AppliedDeclaration> CreateCustomPropertyDeclarations(string declarationsText)
    {
        var result = new List<AppliedDeclaration>();
        var index = 0;

        while (true)
        {
            if (!SkipIgnorableDeclarationContent(declarationsText, ref index))
            {
                return result;
            }

            if (index >= declarationsText.Length)
            {
                return result;
            }

            var declarationStart = index;
            if (!TryReadDeclaration(declarationsText, ref index, out var name, out var value))
            {
                if (index <= declarationStart)
                {
                    return result;
                }

                continue;
            }

            if (SvgCssVariableResolver.IsCustomPropertyName(name))
            {
                result.Add(new AppliedDeclaration(name, value));
            }
        }
    }

    private static List<AppliedDeclaration> CreateRawSvgStaticPropertyDeclarations(string declarationsText)
    {
        var result = new List<AppliedDeclaration>();
        var index = 0;

        while (true)
        {
            if (!SkipIgnorableDeclarationContent(declarationsText, ref index))
            {
                return result;
            }

            if (index >= declarationsText.Length)
            {
                return result;
            }

            var declarationStart = index;
            if (!TryReadDeclaration(declarationsText, ref index, out var name, out var value))
            {
                if (index <= declarationStart)
                {
                    return result;
                }

                continue;
            }

            if (IsRawSvgStaticPropertyName(name))
            {
                result.Add(new AppliedDeclaration(name, value));
            }
        }
    }

    private static bool IsRawSvgStaticPropertyName(string name)
    {
        return name.Equals("cx", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("cy", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("d", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("height", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("r", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("rx", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("ry", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("transform-box", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("transform-origin", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("width", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("x", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("x1", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("x2", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("y", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("y1", StringComparison.OrdinalIgnoreCase) ||
               name.Equals("y2", StringComparison.OrdinalIgnoreCase);
    }

    private static bool TryReadDeclaration(string declarationsText, ref int index, out string name, out string value)
    {
        name = string.Empty;
        value = string.Empty;
        var declarationStart = index;

        if (!TryFindDeclarationEnd(declarationsText, ref index, out var declarationEnd) ||
            !TryFindDeclarationSeparator(declarationsText, declarationStart, declarationEnd, out var separatorIndex))
        {
            return false;
        }

        name = NormalizeDeclarationSegment(declarationsText, declarationStart, separatorIndex - declarationStart);
        if (string.IsNullOrEmpty(name))
        {
            return false;
        }

        value = NormalizeDeclarationSegment(declarationsText, separatorIndex + 1, declarationEnd - separatorIndex - 1);
        return true;
    }
}
