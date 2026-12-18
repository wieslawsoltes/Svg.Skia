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

    private static float GetVerticalGlyphRotationDegrees(SvgTextBase svgTextBase, string codepoint)
    {
        var glyphOrientation = GetInheritedTextAttribute(svgTextBase, "glyph-orientation-vertical", out var fromStyleSheet);
        if (!string.IsNullOrWhiteSpace(glyphOrientation))
        {
            glyphOrientation = glyphOrientation!.Trim();
            if (!glyphOrientation.Equals("auto", StringComparison.OrdinalIgnoreCase))
            {
                // SVG 1.1 10.7.3 (text.GlyphOrientation#4) and 4.2 <angle>: the angle is restricted to
                // 0, 90, 180 and 270 degrees and is rounded to the closest permitted value. Units are
                // case-insensitive in a style sheet or 'style' attribute (types.BasicDataTypes#1).
                if (Svg.DataTypes.SvgOrientConverter.TryParseAngle(glyphOrientation, ignoreUnitCase: fromStyleSheet, out var angle))
                {
                    var explicitRotation = RoundGlyphOrientation(angle);
                    return IsUprightVerticalCodepoint(codepoint)
                        ? explicitRotation
                        : explicitRotation - 90f;
                }
            }
        }

        return IsUprightVerticalCodepoint(codepoint) ? 0f : -90f;
    }

    /// <summary>
    /// Rounds a glyph-orientation angle to the closest of 0, 90, 180 and 270 degrees (modulo 360;
    /// a midpoint rounds up).
    /// </summary>
    internal static float RoundGlyphOrientation(float degrees)
    {
        var quarterTurns = (long)Math.Floor((degrees + 45d) / 90d);
        var normalized = ((quarterTurns % 4) + 4) % 4;
        return normalized * 90f;
    }

    private static bool IsUprightVerticalCodepoint(string codepoint)
    {
        if (string.IsNullOrEmpty(codepoint))
        {
            return true;
        }

        var scalar = char.ConvertToUtf32(codepoint, 0);
        return scalar switch
        {
            >= 0x1100 and <= 0x11FF => true, // Hangul Jamo
            >= 0x2E80 and <= 0x2FFF => true, // CJK Radicals / punctuation
            >= 0x3000 and <= 0x30FF => true, // CJK punctuation, Hiragana, Katakana
            >= 0x3100 and <= 0x312F => true, // Bopomofo
            >= 0x3130 and <= 0x318F => true, // Hangul Compatibility Jamo
            >= 0x3190 and <= 0x31EF => true, // Kanbun / phonetic extensions
            >= 0x31F0 and <= 0x31FF => true, // Katakana Phonetic Extensions
            >= 0x3200 and <= 0x4DBF => true, // Enclosed CJK / CJK ext A
            >= 0x4E00 and <= 0xA4CF => true, // CJK unified / Yi
            >= 0xAC00 and <= 0xD7AF => true, // Hangul syllables
            >= 0xF900 and <= 0xFAFF => true, // CJK compatibility ideographs
            >= 0xFE10 and <= 0xFE1F => true, // Vertical forms
            >= 0xFE30 and <= 0xFE6F => true, // CJK compatibility forms / small forms
            >= 0xFF01 and <= 0xFF60 => true, // Fullwidth ASCII variants
            >= 0xFFE0 and <= 0xFFE6 => true, // Fullwidth symbol variants
            _ => false
        };
    }

    private static bool NearlyEquals(float left, float right)
    {
        return Math.Abs(left - right) <= 0.001f;
    }

    private static bool TryCreateVerticalTextRunPlacements(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        SKTextAlign textAlign,
        ISvgAssetLoader assetLoader,
        float[]? explicitRotations,
        out VerticalTextRunPlacement[] placements,
        out float totalAdvance)
    {
        placements = Array.Empty<VerticalTextRunPlacement>();
        totalAdvance = 0f;

        if (!IsVerticalWritingMode(svgTextBase) ||
            string.IsNullOrEmpty(text) ||
            HasEffectiveSpacingAdjustments(svgTextBase, text) ||
            HasOwnTextLengthAdjustment(svgTextBase))
        {
            return false;
        }

        var codepoints = SplitCodepointsReadOnly(text);
        if (codepoints.Count == 0)
        {
            return false;
        }

        var rotations = explicitRotations ?? GetPositionedRotations(svgTextBase, codepoints.Count);
        var segments = new List<(string Text, float Rotation)>();
        var builder = new StringBuilder();
        var currentRotation = 0f;

        void FlushSegment()
        {
            if (builder.Length == 0)
            {
                return;
            }

            segments.Add((builder.ToString(), currentRotation));
            builder.Clear();
        }

        for (var i = 0; i < codepoints.Count; i++)
        {
            var codepoint = codepoints[i];
            var rotation = GetCodepointRotationDegrees(svgTextBase, codepoint, rotations, i);
            var upright = NearlyEquals(rotation, 0f) && IsUprightVerticalCodepoint(codepoint);
            if (upright)
            {
                FlushSegment();
                segments.Add((codepoint, rotation));
                continue;
            }

            if (builder.Length == 0)
            {
                builder.Append(codepoint);
                currentRotation = rotation;
                continue;
            }

            if (NearlyEquals(rotation, currentRotation))
            {
                builder.Append(codepoint);
                continue;
            }

            FlushSegment();
            builder.Append(codepoint);
            currentRotation = rotation;
        }

        FlushSegment();
        if (segments.Count == 0)
        {
            return false;
        }

        for (var i = 0; i < segments.Count; i++)
        {
            totalAdvance += MeasureNaturalTextAdvanceHorizontal(svgTextBase, segments[i].Text, geometryBounds, assetLoader);
        }

        var inlineDirection = GetInlineAdvanceDirection(svgTextBase);
        var currentY = 0f;
        placements = new VerticalTextRunPlacement[segments.Count];
        for (var i = 0; i < segments.Count; i++)
        {
            var segmentAdvance = MeasureNaturalTextAdvanceHorizontal(svgTextBase, segments[i].Text, geometryBounds, assetLoader);
            var tempPlacement = new PositionedCodepointPlacement(new SKPoint(0f, 0f), segments[i].Rotation, 1f, 0f);
            var tempRun = new VerticalTextRunPlacement(segments[i].Text, tempPlacement, segmentAdvance);
            var tempBounds = MeasureVerticalTextRunPlacementsBounds(svgTextBase, new[] { tempRun }, geometryBounds, assetLoader, out _);
            var placementX = -((tempBounds.Left + tempBounds.Right) * 0.5f);
            var placementY = inlineDirection < 0
                ? currentY - tempBounds.Bottom
                : currentY - tempBounds.Top;
            var placement = new PositionedCodepointPlacement(new SKPoint(placementX, placementY), segments[i].Rotation, 1f, placementX);
            placements[i] = new VerticalTextRunPlacement(segments[i].Text, placement, segmentAdvance);
            currentY += segmentAdvance * inlineDirection;
        }

        var measuredBounds = MeasureVerticalTextRunPlacementsBounds(svgTextBase, placements, geometryBounds, assetLoader, out _);
        var alignedTop = GetAlignedStartCoordinate(anchorY, measuredBounds.Height, textAlign);
        var offsetX = anchorX;
        var offsetY = alignedTop - measuredBounds.Top;

        for (var i = 0; i < placements.Length; i++)
        {
            var point = new SKPoint(
                placements[i].Placement.Point.X + offsetX,
                placements[i].Placement.Point.Y + offsetY);
            placements[i] = new VerticalTextRunPlacement(
                placements[i].Text,
                new PositionedCodepointPlacement(point, placements[i].Placement.RotationDegrees, placements[i].Placement.ScaleX, point.X),
                placements[i].Advance);
        }

        return true;
    }

    private static float DrawVerticalTextRunPlacements(
        SvgTextBase svgTextBase,
        VerticalTextRunPlacement[] placements,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader)
    {
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        var totalAdvance = 0f;
        for (var i = 0; i < placements.Length; i++)
        {
            var placement = placements[i];
            totalAdvance += placement.Advance;
            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, placement.Text, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                DrawPositionedLayout(svgFontLayout, placement.Placement, localPaint, canvas);
                continue;
            }

            var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, placement.Text, assetLoader);
            if (TryCreateBrowserCompatibleFullRunPaint(svgTextBase, fallbackText, localPaint, assetLoader, out var fullRunPaint, out var shapedText))
            {
                DrawPositionedText(shapedText, placement.Placement, fullRunPaint, canvas);
                continue;
            }

            var spans = assetLoader.FindTypefaces(fallbackText, localPaint);
            if (spans.Count == 0)
            {
                DrawPositionedText(fallbackText, placement.Placement, localPaint, canvas);
                continue;
            }

            var localOffsetX = 0f;
            for (var spanIndex = 0; spanIndex < spans.Count; spanIndex++)
            {
                var spanPaint = localPaint.Clone();
                spanPaint.Typeface = spans[spanIndex].Typeface;
                var spanPlacement = new PositionedCodepointPlacement(
                    new SKPoint(placement.Placement.Point.X + localOffsetX, placement.Placement.Point.Y),
                    placement.Placement.RotationDegrees,
                    1f,
                    placement.Placement.Point.X + localOffsetX);
                DrawPositionedText(ApplyBrowserCompatibleBidiControls(svgTextBase, spans[spanIndex].Text), spanPlacement, spanPaint, canvas);
                localOffsetX += spans[spanIndex].Advance;
            }
        }

        return totalAdvance;
    }

    private static float AppendVerticalTextRunPlacementsPath(
        SvgTextBase svgTextBase,
        VerticalTextRunPlacement[] placements,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        SKPath targetPath)
    {
        var paint = new SKPaint();
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        var totalAdvance = 0f;
        for (var i = 0; i < placements.Length; i++)
        {
            var placement = placements[i];
            totalAdvance += placement.Advance;
            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, placement.Text, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                AppendPositionedLayoutPath(targetPath, svgFontLayout, placement.Placement);
                continue;
            }

            var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, placement.Text, assetLoader);
            var spans = assetLoader.FindTypefaces(fallbackText, localPaint);
            if (spans.Count == 0)
            {
                AppendPositionedTextPath(targetPath, fallbackText, placement.Placement, localPaint, assetLoader);
                continue;
            }

            var localOffsetX = 0f;
            for (var spanIndex = 0; spanIndex < spans.Count; spanIndex++)
            {
                var spanPaint = localPaint.Clone();
                spanPaint.Typeface = spans[spanIndex].Typeface;
                var spanPlacement = new PositionedCodepointPlacement(
                    new SKPoint(placement.Placement.Point.X + localOffsetX, placement.Placement.Point.Y),
                    placement.Placement.RotationDegrees,
                    1f,
                    placement.Placement.Point.X + localOffsetX);
                AppendPositionedTextPath(targetPath, ApplyBrowserCompatibleBidiControls(svgTextBase, spans[spanIndex].Text), spanPlacement, spanPaint, assetLoader);
                localOffsetX += spans[spanIndex].Advance;
            }
        }

        return totalAdvance;
    }

    private static SKRect MeasureVerticalTextRunPlacementsBounds(
        SvgTextBase svgTextBase,
        VerticalTextRunPlacement[] placements,
        SKRect geometryBounds,
        ISvgAssetLoader assetLoader,
        out float advance)
    {
        var path = new SKPath();
        advance = AppendVerticalTextRunPlacementsPath(svgTextBase, placements, geometryBounds, assetLoader, path);
        return path.Bounds;
    }

    private static float DrawPositionedTextRuns(
        SvgTextBase svgTextBase,
        string text,
        SKPoint[] points,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        float[]? rotations)
    {
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;
        var placements = CreatePositionedCodepointPlacements(svgTextBase, text, points, rotations);

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (!HasPositionedSvgFontLayouts(svgTextBase, text, paint, assetLoader))
        {
            return DrawPositionedTextRunsFallback(svgTextBase, fallbackText, placements, paint, canvas, assetLoader);
        }

        var advance = 0f;
        var placementIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var placement = placements[placementIndex++];
            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                DrawPositionedLayout(svgFontLayout, placement, localPaint, canvas);
                advance = svgFontLayout.Advance;
                continue;
            }

            var fallbackCodepoint = GetBrowserCompatibleFallbackText(svgTextBase, codepoint, assetLoader);
            var typefaceSpans = assetLoader.FindTypefaces(fallbackCodepoint, localPaint);
            if (typefaceSpans.Count > 0)
            {
                localPaint.Typeface = typefaceSpans[0].Typeface;
                DrawPositionedText(typefaceSpans[0].Text, placement, localPaint, canvas);
                advance = typefaceSpans[0].Advance;
                continue;
            }

            DrawPositionedText(fallbackCodepoint, placement, localPaint, canvas);
            var fallbackBounds = new SKRect();
            advance = assetLoader.MeasureText(fallbackCodepoint, localPaint, ref fallbackBounds);
        }

        return advance;
    }

    private static bool HasPositionedSvgFontLayouts(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader)
    {
        if (!SvgFontTextRenderer.HasFontEntries(svgTextBase, assetLoader))
        {
            return false;
        }

        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                return true;
            }
        }

        return false;
    }

    private static float DrawPositionedTextRunsFallback(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader)
    {
        var advance = 0f;
        var placementIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var placement = placements[placementIndex++];
            var resolved = ResolveFallbackCodepoint(svgTextBase, codepoint, paint, assetLoader);
            DrawPositionedText(resolved.Text, placement, resolved.Paint, canvas);
            advance = resolved.Advance;
        }

        return advance;
    }

    private static bool TryDrawRotatedShapedGlyphRun(
        SvgTextBase svgTextBase,
        string text,
        float anchorX,
        float anchorY,
        SKRect geometryBounds,
        SKTextAlign textAlign,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        float[]? rotations,
        out float advance)
    {
        advance = 0f;
        if (!TryGetUniformRunRotation(svgTextBase, text, rotations, out var rotation) ||
            !TryCreateDirectedShapedGlyphRun(svgTextBase, text, paint, assetLoader, out var shapingPaint, out var shapedRun, out advance))
        {
            return false;
        }

        var startX = GetAlignedStartX(anchorX, advance, textAlign);
        for (var clusterStart = 0; clusterStart < shapedRun.Glyphs.Length;)
        {
            var cluster = shapedRun.Clusters[clusterStart];
            var clusterEnd = clusterStart + 1;
            while (clusterEnd < shapedRun.Clusters.Length && shapedRun.Clusters[clusterEnd] == cluster)
            {
                clusterEnd++;
            }

            var glyphCount = clusterEnd - clusterStart;
            var glyphs = new ushort[glyphCount];
            var glyphPoints = new SKPoint[glyphCount];
            for (var i = 0; i < glyphCount; i++)
            {
                var glyphIndex = clusterStart + i;
                glyphs[i] = shapedRun.Glyphs[glyphIndex];
                glyphPoints[i] = new SKPoint(startX + shapedRun.Points[glyphIndex].X, anchorY + shapedRun.Points[glyphIndex].Y);
            }

            var clusterPoint = glyphPoints[0];
            var textBlob = SKTextBlob.CreatePositionedGlyphs(
                glyphs,
                glyphPoints);
            canvas.Save();
            canvas.SetMatrix(SKMatrix.CreateRotationDegrees(rotation, clusterPoint.X, clusterPoint.Y));
            canvas.DrawText(textBlob, 0f, 0f, shapingPaint);
            canvas.Restore();

            clusterStart = clusterEnd;
        }

        return true;
    }

    private static bool TryCreateDirectedShapedGlyphRun(
        SvgTextBase svgTextBase,
        string text,
        SKPaint paint,
        ISvgAssetLoader assetLoader,
        out SKPaint shapingPaint,
        out ShapedGlyphRun shapedRun,
        out float advance)
    {
        shapingPaint = paint.Clone();
        shapedRun = default;
        advance = 0f;
        if (string.IsNullOrEmpty(text) ||
            assetLoader is not ISvgTextDirectedGlyphRunResolver glyphRunResolver)
        {
            return false;
        }

        var fallbackText = GetBrowserCompatibleFallbackText(svgTextBase, text, assetLoader);
        if (string.IsNullOrEmpty(fallbackText))
        {
            return false;
        }

        if (assetLoader is ISvgTextRunTypefaceResolver runTypefaceResolver)
        {
            var runTypeface = runTypefaceResolver.FindRunTypeface(fallbackText, shapingPaint);
            if (runTypeface is not null)
            {
                shapingPaint.Typeface = runTypeface;
            }
        }

        var containsCursiveText = ContainsCursiveTrackingCodepoint(fallbackText);
        if (containsCursiveText && ContainsMixedStrongDirections(fallbackText))
        {
            return false;
        }

        var shapedFallbackText = ApplyBrowserCompatibleBidiControls(svgTextBase, fallbackText);
        var rightToLeft = containsCursiveText || IsRightToLeft(svgTextBase);
        if (!glyphRunResolver.TryShapeGlyphRun(shapedFallbackText, shapingPaint, rightToLeft, out shapedRun) ||
            shapedRun.Glyphs.Length == 0 ||
            shapedRun.Points.Length != shapedRun.Glyphs.Length ||
            shapedRun.Clusters.Length != shapedRun.Glyphs.Length)
        {
            shapedRun = default;
            return false;
        }

        advance = EnsureWhitespaceAdvance(fallbackText, shapingPaint, assetLoader, shapedRun.Advance);
        return advance > 0f;
    }

    private static float DrawCodepointPlacements(
        SvgTextBase svgTextBase,
        string text,
        PositionedCodepointPlacement[] placements,
        SKRect geometryBounds,
        SKPaint paint,
        SKCanvas canvas,
        ISvgAssetLoader assetLoader,
        FallbackCodepointResolver? fallbackResolver = null)
    {
        PaintingService.SetPaintText(svgTextBase, geometryBounds, paint);
        paint.TextAlign = SKTextAlign.Left;

        if (TryDrawSimpleAsciiCodepointPlacements(svgTextBase, text, placements, geometryBounds, paint, canvas, assetLoader, out var simpleAdvance))
        {
            return simpleAdvance;
        }

        fallbackResolver ??= GetFallbackCodepointResolver(svgTextBase);
        if (TryDrawGraphemeClusterPlacements(svgTextBase, text, placements, paint, canvas, assetLoader, fallbackResolver, out var clusterAdvance))
        {
            return clusterAdvance;
        }

        var advance = 0f;
        var placementIndex = 0;
        var charIndex = 0;
        while (TryReadNextCodepoint(text, ref charIndex, out var codepoint))
        {
            var placement = placements[placementIndex++];
            if (fallbackResolver.TryGet(svgTextBase, codepoint, paint, out var cached))
            {
                DrawPositionedText(cached.Text, placement, cached.Paint, canvas);
                advance = cached.Advance * placement.ScaleX;
                continue;
            }

            var localPaint = paint.Clone();
            if (SvgFontTextRenderer.TryGetLayout(svgTextBase, codepoint, localPaint, assetLoader, out var svgFontLayout) &&
                svgFontLayout is not null)
            {
                DrawPositionedLayout(svgFontLayout, placement, localPaint, canvas);
                advance = svgFontLayout.Advance * placement.ScaleX;
                continue;
            }

            var resolved = fallbackResolver.Resolve(svgTextBase, codepoint, localPaint, assetLoader);
            DrawPositionedText(resolved.Text, placement, resolved.Paint, canvas);
            advance = resolved.Advance * placement.ScaleX;
        }

        return advance;
    }
}
