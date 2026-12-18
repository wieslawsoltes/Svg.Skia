import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part11.cs / Part16.cs / Part27.cs — sequential pipelines

  Part11: `TryDrawGraphemeClusterPlacements` and `AppendCodepointPlacementsPath`.
  Part16: `ToContentNodeList`, `TryDrawSequentialTextRuns` and `TryMeasureSequentialTextRuns`
  (the order in which the inline-size, overflow, shaped, left-aligned and prepared paths are tried).
  Part27: `DrawMixedScriptSpacingRun`, `TryMeasureShapedSequentialTextRuns`,
  `TryShapeSequentialRuns` and `TryCollectSequentialTextRuns`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialPipelines

/-- `TryDrawGraphemeClusterPlacements` guard: non-trivial text with one placement per code point
    and fewer clusters than code points. -/
def graphemeEligible (empty : Bool) (placements codepoints clusters : Nat) (simpleAscii : Bool) : Bool :=
  !empty && placements > 1 && !simpleAscii && codepoints == placements && clusters > 0 && clusters < codepoints

theorem grapheme_no_merge (p c : Nat) : graphemeEligible false p c c false = false := by
  simp [graphemeEligible]

theorem grapheme_ascii (p c k : Nat) : graphemeEligible false p c k true = false := by
  simp [graphemeEligible]

/-- The reported advance is the last drawn cluster's advance, scaled by its placement. -/
def lastAdvance (clusters : List (Rat × Rat)) : Rat :=
  (clusters.getLast?.map fun (adv, scale) => adv * scale).getD 0

theorem last_advance_append (cs : List (Rat × Rat)) (a s : Rat) : lastAdvance (cs ++ [(a, s)]) = a * s := by
  simp [lastAdvance]

/-- `AppendCodepointPlacementsPath`: glyph source per code point. -/
inductive Source where
  | cached
  | svgFont
  | fallback
  deriving DecidableEq

def glyphSource (cached svgFont : Bool) : Source := if cached then .cached else if svgFont then .svgFont else .fallback

theorem glyph_source_cached (f : Bool) : glyphSource true f = .cached := rfl

theorem glyph_source_count (cs : List (Bool × Bool)) : (cs.map fun (c, f) => glyphSource c f).length = cs.length := by
  simp

/-- `ToContentNodeList` keeps the nodes in order. -/
def toContentNodeList {N : Type} (ns : List N) : List N := ns

theorem to_content_node_list_same {N : Type} (ns : List N) (i : Nat) : (toContentNodeList ns)[i]? = ns[i]? := rfl

/-- `TryDrawSequentialTextRuns` path selection. -/
inductive Path where
  | textPathFragment
  | overflow
  | shaped
  | leftAligned
  | prepared
  deriving DecidableEq

def drawPath (inline barrier fragment collected overflow inlineBarrier shaped left prepared : Bool) : Option Path :=
  if !inline && barrier then none
  else if inline && fragment then some .textPathFragment
  else if !collected then none
  else if overflow then some .overflow
  else if inline && inlineBarrier then none
  else if shaped then some .shaped
  else if left then some .leftAligned
  else if prepared then some .prepared else none

theorem draw_barrier (f c o i s l p : Bool) : drawPath false true f c o i s l p = none := rfl

theorem draw_fragment_first (b c o i s l p : Bool) : drawPath true b true c o i s l p = some .textPathFragment := by
  cases b <;> rfl

/-- `TryMeasureSequentialTextRuns`: the direct left-aligned measurement is only for horizontal text
    without inline-size. -/
def measureDirect (inline vertical left canMeasure : Bool) : Bool := !inline && !vertical && left && canMeasure

theorem measure_direct_inline (v l c : Bool) : measureDirect true v l c = false := rfl

theorem measure_direct_vertical (i l c : Bool) : measureDirect i true l c = false := by simp [measureDirect]

/-- `DrawMixedScriptSpacingRun`: suffix and trailing text follow the prefix. -/
def suffixX (x prefixAdv boundary : Rat) : Rat := x + prefixAdv + boundary

def trailingX (x prefixAdv boundary suffixAdv : Rat) : Rat := suffixX x prefixAdv boundary + suffixAdv

theorem trailing_after_all (x p b s : Rat) : trailingX x p b s = x + (p + b + s) := by
  simp [trailingX, suffixX]; grind

/-- `TryMeasureShapedSequentialTextRuns`: the shaped text is anchored by its total advance. -/
def anchoredOrigin (x total : Rat) (anchorEnd : Bool) : Rat := if anchorEnd then x - total else x

theorem anchored_end (x t : Rat) : anchoredOrigin x t true + t = x := by simp [anchoredOrigin]; grind

/-- `TryShapeSequentialRuns`: needs two horizontal runs; run ends are cumulative lengths and a
    cluster belongs to the first run ending after it. -/
def shapeEligible (runs : Nat) (vertical directed : Bool) : Bool := runs ≥ 2 && !vertical && directed

theorem shape_single_run (v d : Bool) : shapeEligible 1 v d = false := rfl

def runEnds : Nat → List Nat → List Nat
  | _, [] => []
  | acc, l :: ls => (acc + l) :: runEnds (acc + l) ls

def runIndex (ends : List Nat) (cluster : Nat) : Nat := (ends.findIdx? (cluster < ·)).getD (ends.length - 1)

theorem run_ends_length (ls : List Nat) : ∀ acc, (runEnds acc ls).length = ls.length := by
  induction ls with
  | nil => intro; rfl
  | cons l ls ih => intro acc; simp [runEnds, ih]

theorem run_index_vectors : runIndex (runEnds 0 [2, 3]) 0 = 0 ∧ runIndex (runEnds 0 [2, 3]) 2 = 1 ∧
    runIndex (runEnds 0 [2, 3]) 4 = 1 := by decide

/-- `TryCollectSequentialTextRuns`: text paths, positioned spans, empty `altGlyph` and disabled
    `tref` stop sequential collection. -/
inductive Node where
  | text
  | span (positioned : Bool)
  | textPath
  | emptyAltGlyph
  | tref (enabled : Bool)

def collect : List Node → Bool
  | [] => true
  | .textPath :: _ => false
  | .emptyAltGlyph :: _ => false
  | .span true :: _ => false
  | .tref false :: _ => false
  | _ :: ns => collect ns

theorem collect_text_path (ns : List Node) : collect (.text :: .textPath :: ns) = false := rfl

theorem collect_plain : collect [.text, .span false, .tref true, .text] = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f1 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part11.cs"
  let f6 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part16.cs"
  let f7 := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part27.cs"
  [ ⟨``grapheme_no_merge, .impl, s, f1, "L86-L185", ["text.CharactersAndGlyphs"], "Text without multi-code-point clusters is not drawn per cluster."⟩,
    ⟨``grapheme_ascii, .impl, s, f1, "L86-L185", ["text.CharactersAndGlyphs"], "Simple ASCII text is not drawn per cluster."⟩,
    ⟨``last_advance_append, .impl, s, f1, "L86-L185", [], "The reported advance is the last cluster's scaled advance."⟩,
    ⟨``glyph_source_cached, .impl, s, f1, "L187-L223", ["property.font-family"], "Cached fallback glyphs are used first."⟩,
    ⟨``glyph_source_count, .impl, s, f1, "L187-L223", [], "One outline per code point."⟩,
    ⟨``to_content_node_list_same, .impl, s, f6, "L278-L281", [], "Content node lists keep their order."⟩,
    ⟨``draw_barrier, .impl, s, f6, "L298-L415", [], "Barriers prevent sequential drawing."⟩,
    ⟨``draw_fragment_first, .impl, s, f6, "L298-L415", ["element.textPath"], "Inline-size text path fragments are drawn first."⟩,
    ⟨``measure_direct_inline, .impl, s, f6, "L417-L538", [], "Inline-size text is not measured directly."⟩,
    ⟨``measure_direct_vertical, .impl, s, f6, "L417-L538", ["property.writing-mode"], "Vertical text is not measured directly."⟩,
    ⟨``trailing_after_all, .impl, s, f7, "L21-L56", ["property.letter-spacing"], "Trailing text follows prefix, boundary and suffix."⟩,
    ⟨``anchored_end, .impl, s, f7, "L70-L90", ["property.text-anchor"], "End-anchored shaped runs end at the anchor."⟩,
    ⟨``shape_single_run, .impl, s, f7, "L92-L190", [], "A single run is not shaped sequentially."⟩,
    ⟨``run_ends_length, .impl, s, f7, "L92-L190", [], "One end index per run."⟩,
    ⟨``run_index_vectors, .impl, s, f7, "L92-L190", [], "Clusters map to the run containing them."⟩,
    ⟨``collect_text_path, .impl, s, f7, "L436-L565", ["element.textPath"], "Text paths are not collected sequentially."⟩,
    ⟨``collect_plain, .impl, s, f7, "L436-L565", ["element.tspan"], "Plain spans and enabled tref are collected."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialPipelines
