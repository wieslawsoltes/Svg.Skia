using System;
using System.Collections;
using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Globalization;
using System.Linq;
using System.Runtime.CompilerServices;
using System.Text;
using System.Text.RegularExpressions;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;
using Svg.Pathing;

namespace Svg.Skia;

internal static partial class SvgSceneTextCompiler
{
    private static readonly Regex s_multipleSpaces = new(@" {2,}", RegexOptions.Compiled);
    private static readonly Regex s_numberPrefix = new(@"^[+-]?(?:(?:\d+\.\d*)|(?:\d+)|(?:\.\d+))(?:[eE][+-]?\d+)?", RegexOptions.Compiled);
    private static readonly Regex s_cssUrlReferences = new(@"url\(([^)]*)\)", RegexOptions.IgnoreCase | RegexOptions.Compiled);
    private static readonly ConcurrentDictionary<string, string[]> s_splitCodepointCache = new(StringComparer.Ordinal);
    private static readonly ConditionalWeakTable<IReadOnlyList<string>, SplitCodepointTextCacheEntry> s_splitCodepointTextCache = new();
    private static readonly object s_splitCodepointTextCacheLock = new();
    private static readonly string[] s_asciiCodepointStrings = CreateAsciiCodepointStrings();
    private const int SplitCodepointCacheLimit = 4096;
    private const int MaxEllipseSteps = 128;
    private const int MaxDefaultTextPathCurveSteps = 768;
    private const int MaxTextPathCurveSteps = 8192;
    private const int TextPathGeometryCacheLimit = 256;
    private const int FallbackCodepointCacheLimit = 4096;
    private const int MinCompactPositionedTextRunCodepoints = 24;
    private const float MaxTextPathSamplingScale = 64f;
    private const float TextPathCurveSamplesPerUnit = 192f;
    private const float TextPathTangentEpsilon = 1e-12f;
    private const float FullCircleRadians = 2f * (float)Math.PI;
    private const float SyntheticSmallCapsScale = 0.75f;
    private const float TextLengthTolerance = 1.5f;
    private const string TextDecorationAttributeName = "text-decoration";
    private static readonly object s_textPathGeometryCacheLock = new();
    private static readonly Dictionary<TextPathGeometryCacheKey, TextPathGeometryCacheEntry> s_textPathGeometryCache = new();
    private static readonly Queue<TextPathGeometryCacheKey> s_textPathGeometryCacheOrder = new();
    private static readonly object s_textPathPlannerSampleCacheLock = new();
    private static readonly ConditionalWeakTable<List<PathSample>, TextPathPlannerSampleCacheEntry> s_textPathPlannerSampleCache = new();
    private static readonly ConditionalWeakTable<SvgDocument, FallbackCodepointResolver> s_fallbackCodepointResolvers = new();

    private enum TextPaintPhase
    {
        Fill,
        Stroke,
        Decorations
    }

    private enum InlineSizeFlow
    {
        HorizontalLeftToRight,
        HorizontalRightToLeft,
        VerticalRightToLeftColumns,
        VerticalLeftToRightColumns
    }

    private sealed class SplitCodepointTextCacheEntry
    {
        public SplitCodepointTextCacheEntry(string text)
        {
            Text = text;
        }

        public string Text { get; }
    }

    private readonly record struct SequentialTextRun(SvgTextBase StyleSource, string Text);

    private readonly record struct ShapedSequentialRunSegment(SvgTextBase StyleSource, ushort[] Glyphs, SKPoint[] Points);

    private readonly record struct InlineSizeTextRun(SvgTextBase StyleSource, string Text, float Advance, int SourceCodepointIndex = -1);

    private sealed record MixedScriptSpacingRunLayout(
        string PrefixText,
        float PrefixAdvance,
        float BoundaryAdvance,
        ShapedGlyphRun SuffixGlyphRun,
        SKPaint SuffixPaint,
        float SuffixAdvance,
        string TrailingText,
        float TrailingAdvance,
        float TotalAdvance);

    private readonly record struct InlineSizeTextSegment(InlineSizeTextRun[] Runs, float Advance, bool IsWhitespace, bool ForcesLineBreak);

    private readonly record struct InlineSizeLineBreakOptions(
        bool OverflowWrapAnywhere,
        bool WordBreakBreakAll,
        bool WordBreakKeepAll,
        bool LineBreakAnywhere,
        bool LineBreakLoose,
        bool StrictLineBreak)
    {
        public bool AllowsCharacterBreaks => OverflowWrapAnywhere || WordBreakBreakAll || LineBreakAnywhere;
    }

    private readonly record struct InlineSizeLineAreaFragment(float Start, float End)
    {
        public float InlineSize => Math.Max(0f, End - Start);
    }

    private readonly record struct InlineSizeLineArea(
        float Start,
        float InlineSize,
        float BlockCoordinate,
        InlineSizeLineAreaFragment[]? Fragments = null,
        int InlineProgression = 1);

    private readonly record struct InlineSizeLogicalLine(InlineSizeTextRun[] Runs, float Advance, InlineSizeLineArea Area, int LineIndex);

    private readonly record struct WrappedInlineSizeTextLengthLine(PositionedCodepointRun[] Runs, float StartX, float BaselineY, float Advance);

    private readonly record struct CssCornerRadii(
        float TopLeftX,
        float TopLeftY,
        float TopRightX,
        float TopRightY,
        float BottomRightX,
        float BottomRightY,
        float BottomLeftX,
        float BottomLeftY)
    {
        public bool IsEmpty =>
            TopLeftX <= 0f && TopLeftY <= 0f &&
            TopRightX <= 0f && TopRightY <= 0f &&
            BottomRightX <= 0f && BottomRightY <= 0f &&
            BottomLeftX <= 0f && BottomLeftY <= 0f;
    }

    private readonly record struct InlineSizeTextShape(
        SKRect Bounds,
        PathSample[] Samples,
        float Padding = 0f,
        float Margin = 0f,
        SKPathFillType FillType = SKPathFillType.Winding)
    {
        public SKRect EffectiveBounds
        {
            get
            {
                var inset = Padding - Margin;
                var bounds = new SKRect(
                    Bounds.Left + inset,
                    Bounds.Top + inset,
                    Bounds.Right - inset,
                    Bounds.Bottom - inset);
                return bounds.Right > bounds.Left && bounds.Bottom > bounds.Top
                    ? bounds
                    : SKRect.Empty;
            }
        }

        public List<(float Start, float End)> ResolveHorizontalIntervals(float lineTop, float lineBottom)
        {
            var intervals = new List<(float Start, float End)>();
            var bounds = EffectiveBounds;
            if (bounds.Width <= 0f ||
                bounds.Height <= 0f ||
                lineBottom <= bounds.Top ||
                lineTop >= bounds.Bottom)
            {
                return intervals;
            }

            if (Samples.Length < 2)
            {
                intervals.Add((bounds.Left, bounds.Right));
                return intervals;
            }

            var lineCenterY = Math.Max(bounds.Top, Math.Min(bounds.Bottom, (lineTop + lineBottom) * 0.5f));
            var intersections = new List<(float Coordinate, int WindingDelta)>();
            for (var i = 1; i < Samples.Length; i++)
            {
                if (Samples[i].StartsSubpath)
                {
                    continue;
                }

                var start = Samples[i - 1].Point;
                var end = Samples[i].Point;
                if (Math.Abs(end.Y - start.Y) <= 0.0001f)
                {
                    continue;
                }

                if (!((start.Y <= lineCenterY && end.Y > lineCenterY) ||
                      (end.Y <= lineCenterY && start.Y > lineCenterY)))
                {
                    continue;
                }

                var t = (lineCenterY - start.Y) / (end.Y - start.Y);
                intersections.Add((start.X + ((end.X - start.X) * t), end.Y > start.Y ? 1 : -1));
            }

            intersections.Sort(static (left, right) =>
            {
                var coordinateComparison = left.Coordinate.CompareTo(right.Coordinate);
                return coordinateComparison != 0
                    ? coordinateComparison
                    : left.WindingDelta.CompareTo(right.WindingDelta);
            });
            var edgeInset = Padding - Margin;
            if (FillType == SKPathFillType.EvenOdd)
            {
                for (var i = 0; i + 1 < intersections.Count; i += 2)
                {
                    AddInterval(intersections[i].Coordinate, intersections[i + 1].Coordinate);
                }

                return intervals;
            }

            var winding = 0;
            float? startX = null;
            for (var i = 0; i < intersections.Count; i++)
            {
                var wasInside = winding != 0;
                winding += intersections[i].WindingDelta;
                var isInside = winding != 0;
                if (!wasInside && isInside)
                {
                    startX = intersections[i].Coordinate;
                }
                else if (wasInside && !isInside && startX.HasValue)
                {
                    AddInterval(startX.Value, intersections[i].Coordinate);
                    startX = null;
                }
            }

            void AddInterval(float rawLeft, float rawRight)
            {
                var left = Math.Max(bounds.Left, Math.Min(rawLeft, rawRight) + edgeInset);
                var right = Math.Min(bounds.Right, Math.Max(rawLeft, rawRight) - edgeInset);
                if (right > left + TextLengthTolerance)
                {
                    intervals.Add((left, right));
                }
            }

            return intervals;
        }

        public List<(float Start, float End)> ResolveVerticalIntervals(float lineLeft, float lineRight)
        {
            var intervals = new List<(float Start, float End)>();
            var bounds = EffectiveBounds;
            if (bounds.Width <= 0f ||
                bounds.Height <= 0f ||
                lineRight <= bounds.Left ||
                lineLeft >= bounds.Right)
            {
                return intervals;
            }

            if (Samples.Length < 2)
            {
                intervals.Add((bounds.Top, bounds.Bottom));
                return intervals;
            }

            var lineCenterX = Math.Max(bounds.Left, Math.Min(bounds.Right, (lineLeft + lineRight) * 0.5f));
            var intersections = new List<(float Coordinate, int WindingDelta)>();
            for (var i = 1; i < Samples.Length; i++)
            {
                if (Samples[i].StartsSubpath)
                {
                    continue;
                }

                var start = Samples[i - 1].Point;
                var end = Samples[i].Point;
                if (Math.Abs(end.X - start.X) <= 0.0001f)
                {
                    continue;
                }

                if (!((start.X <= lineCenterX && end.X > lineCenterX) ||
                      (end.X <= lineCenterX && start.X > lineCenterX)))
                {
                    continue;
                }

                var t = (lineCenterX - start.X) / (end.X - start.X);
                intersections.Add((start.Y + ((end.Y - start.Y) * t), end.X > start.X ? 1 : -1));
            }

            intersections.Sort(static (top, bottom) =>
            {
                var coordinateComparison = top.Coordinate.CompareTo(bottom.Coordinate);
                return coordinateComparison != 0
                    ? coordinateComparison
                    : top.WindingDelta.CompareTo(bottom.WindingDelta);
            });
            var edgeInset = Padding - Margin;
            if (FillType == SKPathFillType.EvenOdd)
            {
                for (var i = 0; i + 1 < intersections.Count; i += 2)
                {
                    AddInterval(intersections[i].Coordinate, intersections[i + 1].Coordinate);
                }

                return intervals;
            }

            var winding = 0;
            float? startY = null;
            for (var i = 0; i < intersections.Count; i++)
            {
                var wasInside = winding != 0;
                winding += intersections[i].WindingDelta;
                var isInside = winding != 0;
                if (!wasInside && isInside)
                {
                    startY = intersections[i].Coordinate;
                }
                else if (wasInside && !isInside && startY.HasValue)
                {
                    AddInterval(startY.Value, intersections[i].Coordinate);
                    startY = null;
                }
            }

            void AddInterval(float rawTop, float rawBottom)
            {
                var top = Math.Max(bounds.Top, Math.Min(rawTop, rawBottom) + edgeInset);
                var bottom = Math.Min(bounds.Bottom, Math.Max(rawTop, rawBottom) - edgeInset);
                if (bottom > top + TextLengthTolerance)
                {
                    intervals.Add((top, bottom));
                }
            }

            return intervals;
        }

        public SvgTextLineShape ToTextLineShape()
        {
            var samples = Samples.Length == 0
                ? Array.Empty<SvgTextLineShapeSample>()
                : new SvgTextLineShapeSample[Samples.Length];
            for (var i = 0; i < Samples.Length; i++)
            {
                samples[i] = new SvgTextLineShapeSample(
                    Samples[i].Point,
                    Samples[i].Distance,
                    Samples[i].StartsSubpath,
                    Samples[i].ClosesSubpath);
            }

            return new SvgTextLineShape(Bounds, samples, Padding, Margin, FillType);
        }
    }

    private sealed class InlineSizeTextArea
    {
        public InlineSizeTextArea(
            SKRect bounds,
            InlineSizeTextShape? insideShape,
            InlineSizeTextShape[] subtractShapes,
            bool isShapeInside,
            bool isVertical,
            InlineSizeFlow flow,
            bool isInlineDirectionReversed = false)
            : this(
                bounds,
                insideShape.HasValue ? new[] { insideShape.Value } : Array.Empty<InlineSizeTextShape>(),
                subtractShapes,
                isShapeInside,
                isVertical,
                flow,
                shapeFirstBaselineOffset: 0f,
                isInlineDirectionReversed: isInlineDirectionReversed)
        {
        }

        public InlineSizeTextArea(
            SKRect bounds,
            InlineSizeTextShape[] insideShapes,
            InlineSizeTextShape[] subtractShapes,
            bool isShapeInside,
            bool isVertical,
            InlineSizeFlow flow,
            float shapeFirstBaselineOffset,
            bool isInlineDirectionReversed = false)
        {
            Bounds = bounds;
            InsideShapes = insideShapes;
            SubtractShapes = subtractShapes;
            IsShapeInside = isShapeInside;
            IsVertical = isVertical;
            Flow = flow;
            ShapeFirstBaselineOffset = shapeFirstBaselineOffset;
            _lineAreaProvider = new SvgTextLineAreaProvider(
                bounds,
                ToTextLineShapes(insideShapes),
                ToTextLineShapes(subtractShapes),
                isShapeInside,
                isVertical,
                ToTextLineAreaFlow(flow),
                isInlineDirectionReversed,
                shapeFirstBaselineOffset);
        }

        private readonly SvgTextLineAreaProvider _lineAreaProvider;

        public SKRect Bounds { get; }

        public IReadOnlyList<InlineSizeTextShape> InsideShapes { get; }

        public IReadOnlyList<InlineSizeTextShape> SubtractShapes { get; }

        public bool IsShapeInside { get; }

        public bool HasShapeSubtract => SubtractShapes.Count > 0;

        public bool IsVertical { get; }

        public InlineSizeFlow Flow { get; }

        public float ShapeFirstBaselineOffset { get; }

        public InlineSizeLineArea ResolveLineArea(float blockCoordinate, float lineAdvance)
        {
            return ToInlineSizeLineArea(_lineAreaProvider.ResolveLineArea(blockCoordinate, lineAdvance));
        }

        public InlineSizeLineArea ResolveWrappedLineArea(int lineIndex, float firstBlockCoordinate, float lineAdvance, int blockProgression)
        {
            return ToInlineSizeLineArea(_lineAreaProvider.ResolveWrappedLineArea(lineIndex, firstBlockCoordinate, lineAdvance, blockProgression));
        }

        public int GetMaxWrappedLineSearchCount(float firstBlockCoordinate, float lineAdvance, int segmentCount, int blockProgression = 1)
        {
            return _lineAreaProvider.GetMaxWrappedLineSearchCount(firstBlockCoordinate, lineAdvance, segmentCount, blockProgression);
        }

        private static InlineSizeLineArea ToInlineSizeLineArea(SvgTextLineArea area)
        {
            var fragments = area.Fragments.Length == 0
                ? Array.Empty<InlineSizeLineAreaFragment>()
                : new InlineSizeLineAreaFragment[area.Fragments.Length];
            for (var i = 0; i < area.Fragments.Length; i++)
            {
                fragments[i] = new InlineSizeLineAreaFragment(area.Fragments[i].Start, area.Fragments[i].End);
            }

            return new InlineSizeLineArea(area.Start, area.InlineSize, area.BlockCoordinate, fragments, area.InlineProgression);
        }

        private static SvgTextLineShape[] ToTextLineShapes(IReadOnlyList<InlineSizeTextShape> shapes)
        {
            if (shapes.Count == 0)
            {
                return Array.Empty<SvgTextLineShape>();
            }

            var textLineShapes = new SvgTextLineShape[shapes.Count];
            for (var i = 0; i < shapes.Count; i++)
            {
                textLineShapes[i] = shapes[i].ToTextLineShape();
            }

            return textLineShapes;
        }

        private static SvgTextLineAreaFlow ToTextLineAreaFlow(InlineSizeFlow flow)
        {
            return flow switch
            {
                InlineSizeFlow.HorizontalRightToLeft => SvgTextLineAreaFlow.HorizontalRightToLeft,
                InlineSizeFlow.VerticalRightToLeftColumns => SvgTextLineAreaFlow.VerticalRightToLeftColumns,
                InlineSizeFlow.VerticalLeftToRightColumns => SvgTextLineAreaFlow.VerticalLeftToRightColumns,
                _ => SvgTextLineAreaFlow.HorizontalLeftToRight
            };
        }
    }

    private sealed class InlineSizeTextLine
    {
        public InlineSizeTextLine(
            InlineSizeTextRun[] runs,
            InlineSizeTextRun[] visualRuns,
            SKRect clipRect,
            float startX,
            float baselineY,
            float logicalAdvance,
            bool placeVisualRunsRightToLeft,
            bool shouldClip)
        {
            Runs = runs;
            VisualRuns = visualRuns;
            ClipRect = clipRect;
            StartX = startX;
            BaselineY = baselineY;
            LogicalAdvance = logicalAdvance;
            PlaceVisualRunsRightToLeft = placeVisualRunsRightToLeft;
            ShouldClip = shouldClip;
        }

        public IReadOnlyList<InlineSizeTextRun> Runs { get; }

        public IReadOnlyList<InlineSizeTextRun> VisualRuns { get; }

        public SKRect ClipRect { get; }

        public float StartX { get; }

        public float BaselineY { get; }

        public float LogicalAdvance { get; }

        public bool PlaceVisualRunsRightToLeft { get; }

        public bool ShouldClip { get; }
    }

    private sealed class InlineSizeTextOverflowLayout
    {
        public InlineSizeTextOverflowLayout(
            InlineSizeTextLine[] lines,
            float finalX,
            float finalY)
        {
            Lines = lines;
            FinalX = finalX;
            FinalY = finalY;
        }

        public IReadOnlyList<InlineSizeTextLine> Lines { get; }

        public float FinalX { get; }

        public float FinalY { get; }
    }

    private sealed class WrappedInlineSizeTextLengthLayout
    {
        public WrappedInlineSizeTextLengthLayout(
            WrappedInlineSizeTextLengthLine[] lines,
            float finalX,
            float finalY)
        {
            Lines = lines;
            FinalX = finalX;
            FinalY = finalY;
        }

        public IReadOnlyList<WrappedInlineSizeTextLengthLine> Lines { get; }

        public float FinalX { get; }

        public float FinalY { get; }
    }

    private readonly record struct ResolvedSequentialCompileRun(
        SvgTextBase StyleSource,
        string DrawText,
        SKTypeface? Typeface,
        float Advance,
        SKRect RelativeBounds);
}
