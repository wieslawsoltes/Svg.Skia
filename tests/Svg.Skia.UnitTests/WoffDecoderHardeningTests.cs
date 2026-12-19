using System;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using Xunit;

namespace Svg.Skia.UnitTests;

public class WoffDecoderHardeningTests
{
    private static readonly MethodInfo s_convert =
        typeof(SkiaSvgAssetLoader).GetMethod("TryConvertWoffToSfnt", BindingFlags.NonPublic | BindingFlags.Static)!;

    private static bool TryConvert(byte[] woff, out byte[] sfnt)
    {
        var args = new object?[] { woff, null };
        var result = (bool)s_convert.Invoke(null, args)!;
        sfnt = (byte[])args[1]!;
        return result;
    }

    private static byte[] CreateWoff(uint originalLength, byte[] tableData)
    {
        var tableOffset = 44 + 20;
        var woff = new byte[tableOffset + tableData.Length];
        WriteUInt32(woff, 0, 0x774F4646);
        WriteUInt32(woff, 4, 0x00010000);
        WriteUInt32(woff, 8, (uint)woff.Length);
        woff[12] = 0;
        woff[13] = 1;
        WriteUInt32(woff, 44, 0x74657374);
        WriteUInt32(woff, 48, (uint)tableOffset);
        WriteUInt32(woff, 52, (uint)tableData.Length);
        WriteUInt32(woff, 56, originalLength);
        WriteUInt32(woff, 60, 0);
        Array.Copy(tableData, 0, woff, tableOffset, tableData.Length);
        return woff;
    }

    private static byte[] Zlib(byte[] data)
    {
        using var output = new MemoryStream();
        output.WriteByte(0x78);
        output.WriteByte(0x9C);
        using (var deflate = new DeflateStream(output, CompressionLevel.Optimal, leaveOpen: true))
        {
            deflate.Write(data, 0, data.Length);
        }

        output.Write(new byte[4], 0, 4);
        return output.ToArray();
    }

    private static void WriteUInt32(byte[] buffer, int offset, uint value)
    {
        buffer[offset] = (byte)(value >> 24);
        buffer[offset + 1] = (byte)(value >> 16);
        buffer[offset + 2] = (byte)(value >> 8);
        buffer[offset + 3] = (byte)value;
    }

    [Fact]
    public void DeclaredLengthAboveCapIsRejectedWithoutAllocating()
    {
        var woff = CreateWoff(0x7FFFFFF0, new byte[] { 0x78, 0x9C, 0x03, 0x00, 0, 0 });

        var before = GC.GetAllocatedBytesForCurrentThread();
        var converted = TryConvert(woff, out var sfnt);
        var allocated = GC.GetAllocatedBytesForCurrentThread() - before;

        Assert.False(converted);
        Assert.Empty(sfnt);
        Assert.True(allocated < 1024 * 1024, $"allocated {allocated} bytes");
    }

    [Fact]
    public void InflatedDataLongerThanDeclaredIsRejected()
    {
        var woff = CreateWoff(16, Zlib(new byte[4096]));

        Assert.False(TryConvert(woff, out _));
    }

    [Fact]
    public void InflatedDataShorterThanDeclaredIsRejected()
    {
        var woff = CreateWoff(4096, Zlib(new byte[16]));

        Assert.False(TryConvert(woff, out _));
    }

    [Fact]
    public void CompressedTableOfExactLengthIsConverted()
    {
        var data = new byte[64];
        for (var i = 0; i < data.Length; i++)
        {
            data[i] = (byte)(i % 7);
        }

        var woff = CreateWoff((uint)data.Length, Zlib(data));

        Assert.True(TryConvert(woff, out var sfnt));
        Assert.Equal(12 + 16 + 64, sfnt.Length);
        Assert.Equal(data, sfnt.AsSpan(28, 64).ToArray());
    }
}
