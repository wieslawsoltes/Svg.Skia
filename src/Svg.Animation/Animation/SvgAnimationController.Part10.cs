using System;
using System.Collections.Generic;

namespace Svg.Skia;

public sealed partial class SvgAnimationController
{
    // String-typed properties whose SVG 1.1 grammar is a closed keyword list.
    private static readonly Dictionary<string, string[]> s_keywordAttributeValues = new(StringComparer.Ordinal)
    {
        ["visibility"] = new[] { "visible", "hidden", "collapse" },
        ["display"] = new[]
        {
            "inline", "block", "list-item", "run-in", "compact", "marker", "table", "inline-table",
            "table-row-group", "table-header-group", "table-footer-group", "table-row",
            "table-column-group", "table-column", "table-cell", "table-caption", "none",
            "inline-block", "flex", "inline-flex", "grid", "inline-grid", "contents"
        },
    };

    /// <summary>
    /// SVG 1.1 19.2.9 (animate.ValueAttributes#10–#12) and 19.2.13 (animate.SetElement#1): every
    /// value of an animation must be legal for the target attribute, otherwise the animation is in
    /// error. Like Chrome, an animation with any illegal <c>values</c>, <c>from</c>, <c>to</c> or
    /// <c>by</c> entry contributes nothing, so the base value shows. The result is cached on the
    /// binding.
    /// </summary>
    private static bool AreAuthoredValuesLegal(AnimationBinding binding, SvgAnimationElement animation)
    {
        return binding.GetAuthoredValuesLegal(() => ComputeAuthoredValuesLegal(binding, animation));
    }

    private static bool ComputeAuthoredValuesLegal(AnimationBinding binding, SvgAnimationElement animation)
    {
        switch (animation)
        {
            case SvgSet set:
                return !SvgAnimationParser.TryGetTrimmedString(set.To, out var setValue) ||
                       IsLegalAnimationValue(binding, setValue);
            case SvgAnimateTransform or SvgAnimateMotion:
                // Transform lists and motion pairs have their own parsers.
                return true;
            case SvgAnimationValueElement valueElement:
                return AreLegalAnimationValues(binding, AuthoredValues(valueElement));
            default:
                return true;
        }
    }

    private static IEnumerable<string> AuthoredValues(SvgAnimationValueElement animation)
    {
        var values = SvgAnimationParser.SplitSemicolonList(animation.Values);
        if (values.Count > 0)
        {
            foreach (var value in values)
            {
                yield return value;
            }

            yield break;
        }

        if (SvgAnimationParser.TryGetTrimmedString(animation.From, out var fromValue))
        {
            yield return fromValue;
        }

        if (SvgAnimationParser.TryGetTrimmedString(animation.To, out var toValue))
        {
            yield return toValue;
        }
        else if (SvgAnimationParser.TryGetTrimmedString(animation.By, out var byValue))
        {
            yield return byValue;
        }
    }

    private static bool AreLegalAnimationValues(AnimationBinding binding, IEnumerable<string> values)
    {
        foreach (var value in values)
        {
            if (!IsLegalAnimationValue(binding, value))
            {
                return false;
            }
        }

        return true;
    }

    /// <summary>
    /// Whether <paramref name="value"/> is legal for the binding's attribute. Only typed attributes
    /// are checked (lengths, numbers, enumerations, paints); free-form string attributes and
    /// attributes without a known type accept any value. <c>inherit</c> is always legal.
    /// </summary>
    private static bool IsLegalAnimationValue(AnimationBinding binding, string value)
    {
        var trimmed = value.Trim();
        if (trimmed.Length == 0)
        {
            return false;
        }

        if (string.Equals(trimmed, "inherit", StringComparison.Ordinal))
        {
            return true;
        }

        if (s_keywordAttributeValues.TryGetValue(binding.AttributeName, out var keywords))
        {
            return Array.IndexOf(keywords, trimmed) >= 0;
        }

        if (string.Equals(binding.AttributeName, "d", StringComparison.Ordinal))
        {
            // SVG 1.1 8.3.1: path data starts with a moveto and consists of commands and numbers.
            return TryTokenizePathData(trimmed, out var tokens) &&
                   tokens.Count > 0 &&
                   tokens[0].IsCommand &&
                   tokens[0].Command is 'M' or 'm';
        }

        var type = binding.PropertyType;
        if (type is null || type == typeof(string))
        {
            return true;
        }

        if (type == typeof(float) || type == typeof(double))
        {
            // A <number>: Chrome also rejects percentages here (opacity values="0;50%;1").
            return SvgAnimationParser.TryParseInvariantFloat(trimmed, out _);
        }

        if (IsPaintServerType(type))
        {
            return IsLegalPaintValue(trimmed);
        }

        if (type.IsEnum)
        {
            // Without a converter the grammar is unknown, so the value is accepted.
            return binding.ValueConverter is null ||
                   TryConvertStringToType(trimmed, type, binding.ValueConverter, binding.ValueContext, out _) ||
                   IsEnumName(type, trimmed);
        }

        if (type == typeof(SvgUnit) || type == typeof(int))
        {
            return TryConvertStringToType(trimmed, type, binding.ValueConverter, binding.ValueContext, out _);
        }

        return true;
    }

    /// <summary>
    /// A paint is legal when the paint parser accepts it: <c>none</c>, <c>currentColor</c>,
    /// <c>url(...)</c> with an optional fallback, or a colour.
    /// </summary>
    private static bool IsLegalPaintValue(string value)
    {
        try
        {
            return s_paintServerConverter.ConvertFrom(null, System.Globalization.CultureInfo.InvariantCulture, value) is SvgPaintServer paint &&
                   (paint is not SvgColourServer colour || !colour.Colour.IsEmpty);
        }
        catch
        {
            return false;
        }
    }

    private static bool IsEnumName(Type enumType, string value)
    {
        foreach (var name in Enum.GetNames(enumType))
        {
            if (string.Equals(name, value, StringComparison.OrdinalIgnoreCase))
            {
                return true;
            }
        }

        return false;
    }
}
