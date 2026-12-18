// Copyright (c) Wiesław Šoltés. All rights reserved.
// Licensed under the MIT license. See LICENSE file in the project root for details.
using System;
using System.Collections.Generic;

namespace ShimSkiaSharp;

public sealed class SKPictureRecorder : ICloneable, IDeepCloneable<SKPictureRecorder>
{
    public SKRect CullRect { get; private set; }

    public SKCanvas? RecordingCanvas { get; private set; }

    public SKCanvas BeginRecording(SKRect cullRect)
    {
        CullRect = cullRect;

        RecordingCanvas = new SKCanvas(new List<CanvasCommand>(), SKMatrix.Identity);

        return RecordingCanvas;
    }

    /// <summary>
    /// Ends the recording. Saves that are still open are closed, so every recorded picture is
    /// balanced, as Skia's recorder guarantees (#589).
    /// </summary>
    public SKPicture EndRecording()
    {
        if (RecordingCanvas is { } canvas)
        {
            while (canvas.OpenSaveCount > 0)
            {
                canvas.Restore();
            }
        }

        var picture = new SKPicture(CullRect, RecordingCanvas?.Commands);

        CullRect = SKRect.Empty;
        RecordingCanvas = null;

        return picture;
    }

    public SKPictureRecorder Clone() => DeepClone(new CloneContext());

    public SKPictureRecorder DeepClone() => Clone();

    object ICloneable.Clone() => Clone();

    internal SKPictureRecorder DeepClone(CloneContext context)
    {
        if (context.TryGet(this, out SKPictureRecorder existing))
        {
            return existing;
        }

        var clone = new SKPictureRecorder();
        context.Add(this, clone);

        clone.CullRect = CullRect;
        clone.RecordingCanvas = RecordingCanvas?.DeepClone(context);

        return clone;
    }
}
