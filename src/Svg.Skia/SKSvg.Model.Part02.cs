using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Threading;
using System.Xml;
using ShimSkiaSharp;
using Svg;
using Svg.Model;
using Svg.Model.Services;

namespace Svg.Skia;

public partial class SKSvg
{

    public bool NotifyAccessKey(string? accessKey, TimeSpan presentationTime)
    {
        if (!RecordAnimationAccessKey(accessKey, presentationTime))
        {
            return false;
        }

        RefreshCurrentAnimationFrame(bypassThrottle: true);
        return true;
    }

    private bool TryGetAnimationElement(string animationElementId, out SvgAnimationElement animation)
    {
        animation = null!;
        if (string.IsNullOrWhiteSpace(animationElementId) ||
            SourceDocument?.GetElementById(animationElementId) is not SvgAnimationElement resolvedAnimation)
        {
            return false;
        }

        animation = resolvedAnimation;
        return true;
    }

    private bool ScheduleAnimationElement(SvgAnimationElement? animation, TimeSpan offset, bool begin)
    {
        if (animation is null || AnimationController is null)
        {
            return false;
        }

        var scheduled = begin
            ? AnimationController.BeginElement(animation, offset)
            : AnimationController.EndElement(animation, offset);
        if (scheduled)
        {
            NotifyAnimationTimelineMutation();
        }

        return scheduled;
    }

    public bool FlushPendingAnimationFrame()
    {
        if (_pendingAnimationFrameState is not { } pendingFrameState)
        {
            return false;
        }

        return RenderAnimationFrame(pendingFrameState, raiseInvalidation: true, bypassThrottle: true);
    }

    public bool Save(System.IO.Stream stream, SkiaSharp.SKColor background, SkiaSharp.SKEncodedImageFormat format = SkiaSharp.SKEncodedImageFormat.Png, int quality = 100, float scaleX = 1f, float scaleY = 1f)
    {
        SKPicture? model;
        lock (Sync)
        {
            model = Model;
        }

        if (ContainsNonScalingStroke(model) &&
            TrySaveModelImage(model, stream, background, format, quality, scaleX, scaleY))
        {
            return true;
        }

        if (Picture is { })
        {
            if (Picture.ToImage(stream, background, format, quality, scaleX, scaleY, SkiaSharp.SKColorType.Rgba8888, SkiaSharp.SKAlphaType.Premul, Settings.Srgb))
            {
                return true;
            }
        }

        return TrySaveBlankModelImage(stream, background, format, quality, scaleX, scaleY);
    }

    public bool Save(string path, SkiaSharp.SKColor background, SkiaSharp.SKEncodedImageFormat format = SkiaSharp.SKEncodedImageFormat.Png, int quality = 100, float scaleX = 1f, float scaleY = 1f)
    {
        using var stream = System.IO.File.Open(path, System.IO.FileMode.Create, System.IO.FileAccess.ReadWrite, System.IO.FileShare.None);
        if (Save(stream, background, format, quality, scaleX, scaleY))
        {
            return true;
        }

        stream.SetLength(0);
        return false;
    }

    private bool TrySaveBlankModelImage(System.IO.Stream stream, SkiaSharp.SKColor background, SkiaSharp.SKEncodedImageFormat format, int quality, float scaleX, float scaleY)
    {
        SKPicture? model;
        lock (Sync)
        {
            model = Model;
        }

        if (model is null)
        {
            return false;
        }

        var width = model.CullRect.Width * scaleX;
        var height = model.CullRect.Height * scaleY;
        if (!(width > 0) || !(height > 0))
        {
            return false;
        }

        var imageInfo = new SkiaSharp.SKImageInfo((int)width, (int)height, SkiaSharp.SKColorType.Rgba8888, SkiaSharp.SKAlphaType.Premul, Settings.Srgb);
        using var bitmap = new SkiaSharp.SKBitmap(imageInfo);
        using var canvas = new SkiaSharp.SKCanvas(bitmap);
        canvas.Clear(background);

        using var image = SkiaSharp.SKImage.FromBitmap(bitmap);
        using var data = image.Encode(format, quality);
        if (data is null)
        {
            return false;
        }

        data.SaveTo(stream);
        return true;
    }

    private bool TrySaveModelImage(SKPicture? model, System.IO.Stream stream, SkiaSharp.SKColor background, SkiaSharp.SKEncodedImageFormat format, int quality, float scaleX, float scaleY)
    {
        if (model is null)
        {
            return false;
        }

        var width = model.CullRect.Width * scaleX;
        var height = model.CullRect.Height * scaleY;
        if (!(width > 0) || !(height > 0))
        {
            return false;
        }

        var imageInfo = new SkiaSharp.SKImageInfo((int)width, (int)height, SkiaSharp.SKColorType.Rgba8888, SkiaSharp.SKAlphaType.Premul, Settings.Srgb);
        using var bitmap = new SkiaSharp.SKBitmap(imageInfo);
        using var canvas = new SkiaSharp.SKCanvas(bitmap);
        canvas.Clear(background);
        canvas.Save();
        canvas.Scale(scaleX, scaleY);
        SkiaModel.Draw(model, canvas);
        canvas.Restore();

        using var image = SkiaSharp.SKImage.FromBitmap(bitmap);
        using var data = image.Encode(format, quality);
        if (data is null)
        {
            return false;
        }

        data.SaveTo(stream);
        return true;
    }

    private static bool ContainsNonScalingStroke(SKPicture? model)
    {
        if (model?.Commands is not { } commands)
        {
            return false;
        }

        for (var i = 0; i < commands.Count; i++)
        {
            switch (commands[i])
            {
                case DrawPathCanvasCommand { Paint: { IsStrokeNonScaling: true, Style: SKPaintStyle.Stroke } }:
                    return true;

                case DrawPictureCanvasCommand { Picture: { } picture }
                    when ContainsNonScalingStroke(picture):
                    return true;
            }
        }

        return false;
    }

    public void Draw(SkiaSharp.SKCanvas canvas)
    {
        BeginDraw();
        try
        {
            canvas.Save();
            ApplyViewerTransform(canvas);
            if (Wireframe && Model is { })
            {
                var wireframePicture = WireframePicture;
                if (wireframePicture is null && Model is { } model)
                {
                    var newWireframe = SkiaModel.ToWireframePicture(model);
                    lock (Sync)
                    {
                        if (WireframePicture is null)
                        {
                            WireframePicture = newWireframe;
                        }
                        else
                        {
                            newWireframe?.Dispose();
                        }
                        wireframePicture = WireframePicture;
                    }
                }

                if (wireframePicture is { })
                {
                    canvas.DrawPicture(wireframePicture);
                }
            }
            else if (!TryDrawAnimationLayers(canvas))
            {
                SKPicture? model;
                lock (Sync)
                {
                    model = Model;
                }

                if (ContainsNonScalingStroke(model))
                {
                    if (model is not null)
                    {
                        SkiaModel.Draw(model, canvas);
                    }
                }
                else
                {
                    var picture = Picture;
                    if (picture is null)
                    {
                        canvas.Restore();
                        return;
                    }

                    canvas.DrawPicture(picture);
                }
            }
            canvas.Restore();
        }
        finally
        {
            EndDraw();
        }

        RaiseOnDraw(new SKSvgDrawEventArgs(canvas));
    }

    private void Reset()
    {
        ReplaceAnimationController(null);
        if (AssetLoader is ISvgDocumentFontLoader fontLoader)
        {
            fontLoader.ClearDocumentFonts();
        }

        SourceDocument = null;
        _javaScriptRuntime = null;
        ClearAnimationRenderState();
        ClearTextSelectionCore();

        lock (Sync)
        {
            WaitForDrawsLocked();
            Model = null;

            _picture?.Dispose();
            _picture = null;

            WireframePicture?.Dispose();
            WireframePicture = null;
        }

        InvalidateRetainedSceneGraph();
    }

    public void Dispose()
    {
        Reset();
        _originalStream?.Dispose();
    }

    private void BeginDraw()
    {
        lock (Sync)
        {
            _activeDraws++;
        }
    }

    private void EndDraw()
    {
        lock (Sync)
        {
            if (_activeDraws > 0 && --_activeDraws == 0)
            {
                Monitor.PulseAll(Sync);
            }
        }
    }

    private void WaitForDrawsLocked()
    {
        while (_activeDraws > 0)
        {
            Monitor.Wait(Sync);
        }
    }

    private SkiaSharp.SKPicture? RenderSvgDocument(SvgDocument svgDocument, bool invalidateRetainedSceneGraph = true)
    {
        using var processingScope = SvgProcessingLimits.Enter("SVG document rendering");
        DisableAnimationLayerCaching();

        if (!SvgSceneRuntime.TryCompile(svgDocument, AssetLoader, _ignoreAttributes, GetStandaloneViewport(), out var sceneDocument) ||
            sceneDocument is null)
        {
            return null;
        }

        if (invalidateRetainedSceneGraph)
        {
            lock (Sync)
            {
                _retainedSceneGraph = sceneDocument;
                _retainedSceneGraphDirty = false;
            }
        }

        return RenderRetainedSceneDocument(sceneDocument) ? Picture : null;
    }

    private bool RenderRetainedSceneDocument(SvgSceneDocument sceneDocument)
    {
        using var documentFontScope = PushDocumentFonts(sceneDocument.SourceDocument, sceneDocument.AssetLoader);
        var model = sceneDocument.CreateModel();
        if (model is null)
        {
            return false;
        }

        ApplyTextSelectionRendering(model);

        var picture = SkiaModel.ToSKPicture(model);
        if (picture is null)
        {
            return false;
        }

        lock (Sync)
        {
            WaitForDrawsLocked();

            Model = model;

            _picture?.Dispose();
            _picture = picture;

            WireframePicture?.Dispose();
            WireframePicture = null;
        }

        return true;
    }

    private void ApplyTextSelectionRendering(SKPicture model)
    {
        if (!Settings.EnableTextSelectionRendering)
        {
            return;
        }

        RefreshTextSelectionMetrics();

        SvgTextSelectionRange[] selections;
        lock (Sync)
        {
            if (_textSelections.Count == 0)
            {
                return;
            }

            selections = _textSelections.ToArray();
        }

        for (var i = 0; i < selections.Length; i++)
        {
            var selection = selections[i];
            if (!HasTextSelectionTarget(selection) ||
                !TryCreateTextSelectionCommand(selection, out var command))
            {
                continue;
            }

            _ = InsertTextSelectionCommand(model, selection, command);
        }
    }

    private static bool HasTextSelectionTarget(SvgTextSelectionRange selection)
    {
        return !string.IsNullOrWhiteSpace(selection.ElementAddress) ||
               !string.IsNullOrWhiteSpace(selection.ElementId);
    }

    private bool TryCreateTextSelectionCommand(SvgTextSelectionRange selection, out DrawPathCanvasCommand command)
    {
        command = default!;
        if (selection.VisualExtents.Count == 0)
        {
            return false;
        }

        var path = new SKPath();
        for (var i = 0; i < selection.VisualExtents.Count; i++)
        {
            var extent = selection.VisualExtents[i];
            if (!IsRenderableSelectionExtent(extent))
            {
                continue;
            }

            path.AddRect(extent);
        }

        if (path.IsEmpty)
        {
            return false;
        }

        var color = Settings.TextSelectionColor;
        var paint = new SKPaint
        {
            Style = SKPaintStyle.Fill,
            IsAntialias = false,
            Color = new SKColor(color.Red, color.Green, color.Blue, color.Alpha)
        };

        command = new DrawPathCanvasCommand(path, paint)
        {
            SourceElementId = selection.ElementId,
            SourceElementAddress = selection.ElementAddress,
            SourceElementTypeName = "SvgTextSelection"
        };
        return true;
    }

    private static bool IsRenderableSelectionExtent(SKRect extent)
    {
        return IsFinite(extent.Left) &&
               IsFinite(extent.Top) &&
               IsFinite(extent.Right) &&
               IsFinite(extent.Bottom) &&
               extent.Width > 0f &&
               extent.Height > 0f;
    }

    private static bool IsFinite(float value) => !float.IsNaN(value) && !float.IsInfinity(value);

    private static bool InsertTextSelectionCommand(SKPicture picture, SvgTextSelectionRange selection, DrawPathCanvasCommand command)
    {
        var commands = picture.Commands;
        if (commands is null)
        {
            return false;
        }

        for (var i = 0; i < commands.Count; i++)
        {
            var current = commands[i];
            if (current is DrawPictureCanvasCommand { Picture: { } nestedPicture } drawPictureCommand &&
                PictureContainsSelectionTarget(nestedPicture, selection))
            {
                var nestedClone = nestedPicture.DeepClone();
                if (InsertTextSelectionCommand(nestedClone, selection, command))
                {
                    commands[i] = CloneDrawPictureCommandWithPicture(drawPictureCommand, nestedClone);
                    return true;
                }
            }

            if (!IsTextDrawingCommand(current) ||
                !IsSelectionTargetCommand(current, selection))
            {
                continue;
            }

            commands.Insert(i, command);
            return true;
        }

        return false;
    }

    private static bool PictureContainsSelectionTarget(SKPicture picture, SvgTextSelectionRange selection)
    {
        var commands = picture.Commands;
        if (commands is null)
        {
            return false;
        }

        for (var i = 0; i < commands.Count; i++)
        {
            var current = commands[i];
            if (IsTextDrawingCommand(current) &&
                IsSelectionTargetCommand(current, selection))
            {
                return true;
            }

            if (current is DrawPictureCanvasCommand { Picture: { } nestedPicture } &&
                PictureContainsSelectionTarget(nestedPicture, selection))
            {
                return true;
            }
        }

        return false;
    }

    private static DrawPictureCanvasCommand CloneDrawPictureCommandWithPicture(DrawPictureCanvasCommand source, SKPicture picture)
    {
        return new DrawPictureCanvasCommand(picture)
        {
            SourceElementId = source.SourceElementId,
            SourceElementAddress = source.SourceElementAddress,
            SourceElementTypeName = source.SourceElementTypeName
        };
    }

    private static bool IsTextDrawingCommand(CanvasCommand command)
    {
        return command is DrawPathCanvasCommand or
            DrawPositionedTextRunCanvasCommand or
            DrawTextCanvasCommand or
            DrawTextBlobCanvasCommand or
            DrawTextOnPathCanvasCommand;
    }

    private static bool IsSelectionTargetCommand(CanvasCommand command, SvgTextSelectionRange selection)
    {
        if (!string.IsNullOrWhiteSpace(selection.ElementAddress) &&
            IsSameOrDescendantSelectionAddress(command.SourceElementAddress, selection.ElementAddress!))
        {
            return true;
        }

        return !string.IsNullOrWhiteSpace(selection.ElementId) &&
               string.Equals(command.SourceElementId, selection.ElementId, StringComparison.Ordinal);
    }

    private static bool IsSameOrDescendantSelectionAddress(string? candidate, string ancestor)
    {
        if (string.IsNullOrWhiteSpace(candidate))
        {
            return false;
        }

        return string.Equals(candidate, ancestor, StringComparison.Ordinal) ||
               candidate!.StartsWith(ancestor + "/", StringComparison.Ordinal);
    }
}
