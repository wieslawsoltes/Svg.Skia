// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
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
    private const string DefaultSystemLanguageTag = "en-US";

    public static CultureInfo? s_systemLanguageOverride = TryGetCultureInfo(DefaultSystemLanguageTag);

    private static readonly char[] s_spaceTab = { ' ', '\t' };

    private static readonly char[] s_comma = { ',' };

    private const string MimeTypeSvg = "image/svg+xml";

    private static byte[] GZipMagicHeaderBytes => new byte[] { 0x1f, 0x8b };

    internal enum SvgCompressionKind
    {
        GZip,
        ZLib,
        RawDeflate
    }

    /// <summary>
    /// Classifies a compressed SVG stream (SVG 1.1 G.3, conform.ConformingSVGViewers#10): gzip
    /// (RFC 1952, magic 1F 8B), zlib-wrapped deflate (RFC 1950: CM = 8, CINFO &lt;= 7, no preset
    /// dictionary, header check multiple of 31) or raw deflate (RFC 1951).
    /// </summary>
    internal static SvgCompressionKind GetCompressionKind(byte[] header)
    {
        if (header.Length >= 2 && header[0] == GZipMagicHeaderBytes[0] && header[1] == GZipMagicHeaderBytes[1])
        {
            return SvgCompressionKind.GZip;
        }

        if (header.Length >= 2
            && (header[0] & 0x0F) == 8
            && (header[0] >> 4) <= 7
            && (header[1] & 0x20) == 0
            && ((header[0] << 8) | header[1]) % 31 == 0)
        {
            return SvgCompressionKind.ZLib;
        }

        return SvgCompressionKind.RawDeflate;
    }

    internal static System.IO.MemoryStream Decompress(System.IO.Stream stream)
    {
        using var compressed = new System.IO.MemoryStream();
        stream.CopyTo(compressed);
        var bytes = compressed.ToArray();
        var kind = GetCompressionKind(bytes);
        var offset = kind == SvgCompressionKind.ZLib ? 2 : 0;
        using var input = new System.IO.MemoryStream(bytes, offset, bytes.Length - offset);
        using System.IO.Stream decoder = kind == SvgCompressionKind.GZip
            ? new GZipStream(input, CompressionMode.Decompress)
            : new DeflateStream(input, CompressionMode.Decompress);
        var output = new System.IO.MemoryStream();
        decoder.CopyTo(output);
        output.Position = 0;
        return output;
    }

    /// <summary>
    /// Decodes RFC 3986 percent-escapes (<c>%HH</c>) into octets; other characters are UTF-8
    /// encoded and malformed escapes are kept literally.
    /// </summary>
    internal static byte[] PercentDecode(string data)
    {
        var output = new System.IO.MemoryStream(data.Length);
        var utf8 = new byte[4];
        for (var i = 0; i < data.Length; i++)
        {
            var c = data[i];
            if (c == '%' && i + 2 < data.Length
                && TryHexValue(data[i + 1], out var high) && TryHexValue(data[i + 2], out var low))
            {
                output.WriteByte((byte)((high << 4) | low));
                i += 2;
                continue;
            }

            var length = char.IsHighSurrogate(c) && i + 1 < data.Length
                ? Encoding.UTF8.GetBytes(data.ToCharArray(i++, 2), 0, 2, utf8, 0)
                : Encoding.UTF8.GetBytes(new[] { c }, 0, 1, utf8, 0);
            output.Write(utf8, 0, length);
        }

        return output.ToArray();
    }

    private static bool TryHexValue(char c, out int value)
    {
        value = c >= '0' && c <= '9' ? c - '0'
            : c >= 'a' && c <= 'f' ? c - 'a' + 10
            : c >= 'A' && c <= 'F' ? c - 'A' + 10
            : -1;
        return value >= 0;
    }

    internal static HashSet<string> s_supportedFeatures = new()
    {
        "http://www.w3.org/TR/SVG11/feature#SVG",
        "http://www.w3.org/TR/SVG11/feature#SVGDOM",
        "http://www.w3.org/TR/SVG11/feature#SVG-static",
        "http://www.w3.org/TR/SVG11/feature#SVGDOM-static",
        "http://www.w3.org/TR/SVG11/feature#SVG-animation",
        "http://www.w3.org/TR/SVG11/feature#SVGDOM-animation",
        "http://www.w3.org/TR/SVG11/feature#SVG-dynamic",
        "http://www.w3.org/TR/SVG11/feature#SVGDOM-dynamic",
        "http://www.w3.org/TR/SVG11/feature#CoreAttribute",
        "http://www.w3.org/TR/SVG11/feature#Structure",
        "http://www.w3.org/TR/SVG11/feature#BasicStructure",
        "http://www.w3.org/TR/SVG11/feature#ConditionalProcessing",
        "http://www.w3.org/TR/SVG11/feature#ContainerAttribute",
        "http://www.w3.org/TR/SVG11/feature#Image",
        "http://www.w3.org/TR/SVG11/feature#Style",
        "http://www.w3.org/TR/SVG11/feature#ViewportAttribute",
        "http://www.w3.org/TR/SVG11/feature#Shape",
        "http://www.w3.org/TR/SVG11/feature#Text",
        "http://www.w3.org/TR/SVG11/feature#BasicText",
        "http://www.w3.org/TR/SVG11/feature#PaintAttribute",
        "http://www.w3.org/TR/SVG11/feature#BasicPaintAttribute",
        "http://www.w3.org/TR/SVG11/feature#OpacityAttribute",
        "http://www.w3.org/TR/SVG11/feature#GraphicsAttribute",
        "http://www.w3.org/TR/SVG11/feature#BasicGraphicsAttribute",
        "http://www.w3.org/TR/SVG11/feature#Marker",
        "http://www.w3.org/TR/SVG11/feature#ColorProfile",
        "http://www.w3.org/TR/SVG11/feature#Gradient",
        "http://www.w3.org/TR/SVG11/feature#Pattern",
        "http://www.w3.org/TR/SVG11/feature#Clip",
        "http://www.w3.org/TR/SVG11/feature#BasicClip",
        "http://www.w3.org/TR/SVG11/feature#Mask",
        "http://www.w3.org/TR/SVG11/feature#Filter",
        "http://www.w3.org/TR/SVG11/feature#BasicFilter",
        "http://www.w3.org/TR/SVG11/feature#DocumentEventsAttribute",
        "http://www.w3.org/TR/SVG11/feature#GraphicalEventsAttribute",
        "http://www.w3.org/TR/SVG11/feature#AnimationEventsAttribute",
        "http://www.w3.org/TR/SVG11/feature#Cursor",
        "http://www.w3.org/TR/SVG11/feature#Hyperlinking",
        "http://www.w3.org/TR/SVG11/feature#XlinkAttribute",
        "http://www.w3.org/TR/SVG11/feature#ExternalResourcesRequired",
        "http://www.w3.org/TR/SVG11/feature#View",
        "http://www.w3.org/TR/SVG11/feature#Script",
        "http://www.w3.org/TR/SVG11/feature#Animation",
        "http://www.w3.org/TR/SVG11/feature#Font",
        "http://www.w3.org/TR/SVG11/feature#BasicFont",
        "http://www.w3.org/TR/SVG11/feature#Extensibility"
    };

    internal static HashSet<string> s_supportedExtensions = new();

    static SvgService()
    {
        // SvgDocument.SkipGdiPlusCapabilityCheck = true;
        SvgDocument.PointsPerInch = 96;
    }

    internal static T? GetReference<T>(this SvgElement svgElement, Uri? uri) where T : SvgElement
    {
        if (uri is null)
        {
            return default;
        }

        using var processingScope = SvgProcessingLimits.Enter("reference resolution");
        SvgProcessingLimits.CountReferenceResolution();

        var uriString = uri.OriginalString;
        if (uri.IsAbsoluteUri)
        {
            if (string.IsNullOrEmpty(uri.Fragment))
            {
                return default;
            }
        }
        else if (uriString.IndexOf('#') < 0)
        {
            return default;
        }

        var resourceUri = GetReferenceUri(uri, svgElement);
        if (!AllowsExternalResource(svgElement, resourceUri))
        {
            Trace.TraceWarning("Trying to resolve element reference from '{0}', but the document resource policy blocks it.", resourceUri);
            return default;
        }

        if (!IsSameDocumentResource(svgElement, resourceUri))
        {
            return GetExternalSvgReference<T>(resourceUri, svgElement);
        }

        var svgElementById = GetSameDocumentReference(svgElement, resourceUri);
        if (svgElementById is { })
        {
            return svgElementById as T;
        }

        return default;
    }

    private static SvgElement? GetSameDocumentReference(SvgElement svgElement, Uri uri)
    {
        var svgDocument = svgElement as SvgDocument ?? svgElement.OwnerDocument;
        if (!uri.IsAbsoluteUri)
        {
            return svgDocument?.GetElementById(uri);
        }

        var fragment = uri.Fragment;
        return string.IsNullOrWhiteSpace(fragment)
            ? null
            : svgDocument?.IdManager.GetElementById(fragment[0] == '#' ? fragment.Substring(1) : fragment);
    }

    private static T? GetExternalSvgReference<T>(Uri uri, SvgElement svgOwnerElement) where T : SvgElement
    {
        if (!uri.IsAbsoluteUri || string.IsNullOrWhiteSpace(uri.Fragment))
        {
            return default;
        }

        var documentUri = GetImageDocumentUri(uri);
        if (!SvgDocument.ResolveExternalElements.AllowsResolving(documentUri))
        {
            Trace.TraceWarning("Trying to resolve element reference from '{0}', but resolving external resources of that type is disabled.", documentUri);
            return default;
        }

        var svgDocument = LoadExternalSvgReferenceDocument(documentUri, GetEffectiveDocumentLoadOptions(svgOwnerElement));
        var fragment = uri.Fragment;
        if (fragment.Length > 0 && fragment[0] == '#')
        {
            fragment = fragment.Substring(1);
        }

        return svgDocument?.GetElementById(fragment) as T;
    }

    private static bool IsGzipPayload(System.IO.MemoryStream buffer)
    {
        return buffer.Length >= 2 &&
               buffer.GetBuffer()[0] == 0x1F &&
               buffer.GetBuffer()[1] == 0x8B;
    }

    private static SvgDocument? LoadExternalSvgReferenceDocument(Uri documentUri, SvgDocumentLoadOptions? loadOptions)
    {
        try
        {
            if (documentUri.IsFile)
            {
                using var fileStream = System.IO.File.OpenRead(documentUri.LocalPath);
                return documentUri.LocalPath.EndsWith(".svgz", StringComparison.OrdinalIgnoreCase)
                    ? LoadSvgz(fileStream, documentUri, loadOptions, loadLinkedStylesheets: false)
                    : LoadSvg(fileStream, documentUri, loadOptions, loadLinkedStylesheets: false);
            }

#pragma warning disable 618, SYSLIB0014
            var request = WebRequest.Create(documentUri);
#pragma warning restore 618, SYSLIB0014
            using var response = request.GetResponse();
            using var stream = response.GetResponseStream();
            if (stream is null)
            {
                return default;
            }

            if (stream.CanSeek)
            {
                stream.Position = 0;
            }

            var contentType = response.ContentType ?? string.Empty;
            var isSvgMimeType = contentType.StartsWith(MimeTypeSvg, StringComparison.OrdinalIgnoreCase);
            var isSvg = documentUri.LocalPath.EndsWith(".svg", StringComparison.OrdinalIgnoreCase);
            var isSvgz = documentUri.LocalPath.EndsWith(".svgz", StringComparison.OrdinalIgnoreCase);
            if (!isSvgMimeType && !isSvg && !isSvgz)
            {
                return default;
            }

            // Servers commonly send .svgz as image/svg+xml with Content-Encoding: gzip, so the
            // payload itself decides: gzip data (magic 1F 8B) is decompressed, anything else is XML.
            using var buffer = new System.IO.MemoryStream();
            stream.CopyTo(buffer);
            buffer.Position = 0;
            return IsGzipPayload(buffer)
                ? LoadSvgz(buffer, documentUri, loadOptions, loadLinkedStylesheets: false)
                : LoadSvg(buffer, documentUri, loadOptions, loadLinkedStylesheets: false);
        }
        catch (Exception ex) when (ex is not SvgProcessingLimitException)
        {
            Debug.WriteLine(ex.Message);
            Debug.WriteLine(ex.StackTrace);
        }

        return default;
    }

    private static Uri GetReferenceUri(Uri uri, SvgElement svgOwnerElement)
    {
        return SvgExternalResourceResolver.ResolveResourceUri(svgOwnerElement, uri);
    }

    internal readonly struct ReferenceKey : IEquatable<ReferenceKey>
    {
        private readonly SvgElement? _documentScope;

        public ReferenceKey(SvgElement? documentScope, Uri uri)
        {
            _documentScope = documentScope;
            Uri = uri;
        }

        public Uri Uri { get; }

        private string Value => Uri.IsAbsoluteUri ? Uri.AbsoluteUri : Uri.OriginalString;

        public bool Equals(ReferenceKey other)
        {
            return ReferenceEquals(_documentScope, other._documentScope)
                   && StringComparer.Ordinal.Equals(Value, other.Value);
        }

        public override bool Equals(object? obj)
        {
            return obj is ReferenceKey other && Equals(other);
        }

        public override int GetHashCode()
        {
            var scopeHashCode = _documentScope is null ? 0 : RuntimeHelpers.GetHashCode(_documentScope);
            return unchecked((scopeHashCode * 397) ^ StringComparer.Ordinal.GetHashCode(Value));
        }
    }

    internal static ReferenceKey GetReferenceKey(Uri uri, SvgElement ownerElement)
    {
        var resourceUri = GetReferenceUri(uri, ownerElement);
        var document = ownerElement as SvgDocument ?? ownerElement.OwnerDocument;
        if (resourceUri.IsAbsoluteUri)
        {
            if (document?.BaseUri is { IsAbsoluteUri: true } absoluteBaseUri
                && HaveSameDocumentUri(resourceUri, absoluteBaseUri))
            {
                // Match the resolver's same-document aliases, including file-path
                // casing, without changing the case-sensitive fragment identity.
                var documentUri = GetImageDocumentUri(absoluteBaseUri);
                resourceUri = new Uri(documentUri.AbsoluteUri + resourceUri.Fragment, UriKind.Absolute);
            }

            return new ReferenceKey(null, resourceUri);
        }

        // Local fragments resolve in their owning document, independently of xml:base.
        // Include that document's URL so identical IDs in external documents stay
        // distinct. Unbased documents need reference identity instead of a URL.
        if (resourceUri.OriginalString.StartsWith("#", StringComparison.Ordinal)
            && document?.BaseUri is { IsAbsoluteUri: true } baseUri)
        {
            var documentUri = GetImageDocumentUri(baseUri);
            resourceUri = new Uri(documentUri.AbsoluteUri + resourceUri.OriginalString, UriKind.Absolute);
            return new ReferenceKey(null, resourceUri);
        }

        return new ReferenceKey(document ?? ownerElement, resourceUri);
    }

    private static HashSet<ReferenceKey> GetReferenceKeys(HashSet<Uri> uris, SvgElement ownerElement)
    {
        var keys = new HashSet<ReferenceKey>();
        foreach (var uri in uris)
        {
            keys.Add(GetReferenceKey(uri, ownerElement));
        }

        return keys;
    }

    internal static Uri? GetEffectiveReferenceUri(SvgElement svgElement, Uri? fallback)
    {
        if (svgElement.TryGetEffectiveHrefString(out var hrefText))
        {
            var trimmedHrefText = hrefText?.Trim();
            if (string.IsNullOrWhiteSpace(trimmedHrefText))
            {
                return null;
            }

            return Uri.TryCreate(trimmedHrefText, UriKind.RelativeOrAbsolute, out var href)
                ? href
                : null;
        }

        return fallback;
    }

    internal static Uri? GetEffectiveReferenceUri(SvgElement svgElement, string? fallback)
    {
        var hrefText = GetEffectiveHrefString(svgElement, fallback);
        var trimmedHrefText = hrefText?.Trim();
        if (string.IsNullOrWhiteSpace(trimmedHrefText))
        {
            return null;
        }

        return Uri.TryCreate(trimmedHrefText, UriKind.RelativeOrAbsolute, out var href)
            ? href
            : null;
    }

    internal static string? GetEffectiveHrefString(SvgElement svgElement, string? fallback)
    {
        return svgElement.TryGetEffectiveHrefString(out var href)
            ? href
            : fallback;
    }

    internal static bool ElementReferencesUri<T>(this T svgElement, Func<T, Uri?> getUri, HashSet<Uri> uris, SvgElement? svgReferencedElement) where T : SvgElement
    {
        return ElementReferencesUri(getUri, GetReferenceKeys(uris, svgElement), svgReferencedElement);
    }

    private static bool ElementReferencesUri<T>(Func<T, Uri?> getUri, HashSet<ReferenceKey> activeReferences, SvgElement? svgReferencedElement) where T : SvgElement
    {
        if (svgReferencedElement is null)
        {
            return false;
        }

        using var processingScope = SvgProcessingLimits.Enter("reference graph traversal");

        // Cycle detection must itself be stack-safe. A long, acyclic chain used to
        // overflow here before the scene compiler could inspect or render it.
        // Uri equality ignores the fragment of absolute URIs, so reference identity
        // must retain the complete URI and the scope of otherwise unbased fragments.
        var validatedReferenceDepths = new Dictionary<ReferenceKey, int>();
        var pending = new Stack<(SvgElement Element, int ReferenceDepth, int ElementDepth, int ChildIndex, ReferenceKey? ExitReference)>();
        pending.Push((svgReferencedElement, 1, 1, -1, null));
        while (pending.Count > 0)
        {
            var frame = pending.Pop();
            if (frame.ExitReference is { } exitReference)
            {
                activeReferences.Remove(exitReference);
                validatedReferenceDepths[exitReference] = frame.ReferenceDepth;
                continue;
            }

            SvgProcessingLimits.CheckDepth(frame.ReferenceDepth, SvgProcessingLimits.MaximumReferenceDepth, "reference nesting");
            SvgProcessingLimits.CheckElementDepth(frame.ElementDepth);

            if (frame.Element is T svgElementT)
            {
                var referencedElementUri = getUri(svgElementT);
                if (referencedElementUri is null)
                {
                    continue;
                }

                var referenceKey = GetReferenceKey(referencedElementUri, svgElementT);
                if (activeReferences.Contains(referenceKey))
                {
                    return true;
                }

                var referencedDepth = frame.ReferenceDepth + 1;
                // Remember only completed traversals. Shared acyclic subgraphs must
                // not be expanded once for every path through the reference graph.
                // A subtree validated near the root still needs checking when reused
                // farther down a chain, where its descendants may exceed the limit.
                if (validatedReferenceDepths.TryGetValue(referenceKey, out var validatedDepth)
                    && referencedDepth <= validatedDepth)
                {
                    continue;
                }

                if (GetReference<SvgElement>(svgElementT, referencedElementUri) is { } referencedElement)
                {
                    activeReferences.Add(referenceKey);
                    pending.Push((frame.Element, referencedDepth, frame.ElementDepth, -1, referenceKey));
                    pending.Push((referencedElement, referencedDepth, 1, -1, null));
                }

                continue;
            }

            // Keep a continuation for each parent instead of pushing all siblings.
            // The traversal stack uses O(depth) memory even for wide documents.
            // Reference exit frames keep shared siblings out of the active cycle path.
            var childIndex = Math.Max(frame.ChildIndex, 0);
            if (childIndex < frame.Element.Children.Count)
            {
                pending.Push((frame.Element, frame.ReferenceDepth, frame.ElementDepth, childIndex + 1, null));
                pending.Push((frame.Element.Children[childIndex], frame.ReferenceDepth, frame.ElementDepth + 1, -1, null));
            }
        }

        return false;
    }

    internal static bool HasRecursiveReference<T>(this T svgElement, Func<T, Uri?> getUri, HashSet<Uri> uris)
        where T : SvgElement
    {
        using var processingScope = SvgProcessingLimits.Enter("reference graph traversal");

        var referencedElementUri = getUri(svgElement);
        if (referencedElementUri is null)
        {
            return false;
        }

        var activeReferences = GetReferenceKeys(uris, svgElement);
        var referenceKey = GetReferenceKey(referencedElementUri, svgElement);
        if (!activeReferences.Add(referenceKey))
        {
            return true;
        }

        var svgReferencedElement = GetReference<SvgElement>(svgElement, referencedElementUri);
        uris.Add(referenceKey.Uri);
        return ElementReferencesUri(getUri, activeReferences, svgReferencedElement);
    }

    internal static Uri? GetUri(this SvgElement svgElement, string name)
    {
        if (svgElement.TryGetAttribute(name, out string uriString))
        {
            return new Uri(uriString, UriKind.RelativeOrAbsolute);
        }

        return default;
    }

    internal static bool TryGetAttribute(this SvgElement svgElement, string name, out string value)
    {
        return svgElement.TryGetAttribute(name, out value);
    }

    internal static T? GetUriElementReference<T>(this SvgElement svgOwnerElement, string name, HashSet<Uri> uris)
        where T : SvgElement
    {
        var uri = svgOwnerElement.GetUri(name);
        if (uri is null)
        {
            return default;
        }

        if (HasRecursiveReference(svgOwnerElement, (e) => e.GetUri(name), uris))
        {
            return default;
        }

        return GetReference<T>(svgOwnerElement, uri) ?? default;
    }
}
