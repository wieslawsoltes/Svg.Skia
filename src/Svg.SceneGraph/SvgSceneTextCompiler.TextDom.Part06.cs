using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{

    private static SKRect ExpandTextBoundsWithHorizontalAdvanceBox(SKRect bounds, float originX, float advance)
    {
        if (!IsValidPositiveAdvance(Math.Abs(advance)))
        {
            return bounds;
        }

        var advanceEnd = originX + advance;
        var left = Math.Min(originX, advanceEnd);
        var right = Math.Max(originX, advanceEnd);
        return new SKRect(
            Math.Min(bounds.Left, left),
            bounds.Top,
            Math.Max(bounds.Right, right),
            bounds.Bottom);
    }
}
