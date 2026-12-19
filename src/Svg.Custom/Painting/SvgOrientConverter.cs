using System;
using System.ComponentModel;
using System.Globalization;

namespace Svg.DataTypes
{
    /// <summary>
    /// Svg.Custom override of the upstream marker <c>orient</c> converter.
    ///
    /// SVG 1.1 4.2 (types.BasicDataTypes#3, #4): an &lt;angle&gt; is a &lt;number&gt; optionally
    /// followed by one of the lower-case unit identifiers deg, grad or rad (turn is accepted as in
    /// CSS Values 3); without a unit the value is in degrees. The upstream converter only accepted
    /// unit-less numbers and parsed them with the current culture, so "45deg" was dropped and
    /// "22.5" became 225 under cultures that use ',' as the decimal separator.
    /// </summary>
    public sealed class SvgOrientConverter : TypeConverter
    {
        public override object ConvertFrom(ITypeDescriptorContext context, CultureInfo culture, object value)
        {
            if (value == null)
                return new SvgOrient();

            if (!(value is string))
                throw new ArgumentOutOfRangeException("value must be a string.");

            var text = value.ToString().Trim();
            switch (text)
            {
                case "auto":
                    return new SvgOrient(true);
                case "auto-start-reverse":
                    return new SvgOrient(true, true);
                default:
                    if (!TryParseAngle(text, out var degrees))
                        throw new ArgumentOutOfRangeException("value must be a valid angle.");
                    return new SvgOrient(degrees);
            }
        }

        /// <summary>
        /// Parses an SVG &lt;angle&gt; to degrees using the invariant culture.
        /// </summary>
        internal static bool TryParseAngle(string text, out float degrees)
        {
            return TryParseAngle(text, ignoreUnitCase: false, out degrees);
        }

        /// <summary>
        /// Parses an SVG &lt;angle&gt; to degrees. SVG 1.1 4.2 (types.BasicDataTypes#1): in a style
        /// sheet or a 'style' attribute the unit identifiers are case-insensitive (CSS2); in an
        /// attribute they are lower-case only (types.BasicDataTypes#4).
        /// </summary>
        internal static bool TryParseAngle(string text, bool ignoreUnitCase, out float degrees)
        {
            degrees = 0f;
            var comparison = ignoreUnitCase ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
            var unitScale = 1d;
            var number = text;
            if (text.EndsWith("grad", comparison))
            {
                unitScale = 0.9d;
                number = text.Substring(0, text.Length - 4);
            }
            else if (text.EndsWith("deg", comparison))
            {
                number = text.Substring(0, text.Length - 3);
            }
            else if (text.EndsWith("rad", comparison))
            {
                unitScale = 180d / Math.PI;
                number = text.Substring(0, text.Length - 3);
            }
            else if (text.EndsWith("turn", comparison))
            {
                unitScale = 360d;
                number = text.Substring(0, text.Length - 4);
            }

            if (number.Length == 0 || char.IsWhiteSpace(number[number.Length - 1])
                || !double.TryParse(number, NumberStyles.Float, CultureInfo.InvariantCulture, out var parsed)
                || double.IsNaN(parsed) || double.IsInfinity(parsed))
            {
                return false;
            }

            degrees = (float)(parsed * unitScale);
            return true;
        }

        public override bool CanConvertFrom(ITypeDescriptorContext context, Type sourceType)
        {
            if (sourceType == typeof(string))
                return true;

            return base.CanConvertFrom(context, sourceType);
        }

        public override bool CanConvertTo(ITypeDescriptorContext context, Type destinationType)
        {
            if (destinationType == typeof(string))
                return true;

            return base.CanConvertTo(context, destinationType);
        }

        public override object ConvertTo(ITypeDescriptorContext context, CultureInfo culture, object value, Type destinationType)
        {
            return base.ConvertTo(context, culture, value, destinationType);
        }
    }
}
