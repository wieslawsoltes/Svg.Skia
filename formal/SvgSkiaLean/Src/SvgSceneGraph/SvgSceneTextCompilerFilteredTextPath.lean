import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part29.cs — filtered text-path runs

  A text-path run whose style source has a `filter` is recorded into a picture and filtered:
  `TryDrawFilteredStretchedTextPathRun` / `TryDrawFilteredPositionedTextPathRun` (not handled when
  filters are ignored or there is no filtered source; empty bounds are handled by drawing nothing;
  a resolved simple filter with no paint draws nothing), `TryCreateSimpleTextPathRunFilterPaint`
  (the first filter in the `href` chain that specifies an attribute or children provides it),
  `RecordPositionedTextPathRunPicture` / `RecordStretchedTextPathRunPicture` (no picture for empty
  bounds; the recorded run ignores filters, so filtering is not re-entered) and
  `CreateAdHocSceneDocument` (a non-renderable identity root).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFilteredTextPath

/-- Outcome of the filtered draw. -/
inductive Out | notHandled | nothing | drawn
  deriving DecidableEq, Repr

def filteredDraw (ignoreFilter hasSource emptyBounds : Bool) (simple : Option (Option Nat)) : Out :=
  if ignoreFilter || !hasSource then .notHandled
  else if emptyBounds then .nothing
  else match simple with
    | some none => .nothing
    | _ => .drawn

theorem filtered_ignored (h e : Bool) (s : Option (Option Nat)) : filteredDraw true h e s = .notHandled := rfl

theorem filtered_empty_bounds (s : Option (Option Nat)) : filteredDraw false true true s = .nothing := rfl

theorem filtered_null_paint : filteredDraw false true false (some none) = .nothing := rfl

/-- `TryCreateSimpleTextPathRunFilterPaint`: the first filter in the chain defining a value. -/
def firstDefined {V : Type} (chain : List (Option V)) : Option V := chain.findSome? id

theorem first_defined_skips (v : Nat) (rest : List (Option Nat)) : firstDefined (none :: some v :: rest) = some v := by
  simp [firstDefined]

theorem first_defined_own (v : Nat) (rest : List (Option Nat)) : firstDefined (some v :: rest) = some v := by
  simp [firstDefined]

/-- The recorded run is drawn with `Filter` added to the ignored attributes. -/
def recordFlags (ignore : Nat) (filterFlag : Nat) : Nat := ignore ||| filterFlag

theorem record_flags_filter (i : Nat) : recordFlags i 4 &&& 4 = 4 := by
  simp only [recordFlags]; apply Nat.eq_of_testBit_eq; intro j; simp [Nat.testBit_or, Nat.testBit_and]; grind

/-- `RecordPositionedTextPathRunPicture` / `RecordStretchedTextPathRunPicture`. -/
def record (emptyBounds : Bool) (draw : Nat) : Option Nat := if emptyBounds then none else some draw

theorem record_positioned_empty (d : Nat) : record true d = none := rfl

theorem record_stretched_bounds (d : Nat) : record false d = some d := rfl

/-- `CreateAdHocSceneDocument`: root flags. -/
structure Root where
  renderable : Bool
  visible : Bool
  identity : Bool

def adHocRoot : Root := ⟨false, true, true⟩

theorem ad_hoc_root : adHocRoot.renderable = false ∧ adHocRoot.identity = true := ⟨rfl, rfl⟩

/-- The filtered positioned path reuses the same decision as the stretched one. -/
theorem filtered_positioned_no_source (e : Bool) (s : Option (Option Nat)) : filteredDraw false false e s = .notHandled := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part29.cs"
  let fl := ["property.filter"]
  [ ⟨``filtered_empty_bounds, .impl, s, f, "L21-L115", fl, "Filtered stretched runs with empty bounds draw nothing."⟩,
    ⟨``filtered_positioned_no_source, .impl, s, f, "L117-L212", fl, "Runs without a filtered source are drawn normally."⟩,
    ⟨``first_defined_skips, .impl, s, f, "L214-L328", fl ++ ["attribute.xlink:href"], "Filter attributes come from the first filter in the href chain defining them."⟩,
    ⟨``record_positioned_empty, .impl, s, f, "L355-L377", fl, "Empty run bounds record no picture."⟩,
    ⟨``record_stretched_bounds, .impl, s, f, "L390-L411", fl, "Stretched runs are recorded within their bounds."⟩,
    ⟨``ad_hoc_root, .impl, s, f, "L413-L436", [], "The ad-hoc scene root is a non-renderable identity node."⟩,
    ⟨``filtered_ignored, .impl, s, f, "L21-L115", fl, "Ignored filters leave the run to the normal path."⟩,
    ⟨``filtered_null_paint, .impl, s, f, "L117-L212", fl, "A simple filter without a paint draws nothing."⟩,
    ⟨``first_defined_own, .impl, s, f, "L214-L328", fl, "The referencing filter's own values win."⟩,
    ⟨``record_flags_filter, .impl, s, f, "L355-L377", fl, "Recorded runs ignore filters."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerFilteredTextPath
