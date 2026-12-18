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
    internal sealed class SvgTextContentMetrics
    {
        private readonly TextDomClusterMetric[] _clusters;
        private readonly int _numberOfChars;
        private readonly bool _hasHitTestCells;
        private readonly TextDomHitCell[]? _extraHitCells;
        private TextDomHitCell[]? _hitCells;

        internal static SvgTextContentMetrics Empty { get; } = new(Array.Empty<TextDomClusterMetric>(), 0, 0f, Array.Empty<TextDomHitCell>());

        public SvgTextContentMetrics(
            TextDomClusterMetric[] clusters,
            int numberOfChars,
            float computedTextLength)
            : this(clusters, numberOfChars, computedTextLength, null)
        {
        }

        internal SvgTextContentMetrics(
            TextDomClusterMetric[] clusters,
            int numberOfChars,
            float computedTextLength,
            TextDomHitCell[]? hitCells)
        {
            _clusters = clusters;
            _extraHitCells = hitCells is { Length: > 0 } ? hitCells : null;
            _hasHitTestCells = _extraHitCells is { Length: > 0 } || HasHitCellCandidate(clusters);
            _numberOfChars = numberOfChars;
            ComputedTextLength = computedTextLength;
        }

        public int NumberOfChars => _numberOfChars;

        public float ComputedTextLength { get; }

        internal bool HasHitTestCells => _hasHitTestCells;

        public float GetSubStringLength(int charnum, int nchars)
        {
            ValidateCharacterIndex(charnum);
            if (nchars < 0)
            {
                throw new ArgumentOutOfRangeException(nameof(nchars));
            }

            if (nchars == 0)
            {
                return 0f;
            }

            var endCharIndex = GetClampedEndCharIndex(charnum, nchars);
            var minStartOffset = float.PositiveInfinity;
            var maxEndOffset = float.NegativeInfinity;
            for (var i = 0; i < _clusters.Length; i++)
            {
                var cluster = _clusters[i];
                var clusterEndCharIndex = cluster.StartCharIndex + cluster.CharLength;
                if (cluster.StartCharIndex >= endCharIndex)
                {
                    break;
                }

                if (clusterEndCharIndex <= charnum)
                {
                    continue;
                }

                minStartOffset = Math.Min(minStartOffset, cluster.StartOffset);
                maxEndOffset = Math.Max(maxEndOffset, cluster.EndOffset);
            }

            return float.IsInfinity(minStartOffset) || float.IsInfinity(maxEndOffset)
                ? 0f
                : Math.Max(0f, maxEndOffset - minStartOffset);
        }

        public SKPoint GetStartPositionOfChar(int charnum)
        {
            var cluster = GetCluster(charnum);
            return cluster.StartPoint;
        }

        public SKPoint GetEndPositionOfChar(int charnum)
        {
            var cluster = GetCluster(charnum);
            return cluster.EndPoint;
        }

        public SKRect GetExtentOfChar(int charnum)
        {
            return GetCluster(charnum).Extent;
        }

        public bool TryGetCaretMetadata(int charnum, out SKPoint position, out SKRect extent)
        {
            position = default;
            extent = default;

            if (NumberOfChars == 0 ||
                charnum < 0 ||
                charnum > NumberOfChars)
            {
                return false;
            }

            if (charnum == NumberOfChars)
            {
                var lastCluster = GetCluster(NumberOfChars - 1);
                position = lastCluster.EndPoint;
                extent = lastCluster.Extent;
                return true;
            }

            var cluster = GetCluster(charnum);
            position = cluster.StartPoint;
            extent = cluster.Extent;
            return true;
        }

        public float GetRotationOfChar(int charnum)
        {
            return GetCluster(charnum).RotationDegrees;
        }

        public int GetCharNumAtPosition(SKPoint point)
        {
            for (var clusterIndex = 0; clusterIndex < _clusters.Length; clusterIndex++)
            {
                if (!TryGetCharacterIndexAtPosition(_clusters[clusterIndex], point, out var charIndex))
                {
                    continue;
                }

                return charIndex;
            }

            return -1;
        }

        internal bool HitTestCharacterCell(SKPoint point)
        {
            if (!_hasHitTestCells)
            {
                return false;
            }

            var hitCells = GetHitCells();
            for (var i = 0; i < hitCells.Length; i++)
            {
                if (ContainsPoint(hitCells[i].Extent, point))
                {
                    return true;
                }
            }

            return false;
        }

        public SKRect[] GetSelectionExtents(int charnum, int nchars)
        {
            ValidateCharacterIndex(charnum);
            if (nchars < 0)
            {
                throw new ArgumentOutOfRangeException(nameof(nchars));
            }

            if (nchars == 0)
            {
                return Array.Empty<SKRect>();
            }

            var endCharIndex = GetClampedEndCharIndex(charnum, nchars);
            var extents = new List<SKRect>();
            for (var i = 0; i < _clusters.Length; i++)
            {
                var cluster = _clusters[i];
                var clusterEndCharIndex = cluster.StartCharIndex + cluster.CharLength;
                if (cluster.StartCharIndex >= endCharIndex)
                {
                    break;
                }

                if (clusterEndCharIndex <= charnum ||
                    cluster.Extent.IsEmpty)
                {
                    continue;
                }

                extents.Add(cluster.Extent);
            }

            return MergeSelectionExtents(extents);
        }

        private TextDomClusterMetric GetCluster(int charnum)
        {
            ValidateCharacterIndex(charnum);
            var low = 0;
            var high = _clusters.Length - 1;
            while (low <= high)
            {
                var mid = low + ((high - low) >> 1);
                var cluster = _clusters[mid];
                if (charnum < cluster.StartCharIndex)
                {
                    high = mid - 1;
                    continue;
                }

                if (charnum >= cluster.StartCharIndex + cluster.CharLength)
                {
                    low = mid + 1;
                    continue;
                }

                return cluster;
            }

            throw new ArgumentOutOfRangeException(nameof(charnum));
        }

        private TextDomHitCell[] GetHitCells()
        {
            var hitCells = _hitCells;
            if (hitCells is not null)
            {
                return hitCells;
            }

            hitCells = CreateHitCells(_clusters, _extraHitCells);
            return Interlocked.CompareExchange(ref _hitCells, hitCells, null) ?? hitCells;
        }

        private void ValidateCharacterIndex(int charnum)
        {
            if (charnum < 0 || charnum >= NumberOfChars)
            {
                throw new ArgumentOutOfRangeException(nameof(charnum));
            }
        }

        private int GetClampedEndCharIndex(int charnum, int nchars)
        {
            var requestedEndCharIndex = (long)charnum + nchars;
            return requestedEndCharIndex >= NumberOfChars
                ? NumberOfChars
                : (int)requestedEndCharIndex;
        }

        private static bool TryGetCharacterIndexAtPosition(TextDomClusterMetric cluster, SKPoint point, out int charIndex)
        {
            charIndex = -1;
            if (cluster.CharLength <= 0 ||
                cluster.Extent.IsEmpty)
            {
                return false;
            }

            var advance = cluster.EndOffset - cluster.StartOffset;
            if (advance <= 0f)
            {
                return false;
            }

            var dx = cluster.EndPoint.X - cluster.StartPoint.X;
            var dy = cluster.EndPoint.Y - cluster.StartPoint.Y;
            var distance = (float)Math.Sqrt((dx * dx) + (dy * dy));
            if (distance <= 0f)
            {
                return false;
            }

            var directionX = dx / distance;
            var directionY = dy / distance;
            var pointOffsetX = point.X - cluster.StartPoint.X;
            var pointOffsetY = point.Y - cluster.StartPoint.Y;
            var inlineOffset = (pointOffsetX * directionX) + (pointOffsetY * directionY);
            if (inlineOffset < 0f || inlineOffset > distance)
            {
                return false;
            }

            var perpendicularDistance = Math.Abs((pointOffsetX * -directionY) + (pointOffsetY * directionX));
            var hitHalfThickness = Math.Max(
                TextLengthTolerance,
                Math.Min(32f, Math.Max(Math.Abs(cluster.Extent.Width), Math.Abs(cluster.Extent.Height)) * 0.5f));
            if (perpendicularDistance > hitHalfThickness)
            {
                return false;
            }

            var segmentLength = distance / cluster.CharLength;
            if (segmentLength <= 0f)
            {
                charIndex = cluster.StartCharIndex;
                return true;
            }

            var characterOffset = (int)Math.Floor(inlineOffset / segmentLength);
            if (characterOffset >= cluster.CharLength)
            {
                characterOffset = cluster.CharLength - 1;
            }

            charIndex = cluster.StartCharIndex + characterOffset;
            return true;
        }

        private static TextDomHitCell[] CreateHitCells(
            IReadOnlyList<TextDomClusterMetric> clusters,
            TextDomHitCell[]? extraHitCells)
        {
            var extraHitCellCount = extraHitCells?.Length ?? 0;
            if (clusters.Count == 0)
            {
                return extraHitCellCount == 0 ? Array.Empty<TextDomHitCell>() : extraHitCells!;
            }

            var hitCells = new List<TextDomHitCell>(clusters.Count + extraHitCellCount);
            if (extraHitCells is not null)
            {
                hitCells.AddRange(extraHitCells);
            }

            for (var i = 0; i < clusters.Count; i++)
            {
                if (!clusters[i].HitExtent.IsEmpty)
                {
                    hitCells.Add(new TextDomHitCell(clusters[i].HitExtent));
                }
            }

            return hitCells.ToArray();
        }

        private static bool HasHitCellCandidate(IReadOnlyList<TextDomClusterMetric> clusters)
        {
            for (var i = 0; i < clusters.Count; i++)
            {
                if (!clusters[i].HitExtent.IsEmpty)
                {
                    return true;
                }
            }

            return false;
        }

        private static bool ContainsPoint(SKRect bounds, SKPoint point)
        {
            if (bounds.IsEmpty)
            {
                return false;
            }

            const float tolerance = 0.25f;
            return point.X >= bounds.Left - tolerance &&
                   point.X <= bounds.Right + tolerance &&
                   point.Y >= bounds.Top - tolerance &&
                   point.Y <= bounds.Bottom + tolerance;
        }

        private static SKRect[] MergeSelectionExtents(List<SKRect> extents)
        {
            if (extents.Count <= 1)
            {
                return extents.ToArray();
            }

            var merged = new List<SKRect>(extents.Count);
            for (var i = 0; i < extents.Count; i++)
            {
                var extent = extents[i];
                if (extent.IsEmpty)
                {
                    continue;
                }

                if (merged.Count == 0)
                {
                    merged.Add(extent);
                    continue;
                }

                var lastIndex = merged.Count - 1;
                var last = merged[lastIndex];
                if (AreSameSelectionLine(last, extent))
                {
                    merged[lastIndex] = Union(last, extent);
                    continue;
                }

                merged.Add(extent);
            }

            return merged.ToArray();
        }

        private static bool AreSameSelectionLine(SKRect left, SKRect right)
        {
            var verticalOverlap = Math.Min(left.Bottom, right.Bottom) - Math.Max(left.Top, right.Top);
            var minHeight = Math.Min(Math.Abs(left.Height), Math.Abs(right.Height));
            if (minHeight <= 0f || verticalOverlap < minHeight * 0.5f)
            {
                return false;
            }

            var gap = Math.Max(0f, Math.Max(left.Left, right.Left) - Math.Min(left.Right, right.Right));
            return gap <= Math.Max(TextLengthTolerance, minHeight * 0.25f);
        }

        private static SKRect Union(SKRect left, SKRect right)
        {
            return new SKRect(
                Math.Min(left.Left, right.Left),
                Math.Min(left.Top, right.Top),
                Math.Max(left.Right, right.Right),
                Math.Max(left.Bottom, right.Bottom));
        }
    }

    private sealed class SvgTextContentMetricsBuilder
    {
        private readonly List<TextDomClusterMetric> _clusters = new();
        private List<TextDomHitCell>? _extraHitCells;
        private int _numberOfChars;
        private float _computedTextLength;

        public void AppendRun(IReadOnlyList<TextDomRunClusterMetric> runClusters, float runLength)
        {
            var runStartOffset = _computedTextLength;
            for (var clusterIndex = 0; clusterIndex < runClusters.Count; clusterIndex++)
            {
                var runCluster = runClusters[clusterIndex];
                if (runCluster.CharLength <= 0)
                {
                    AppendExtraHitCell(runCluster);
                    continue;
                }

                var startCharIndex = _numberOfChars;
                var charLength = runCluster.CharLength;
                if (runCluster.StartCharIndex is { } explicitStartCharIndex)
                {
                    startCharIndex = explicitStartCharIndex;
                }

                var globalCluster = new TextDomClusterMetric(
                    startCharIndex,
                    charLength,
                    runStartOffset + runCluster.StartOffset,
                    runStartOffset + runCluster.EndOffset,
                    runCluster.StartPoint,
                    runCluster.EndPoint,
                    runCluster.Extent,
                    runCluster.RotationDegrees)
                {
                    HitExtent = runCluster.HitExtent
                };
                _clusters.Add(globalCluster);
                _numberOfChars = runCluster.StartCharIndex is { }
                    ? Math.Max(_numberOfChars, startCharIndex + charLength)
                    : _numberOfChars + charLength;
            }

            _computedTextLength = runStartOffset + Math.Max(0f, runLength);
        }

        public void AppendRunAtCharacterIndex(
            int startCharIndex,
            IReadOnlyList<TextDomRunClusterMetric> runClusters,
            float runStartOffset,
            float runLength)
        {
            var localCharIndex = 0;
            for (var clusterIndex = 0; clusterIndex < runClusters.Count; clusterIndex++)
            {
                var runCluster = runClusters[clusterIndex];
                if (runCluster.CharLength <= 0)
                {
                    AppendExtraHitCell(runCluster);
                    continue;
                }

                var charLength = runCluster.CharLength;
                var globalCluster = new TextDomClusterMetric(
                    startCharIndex + localCharIndex,
                    charLength,
                    runStartOffset + runCluster.StartOffset,
                    runStartOffset + runCluster.EndOffset,
                    runCluster.StartPoint,
                    runCluster.EndPoint,
                    runCluster.Extent,
                    runCluster.RotationDegrees)
                {
                    HitExtent = runCluster.HitExtent
                };
                _clusters.Add(globalCluster);
                localCharIndex += charLength;
            }

            _numberOfChars = Math.Max(_numberOfChars, startCharIndex + localCharIndex);
            _computedTextLength = Math.Max(_computedTextLength, runStartOffset + Math.Max(0f, runLength));
        }

        public SvgTextContentMetrics Build()
        {
            _clusters.Sort(static (left, right) => left.StartCharIndex.CompareTo(right.StartCharIndex));
            return new SvgTextContentMetrics(
                _clusters.ToArray(),
                _numberOfChars,
                _computedTextLength,
                _extraHitCells?.ToArray());
        }

        private void AppendExtraHitCell(TextDomRunClusterMetric runCluster)
        {
            if (runCluster.HitExtent.IsEmpty)
            {
                return;
            }

            (_extraHitCells ??= new List<TextDomHitCell>()).Add(new TextDomHitCell(runCluster.HitExtent));
        }
    }

}
