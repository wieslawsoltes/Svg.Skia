import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part40.cs — left-aligned drawing, fallback measurement, `PrepareText`

  `MeasureNaturalTextAdvanceHorizontalUncached` (SVG font, synthetic small caps, browser run,
  typeface spans, plain measurement; always through `EnsureWhitespaceAdvance`),
  `DrawTextStringAlignedLeft` (the measured advance when nothing was painted),
  `DrawTextRunsAlignedLeft` / `MeasureTextStringBoundsAlignedLeft` (layout dispatch, metrics
  box fallback), `TryMeasureFallbackTextBounds` (empty text fails) and `PrepareText`
  (transformation, white-space model, trimming, then runs of two or more spaces collapse to one).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAlignedLeft

/-- `MeasureNaturalTextAdvanceHorizontalUncached` source order. -/
inductive Src | svgFont | smallCaps | browser | spans | plain
  deriving DecidableEq, Repr

def source (svgFont caps browser spans : Bool) : Src :=
  if svgFont then .svgFont else if caps then .smallCaps else if browser then .browser else if spans then .spans else .plain

theorem source_plain : source false false false false = .plain ∧ source true true true true = .svgFont := ⟨rfl, rfl⟩

/-- `DrawTextStringAlignedLeft`: unpainted strings use the measured advance. -/
def stringAdvance (painted : Bool) (drawn measured : Rat) : Rat := if painted then drawn else measured

theorem aligned_left_unpainted (d m : Rat) : stringAdvance false d m = m ∧ stringAdvance true d m = d := ⟨rfl, rfl⟩

/-- `DrawTextRunsAlignedLeft` dispatch. -/
inductive Run | vertical | mixed | scaled | positioned | other
  deriving DecidableEq, Repr

def runsPath (vertical mixed scaled positioned : Bool) : Run :=
  if vertical then .vertical else if mixed then .mixed else if scaled then .scaled else if positioned then .positioned else .other

theorem runs_path_vertical_first (m s p : Bool) : runsPath true m s p = .vertical := rfl

/-- `MeasureTextStringBoundsAlignedLeft`: the final metrics box starts at the anchor. -/
def metricsBox (x y adv asc desc : Rat) : Rat × Rat × Rat × Rat := (x, y + asc, x + adv, y + desc)

theorem metrics_box_starts_at_anchor (x y a s d : Rat) : (metricsBox x y a s d).1 = x := rfl

/-- `TryMeasureFallbackTextBounds`: empty text fails; a non-empty full-run measurement wins. -/
def fallbackBounds (empty : Bool) (fullRun : Option Nat) (perSpan : Nat) : Option Nat :=
  if empty then none else some (fullRun.getD perSpan)

theorem fallback_bounds_empty (f : Option Nat) (p : Nat) : fallbackBounds true f p = none := rfl

/-- `PrepareText` final step: runs of two or more spaces become one. -/
def collapse : List Char → List Char
  | ' ' :: ' ' :: rest => collapse (' ' :: rest)
  | c :: rest => c :: collapse rest
  | [] => []

def noDoubleSpace : List Char → Prop
  | ' ' :: ' ' :: _ => False
  | _ :: rest => noDoubleSpace rest
  | [] => True

theorem collapse_cons (c : Char) (rest : List Char) (h : ∀ r, c = ' ' → rest = ' ' :: r → False) :
    collapse (c :: rest) = c :: collapse rest := by
  by_cases hc : c = ' '
  · subst hc
    cases rest with
    | nil => rfl
    | cons d ds =>
      have hd : d ≠ ' ' := fun e => h ds rfl (by rw [e])
      simp [collapse, hd]
  · simp [collapse]

theorem collapse_head_eq (l : List Char) : (collapse l).head? = l.head? := by
  induction l using collapse.induct with
  | case1 rest ih => simpa [collapse] using ih
  | case2 c rest hne _ => rw [collapse_cons c rest hne]; rfl
  | case3 => simp [collapse]

theorem no_double_cons (c : Char) (t : List Char) (h : noDoubleSpace t) (hc : c = ' ' → t.head? ≠ some ' ') :
    noDoubleSpace (c :: t) := by
  unfold noDoubleSpace
  split
  · rename_i r e; injection e with e1 e2; subst e1; subst e2; exact absurd rfl (hc rfl)
  · rename_i x rest _ heq; injection heq with _ e2; subst e2; exact h
  · simp at *

theorem collapse_no_double (l : List Char) : noDoubleSpace (collapse l) := by
  induction l using collapse.induct with
  | case1 rest ih => simpa [collapse] using ih
  | case2 c rest hne ih =>
    rw [collapse_cons c rest hne]
    apply no_double_cons _ _ ih
    intro hc
    rw [collapse_head_eq]
    intro hr
    cases rest with
    | nil => simp at hr
    | cons d ds => simp at hr; exact hne ds hc (by rw [hr])
  | case3 => simp [collapse, noDoubleSpace]

theorem collapse_vector : collapse "a   b  c".toList = "a b c".toList := by decide

/-- `PrepareText`: `null` stays `null`. -/
def prepare (value : Option (List Char)) (f : List Char → List Char) : Option (List Char) := value.map f

theorem prepare_null (f : List Char → List Char) : prepare none f = none := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part40.cs"
  [ ⟨``source_plain, .impl, s, f, "L21-L63", [], "Natural advances try SVG fonts, small caps, browser runs and spans first."⟩,
    ⟨``aligned_left_unpainted, .impl, s, f, "L139-L200", ["text.TextLayoutIntroduction"], "Unpainted left-aligned strings use the measured advance."⟩,
    ⟨``runs_path_vertical_first, .impl, s, f, "L202-L332", ["property.writing-mode"], "Vertical runs take the vertical layout first."⟩,
    ⟨``metrics_box_starts_at_anchor, .impl, s, f, "L334-L383", [], "Left-aligned bounds start at the anchor."⟩,
    ⟨``fallback_bounds_empty, .impl, s, f, "L385-L495", [], "Empty text has no fallback bounds."⟩,
    ⟨``collapse_no_double, .impl, s, f, "L538-L583", ["text.WhiteSpace"], "PrepareText never leaves two consecutive spaces when collapsing."⟩,
    ⟨``collapse_vector, .impl, s, f, "L538-L583", ["text.WhiteSpace"], "Runs of spaces collapse to one."⟩,
    ⟨``prepare_null, .impl, s, f, "L538-L583", [], "PrepareText keeps null."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerAlignedLeft
