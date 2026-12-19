using System;
using System.Collections.Generic;
using SkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// SVG 1.1 "error processing" sentences (#636): browsers no longer stop rendering at an element in
// error. Each case was rendered in Chrome over HTTP; the expected green-ink bounding box below is
// Chrome's, and the blue marker drawn after the erroneous content must still render. Svg.Skia
// matches Chrome: the erroneous part is skipped or ignored and the rest of the document renders.
// Mirrored by formal/SvgSkiaLean/Src/SvgSceneGraph/SvgSceneErrorRecovery.lean,
// SvgSceneUseNonPositiveSize.lean and Src/SvgCustom/Animation/SvgAnimationTargetResolution.lean.
public class SpecBatch8Tests
{
    private static readonly Dictionary<string, string> s_bodies = new()
    {
        ["after-error"] = @"<rect width=""-10"" height=""50"" fill=""red""/><circle cx=""25"" cy=""25"" r=""20"" fill=""lime""/><path d=""M0 60 L 30 60 L"" stroke=""lime"" stroke-width=""4""/><rect x=""40"" y=""55"" width=""20"" height=""10"" fill=""lime""/>",
        ["animate-nonanimatable"] = @"<rect id=""r"" width=""50"" height=""50"" fill=""lime""><set attributeName=""id"" to=""zz"" dur=""10s""/></rect><style>#zz{fill:red}</style>",
        ["blur-negative"] = @"<filter id=""f""><feGaussianBlur stdDeviation=""-3""/></filter><rect x=""10"" y=""10"" width=""40"" height=""40"" fill=""lime"" filter=""url(#f)""/>",
        ["fo-negative"] = @"<rect width=""50"" height=""50"" fill=""lime""/><foreignObject width=""-50"" height=""50""><div xmlns=""http://www.w3.org/1999/xhtml"" style=""background:red;width:50px;height:50px""></div></foreignObject>",
        ["mask-missing"] = @"<rect width=""50"" height=""50"" fill=""lime"" mask=""url(#nope)""/>",
        ["mask-notmask"] = @"<linearGradient id=""g""/><rect width=""50"" height=""50"" fill=""lime"" mask=""url(#g)""/>",
        ["morph-negative"] = @"<filter id=""f""><feMorphology operator=""dilate"" radius=""-3""/></filter><rect x=""10"" y=""10"" width=""40"" height=""40"" fill=""lime"" filter=""url(#f)""/>",
        ["pathlength-negative"] = @"<path d=""M0 25 H100"" stroke=""lime"" stroke-width=""10"" stroke-dasharray=""10 10"" pathLength=""-5""/>",
        ["prim-negative"] = @"<filter id=""f""><feFlood flood-color=""red"" width=""-10"" height=""20""/><feOffset dx=""5"" in=""SourceGraphic""/></filter><rect width=""50"" height=""50"" fill=""lime"" filter=""url(#f)""/>",
        ["svg-negative"] = @"<svg width=""-50"" height=""50""><rect width=""40"" height=""40"" fill=""lime""/></svg>",
        ["target-external"] = @"<rect id=""r"" width=""50"" height=""50"" fill=""lime""/><set xlink:href=""other.svg#r"" attributeName=""fill"" to=""red"" dur=""10s""/>",
        ["target-missing"] = @"<rect id=""r"" width=""50"" height=""50"" fill=""lime""/><set xlink:href=""#nope"" attributeName=""fill"" to=""red"" dur=""10s""/>",
        ["target-unsuitable"] = @"<rect id=""r"" width=""50"" height=""50"" fill=""lime""/><linearGradient id=""g""/><animateMotion xlink:href=""#g"" to=""40,40"" dur=""10s"" fill=""freeze""/>",
        ["textlength-negative"] = @"<text x=""5"" y=""40"" font-family=""DejaVu Sans"" font-size=""20"" textLength=""-50"" fill=""lime"">Hello</text>",
        ["tspan-textlength-negative"] = @"<text x=""5"" y=""40"" font-family=""DejaVu Sans"" font-size=""20"" fill=""lime""><tspan textLength=""-50"">Hello</tspan></text>",
        ["use-negative"] = @"<symbol id=""s"" viewBox=""0 0 10 10""><rect width=""10"" height=""10"" fill=""lime""/></symbol><use xlink:href=""#s"" width=""-40"" height=""40""/>",
        ["use-rect-negw"] = @"<rect id=""s"" width=""20"" height=""20"" fill=""lime""/><use xlink:href=""#s"" x=""40"" width=""-40"" height=""40""/>",
        ["use-svg-negw"] = @"<svg id=""s"" viewBox=""0 0 10 10"" width=""30"" height=""30""><rect width=""10"" height=""10"" fill=""lime""/></svg><use xlink:href=""#s"" x=""40"" width=""-40"" height=""40""/>",
        ["use-sym-negh"] = @"<symbol id=""s"" viewBox=""0 0 10 10""><rect width=""10"" height=""10"" fill=""lime""/></symbol><use xlink:href=""#s"" width=""40"" height=""-40""/>",
        ["use-sym-negw"] = @"<symbol id=""s"" viewBox=""0 0 10 10""><rect width=""10"" height=""10"" fill=""lime""/></symbol><use xlink:href=""#s"" width=""-40"" height=""40""/>",
        ["use-sym-noviewbox-negw"] = @"<symbol id=""s""><rect width=""10"" height=""10"" fill=""lime""/></symbol><use xlink:href=""#s"" width=""-40"" height=""40""/>",
        ["use-sym-zero"] = @"<symbol id=""s"" viewBox=""0 0 10 10""><rect width=""10"" height=""10"" fill=""lime""/></symbol><use xlink:href=""#s"" width=""0"" height=""40""/>",
    };

    // Green-ink bounding box Chrome produced for each case (null = no green ink).
    public static TheoryData<string, int[]?> Cases => new()
    {
        { "after-error", new[] { 0, 5, 59, 64 } },
        { "animate-nonanimatable", new[] { 0, 0, 49, 49 } },
        { "blur-negative", new[] { 10, 10, 49, 49 } },
        { "fo-negative", new[] { 0, 0, 49, 49 } },
        { "mask-missing", new[] { 0, 0, 49, 49 } },
        { "mask-notmask", new[] { 0, 0, 49, 49 } },
        { "morph-negative", new[] { 10, 10, 49, 49 } },
        { "pathlength-negative", new[] { 0, 20, 89, 29 } },
        { "prim-negative", new[] { 5, 0, 54, 49 } },
        { "svg-negative", null },
        { "target-external", new[] { 0, 0, 49, 49 } },
        { "target-missing", new[] { 0, 0, 49, 49 } },
        { "target-unsuitable", new[] { 0, 0, 49, 49 } },
        { "textlength-negative", new[] { 7, 25, 54, 39 } },
        { "tspan-textlength-negative", new[] { 7, 25, 54, 39 } },
        { "use-negative", null },
        { "use-rect-negw", new[] { 0, 0, 59, 19 } },
        { "use-svg-negw", new[] { 0, 0, 29, 29 } },
        { "use-sym-negh", null },
        { "use-sym-negw", null },
        { "use-sym-noviewbox-negw", null },
        { "use-sym-zero", null },
    };

    private static SKBitmap RenderBody(string body)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"""
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100" height="100">
            {body}
            <rect x="70" y="70" width="25" height="25" fill="blue"/></svg>
            """);
        var bitmap = new SKBitmap(100, 100);
        using var canvas = new SKCanvas(bitmap);
        canvas.Clear(SKColors.Transparent);
        canvas.DrawPicture(svg.Picture!);
        return bitmap;
    }

    private static (int MinX, int MinY, int MaxX, int MaxY) GreenBounds(SKBitmap bitmap)
    {
        int minX = int.MaxValue, minY = int.MaxValue, maxX = -1, maxY = -1;
        for (var y = 0; y < 100; y++)
        {
            for (var x = 0; x < 100; x++)
            {
                var c = bitmap.GetPixel(x, y);
                if (c.Alpha > 128 && c.Green > 128 && c.Blue < 128)
                {
                    minX = Math.Min(minX, x);
                    minY = Math.Min(minY, y);
                    maxX = Math.Max(maxX, x);
                    maxY = Math.Max(maxY, y);
                }
            }
        }

        return (minX, minY, maxX, maxY);
    }

    [Theory]
    [MemberData(nameof(Cases))]
    public void ErroneousContent_RendersLikeChrome(string name, int[]? chromeGreenBounds)
    {
        using var bitmap = RenderBody(s_bodies[name]);

        // Content after the erroneous element still renders.
        Assert.Equal(SKColors.Blue, bitmap.GetPixel(80, 80));

        // Text cases depend on the installed font (Chrome used DejaVu Sans): there, a negative
        // textLength must render exactly like the same text without textLength (Chrome's result).
        if (name.Contains("textlength", StringComparison.Ordinal))
        {
            using var withoutTextLength = RenderBody(s_bodies[name].Replace(" textLength=\"-50\"", string.Empty, StringComparison.Ordinal));
            Assert.Equal(GreenBounds(withoutTextLength), GreenBounds(bitmap));
            return;
        }

        int minX = int.MaxValue, minY = int.MaxValue, maxX = -1, maxY = -1;
        for (var y = 0; y < 100; y++)
        {
            for (var x = 0; x < 100; x++)
            {
                var c = bitmap.GetPixel(x, y);
                if (c.Alpha > 128 && c.Green > 128 && c.Blue < 128)
                {
                    minX = Math.Min(minX, x);
                    minY = Math.Min(minY, y);
                    maxX = Math.Max(maxX, x);
                    maxY = Math.Max(maxY, y);
                }
            }
        }

        if (chromeGreenBounds is null)
        {
            Assert.Equal(-1, maxX);
            return;
        }

        Assert.InRange(minX, chromeGreenBounds[0] - 1, chromeGreenBounds[0] + 1);
        Assert.InRange(minY, chromeGreenBounds[1] - 1, chromeGreenBounds[1] + 1);
        Assert.InRange(maxX, chromeGreenBounds[2] - 1, chromeGreenBounds[2] + 1);
        Assert.InRange(maxY, chromeGreenBounds[3] - 1, chromeGreenBounds[3] + 1);
    }

    // implnote.ErrorProcessing#3 (#636): Chrome keeps animations running after an element in
    // error (the set still turns the rect green); so does Svg.Skia.
    [Fact]
    public void AnimationsKeepRunningAfterAnErroneousElement()
    {
        using var svg = new SKSvg();
        svg.FromSvg("""
            <svg xmlns="http://www.w3.org/2000/svg" width="100" height="100">
              <rect width="-10" height="10" fill="red"/>
              <rect width="50" height="50" fill="red"><set attributeName="fill" to="lime" dur="100s"/></rect>
            </svg>
            """);
        svg.SetAnimationTime(TimeSpan.FromSeconds(1));
        using var bitmap = new SKBitmap(100, 100);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        Assert.Equal(SKColors.Lime, bitmap.GetPixel(25, 25));
    }

    // animate.TargetAttributes#1 (#623): Chrome resolves a prefixed attributeName against the
    // namespace declarations in scope of the animation element (bar: declared only there), and the
    // set applies; Svg.Skia does the same.
    [Fact]
    public void PrefixedAttributeName_ResolvesInAnimationScope()
    {
        const string lime = "data:image/svg+xml;utf8,&lt;svg xmlns=%22http://www.w3.org/2000/svg%22 width=%2210%22 height=%2210%22>&lt;rect width=%2210%22 height=%2210%22 fill=%22lime%22/>&lt;/svg>";
        const string red = "data:image/svg+xml;utf8,&lt;svg xmlns=%22http://www.w3.org/2000/svg%22 width=%2210%22 height=%2210%22>&lt;rect width=%2210%22 height=%2210%22 fill=%22red%22/>&lt;/svg>";
        using var svg = new SKSvg();
        svg.FromSvg($"""
            <svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="100" height="100">
              <g xmlns:foo="http://www.w3.org/1999/xlink"><image id="i" width="50" height="50" xlink:href="{red}"/></g>
              <set xmlns:bar="http://www.w3.org/1999/xlink" xlink:href="#i" attributeName="bar:href" to="{lime}" dur="100s"/>
            </svg>
            """);
        svg.SetAnimationTime(TimeSpan.FromSeconds(1));
        using var bitmap = new SKBitmap(100, 100);
        using (var canvas = new SKCanvas(bitmap))
        {
            canvas.Clear(SKColors.Transparent);
            canvas.DrawPicture(svg.Picture!);
        }

        Assert.Equal(SKColors.Lime, bitmap.GetPixel(25, 25));
    }
}
