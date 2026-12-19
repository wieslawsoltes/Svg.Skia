using System;
using System.Collections;
using System.Collections.Generic;
using System.Collections.ObjectModel;
using System.Linq;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public sealed partial class SvgSceneDocument
{

    private struct CompilationRootKeySet : IReadOnlyList<string>
    {
        private string? _first;
        private string? _second;
        private string[]? _additional;
        private int _additionalCount;

        public readonly int Count =>
            (_first is null ? 0 : 1) +
            (_second is null ? 0 : 1) +
            _additionalCount;

        public readonly string this[int index]
        {
            get
            {
                if (index == 0 && _first is not null)
                {
                    return _first;
                }

                if (index == 1 && _second is not null)
                {
                    return _second;
                }

                var additionalIndex = index - 2;
                if (_additional is not null &&
                    additionalIndex >= 0 &&
                    additionalIndex < _additionalCount)
                {
                    return _additional[additionalIndex];
                }

                throw new ArgumentOutOfRangeException(nameof(index));
            }
        }

        public bool Add(string compilationRootKey)
        {
            if (_first is null)
            {
                _first = compilationRootKey;
                return true;
            }

            if (string.Equals(_first, compilationRootKey, StringComparison.Ordinal))
            {
                return false;
            }

            if (_second is null)
            {
                _second = compilationRootKey;
                return true;
            }

            if (string.Equals(_second, compilationRootKey, StringComparison.Ordinal))
            {
                return false;
            }

            if (_additional is not null)
            {
                for (var i = 0; i < _additionalCount; i++)
                {
                    if (string.Equals(_additional[i], compilationRootKey, StringComparison.Ordinal))
                    {
                        return false;
                    }
                }
            }

            if (_additional is null)
            {
                _additional = new string[4];
            }
            else if (_additionalCount >= _additional.Length)
            {
                Array.Resize(ref _additional, _additional.Length * 2);
            }

            _additional[_additionalCount++] = compilationRootKey;
            return true;
        }

        public readonly IEnumerator<string> GetEnumerator()
        {
            if (_first is not null)
            {
                yield return _first;
            }

            if (_second is not null)
            {
                yield return _second;
            }

            if (_additional is not null)
            {
                for (var i = 0; i < _additionalCount; i++)
                {
                    yield return _additional[i];
                }
            }
        }

        readonly IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();
    }
}
