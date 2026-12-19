using System;
using System.Linq;
using System.Reflection;
using Xunit;

namespace Svg.Skia.UnitTests;

// Regression tests for the performance findings #602, #603 and #604 (formal/SvgSkiaLean/Performance).
public class PerformanceFindingsTests
{
    private static object CreateCache()
    {
        var type = typeof(SKSvg).Assembly.GetType("Svg.Skia.SecondChanceCache`2", throwOnError: true)!
            .MakeGenericType(typeof(int), typeof(int));
        return Activator.CreateInstance(type, nonPublic: true)!;
    }

    private static T Call<T>(object target, string name, params object[] args)
    {
        var method = target.GetType().GetMethods(BindingFlags.Instance | BindingFlags.Public | BindingFlags.NonPublic)
            .First(m => m.Name == name && m.GetParameters().Length == args.Length);
        return (T)method.Invoke(target, args)!;
    }

    private static void Call(object target, string name, params object[] args) => Call<object?>(target, name, args);

    private static bool Contains(object cache, int key) => Call<bool>(cache, "ContainsKey", key);

    [Fact]
    public void SecondChanceCache_KeepsTheWorkingSetOnOverflow()
    {
        // #603: the former clear-all eviction kept nothing of the hot set.
        var cache = CreateCache();
        for (var i = 0; i < 10; i++)
        {
            Call(cache, "TryAdd", i, i);
        }

        for (var i = 0; i < 4; i++)
        {
            var args = new object?[] { i, 0 };
            var hit = (bool)cache.GetType().GetMethod("TryGetValue")!.Invoke(cache, args)!;
            Assert.True(hit);
        }

        Call(cache, "TrimIfOver", 8);

        Assert.Equal(4, Call<int>(cache, "get_Count"));
        for (var i = 0; i < 4; i++)
        {
            Assert.True(Contains(cache, i));
        }
    }

    [Fact]
    public void SecondChanceCache_StaysWithinTheLimitWhenEverythingIsHot()
    {
        var cache = CreateCache();
        for (var i = 0; i < 10; i++)
        {
            Call(cache, "TryAdd", i, i);
            var args = new object?[] { i, 0 };
            cache.GetType().GetMethod("TryGetValue")!.Invoke(cache, args);
        }

        Call(cache, "TrimIfOver", 8);

        Assert.True(Call<int>(cache, "get_Count") <= 8);
    }

    private static byte[] EncodePng(SkiaSharp.SKColor color)
    {
        using var bitmap = new SkiaSharp.SKBitmap(2, 2);
        bitmap.Erase(color);
        using var image = SkiaSharp.SKImage.FromBitmap(bitmap);
        using var data = image.Encode(SkiaSharp.SKEncodedImageFormat.Png, 100);
        return data.ToArray();
    }

    [Fact]
    public void NativeImageCache_IsValidatedExactly()
    {
        // #602: hits are validated exactly (version, array and bytes); replacing or editing the data invalidates the entry.
        var model = new SkiaModel(new SKSvgSettings());
        var getRenderImage = typeof(SkiaModel).GetMethod("GetRenderImage", BindingFlags.Instance | BindingFlags.NonPublic)!;
        var image = new ShimSkiaSharp.SKImage { Data = EncodePng(SkiaSharp.SKColors.Red), Width = 2, Height = 2 };

        var first = getRenderImage.Invoke(model, new object[] { image });
        var second = getRenderImage.Invoke(model, new object[] { image });
        Assert.NotNull(first);
        Assert.Same(first, second);

        image.Data = EncodePng(SkiaSharp.SKColors.Blue);
        var third = getRenderImage.Invoke(model, new object[] { image });
        Assert.NotNull(third);
        Assert.NotSame(first, third);

        var green = EncodePng(SkiaSharp.SKColors.Lime);
        Assert.Equal(green.Length, image.Data!.Length);
        Array.Copy(green, image.Data, green.Length);
        var fourth = getRenderImage.Invoke(model, new object[] { image });
        Assert.NotSame(third, fourth);
    }

    private static int Revision(params int[] values)
    {
        var type = typeof(SkiaModel).GetNestedType("RevisionBuilder", BindingFlags.NonPublic)!;
        var builder = Activator.CreateInstance(type)!;
        var add = type.GetMethod("Add")!.MakeGenericMethod(typeof(int));
        foreach (var value in values)
        {
            add.Invoke(builder, new object[] { value });
        }

        return (int)type.GetMethod("ToRevision")!.Invoke(builder, null)!;
    }

    [Fact]
    public void RevisionBuilder_ResistsTheFormerBit31Collision()
    {
        // The former combiner (h * 397) ^ x collided for (a, b) and (a ^ 2^31, b ^ 2^31) whatever the start state.
        const int a = 0x1234567;
        const int b = 0x7654321;
        Assert.NotEqual(Revision(a, b), Revision(a ^ int.MinValue, b ^ int.MinValue));
        Assert.Equal(Revision(a, b), Revision(a, b));
    }

    private static int[] Address(SvgElement element)
    {
        var type = typeof(SvgElement).Assembly.GetType("Svg.SvgElementAddress", throwOnError: true)!;
        var address = type.GetMethod("Create", BindingFlags.Public | BindingFlags.Static)!.Invoke(null, new object[] { element })!;
        return (int[])type.GetProperty("ChildIndexes")!.GetValue(address)!;
    }

    [Fact]
    public void ElementAddress_StaysCorrectAfterSiblingsChange()
    {
        // #604: large child lists use an index snapshot; it must never return a stale index.
        var group = new SvgGroup();
        var document = new SvgDocument();
        document.Children.Add(group);
        var children = Enumerable.Range(0, 20).Select(_ => new SvgRectangle()).ToArray();
        foreach (var child in children)
        {
            group.Children.Add(child);
        }

        for (var i = 0; i < children.Length; i++)
        {
            Assert.Equal(new[] { 0, i }, Address(children[i]));
        }

        group.Children.Insert(0, new SvgCircle());
        group.Children.Remove(children[5]);

        Assert.Equal(new[] { 0, 1 }, Address(children[0]));
        Assert.Equal(new[] { 0, 5 }, Address(children[4]));
        Assert.Equal(new[] { 0, 6 }, Address(children[6]));
        Assert.Equal(new[] { 0, 19 }, Address(children[19]));
    }
}
