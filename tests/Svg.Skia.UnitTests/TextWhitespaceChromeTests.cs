using System.Collections.Generic;
using ShimSkiaSharp;
using Xunit;

namespace Svg.Skia.UnitTests;

// White space across element boundaries, each case compared with Chrome by screenshot: consecutive spaces collapse
// across tspans, a tspan's leading space is kept unless a space precedes it (absolute or relative positioning does not
// trim it), and only white space at the very end of the text element is dropped.
public class TextWhitespaceChromeTests
{
    private static List<string> DrawnText(string content)
    {
        using var svg = new SKSvg();
        svg.FromSvg($"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"200\" height=\"60\"><text x=\"10\" y=\"40\" font-size=\"30\">{content}</text></svg>");
        var texts = new List<string>();
        Collect(svg.Model, texts);
        return texts;
    }

    private static void Collect(SKPicture? picture, List<string> texts)
    {
        if (picture?.Commands is null)
        {
            return;
        }

        foreach (var command in picture.Commands)
        {
            switch (command)
            {
                case DrawTextCanvasCommand text:
                    texts.Add(text.Text);
                    break;
                case DrawTextBlobCanvasCommand blob when blob.TextBlob?.Text is { } blobText:
                    texts.Add(blobText);
                    break;
                case DrawPictureCanvasCommand nested:
                    Collect(nested.Picture, texts);
                    break;
            }
        }
    }

    [Theory]
    [InlineData("a <tspan fill=\"blue\"> b</tspan>", "a |b")]
    [InlineData("a <tspan dx=\"20\" fill=\"blue\"> b</tspan>", "a |b")]
    [InlineData("a <tspan x=\"60\" fill=\"blue\"> b</tspan>", "a |b")]
    [InlineData("a<tspan dx=\"20\" fill=\"blue\"> b</tspan>", "a| b")]
    [InlineData("a<tspan x=\"60\" fill=\"blue\"> b</tspan>", "a| b")]
    [InlineData("a<tspan baseline-shift=\"5\" fill=\"blue\"> b</tspan>", "a| b")]
    [InlineData("a<tspan fill=\"blue\"> b </tspan>c", "a| b |c")]
    [InlineData("<tspan x=\"60\" fill=\"blue\"> b</tspan>", "b")]
    [InlineData("a<tspan fill=\"blue\">b </tspan>  ", "a|b")]
    public void WhitespaceAcrossTspans_MatchesChrome(string content, string expected)
    {
        Assert.Equal(expected, string.Join("|", DrawnText(content)));
    }
}
