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

    private static bool TryReadImportHref(string cssText, ref int index, int endExclusive, out string href)
    {
        href = string.Empty;

        if (index >= endExclusive)
        {
            return false;
        }

        var cssSpan = cssText.AsSpan(0, endExclusive);
        var current = cssText[index];
        if (current is '\'' or '"')
        {
            return TryReadQuotedValue(cssText, ref index, endExclusive, current, out href);
        }

        if (!cssSpan.Slice(index).StartsWith(UrlKeyword.AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        var boundaryIndex = index + UrlKeyword.Length;
        if (boundaryIndex < endExclusive && IsCssIdentifierCharacter(cssText[boundaryIndex]))
        {
            return false;
        }

        index = boundaryIndex;
        SkipWhitespaceAndComments(cssSpan, ref index);

        if (index >= endExclusive || cssText[index] != '(')
        {
            return false;
        }

        index++;
        SkipWhitespaceAndComments(cssSpan, ref index);

        if (index >= endExclusive)
        {
            return false;
        }

        if (cssText[index] is '\'' or '"')
        {
            var delimiter = cssText[index];
            if (!TryReadQuotedValue(cssText, ref index, endExclusive, delimiter, out href))
            {
                return false;
            }
        }
        else
        {
            var hrefStart = index;

            while (index < endExclusive && cssText[index] != ')')
            {
                if (TrySkipComment(cssSpan, ref index))
                {
                    continue;
                }

                index++;
            }

            href = TrimWhitespace(cssText.AsSpan(hrefStart, index - hrefStart)).ToString();
        }

        SkipWhitespaceAndComments(cssSpan, ref index);

        if (index >= endExclusive || cssText[index] != ')')
        {
            return false;
        }

        index++;
        return !string.IsNullOrWhiteSpace(href);
    }

    private static bool TryReadQuotedValue(string cssText, ref int index, int endExclusive, char delimiter, out string value)
    {
        value = string.Empty;

        if (index >= endExclusive || cssText[index] != delimiter)
        {
            return false;
        }

        index++;
        var start = index;
        StringBuilder? builder = null;

        while (index < endExclusive)
        {
            var current = cssText[index];
            if (current == '\\')
            {
                builder ??= new StringBuilder(endExclusive - start);
                builder.Append(cssText, start, index - start);
                index++;

                if (index >= endExclusive)
                {
                    return false;
                }

                builder.Append(cssText[index]);
                index++;
                start = index;
                continue;
            }

            if (current == delimiter)
            {
                if (builder is null)
                {
                    value = cssText.Substring(start, index - start);
                }
                else
                {
                    builder.Append(cssText, start, index - start);
                    value = builder.ToString();
                }

                index++;
                return true;
            }

            index++;
        }

        return false;
    }

    private static void AppendStatement(StringBuilder builder, string cssText, CssStatement statement)
    {
        if (statement.Length <= 0)
        {
            return;
        }

        builder.Append(cssText, statement.Start, statement.Length);
        builder.AppendLine();
    }

    private static void SkipWhitespaceAndComments(ReadOnlySpan<char> cssText, ref int index)
    {
        while (index < cssText.Length)
        {
            if (char.IsWhiteSpace(cssText[index]))
            {
                index++;
                continue;
            }

            if (!TrySkipComment(cssText, ref index))
            {
                break;
            }
        }
    }

    private static bool TrySkipComment(ReadOnlySpan<char> cssText, ref int index)
    {
        if (index + 1 >= cssText.Length || cssText[index] != '/' || cssText[index + 1] != '*')
        {
            return false;
        }

        index += 2;
        while (index + 1 < cssText.Length)
        {
            if (cssText[index] == '*' && cssText[index + 1] == '/')
            {
                index += 2;
                return true;
            }

            index++;
        }

        index = cssText.Length;
        return true;
    }

    private static void SkipQuotedString(ReadOnlySpan<char> cssText, ref int index, char delimiter)
    {
        index++;

        while (index < cssText.Length)
        {
            if (cssText[index] == '\\')
            {
                index = Math.Min(index + 2, cssText.Length);
                continue;
            }

            if (cssText[index] == delimiter)
            {
                index++;
                return;
            }

            index++;
        }
    }

    private static void SkipBlock(string cssText, ref int index)
    {
        var cssSpan = cssText.AsSpan();
        var depth = 1;

        while (index < cssText.Length && depth > 0)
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
                    break;

                case '{':
                    depth++;
                    index++;
                    break;

                case '}':
                    depth--;
                    index++;
                    break;

                default:
                    index++;
                    break;
            }
        }
    }

    private static bool ConsumeLeadingKeyword(ref ReadOnlySpan<char> value, string keyword)
    {
        value = TrimWhitespace(value);
        if (value.Length <= keyword.Length ||
            !value.StartsWith(keyword.AsSpan(), StringComparison.OrdinalIgnoreCase) ||
            !char.IsWhiteSpace(value[keyword.Length]))
        {
            return false;
        }

        value = TrimStartWhitespace(value.Slice(keyword.Length));
        return true;
    }

    private static ReadOnlySpan<char> TrimWhitespace(ReadOnlySpan<char> value)
    {
        return TrimEndWhitespace(TrimStartWhitespace(value));
    }

    private static ReadOnlySpan<char> TrimStartWhitespace(ReadOnlySpan<char> value)
    {
        var start = 0;
        while (start < value.Length && char.IsWhiteSpace(value[start]))
        {
            start++;
        }

        return value.Slice(start);
    }

    private static ReadOnlySpan<char> TrimEndWhitespace(ReadOnlySpan<char> value)
    {
        var end = value.Length;
        while (end > 0 && char.IsWhiteSpace(value[end - 1]))
        {
            end--;
        }

        return value.Slice(0, end);
    }

    private static bool IsAsciiLetter(char value, char expectedLower)
    {
        return value == expectedLower || value == char.ToUpperInvariant(expectedLower);
    }

    private static int SaturatingAddCapacity(int currentCapacity, int additionalCapacity)
    {
        if (additionalCapacity <= 0)
        {
            return currentCapacity;
        }

        return currentCapacity >= MaxStringBuilderCapacity - additionalCapacity
            ? MaxStringBuilderCapacity
            : currentCapacity + additionalCapacity;
    }

    private static bool IsCssIdentifierCharacter(char value)
    {
        return char.IsLetterOrDigit(value) || value is '-' or '_';
    }

    private static CssMediaContext ResolveMediaContext(SvgDocument svgDocument)
    {
        var viewBox = svgDocument.ViewBox;
        var viewBoxWidth = viewBox.Width > 0d ? viewBox.Width : 0d;
        var viewBoxHeight = viewBox.Height > 0d ? viewBox.Height : 0d;

        // The loader does not know the eventual host control size yet, so the best available media
        // context is the SVG's own declared viewport. Prefer explicit root width/height, then the
        // intrinsic viewBox dimensions, and only then fall back to the historical standalone W3C
        // harness size.
        var widthPixels = ResolveViewportDimension(
            svgDocument,
            svgDocument.Width,
            svgDocument.Attributes.ContainsKey("width"),
            viewBoxWidth,
            StaticScreenWidthPixels);
        var heightPixels = ResolveViewportDimension(
            svgDocument,
            svgDocument.Height,
            svgDocument.Attributes.ContainsKey("height"),
            viewBoxHeight,
            StaticScreenHeightPixels);

        return new CssMediaContext(widthPixels, heightPixels);
    }

    private static double ResolveViewportDimension(
        SvgDocument svgDocument,
        SvgUnit dimension,
        bool hasExplicitDimension,
        double intrinsicPixels,
        double fallbackPixels)
    {
        if (!hasExplicitDimension && intrinsicPixels > 0d)
        {
            return intrinsicPixels;
        }

        if (TryResolveAbsolutePixels(svgDocument, dimension, out var absolutePixels))
        {
            return absolutePixels;
        }

        if (dimension.Type == SvgUnitType.Percentage)
        {
            var basePixels = intrinsicPixels > 0d ? intrinsicPixels : fallbackPixels;
            return basePixels * dimension.Value / 100d;
        }

        return intrinsicPixels > 0d ? intrinsicPixels : fallbackPixels;
    }

    private static bool TryResolveAbsolutePixels(SvgDocument svgDocument, SvgUnit dimension, out double pixels)
    {
        pixels = dimension.Value;

        switch (dimension.Type)
        {
            case SvgUnitType.Pixel:
            case SvgUnitType.User:
                return true;

            case SvgUnitType.Inch:
                pixels = dimension.Value * svgDocument.Ppi;
                return true;

            case SvgUnitType.Centimeter:
                pixels = dimension.Value / CentimetersPerInch * svgDocument.Ppi;
                return true;

            case SvgUnitType.Millimeter:
                pixels = dimension.Value / MillimetersPerInch * svgDocument.Ppi;
                return true;

            case SvgUnitType.Point:
                pixels = dimension.Value / PointsPerInch * svgDocument.Ppi;
                return true;

            case SvgUnitType.Pica:
                pixels = dimension.Value / PicasPerInch * svgDocument.Ppi;
                return true;

            default:
                pixels = 0d;
                return false;
        }
    }

    internal static SvgCssStyleSource? TryLoadLinkedStylesheet(string? href, Uri? baseUri, SvgDocumentLoadOptions? loadOptions)
    {
        return TryLoadStylesheetResource(href, baseUri, baseUri, loadOptions, SvgExternalResourcePolicy.SameDocumentAndDataOnly, importChain: null);
    }

    private static SvgCssStyleSource? TryLoadImportedStylesheet(string? href, Uri? baseUri, Uri? policyBaseUri, SvgDocumentLoadOptions? loadOptions, HashSet<string> importChain)
    {
        return TryLoadStylesheetResource(href, baseUri, policyBaseUri, loadOptions, SvgExternalResourcePolicy.SameDocumentAndDataOnly, importChain);
    }

    private static SvgCssStyleSource? TryLoadStylesheetResource(
        string? href,
        Uri? baseUri,
        Uri? policyBaseUri,
        SvgDocumentLoadOptions? loadOptions,
        SvgExternalResourcePolicy minimumPolicyForData,
        HashSet<string>? importChain)
    {
        if (string.IsNullOrWhiteSpace(href))
        {
            return null;
        }

        Uri stylesheetUri;
        if (baseUri is { })
        {
            if (!Uri.TryCreate(baseUri, href, out stylesheetUri!))
            {
                return null;
            }
        }
        else if (!Uri.TryCreate(href, UriKind.Absolute, out stylesheetUri!))
        {
            return null;
        }

        if (!AllowsStylesheetResource(stylesheetUri, policyBaseUri, loadOptions, minimumPolicyForData))
        {
            return null;
        }

        if (stylesheetUri.IsAbsoluteUri && stylesheetUri.Scheme.Equals("data", StringComparison.OrdinalIgnoreCase))
        {
            return TryLoadDataStylesheet(stylesheetUri, importChain);
        }

        // Keep non-data stylesheet resolution intentionally conservative: only file-backed resources
        // relative to the current SVG/CSS source are loaded here. That matches the scenarios
        // exercised by the W3C fixtures and avoids inventing new network/resource-loading behavior
        // in Svg.Skia.
        if (!stylesheetUri.IsFile)
        {
            return null;
        }

        // Cycle protection is scoped to the currently expanding import chain so repeated imports in
        // separate top-level <style> blocks still participate in cascade order like they do in a
        // browser.
        if (!TryEnterImportChain(importChain, stylesheetUri))
        {
            return null;
        }

        var localPath = stylesheetUri.LocalPath;
        if (!File.Exists(localPath))
        {
            importChain?.Remove(stylesheetUri.AbsoluteUri);
            return null;
        }

        try
        {
            return new SvgCssStyleSource(File.ReadAllText(localPath), stylesheetUri);
        }
        catch (Exception ex) when (ex is IOException or UnauthorizedAccessException or NotSupportedException or System.Security.SecurityException)
        {
            importChain?.Remove(stylesheetUri.AbsoluteUri);
            return null;
        }
    }

    private static SvgCssStyleSource? TryLoadDataStylesheet(Uri stylesheetUri, HashSet<string>? importChain)
    {
        if (!TryEnterImportChain(importChain, stylesheetUri))
        {
            return null;
        }

        var loaded = false;
        try
        {
            loaded = TryReadDataStylesheet(stylesheetUri.OriginalString, out var css);
            return loaded ? new SvgCssStyleSource(css, stylesheetUri) : null;
        }
        finally
        {
            if (!loaded)
            {
                importChain?.Remove(stylesheetUri.AbsoluteUri);
            }
        }
    }

    private static bool TryEnterImportChain(HashSet<string>? importChain, Uri stylesheetUri)
    {
        if (importChain is null)
        {
            return true;
        }

        var key = stylesheetUri.AbsoluteUri;
        if (importChain.Contains(key))
        {
            return false;
        }

        SvgProcessingLimits.CheckDepth(importChain.Count + 1, SvgProcessingLimits.MaximumCssImportDepth, "CSS import depth");
        return importChain.Add(key);
    }
}
