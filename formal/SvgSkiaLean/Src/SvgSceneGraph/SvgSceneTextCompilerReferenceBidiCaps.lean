import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs — `tref` content, bidi helpers, small caps, baselines

  `TryResolveTextReferenceContent` / `IsSameDocumentTextReference` (SVG 1.1 §10.6: `tref` takes the
  character data of a same-document element), `TryGetVisualBidiText` (keyword mapping),
  `CanUseInlineSizeBidiOrdering`, `ReorderRunsForRightToLeftBase` (direction runs in reverse
  order), `ResolveBidiDirections` (neutral resolution from neighbouring strong directions),
  `IsRightToLeftCodepoint` / `IsLeftToRightCodepoint`, `GetInheritedTextAttribute`,
  `GetCodepointStableUpperInvariant`, `ApplyTransformation`, synthetic small caps
  (`RequiresSyntheticSmallCaps`, `ResolveFallbackCodepoint` at 0.75 scale,
  `DrawSyntheticSmallCapsRuns`, `MeasureSyntheticSmallCapsAdvance`,
  `MeasureSyntheticSmallCapsBounds`), `HasNonBaselineShift`, `GetDominantBaselineOffset` and
  `ResolveBaselineIdentifier`. Case mapping, strong directions and metrics are inputs.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerReferenceBidiCaps

/-- `IsSameDocumentTextReference` on `(absolute, original string)`: `#fragment` with an empty
    document part. -/
def sameDocument (absolute : Bool) (raw : List Char) : Bool :=
  !absolute && !(raw.all Char.isWhitespace) &&
  match raw.idxOf? '#' with
  | some i => (raw.take i).all Char.isWhitespace
  | none => false

theorem same_document_vectors : sameDocument false "#t".toList = true ∧ sameDocument false "a.svg#t".toList = false ∧
    sameDocument true "#t".toList = false ∧ sameDocument false "t".toList = false := by decide

/-- `TryResolveTextReferenceContent`: same-document, resolved, known element, non-empty content. -/
def refContent (same resolved known : Bool) (content : Option String) : Option String :=
  if !same || !resolved || !known then none else content.filter (!·.isEmpty)

theorem ref_content_nonempty (a b c : Bool) (x : Option String) (s : String) (h : refContent a b c x = some s) : s ≠ "" := by
  unfold refContent at h; split at h
  · simp at h
  · cases x <;> simp_all [Option.filter]; grind

/-- `TryGetVisualBidiText` keyword mapping. -/
inductive Mode | normal | embed | isolate | bidiOverride | isolateOverride | plaintext
  deriving DecidableEq, Repr

def mode (v : Option String) : Mode :=
  match v with
  | some "embed" => .embed | some "isolate" => .isolate | some "bidi-override" => .bidiOverride
  | some "isolate-override" => .isolateOverride | some "plaintext" => .plaintext | _ => .normal

theorem mode_vectors : mode (some "bidi-override") = .bidiOverride ∧ mode (some "bogus") = .normal ∧ mode none = .normal := by
  decide

/-- `CanUseInlineSizeBidiOrdering`. -/
def canBidi (empty needs vertical : Bool) : Bool := !empty && needs && !vertical

theorem can_bidi_vertical (e n : Bool) : canBidi e n true = false := by simp [canBidi]

/-- `ResolveBidiDirections` for one neutral between `prev` and `next` strong directions (0 = none). -/
def resolveNeutral (base prev next : Int) : Int :=
  if next = 0 ∧ prev ≠ 0 then base
  else if prev ≠ 0 ∧ prev = next then prev
  else if base = -1 ∧ (prev = -1 ∨ next = -1) then -1
  else if prev ≠ 0 then prev else if next ≠ 0 then next else base

/-- A neutral between two runs of the same direction takes that direction; a neutral with no
    strong neighbours takes the base direction. -/
theorem resolve_neutral_rules (b d : Int) (hd : d ≠ 0) :
    resolveNeutral b d d = d ∧ resolveNeutral b 0 0 = b := by
  constructor
  · simp [resolveNeutral, hd]
  · simp [resolveNeutral]

/-- `ReorderRunsForRightToLeftBase`: maximal runs of equal direction, emitted in reverse order. -/
def runsOf : List (Int × String) → List (Int × List String)
  | [] => []
  | (d, c) :: rest => match runsOf rest with
    | (d', cs) :: rs => if d = d' then (d, c :: cs) :: rs else (d, [c]) :: (d', cs) :: rs
    | [] => [(d, [c])]

theorem runs_of_text (xs : List (Int × String)) : (runsOf xs).flatMap Prod.snd = xs.map Prod.snd := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
    obtain ⟨d, c⟩ := x
    simp only [runsOf]
    split
    · rename_i d' cs rs heq
      rw [heq] at ih
      split <;> simp_all
    · rename_i heq; rw [heq] at ih; simp_all

def reorder (xs : List (Int × String)) : List String := ((runsOf xs).reverse).flatMap Prod.snd

/-- Reordering only permutes whole runs: the code points are kept. -/
theorem reorder_length (xs : List (Int × String)) : (reorder xs).length = xs.length := by
  have := congrArg List.length (runs_of_text xs)
  simp only [reorder, List.length_flatMap, List.map_reverse, List.sum_reverse] at *
  simpa using this

/-- `IsRightToLeftCodepoint`. -/
def rtlScalar (s : Nat) : Bool :=
  (0x0590 ≤ s && s ≤ 0x08FF) || (0xFB1D ≤ s && s ≤ 0xFDFF) || (0xFE70 ≤ s && s ≤ 0xFEFF) ||
  (0x10800 ≤ s && s ≤ 0x10FFF) || (0x1E800 ≤ s && s ≤ 0x1EEFF)

theorem rtl_hebrew_arabic : rtlScalar 0x05D0 = true ∧ rtlScalar 0x0627 = true ∧ rtlScalar 0x41 = false := by decide

/-- `IsLeftToRightCodepoint`: ASCII letters and digits, else `IsLetterOrDigit`. -/
def ltrScalar (letterOrDigit : Nat → Bool) (s : Nat) : Bool :=
  (65 ≤ s && s ≤ 90) || (97 ≤ s && s ≤ 122) || (48 ≤ s && s ≤ 57) || letterOrDigit s

theorem ltr_ascii (f : Nat → Bool) : ltrScalar f 65 = true ∧ ltrScalar f 50 = true := by simp [ltrScalar]

/-- `GetInheritedTextAttribute`: nearest non-blank cascaded value, else attribute, per element. -/
def inherited (chain : List (Option String × Option String)) : Option String :=
  let ok := fun (v : Option String) => v.filter (fun s => !s.toList.all Char.isWhitespace)
  (chain.findSome? fun (css, attr) => (ok css).or (ok attr))

theorem inherited_css_first : inherited [(some "rtl", some "ltr")] = some "rtl" ∧
    inherited [(none, some " "), (none, some "rtl")] = some "rtl" := by decide

/-- `GetCodepointStableUpperInvariant`: keep the code point if upper-casing changes its length. -/
def stableUpper (upper : List Nat) (cp : List Nat) : List Nat := if upper.length = cp.length then upper else cp

theorem stable_upper_length (u c : List Nat) : (stableUpper u c).length = c.length := by
  unfold stableUpper; split <;> simp_all

/-- `ApplyTransformation`. -/
inductive Tt | capitalize | uppercase | lowercase | none
  deriving DecidableEq, Repr

def transform (t : Tt) (cap up low : String → String) (v : Option String) : Option String :=
  v.map fun s => match t with | .capitalize => cap s | .uppercase => up s | .lowercase => low s | .none => s

theorem transform_null (t : Tt) (c u l : String → String) : transform t c u l none = none := rfl

/-- `RequiresSyntheticSmallCaps`: `small-caps` and some code point changes when upper-cased. -/
def needsSmallCaps (smallCaps : Bool) (changes : List Bool) : Bool := smallCaps && changes.any id

theorem small_caps_upper_text (cs : List Bool) (h : ∀ c ∈ cs, c = false) : needsSmallCaps true cs = false := by
  simp [needsSmallCaps]; intro hc; exact absurd (h true hc) (by decide)

/-- `ResolveFallbackCodepoint`: lower-case code points become upper-case at 0.75 size. -/
def fallbackSize (smallCaps changes : Bool) (size : Rat) : Rat := if smallCaps && changes then size * (3/4) else size

theorem fallback_size_reduced (s : Rat) (h : 0 < s) : fallbackSize true true s < s ∧ fallbackSize false true s = s := by
  simp [fallbackSize]; grind

/-- `MeasureSyntheticSmallCapsAdvance` and the cursor of `DrawSyntheticSmallCapsRuns` /
    `MeasureSyntheticSmallCapsBounds`. -/
def capsAdvance (as : List Rat) : Rat := as.foldl (· + ·) 0

def capsCursor (start : Rat) (as : List Rat) : Rat := as.foldl (· + ·) start

theorem caps_cursor_total (start : Rat) (as : List Rat) : capsCursor start as = start + capsAdvance as := by
  unfold capsCursor capsAdvance
  induction as generalizing start with
  | nil => simp; grind
  | cons a as ih => simp only [List.foldl_cons]; rw [ih, ih (0 + a)]; grind

/-- The drawn run starts at the aligned position, so the cursor ends at `start + total`. -/
def capsStart (anchor total : Rat) (align : Nat) : Rat :=
  if align = 1 then anchor - total * (1/2) else if align = 2 then anchor - total else anchor

theorem caps_draw_end_anchor (a : Rat) (as : List Rat) : capsCursor (capsStart a (capsAdvance as) 2) as = a := by
  rw [caps_cursor_total]; simp [capsStart]; grind

theorem caps_bounds_start (a t : Rat) : capsStart a t 0 = a := rfl

/-- `HasNonBaselineShift`. -/
def nonBaselineShift (v : Option String) : Bool :=
  match v with | some s => !(s.toList.all Char.isWhitespace) && s != "baseline" | none => false

theorem non_baseline_shift_vectors : nonBaselineShift (some "baseline") = false ∧ nonBaselineShift (some "super") = true ∧
    nonBaselineShift none = false := by decide

/-- `GetDominantBaselineOffset`: alphabetic is 0; else the SVG font offset or the native one. -/
inductive Baseline | auto | inherit | alphabetic | middle | central | hanging
  deriving DecidableEq, Repr

def dominantOffset (b default : Baseline) (svgFont : Option Rat) (native : Rat) : Rat :=
  let r := if b = .auto ∨ b = .inherit then default else b
  if r = .alphabetic then 0 else svgFont.getD (-native)

theorem dominant_offset_alphabetic (f : Option Rat) (n : Rat) : dominantOffset .auto .alphabetic f n = 0 := rfl

/-- `ResolveBaselineIdentifier`: `alignment-baseline` wins; `inherit`, `no-change`, `reset-size`
    defer to the parent; `use-script` uses the script. -/
def baselineId (alignment : Option Baseline) (own : Option Baseline) (inheritedB : Baseline) : Baseline :=
  match alignment with
  | some a => a
  | none => own.getD inheritedB

theorem baseline_id_alignment (a : Baseline) (o : Option Baseline) (i : Baseline) :
    baselineId (some a) o i = a ∧ baselineId none none i = i := ⟨rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part44.cs"
  let bidi := ["property.direction", "property.unicode-bidi"]
  [ ⟨``ref_content_nonempty, .impl, s, f, "L21-L45", ["element.tref"], "tref content is non-empty character data."⟩,
    ⟨``same_document_vectors, .impl, s, f, "L47-L67", ["element.tref", "attribute.xlink:href"], "tref only resolves same-document fragment references."⟩,
    ⟨``mode_vectors, .impl, s, f, "L132-L147", bidi, "unicode-bidi keywords map to bidi modes, default normal."⟩,
    ⟨``can_bidi_vertical, .impl, s, f, "L159-L169", bidi, "Vertical text does not use inline-size bidi ordering."⟩,
    ⟨``reorder_length, .impl, s, f, "L193-L225", bidi, "RTL run reordering keeps every code point."⟩,
    ⟨``resolve_neutral_rules, .impl, s, f, "L227-L276", bidi ++ ["text.RelationshipWithBiDirectionality"], "Neutrals take the surrounding or base direction."⟩,
    ⟨``rtl_hebrew_arabic, .impl, s, f, "L283-L294", bidi, "Hebrew and Arabic code points are right-to-left."⟩,
    ⟨``ltr_ascii, .impl, s, f, "L296-L305", bidi, "ASCII letters and digits are left-to-right."⟩,
    ⟨``inherited_css_first, .impl, s, f, "L307-L325", [], "Inherited text attributes prefer the cascaded value."⟩,
    ⟨``stable_upper_length, .impl, s, f, "L327-L333", ["property.font-variant"], "Small-caps upper-casing keeps code point counts."⟩,
    ⟨``transform_null, .impl, s, f, "L335-L349", [], "ApplyTransformation keeps null."⟩,
    ⟨``small_caps_upper_text, .impl, s, f, "L351-L368", ["property.font-variant"], "Upper-case text needs no synthetic small caps."⟩,
    ⟨``fallback_size_reduced, .impl, s, f, "L370-L399", ["property.font-variant"], "Synthetic small caps use 0.75 of the size."⟩,
    ⟨``caps_draw_end_anchor, .impl, s, f, "L401-L428", ["property.text-anchor", "property.font-variant"], "End-anchored small caps end at the anchor."⟩,
    ⟨``caps_cursor_total, .impl, s, f, "L430-L444", ["property.font-variant"], "The small-caps advance is the sum of the code point advances."⟩,
    ⟨``caps_bounds_start, .impl, s, f, "L446-L475", ["property.font-variant"], "Start-anchored small-caps bounds start at the anchor."⟩,
    ⟨``non_baseline_shift_vectors, .impl, s, f, "L482-L487", ["property.baseline-shift"], "baseline-shift: baseline is no shift."⟩,
    ⟨``dominant_offset_alphabetic, .impl, s, f, "L494-L518", ["property.dominant-baseline"], "The alphabetic baseline has offset 0."⟩,
    ⟨``baseline_id_alignment, .impl, s, f, "L520-L541", ["property.alignment-baseline"], "alignment-baseline wins over dominant-baseline."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerReferenceBidiCaps
