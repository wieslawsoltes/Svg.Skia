using System;
using System.Collections.Generic;
using System.Drawing;
using System.IO;
using System.IO.Compression;
using System.Linq;
using ShimSkiaSharp;
using Svg.Model;
using Svg.Model.Services;
using Xunit;

namespace Svg.Model.UnitTests;

[Collection(SvgExternalResourceStateCollection.Name)]
public class Svg2StaticResourcePolicyTests
{
    private const string MinimalSvg = """
        <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
          <rect id="shape" width="16" height="16" />
        </svg>
        """;

    [Fact]
    public void FromSvg_MapsDefaultLoadOptionsToDocumentState()
    {
        var document = SvgService.FromSvg(MinimalSvg);

        var options = SvgService.GetDocumentLoadOptions(document!);

        Assert.Equal(SvgProcessingMode.Static, options.ProcessingMode);
        Assert.Equal(SvgExternalResourcePolicy.Enabled, options.ExternalResources);
        Assert.True(options.PreserveUnknownElements);
        Assert.True(options.PreferSvg2Href);
    }

    [Fact]
    public void FromSvg_MapsParametersLoadOptionsToDocumentState()
    {
        var loadOptions = new SvgDocumentLoadOptions
        {
            ProcessingMode = SvgProcessingMode.SecureStatic,
            ExternalResources = SvgExternalResourcePolicy.SameDocumentAndDataOnly,
            PreserveUnknownElements = false,
            PreferSvg2Href = false
        };
        var parameters = new SvgParameters(null, null, null, loadOptions);

        var document = SvgService.FromSvg(MinimalSvg, parameters);

        var options = SvgService.GetDocumentLoadOptions(document!);
        Assert.Equal(SvgProcessingMode.SecureStatic, options.ProcessingMode);
        Assert.Equal(SvgExternalResourcePolicy.SameDocumentAndDataOnly, options.ExternalResources);
        Assert.False(options.PreserveUnknownElements);
        Assert.False(options.PreferSvg2Href);
    }

    [Fact]
    public void AllowsExternalResource_EnabledPolicyNeverLetsRemoteDocumentsReadLocalFiles()
    {
        var document = SvgService.FromSvg(MinimalSvg)!;
        document.BaseUri = new Uri("https://example.test/assets/source.svg");

        Assert.False(SvgService.AllowsExternalResource(document, new Uri("file:///etc/passwd")));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("https://example.test/assets/image.png")));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("data:image/png;base64,AQIDBA==", UriKind.Absolute)));
    }

    [Fact]
    public void AllowsExternalResource_EnabledPolicyKeepsLocalFilesForLocalDocuments()
    {
        var document = SvgService.FromSvg(MinimalSvg)!;
        document.BaseUri = new Uri("file:///tmp/svg/source.svg");

        Assert.True(SvgService.AllowsExternalResource(document, new Uri("file:///tmp/images/image.png")));
    }

    [Fact]
    public void ForUntrustedContent_AllowsOnlySameDocumentAndDataResources()
    {
        var options = SvgDocumentLoadOptions.ForUntrustedContent();
        Assert.Equal(SvgProcessingMode.SecureStatic, options.ProcessingMode);
        Assert.Equal(SvgExternalResourcePolicy.SameDocumentAndDataOnly, options.ExternalResources);

        var document = SvgService.FromSvg(MinimalSvg, new SvgParameters(null, null, null, options))!;
        document.BaseUri = new Uri("https://example.test/assets/source.svg");

        Assert.True(SvgService.AllowsExternalResource(document, new Uri("#shape", UriKind.RelativeOrAbsolute)));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("data:image/png;base64,AQIDBA==", UriKind.Absolute)));
        Assert.False(SvgService.AllowsExternalResource(document, new Uri("https://internal.test/secret.png")));
        Assert.False(SvgService.AllowsExternalResource(document, new Uri("file:///etc/passwd")));
    }

    [Fact]
    public void AllowsExternalResource_SecureStaticCapsEnabledPolicyToSameDocumentAndDataOnly()
    {
        var document = SvgService.FromSvg(
            MinimalSvg,
            new SvgParameters(
                null,
                null,
                null,
                new SvgDocumentLoadOptions
                {
                    ProcessingMode = SvgProcessingMode.SecureStatic,
                    ExternalResources = SvgExternalResourcePolicy.Enabled
                }))!;
        document.BaseUri = new Uri("https://example.test/assets/source.svg");

        Assert.True(SvgService.AllowsExternalResource(document, new Uri("#shape", UriKind.RelativeOrAbsolute)));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("data:image/png;base64,AQIDBA==", UriKind.Absolute)));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("https://example.test/assets/source.svg#shape")));
        Assert.False(SvgService.AllowsExternalResource(document, new Uri("https://example.test/assets/other.svg#shape")));
        Assert.False(SvgService.AllowsExternalResource(document, new Uri("https://example.test/assets/image.png")));
    }

    [Fact]
    public void AllowsExternalResource_SameDocumentAndDataOnlyAllowsSameDocumentAndDataUris()
    {
        var document = CreateDocument(SvgExternalResourcePolicy.SameDocumentAndDataOnly);
        document.BaseUri = new Uri("https://example.test/assets/source.svg");

        Assert.True(SvgService.AllowsExternalResource(document, new Uri("#shape", UriKind.RelativeOrAbsolute)));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("data:image/png;base64,AQIDBA==", UriKind.Absolute)));
        Assert.True(SvgService.AllowsExternalResource(document, new Uri("https://example.test/assets/source.svg#shape")));
    }

    [Fact]
    public void AllowsExternalResource_SameDocumentAndDataOnlyBlocksExternalUris()
    {
        var document = CreateDocument(SvgExternalResourcePolicy.SameDocumentAndDataOnly);
        document.BaseUri = new Uri("https://example.test/assets/source.svg");

        Assert.False(SvgService.AllowsExternalResource(document, new Uri("image.png", UriKind.RelativeOrAbsolute)));
        Assert.False(SvgService.AllowsExternalResource(document, new Uri("https://example.test/assets/other.svg#shape")));
        Assert.False(SvgService.AllowsExternalResource(document, new Uri("https://cdn.example.test/image.png")));
    }

    [Fact]
    public void AllowsExternalResource_SameOriginAllowsFileResourcesUnderDocumentDirectory()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var documentPath = Path.Combine(tempDirectory.FullName, "source.svg");
            var imagePath = Path.Combine(tempDirectory.FullName, "images", "image.png");
            Directory.CreateDirectory(Path.GetDirectoryName(imagePath)!);
            File.WriteAllText(documentPath, MinimalSvg);
            File.WriteAllBytes(imagePath, new byte[] { 1, 2, 3, 4 });

            var document = CreateDocument(SvgExternalResourcePolicy.SameOrigin);
            document.BaseUri = new Uri(Path.GetFullPath(documentPath));

            Assert.True(SvgService.AllowsExternalResource(document, new Uri(Path.GetFullPath(imagePath))));
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void AllowsExternalResource_SameOriginBlocksFileResourcesOutsideDocumentDirectory()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var documentDirectory = Directory.CreateDirectory(Path.Combine(tempDirectory.FullName, "document"));
            var documentPath = Path.Combine(documentDirectory.FullName, "source.svg");
            var outsidePath = Path.Combine(tempDirectory.FullName, "outside.png");
            File.WriteAllText(documentPath, MinimalSvg);
            File.WriteAllBytes(outsidePath, new byte[] { 1, 2, 3, 4 });

            var document = CreateDocument(SvgExternalResourcePolicy.SameOrigin);
            document.BaseUri = new Uri(Path.GetFullPath(documentPath));

            Assert.False(SvgService.AllowsExternalResource(document, new Uri(Path.GetFullPath(outsidePath))));
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void GetImage_SameDocumentAndDataOnlyBlocksExternalFileBeforeAssetLoader()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var imagePath = Path.Combine(tempDirectory.FullName, "image.png");
            File.WriteAllBytes(imagePath, new byte[] { 1, 2, 3, 4 });
            var imageUri = new Uri(Path.GetFullPath(imagePath)).AbsoluteUri;
            var svg = $$"""
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <image id="asset" href="{{imageUri}}" width="16" height="16" />
                </svg>
                """;
            var document = SvgService.FromSvg(
                svg,
                new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly)));
            var image = Assert.IsType<SvgImage>(document!.GetElementById("asset"));
            Assert.True(image.TryGetEffectiveHrefString(out var href));

            var assetLoader = new CountingAssetLoader();
            var loadedImage = SvgService.GetImage(href, image, assetLoader);

            Assert.Null(loadedImage);
            Assert.Equal(0, assetLoader.LoadImageCallCount);
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void GetImage_SameDocumentAndDataOnlyAllowsDataImage()
    {
        const string svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <image id="asset" href="data:image/png;base64,AQIDBA==" width="16" height="16" />
            </svg>
            """;
        var document = SvgService.FromSvg(
            svg,
            new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly)));
        var image = Assert.IsType<SvgImage>(document!.GetElementById("asset"));
        Assert.True(image.TryGetEffectiveHrefString(out var href));

        var assetLoader = new CountingAssetLoader();
        var loadedImage = SvgService.GetImage(href, image, assetLoader);

        Assert.IsType<SKImage>(loadedImage);
        Assert.Equal(1, assetLoader.LoadImageCallCount);
    }

    [Fact]
    public void GetImage_ResourcePolicyPassesCrossoriginToContextAssetLoader()
    {
        const string svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <image id="asset" href="data:image/png;base64,AQIDBA==" crossorigin="use-credentials" width="16" height="16" />
            </svg>
            """;
        var document = SvgService.FromSvg(
            svg,
            new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly)));
        var image = Assert.IsType<SvgImage>(document!.GetElementById("asset"));
        Assert.True(image.TryGetEffectiveHrefString(out var href));

        var assetLoader = new CountingAssetLoader();
        var loadedImage = SvgService.GetImage(href, image, assetLoader);

        Assert.IsType<SKImage>(loadedImage);
        Assert.Equal(1, assetLoader.LoadImageCallCount);
        var context = Assert.NotNull(assetLoader.LastImageLoadContext);
        Assert.Equal("use-credentials", context.CrossOrigin);
        Assert.Same(image, context.OwnerElement);
        Assert.True(context.ResourceUri.IsAbsoluteUri);
        Assert.Equal("data", context.ResourceUri.Scheme);
    }

    [Fact]
    public void OpenSvg_DisabledResourcePolicyBlocksCssImportsDuringParse()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "imported.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <style>@import "imported.css";</style>
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.Disabled));

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Black.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_SecureStaticCapsEnabledPolicyAndBlocksCssImportsDuringParse()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "imported.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <style>@import "imported.css";</style>
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                new SvgDocumentLoadOptions
                {
                    ProcessingMode = SvgProcessingMode.SecureStatic,
                    ExternalResources = SvgExternalResourcePolicy.Enabled
                });

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Black.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_SameOriginResourcePolicyAllowsCssImportsUnderDocumentDirectory()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "imported.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <style>@import "imported.css";</style>
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin));

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Red.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_SameDocumentAndDataOnlyResourcePolicyAllowsDataCssImports()
    {
        const string cssDataUri = "data:text/css,%23shape%20%7B%20fill%3A%20%23ff0000%3B%20%7D";
        var svg = $$"""
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <style>@import "{{cssDataUri}}";</style>
              <rect id="shape" width="16" height="16" fill="#000000" />
            </svg>
            """;
        var parameters = new SvgParameters(
            null,
            null,
            null,
            CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly));

        var document = SvgService.FromSvg(svg, parameters);
        var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
        var fill = Assert.IsType<SvgColourServer>(shape.Fill);

        Assert.Equal(Color.Red.ToArgb(), fill.Colour.ToArgb());
    }

    [Fact]
    public void OpenSvg_SameOriginResourcePolicyAllowsXmlStylesheetUnderDocumentDirectory()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "linked.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <?xml-stylesheet type="text/css" href="linked.css"?>
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin));

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Red.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_DisabledResourcePolicyBlocksXmlStylesheetDuringParse()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "linked.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <?xml-stylesheet type="text/css" href="linked.css"?>
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.Disabled));

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Black.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_SameOriginResourcePolicyAllowsLinkStylesheetUnderDocumentDirectory()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "linked.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <link rel="stylesheet" type="text/css" href="linked.css" />
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin));

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Red.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_SameDocumentAndDataOnlyResourcePolicyAllowsDataLinkStylesheet()
    {
        const string cssDataUri = "data:text/css,%23shape%20%7B%20fill%3A%20%23ff0000%3B%20%7D";
        var svg = $$"""
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <link rel="stylesheet" type="text/css" href="{{cssDataUri}}" />
              <rect id="shape" width="16" height="16" fill="#000000" />
            </svg>
            """;
        var parameters = new SvgParameters(
            null,
            null,
            null,
            CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly));

        var document = SvgService.FromSvg(svg, parameters);
        var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
        var fill = Assert.IsType<SvgColourServer>(shape.Fill);

        Assert.Equal(Color.Red.ToArgb(), fill.Colour.ToArgb());
    }

    [Fact]
    public void GetImage_SameOriginSvgResourceResolvesCssImportAgainstNestedSvgBaseUri()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var cssPath = Path.Combine(tempDirectory.FullName, "nested.css");
            File.WriteAllText(cssPath, "#nested-shape { fill: #ff0000; }");
            var nestedSvgPath = Path.Combine(tempDirectory.FullName, "nested.svg");
            File.WriteAllText(nestedSvgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <style>@import "nested.css";</style>
                  <rect id="nested-shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parentSvgPath = Path.Combine(tempDirectory.FullName, "parent.svg");
            var nestedSvgUri = new Uri(Path.GetFullPath(nestedSvgPath)).AbsoluteUri;
            var parentSvg = $$"""
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <image id="asset" href="{{nestedSvgUri}}" width="16" height="16" />
                </svg>
                """;
            File.WriteAllText(parentSvgPath, parentSvg);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin));

            var parentDocument = SvgService.FromSvg(parentSvg, parameters);
            parentDocument!.BaseUri = new Uri(Path.GetFullPath(parentSvgPath));
            var image = Assert.IsType<SvgImage>(parentDocument.GetElementById("asset"));
            Assert.True(image.TryGetEffectiveHrefString(out var href));

            var nestedDocument = Assert.IsType<SvgDocument>(SvgService.GetImage(href, image, new CountingAssetLoader()));
            var shape = Assert.IsType<SvgRectangle>(nestedDocument.GetElementById("nested-shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Red.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void GetImage_NestedDataSvgInheritsResourcePolicy()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var imagePath = Path.Combine(tempDirectory.FullName, "nested.png");
            File.WriteAllBytes(imagePath, new byte[] { 1, 2, 3, 4 });
            var imageUri = new Uri(Path.GetFullPath(imagePath)).AbsoluteUri;
            var nestedSvg = $$"""
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <image id="nested-asset" href="{{imageUri}}" width="16" height="16" />
                </svg>
                """;
            var nestedDataUri = "data:image/svg+xml;base64," + Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(nestedSvg));
            var parentSvg = $$"""
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <image id="asset" href="{{nestedDataUri}}" width="16" height="16" />
                </svg>
                """;
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly));

            var parentDocument = SvgService.FromSvg(parentSvg, parameters);
            var parentImage = Assert.IsType<SvgImage>(parentDocument!.GetElementById("asset"));
            Assert.True(parentImage.TryGetEffectiveHrefString(out var parentHref));

            var nestedDocument = Assert.IsType<SvgDocument>(SvgService.GetImage(parentHref, parentImage, new CountingAssetLoader()));
            var nestedImage = Assert.IsType<SvgImage>(nestedDocument.GetElementById("nested-asset"));
            Assert.True(nestedImage.TryGetEffectiveHrefString(out var nestedHref));
            var assetLoader = new CountingAssetLoader();

            var nestedRaster = SvgService.GetImage(nestedHref, nestedImage, assetLoader);

            Assert.Null(nestedRaster);
            Assert.Equal(0, assetLoader.LoadImageCallCount);
            Assert.Equal(SvgExternalResourcePolicy.SameDocumentAndDataOnly, SvgService.GetDocumentLoadOptions(nestedDocument).ExternalResources);
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Theory]
    [InlineData(SvgProcessingMode.Static, SvgProcessingMode.Static)]
    [InlineData(SvgProcessingMode.Animated, SvgProcessingMode.Static)]
    [InlineData(SvgProcessingMode.DynamicInteractive, SvgProcessingMode.Static)]
    [InlineData(SvgProcessingMode.SecureStatic, SvgProcessingMode.SecureStatic)]
    [InlineData(SvgProcessingMode.SecureAnimated, SvgProcessingMode.SecureStatic)]
    public void GetImage_NestedSvgImageForcesStaticImageProcessingMode(
        SvgProcessingMode ownerProcessingMode,
        SvgProcessingMode expectedImageProcessingMode)
    {
        var nestedSvg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <rect id="shape" width="16" height="16" fill="green">
                <set attributeName="fill" to="red" />
              </rect>
              <script>document.getElementById('shape').setAttribute('fill', 'red');</script>
            </svg>
            """;
        var nestedDataUri = "data:image/svg+xml;base64," + Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(nestedSvg));
        var parentSvg = $$"""
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <image id="asset" href="{{nestedDataUri}}" width="16" height="16" />
            </svg>
            """;
        var parameters = new SvgParameters(
            null,
            null,
            null,
            new SvgDocumentLoadOptions
            {
                ProcessingMode = ownerProcessingMode,
                ExternalResources = SvgExternalResourcePolicy.Enabled,
                PreserveUnknownElements = false,
                PreferSvg2Href = false
            });

        var parentDocument = SvgService.FromSvg(parentSvg, parameters);
        var parentImage = Assert.IsType<SvgImage>(parentDocument!.GetElementById("asset"));
        Assert.True(parentImage.TryGetEffectiveHrefString(out var parentHref));

        var nestedDocument = Assert.IsType<SvgDocument>(SvgService.GetImage(parentHref, parentImage, new CountingAssetLoader()));
        var nestedOptions = SvgService.GetDocumentLoadOptions(nestedDocument);
        var shape = Assert.IsType<SvgRectangle>(nestedDocument.GetElementById("shape"));
        var fill = Assert.IsType<SvgColourServer>(shape.Fill);

        Assert.Equal(expectedImageProcessingMode, nestedOptions.ProcessingMode);
        Assert.Equal(SvgExternalResourcePolicy.Enabled, nestedOptions.ExternalResources);
        Assert.False(nestedOptions.PreserveUnknownElements);
        Assert.False(nestedOptions.PreferSvg2Href);
        Assert.Single(nestedDocument.Descendants().OfType<SvgScript>());
        Assert.Single(nestedDocument.Descendants().OfType<SvgSet>());
        Assert.Equal(Color.Green.ToArgb(), fill.Colour.ToArgb());
    }

    [Fact]
    public void GetImage_NestedSvgImageDoesNotLoosenSecureResourcePolicy()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var imagePath = Path.Combine(tempDirectory.FullName, "nested.png");
            File.WriteAllBytes(imagePath, new byte[] { 1, 2, 3, 4 });
            var imageUri = new Uri(Path.GetFullPath(imagePath)).AbsoluteUri;
            var nestedSvg = $$"""
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <image id="nested-asset" href="{{imageUri}}" width="16" height="16" />
                </svg>
                """;
            var nestedDataUri = "data:image/svg+xml;base64," + Convert.ToBase64String(System.Text.Encoding.UTF8.GetBytes(nestedSvg));
            var parentSvg = $$"""
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <image id="asset" href="{{nestedDataUri}}" width="16" height="16" />
                </svg>
                """;
            var parameters = new SvgParameters(
                null,
                null,
                null,
                new SvgDocumentLoadOptions
                {
                    ProcessingMode = SvgProcessingMode.SecureAnimated,
                    ExternalResources = SvgExternalResourcePolicy.Enabled
                });

            var parentDocument = SvgService.FromSvg(parentSvg, parameters);
            var parentImage = Assert.IsType<SvgImage>(parentDocument!.GetElementById("asset"));
            Assert.True(parentImage.TryGetEffectiveHrefString(out var parentHref));

            var nestedDocument = Assert.IsType<SvgDocument>(SvgService.GetImage(parentHref, parentImage, new CountingAssetLoader()));
            var nestedImage = Assert.IsType<SvgImage>(nestedDocument.GetElementById("nested-asset"));
            Assert.True(nestedImage.TryGetEffectiveHrefString(out var nestedHref));
            var assetLoader = new CountingAssetLoader();

            var nestedRaster = SvgService.GetImage(nestedHref, nestedImage, assetLoader);

            Assert.Equal(SvgProcessingMode.SecureStatic, SvgService.GetDocumentLoadOptions(nestedDocument).ProcessingMode);
            Assert.Null(nestedRaster);
            Assert.Equal(0, assetLoader.LoadImageCallCount);
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Theory]
    [InlineData("image/svg+xml")]
    [InlineData("image/svg+xml-compressed")]
    public void GetImage_GzippedSvgDataUriUsesStaticImageDocumentPolicy(string mimeType)
    {
        var nestedSvg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <rect id="shape" width="16" height="16" fill="green">
                <set attributeName="fill" to="red" />
              </rect>
              <script>document.getElementById('shape').setAttribute('fill', 'red');</script>
            </svg>
            """;
        var nestedDataUri = $"data:{mimeType};base64," + Convert.ToBase64String(CompressUtf8(nestedSvg));
        var parentSvg = $$"""
            <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
              <image id="asset" href="{{nestedDataUri}}" width="16" height="16" />
            </svg>
            """;
        var parameters = new SvgParameters(
            null,
            null,
            null,
            new SvgDocumentLoadOptions
            {
                ProcessingMode = SvgProcessingMode.DynamicInteractive,
                ExternalResources = SvgExternalResourcePolicy.Enabled
            });

        var parentDocument = SvgService.FromSvg(parentSvg, parameters);
        var parentImage = Assert.IsType<SvgImage>(parentDocument!.GetElementById("asset"));
        Assert.True(parentImage.TryGetEffectiveHrefString(out var parentHref));

        var nestedDocument = Assert.IsType<SvgDocument>(SvgService.GetImage(parentHref, parentImage, new CountingAssetLoader()));
        var nestedOptions = SvgService.GetDocumentLoadOptions(nestedDocument);
        var shape = Assert.IsType<SvgRectangle>(nestedDocument.GetElementById("shape"));
        var fill = Assert.IsType<SvgColourServer>(shape.Fill);

        Assert.Equal(SvgProcessingMode.Static, nestedOptions.ProcessingMode);
        Assert.Equal(SvgExternalResourcePolicy.Enabled, nestedOptions.ExternalResources);
        Assert.Single(nestedDocument.Descendants().OfType<SvgScript>());
        Assert.Single(nestedDocument.Descendants().OfType<SvgSet>());
        Assert.Equal(Color.Green.ToArgb(), fill.Colour.ToArgb());
    }

    [Fact]
    public void GetReference_SameDocumentAndDataOnlyBlocksExternalSvgElementReference()
    {
        var previousResolveExternalElements = SvgDocument.ResolveExternalElements;
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            SvgDocument.ResolveExternalElements = ExternalType.Local | ExternalType.Remote;
            var externalSvgPath = Path.Combine(tempDirectory.FullName, "external.svg");
            File.WriteAllText(externalSvgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <rect id="external-shape" width="16" height="16" />
                </svg>
                """);
            var documentPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(documentPath, MinimalSvg);
            var document = SvgService.OpenSvg(
                documentPath,
                new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.SameDocumentAndDataOnly)));

            var referenced = SvgService.GetReference<SvgElement>(
                document!,
                new Uri("external.svg#external-shape", UriKind.RelativeOrAbsolute));

            Assert.Null(referenced);
        }
        finally
        {
            SvgDocument.ResolveExternalElements = previousResolveExternalElements;
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void GetReference_SameOriginExternalSvgInheritsResourcePolicy()
    {
        var previousResolveExternalElements = SvgDocument.ResolveExternalElements;
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            SvgDocument.ResolveExternalElements = ExternalType.Local | ExternalType.Remote;
            var externalSvgPath = Path.Combine(tempDirectory.FullName, "external.svg");
            File.WriteAllText(externalSvgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <rect id="external-shape" width="16" height="16" />
                </svg>
                """);
            var documentPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(documentPath, MinimalSvg);
            var document = SvgService.OpenSvg(
                documentPath,
                new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin)));
            var resolvedReferenceUri = new Uri(new Uri(document!.BaseUri!, "external.svg").AbsoluteUri + "#external-shape");

            Assert.True(SvgService.AllowsExternalResource(document, resolvedReferenceUri));

            var referenced = SvgService.GetReference<SvgElement>(
                document,
                new Uri("external.svg#external-shape", UriKind.RelativeOrAbsolute));

            Assert.NotNull(referenced);
            Assert.Equal(
                SvgExternalResourcePolicy.SameOrigin,
                SvgService.GetDocumentLoadOptions(referenced.OwnerDocument).ExternalResources);
        }
        finally
        {
            SvgDocument.ResolveExternalElements = previousResolveExternalElements;
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void GetReference_ExternalSvgFragmentDoesNotApplyLinkedStylesheets()
    {
        var previousResolveExternalElements = SvgDocument.ResolveExternalElements;
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            SvgDocument.ResolveExternalElements = ExternalType.Local | ExternalType.Remote;
            var cssPath = Path.Combine(tempDirectory.FullName, "external.css");
            File.WriteAllText(cssPath, "#external-shape { fill: #ff0000; }");
            var externalSvgPath = Path.Combine(tempDirectory.FullName, "external.svg");
            File.WriteAllText(externalSvgPath, """
                <?xml-stylesheet type="text/css" href="external.css"?>
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <rect id="external-shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var documentPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(documentPath, MinimalSvg);
            var document = SvgService.OpenSvg(
                documentPath,
                new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin)));

            var referenced = Assert.IsType<SvgRectangle>(SvgService.GetReference<SvgElement>(
                document!,
                new Uri("external.svg#external-shape", UriKind.RelativeOrAbsolute)));
            var fill = Assert.IsType<SvgColourServer>(referenced.Fill);

            Assert.Equal(Color.Black.ToArgb(), fill.Colour.ToArgb());
            Assert.Equal(
                SvgExternalResourcePolicy.SameOrigin,
                SvgService.GetDocumentLoadOptions(referenced.OwnerDocument).ExternalResources);
        }
        finally
        {
            SvgDocument.ResolveExternalElements = previousResolveExternalElements;
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void GetReference_DisabledResourcePolicyAllowsAbsoluteSameDocumentReference()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var documentPath = Path.Combine(tempDirectory.FullName, "source.svg");
            File.WriteAllText(documentPath, MinimalSvg);
            var document = SvgService.OpenSvg(
                documentPath,
                new SvgParameters(null, null, null, CreateLoadOptions(SvgExternalResourcePolicy.Disabled)));
            var referenceUri = new Uri(new Uri(Path.GetFullPath(documentPath)).AbsoluteUri + "#shape");

            var referenced = SvgService.GetReference<SvgElement>(document!, referenceUri);

            Assert.Same(document!.GetElementById("shape"), referenced);
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    [Fact]
    public void OpenSvg_SameOriginResourcePolicyBlocksCssImportsOutsideDocumentDirectory()
    {
        var tempDirectory = Directory.CreateTempSubdirectory();

        try
        {
            var documentDirectory = Directory.CreateDirectory(Path.Combine(tempDirectory.FullName, "document"));
            var cssPath = Path.Combine(tempDirectory.FullName, "outside.css");
            File.WriteAllText(cssPath, "#shape { fill: #ff0000; }");
            var svgPath = Path.Combine(documentDirectory.FullName, "source.svg");
            File.WriteAllText(svgPath, """
                <svg xmlns="http://www.w3.org/2000/svg" width="16" height="16">
                  <style>@import "../outside.css";</style>
                  <rect id="shape" width="16" height="16" fill="#000000" />
                </svg>
                """);
            var parameters = new SvgParameters(
                null,
                null,
                null,
                CreateLoadOptions(SvgExternalResourcePolicy.SameOrigin));

            var document = SvgService.OpenSvg(svgPath, parameters);
            var shape = Assert.IsType<SvgRectangle>(document!.GetElementById("shape"));
            var fill = Assert.IsType<SvgColourServer>(shape.Fill);

            Assert.Equal(Color.Black.ToArgb(), fill.Colour.ToArgb());
        }
        finally
        {
            tempDirectory.Delete(recursive: true);
        }
    }

    private static SvgDocument CreateDocument(SvgExternalResourcePolicy externalResourcePolicy)
    {
        return SvgService.FromSvg(
            MinimalSvg,
            new SvgParameters(null, null, null, CreateLoadOptions(externalResourcePolicy)))!;
    }

    private static SvgDocumentLoadOptions CreateLoadOptions(SvgExternalResourcePolicy externalResourcePolicy)
    {
        return new SvgDocumentLoadOptions
        {
            ExternalResources = externalResourcePolicy
        };
    }

    private static byte[] CompressUtf8(string text)
    {
        using var memoryStream = new MemoryStream();
        using (var gzipStream = new GZipStream(memoryStream, CompressionLevel.Optimal, leaveOpen: true))
        {
            var bytes = System.Text.Encoding.UTF8.GetBytes(text);
            gzipStream.Write(bytes, 0, bytes.Length);
        }

        return memoryStream.ToArray();
    }

    private sealed class CountingAssetLoader : ISvgAssetLoader, ISvgImageAssetLoader
    {
        public int LoadImageCallCount { get; private set; }

        public SvgImageLoadContext? LastImageLoadContext { get; private set; }

        public bool EnableSvgFonts => false;

        public SKImage LoadImage(Stream stream)
        {
            LoadImageCallCount++;
            return new SKImage
            {
                Data = SKImage.FromStream(stream),
                Width = 1f,
                Height = 1f
            };
        }

        public SKImage LoadImage(Stream stream, SvgImageLoadContext context)
        {
            LastImageLoadContext = context;
            return LoadImage(stream);
        }

        public List<TypefaceSpan> FindTypefaces(string? text, SKPaint paintPreferredTypeface)
            => new();

        public SKFontMetrics GetFontMetrics(SKPaint paint)
            => default;

        public float MeasureText(string? text, SKPaint paint, ref SKRect bounds)
            => 0f;

        public SKPath? GetTextPath(string? text, SKPaint paint, float x, float y)
            => new SKPath();
    }
}
