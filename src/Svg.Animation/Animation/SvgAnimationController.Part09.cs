using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Text;
using SkiaSharp;
using Svg.Transforms;

namespace Svg.Skia;

public sealed partial class SvgAnimationController
{

    private static string CombineTransformValue(string? baseValue, string transformValue)
    {
        if (!SvgAnimationParser.TryGetTrimmedString(transformValue, out var trimmedTransformValue))
        {
            return string.Empty;
        }

        if (!SvgAnimationParser.TryGetTrimmedString(baseValue, out var trimmedBaseValue))
        {
            return trimmedTransformValue;
        }

        return string.Concat(trimmedBaseValue, " ", trimmedTransformValue);
    }

    private static string? ResolveCurrentComposedBaseValue(string? currentComposedValue, string? fallbackBaseValue)
    {
        if (!string.IsNullOrWhiteSpace(currentComposedValue))
        {
            return currentComposedValue;
        }

        return fallbackBaseValue;
    }

    private static bool TryResolveAdditiveBaseValue(
        AnimationBinding binding,
        SvgAnimationValueElement animation,
        string? currentComposedValue,
        out string baseValue)
    {
        baseValue = ResolveCurrentComposedBaseValue(currentComposedValue, binding.BaseValueString) ?? string.Empty;
        if (!string.IsNullOrWhiteSpace(baseValue))
        {
            return true;
        }

        if (UsesImplicitBaseValue(binding, animation))
        {
            baseValue = string.Empty;
            return false;
        }

        return false;
    }

    private static bool IsPointerTimingEventType(SvgAnimationTimingEventType eventType)
    {
        return eventType is SvgAnimationTimingEventType.Move or
               SvgAnimationTimingEventType.Press or
               SvgAnimationTimingEventType.Release or
               SvgAnimationTimingEventType.Enter or
               SvgAnimationTimingEventType.Leave or
               SvgAnimationTimingEventType.Wheel or
               SvgAnimationTimingEventType.Click;
    }

    private static SvgAnimationTimingEventType ToTimingEventType(SvgPointerEventType eventType)
    {
        return eventType switch
        {
            SvgPointerEventType.Move => SvgAnimationTimingEventType.Move,
            SvgPointerEventType.Press => SvgAnimationTimingEventType.Press,
            SvgPointerEventType.Release => SvgAnimationTimingEventType.Release,
            SvgPointerEventType.Enter => SvgAnimationTimingEventType.Enter,
            SvgPointerEventType.Leave => SvgAnimationTimingEventType.Leave,
            SvgPointerEventType.Wheel => SvgAnimationTimingEventType.Wheel,
            SvgPointerEventType.Click => SvgAnimationTimingEventType.Click,
            _ => throw new ArgumentOutOfRangeException(nameof(eventType))
        };
    }

    private static string CreateEventInstanceKey(SvgElementAddress address, SvgAnimationTimingEventType eventType)
    {
        return string.Concat(address.Key, "|", ((int)eventType).ToString(CultureInfo.InvariantCulture));
    }

    private static string CreateAccessKeyEventInstanceKey(string accessKey)
    {
        return string.Concat("accessKey|", NormalizeAccessKey(accessKey));
    }

    private static bool TryNormalizeAccessKey(string? accessKey, out string normalizedAccessKey)
    {
        normalizedAccessKey = string.Empty;
        if (string.IsNullOrWhiteSpace(accessKey))
        {
            return false;
        }

        normalizedAccessKey = NormalizeAccessKey(accessKey!);
        return normalizedAccessKey.Length > 0;
    }

    private static string NormalizeAccessKey(string accessKey)
    {
        return accessKey.Trim().ToUpperInvariant();
    }

    private static object? GetAttributeValue(SvgElement element, string attributeName)
    {
        return element.GetAnimationValue(attributeName);
    }

    private static ISvgPropertyDescriptor? GetAttributePropertyDescriptor(SvgElement element, string attributeName)
    {
        return element.Properties.TryGetValue(attributeName, out var propertyDescriptor)
            ? propertyDescriptor
            : null;
    }

    private static bool SetAttributeValue(SvgElement element, string attributeName, string value)
    {
        return element.TrySetAnimationValue(attributeName, value);
    }

    private static bool ClearAttributeValue(SvgElement element, string attributeName)
    {
        return element.ClearAnimationValue(attributeName);
    }

    private static string? ConvertAttributeValueToString(object? value)
    {
        if (value is null)
        {
            return null;
        }

        return value switch
        {
            string stringValue => stringValue,
            _ => value.ToString()
        };
    }

    private static bool IsPaintServerType(Type? type)
    {
        return type is not null && typeof(SvgPaintServer).IsAssignableFrom(type);
    }

    private static float Lerp(float from, float to, float progress)
    {
        return from + ((to - from) * Clamp01(progress));
    }

    private static TimeSpan Multiply(TimeSpan duration, double factor)
    {
        if (factor <= 0d || duration <= TimeSpan.Zero)
        {
            return TimeSpan.Zero;
        }

        var ticks = duration.Ticks * factor;
        if (ticks >= TimeSpan.MaxValue.Ticks)
        {
            return TimeSpan.MaxValue;
        }

        return TimeSpan.FromTicks((long)Math.Round(ticks, MidpointRounding.AwayFromZero));
    }

    private static TimeSpan? MinDuration(TimeSpan? left, TimeSpan right)
    {
        if (!left.HasValue)
        {
            return right;
        }

        return left.Value <= right ? left : right;
    }

    private static TimeSpan? MaxDuration(TimeSpan? left, TimeSpan right)
    {
        if (!left.HasValue)
        {
            return left;
        }

        return left.Value >= right ? left : right;
    }

    private static int ClampIterationIndex(long iterationIndex)
    {
        if (iterationIndex <= 0)
        {
            return 0;
        }

        return iterationIndex >= int.MaxValue
            ? int.MaxValue
            : (int)iterationIndex;
    }

    private static float Clamp01(float value)
    {
        if (value < 0f)
        {
            return 0f;
        }

        if (value > 1f)
        {
            return 1f;
        }

        return value;
    }

    private void ThrowIfDisposed()
    {
        if (_disposed)
        {
            throw new ObjectDisposedException(nameof(SvgAnimationController));
        }
    }
}
