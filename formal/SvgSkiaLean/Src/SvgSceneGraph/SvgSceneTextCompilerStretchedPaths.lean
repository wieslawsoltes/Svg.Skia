import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part30.cs — stretched (`method="stretch"`) text-path outlines

  `TryCreateStretchedTextPathRunPaths` (runs placed along the path by `dx` and their advance),
  `TryCreateStretchedTextPathRunPath` (guards and the `lengthAdjust` dispatch),
  `TryCreateShapedStretchedTextPathRunOutline` (path resolver, shaping, glyph path),
  `TryCreateScaledStretchedTextPathRunPath` (outline moved to x = 0 and scaled by
  `textLength / natural`, so the natural extent maps onto `textLength`) and
  `TryCreateClusterAdjustedStretchedTextPathRunPath` (each scaled cluster is translated so its
  natural start lands on its adjusted offset). Outline warping is opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerStretchedPaths

/-- `TryCreateStretchedTextPathRunPaths` guard and run offsets. -/
def runsOk (runs samples : Nat) (pathLength : Rat) : Bool := runs ≠ 0 && 2 ≤ samples && decide (0 < pathLength)

theorem runs_ok_needs_length (r s : Nat) : runsOk r s 0 = false := by simp [runsOk]

def offsets : Rat → List (Rat × Rat) → List Rat
  | _, [] => []
  | o, (dx, adv) :: rs => (o + dx) :: offsets (o + dx + adv) rs

theorem offsets_vector : offsets 0 [(2, 10), (0, 5)] = [2, 12] := by decide +kernel

/-- `TryCreateStretchedTextPathRunPath` dispatch. -/
inductive Mode | spacingClusters | scaled | spaced | plain | none
  deriving DecidableEq, Repr

def mode (empty : Bool) (total : Rat) (activeLength spacingAdjust spacingAndGlyphs effectiveSpacing : Bool) : Mode :=
  if empty || total ≤ 0 then .none
  else if activeLength then (if spacingAdjust then .spacingClusters else if spacingAndGlyphs then .scaled else .plain)
  else if effectiveSpacing then .spaced else .plain

theorem mode_empty (t : Rat) (a b c d : Bool) : mode true t a b c d = .none := rfl

theorem mode_scaled (t : Rat) (h : 0 < t) (d : Bool) : mode false t true false true d = .scaled := by
  have : ¬ t ≤ 0 := by grind
  simp [mode, this]

/-- `TryCreateShapedStretchedTextPathRunOutline`. -/
def shapedOutline (resolver shaped path : Bool) : Bool := resolver && shaped && path

theorem shaped_outline_resolver (s p : Bool) : shapedOutline false s p = false := rfl

/-- `TryCreateScaledStretchedTextPathRunPath`: x ↦ (x − left) · L / natural. -/
def scaleX (left natural L x : Rat) : Rat := (x - left) * (L / natural)

theorem scaled_extent (left n L : Rat) (h : n ≠ 0) : scaleX left n L left = 0 ∧ scaleX left n L (left + n) = L := by
  simp only [scaleX]; constructor <;> grind

def scaledOk (empty : Bool) (natural L : Rat) (glyph : Bool) : Bool := !empty && decide (0 < natural) && decide (0 < L) && glyph

theorem scaled_ok_zero (e g : Bool) (L : Rat) : scaledOk e 0 L g = false := by simp [scaledOk]

/-- `TryCreateClusterAdjustedStretchedTextPathRunPath`: a scaled cluster is translated by
    `adjusted − natural·scale`, so its start lands on the adjusted offset. -/
def placeCluster (naturalOffset adjusted k x : Rat) : Rat := x * k + (adjusted - naturalOffset * k)

theorem cluster_start_lands (n a k : Rat) : placeCluster n a k n = a := by simp [placeCluster]; grind

theorem cluster_unscaled_shift (n a x : Rat) : placeCluster n a 1 x = x + (a - n) := by simp [placeCluster] <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part30.cs"
  let st := ["attribute.method", "text.TextpathLayoutRules"]
  [ ⟨``offsets_vector, .impl, s, f, "L76-L122", st, "Stretched runs advance by dx and their advance."⟩,
    ⟨``mode_scaled, .impl, s, f, "L124-L302", st ++ ["attribute.lengthAdjust"], "spacingAndGlyphs stretches by scaling."⟩,
    ⟨``shaped_outline_resolver, .impl, s, f, "L304-L316", st, "Shaped outlines need a glyph-run path resolver."⟩,
    ⟨``scaled_extent, .impl, s, f, "L335-L363", st ++ ["attribute.textLength"], "Scaled stretched outlines span exactly textLength."⟩,
    ⟨``cluster_start_lands, .impl, s, f, "L365-L475", st, "Adjusted clusters start at their adjusted offset."⟩,
    ⟨``runs_ok_needs_length, .impl, s, f, "L76-L122", st, "A zero-length path stretches no runs."⟩,
    ⟨``mode_empty, .impl, s, f, "L124-L302", st, "Empty text produces no stretched path."⟩,
    ⟨``scaled_ok_zero, .impl, s, f, "L335-L363", st, "Zero natural advance cannot be scaled."⟩,
    ⟨``cluster_unscaled_shift, .impl, s, f, "L365-L475", st, "Unscaled clusters are translated rigidly."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerStretchedPaths
