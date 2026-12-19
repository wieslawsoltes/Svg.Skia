using System;
using System.Collections.Generic;
using System.Globalization;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.DataTypes;
using Svg.FilterEffects;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

internal sealed partial class SvgSceneFilterContext
{

    private static float[] InterpolateColorMatrices(float[] from, float[] to, float amount)
    {
        var matrix = new float[20];
        for (var i = 0; i < matrix.Length; i++)
        {
            matrix[i] = from[i] + ((to[i] - from[i]) * amount);
        }

        return matrix;
    }

    private static SKRect Inflate(SKRect rect, float dx, float dy)
        => new(rect.Left - dx, rect.Top - dy, rect.Right + dx, rect.Bottom + dy);

    private static SKRect Offset(SKRect rect, float dx, float dy)
        => new(rect.Left + dx, rect.Top + dy, rect.Right + dx, rect.Bottom + dy);

    private delegate bool CssCalcTokenParser(string token, out CssCalcValue value);

    private enum CssCalcValueKind
    {
        Number,
        Length,
        Angle
    }

    private readonly struct CssCalcValue
    {
        public CssCalcValue(float value, CssCalcValueKind kind)
        {
            Value = value;
            Kind = kind;
        }

        public float Value { get; }

        public CssCalcValueKind Kind { get; }
    }

    private sealed class CssCalcParser
    {
        private readonly string _value;
        private readonly CssCalcTokenParser _tokenParser;
        private int _index;
        private int _depth;

        public CssCalcParser(string value, CssCalcTokenParser tokenParser)
        {
            _value = value;
            _tokenParser = tokenParser;
        }

        public bool TryParse(out CssCalcValue result)
        {
            result = default;
            if (!TryParseExpression(out result))
            {
                return false;
            }

            SkipWhitespace();
            return _index == _value.Length && IsFinite(result.Value);
        }

        private bool TryParseExpression(out CssCalcValue result)
        {
            if (!TryParseTerm(out result))
            {
                return false;
            }

            while (true)
            {
                SkipWhitespace();
                if (_index >= _value.Length || _value[_index] is not ('+' or '-'))
                {
                    return true;
                }

                var op = _value[_index++];
                if (!TryParseTerm(out var right))
                {
                    return false;
                }

                if (!TryAdd(result, right, op, out result))
                {
                    return false;
                }
            }
        }

        private bool TryParseTerm(out CssCalcValue result)
        {
            if (!TryParsePrimary(out result))
            {
                return false;
            }

            while (true)
            {
                SkipWhitespace();
                if (_index >= _value.Length || _value[_index] is not ('*' or '/'))
                {
                    return true;
                }

                var op = _value[_index++];
                if (!TryParsePrimary(out var right))
                {
                    return false;
                }

                if (!TryMultiply(result, right, op, out result))
                {
                    return false;
                }
            }
        }

        private bool TryParsePrimary(out CssCalcValue result)
        {
            using var processingScope = SvgProcessingLimits.Enter("CSS math evaluation");
            SvgProcessingLimits.CheckDepth(_depth + 1, SvgProcessingLimits.MaximumCssDepth, "CSS math nesting");
            _depth++;
            try
            {
                // Unary operators do not require recursive descent. In particular,
                // a long sequence of signs has no delimiter nesting for a CSS
                // preflight scanner to detect.
                SkipWhitespace();
                var negate = false;
                while (_index < _value.Length && _value[_index] is '+' or '-')
                {
                    negate ^= _value[_index++] == '-';
                    SkipWhitespace();
                }

                if (!TryParsePrimaryCore(out result))
                {
                    return false;
                }

                if (negate)
                {
                    result = new CssCalcValue(-result.Value, result.Kind);
                }

                return true;
            }
            finally
            {
                _depth--;
            }
        }

        private bool TryParsePrimaryCore(out CssCalcValue result)
        {
            result = default;
            SkipWhitespace();
            if (_index >= _value.Length)
            {
                return false;
            }

            if (_value[_index] == '(')
            {
                _index++;
                if (!TryParseExpression(out result))
                {
                    return false;
                }

                SkipWhitespace();
                if (_index >= _value.Length || _value[_index] != ')')
                {
                    return false;
                }

                _index++;
                return true;
            }

            if (StartsWithFunction("calc"))
            {
                if (!TryConsumeFunctionStart("calc") ||
                    !TryParseExpression(out result))
                {
                    return false;
                }

                SkipWhitespace();
                if (_index >= _value.Length || _value[_index] != ')')
                {
                    return false;
                }

                _index++;
                return true;
            }

            if (StartsWithFunction("min"))
            {
                return TryParseExtremumFunction("min", static (left, right) => Math.Min(left, right), out result);
            }

            if (StartsWithFunction("max"))
            {
                return TryParseExtremumFunction("max", static (left, right) => Math.Max(left, right), out result);
            }

            if (StartsWithFunction("clamp"))
            {
                return TryParseClampFunction(out result);
            }

            var tokenStart = _index;
            while (_index < _value.Length)
            {
                if ((_value[_index] == '+' || _value[_index] == '-') &&
                    _index > tokenStart &&
                    (_value[_index - 1] == 'e' || _value[_index - 1] == 'E'))
                {
                    _index++;
                    continue;
                }

                if (_value[_index] == '+' || _value[_index] == '-')
                {
                    break;
                }

                if (_value[_index] is '*' or '/' or '(' or ')' or ',')
                {
                    break;
                }

                _index++;
            }

            var token = _value.Substring(tokenStart, _index - tokenStart).Trim();
            return token.Length > 0 && _tokenParser(token, out result);
        }

        private bool TryParseExtremumFunction(string name, Func<float, float, float> selector, out CssCalcValue result)
        {
            result = default;
            if (!TryParseFunctionArguments(name, out var arguments) || arguments.Count == 0)
            {
                return false;
            }

            result = arguments[0];
            for (var i = 1; i < arguments.Count; i++)
            {
                var next = arguments[i];
                if (!TryUnifyAdditiveKinds(result, next, out var kind))
                {
                    result = default;
                    return false;
                }

                result = new CssCalcValue(selector(result.Value, next.Value), kind);
                if (!IsFinite(result.Value))
                {
                    return false;
                }
            }

            return true;
        }

        private bool TryParseClampFunction(out CssCalcValue result)
        {
            result = default;
            if (!TryParseFunctionArguments("clamp", out var arguments) || arguments.Count != 3)
            {
                return false;
            }

            if (!TryUnifyAdditiveKinds(arguments[0], arguments[1], out var minValueKind) ||
                !TryUnifyAdditiveKinds(new CssCalcValue(arguments[1].Value, minValueKind), arguments[2], out var kind))
            {
                return false;
            }

            var value = Math.Max(arguments[0].Value, Math.Min(arguments[1].Value, arguments[2].Value));
            result = new CssCalcValue(value, kind);
            return IsFinite(result.Value);
        }

        private bool TryParseFunctionArguments(string name, out List<CssCalcValue> arguments)
        {
            arguments = new List<CssCalcValue>();
            if (!TryConsumeFunctionStart(name))
            {
                return false;
            }

            while (true)
            {
                SkipWhitespace();
                if (_index >= _value.Length || _value[_index] == ')')
                {
                    return false;
                }

                if (!TryParseExpression(out var argument))
                {
                    return false;
                }

                arguments.Add(argument);
                SkipWhitespace();
                if (_index < _value.Length && _value[_index] == ',')
                {
                    _index++;
                    continue;
                }

                if (_index < _value.Length && _value[_index] == ')')
                {
                    _index++;
                    return true;
                }

                return false;
            }
        }

        private bool TryConsumeFunctionStart(string name)
        {
            SkipWhitespace();
            if (!StartsWithFunction(name))
            {
                return false;
            }

            _index += name.Length + 1;
            return true;
        }

        private bool StartsWithFunction(string name)
        {
            return _value.Length >= _index + name.Length + 1 &&
                   _value.AsSpan(_index, name.Length).Equals(name.AsSpan(), StringComparison.OrdinalIgnoreCase) &&
                   _value[_index + name.Length] == '(';
        }

        private void SkipWhitespace()
        {
            while (_index < _value.Length && char.IsWhiteSpace(_value[_index]))
            {
                _index++;
            }
        }

        private static bool TryAdd(CssCalcValue left, CssCalcValue right, char op, out CssCalcValue result)
        {
            if (!TryUnifyAdditiveKinds(left, right, out var kind))
            {
                result = default;
                return false;
            }

            result = new CssCalcValue(op == '+' ? left.Value + right.Value : left.Value - right.Value, kind);
            return IsFinite(result.Value);
        }

        private static bool TryMultiply(CssCalcValue left, CssCalcValue right, char op, out CssCalcValue result)
        {
            result = default;
            if (op == '/')
            {
                if (right.Kind != CssCalcValueKind.Number || Math.Abs(right.Value) <= float.Epsilon)
                {
                    return false;
                }

                result = new CssCalcValue(left.Value / right.Value, left.Kind);
                return IsFinite(result.Value);
            }

            if (left.Kind == CssCalcValueKind.Number)
            {
                result = new CssCalcValue(left.Value * right.Value, right.Kind);
                return IsFinite(result.Value);
            }

            if (right.Kind == CssCalcValueKind.Number)
            {
                result = new CssCalcValue(left.Value * right.Value, left.Kind);
                return IsFinite(result.Value);
            }

            return false;
        }

        private static bool TryUnifyAdditiveKinds(CssCalcValue left, CssCalcValue right, out CssCalcValueKind kind)
        {
            if (left.Kind == right.Kind)
            {
                kind = left.Kind;
                return true;
            }

            if (left.Kind == CssCalcValueKind.Number && Math.Abs(left.Value) <= float.Epsilon)
            {
                kind = right.Kind;
                return true;
            }

            if (right.Kind == CssCalcValueKind.Number && Math.Abs(right.Value) <= float.Epsilon)
            {
                kind = left.Kind;
                return true;
            }

            kind = default;
            return false;
        }
    }

    private readonly struct CssFilterFunction
    {
        public CssFilterFunction(string name, float[] values, SKColor color)
        {
            Name = name;
            Values = values;
            Color = color;
        }

        public string Name { get; }

        public float[] Values { get; }

        public SKColor Color { get; }
    }

    private readonly struct TransparentBlackFilterCacheKey : IEquatable<TransparentBlackFilterCacheKey>
    {
        private readonly float _left;
        private readonly float _top;
        private readonly float _right;
        private readonly float _bottom;

        public TransparentBlackFilterCacheKey(SKRect region)
        {
            _left = region.Left;
            _top = region.Top;
            _right = region.Right;
            _bottom = region.Bottom;
        }

        public bool Equals(TransparentBlackFilterCacheKey other)
        {
            return _left.Equals(other._left) &&
                   _top.Equals(other._top) &&
                   _right.Equals(other._right) &&
                   _bottom.Equals(other._bottom);
        }

        public override bool Equals(object? obj)
            => obj is TransparentBlackFilterCacheKey other && Equals(other);

        public override int GetHashCode()
        {
            var hash = SvgSceneResourceHash.Combine(SvgSceneResourceHash.Seed, _left);
            hash = SvgSceneResourceHash.Combine(hash, _top);
            hash = SvgSceneResourceHash.Combine(hash, _right);
            return SvgSceneResourceHash.Combine(hash, _bottom);
        }
    }

    private readonly struct CssFilterStep
    {
        public CssFilterStep(Uri uri)
        {
            Uri = uri;
            Function = null;
        }

        public CssFilterStep(CssFilterFunction function)
        {
            Uri = null;
            Function = function;
        }

        public Uri? Uri { get; }

        public CssFilterFunction? Function { get; }
    }

    private SKImageFilter? GetGraphic(SKPicture skPicture, SKRect cullRect)
    {
        var skImageFilter = SKImageFilter.CreatePicture(skPicture, cullRect);
        return skImageFilter;
    }

    private SKImageFilter? GetAlpha(SKPicture skPicture, SKRect cullRect)
    {
        var skImageFilterGraphic = GetGraphic(skPicture, cullRect);

        var matrix = new float[20]
        {
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        };

        var skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
        var skImageFilter = SKImageFilter.CreateColorFilter(skColorFilter, skImageFilterGraphic);

        return skImageFilter;
    }

    private static SvgSceneFilterResult CreateSourceAlphaFilterResult(SKImageFilter sourceGraphic, SKRect cullRect)
    {
        var matrix = new float[20]
        {
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 0f, 0f,
            0f, 0f, 0f, 1f, 0f
        };

        var skColorFilter = SKColorFilter.CreateColorMatrix(matrix);
        var skImageFilter = SKImageFilter.CreateColorFilter(skColorFilter, sourceGraphic, cullRect);
        return new SvgSceneFilterResult(SourceAlpha, skImageFilter, SvgColourInterpolation.SRGB);
    }

    private SKImageFilter? GetPaint(SKPaint skPaint, SKRect cropRect)
    {
        var skImageFilter = SKImageFilter.CreatePaint(skPaint, cropRect);
        return skImageFilter;
    }

    private SKImageFilter GetTransparentBlackImage()
        => GetTransparentBlackImage(_skFilterRegion);

    private static SKImageFilter GetTransparentBlackImage(SKRect region)
        => GetTransparentBlackFilter(region, isAlphaOnly: false);

    private SKImageFilter GetTransparentBlackAlpha()
        => GetTransparentBlackAlpha(_skFilterRegion);

    private static SKImageFilter GetTransparentBlackAlpha(SKRect region)
        => GetTransparentBlackFilter(region, isAlphaOnly: true);

    private static SKImageFilter GetTransparentBlackFilter(SKRect region, bool isAlphaOnly)
    {
        if (isAlphaOnly)
        {
            return CreateAlphaOnlyFilter(GetTransparentBlackFilter(region, isAlphaOnly: false));
        }

        if (!CanCacheTransparentBlackRegion(region))
        {
            return CreateTransparentBlackFilter(region);
        }

        var cacheKey = new TransparentBlackFilterCacheKey(region);
        lock (s_transparentBlackFilterCacheLock)
        {
            if (s_transparentBlackFilterCache.TryGetValue(cacheKey, out var cached))
            {
                return cached;
            }

            var filter = CreateTransparentBlackFilter(region);
            if (s_transparentBlackFilterCache.Count >= MaxTransparentBlackFilterCacheEntries)
            {
                s_transparentBlackFilterCache.Clear();
            }

            s_transparentBlackFilterCache[cacheKey] = filter;
            return filter;
        }
    }
}
