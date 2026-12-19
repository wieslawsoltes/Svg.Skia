using System.Collections.Generic;
using System.Globalization;
using System.Runtime.CompilerServices;
using System.Text;

#nullable enable

namespace Svg;

internal sealed class SvgElementAddress
{
    public SvgElementAddress(int[] childIndexes)
    {
        ChildIndexes = childIndexes;
        Key = CreateKey(childIndexes);
    }

    public int[] ChildIndexes { get; }

    public string Key { get; }

    private const int LinearChildIndexLookupLimit = 8;
    private static readonly ConditionalWeakTable<SvgElement, ChildIndexSnapshot> s_childIndexes = new();

    public static SvgElementAddress Create(SvgElement element)
    {
        var indexes = new Stack<int>();
        var current = element;

        while (current.Parent is { } parent)
        {
            indexes.Push(GetChildIndex(parent, current));
            current = parent;
        }

        return new SvgElementAddress(indexes.ToArray());
    }

    /// <summary>
    /// The position of <paramref name="child"/> in <paramref name="parent"/>'s children (#604). Large child lists keep a
    /// per-parent index snapshot; a hit is checked against the live collection, so a stale snapshot is rebuilt rather than
    /// trusted, and addressing all n children of one parent costs O(n) instead of n(n+1)/2 comparisons.
    /// </summary>
    internal static int GetChildIndex(SvgElement parent, SvgElement child)
    {
        var children = parent.Children;
        if (children.Count <= LinearChildIndexLookupLimit)
        {
            return children.IndexOf(child);
        }

        var snapshot = s_childIndexes.GetValue(parent, static _ => new ChildIndexSnapshot());
        var indexes = snapshot.Indexes;
        if (indexes is not null &&
            indexes.TryGetValue(child, out var index) &&
            index < children.Count &&
            ReferenceEquals(children[index], child))
        {
            return index;
        }

        indexes = new Dictionary<SvgElement, int>(children.Count, ReferenceComparer.Instance);
        for (var i = 0; i < children.Count; i++)
        {
            if (!indexes.ContainsKey(children[i]))
            {
                indexes.Add(children[i], i);
            }
        }

        snapshot.Indexes = indexes;
        return indexes.TryGetValue(child, out index) ? index : -1;
    }

    private sealed class ChildIndexSnapshot
    {
        public volatile Dictionary<SvgElement, int>? Indexes;
    }

    private sealed class ReferenceComparer : IEqualityComparer<SvgElement>
    {
        public static readonly ReferenceComparer Instance = new();

        public bool Equals(SvgElement? x, SvgElement? y) => ReferenceEquals(x, y);

        public int GetHashCode(SvgElement obj) => RuntimeHelpers.GetHashCode(obj);
    }

    public SvgElement? Resolve(SvgDocument document)
    {
        SvgElement current = document;

        foreach (var childIndex in ChildIndexes)
        {
            if (childIndex < 0 || childIndex >= current.Children.Count)
            {
                return null;
            }

            current = current.Children[childIndex];
        }

        return current;
    }

    private static string CreateKey(IReadOnlyList<int> childIndexes)
    {
        if (childIndexes.Count == 0)
        {
            return string.Empty;
        }

        var builder = new StringBuilder(childIndexes.Count * 2);
        for (var i = 0; i < childIndexes.Count; i++)
        {
            if (i > 0)
            {
                builder.Append('/');
            }

            builder.Append(childIndexes[i].ToString(CultureInfo.InvariantCulture));
        }

        return builder.ToString();
    }
}
