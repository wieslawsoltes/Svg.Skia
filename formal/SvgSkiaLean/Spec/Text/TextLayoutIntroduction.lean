import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolver

/-!
  # SVG 1.1 §10.7.1 Text layout introduction: approximations and ligature formation

  * a glyph without an advance for the current orientation uses an approximation (here: its
    advance for the other orientation, else 1em); without an origin, the left edge on the
    horizontal baseline (horizontal) or the top edge on the vertical baseline (vertical);
  * without font baseline tables the user agent synthesises a table from common metrics
    (Svg.Skia: `SvgTextBaselineResolver.offset`): it is total, anchored at the alphabetic
    baseline and stays inside the em box;
  * ligatures are never formed across different text nodes (markup), different text chunks,
    or when `kerning`/`letter-spacing` are non-default: a cluster former that only merges
    allowed neighbours never yields such a cluster.
-/

namespace SvgSkiaLean.Spec.Text.TextLayoutIntroduction
open SvgSkiaLean.Src.SvgSceneGraph.SvgTextBaselineResolver

inductive Orientation | horizontal | vertical
  deriving DecidableEq, Repr

/-- Advance used for a glyph: the explicit one, else the other orientation's, else 1em. -/
def glyphAdvance (explicitAdv otherAdv : Option Rat) (em : Rat) : Rat :=
  explicitAdv.getD (otherAdv.getD em)

/-- Glyph bounding box `(left, top, right, bottom)` and the baseline positions. -/
structure GlyphBox where
  left : Rat
  top : Rat
  right : Rat
  bottom : Rat

/-- Default glyph origin when the font gives none. -/
def defaultOrigin (o : Orientation) (b : GlyphBox) (hBaselineY vBaselineX : Rat) : Rat × Rat :=
  match o with
  | .horizontal => (b.left, hBaselineY)
  | .vertical => (vBaselineX, b.top)

theorem advance_and_origin_approximations (e o em : Rat) (b : GlyphBox) (y x : Rat) :
    glyphAdvance (some e) (some o) em = e ∧ glyphAdvance none (some o) em = o ∧
    glyphAdvance none none em = em ∧
    defaultOrigin .horizontal b y x = (b.left, y) ∧ defaultOrigin .vertical b y x = (x, b.top) := by
  simp [glyphAdvance, defaultOrigin]

/-- A synthesised baseline table gives every baseline an offset, anchored at the alphabetic
    baseline (offset 0) and inside the em box for well-formed metrics. -/
theorem synthesized_baseline_table (m : Metrics) (h1 : m.top ≤ m.ascent) (h2 : m.ascent ≤ 0)
    (h3 : 0 ≤ m.descent) (h4 : m.descent ≤ m.bottom) (b : Baseline) :
    offset m .alphabetic = 0 ∧ m.top ≤ offset m b ∧ offset m b ≤ m.bottom :=
  ⟨rfl, baseline_within_em_box m h1 h2 h3 h4 b⟩

/-- One character with the text node and text chunk it belongs to. -/
structure Ch where
  code : Nat
  node : Nat
  chunk : Nat
  deriving DecidableEq, Repr

/-- Ligature formation between two neighbours is allowed only inside one text node and one
    chunk, and only with default `kerning` and `letter-spacing`. -/
def ligatureAllowed (defaultSpacing : Bool) (a b : Ch) : Bool :=
  defaultSpacing && a.node == b.node && a.chunk == b.chunk

/-- Greedy cluster former: `lig a b` says the font has a ligature for the pair. -/
def clusters (lig : Nat → Nat → Bool) (sp : Bool) : List Ch → List (List Ch)
  | [] => []
  | [a] => [[a]]
  | a :: b :: rest =>
    if lig a.code b.code && ligatureAllowed sp a b then [a, b] :: clusters lig sp rest
    else [a] :: clusters lig sp (b :: rest)
termination_by l => l.length

/-- A cluster is admissible when all its characters share node and chunk. -/
def sameNodeChunk : List Ch → Bool
  | [] => true
  | a :: rest => rest.all (fun c => c.node == a.node && c.chunk == a.chunk)

theorem clusters_respect_markup (lig : Nat → Nat → Bool) (sp : Bool) (cs : List Ch) :
    ∀ g ∈ clusters lig sp cs, sameNodeChunk g = true ∧ (sp = false → g.length = 1) := by
  intro g hg
  induction cs using clusters.induct lig sp with
  | case1 => simp [clusters] at hg
  | case2 a => simp [clusters] at hg; subst hg; simp [sameNodeChunk]
  | case3 a b rest h ih =>
    simp only [clusters, h, ite_true, List.mem_cons] at hg
    simp only [Bool.and_eq_true, ligatureAllowed, beq_iff_eq] at h
    rcases hg with rfl | hg
    · refine ⟨?_, fun hs => ?_⟩
      · simp [sameNodeChunk, h.2.1.2, h.2.2]
      · simp [hs] at h
    · exact ih hg
  | case4 a b rest h ih =>
    simp only [clusters] at hg; rw [ite_eq_right_of_eq_false _ _ (eq_false h)] at hg
    rcases List.mem_cons.mp hg with rfl | hg
    · simp [sameNodeChunk]
    · exact ih hg

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Text"
  let a := "spec:text.html#TextLayoutIntroduction"
  [ ⟨``advance_and_origin_approximations, .spec, s, a, "-",
      ["text.TextLayoutIntroduction#2", "text.TextLayoutIntroduction#3"],
      "Missing advances/origins are approximated (other orientation or 1em; edge on baseline)."⟩,
    ⟨``synthesized_baseline_table, .spec, s, a, "-", ["text.TextLayoutIntroduction#4"],
      "Without baseline tables a total table is synthesised from font metrics (Svg.Skia model)."⟩,
    ⟨``clusters_respect_markup, .spec, s, a, "-",
      ["text.TextLayoutIntroduction#5", "text.TextLayoutIntroduction#6",
       "text.TextLayoutIntroduction#7"],
      "Ligatures never span text nodes or chunks, and none form with non-default spacing."⟩ ]

end SvgSkiaLean.Spec.Text.TextLayoutIntroduction
