using System.Collections.Concurrent;
using System.Collections.Generic;
using System.Threading;

namespace Svg.Skia;

/// <summary>
/// A thread-safe bounded cache with second-chance (clock) eviction (#603). A hit marks the entry as used; when the
/// cache grows past its limit, a sweep drops the entries not used since the previous sweep and clears the marks of
/// the rest. The working set therefore survives an overflow, where the former clear-all eviction kept one entry.
/// If every entry was used (the working set is larger than the limit), the sweep also drops entries until the cache
/// is back at half its limit, so the size bound always holds.
/// </summary>
internal sealed class SecondChanceCache<TKey, TValue>
    where TKey : notnull
{
    private readonly ConcurrentDictionary<TKey, Entry> _entries;
    private readonly object _sweepLock = new();

    public SecondChanceCache()
    {
        _entries = new ConcurrentDictionary<TKey, Entry>();
    }

    public SecondChanceCache(IEqualityComparer<TKey> comparer)
    {
        _entries = new ConcurrentDictionary<TKey, Entry>(comparer);
    }

    public int Count => _entries.Count;

    public TValue this[TKey key]
    {
        set => _entries[key] = new Entry(value);
    }

    public bool TryGetValue(TKey key, out TValue value)
    {
        if (_entries.TryGetValue(key, out var entry))
        {
            Volatile.Write(ref entry.Used, 1);
            value = entry.Value;
            return true;
        }

        value = default!;
        return false;
    }

    public bool ContainsKey(TKey key) => _entries.ContainsKey(key);

    public bool TryAdd(TKey key, TValue value) => _entries.TryAdd(key, new Entry(value));

    public bool TryRemove(TKey key, out TValue value)
    {
        if (_entries.TryRemove(key, out var entry))
        {
            value = entry.Value;
            return true;
        }

        value = default!;
        return false;
    }

    public bool Remove(TKey key) => _entries.TryRemove(key, out _);

    public void Clear() => _entries.Clear();

    /// <summary>Sweeps when the cache holds more than <paramref name="limit"/> entries.</summary>
    public void TrimIfOver(int limit)
    {
        if (_entries.Count <= limit)
        {
            return;
        }

        lock (_sweepLock)
        {
            if (_entries.Count <= limit)
            {
                return;
            }

            foreach (var pair in _entries)
            {
                if (Interlocked.Exchange(ref pair.Value.Used, 0) == 0)
                {
                    _entries.TryRemove(pair.Key, out _);
                }
            }

            if (_entries.Count <= limit)
            {
                return;
            }

            var target = limit / 2;
            foreach (var pair in _entries)
            {
                if (_entries.Count <= target)
                {
                    break;
                }

                _entries.TryRemove(pair.Key, out _);
            }
        }
    }

    private sealed class Entry
    {
        public readonly TValue Value;
        public int Used;

        public Entry(TValue value)
        {
            Value = value;
        }
    }
}
