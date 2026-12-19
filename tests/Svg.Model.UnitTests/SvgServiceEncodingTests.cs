using System.IO;
using System.IO.Compression;
using System.Text;
using Svg.Model.Services;
using Xunit;

namespace Svg.Model.UnitTests;

// SVG 1.1 G.3 (conform.ConformingSVGViewers#10): gzip- and deflate-encoded SVG streams must be
// decoded; RFC 2397: non-base64 data: URL payloads are percent-encoded octets.
public class SvgServiceEncodingTests
{
    private const string Svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"10\"><rect id=\"r\" width=\"10\" height=\"10\" fill=\"red\"/></svg>";

    [Fact]
    public void GetCompressionKind_ClassifiesGzipZlibAndRawDeflate()
    {
        Assert.Equal(SvgService.SvgCompressionKind.GZip, SvgService.GetCompressionKind(new byte[] { 0x1f, 0x8b, 0x08 }));
        Assert.Equal(SvgService.SvgCompressionKind.ZLib, SvgService.GetCompressionKind(new byte[] { 0x78, 0x9c }));
        Assert.Equal(SvgService.SvgCompressionKind.ZLib, SvgService.GetCompressionKind(new byte[] { 0x78, 0x01 }));
        Assert.Equal(SvgService.SvgCompressionKind.ZLib, SvgService.GetCompressionKind(new byte[] { 0x78, 0xda }));
        Assert.Equal(SvgService.SvgCompressionKind.RawDeflate, SvgService.GetCompressionKind(new byte[] { 0x78, 0x9d }));
        Assert.Equal(SvgService.SvgCompressionKind.RawDeflate, SvgService.GetCompressionKind(new byte[] { 0x01 }));
    }

    [Theory]
    [InlineData("gzip")]
    [InlineData("zlib")]
    [InlineData("deflate")]
    public void Decompress_DecodesEveryRequiredEncoding(string encoding)
    {
        var compressed = Compress(Encoding.UTF8.GetBytes(Svg), encoding);

        using var decoded = SvgService.Decompress(new MemoryStream(compressed));

        Assert.Equal(Svg, Encoding.UTF8.GetString(decoded.ToArray()));
    }

    [Fact]
    public void PercentDecode_DecodesEscapesAndKeepsMalformedOnes()
    {
        Assert.Equal("<svg a=\"50%\"/>", Encoding.UTF8.GetString(SvgService.PercentDecode("%3Csvg%20a=%2250%%22/%3E")));
        Assert.Equal("100%zz", Encoding.UTF8.GetString(SvgService.PercentDecode("100%zz")));
        Assert.Equal(new byte[] { 0xC3, 0xA9 }, SvgService.PercentDecode("%C3%A9"));
        Assert.Equal(new byte[] { 0xC3, 0xA9 }, SvgService.PercentDecode("\u00e9"));
    }

    private static byte[] Compress(byte[] data, string encoding)
    {
        using var output = new MemoryStream();
        if (encoding == "gzip")
        {
            using var gzip = new GZipStream(output, CompressionLevel.Optimal, leaveOpen: true);
            gzip.Write(data, 0, data.Length);
        }
        else
        {
            if (encoding == "zlib")
            {
                output.WriteByte(0x78);
                output.WriteByte(0x9c);
            }

            using var deflate = new DeflateStream(output, CompressionLevel.Optimal, leaveOpen: true);
            deflate.Write(data, 0, data.Length);
        }

        return output.ToArray();
    }
}
