#nullable enable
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

/// <summary>
/// Chrome-compatibility CSS pipeline for Svg.Custom.
///
/// The loader's job is to build the SVG DOM and collect raw stylesheet sources. Everything below
/// is CSS policy layered on top of that DOM: selector matching, <c>:link</c> projection for text
/// containers, filtering of non-CSS <c>&lt;style&gt;</c> blocks, and the stricter import/media
/// handling needed to stay aligned with the checked Chrome W3C baselines.
/// </summary>
internal static partial class SvgCssCompatibilityProcessor
{
    // When the SVG does not declare a usable viewport of its own, fall back to the historical
    // standalone capture size used by the checked W3C Chrome overrides.
    private const double StaticScreenWidthPixels = 480d;
    private const double StaticScreenHeightPixels = 360d;
    private const double CentimetersPerInch = 2.54d;
    private const double MillimetersPerInch = 25.4d;
    private const double PointsPerInch = 72d;
    private const double PicasPerInch = 6d;
    private const string CssMimeType = "text/css";
    private const string ImportAtRule = "@import";
    private const string CharsetAtRule = "@charset";
    private const string MediaAtRule = "@media";
    private const string UrlKeyword = "url";
    private const string ScreenMediaType = "screen";
    private const string AllMediaType = "all";
    private const string OnlyKeyword = "only";
    private const string NotKeyword = "not";
    private const string AndKeyword = "and";
    private const string LinkPseudoClass = "link";
    private const string WidthFeature = "width";
    private const string MinWidthFeature = "min-width";
    private const string MaxWidthFeature = "max-width";
    private const string HeightFeature = "height";
    private const string MinHeightFeature = "min-height";
    private const string MaxHeightFeature = "max-height";
    private const string OrientationFeature = "orientation";
    private const string LandscapeOrientation = "landscape";
    private const string PortraitOrientation = "portrait";
    private const int MaxStringBuilderCapacity = int.MaxValue - 1;

    public static void Apply(
        SvgDocument svgDocument,
        IReadOnlyCollection<SvgCssStyleSource> styles,
        SvgElementFactory elementFactory,
        SvgDocumentLoadOptions? loadOptions = null)
    {
        ApplyCore(svgDocument, svgDocument, styles, elementFactory, loadOptions, svgDocument);
    }

    internal static void ApplyScoped(
        SvgElement scopeRoot,
        SvgUse useElement,
        SvgDocument svgDocument,
        IReadOnlyCollection<SvgCssStyleSource> styles,
        SvgElementFactory elementFactory,
        SvgDocumentLoadOptions? loadOptions = null)
    {
        ApplyCore(scopeRoot, svgDocument, styles, elementFactory, loadOptions, documentRootSelectorTarget: null, useElement);
    }

    private static void ApplyCore(
        SvgElement scopeRoot,
        SvgDocument svgDocument,
        IReadOnlyCollection<SvgCssStyleSource> styles,
        SvgElementFactory elementFactory,
        SvgDocumentLoadOptions? loadOptions,
        SvgDocument? documentRootSelectorTarget,
        SvgUse? scopedUseElement = null)
    {
        if (styles.Count == 0)
        {
            return;
        }

        var mediaContext = ResolveMediaContext(svgDocument);

        // Expand valid imports first so the final stylesheet matches browser evaluation order:
        // imported rules are inlined into the aggregate stylesheet before selector matching.
        var cssTotal = ExpandImportedStyles(styles, mediaContext, loadOptions);
        if (string.IsNullOrWhiteSpace(cssTotal))
        {
            return;
        }

        SvgCssInputGuard.ValidateStylesheet(cssTotal);
        var stylesheetParser = new StylesheetParser(true, true, tolerateInvalidValues: true);
        var rootNode = new NonSvgElement();
        var originalScopeParent = scopeRoot.Parent;
        rootNode.Children.Add(scopeRoot);
        if (scopedUseElement is not null)
        {
            // Selectors still match the referenced tree; only inheritance resolves through <use>.
            scopeRoot._parent = originalScopeParent;
        }

        try
        {
            ApplyCustomPropertyRules(cssTotal, svgDocument, rootNode, elementFactory, stylesheetParser, mediaContext, documentRootSelectorTarget);
            ApplyRawSvgStaticPropertyRules(cssTotal, svgDocument, rootNode, elementFactory, stylesheetParser, mediaContext, documentRootSelectorTarget, scopedUseElement, scopeRoot);
            ApplyStyleRules(cssTotal, svgDocument, rootNode, elementFactory, stylesheetParser, mediaContext, documentRootSelectorTarget, scopedUseElement, scopeRoot);
        }
        finally
        {
            // QuerySelectorAll needs a synthetic parent so selectors like :root/descendant matching
            // can traverse from a stable container, but that wrapper must not leak into the live
            // document tree. Animation bindings capture child-index addresses later, and leaving
            // svgDocument.Parent pointing at this temporary node shifts every recorded path by one
            // extra level, which makes CreateAnimatedDocument fail to resolve targets on clones.
            _ = rootNode.Children.Remove(scopeRoot);
            if (scopedUseElement is not null)
            {
                scopeRoot._parent = originalScopeParent;
            }
        }
    }

    internal static bool ShouldApplyMediaForCurrentContext(string? mediaCondition, SvgDocument? svgDocument)
    {
        var mediaContext = svgDocument is null
            ? new CssMediaContext(StaticScreenWidthPixels, StaticScreenHeightPixels)
            : ResolveMediaContext(svgDocument);

        return ShouldApplyMediaForCurrentContext(mediaCondition.AsSpan(), mediaContext);
    }

    private static void ApplyCustomPropertyRules(
        string cssText,
        SvgDocument svgDocument,
        SvgElement rootNode,
        SvgElementFactory elementFactory,
        StylesheetParser stylesheetParser,
        CssMediaContext mediaContext,
        SvgDocument? documentRootSelectorTarget)
    {
        using var processingScope = SvgProcessingLimits.Enter("CSS rule processing");
        var index = 0;
        while (TryReadNextTopLevelStatement(cssText, ref index, out var statement))
        {
            if (statement.Terminator != CssStatementTerminator.Block)
            {
                continue;
            }

            var atRuleKind = GetAtRuleKind(cssText, statement);
            if (atRuleKind == CssAtRuleKind.Media)
            {
                if (TryGetMediaRuleParts(cssText, statement, out var mediaCondition, out var nestedCssText) &&
                    ShouldApplyMediaForCurrentContext(mediaCondition, mediaContext))
                {
                    ApplyCustomPropertyRules(
                        nestedCssText,
                        svgDocument,
                        rootNode,
                        elementFactory,
                        stylesheetParser,
                        mediaContext,
                        documentRootSelectorTarget);
                }

                continue;
            }

            if (atRuleKind != CssAtRuleKind.None ||
                !TryGetStyleRuleParts(cssText, statement, out var selectorText, out var declarationsText))
            {
                continue;
            }

            var declarations = CreateCustomPropertyDeclarations(declarationsText);
            if (declarations.Count == 0)
            {
                continue;
            }

            try
            {
                SvgCssInputGuard.ValidateSelector(selectorText);
                var selectorSheet = stylesheetParser.Parse(selectorText + "{fill:inherit}");
                foreach (var rule in selectorSheet.StyleRules)
                {
                    foreach (var selector in EnumerateSelectorBranches(rule.Selector))
                    {
                        var specificity = selector.GetSpecificity();
                        var elemsToStyle = QuerySelectorAllIncludingSvgRoot(
                            rootNode,
                            selector,
                            GetSelectorText(selector, selectorText),
                            documentRootSelectorTarget,
                            elementFactory);

                        foreach (var elem in elemsToStyle.Distinct())
                        {
                            foreach (var declaration in declarations)
                            {
                                SvgCssVariableResolver.AddCustomProperty(elem, declaration.Name, declaration.Value, specificity);
                            }

                            if (elementFactory.PreserveJavaScriptDomState)
                            {
                                svgDocument.TrackCompatibilityStyleApplication(elem);
                            }
                        }
                    }
                }
            }
            catch (Exception ex) when (ex is not SvgProcessingLimitException)
            {
                Trace.TraceWarning(ex.Message);
            }
        }
    }

    private static void ApplyRawSvgStaticPropertyRules(
        string cssText,
        SvgDocument svgDocument,
        SvgElement rootNode,
        SvgElementFactory elementFactory,
        StylesheetParser stylesheetParser,
        CssMediaContext mediaContext,
        SvgDocument? documentRootSelectorTarget,
        SvgUse? scopedUseElement,
        SvgElement scopedUseChild)
    {
        using var processingScope = SvgProcessingLimits.Enter("CSS rule processing");
        var index = 0;
        while (TryReadNextTopLevelStatement(cssText, ref index, out var statement))
        {
            if (statement.Terminator != CssStatementTerminator.Block)
            {
                continue;
            }

            var atRuleKind = GetAtRuleKind(cssText, statement);
            if (atRuleKind == CssAtRuleKind.Media)
            {
                if (TryGetMediaRuleParts(cssText, statement, out var mediaCondition, out var nestedCssText) &&
                    ShouldApplyMediaForCurrentContext(mediaCondition, mediaContext))
                {
                    ApplyRawSvgStaticPropertyRules(
                        nestedCssText,
                        svgDocument,
                        rootNode,
                        elementFactory,
                        stylesheetParser,
                        mediaContext,
                        documentRootSelectorTarget,
                        scopedUseElement,
                        scopedUseChild);
                }

                continue;
            }

            if (atRuleKind != CssAtRuleKind.None ||
                !TryGetStyleRuleParts(cssText, statement, out var selectorText, out var declarationsText))
            {
                continue;
            }

            var declarations = CreateRawSvgStaticPropertyDeclarations(declarationsText);
            if (declarations.Count == 0)
            {
                continue;
            }

            try
            {
                SvgCssInputGuard.ValidateSelector(selectorText);
                var selectorSheet = stylesheetParser.Parse(selectorText + "{fill:inherit}");
                foreach (var rule in selectorSheet.StyleRules)
                {
                    foreach (var selector in EnumerateSelectorBranches(rule.Selector))
                    {
                        var specificity = selector.GetSpecificity();
                        var elemsToStyle = QuerySelectorAllIncludingSvgRoot(
                            rootNode,
                            selector,
                            GetSelectorText(selector, selectorText),
                            documentRootSelectorTarget,
                            elementFactory);

                        foreach (var elem in elemsToStyle.Distinct().ToArray())
                        {
                            WithUseInstanceParent(scopedUseChild, scopedUseElement, () =>
                            {
                                foreach (var declaration in declarations)
                                {
                                    ApplyDeclaration(elem, declaration, specificity);
                                }

                                if (elementFactory.PreserveJavaScriptDomState)
                                {
                                    svgDocument.TrackCompatibilityStyleApplication(elem);
                                }
                            });
                        }
                    }
                }
            }
            catch (Exception ex) when (ex is not SvgProcessingLimitException)
            {
                Trace.TraceWarning(ex.Message);
            }
        }
    }

    private static void ApplyStyleRules(
        string cssText,
        SvgDocument svgDocument,
        SvgElement rootNode,
        SvgElementFactory elementFactory,
        StylesheetParser stylesheetParser,
        CssMediaContext mediaContext,
        SvgDocument? documentRootSelectorTarget,
        SvgUse? scopedUseElement,
        SvgElement scopedUseChild)
    {
        using var processingScope = SvgProcessingLimits.Enter("CSS rule processing");
        var index = 0;
        while (TryReadNextTopLevelStatement(cssText, ref index, out var statement))
        {
            if (statement.Terminator != CssStatementTerminator.Block)
            {
                continue;
            }

            var atRuleKind = GetAtRuleKind(cssText, statement);
            if (atRuleKind == CssAtRuleKind.Media)
            {
                if (TryGetMediaRuleParts(cssText, statement, out var mediaCondition, out var nestedCssText) &&
                    ShouldApplyMediaForCurrentContext(mediaCondition, mediaContext))
                {
                    ApplyStyleRules(
                        nestedCssText,
                        svgDocument,
                        rootNode,
                        elementFactory,
                        stylesheetParser,
                        mediaContext,
                        documentRootSelectorTarget,
                        scopedUseElement,
                        scopedUseChild);
                }

                continue;
            }

            if (atRuleKind != CssAtRuleKind.None ||
                !TryGetStyleRuleParts(cssText, statement, out var selectorText, out var declarationsText))
            {
                continue;
            }

            try
            {
                SvgCssInputGuard.ValidateSelector(selectorText);
                var selectorSheet = stylesheetParser.Parse(selectorText + "{" + declarationsText + "}");
                foreach (var rule in selectorSheet.StyleRules)
                {
                    var declarations = CreateAppliedDeclarations(rule);
                    if (declarations.Count == 0)
                    {
                        continue;
                    }

                    foreach (var selector in EnumerateSelectorBranches(rule.Selector))
                    {
                        var specificity = selector.GetSpecificity();
                        var projectsLinkStylesToText = ContainsLinkPseudoClass(selector);
                        var elemsToStyle = QuerySelectorAllIncludingSvgRoot(
                            rootNode,
                            selector,
                            GetSelectorText(selector, rule.SelectorText),
                            documentRootSelectorTarget,
                            elementFactory);

                        foreach (var elem in elemsToStyle.Distinct().ToArray())
                        {
                            WithUseInstanceParent(scopedUseChild, scopedUseElement, () =>
                            {
                                SvgTextBase? textContainer = null;
                                var projectsToTextContainer = projectsLinkStylesToText &&
                                                              TryGetLinkTextContainer(elem, out textContainer);

                                foreach (var declaration in declarations)
                                {
                                    ApplyDeclaration(elem, declaration, specificity);

                                    if (projectsToTextContainer)
                                    {
                                        ApplyDeclaration(textContainer!, declaration, specificity);
                                    }
                                }

                                if (elementFactory.PreserveJavaScriptDomState)
                                {
                                    svgDocument.TrackCompatibilityStyleApplication(elem);
                                    if (projectsToTextContainer)
                                    {
                                        svgDocument.TrackCompatibilityStyleApplication(textContainer!);
                                    }
                                }
                            });
                        }
                    }
                }
            }
            catch (Exception ex) when (ex is not SvgProcessingLimitException)
            {
                Trace.TraceWarning(ex.Message);
            }
        }
    }

    private static List<AppliedDeclaration> CreateAppliedDeclarations(IStyleRule rule)
    {
        var result = new List<AppliedDeclaration>();
        foreach (var declaration in rule.Style)
        {
            if (string.IsNullOrWhiteSpace(declaration.Original))
            {
                continue;
            }

            result.Add(new AppliedDeclaration(declaration.Name, declaration.Original, declaration.IsImportant));
        }

        return result;
    }

    private static IEnumerable<ISelector> EnumerateSelectorBranches(ISelector selector)
    {
        if (selector is ListSelector listSelector)
        {
            foreach (var branch in listSelector)
            {
                yield return branch;
            }

            yield break;
        }

        yield return selector;
    }

    private static IEnumerable<SvgElement> QuerySelectorAllIncludingSvgRoot(
        SvgElement rootNode,
        ISelector selector,
        string selectorText,
        SvgDocument? svgDocument,
        SvgElementFactory elementFactory)
    {
        var elemsToStyle = rootNode.QuerySelectorAll(selector, elementFactory);
        if (svgDocument is not null && SelectorListMatchesSvgRoot(selectorText, svgDocument))
        {
            elemsToStyle = elemsToStyle.Concat(new[] { svgDocument });
        }

        return elemsToStyle;
    }

    private static void WithUseInstanceParent(SvgElement scopedUseChild, SvgUse? scopedUseElement, Action action)
    {
        if (scopedUseElement is null)
        {
            action();
            return;
        }

        var originalParent = scopedUseChild.Parent;
        try
        {
            scopedUseChild._parent = scopedUseElement;
            action();
        }
        finally
        {
            scopedUseChild._parent = originalParent;
        }
    }

    private static string GetSelectorText(ISelector selector, string fallback)
    {
        return !string.IsNullOrWhiteSpace(selector.Text)
            ? selector.Text
            : fallback;
    }

    private static bool SelectorListMatchesSvgRoot(string selectorText, SvgDocument svgDocument)
    {
        var segmentStart = 0;
        var index = 0;
        var parenthesisDepth = 0;

        while (index < selectorText.Length)
        {
            var current = selectorText[index];
            switch (current)
            {
                case '\'':
                case '"':
                    SkipQuotedString(selectorText.AsSpan(), ref index, current);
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
                    if (SelectorSegmentMatchesSvgRoot(
                            selectorText.AsSpan(segmentStart, index - segmentStart),
                            svgDocument))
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

        return SelectorSegmentMatchesSvgRoot(
            selectorText.AsSpan(segmentStart),
            svgDocument);
    }

    private static bool SelectorSegmentMatchesSvgRoot(
        ReadOnlySpan<char> selector,
        SvgDocument svgDocument)
    {
        var trimmed = TrimWhitespace(selector);
        if (trimmed.Equals("svg".AsSpan(), StringComparison.OrdinalIgnoreCase) ||
            trimmed.Equals(":root".AsSpan(), StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        return (TryGetSvgRootSelectorSuffix(trimmed, "svg", out var suffix) ||
                TryGetSvgRootSelectorSuffix(trimmed, ":root", out suffix)) &&
               SvgRootSelectorSuffixMatches(svgDocument, suffix);
    }

}

internal sealed class SvgCssStyleSource
{
    public SvgCssStyleSource(string content, Uri? baseUri)
    {
        Content = content;
        BaseUri = baseUri;
    }

    // The raw stylesheet text collected from a <style> element, SvgOptions.Css, or an imported
    // external file.
    public string Content { get; }

    // The URI that relative URLs inside Content should resolve against.
    public Uri? BaseUri { get; }
}
