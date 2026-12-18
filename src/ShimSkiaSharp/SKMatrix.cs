// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;

namespace ShimSkiaSharp;

public struct SKMatrix : IEquatable<SKMatrix>
{
    public float ScaleX { get; set; }

    public float SkewX { get; set; }

    public float TransX { get; set; }

    public float ScaleY { get; set; }

    public float SkewY { get; set; }

    public float TransY { get; set; }

    public float Persp0 { get; set; }

    public float Persp1 { get; set; }

    public float Persp2 { get; set; }

    internal const float DegreesToRadians = (float)Math.PI / 180.0f;

    public static readonly SKMatrix Empty;

    public static readonly SKMatrix Identity = new() { ScaleX = 1, ScaleY = 1, Persp2 = 1 };

    public bool IsIdentity => Equals(Identity);

    public static SKMatrix CreateIdentity()
    {
        return new() { ScaleX = 1, ScaleY = 1, Persp2 = 1 };
    }

    public static SKMatrix CreateTranslation(float x, float y)
    {
        if (x == 0 && y == 0)
        {
            return Identity;
        }

        return new SKMatrix
        {
            ScaleX = 1,
            ScaleY = 1,
            TransX = x,
            TransY = y,
            Persp2 = 1,
        };
    }

    public static SKMatrix CreateScale(float x, float y)
    {
        // ReSharper disable CompareOfFloatsByEqualityOperator
        if (x == 1 && y == 1)
        {
            return Identity;
        }
        // ReSharper restore CompareOfFloatsByEqualityOperator

        return new SKMatrix
        {
            ScaleX = x,
            ScaleY = y,
            Persp2 = 1,
        };
    }

    public static SKMatrix CreateScale(float x, float y, float pivotX, float pivotY)
    {
        // ReSharper disable CompareOfFloatsByEqualityOperator
        if (x == 1 && y == 1)
        {
            return Identity;
        }
        // ReSharper restore CompareOfFloatsByEqualityOperator

        var tx = pivotX - x * pivotX;
        var ty = pivotY - y * pivotY;

        return new SKMatrix
        {
            ScaleX = x,
            ScaleY = y,
            TransX = tx,
            TransY = ty,
            Persp2 = 1,
        };
    }

    public static SKMatrix CreateRotation(float radians)
    {
        if (radians == 0)
        {
            return Identity;
        }

        var sin = (float)Math.Sin(radians);
        var cos = (float)Math.Cos(radians);

        var matrix = Identity;
        SetSinCos(ref matrix, sin, cos);
        return matrix;
    }

    public static SKMatrix CreateRotation(float radians, float pivotX, float pivotY)
    {
        if (radians == 0)
        {
            return Identity;
        }

        var sin = (float)Math.Sin(radians);
        var cos = (float)Math.Cos(radians);

        var matrix = Identity;
        SetSinCos(ref matrix, sin, cos, pivotX, pivotY);
        return matrix;
    }

    public static SKMatrix CreateRotationDegrees(float degrees)
    {
        if (degrees == 0)
        {
            return Identity;
        }

        return CreateRotation(degrees * DegreesToRadians);
    }

    public static SKMatrix CreateRotationDegrees(float degrees, float pivotX, float pivotY)
    {
        if (degrees == 0)
        {
            return Identity;
        }

        return CreateRotation(degrees * DegreesToRadians, pivotX, pivotY);
    }

    public static SKMatrix CreateSkew(float x, float y)
    {
        if (x == 0 && y == 0)
        {
            return Identity;
        }

        return new SKMatrix
        {
            ScaleX = 1,
            SkewX = x,
            SkewY = y,
            ScaleY = 1,
            Persp2 = 1,
        };
    }

    private static void SetSinCos(ref SKMatrix matrix, float sin, float cos)
    {
        matrix.ScaleX = cos;
        matrix.SkewX = -sin;
        matrix.TransX = 0;
        matrix.SkewY = sin;
        matrix.ScaleY = cos;
        matrix.TransY = 0;
        matrix.Persp0 = 0;
        matrix.Persp1 = 0;
        matrix.Persp2 = 1;
    }

    private static void SetSinCos(ref SKMatrix matrix, float sin, float cos, float pivotx, float pivoty)
    {
        var oneMinusCos = 1 - cos;
        matrix.ScaleX = cos;
        matrix.SkewX = -sin;
        matrix.TransX = Dot(sin, pivoty, oneMinusCos, pivotx);
        matrix.SkewY = sin;
        matrix.ScaleY = cos;
        matrix.TransY = Dot(-sin, pivotx, oneMinusCos, pivoty);
        matrix.Persp0 = 0;
        matrix.Persp1 = 0;
        matrix.Persp2 = 1;
    }

    private static float Dot(float a, float b, float c, float d)
    {
        return a * b + c * d;
    }

    private static float MulAddMul(float a, float b, float c, float d)
    {
        return (float)(a * (double)b + c * (double)d);
    }

    private static SKMatrix Concat(SKMatrix a, SKMatrix b)
    {
        return new()
        {
            ScaleX = MulAddMul(a.ScaleX, b.ScaleX, a.SkewX, b.SkewY),
            SkewX = MulAddMul(a.ScaleX, b.SkewX, a.SkewX, b.ScaleY),
            TransX = MulAddMul(a.ScaleX, b.TransX, a.SkewX, b.TransY) + a.TransX,
            SkewY = MulAddMul(a.SkewY, b.ScaleX, a.ScaleY, b.SkewY),
            ScaleY = MulAddMul(a.SkewY, b.SkewX, a.ScaleY, b.ScaleY),
            TransY = MulAddMul(a.SkewY, b.TransX, a.ScaleY, b.TransY) + a.TransY,
            Persp0 = 0,
            Persp1 = 0,
            Persp2 = 1
        };
    }

    public SKMatrix(float scaleX, float skewX, float transX, float skewY, float scaleY, float transY, float persp0, float persp1, float persp2)
    {
        ScaleX = scaleX;
        SkewX = skewX;
        TransX = transX;
        SkewY = skewY;
        ScaleY = scaleY;
        TransY = transY;
        Persp0 = persp0;
        Persp1 = persp1;
        Persp2 = persp2;
    }

    public readonly SKMatrix PreConcat(SKMatrix matrix)
    {
        return Concat(this, matrix);
    }

    public readonly SKMatrix PostConcat(SKMatrix matrix)
    {
        return Concat(matrix, this);
    }

    public readonly SKRect MapRect(SKRect source)
    {
        var tl = MapPoint(new SKPoint(source.Left, source.Top));
        var tr = MapPoint(new SKPoint(source.Right, source.Top));
        var br = MapPoint(new SKPoint(source.Right, source.Bottom));
        var bl = MapPoint(new SKPoint(source.Left, source.Bottom));

        var left = Math.Min(Math.Min(tl.X, tr.X), Math.Min(br.X, bl.X));
        var top = Math.Min(Math.Min(tl.Y, tr.Y), Math.Min(br.Y, bl.Y));
        var right = Math.Max(Math.Max(tl.X, tr.X), Math.Max(br.X, bl.X));
        var bottom = Math.Max(Math.Max(tl.Y, tr.Y), Math.Max(br.Y, bl.Y));

        return new SKRect(left, top, right, bottom);
    }

    public void MapRect(ref SKRect rect)
    {
        rect = MapRect(rect);
    }

    public readonly SKPoint MapPoint(SKPoint source)
    {
        return new SKPoint(
            source.X * ScaleX + source.Y * SkewX + TransX,
            source.X * SkewY + source.Y * ScaleY + TransY);
    }

    public bool TryInvert(out SKMatrix inverse)
    {
        var det = ScaleX * ScaleY - SkewX * SkewY;
        if (det == 0)
        {
            inverse = Identity;
            return false;
        }

        var invDet = 1f / det;

        inverse = new SKMatrix
        {
            ScaleX = ScaleY * invDet,
            SkewX = -SkewX * invDet,
            TransX = (SkewX * TransY - ScaleY * TransX) * invDet,
            SkewY = -SkewY * invDet,
            ScaleY = ScaleX * invDet,
            TransY = (SkewY * TransX - ScaleX * TransY) * invDet,
            Persp0 = 0,
            Persp1 = 0,
            Persp2 = 1
        };

        return true;
    }

    /// <summary>
    /// Compares all nine elements. The perspective row of a matrix built without one
    /// (<c>Persp0 = Persp1 = Persp2 = 0</c>) is read as the affine row <c>(0, 0, 1)</c>.
    /// Elements compare with <see cref="float.Equals(float)"/>, so equality is reflexive for NaN.
    /// </summary>
    public bool Equals(SKMatrix other)
    {
        return ScaleX.Equals(other.ScaleX) &&
               SkewY.Equals(other.SkewY) &&
               SkewX.Equals(other.SkewX) &&
               ScaleY.Equals(other.ScaleY) &&
               TransX.Equals(other.TransX) &&
               TransY.Equals(other.TransY) &&
               Persp0.Equals(other.Persp0) &&
               Persp1.Equals(other.Persp1) &&
               NormalizedPersp2.Equals(other.NormalizedPersp2);
    }

    private float NormalizedPersp2 => Persp0 == 0f && Persp1 == 0f && Persp2 == 0f ? 1f : Persp2;

    public override bool Equals(object? obj) => obj is SKMatrix other && Equals(other);

    /// <summary>
    /// Order-sensitive hash of all nine elements, consistent with <see cref="Equals(SKMatrix)"/>:
    /// rotations by θ and −θ, and transposed scales, no longer collide.
    /// </summary>
    public override int GetHashCode()
    {
        var hash = 2166136261u;
        hash = Mix(hash, ScaleX);
        hash = Mix(hash, SkewX);
        hash = Mix(hash, TransX);
        hash = Mix(hash, SkewY);
        hash = Mix(hash, ScaleY);
        hash = Mix(hash, TransY);
        hash = Mix(hash, Persp0);
        hash = Mix(hash, Persp1);
        hash = Mix(hash, NormalizedPersp2);
        return unchecked((int)hash);
    }

    // Rotate-xor-multiply: the rotation moves each element's sign bit to a different position, so
    // values that differ only in sign and swap places (rotations by θ and −θ) do not cancel out.
    private static uint Mix(uint hash, float value)
    {
        unchecked
        {
            hash = ((hash << 5) | (hash >> 27)) ^ (uint)HashElement(value);
            return hash * 0x9E3779B1u;
        }
    }

    private static int HashElement(float value)
    {
        if (float.IsNaN(value))
        {
            return int.MinValue;
        }

        // 0 and -0 are equal, so they must hash alike.
        return value == 0f ? 0 : value.GetHashCode();
    }

    public static bool operator ==(SKMatrix value1, SKMatrix value2)
    {
        return value1.Equals(value2);
    }

    public static bool operator !=(SKMatrix value1, SKMatrix value2)
    {
        return !value1.Equals(value2);
    }

    public static SKMatrix operator *(SKMatrix value1, SKMatrix value2)
    {
        return value1.PreConcat(value2);
    }

    public override string ToString()
    {
        return FormattableString.Invariant($"{ScaleX}, {SkewX}, {TransX}, {SkewY}, {ScaleY}, {TransY}");
    }
}
