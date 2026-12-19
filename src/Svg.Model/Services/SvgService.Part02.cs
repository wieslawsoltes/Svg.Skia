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

    private static SvgDocumentLoadOptions GetEffectiveDocumentLoadOptions(SvgDocument? svgDocument)
    {
        return svgDocument?.LoadOptions ?? new SvgDocumentLoadOptions();
    }

    private static SvgDocumentLoadOptions GetEffectiveSvgImageDocumentLoadOptions(SvgElement? svgElement)
    {
        var loadOptions = CloneDocumentLoadOptions(GetEffectiveDocumentLoadOptions(svgElement));
        loadOptions.ProcessingMode = ToSvgImageDocumentProcessingMode(loadOptions.ProcessingMode);
        return loadOptions;
    }

    private static SvgProcessingMode ToSvgImageDocumentProcessingMode(SvgProcessingMode processingMode)
    {
        return processingMode == SvgProcessingMode.SecureStatic ||
               processingMode == SvgProcessingMode.SecureAnimated
            ? SvgProcessingMode.SecureStatic
            : SvgProcessingMode.Static;
    }

    private static SvgDocumentLoadOptions CloneDocumentLoadOptions(SvgDocumentLoadOptions? loadOptions)
    {
        return loadOptions?.Clone() ?? new SvgDocumentLoadOptions();
    }

    private static bool IsDataUri(Uri uri)
    {
        return uri.IsAbsoluteUri &&
               string.Equals(uri.Scheme, "data", StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsSameDocumentResource(SvgElement svgOwnerElement, Uri uri)
    {
        if (!uri.IsAbsoluteUri)
        {
            var uriString = uri.OriginalString;
            return string.IsNullOrEmpty(uriString) || uriString[0] == '#';
        }

        var svgOwnerDocument = svgOwnerElement as SvgDocument ?? svgOwnerElement.OwnerDocument;
        if (svgOwnerDocument?.BaseUri is not { IsAbsoluteUri: true } baseUri)
        {
            return false;
        }

        return HaveSameDocumentUri(uri, baseUri);
    }

    private static bool IsSameOriginResource(SvgElement svgOwnerElement, Uri uri)
    {
        if (!uri.IsAbsoluteUri)
        {
            return IsSameDocumentResource(svgOwnerElement, uri);
        }

        var svgOwnerDocument = svgOwnerElement as SvgDocument ?? svgOwnerElement.OwnerDocument;
        if (svgOwnerDocument?.BaseUri is not { IsAbsoluteUri: true } baseUri)
        {
            return false;
        }

        if (uri.IsFile || baseUri.IsFile)
        {
            return IsFileResourceUnderBaseDirectory(uri, baseUri);
        }

        return string.Equals(uri.Scheme, baseUri.Scheme, StringComparison.OrdinalIgnoreCase) &&
               string.Equals(uri.Host, baseUri.Host, StringComparison.OrdinalIgnoreCase) &&
               uri.Port == baseUri.Port;
    }

    private static bool HaveSameDocumentUri(Uri left, Uri right)
    {
        var leftDocumentUri = GetImageDocumentUri(left);
        var rightDocumentUri = GetImageDocumentUri(right);

        return string.Equals(
            leftDocumentUri.AbsoluteUri,
            rightDocumentUri.AbsoluteUri,
            StringComparison.OrdinalIgnoreCase);
    }

    private static bool IsFileResourceUnderBaseDirectory(Uri resourceUri, Uri baseUri)
    {
        if (!resourceUri.IsFile || !baseUri.IsFile)
        {
            return false;
        }

        var basePath = System.IO.Path.GetFullPath(baseUri.LocalPath);
        var baseDirectory = System.IO.Directory.Exists(basePath)
            ? basePath
            : System.IO.Path.GetDirectoryName(basePath);
        if (string.IsNullOrEmpty(baseDirectory))
        {
            return false;
        }

        var resourcePath = System.IO.Path.GetFullPath(resourceUri.LocalPath);
        var normalizedBaseDirectory = EnsureTrailingDirectorySeparator(baseDirectory);
        return resourcePath.StartsWith(normalizedBaseDirectory, GetPathComparison());
    }

    private static string EnsureTrailingDirectorySeparator(string path)
    {
        if (path.EndsWith(System.IO.Path.DirectorySeparatorChar.ToString(), StringComparison.Ordinal) ||
            path.EndsWith(System.IO.Path.AltDirectorySeparatorChar.ToString(), StringComparison.Ordinal))
        {
            return path;
        }

        return path + System.IO.Path.DirectorySeparatorChar;
    }

    private static StringComparison GetPathComparison()
    {
        return System.IO.Path.DirectorySeparatorChar == '\\'
            ? StringComparison.OrdinalIgnoreCase
            : StringComparison.Ordinal;
    }

    private static bool CanApplyCurrentColorParameter(SvgDocument svgDocument)
    {
        if (!svgDocument.TryGetAttribute("color", out var color))
        {
            return true;
        }

        return string.IsNullOrWhiteSpace(color) ||
               string.Equals(color, "inherit", StringComparison.OrdinalIgnoreCase) ||
               string.Equals(color, "currentColor", StringComparison.OrdinalIgnoreCase);
    }

    public static SKSize GetDimensions(SvgFragment svgFragment, SKRect skViewport = default)
    {
        float w, h;
        var isWidthperc = svgFragment.Width.Type == SvgUnitType.Percentage;
        var isHeightperc = svgFragment.Height.Type == SvgUnitType.Percentage;

        var percentViewport = skViewport;

        if (svgFragment is SvgDocument)
        {
            if (percentViewport.IsEmpty && svgFragment.ViewBox.Width > 0 && svgFragment.ViewBox.Height > 0)
            {
                percentViewport = SKRect.Create(
                    svgFragment.ViewBox.MinX,
                    svgFragment.ViewBox.MinY,
                    svgFragment.ViewBox.Width,
                    svgFragment.ViewBox.Height);
            }
        }
        else if (percentViewport.IsEmpty && svgFragment.ViewBox.Width > 0 && svgFragment.ViewBox.Height > 0)
        {
            percentViewport = SKRect.Create(
                svgFragment.ViewBox.MinX,
                svgFragment.ViewBox.MinY,
                svgFragment.ViewBox.Width,
                svgFragment.ViewBox.Height);
        }

        if (isWidthperc && svgFragment is SvgDocument)
        {
            var bounds = percentViewport;
            w = bounds.Width * (svgFragment.Width.Value * 0.01f);
        }
        else
        {
            w = svgFragment.Width.ToDeviceValue(UnitRenderingType.Horizontal, svgFragment, percentViewport);
        }

        if (isHeightperc && svgFragment is SvgDocument)
        {
            var bounds = percentViewport;
            h = bounds.Height * (svgFragment.Height.Value * 0.01f);
        }
        else
        {
            h = svgFragment.Height.ToDeviceValue(UnitRenderingType.Vertical, svgFragment, percentViewport);
        }

        if (float.IsNaN(w) || float.IsInfinity(w))
        {
            w = 0f;
        }

        if (float.IsNaN(h) || float.IsInfinity(h))
        {
            h = 0f;
        }

        return new SKSize((float)Math.Round(w), (float)Math.Round(h));
    }

    public static SvgDocument? OpenSvg(string path, SvgParameters? parameters = null)
    {
        return OpenSvg(path, parameters, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? OpenSvg(string path, SvgParameters? parameters, bool captureCompatibilityStyleState)
    {
        return ApplyParameters(
            SvgDocumentCompatibilityLoader.Open<SvgDocument>(
                path,
                new SvgOptions(parameters?.Entities, parameters?.Css),
                parameters?.LoadOptions,
                captureCompatibilityStyleState),
            parameters);
    }

    public static SvgDocument? OpenSvgz(string path, SvgParameters? parameters = null)
    {
        return OpenSvgz(path, parameters, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? OpenSvgz(string path, SvgParameters? parameters, bool captureCompatibilityStyleState)
    {
        using var fileStream = System.IO.File.OpenRead(path);
        using var memoryStream = Decompress(fileStream);

        return ApplyParameters(
            SvgDocumentCompatibilityLoader.Open<SvgDocument>(
                memoryStream,
                new SvgOptions(parameters?.Entities, parameters?.Css),
                new Uri(System.IO.Path.GetFullPath(path), UriKind.Absolute),
                parameters?.LoadOptions,
                captureCompatibilityStyleState),
            parameters);
    }

    public static SvgDocument? Open(string path, SvgParameters? parameters = null)
    {
        return Open(path, parameters, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? Open(string path, SvgParameters? parameters, bool captureCompatibilityStyleState)
    {
        var extension = System.IO.Path.GetExtension(path);
        return extension.ToLower() switch
        {
            ".svg" => OpenSvg(path, parameters, captureCompatibilityStyleState),
            ".svgz" => OpenSvgz(path, parameters, captureCompatibilityStyleState),
            ".xml" => IsVectorDrawablePath(path) ? OpenVectorDrawable(path, parameters) : OpenSvg(path, parameters, captureCompatibilityStyleState),
            _ => OpenSvg(path, parameters, captureCompatibilityStyleState),
        };
    }

    public static SvgDocument? OpenVectorDrawable(string path, SvgParameters? parameters = null)
    {
        using var fileStream = System.IO.File.OpenRead(path);
        var svgDocument = OpenVectorDrawable(fileStream, parameters);
        if (svgDocument is { })
        {
            svgDocument.BaseUri = new Uri(System.IO.Path.GetFullPath(path));
        }

        return svgDocument;
    }

    public static SvgDocument? OpenVectorDrawable(System.IO.Stream stream, SvgParameters? parameters = null)
    {
        return ApplyParameters(VectorDrawableConverter.Open(stream), parameters);
    }

    public static SvgDocument? FromVectorDrawable(string xml)
    {
        return VectorDrawableConverter.FromXml(xml);
    }

    public static SvgDocument? OpenVectorDrawable(XmlReader reader)
    {
        return VectorDrawableConverter.Open(reader);
    }

    public static SvgDocument? Open(System.IO.Stream stream, SvgParameters? parameters = null)
    {
        return Open(stream, parameters, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? Open(System.IO.Stream stream, SvgParameters? parameters, bool captureCompatibilityStyleState)
    {
        return ApplyParameters(
            SvgDocumentCompatibilityLoader.Open<SvgDocument>(
                stream,
                new SvgOptions(parameters?.Entities, parameters?.Css),
                parameters?.LoadOptions,
                captureCompatibilityStyleState),
            parameters);
    }

    public static SvgDocument? FromSvg(string svg)
    {
        return FromSvg(svg, parameters: null, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? FromSvg(string svg, SvgParameters? parameters)
    {
        return FromSvg(svg, parameters, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? FromSvg(string svg, bool captureCompatibilityStyleState)
    {
        return FromSvg(svg, parameters: null, captureCompatibilityStyleState);
    }

    public static SvgDocument? FromSvg(string svg, SvgParameters? parameters, bool captureCompatibilityStyleState)
    {
        if (string.IsNullOrEmpty(svg))
        {
            throw new ArgumentNullException(nameof(svg));
        }

        using var memoryStream = new System.IO.MemoryStream(Encoding.UTF8.GetBytes(svg));
        return Open(memoryStream, parameters, captureCompatibilityStyleState);
    }

    public static SvgDocument? Open(XmlReader reader)
    {
        return Open(reader, captureCompatibilityStyleState: false);
    }

    public static SvgDocument? Open(XmlReader reader, bool captureCompatibilityStyleState)
    {
        return SvgDocumentCompatibilityLoader.Open<SvgDocument>(reader, captureCompatibilityStyleState);
    }

    private static bool IsVectorDrawablePath(string path)
    {
        var settings = new XmlReaderSettings
        {
            DtdProcessing = DtdProcessing.Prohibit,
            IgnoreComments = true,
            IgnoreProcessingInstructions = true
        };

        using var fileStream = System.IO.File.OpenRead(path);
        using var xmlReader = XmlReader.Create(fileStream, settings);
        return VectorDrawableConverter.IsVectorDrawable(xmlReader);
    }
}
