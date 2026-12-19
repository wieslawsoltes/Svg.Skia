import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part45.cs — quantified laws

  `alignment-baseline` keywords and font family name normalisation.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart45Depth

inductive Baseline
  | auto | alphabetic | middle | central | mathematical | ideographic | hanging
  | textBeforeEdge | textAfterEdge | textTop | textBottom
  deriving DecidableEq

/-- The keyword table of `TryGetAlignmentBaseline` (`inherited` resolves `inherit`). -/
def baselineKeyword (inherited : Baseline) : String → Option Baseline
  | "baseline" | "alphabetic" => some .alphabetic
  | "auto" => some .auto
  | "inherit" => some inherited
  | "middle" | "center" => some .middle
  | "central" => some .central
  | "mathematical" => some .mathematical
  | "ideographic" => some .ideographic
  | "hanging" => some .hanging
  | "text-before-edge" | "before-edge" => some .textBeforeEdge
  | "text-after-edge" | "after-edge" => some .textAfterEdge
  | "text-top" => some .textTop
  | "text-bottom" => some .textBottom
  | _ => none

/-- `TryGetAlignmentBaseline`: the computed value unless missing or blank, then the attribute;
    the normalised value is looked up in the keyword table. -/
def alignmentBaseline (blank : String → Bool) (norm : String → String) (inherited : Baseline)
    (computed attr : Option String) : Option Baseline :=
  let v := match computed with
    | some c => if blank c then attr else some c
    | none => attr
  match v with
  | some a => if blank a then none else baselineKeyword inherited (norm a)
  | none => none

/-- Legacy synonyms resolve like their CSS names, `inherit` takes the inherited baseline, a
    missing value gives no baseline, and a non-blank computed value hides the attribute. -/
theorem alignment_baseline_keywords (blank : String → Bool) (norm : String → String) (inh : Baseline)
    (computed attr : Option String) :
    baselineKeyword inh "baseline" = baselineKeyword inh "alphabetic" ∧
    baselineKeyword inh "center" = baselineKeyword inh "middle" ∧
    baselineKeyword inh "before-edge" = baselineKeyword inh "text-before-edge" ∧
    baselineKeyword inh "after-edge" = baselineKeyword inh "text-after-edge" ∧
    baselineKeyword inh "inherit" = some inh ∧
    (computed = none → attr = none → alignmentBaseline blank norm inh computed attr = none) ∧
    (∀ c, computed = some c → blank c = false →
      alignmentBaseline blank norm inh computed attr = baselineKeyword inh (norm c)) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · rintro rfl rfl; rfl
  · rintro c rfl hc; simp [alignmentBaseline, hc]

def ws (c : Char) : Bool := c.isWhitespace

def trim (v : List Char) : List Char := ((v.dropWhile ws).reverse.dropWhile ws).reverse

def unquote (v : List Char) : List Char :=
  match v with
  | q :: rest => if (q = '\'' ∨ q = '"') ∧ rest.getLast? = some q then rest.dropLast else v
  | [] => []

/-- `NormalizeFontFamilyName`: first comma-separated family, trimmed and unquoted. -/
def normalizeFamily (v : Option (List Char)) : Option (List Char) :=
  match v with
  | none => none
  | some s => if s.all ws then none else some (trim (unquote (trim (s.takeWhile (· != ',')))))

theorem trim_subset (v : List Char) (c : Char) (h : c ∈ trim v) : c ∈ v := by
  unfold trim at h
  rw [List.mem_reverse] at h
  have h1 := (List.dropWhile_suffix ws).subset h
  rw [List.mem_reverse] at h1
  exact (List.dropWhile_suffix ws).subset h1

theorem unquote_subset (v : List Char) (c : Char) (h : c ∈ unquote v) : c ∈ v := by
  unfold unquote at h
  split at h
  · split at h
    · exact List.mem_cons_of_mem _ (List.dropLast_subset _ h)
    · exact h
  · simp at h

/-- The normalised family never contains a comma (only the first family is kept), and blank
    values have no family. -/
theorem normalize_family_first (v : Option (List Char)) :
    (∀ r, normalizeFamily v = some r → ',' ∉ r) ∧
    (∀ s, v = some s → s.all ws = true → normalizeFamily v = none) := by
  constructor
  · intro r h hc
    cases v with
    | none => simp [normalizeFamily] at h
    | some s =>
      simp only [normalizeFamily] at h
      split at h
      · simp at h
      · simp only [Option.some.injEq] at h
        subst h
        have := List.all_eq_true.mp (List.all_takeWhile (p := fun c => c != ',') (l := s)) ','
          (trim_subset _ _ (unquote_subset _ _ (trim_subset _ _ hc)))
        simp at this
  · rintro s rfl h; simp [normalizeFamily, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part45"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part45.cs"
  [ ⟨``alignment_baseline_keywords, .impl, s, f, "L21-L89", [], "alignment-baseline synonyms agree, inherit resolves, and computed values win."⟩,
    ⟨``normalize_family_first, .impl, s, f, "L260-L276", [], "Normalised font family names keep only the first family and never contain commas."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart45Depth
