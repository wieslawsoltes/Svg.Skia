// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;

namespace ShimSkiaSharp;

public readonly struct SKColorF
{
    public float Red { get; }
    public float Green { get; }
    public float Blue { get; }
    public float Alpha { get; }

    public static readonly SKColorF Empty = default;

    public SKColorF(float red, float green, float blue, float alpha)
    {
        Red = red;
        Green = green;
        Blue = blue;
        Alpha = alpha;
    }

    /// <summary>
    /// Converts to 8-bit channels like Skia's <c>SkColor4f::toSkColor</c>: each channel is clamped to
    /// [0, 1] (NaN becomes 0) and rounded to the nearest byte, so 0.5 becomes 128 and 1.2 becomes 255.
    /// </summary>
    public static implicit operator SKColor(SKColorF color)
    {
        return new(
            ToByte(color.Red),
            ToByte(color.Green),
            ToByte(color.Blue),
            ToByte(color.Alpha));
    }

    internal static byte ToByte(float channel)
    {
        if (!(channel > 0f))
        {
            return 0;
        }

        if (channel >= 1f)
        {
            return 255;
        }

        return (byte)(int)Math.Floor(channel * 255f + 0.5f);
    }

    public override string ToString()
        => FormattableString.Invariant($"{Red}, {Green}, {Blue}, {Alpha}");
}
