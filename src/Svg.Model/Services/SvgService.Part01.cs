using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Globalization;
using System.IO.Compression;
using System.Net;
using System.Runtime.CompilerServices;
using System.Text;
using System.Xml;
using ShimSkiaSharp;
using Svg;
using Svg.Model;

namespace Svg.Model.Services;

public static partial class SvgService
{

    internal static bool HasRequiredFeatures(this SvgElement svgElement)
    {
        if (!TryGetAttribute(svgElement, "requiredFeatures", out var requiredFeaturesString))
        {
            return true;
        }

        if (string.IsNullOrEmpty(requiredFeaturesString))
        {
            return false;
        }

        var features = requiredFeaturesString.Trim().Split(s_spaceTab, StringSplitOptions.RemoveEmptyEntries);
        if (features.Length <= 0)
        {
            return false;
        }

        foreach (var feature in features)
        {
            if (!s_supportedFeatures.Contains(feature))
            {
                return false;
            }
        }

        return true;
    }

    internal static bool HasRequiredExtensions(this SvgElement svgElement)
    {
        if (!TryGetAttribute(svgElement, "requiredExtensions", out var requiredExtensionsString))
        {
            return true;
        }

        if (string.IsNullOrEmpty(requiredExtensionsString))
        {
            return false;
        }

        var extensions = requiredExtensionsString.Trim().Split(s_spaceTab, StringSplitOptions.RemoveEmptyEntries);
        if (extensions.Length <= 0)
        {
            return false;
        }

        var hasRequiredExtensions = true;
        foreach (var extension in extensions)
        {
            if (!s_supportedExtensions.Contains(extension))
            {
                hasRequiredExtensions = false;
                break;
            }
        }

        return hasRequiredExtensions;
    }

    internal static bool HasSystemLanguage(this SvgElement svgElement)
    {
        if (!TryGetAttribute(svgElement, "systemLanguage", out var systemLanguageString))
        {
            return true;
        }

        if (string.IsNullOrEmpty(systemLanguageString))
        {
            return false;
        }

        var languages = systemLanguageString.Trim().Split(s_comma, StringSplitOptions.RemoveEmptyEntries);
        if (languages.Length <= 0)
        {
            return false;
        }

        var systemLanguageTag = GetCurrentSystemLanguageTag();
        if (string.IsNullOrWhiteSpace(systemLanguageTag))
        {
            return false;
        }

        foreach (var language in languages)
        {
            if (MatchesSystemLanguage(systemLanguageTag!, language.Trim()))
            {
                return true;
            }
        }

        return false;
    }

    private static CultureInfo? TryGetCultureInfo(string name)
    {
        try
        {
            return CultureInfo.GetCultureInfo(name);
        }
        catch (CultureNotFoundException)
        {
            return null;
        }
    }

    private static string? GetCurrentSystemLanguageTag()
    {
        if (s_systemLanguageOverride is { } systemLanguageOverride)
        {
            return GetSystemLanguageTag(systemLanguageOverride);
        }

        return GetSystemLanguageTag(CultureInfo.InstalledUICulture) ?? DefaultSystemLanguageTag;
    }

    internal static bool PassesConditionalProcessing(this SvgElement svgElement, DrawAttributes ignoreAttributes)
    {
        var hasRequiredFeatures = ignoreAttributes.Has(DrawAttributes.RequiredFeatures) || svgElement.HasRequiredFeatures();
        var hasRequiredExtensions = ignoreAttributes.Has(DrawAttributes.RequiredExtensions) || svgElement.HasRequiredExtensions();
        var hasSystemLanguage = ignoreAttributes.Has(DrawAttributes.SystemLanguage) || svgElement.HasSystemLanguage();
        return hasRequiredFeatures && hasRequiredExtensions && hasSystemLanguage;
    }

    private static string? GetSystemLanguageTag(CultureInfo culture)
    {
        var languageTag = culture.Name;
        return string.IsNullOrWhiteSpace(languageTag)
            ? null
            : languageTag.Replace('_', '-');
    }

    private static bool MatchesSystemLanguage(string systemLanguageTag, string requestedLanguage)
    {
        if (string.IsNullOrWhiteSpace(requestedLanguage))
        {
            return false;
        }

        requestedLanguage = requestedLanguage.Replace('_', '-');

        if (systemLanguageTag.Equals(requestedLanguage, StringComparison.OrdinalIgnoreCase))
        {
            return true;
        }

        return systemLanguageTag.Length > requestedLanguage.Length &&
               systemLanguageTag.StartsWith(requestedLanguage, StringComparison.OrdinalIgnoreCase) &&
               systemLanguageTag[requestedLanguage.Length] == '-';
    }

    internal static bool IsContainerElement(this SvgElement svgElement)
    {
        return svgElement switch
        {
            SvgAnchor _ => true,
            SvgDefinitionList _ => true,
            SvgMissingGlyph _ => true,
            SvgGlyph _ => true,
            SvgGroup _ => true,
            SvgMarker _ => true,
            SvgMask _ => true,
            SvgPatternServer _ => true,
            SvgFragment _ => true,
            SvgSwitch _ => true,
            SvgSymbol _ => true,
            _ => false
        };
    }

    internal static bool IsKnownElement(this SvgElement svgElement)
    {
        return svgElement switch
        {
            SvgAnchor _ => true,
            SvgCircle _ => true,
            SvgEllipse _ => true,
            SvgFragment _ => true,
            SvgGroup _ => true,
            SvgImage _ => true,
            SvgLine _ => true,
            SvgPath _ => true,
            SvgPolyline _ => true,
            SvgPolygon _ => true,
            SvgRectangle _ => true,
            SvgSwitch _ => true,
            SvgText _ => true,
            SvgUse _ => true,
            _ => false
        };
    }

    internal static double DegreeToRadian(this double degrees)
    {
        return Math.PI * degrees / 180.0;
    }

    internal static double RadianToDegree(this double radians)
    {
        return radians * (180.0 / Math.PI);
    }

    internal static Uri GetImageUri(string uriString, SvgDocument svgOwnerDocument)
    {
        return GetImageUri(uriString, (SvgElement)svgOwnerDocument);
    }

    internal static Uri GetImageUri(string uriString, SvgElement svgOwnerElement)
    {
        // Uri MaxLength is 65519 (https://msdn.microsoft.com/en-us/library/z6c2z492.aspx)
        // if using data URI scheme, very long URI may happen.
        var safeUriString = uriString.Length > 65519 ? uriString.Substring(0, 65519) : uriString;
        var uri = new Uri(safeUriString, UriKind.RelativeOrAbsolute);

        // handle data/uri embedded images (http://en.wikipedia.org/wiki/Data_URI_scheme)
        if (uri.IsAbsoluteUri && uri.Scheme == "data")
        {
            return uri;
        }

        return SvgExternalResourceResolver.ResolveResourceUri(svgOwnerElement, uri);
    }

    internal static Uri GetImageDocumentUri(Uri uri)
    {
        if (!uri.IsAbsoluteUri || string.IsNullOrEmpty(uri.Fragment))
        {
            return uri;
        }

        var builder = new UriBuilder(uri)
        {
            Fragment = string.Empty
        };

        return builder.Uri;
    }

    internal static HashSet<Uri>? ExtendImageReferences(HashSet<Uri>? references, SvgFragment? fragment)
    {
        var document = fragment as SvgDocument ?? fragment?.OwnerDocument;
        var nextReferences = references is null ? null : new HashSet<Uri>(references);

        if (document?.BaseUri is not { } baseUri)
        {
            return nextReferences;
        }

        nextReferences ??= new HashSet<Uri>();
        nextReferences.Add(GetImageDocumentUri(baseUri));
        return nextReferences;
    }

    internal static object? GetImage(string uriString, SvgDocument svgOwnerDocument, ISvgAssetLoader assetLoader)
    {
        return GetImage(uriString, (SvgElement)svgOwnerDocument, assetLoader);
    }

    internal static object? GetImage(string uriString, SvgElement svgOwnerElement, ISvgAssetLoader assetLoader)
    {
        using var processingScope = SvgProcessingLimits.Enter("image reference resolution");
        SvgProcessingLimits.CountReferenceResolution();

        try
        {
            var uri = GetImageUri(uriString, svgOwnerElement);
            if (!AllowsExternalResource(svgOwnerElement, uri))
            {
                Trace.TraceWarning("Trying to resolve image from '{0}', but the document resource policy blocks it.", uri);
                return default;
            }

            if (uri.IsAbsoluteUri && uri.Scheme == "data")
            {
                return GetImageFromDataUri(uriString, svgOwnerElement, assetLoader);
            }

            if (!uri.IsAbsoluteUri)
            {
                return default;
            }

            if (!SvgDocument.ResolveExternalImages.AllowsResolving(uri))
            {
                Trace.TraceWarning("Trying to resolve image from '{0}', but resolving external resources of that type is disabled.", uri);
                return default;
            }

            return GetImageFromWeb(uri, svgOwnerElement, assetLoader);
        }
        catch (Exception ex) when (ex is not SvgProcessingLimitException)
        {
            Debug.WriteLine(ex.Message);
            Debug.WriteLine(ex.StackTrace);
            return default;
        }
    }

    internal static object? GetImageFromWeb(Uri uri, ISvgAssetLoader assetLoader)
    {
        return GetImageFromWeb(uri, svgOwnerElement: null, assetLoader);
    }

    private static object? GetImageFromWeb(Uri uri, SvgElement? svgOwnerElement, ISvgAssetLoader assetLoader)
    {
#pragma warning disable 618, SYSLIB0014
        var request = WebRequest.Create(uri);
#pragma warning restore 618, SYSLIB0014
        using var response = request.GetResponse();
        using var stream = response.GetResponseStream();

        // ReSharper disable once ConditionIsAlwaysTrueOrFalse
        if (stream is null)
        {
            return default;
        }

        if (stream.CanSeek)
        {
            stream.Position = 0;
        }

        var isSvgMimeType = response.ContentType.StartsWith(MimeTypeSvg, StringComparison.OrdinalIgnoreCase);
        var isSvg = uri.LocalPath.EndsWith(".svg", StringComparison.OrdinalIgnoreCase);
        var isSvgz = uri.LocalPath.EndsWith(".svgz", StringComparison.OrdinalIgnoreCase);

        if (isSvgMimeType || isSvg || isSvgz)
        {
            // .svgz is commonly served as image/svg+xml with Content-Encoding: gzip, so the
            // payload decides: gzip data (magic 1F 8B) is decompressed, anything else is XML.
            using var buffer = new System.IO.MemoryStream();
            stream.CopyTo(buffer);
            buffer.Position = 0;
            var loadOptions = GetEffectiveSvgImageDocumentLoadOptions(svgOwnerElement);
            return IsGzipPayload(buffer)
                ? LoadSvgz(buffer, uri, loadOptions)
                : LoadSvg(buffer, uri, loadOptions);
        }

        return LoadImage(assetLoader, stream, uri, svgOwnerElement);
    }

    internal static object? GetImageFromDataUri(string? uriString, SvgElement svgOwnerElement, ISvgAssetLoader assetLoader)
    {
        if (uriString is null)
        {
            return default;
        }

        var imageBaseUri = GetImageUri(uriString, svgOwnerElement);

        var headerStartIndex = 5;
        var headerEndIndex = uriString.IndexOf(",", headerStartIndex, StringComparison.Ordinal);
        if (headerEndIndex < 0 || headerEndIndex + 1 >= uriString.Length)
        {
            throw new Exception("Invalid data URI");
        }

        var mimeType = "text/plain";
        var charset = "US-ASCII";
        var base64 = false;

        var headers = new List<string>(uriString.Substring(headerStartIndex, headerEndIndex - headerStartIndex).Split(';'));
        if (headers[0].Contains("/"))
        {
            mimeType = headers[0].Trim();
            headers.RemoveAt(0);
            charset = string.Empty;
        }

        if (headers.Count > 0 &&
            headers[headers.Count - 1].Trim().Equals("base64", StringComparison.OrdinalIgnoreCase))
        {
            base64 = true;
            headers.RemoveAt(headers.Count - 1);
        }

        foreach (var param in headers)
        {
            var p = param.Split('=');
            if (p.Length < 2)
            {
                continue;
            }

            var attribute = p[0].Trim();
            if (attribute.Equals("charset", StringComparison.OrdinalIgnoreCase))
            {
                charset = p[1].Trim();
            }
        }

        var data = uriString.Substring(headerEndIndex + 1);
        if (mimeType.Equals(MimeTypeSvg, StringComparison.OrdinalIgnoreCase))
        {
            if (base64)
            {
                var bytes = Convert.FromBase64String(data);
                if (bytes.Length > 2)
                {
                    var isCompressed = GetCompressionKind(bytes) != SvgCompressionKind.RawDeflate;
                    if (isCompressed)
                    {
                        using var bytesStream = new System.IO.MemoryStream(bytes);
                        return LoadSvgz(bytesStream, imageBaseUri, GetEffectiveSvgImageDocumentLoadOptions(svgOwnerElement));
                    }
                }

                var encoding = string.IsNullOrEmpty(charset) ? Encoding.UTF8 : Encoding.GetEncoding(charset);
                data = encoding.GetString(bytes);
            }

            // RFC 2397: non-base64 data is percent-encoded (URL-escaped) octets.
            var buffer = base64 ? Encoding.Default.GetBytes(data) : PercentDecode(data);
            using var stream = new System.IO.MemoryStream(buffer);
            return LoadSvg(stream, imageBaseUri, GetEffectiveSvgImageDocumentLoadOptions(svgOwnerElement));
        }

        if (mimeType.StartsWith("image/", StringComparison.Ordinal) ||
            mimeType.StartsWith("img/", StringComparison.Ordinal))
        {
            if (base64)
            {
                var bytes = Convert.FromBase64String(data);
                if (bytes.Length > 2)
                {
                    var isCompressed = GetCompressionKind(bytes) != SvgCompressionKind.RawDeflate;
                    if (isCompressed)
                    {
                        using var bytesStream = new System.IO.MemoryStream(bytes);
                        return LoadSvgz(bytesStream, imageBaseUri, GetEffectiveSvgImageDocumentLoadOptions(svgOwnerElement));
                    }
                }

                using var stream = new System.IO.MemoryStream(bytes);
                return LoadImage(assetLoader, stream, imageBaseUri, svgOwnerElement);
            }
            else
            {
                var bytes = PercentDecode(data);
                using var stream = new System.IO.MemoryStream(bytes);
                return LoadImage(assetLoader, stream, imageBaseUri, svgOwnerElement);
            }
        }

        return default;
    }

    private static SKImage LoadImage(
        ISvgAssetLoader assetLoader,
        System.IO.Stream stream,
        Uri resourceUri,
        SvgElement? svgOwnerElement)
    {
        if (assetLoader is ISvgImageAssetLoader imageAssetLoader)
        {
            return imageAssetLoader.LoadImage(
                stream,
                new SvgImageLoadContext(
                    resourceUri,
                    GetCrossOrigin(svgOwnerElement),
                    svgOwnerElement));
        }

        return assetLoader.LoadImage(stream);
    }

    private static string? GetCrossOrigin(SvgElement? svgOwnerElement)
    {
        return svgOwnerElement is { } &&
               svgOwnerElement.TryGetAttribute("crossorigin", out var crossOrigin) &&
               !string.IsNullOrWhiteSpace(crossOrigin)
            ? crossOrigin
            : null;
    }

    internal static SvgDocument LoadSvg(System.IO.Stream stream, Uri baseUri)
    {
        return LoadSvg(stream, baseUri, loadOptions: null);
    }

    private static SvgDocument LoadSvg(System.IO.Stream stream, Uri baseUri, SvgDocumentLoadOptions? loadOptions, bool loadLinkedStylesheets = true)
    {
        return SvgDocumentCompatibilityLoader.Open<SvgDocument>(
            stream,
            new SvgOptions(),
            baseUri,
            loadOptions,
            captureCompatibilityStyleState: false,
            loadLinkedStylesheets);
    }

    internal static SvgDocument LoadSvgz(System.IO.Stream stream, Uri baseUri)
    {
        return LoadSvgz(stream, baseUri, loadOptions: null);
    }

    private static SvgDocument LoadSvgz(System.IO.Stream stream, Uri baseUri, SvgDocumentLoadOptions? loadOptions, bool loadLinkedStylesheets = true)
    {
        using var memoryStream = Decompress(stream);

        return SvgDocumentCompatibilityLoader.Open<SvgDocument>(
            memoryStream,
            new SvgOptions(),
            baseUri,
            loadOptions,
            captureCompatibilityStyleState: false,
            loadLinkedStylesheets);
    }

    private static SvgDocument? ApplyParameters(SvgDocument? svgDocument, SvgParameters? parameters)
    {
        if (svgDocument is null)
        {
            return null;
        }

        svgDocument.LoadOptions = CloneDocumentLoadOptions(parameters?.LoadOptions);

        if (parameters?.CurrentColor is { } currentColor && CanApplyCurrentColorParameter(svgDocument))
        {
            svgDocument.Color = new SvgColourServer(currentColor);
        }

        return svgDocument;
    }

    public static SvgDocumentLoadOptions GetDocumentLoadOptions(SvgDocument svgDocument)
    {
        if (svgDocument is null)
        {
            throw new ArgumentNullException(nameof(svgDocument));
        }

        return GetEffectiveDocumentLoadOptions(svgDocument).Clone();
    }

    internal static bool AllowsExternalResource(SvgElement svgOwnerElement, Uri uri)
    {
        if (svgOwnerElement is null)
        {
            throw new ArgumentNullException(nameof(svgOwnerElement));
        }

        if (uri is null)
        {
            throw new ArgumentNullException(nameof(uri));
        }

        return AllowsExternalResource(
            svgOwnerElement,
            uri,
            SvgExternalResourceResolver.GetEffectiveExternalResourcePolicy(GetEffectiveDocumentLoadOptions(svgOwnerElement)));
    }

    private static bool AllowsExternalResource(
        SvgElement svgOwnerElement,
        Uri uri,
        SvgExternalResourcePolicy externalResourcePolicy)
    {
        return SvgExternalResourceResolver.AllowsExternalResource(svgOwnerElement, uri, externalResourcePolicy);
    }

    private static SvgDocumentLoadOptions GetEffectiveDocumentLoadOptions(SvgElement? svgElement)
    {
        var svgDocument = svgElement as SvgDocument ?? svgElement?.OwnerDocument;
        return GetEffectiveDocumentLoadOptions(svgDocument);
    }
}
