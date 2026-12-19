import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs — vertical runs and positioned drawing

  SVG 1.1 §10.7.3 `glyph-orientation-vertical`: `GetVerticalGlyphRotationDegrees` (auto: upright
  for full-width/CJK code points, else sideways; an explicit angle is rounded and offset for
  sideways code points), `IsUprightVerticalCodepoint` (CJK, Hangul, Kana, full-width blocks),
  `TryCreateVerticalTextRunPlacements` and its `FlushSegment` (upright code points stand alone,
  consecutive rotated code points with equal rotation share a segment),
  `DrawVerticalTextRunPlacements` / `AppendVerticalTextRunPlacementsPath` (total = sum of
  advances), `DrawPositionedTextRuns`, `HasPositionedSvgFontLayouts`,
  `DrawPositionedTextRunsFallback`, `TryDrawRotatedShapedGlyphRun` (glyphs grouped by cluster),
  `TryCreateDirectedShapedGlyphRun` and `DrawCodepointPlacements` (simple ASCII, clusters, then
  per code point). Shaping, fonts and drawing are opaque.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerVerticalRuns

/-- `IsUprightVerticalCodepoint` (`none` = empty code point). -/
def upright (s : Option Nat) : Bool :=
  match s with
  | none => true
  | some s =>
    (0x1100 ≤ s && s ≤ 0x11FF) || (0x2E80 ≤ s && s ≤ 0x2FFF) || (0x3000 ≤ s && s ≤ 0x30FF) ||
    (0x3100 ≤ s && s ≤ 0x312F) || (0x3130 ≤ s && s ≤ 0x318F) || (0x3190 ≤ s && s ≤ 0x31EF) ||
    (0x31F0 ≤ s && s ≤ 0x31FF) || (0x3200 ≤ s && s ≤ 0x4DBF) || (0x4E00 ≤ s && s ≤ 0xA4CF) ||
    (0xAC00 ≤ s && s ≤ 0xD7AF) || (0xF900 ≤ s && s ≤ 0xFAFF) || (0xFE10 ≤ s && s ≤ 0xFE1F) ||
    (0xFE30 ≤ s && s ≤ 0xFE6F) || (0xFF01 ≤ s && s ≤ 0xFF60) || (0xFFE0 ≤ s && s ≤ 0xFFE6)

theorem latin_not_upright (s : Nat) (h : s < 0x1100) : upright (some s) = false := by simp [upright]; omega

theorem upright_vectors : upright (some 0x6F22) = true ∧ upright (some 0xFF21) = true ∧ upright (some 0x41) = false := by
  decide

/-- `GetVerticalGlyphRotationDegrees` (`explicit` = the rounded explicit angle, if any). -/
def verticalRotation (explicit : Option Int) (isUpright : Bool) : Int :=
  match explicit with
  | some a => if isUpright then a else a - 90
  | none => if isUpright then 0 else -90

/-- Sideways code points are always turned 90° further than upright ones. -/
theorem vertical_rotation_offset (e : Option Int) : verticalRotation e true - verticalRotation e false = 90 := by
  cases e <;> simp [verticalRotation] <;> omega

/-- The vertical segment builder (`up` = rotation ≈ 0 and upright code point). -/
def flush (b : List String) (r : Int) : List (List String × Int) := if b = [] then [] else [(b, r)]

def segs : List String → Int → List (String × Bool × Int) → List (List String × Int)
  | b, r, [] => flush b r
  | b, r, (c, up, rot) :: cs =>
    if up then flush b r ++ ([c], rot) :: segs [] r cs
    else if b = [] then segs [c] rot cs
    else if rot = r then segs (b ++ [c]) r cs
    else flush b r ++ segs [c] rot cs

theorem flush_text (b : List String) (r : Int) : (flush b r).flatMap Prod.fst = b := by
  unfold flush; split <;> simp_all

/-- Segmentation loses and reorders no code point. -/
theorem segs_text (cs : List (String × Bool × Int)) : ∀ b r, (segs b r cs).flatMap Prod.fst = b ++ cs.map Prod.fst := by
  induction cs with
  | nil => intro b r; simp [segs, flush_text]
  | cons c cs ih =>
    intro b r
    obtain ⟨c, up, rot⟩ := c
    simp only [segs]
    split
    · simp [List.flatMap_append, flush_text, ih]
    · split
      · rename_i hb; simp [ih, hb]
      · split
        · simp [ih]
        · simp [List.flatMap_append, flush_text, ih]

theorem flush_empty (r : Int) : flush [] r = [] := rfl

/-- `DrawVerticalTextRunPlacements` / `AppendVerticalTextRunPlacementsPath`: total advance. -/
def totalAdvance (as : List Rat) : Rat := as.foldl (· + ·) 0

theorem total_advance_cons (a : Rat) (as : List Rat) : totalAdvance (a :: as) = a + totalAdvance as := by
  simp only [totalAdvance, List.foldl_cons]
  suffices h : ∀ x, as.foldl (· + ·) x = x + as.foldl (· + ·) 0 by rw [h]; grind
  induction as with
  | nil => intro x; simp; grind
  | cons y ys ih => intro x; simp only [List.foldl_cons]; rw [ih (x + y), ih (0 + y)]; grind

theorem total_advance_path (a b : Rat) : totalAdvance [a, b] = a + b := by simp [totalAdvance]; grind

/-- `HasPositionedSvgFontLayouts`: font entries and some code point with a layout. -/
def hasSvgFontLayouts (entries : Bool) (layouts : List Bool) : Bool := entries && layouts.any id

theorem svg_font_layouts_need_entries (ls : List Bool) : hasSvgFontLayouts false ls = false := rfl

/-- The per-code-point source order of `DrawPositionedTextRuns` / `DrawCodepointPlacements`; the
    reported advance is the last code point's. -/
def lastAdvance (as : List Rat) : Rat := as.getLast?.getD 0

theorem last_advance_append (as : List Rat) (a : Rat) : lastAdvance (as ++ [a]) = a := by simp [lastAdvance]

def positionedAdvance (svgFont typeface : Option Rat) (measured : Rat) : Rat := (svgFont.or typeface).getD measured

theorem positioned_advance_priority (a b m : Rat) : positionedAdvance (some a) (some b) m = a ∧
    positionedAdvance none (some b) m = b ∧ positionedAdvance none none m = m := ⟨rfl, rfl, rfl⟩

/-- `DrawPositionedTextRunsFallback`: one draw per code point. -/
def fallbackDraws (cps : List String) : Nat := cps.length

theorem fallback_draws_each (cps : List String) (c : String) : fallbackDraws (c :: cps) = fallbackDraws cps + 1 := rfl

/-- `TryDrawRotatedShapedGlyphRun`: glyphs grouped into runs of equal cluster index. -/
def clusterGroups : List Nat → List Nat
  | [] => []
  | c :: cs =>
    let n := (cs.takeWhile (· = c)).length
    (n + 1) :: clusterGroups (cs.drop n)
termination_by l => l.length
decreasing_by simp; omega

theorem cluster_groups_sum : (cs : List Nat) → (clusterGroups cs).sum = cs.length
  | [] => by simp [clusterGroups]
  | c :: rest => by
    rw [clusterGroups]
    simp only [List.sum_cons]
    have hs := congrArg List.length (List.takeWhile_append_dropWhile (p := (· = c)) (l := rest))
    rw [List.length_append] at hs
    rw [cluster_groups_sum (rest.drop _)]
    simp; omega
termination_by cs => cs.length
decreasing_by simp; omega

/-- `TryCreateDirectedShapedGlyphRun`: cursive mixed-direction text is refused; consistent
    glyph/point/cluster arrays and a positive advance are required. -/
def directedOk (empty resolver cursive mixed : Bool) (glyphs points clusters : Nat) (advance : Rat) : Bool :=
  !(empty || !resolver) && !(cursive && mixed) && glyphs ≠ 0 && points = glyphs && clusters = glyphs && decide (0 < advance)

theorem directed_rejects_mixed_cursive (e r : Bool) (g p c : Nat) (a : Rat) :
    directedOk e r true true g p c a = false := by simp [directedOk]

/-- `DrawCodepointPlacements`: the simple ASCII path, then grapheme clusters, then per code point. -/
def placementsAdvance (simple clusters : Option Rat) (perCodepoint : Rat) : Rat := (simple.or clusters).getD perCodepoint

theorem placements_advance_simple (a : Rat) (c : Option Rat) (p : Rat) : placementsAdvance (some a) c p = a := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part10.cs"
  let go := ["property.glyph-orientation-vertical", "text.GlyphOrientation"]
  [ ⟨``vertical_rotation_offset, .impl, s, f, "L21-L43", go, "Sideways vertical glyphs are rotated 90° further than upright ones."⟩,
    ⟨``latin_not_upright, .impl, s, f, "L56-L83", go, "Latin code points are set sideways in vertical text by default."⟩,
    ⟨``segs_text, .impl, s, f, "L90-L211", ["property.writing-mode"], "Vertical run segmentation keeps every code point in order."⟩,
    ⟨``flush_empty, .impl, s, f, "L124-L133", [], "Flushing an empty segment emits nothing."⟩,
    ⟨``total_advance_cons, .impl, s, f, "L213-L267", ["property.writing-mode"], "Drawing vertical placements returns the summed advance."⟩,
    ⟨``total_advance_path, .impl, s, f, "L269-L317", ["property.writing-mode"], "Vertical placement paths return the summed advance."⟩,
    ⟨``positioned_advance_priority, .impl, s, f, "L331-L382", [], "Positioned runs prefer SVG font, then typeface spans, then measurement."⟩,
    ⟨``svg_font_layouts_need_entries, .impl, s, f, "L384-L407", ["element.font"], "Without SVG font entries no positioned layout exists."⟩,
    ⟨``fallback_draws_each, .impl, s, f, "L409-L429", [], "The positioned fallback draws each code point."⟩,
    ⟨``cluster_groups_sum, .impl, s, f, "L431-L484", ["attribute.rotate"], "Rotated shaped runs draw every glyph exactly once, by cluster."⟩,
    ⟨``directed_rejects_mixed_cursive, .impl, s, f, "L486-L538", ["property.direction"], "Mixed-direction cursive text is not shaped as one directed run."⟩,
    ⟨``placements_advance_simple, .impl, s, f, "L540-L592", [], "DrawCodepointPlacements prefers the simple ASCII path."⟩,
    ⟨``upright_vectors, .impl, s, f, "L56-L83", go, "CJK and full-width code points are upright."⟩,
    ⟨``last_advance_append, .impl, s, f, "L331-L382", [], "Positioned runs report the last code point's advance."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerVerticalRuns
