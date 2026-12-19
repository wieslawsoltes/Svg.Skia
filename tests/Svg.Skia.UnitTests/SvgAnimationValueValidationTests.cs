using System;
using Svg.Model.Services;
using Xunit;

namespace Svg.Skia.UnitTests;

// SVG 1.1 19.2.9 (animate.ValueAttributes#1-#9) and 19.2.12 (animate.AnimateMotionElement#2/#3):
// an animation whose keyTimes, keySplines or keyPoints are in error is disabled. Expected values were
// verified against Chrome (the base value x=3 stays in effect for the invalid cases).
public class SvgAnimationValueValidationTests
{
    [Theory]
    [InlineData("values=\"0;10;20\" keyTimes=\"0;0.5\"")]
    [InlineData("values=\"0;10;20\" keyTimes=\"0;0.8;0.5\"")]
    [InlineData("values=\"0;10;20\" keyTimes=\"0.1;0.5;1\"")]
    [InlineData("values=\"0;10;20\" keyTimes=\"0;0.5;0.9\"")]
    [InlineData("values=\"0;10;20\" keyTimes=\"0;0.5;1.5\"")]
    [InlineData("values=\"0;10\" keyTimes=\"0;1\" calcMode=\"spline\" keySplines=\"0 0 2 1\"")]
    [InlineData("values=\"0;10;20\" keyTimes=\"0;0.5;1\" calcMode=\"spline\" keySplines=\"0 0 1 1\"")]
    [InlineData("values=\"0;10\" calcMode=\"spline\"")]
    [InlineData("from=\"0\" to=\"10\" keyTimes=\"0;0.5;1\"")]
    [InlineData("values=\"0;10;20\" calcMode=\"discrete\" keyTimes=\"0.2;0.5;1\"")]
    public void InvalidKeyTimesOrSplines_DisableTheAnimation(string attributes)
    {
        foreach (var seconds in new[] { 0d, 0.5d, 2d })
        {
            Assert.Equal(3f, SampleX(attributes, seconds), 3);
        }
    }

    [Theory]
    [InlineData("values=\"0;10;20\" keyTimes=\"0;0.8;1\"", 6.25f)]
    [InlineData("values=\"0;10\" keyTimes=\"0;1\" calcMode=\"spline\" keySplines=\"0 0 1 1\"", 5f)]
    [InlineData("values=\"0;10;20\" calcMode=\"discrete\" keyTimes=\"0;0.4;0.9\"", 10f)]
    [InlineData("values=\"0;10;20\" calcMode=\"paced\" keyTimes=\"0.3;0.1\"", 10f)]
    public void ValidKeyTimesAndSplines_Animate(string attributes, float expectedAtHalfSecond)
    {
        Assert.Equal(expectedAtHalfSecond, SampleX(attributes, 0.5d), 2);
    }

    private static float SampleX(string attributes, double seconds)
    {
        var document = SvgService.FromSvg(
            "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"40\" height=\"40\">" +
            "<rect id=\"r\" x=\"3\" y=\"0\" width=\"4\" height=\"4\">" +
            $"<animate attributeName=\"x\" {attributes} dur=\"1s\" fill=\"freeze\" /></rect></svg>");
        Assert.NotNull(document);
        using var controller = new SvgAnimationController(document!);
        var animated = controller.CreateAnimatedDocument(TimeSpan.FromSeconds(seconds));
        return animated.GetElementById<SvgRectangle>("r")!.X.Value;
    }
}
