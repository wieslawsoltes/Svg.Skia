import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.Model.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgModelPart01Depth

/-- `RebuildFromModel` commit step: `(returned, stored, disposedRebuild)`. If the model was
    replaced while rebuilding, the stale rebuild is discarded and the stored picture kept. -/
def commitRebuild {M P : Type} [DecidableEq M] (captured current : M) (stored rebuilt : Option P) :
    Option P × Option P × Bool :=
  if current = captured then (rebuilt, rebuilt, false) else (stored, stored, true)

theorem commit_rebuild_spec {M P : Type} [DecidableEq M] (c n : M) (st rb : Option P) :
    (n = c → commitRebuild c n st rb = (rb, rb, false)) ∧
    (n ≠ c → commitRebuild c n st rb = (st, st, true)) := by
  constructor <;> intro h <;> simp [commitRebuild, h]

/-- The returned picture is always the one stored afterwards. -/
theorem commit_rebuild_returns_stored {M P : Type} [DecidableEq M] (c n : M) (st rb : Option P) :
    (commitRebuild c n st rb).1 = (commitRebuild c n st rb).2.1 := by
  unfold commitRebuild; split <;> rfl

structure Origin (S : Type) where
  path : Option String
  stream : Option S
  isSvg : Bool

/-- `LoadSvgInternal` origin bookkeeping: the cached copy is kept only when caching. -/
def loadStreamOrigin {S : Type} (cache : Bool) (copy : S) : Origin S :=
  ⟨none, if cache then some copy else none, true⟩

theorem load_stream_origin_spec {S : Type} (cache : Bool) (copy : S) :
    (loadStreamOrigin cache copy).path = none ∧ (loadStreamOrigin cache copy).isSvg = true ∧
    ((loadStreamOrigin cache copy).stream.isSome ↔ cache = true) := by
  cases cache <;> simp [loadStreamOrigin]

/-- `LoadSvgPath`: a null path loads nothing and leaves the origin untouched. -/
def loadPath {S : Type} (path : Option String) (_origin : Origin S) : Option (Origin S) :=
  path.map fun p => ⟨some p, none, true⟩

theorem load_path_spec {S : Type} (path : Option String) (o : Origin S) :
    (loadPath path o = none ↔ path = none) ∧ ∀ p, loadPath (some p) o = some ⟨some p, none, true⟩ := by
  cases path <;> simp [loadPath]

/-- `CreateSystemColorProviderScope`: a scope exactly when a provider is configured. -/
theorem system_color_scope_spec {P D : Type} (provider : Option P) (push : P → D) :
    (provider.map push).isSome = provider.isSome := by
  cases provider <;> rfl

/-- `NotifyPointerEvent` / `NotifyAccessKey`: `(result, refreshed)`. -/
def notify (recorded : Bool) : Bool × Bool := (recorded, recorded)

theorem notify_pointer_spec (r : Bool) : (notify r).2 = (notify r).1 ∧ (notify r).1 = r := by
  simp [notify]

theorem notify_access_key_spec (r : Bool) : (notify r).2 = true ↔ r = true := by
  simp [notify]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.Model.Part01"
  let f := "src/Svg.Skia/SKSvg.Model.Part01.cs"
  [ ⟨``commit_rebuild_spec, .impl, s, f, "L30-L63", [], "A rebuild for a replaced model is discarded; otherwise it becomes the stored picture."⟩,
    ⟨``commit_rebuild_returns_stored, .impl, s, f, "L30-L63", [], "RebuildFromModel returns exactly the picture it leaves stored."⟩,
    ⟨``load_stream_origin_spec, .impl, s, f, "L248-L282", [], "Stream loads clear the path, mark SVG and cache the stream only when enabled."⟩,
    ⟨``load_path_spec, .impl, s, f, "L284-L300", [], "A null path loads nothing; otherwise the path becomes the origin."⟩,
    ⟨``system_color_scope_spec, .impl, s, f, "L315-L320", [], "A system-colour scope is pushed exactly when a provider is set."⟩,
    ⟨``notify_pointer_spec, .impl, s, f, "L543-L552", [], "Pointer notifications refresh the frame exactly when an animation recorded them."⟩,
    ⟨``notify_access_key_spec, .impl, s, f, "L554-L563", [], "Access keys refresh the frame exactly when an animation recorded them."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgModelPart01Depth
