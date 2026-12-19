import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextLayoutResult.cs — immutable text layout results

  The constructors normalise their inputs: missing collections become empty frozen lists, missing
  DOM metrics become `SvgTextDomMetrics.Empty`, missing text becomes `""`, inline progression is
  reduced to its sign (`-1` or `1`), visual fragments default to the logical ones, and required
  references (style, text path, geometry, span, glyph run, run, path) throw when missing.
  `SvgTextDomMetrics.TryGetCluster` is a binary search over the clusters and
  `GetSubStringLength` measures from the first touched cluster start to the last touched end.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutResultModel

/-- `SvgTextLayoutModel.Freeze`: a missing sequence is empty. -/
def freeze {α : Type} (xs : Option (List α)) : List α := xs.getD []

theorem freeze_none {α : Type} : freeze (none : Option (List α)) = [] := rfl

theorem freeze_some {α : Type} (l : List α) : freeze (some l) = l := rfl

/-- DOM metrics default to the empty metrics (modelled as 0 characters). -/
def domMetrics (m : Option Nat) : Nat := m.getD 0

theorem wrapped_result_empty_metrics : domMetrics none = 0 := rfl

/-- Inline progression keeps only its sign. -/
def progression (p : Int) : Int := if p < 0 then -1 else 1

theorem progression_sign (p : Int) : progression p = -1 ∨ progression p = 1 := by
  unfold progression; split <;> simp

theorem wrapped_line_progression : progression (-5) = -1 ∧ progression 0 = 1 := by decide

/-- `SvgTextLayoutLine`: visual fragments default to the logical fragments. -/
def visualFragments {α : Type} (logical : Option (List α)) (visual : Option (List α)) : List α :=
  freeze (visual.or logical)

theorem visual_defaults_to_logical {α : Type} (l : List α) : visualFragments (some l) none = l := rfl

/-- Required references throw, optional text becomes empty. -/
def required {α : Type} (x : Option α) : Except String α :=
  match x with
  | some v => .ok v
  | none => .error "ArgumentNullException"

def text (t : Option String) : String := t.getD ""

theorem fragment_null_style {α : Type} : required (none : Option α) = .error "ArgumentNullException" := rfl

theorem fragment_null_text : text none = "" := rfl

theorem span_text_kept (t : String) : text (some t) = t := rfl

theorem geometry_requires_path {α : Type} (v : α) : required (some v) = .ok v := rfl

/-- `SvgTextPathCluster` / `SvgTextPathGeometry` keep a defensive copy of their path (modelled as
    identity on the value). -/
def deepClone {α : Type} (p : Option α) : Option α := p.map id

theorem cluster_clone_same {α : Type} (p : Option α) : deepClone p = p := by cases p <;> rfl

/-- A path run needs style and geometry. -/
def pathRun (style geometry : Bool) : Bool := style && geometry

theorem path_run_needs_geometry (s : Bool) : pathRun s false = false := by simp [pathRun]

/-- Clusters: start, length, start offset, end offset. -/
abbrev Cluster := Nat × Nat × Rat × Rat

def contains (c : Cluster) (i : Nat) : Bool := decide (c.1 ≤ i) && decide (i < c.1 + c.2.1)

/-- `TryGetCluster`: binary search (fuel bounds the loop). -/
def search (cs : List Cluster) (i : Nat) : Nat → Int → Int → Option Cluster
  | 0, _, _ => none
  | fuel + 1, low, high =>
    if high < low then none
    else
      let mid := low + (high - low) / 2
      match cs[mid.toNat]? with
      | none => none
      | some c =>
        if i < c.1 then search cs i fuel low (mid - 1)
        else if c.1 + c.2.1 ≤ i then search cs i fuel (mid + 1) high
        else some c

def tryGetCluster (cs : List Cluster) (chars i : Nat) : Option Cluster :=
  if chars ≤ i then none else search cs i 64 0 (cs.length - 1)

theorem search_sound (cs : List Cluster) (i : Nat) : ∀ fuel low high c, search cs i fuel low high = some c → contains c i = true := by
  intro fuel
  induction fuel with
  | zero => intro _ _ _ h; simp [search] at h
  | succ n ih =>
    intro low high c h
    simp only [search] at h
    split at h
    · simp at h
    · split at h
      · simp at h
      · split at h
        · exact ih _ _ _ h
        · split at h
          · exact ih _ _ _ h
          · simp only [Option.some.injEq] at h
            subst h
            simp [contains]; omega

theorem try_get_cluster_sound (cs : List Cluster) (n i : Nat) (c : Cluster) (h : tryGetCluster cs n i = some c) :
    contains c i = true := by
  unfold tryGetCluster at h
  split at h
  · simp at h
  · exact search_sound cs i _ _ _ c h

theorem try_get_cluster_vector : tryGetCluster [(0, 1, 0, 5), (1, 2, 5, 9), (3, 1, 9, 12)] 4 2 = some (1, 2, 5, 9) := by
  decide

/-- `GetSubStringLength`: from the first touched start offset to the last touched end offset. -/
def touched (cs : List Cluster) (start stop : Nat) : List Cluster :=
  (cs.takeWhile fun c => c.1 < stop).filter fun c => start < c.1 + c.2.1

def subStringLength (cs : List Cluster) (chars start count : Nat) : Rat :=
  if count = 0 || chars ≤ start then 0 else
  let ts := touched cs start (min chars (start + count))
  match ts.map (·.2.2.1), ts.map (·.2.2.2) with
  | s :: ss, e :: es => max 0 ((e :: es).foldl max e - (s :: ss).foldl min s)
  | _, _ => 0

theorem sub_string_zero_count (cs : List Cluster) (n s : Nat) : subStringLength cs n s 0 = 0 := by
  simp [subStringLength]

theorem sub_string_vector : subStringLength [(0, 1, 0, 5), (1, 2, 5, 9), (3, 1, 9, 12)] 4 1 2 = 4 ∧
    subStringLength [(0, 1, 0, 5), (1, 2, 5, 9), (3, 1, 9, 12)] 4 0 10 = 12 := by decide +kernel

/-- Render command kinds are fixed by the command class. -/
inductive Kind where
  | text
  | positionedText
  | glyphRun
  | textPath
  | path
  deriving DecidableEq

inductive Cmd where
  | string
  | positioned
  | glyphs
  | pathRun
  | outline

def kindOf : Cmd → Kind
  | .string => .text
  | .positioned => .positionedText
  | .glyphs => .glyphRun
  | .pathRun => .textPath
  | .outline => .path

theorem render_command_kind_string : kindOf .string = .text := rfl

theorem render_command_kind_positioned : kindOf .positioned = .positionedText := rfl

theorem render_command_kind_glyphs : kindOf .glyphs = .glyphRun := rfl

theorem render_command_kind_path_run : kindOf .pathRun = .textPath := rfl

theorem render_command_kind_outline : kindOf .outline = .path := rfl

theorem render_command_kinds_distinct (a b : Cmd) (h : kindOf a = kindOf b) : a = b := by
  cases a <;> cases b <;> simp_all [kindOf]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextLayoutResult"
  let f := "src/Svg.SceneGraph/SvgTextLayoutResult.cs"
  let dom := ["text.InterfaceSVGTextContentElement"]
  [ ⟨``freeze_none, .impl, s, f, "L16-L30", [], "Missing lines and commands become empty lists."⟩,
    ⟨``wrapped_result_empty_metrics, .impl, s, f, "L59-L69", [], "Missing DOM metrics become empty metrics."⟩,
    ⟨``wrapped_line_progression, .impl, s, f, "L85-L109", [], "Wrapped lines keep only the progression sign."⟩,
    ⟨``visual_defaults_to_logical, .impl, s, f, "L156-L188", [], "Visual fragments default to logical fragments."⟩,
    ⟨``progression_sign, .impl, s, f, "L156-L188", [], "Line progression is -1 or 1."⟩,
    ⟨``fragment_null_style, .impl, s, f, "L225-L249", [], "Fragments require a style."⟩,
    ⟨``fragment_null_text, .impl, s, f, "L225-L249", [], "Missing fragment text is empty."⟩,
    ⟨``span_text_kept, .impl, s, f, "L278-L300", [], "Positioned spans keep their text."⟩,
    ⟨``freeze_some, .impl, s, f, "L278-L300", [], "Positioned span placements are kept."⟩,
    ⟨``geometry_requires_path, .impl, s, f, "L449-L467", ["element.textPath"], "Text path geometry keeps its text path."⟩,
    ⟨``cluster_clone_same, .impl, s, f, "L502-L514", [], "Cluster paths are copied unchanged."⟩,
    ⟨``path_run_needs_geometry, .impl, s, f, "L535-L551", ["element.textPath"], "Text path runs need geometry."⟩,
    ⟨``try_get_cluster_sound, .impl, s, f, "L590-L621", dom, "A found cluster contains the character."⟩,
    ⟨``try_get_cluster_vector, .impl, s, f, "L590-L621", dom, "Characters map to their cluster."⟩,
    ⟨``sub_string_zero_count, .impl, s, f, "L623-L657", dom, "Empty substrings have no length."⟩,
    ⟨``sub_string_vector, .impl, s, f, "L623-L657", dom, "Substring length spans the touched clusters."⟩,
    ⟨``render_command_kinds_distinct, .impl, s, f, "L675-L687", [], "Each render command class has its own kind."⟩,
    ⟨``render_command_kind_string, .impl, s, f, "L702-L717", [], "String commands are text commands."⟩,
    ⟨``render_command_kind_positioned, .impl, s, f, "L730-L736", [], "Positioned commands are positioned text."⟩,
    ⟨``render_command_kind_glyphs, .impl, s, f, "L743-L750", [], "Glyph run commands are glyph runs."⟩,
    ⟨``render_command_kind_path_run, .impl, s, f, "L757-L764", ["element.textPath"], "Text path commands are text paths."⟩,
    ⟨``render_command_kind_outline, .impl, s, f, "L773-L782", [], "Outline commands are paths."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextLayoutResultModel
