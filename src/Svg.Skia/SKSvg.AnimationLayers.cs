using System;
using System.Collections.Generic;
using ShimSkiaSharp;
using Svg;
using Svg.Model;

namespace Svg.Skia;

public partial class SKSvg
{
    private sealed class AnimationLayerRootInfo
    {
        public AnimationLayerRootInfo(string compilationRootKey, SvgSceneNode rootNode, int order)
        {
            CompilationRootKey = compilationRootKey;
            RootNode = rootNode;
            Order = order;
        }

        public string CompilationRootKey { get; }

        public SvgSceneNode RootNode { get; }

        public int Order { get; }
    }

    private sealed class RetainedAnimationLayerEntry
    {
        public RetainedAnimationLayerEntry(string compilationRootKey, SvgSceneNode rootNode, int order)
        {
            CompilationRootKey = compilationRootKey;
            RootNode = rootNode;
            Order = order;
            IsDirty = true;
        }

        public string CompilationRootKey { get; }

        public SvgSceneNode RootNode { get; private set; }

        public int Order { get; private set; }

        public SKPicture? Model { get; private set; }

        public SkiaSharp.SKPicture? Picture { get; private set; }

        public bool IsDirty { get; private set; }

        public bool Sync(SvgSceneNode rootNode, int order)
        {
            var changed = !ReferenceEquals(RootNode, rootNode) || Order != order;
            RootNode = rootNode;
            Order = order;
            if (changed)
            {
                IsDirty = true;
            }

            return changed;
        }

        public void MarkDirty()
        {
            IsDirty = true;
        }

        public void Rebuild(
            SKSvg owner,
            SvgSceneDocument sceneDocument,
            DrawAttributes ignoreAttributes,
            List<SkiaSharp.SKPicture> deferredDisposals)
        {
            if (!IsDirty && Model is { } && Picture is { })
            {
                return;
            }

            using var documentFontScope = PushDocumentFonts(sceneDocument.SourceDocument, sceneDocument.AssetLoader);
            var newModel = RecordOverlayNodeModel(sceneDocument, RootNode, ignoreAttributes);
            var newPicture = newModel is null ? null : owner.SkiaModel.ToSKPicture(newModel);

            owner.ReplaceRegisteredPicture(Model, Picture, newModel, newPicture, deferredDisposals);

            Model = newModel;
            Picture = newPicture;
            IsDirty = false;
        }

        public void Dispose(SKSvg owner, List<SkiaSharp.SKPicture>? deferredDisposals = null)
        {
            owner.DisposeRegisteredPicture(Model, Picture, deferredDisposals);
            Model = null;
            Picture = null;
            IsDirty = false;
        }
    }

    private string[]? _animationLayerTargetKeys;
    private RetainedAnimationLayerEntry[]? _animationLayerEntries;
    private Dictionary<string, RetainedAnimationLayerEntry>? _animationLayerEntriesByKey;
    private SKRect? _animationLayerBounds;
    private SKPicture? _staticAnimationLayerModel;
    private SKPicture? _dynamicAnimationLayerModel;
    private SkiaSharp.SKPicture? _staticAnimationLayerPicture;
    private SkiaSharp.SKPicture? _dynamicAnimationLayerPicture;

    public bool UsesAnimationLayerCaching { get; private set; }

    private bool TryInitializeAnimationLayerCaching(SvgSceneDocument sceneDocument)
    {
        if (AnimationController is null)
        {
            return false;
        }

        if (AnimationController.HasDocumentRootAnimationTargets())
        {
            DisableAnimationLayerCaching();
            return false;
        }

        var animatedTargetKeys = AnimationController.GetAnimatedTargetAddressKeys();
        if (animatedTargetKeys.Count == 0)
        {
            DisableAnimationLayerCaching();
            return false;
        }

        var deferredDisposals = new List<SkiaSharp.SKPicture>();
        try
        {
            if (!TryRefreshAnimationLayerEntries(
                    sceneDocument,
                    animatedTargetKeys,
                    markAllDirty: true,
                    deferredDisposals,
                    out _))
            {
                DisableAnimationLayerCaching();
                return false;
            }

            lock (Sync)
            {
                WaitForDrawsLocked();
                UsesAnimationLayerCaching = true;
                DisposeDeferredPictures(deferredDisposals);
            }

            return true;
        }
        catch
        {
            DisposeDeferredPictures(deferredDisposals);
            DisableAnimationLayerCaching();
            return false;
        }
    }

    private void DisableAnimationLayerCaching()
    {
        lock (Sync)
        {
            WaitForDrawsLocked();

            if (_animationLayerEntries is { Length: > 0 } entries)
            {
                for (var i = 0; i < entries.Length; i++)
                {
                    entries[i].Dispose(this);
                }
            }

            DisposeRegisteredPicture(_staticAnimationLayerModel, _staticAnimationLayerPicture);
            DisposeRegisteredPicture(_dynamicAnimationLayerModel, _dynamicAnimationLayerPicture);

            _animationLayerTargetKeys = null;
            _animationLayerEntries = null;
            _animationLayerEntriesByKey = null;
            _animationLayerBounds = null;
            _staticAnimationLayerModel = null;
            _dynamicAnimationLayerModel = null;
            _staticAnimationLayerPicture = null;
            _dynamicAnimationLayerPicture = null;
            UsesAnimationLayerCaching = false;
        }
    }

    private bool TryRenderAnimationLayerFrame(
        SvgSceneDocument sceneDocument,
        SvgAnimationFrameState frameState,
        SvgAnimationFrameState? previousState)
    {
        if (!UsesAnimationLayerCaching)
        {
            return false;
        }

        var deferredDisposals = new List<SkiaSharp.SKPicture>();
        var completed = false;

        try
        {
            if (!TryRefreshAnimationLayerEntries(
                    sceneDocument,
                    _animationLayerTargetKeys ?? Array.Empty<string>(),
                    markAllDirty: previousState is null,
                    deferredDisposals,
                    out var layerEntries))
            {
                return false;
            }

            if (previousState is null)
            {
                for (var i = 0; i < layerEntries.Length; i++)
                {
                    layerEntries[i].MarkDirty();
                }
            }
            else
            {
                for (var i = 0; i < layerEntries.Length; i++)
                {
                    if (layerEntries[i].RootNode.IsDirty)
                    {
                        layerEntries[i].MarkDirty();
                    }
                }

                foreach (var attribute in frameState.EnumerateDirtyAttributes(previousState))
                {
                    if (!TryMarkAnimationLayerEntriesDirty(
                            sceneDocument,
                            layerEntries,
                            attribute.TargetAddress.Key,
                            IsInheritedAnimationAttribute(attribute.AttributeName)))
                    {
                        return false;
                    }
                }

                foreach (var removedAttribute in frameState.EnumerateRemovedAttributes(previousState))
                {
                    if (!TryGetAddressKey(removedAttribute.Key, out var addressKey) ||
                        !TryMarkAnimationLayerEntriesDirty(
                            sceneDocument,
                            layerEntries,
                            addressKey,
                            IsInheritedAnimationAttribute(removedAttribute.AttributeName)))
                    {
                        return false;
                    }
                }
            }

            for (var i = 0; i < layerEntries.Length; i++)
            {
                layerEntries[i].Rebuild(this, sceneDocument, IgnoreAttributes, deferredDisposals);
            }

            var cullRect = _animationLayerBounds ?? sceneDocument.CullRect;
            using var documentFontScope = PushDocumentFonts(sceneDocument.SourceDocument, sceneDocument.AssetLoader);
            var dynamicLayerModel = RecordDynamicLayerModel(layerEntries, cullRect);
            var dynamicLayerPicture = SkiaModel.ToSKPicture(dynamicLayerModel);
            var compositeModel = ComposeAnimationLayerModel(_staticAnimationLayerModel, dynamicLayerModel, cullRect);

            lock (Sync)
            {
                WaitForDrawsLocked();

                Model = compositeModel;

                ReplaceRegisteredPicture(
                    _dynamicAnimationLayerModel,
                    _dynamicAnimationLayerPicture,
                    dynamicLayerModel,
                    dynamicLayerPicture,
                    deferredDisposals);

                _dynamicAnimationLayerModel = dynamicLayerModel;
                _dynamicAnimationLayerPicture = dynamicLayerPicture;

                _picture?.Dispose();
                _picture = null;

                WireframePicture?.Dispose();
                WireframePicture = null;

                sceneDocument.ClearDirty();
                DisposeDeferredPictures(deferredDisposals);
            }

            completed = true;
            return true;
        }
        finally
        {
            if (!completed)
            {
                DisposeDeferredPictures(deferredDisposals);
            }
        }
    }

    private bool TryDrawAnimationLayers(SkiaSharp.SKCanvas canvas)
    {
        if (!UsesAnimationLayerCaching)
        {
            return false;
        }

        SKPicture? staticLayerModel;
        SKPicture? dynamicLayerModel;
        SkiaSharp.SKPicture? staticLayerPicture;
        SkiaSharp.SKPicture? dynamicLayerPicture;
        lock (Sync)
        {
            staticLayerModel = _staticAnimationLayerModel;
            dynamicLayerModel = _dynamicAnimationLayerModel;
            staticLayerPicture = _staticAnimationLayerPicture;
            dynamicLayerPicture = _dynamicAnimationLayerPicture;
        }

        if (staticLayerModel is null &&
            dynamicLayerModel is null &&
            staticLayerPicture is null &&
            dynamicLayerPicture is null)
        {
            return false;
        }

        DrawAnimationLayer(staticLayerModel, staticLayerPicture, canvas);
        DrawAnimationLayer(dynamicLayerModel, dynamicLayerPicture, canvas);

        return true;
    }

    private void DrawAnimationLayer(SKPicture? model, SkiaSharp.SKPicture? picture, SkiaSharp.SKCanvas canvas)
    {
        if (model is { } layerModel && !CanDrawLayerModel(layerModel, canvas))
        {
            return;
        }

        if (model is { } && ContainsNonScalingStroke(model))
        {
            SkiaModel.Draw(model, canvas);
            return;
        }

        if (picture is { })
        {
            if (SKPictureExtensions.CanDrawPicture(picture, canvas))
            {
                canvas.DrawPicture(picture);
            }
            return;
        }

        if (model is { })
        {
            SkiaModel.Draw(model, canvas);
        }
    }

    private bool TryRefreshAnimationLayerEntries(
        SvgSceneDocument sceneDocument,
        IReadOnlyList<string> animatedTargetKeys,
        bool markAllDirty,
        List<SkiaSharp.SKPicture> deferredDisposals,
        out RetainedAnimationLayerEntry[] layerEntries)
    {
        layerEntries = Array.Empty<RetainedAnimationLayerEntry>();

        if (animatedTargetKeys.Count == 0 ||
            !TryCollectAnimationLayerRootInfos(sceneDocument, animatedTargetKeys, out var rootInfos, out var cullRect))
        {
            return false;
        }

        var existingEntriesByKey = _animationLayerEntriesByKey ?? new Dictionary<string, RetainedAnimationLayerEntry>(StringComparer.Ordinal);
        var nextEntriesByKey = new Dictionary<string, RetainedAnimationLayerEntry>(rootInfos.Count, StringComparer.Ordinal);
        layerEntries = new RetainedAnimationLayerEntry[rootInfos.Count];

        var topologyChanged = _animationLayerEntries is null ||
                              _animationLayerEntries.Length != rootInfos.Count ||
                              !_animationLayerBounds.HasValue ||
                              !AreRectsEqual(_animationLayerBounds.Value, cullRect);

        for (var i = 0; i < rootInfos.Count; i++)
        {
            var rootInfo = rootInfos[i];
            if (!existingEntriesByKey.TryGetValue(rootInfo.CompilationRootKey, out var entry))
            {
                entry = new RetainedAnimationLayerEntry(rootInfo.CompilationRootKey, rootInfo.RootNode, rootInfo.Order);
                topologyChanged = true;
            }
            else
            {
                topologyChanged |= entry.Sync(rootInfo.RootNode, rootInfo.Order);
            }

            if (markAllDirty)
            {
                entry.MarkDirty();
            }

            layerEntries[i] = entry;
            nextEntriesByKey[rootInfo.CompilationRootKey] = entry;

            if (!topologyChanged &&
                _animationLayerEntries is { } existingEntries &&
                existingEntries.Length > i &&
                !string.Equals(existingEntries[i].CompilationRootKey, entry.CompilationRootKey, StringComparison.Ordinal))
            {
                topologyChanged = true;
            }
        }

        foreach (var existingEntry in existingEntriesByKey)
        {
            if (!nextEntriesByKey.ContainsKey(existingEntry.Key))
            {
                existingEntry.Value.Dispose(this, deferredDisposals);
                topologyChanged = true;
            }
        }

        SKPicture? newStaticLayerModel = null;
        SkiaSharp.SKPicture? newStaticLayerPicture = null;
        if (topologyChanged || _staticAnimationLayerModel is null || _staticAnimationLayerPicture is null)
        {
            using var documentFontScope = PushDocumentFonts(sceneDocument.SourceDocument, sceneDocument.AssetLoader);
            newStaticLayerModel = RecordStaticLayerModel(sceneDocument, rootInfos, cullRect, IgnoreAttributes);
            newStaticLayerPicture = SkiaModel.ToSKPicture(newStaticLayerModel);
            if (newStaticLayerPicture is null)
            {
                return false;
            }
        }

        lock (Sync)
        {
            WaitForDrawsLocked();

            _animationLayerTargetKeys = animatedTargetKeys is string[] keys ? (string[])keys.Clone() : new List<string>(animatedTargetKeys).ToArray();
            _animationLayerEntries = layerEntries;
            _animationLayerEntriesByKey = nextEntriesByKey;
            _animationLayerBounds = cullRect;

            if (newStaticLayerModel is not null && newStaticLayerPicture is not null)
            {
                ReplaceRegisteredPicture(
                    _staticAnimationLayerModel,
                    _staticAnimationLayerPicture,
                    newStaticLayerModel,
                    newStaticLayerPicture,
                    deferredDisposals);

                _staticAnimationLayerModel = newStaticLayerModel;
                _staticAnimationLayerPicture = newStaticLayerPicture;
            }
        }

        return true;
    }

    private bool TryMarkAnimationLayerEntriesDirty(
        SvgSceneDocument sceneDocument,
        IReadOnlyList<RetainedAnimationLayerEntry> layerEntries,
        string targetAddressKey,
        bool includeInheritedDescendants)
    {
        if (string.IsNullOrWhiteSpace(targetAddressKey))
        {
            return false;
        }

        var impactedCompilationRoots = new HashSet<string>(sceneDocument.GetCompilationRootsForMutation(targetAddressKey), StringComparer.Ordinal);
        if (includeInheritedDescendants)
        {
            for (var i = 0; i < layerEntries.Count; i++)
            {
                var rootAddressKey = layerEntries[i].RootNode.ElementAddressKey;
                if (IsSameOrDescendantAddress(rootAddressKey, targetAddressKey))
                {
                    impactedCompilationRoots.Add(layerEntries[i].CompilationRootKey);
                }
            }
        }

        if (impactedCompilationRoots.Count == 0)
        {
            return false;
        }

        var matched = false;
        for (var i = 0; i < layerEntries.Count; i++)
        {
            if (!impactedCompilationRoots.Contains(layerEntries[i].CompilationRootKey))
            {
                continue;
            }

            layerEntries[i].MarkDirty();
            matched = true;
        }

        return matched;
    }

    private void ReplaceRegisteredPicture(
        SKPicture? oldModel,
        SkiaSharp.SKPicture? oldPicture,
        SKPicture? newModel,
        SkiaSharp.SKPicture? newPicture,
        List<SkiaSharp.SKPicture> deferredDisposals)
    {
        DisposeRegisteredPicture(oldModel, oldPicture, deferredDisposals);

        if (newModel is { } model && newPicture is { })
        {
            SkiaModel.RegisterCachedPicture(model, newPicture);
        }
    }

    private void DisposeRegisteredPicture(
        SKPicture? model,
        SkiaSharp.SKPicture? picture,
        List<SkiaSharp.SKPicture>? deferredDisposals = null)
    {
        SkiaModel.UnregisterCachedPicture(model);

        if (picture is null)
        {
            return;
        }

        if (deferredDisposals is null)
        {
            picture.Dispose();
        }
        else
        {
            deferredDisposals.Add(picture);
        }
    }

    private static void DisposeDeferredPictures(List<SkiaSharp.SKPicture> deferredDisposals)
    {
        for (var i = 0; i < deferredDisposals.Count; i++)
        {
            deferredDisposals[i].Dispose();
        }

        deferredDisposals.Clear();
    }
}
