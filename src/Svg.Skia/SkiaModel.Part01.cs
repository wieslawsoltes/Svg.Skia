using System;
using System.Collections.Generic;
using System.Runtime.CompilerServices;
using ShimSkiaSharp;
using Svg.Skia.TypefaceProviders;

namespace Svg.Skia;

public partial class SkiaModel
{

    private TypefaceResolution ResolveSKTypeface(SKTypeface? typeface)
    {
        var fontFamily = typeface?.FamilyName;
        var fontWeight = ToSKFontStyleWeight(typeface?.FontWeight ?? SKFontStyleWeight.Normal);
        var fontWidth = ToSKFontStyleWidth(typeface?.FontWidth ?? SKFontStyleWidth.Normal);
        var fontStyle = ToSKFontStyleSlant(typeface?.FontSlant ?? SKFontStyleSlant.Upright);
        var style = new SkiaSharp.SKFontStyle(fontWeight, fontWidth, fontStyle);
        var cacheKey = new TypefaceKey(fontFamily, fontWeight, fontWidth, fontStyle);

        EnsureTypefaceProviderCaches();

        if (_typefaceCache.TryGetValue(cacheKey, out var cached))
        {
            if (cached.Typeface.Handle != IntPtr.Zero)
            {
                return cached;
            }

            _typefaceCache.TryRemove(cacheKey, out _);
        }

        const bool browserCompatibleFontFallback = true;
        foreach (var candidate in EnumerateFontFamilyCandidates(fontFamily, browserCompatibleFontFallback))
        {
            foreach (var typefaceProvider in EnumerateEffectiveTypefaceProviders())
            {
                var providerTypeface = ResolveProviderTypeface(typefaceProvider, candidate, fontWeight, fontWidth, fontStyle);
                if (providerTypeface is { } && providerTypeface.Handle != IntPtr.Zero)
                {
                    var resolvedProviderTypeface = ApplyVariableFontWeight(providerTypeface, style);
                    return CacheTypefaceResolution(cacheKey, resolvedProviderTypeface, ShouldSuppressSyntheticBold(typefaceProvider, candidate, resolvedProviderTypeface));
                }
            }

            var resolved = ResolveTypeface(candidate, style);
            if (resolved is { } &&
                resolved.Handle != IntPtr.Zero &&
                IsAcceptableResolvedFamily(candidate, resolved))
            {
                return CacheTypefaceResolution(cacheKey, resolved, suppressSyntheticBold: false);
            }
        }

        if (!string.IsNullOrWhiteSpace(fontFamily))
        {
            foreach (var candidate in EnumerateFontFamilyCandidates("serif", browserCompatibleFontFallback))
            {
                foreach (var typefaceProvider in EnumerateEffectiveTypefaceProviders())
                {
                    var providerTypeface = ResolveProviderTypeface(typefaceProvider, candidate, fontWeight, fontWidth, fontStyle);
                    if (providerTypeface is { } && providerTypeface.Handle != IntPtr.Zero)
                    {
                        var resolvedProviderTypeface = ApplyVariableFontWeight(providerTypeface, style);
                        return CacheTypefaceResolution(cacheKey, resolvedProviderTypeface, ShouldSuppressSyntheticBold(typefaceProvider, candidate, resolvedProviderTypeface));
                    }
                }

                var resolved = ResolveTypeface(candidate, style);
                if (resolved is { } &&
                    resolved.Handle != IntPtr.Zero &&
                    IsAcceptableResolvedFamily(candidate, resolved))
                {
                    return CacheTypefaceResolution(cacheKey, resolved, suppressSyntheticBold: false);
                }
            }
        }

        foreach (var typefaceProvider in EnumerateEffectiveTypefaceProviders())
        {
            var providerTypeface = ResolveProviderTypeface(typefaceProvider, SkiaSharp.SKTypeface.Default.FamilyName, fontWeight, fontWidth, fontStyle);
            if (providerTypeface is { } && providerTypeface.Handle != IntPtr.Zero)
            {
                var resolvedProviderTypeface = ApplyVariableFontWeight(providerTypeface, style);
                return CacheTypefaceResolution(cacheKey, resolvedProviderTypeface, ShouldSuppressSyntheticBold(typefaceProvider, SkiaSharp.SKTypeface.Default.FamilyName, resolvedProviderTypeface));
            }
        }

        var defaultTypeface = SkiaSharp.SKTypeface.FromFamilyName(null, fontWeight, fontWidth, fontStyle);
        if (defaultTypeface is { } && defaultTypeface.Handle == IntPtr.Zero)
        {
            defaultTypeface = null;
        }

        if (defaultTypeface is { })
        {
            defaultTypeface = RecoverRequestedStyle(defaultTypeface, style);
        }

        var fallback = defaultTypeface ?? SkiaSharp.SKTypeface.Default;
        return CacheTypefaceResolution(cacheKey, fallback, suppressSyntheticBold: false);
    }

    // When a font manager resolves a typeface to a concrete family but drops the requested
    // style (slant/weight/width) - which SkiaSharp 4 does on macOS for null/empty/generic
    // family names - re-query the resolved concrete family name with the requested style and
    // keep the result only when it is a strictly better style match.
    private static SkiaSharp.SKTypeface RecoverRequestedStyle(
        SkiaSharp.SKTypeface resolved,
        SkiaSharp.SKFontStyle style)
    {
        if (IsExactStyleMatch(resolved, style))
        {
            return resolved;
        }

        var familyName = resolved.FamilyName;
        if (string.IsNullOrEmpty(familyName))
        {
            return resolved;
        }

        var restyled = SkiaSharp.SKTypeface.FromFamilyName(familyName, style);
        if (restyled is { } && restyled.Handle != IntPtr.Zero &&
            IsBetterStyleMatch(restyled, resolved, style))
        {
            resolved.Dispose();
            return restyled;
        }

        restyled?.Dispose();

        var varied = ApplyVariableFontWeight(resolved, style);
        if (!ReferenceEquals(varied, resolved))
        {
            resolved.Dispose();
            return varied;
        }

        return resolved;
    }

    private static SkiaSharp.SKTypeface ApplyVariableFontWeight(
        SkiaSharp.SKTypeface typeface,
        SkiaSharp.SKFontStyle style)
    {
        var axes = typeface.VariationDesignParameters;
        if (axes.Length == 0)
        {
            return typeface;
        }

        var weightTag = SkiaSharp.SKFourByteTag.Parse("wght");
        var weightAxis = default(SkiaSharp.SKFontVariationAxis?);
        for (var i = 0; i < axes.Length; i++)
        {
            if (axes[i].Tag == weightTag)
            {
                weightAxis = axes[i];
                break;
            }
        }

        if (weightAxis is not { } axis)
        {
            return typeface;
        }

        var requestedWeight = Math.Min(Math.Max(style.Weight, axis.Min), axis.Max);
        var position = typeface.VariationDesignPosition;
        var weightCoordinateIndex = -1;
        for (var i = 0; i < position.Length; i++)
        {
            if (position[i].Axis == weightTag)
            {
                weightCoordinateIndex = i;
                break;
            }
        }

        if (weightCoordinateIndex >= 0 && position[weightCoordinateIndex].Value == requestedWeight)
        {
            return typeface;
        }

        if (weightCoordinateIndex < 0)
        {
            Array.Resize(ref position, position.Length + 1);
            weightCoordinateIndex = position.Length - 1;
            position[weightCoordinateIndex].Axis = weightTag;
        }

        position[weightCoordinateIndex].Value = requestedWeight;
        var varied = typeface.Clone(position);
        if (varied is { } && varied.Handle != IntPtr.Zero)
        {
            return varied;
        }

        varied?.Dispose();
        return typeface;
    }

    private static bool IsExactStyleMatch(SkiaSharp.SKTypeface typeface, SkiaSharp.SKFontStyle style)
    {
        return typeface.FontSlant == style.Slant &&
               typeface.FontWeight == style.Weight &&
               typeface.FontWidth == style.Width;
    }

    private static bool IsBetterStyleMatch(
        SkiaSharp.SKTypeface candidate,
        SkiaSharp.SKTypeface current,
        SkiaSharp.SKFontStyle requested)
    {
        return CompareStyleMatch(
            candidate.FontWeight,
            candidate.FontWidth,
            candidate.FontSlant,
            current.FontWeight,
            current.FontWidth,
            current.FontSlant,
            requested) < 0;
    }

    private static int CompareStyleMatch(
        int candidateWeight,
        int candidateWidth,
        SkiaSharp.SKFontStyleSlant candidateSlant,
        int currentWeight,
        int currentWidth,
        SkiaSharp.SKFontStyleSlant currentSlant,
        SkiaSharp.SKFontStyle requested)
    {
        var compare = SlantMismatch(candidateSlant, requested).CompareTo(SlantMismatch(currentSlant, requested));
        if (compare != 0)
        {
            return compare;
        }

        compare = Math.Abs(candidateWeight - requested.Weight).CompareTo(Math.Abs(currentWeight - requested.Weight));
        if (compare != 0)
        {
            return compare;
        }

        return Math.Abs(candidateWidth - requested.Width).CompareTo(Math.Abs(currentWidth - requested.Width));
    }

    private static int SlantMismatch(SkiaSharp.SKFontStyleSlant slant, SkiaSharp.SKFontStyle requested)
    {
        return slant == requested.Slant ? 0 : 1;
    }

    private static bool IsAcceptableResolvedFamily(string candidate, SkiaSharp.SKTypeface resolved)
    {
        return s_genericFontFamilyMap.ContainsKey(candidate) ||
               s_browserCompatibleGenericFontFamilyMap.ContainsKey(candidate) ||
               string.Equals(resolved.FamilyName, candidate, StringComparison.OrdinalIgnoreCase);
    }

    internal static bool HasExplicitTypeface(SKTypeface? typeface)
    {
        return !string.IsNullOrWhiteSpace(typeface?.FamilyName);
    }

    private TypefaceResolution? ResolveExplicitTypeface(SKTypeface? typeface)
    {
        return HasExplicitTypeface(typeface) ? ResolveSKTypeface(typeface) : null;
    }

    private TypefaceResolution? ResolvePaintTypeface(SKPaint paint)
    {
        return ResolveExplicitTypeface(paint.Typeface);
    }

    internal SkiaSharp.SKPaint? ToSKTextPaint(SKPaint? paint)
    {
        return paint is null
            ? null
            : CreateRenderPaint(paint);
    }

    private TypefaceResolution CacheTypefaceResolution(TypefaceKey cacheKey, SkiaSharp.SKTypeface typeface, bool suppressSyntheticBold)
    {
        var resolution = new TypefaceResolution(typeface, suppressSyntheticBold);
        _typefaceCache.TryAdd(cacheKey, resolution);
        TrimTypefaceCachesIfNeeded();
        return resolution;
    }

    private static bool ShouldSuppressSyntheticBold(ITypefaceProvider typefaceProvider, string candidate, SkiaSharp.SKTypeface providerTypeface)
    {
        if (typefaceProvider is FontManagerTypefaceProvider or DefaultTypefaceProvider or DocumentFontTypefaceProvider)
        {
            return false;
        }

        return !string.Equals(providerTypeface.FamilyName, candidate, StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsGenericFontFamilyName(string candidate)
    {
        return candidate.Equals("serif", StringComparison.OrdinalIgnoreCase) ||
               candidate.Equals("sans-serif", StringComparison.OrdinalIgnoreCase) ||
               candidate.Equals("monospace", StringComparison.OrdinalIgnoreCase) ||
               candidate.Equals("cursive", StringComparison.OrdinalIgnoreCase) ||
               candidate.Equals("fantasy", StringComparison.OrdinalIgnoreCase);
    }

    public SkiaSharp.SKColor ToSKColor(SKColor color)
    {
        return new(color.Red, color.Green, color.Blue, color.Alpha);
    }

    public SkiaSharp.SKColor[] ToSKColors(SKColor[] colors)
    {
        var skColors = new SkiaSharp.SKColor[colors.Length];

        for (var i = 0; i < colors.Length; i++)
        {
            skColors[i] = ToSKColor(colors[i]);
        }

        return skColors;
    }

    public SkiaSharp.SKColorF ToSKColor(SKColorF color)
    {
        return new(color.Red, color.Green, color.Blue, color.Alpha);
    }

    public SkiaSharp.SKColorF[] ToSKColors(SKColorF[] colors)
    {
        var skColors = new SkiaSharp.SKColorF[colors.Length];

        for (var i = 0; i < colors.Length; i++)
        {
            skColors[i] = ToSKColor(colors[i]);
        }

        return skColors;
    }

    public SkiaSharp.SKShaderTileMode ToSKShaderTileMode(SKShaderTileMode shaderTileMode)
    {
        return shaderTileMode switch
        {
            SKShaderTileMode.Clamp => SkiaSharp.SKShaderTileMode.Clamp,
            SKShaderTileMode.Repeat => SkiaSharp.SKShaderTileMode.Repeat,
            SKShaderTileMode.Mirror => SkiaSharp.SKShaderTileMode.Mirror,
            SKShaderTileMode.Decal => SkiaSharp.SKShaderTileMode.Decal,
            _ => SkiaSharp.SKShaderTileMode.Clamp
        };
    }

    private static float[]? GetGradientColorPositions(float[]? colorPos)
    {
        if (colorPos is null)
        {
            return null;
        }

        for (var i = 0; i < colorPos.Length; i++)
        {
            var value = colorPos[i];
            if (float.IsNaN(value) || float.IsNegativeInfinity(value) || float.IsPositiveInfinity(value))
            {
                return null;
            }
        }

        return colorPos;
    }

    public SkiaSharp.SKShader? ToSKShader(SKShader? shader)
    {
        using var processingScope = SvgProcessingLimits.Enter("native picture conversion");
        switch (shader)
        {
            case ColorShader colorShader:
                {
                    return SkiaSharp.SKShader.CreateColor(
                        ToSKColor(colorShader.Color),
                        colorShader.ColorSpace == SKColorSpace.Srgb
                            ? Settings.Srgb
                            : Settings.SrgbLinear);
                }
            case LinearGradientShader linearGradientShader:
                {
                    if (linearGradientShader.Colors is null)
                    {
                        return null;
                    }

                    var colorPos = GetGradientColorPositions(linearGradientShader.ColorPos);
                    if (linearGradientShader.LocalMatrix is { })
                    {
                        return SkiaSharp.SKShader.CreateLinearGradient(
                            ToSKPoint(linearGradientShader.Start),
                            ToSKPoint(linearGradientShader.End),
                            ToSKColors(linearGradientShader.Colors),
                            linearGradientShader.ColorSpace == SKColorSpace.Srgb
                                ? Settings.Srgb
                                : Settings.SrgbLinear,
                            colorPos,
                            ToSKShaderTileMode(linearGradientShader.Mode),
                            ToSKMatrix(linearGradientShader.LocalMatrix.Value));
                    }

                    return SkiaSharp.SKShader.CreateLinearGradient(
                        ToSKPoint(linearGradientShader.Start),
                        ToSKPoint(linearGradientShader.End),
                        ToSKColors(linearGradientShader.Colors),
                        linearGradientShader.ColorSpace == SKColorSpace.Srgb
                            ? Settings.Srgb
                            : Settings.SrgbLinear,
                        colorPos,
                        ToSKShaderTileMode(linearGradientShader.Mode));
                }
            case RadialGradientShader radialGradientShader:
                {
                    if (radialGradientShader.Colors is null)
                    {
                        return null;
                    }

                    var colorPos = GetGradientColorPositions(radialGradientShader.ColorPos);
                    if (radialGradientShader.LocalMatrix is { })
                    {
                        return SkiaSharp.SKShader.CreateRadialGradient(
                            ToSKPoint(radialGradientShader.Center),
                            radialGradientShader.Radius,
                            ToSKColors(radialGradientShader.Colors),
                            radialGradientShader.ColorSpace == SKColorSpace.Srgb
                                ? Settings.Srgb
                                : Settings.SrgbLinear,
                            colorPos,
                            ToSKShaderTileMode(radialGradientShader.Mode),
                            ToSKMatrix(radialGradientShader.LocalMatrix.Value));
                    }

                    return SkiaSharp.SKShader.CreateRadialGradient(
                        ToSKPoint(radialGradientShader.Center),
                        radialGradientShader.Radius,
                        ToSKColors(radialGradientShader.Colors),
                        radialGradientShader.ColorSpace == SKColorSpace.Srgb
                            ? Settings.Srgb
                            : Settings.SrgbLinear,
                        colorPos,
                        ToSKShaderTileMode(radialGradientShader.Mode));
                }
            case TwoPointConicalGradientShader twoPointConicalGradientShader:
                {
                    if (twoPointConicalGradientShader.Colors is null)
                    {
                        return null;
                    }

                    var colorPos = GetGradientColorPositions(twoPointConicalGradientShader.ColorPos);
                    if (twoPointConicalGradientShader.LocalMatrix is { })
                    {
                        return SkiaSharp.SKShader.CreateTwoPointConicalGradient(
                            ToSKPoint(twoPointConicalGradientShader.Start),
                            twoPointConicalGradientShader.StartRadius,
                            ToSKPoint(twoPointConicalGradientShader.End),
                            twoPointConicalGradientShader.EndRadius,
                            ToSKColors(twoPointConicalGradientShader.Colors),
                            twoPointConicalGradientShader.ColorSpace == SKColorSpace.Srgb
                                ? Settings.Srgb
                                : Settings.SrgbLinear,
                            colorPos,
                            ToSKShaderTileMode(twoPointConicalGradientShader.Mode),
                            ToSKMatrix(twoPointConicalGradientShader.LocalMatrix.Value));
                    }

                    return SkiaSharp.SKShader.CreateTwoPointConicalGradient(
                        ToSKPoint(twoPointConicalGradientShader.Start),
                        twoPointConicalGradientShader.StartRadius,
                        ToSKPoint(twoPointConicalGradientShader.End),
                        twoPointConicalGradientShader.EndRadius,
                        ToSKColors(twoPointConicalGradientShader.Colors),
                        twoPointConicalGradientShader.ColorSpace == SKColorSpace.Srgb
                            ? Settings.Srgb
                            : Settings.SrgbLinear,
                        colorPos,
                        ToSKShaderTileMode(twoPointConicalGradientShader.Mode));
                }
            case PictureShader pictureShader:
                {
                    if (pictureShader.Src is null)
                    {
                        return null;
                    }

                    return SkiaSharp.SKShader.CreatePicture(
                        GetRenderPicture(pictureShader.Src),
                        SkiaSharp.SKShaderTileMode.Repeat,
                        SkiaSharp.SKShaderTileMode.Repeat,
                        ToSKMatrix(pictureShader.LocalMatrix),
                        ToSKRect(pictureShader.Tile));
                }
            case PerlinNoiseFractalNoiseShader perlinNoiseFractalNoiseShader:
                {
                    return SkiaSharp.SKShader.CreatePerlinNoiseFractalNoise(
                        perlinNoiseFractalNoiseShader.BaseFrequencyX,
                        perlinNoiseFractalNoiseShader.BaseFrequencyY,
                        perlinNoiseFractalNoiseShader.NumOctaves,
                        perlinNoiseFractalNoiseShader.Seed,
                        ToSKPointI(perlinNoiseFractalNoiseShader.TileSize));
                }
            case PerlinNoiseTurbulenceShader perlinNoiseTurbulenceShader:
                {
                    return SkiaSharp.SKShader.CreatePerlinNoiseTurbulence(
                        perlinNoiseTurbulenceShader.BaseFrequencyX,
                        perlinNoiseTurbulenceShader.BaseFrequencyY,
                        perlinNoiseTurbulenceShader.NumOctaves,
                        perlinNoiseTurbulenceShader.Seed,
                        ToSKPointI(perlinNoiseTurbulenceShader.TileSize));
                }
            default:
                return null;
        }
    }

    public SkiaSharp.SKColorFilter? ToSKColorFilter(SKColorFilter? colorFilter)
    {
        switch (colorFilter)
        {
            case BlendModeColorFilter blendModeColorFilter:
                {
                    return SkiaSharp.SKColorFilter.CreateBlendMode(
                        ToSKColor(blendModeColorFilter.Color),
                        ToSKBlendMode(blendModeColorFilter.Mode));
                }
            case ColorMatrixColorFilter colorMatrixColorFilter:
                {
                    if (colorMatrixColorFilter.Matrix is null)
                    {
                        return null;
                    }
                    return SkiaSharp.SKColorFilter.CreateColorMatrix(colorMatrixColorFilter.Matrix);
                }
            case LumaColorColorFilter _:
                {
                    return SkiaSharp.SKColorFilter.CreateLumaColor();
                }
            case GammaColorFilter gammaColorFilter:
                {
                    return gammaColorFilter.SrgbToLinear
                        ? SkiaSharp.SKColorFilter.CreateSrgbToLinearGamma()
                        : SkiaSharp.SKColorFilter.CreateLinearToSrgbGamma();
                }
            case TableColorFilter tableColorFilter:
                {
                    if (tableColorFilter.TableA is null
                        || tableColorFilter.TableR is null
                        || tableColorFilter.TableG is null
                        || tableColorFilter.TableB is null)
                        return null;
                    {
                        return SkiaSharp.SKColorFilter.CreateTable(
                            tableColorFilter.TableA,
                            tableColorFilter.TableR,
                            tableColorFilter.TableG,
                            tableColorFilter.TableB);
                    }
                }
            default:
                {
                    return null;
                }
        }
    }

    public SkiaSharp.SKColorChannel ToSKColorChannel(SKColorChannel colorChannel)
    {
        return colorChannel switch
        {
            SKColorChannel.R => SkiaSharp.SKColorChannel.R,
            SKColorChannel.G => SkiaSharp.SKColorChannel.G,
            SKColorChannel.B => SkiaSharp.SKColorChannel.B,
            SKColorChannel.A => SkiaSharp.SKColorChannel.A,
            _ => SkiaSharp.SKColorChannel.R
        };
    }
}
