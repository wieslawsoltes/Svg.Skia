using System;
using System.Collections.Generic;
using System.Globalization;
using Svg;

namespace Svg.Skia;

/// <summary>
/// SVG 1.1 19.2.9 / SMIL 2.1 animation-value validation (animate.ValueAttributes#1–#9,
/// animate.AnimateMotionElement#2–#3). An animation whose keyTimes, keySplines or keyPoints are in
/// error is disabled: it contributes no value, as in browsers.
/// </summary>
internal static class SvgAnimationValueValidation
{
    private static readonly char[] s_splineSeparators = { ' ', ',', '\t', '\r', '\n' };

    /// <summary>
    /// Validates keyTimes and keySplines for an animation with <paramref name="valueCount"/> values
    /// (2 for from/to/by animations).
    /// </summary>
    internal static bool AreKeyTimesAndSplinesValid(
        SvgAnimationCalcMode calcMode,
        int valueCount,
        IList<float>? keyTimes,
        string? keySplines)
    {
        var hasKeyTimes = keyTimes is { Count: > 0 };
        if (hasKeyTimes && calcMode != SvgAnimationCalcMode.Paced &&
            !AreKeyTimesValid(calcMode, valueCount, keyTimes!))
        {
            return false;
        }

        if (calcMode == SvgAnimationCalcMode.Spline)
        {
            var intervals = (hasKeyTimes ? keyTimes!.Count : valueCount) - 1;
            return AreKeySplinesValid(keySplines, intervals);
        }

        return true;
    }

    /// <summary>
    /// keyTimes: exactly one value per animation value, each in [0, 1] and non-decreasing; linear and
    /// spline animations start at 0 and end at 1, discrete animations start at 0.
    /// </summary>
    internal static bool AreKeyTimesValid(SvgAnimationCalcMode calcMode, int valueCount, IList<float> keyTimes)
    {
        if (keyTimes.Count != valueCount)
        {
            return false;
        }

        for (var i = 0; i < keyTimes.Count; i++)
        {
            var t = keyTimes[i];
            if (!(t >= 0f && t <= 1f) || (i > 0 && t < keyTimes[i - 1]))
            {
                return false;
            }
        }

        if (keyTimes[0] != 0f)
        {
            return false;
        }

        return calcMode == SvgAnimationCalcMode.Discrete || keyTimes[keyTimes.Count - 1] == 1f;
    }

    /// <summary>
    /// keySplines: exactly one set of four control values per interval, each in [0, 1].
    /// </summary>
    internal static bool AreKeySplinesValid(string? keySplines, int intervals)
    {
        if (intervals < 1 || string.IsNullOrWhiteSpace(keySplines))
        {
            return false;
        }

        var sets = keySplines!.Split(';');
        var count = 0;
        for (var i = 0; i < sets.Length; i++)
        {
            var set = sets[i].Trim();
            if (set.Length == 0)
            {
                // A single trailing separator is tolerated, as in browsers.
                if (i == sets.Length - 1)
                {
                    continue;
                }

                return false;
            }

            var parts = set.Split(s_splineSeparators, StringSplitOptions.RemoveEmptyEntries);
            if (parts.Length != 4)
            {
                return false;
            }

            foreach (var part in parts)
            {
                if (!double.TryParse(part, NumberStyles.Float, CultureInfo.InvariantCulture, out var v) || !(v >= 0d && v <= 1d))
                {
                    return false;
                }
            }

            count++;
        }

        return count == intervals;
    }

    /// <summary>
    /// keyPoints (animateMotion): keyTimes must be given with exactly as many values, and every key
    /// point lies in [0, 1].
    /// </summary>
    internal static bool AreKeyPointsValid(IList<float>? keyPoints, IList<float>? keyTimes)
    {
        if (keyPoints is not { Count: > 0 })
        {
            return true;
        }

        if (keyTimes is null || keyTimes.Count != keyPoints.Count)
        {
            return false;
        }

        for (var i = 0; i < keyPoints.Count; i++)
        {
            if (!(keyPoints[i] >= 0f && keyPoints[i] <= 1f))
            {
                return false;
            }
        }

        return true;
    }
}
