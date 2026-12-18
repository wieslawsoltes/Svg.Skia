using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using ExCSS;
using Svg.Css;

namespace Svg;

internal static partial class SvgCssCompatibilityProcessor
{

    private static bool TryReadDataStylesheet(string dataUri, out string css)
    {
        css = string.Empty;

        var headerStartIndex = 5;
        var headerEndIndex = dataUri.IndexOf(",", headerStartIndex, StringComparison.Ordinal);
        if (headerEndIndex < 0 || headerEndIndex + 1 > dataUri.Length)
        {
            return false;
        }

        var mimeType = "text/plain";
        var charset = "US-ASCII";
        var base64 = false;
        var headers = dataUri.Substring(headerStartIndex, headerEndIndex - headerStartIndex).Split(';');
        var headerIndex = 0;
        if (headers.Length > 0 && headers[0].Contains("/"))
        {
            mimeType = headers[0].Trim();
            charset = string.Empty;
            headerIndex = 1;
        }

        if (!mimeType.Equals(CssMimeType, StringComparison.OrdinalIgnoreCase) &&
            !mimeType.Equals("text/plain", StringComparison.OrdinalIgnoreCase))
        {
            return false;
        }

        for (; headerIndex < headers.Length; headerIndex++)
        {
            var header = headers[headerIndex].Trim();
            if (header.Equals("base64", StringComparison.OrdinalIgnoreCase))
            {
                base64 = true;
                continue;
            }

            var separatorIndex = header.IndexOf('=');
            if (separatorIndex <= 0)
            {
                continue;
            }

            var attribute = header.Substring(0, separatorIndex).Trim();
            if (attribute.Equals("charset", StringComparison.OrdinalIgnoreCase))
            {
                charset = header.Substring(separatorIndex + 1).Trim();
            }
        }

        var data = dataUri.Substring(headerEndIndex + 1);
        if (base64)
        {
            try
            {
                var bytes = Convert.FromBase64String(data);
                var encoding = string.IsNullOrEmpty(charset) ? Encoding.UTF8 : Encoding.GetEncoding(charset);
                css = encoding.GetString(bytes);
                return true;
            }
            catch (Exception ex) when (ex is FormatException or ArgumentException)
            {
                return false;
            }
        }

        try
        {
            css = Uri.UnescapeDataString(data);
            return true;
        }
        catch (UriFormatException)
        {
            return false;
        }
    }

    private static bool AllowsStylesheetResource(
        Uri stylesheetUri,
        Uri? policyBaseUri,
        SvgDocumentLoadOptions? loadOptions,
        SvgExternalResourcePolicy minimumPolicyForData)
    {
        var effectivePolicy = SvgExternalResourceResolver.GetEffectiveExternalResourcePolicy(
            loadOptions ?? new SvgDocumentLoadOptions());
        if (policyBaseUri is not null)
        {
            return SvgExternalResourceResolver.AllowsStylesheetResource(
                stylesheetUri,
                policyBaseUri,
                loadOptions ?? new SvgDocumentLoadOptions(),
                minimumPolicyForData);
        }

        return effectivePolicy switch
        {
            SvgExternalResourcePolicy.Disabled => false,
            SvgExternalResourcePolicy.SameDocumentAndDataOnly => IsDataUri(stylesheetUri) &&
                                                                 minimumPolicyForData == SvgExternalResourcePolicy.SameDocumentAndDataOnly,
            SvgExternalResourcePolicy.SameOrigin => IsDataUri(stylesheetUri) ||
                                                    IsSameOriginStylesheet(stylesheetUri, policyBaseUri),
            _ => true
        };
    }

    private static bool IsDataUri(Uri uri)
    {
        return uri.IsAbsoluteUri &&
               uri.Scheme.Equals("data", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsSameOriginStylesheet(Uri resourceUri, Uri? baseUri)
    {
        if (baseUri is not { IsAbsoluteUri: true } || !resourceUri.IsAbsoluteUri)
        {
            return false;
        }

        if (resourceUri.IsFile || baseUri.IsFile)
        {
            return IsFileResourceUnderBaseDirectory(resourceUri, baseUri);
        }

        return resourceUri.Scheme.Equals(baseUri.Scheme, StringComparison.OrdinalIgnoreCase) &&
               resourceUri.Host.Equals(baseUri.Host, StringComparison.OrdinalIgnoreCase) &&
               resourceUri.Port == baseUri.Port;
    }

    private static bool IsFileResourceUnderBaseDirectory(Uri resourceUri, Uri? baseUri)
    {
        if (baseUri is not { IsFile: true } || !resourceUri.IsFile)
        {
            return false;
        }

        var basePath = Path.GetFullPath(baseUri.LocalPath);
        var baseDirectory = Directory.Exists(basePath)
            ? basePath
            : Path.GetDirectoryName(basePath);
        if (string.IsNullOrEmpty(baseDirectory))
        {
            return false;
        }

        var resourcePath = Path.GetFullPath(resourceUri.LocalPath);
        var normalizedBaseDirectory = EnsureTrailingDirectorySeparator(baseDirectory);
        return resourcePath.StartsWith(normalizedBaseDirectory, GetPathComparison());
    }

    private static string EnsureTrailingDirectorySeparator(string path)
    {
        if (path.EndsWith(Path.DirectorySeparatorChar.ToString(), StringComparison.Ordinal) ||
            path.EndsWith(Path.AltDirectorySeparatorChar.ToString(), StringComparison.Ordinal))
        {
            return path;
        }

        return path + Path.DirectorySeparatorChar;
    }

    private static StringComparison GetPathComparison()
    {
        return Path.DirectorySeparatorChar == '\\'
            ? StringComparison.OrdinalIgnoreCase
            : StringComparison.Ordinal;
    }

    private readonly struct AppliedDeclaration
    {
        public AppliedDeclaration(string name, string value, bool important = false)
        {
            Name = name;
            Value = value;
            Important = important;
        }

        public string Name { get; }

        public string Value { get; }

        public bool Important { get; }
    }

    private readonly struct CssStatement
    {
        public CssStatement(int start, int contentEndExclusive, int endExclusive, CssStatementTerminator terminator)
        {
            Start = start;
            ContentEndExclusive = contentEndExclusive;
            EndExclusive = endExclusive;
            Terminator = terminator;
        }

        public int Start { get; }

        public int ContentEndExclusive { get; }

        public int EndExclusive { get; }

        public CssStatementTerminator Terminator { get; }

        public int Length => EndExclusive - Start;
    }

    private enum CssStatementTerminator
    {
        EndOfFile,
        Semicolon,
        Block,
    }

    private enum CssAtRuleKind
    {
        None,
        Import,
        Charset,
        Media,
        Other,
    }

    private readonly struct CssMediaContext
    {
        public CssMediaContext(double widthPixels, double heightPixels)
        {
            WidthPixels = widthPixels;
            HeightPixels = heightPixels;
        }

        public double WidthPixels { get; }

        public double HeightPixels { get; }
    }
}
