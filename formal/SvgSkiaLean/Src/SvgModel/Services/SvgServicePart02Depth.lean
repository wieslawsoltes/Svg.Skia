import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Model/Services/SvgService.Part02.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServicePart02Depth

/-- `EnsureTrailingDirectorySeparator` (separator `/`). -/
def ensureSep (p : List Char) : List Char := if p.getLast? = some '/' then p else p ++ ['/']

/-- `IsFileResourceUnderBaseDirectory` on full paths. -/
def under (resFile baseFile : Bool) (baseDir res : List Char) : Bool :=
  resFile && baseFile && !baseDir.isEmpty && (ensureSep baseDir).isPrefixOf res

/-- A sibling directory sharing a name prefix (`/a/b` vs `/a/bc/x`) is never "under" the base. -/
theorem sibling_not_under (baseDir rest : List Char) (c : Char) (hc : c ≠ '/')
    (hb : baseDir.getLast? ≠ some '/') :
    under true true baseDir (baseDir ++ c :: rest) = false := by
  have hs : ensureSep baseDir = baseDir ++ ['/'] := by simp [ensureSep, hb]
  simp only [under, hs, Bool.true_and, Bool.and_eq_false_iff]
  right
  rw [Bool.eq_false_iff]
  intro h
  rw [List.isPrefixOf_iff_prefix, List.prefix_append_right_inj] at h
  simp only [List.cons_prefix_cons, List.nil_prefix, and_true] at h
  exact hc h.symm

/-- Non-file URIs are never under a base directory. -/
theorem non_file_not_under (rf bf : Bool) (b r : List Char) (h : rf = false ∨ bf = false) :
    under rf bf b r = false := by
  rcases h with h | h <;> simp [under, h]

/-- Anything under the base starts with the separator-terminated base directory. -/
theorem under_has_prefix (rf bf : Bool) (b r : List Char) (h : under rf bf b r = true) :
    ∃ rest, r = ensureSep b ++ rest := by
  simp only [under, Bool.and_eq_true] at h
  obtain ⟨_, hp⟩ := h
  rw [List.isPrefixOf_iff_prefix] at hp
  obtain ⟨rest, hr⟩ := hp
  exact ⟨rest, hr.symm⟩

inductive Cmp | ordinal | ordinalIgnoreCase deriving DecidableEq

/-- `GetPathComparison`: case-insensitive exactly on `\`-separator platforms. -/
def pathComparison (sep : Char) : Cmp := if sep = '\\' then .ordinalIgnoreCase else .ordinal

theorem path_comparison_spec (sep : Char) :
    pathComparison sep = .ordinalIgnoreCase ↔ sep = '\\' := by
  by_cases h : sep = '\\' <;> simp [pathComparison, h]

/-- `CanApplyCurrentColorParameter`: `folded` is the lower-cased attribute value. -/
def canApplyCurrentColor (color : Option String) (blank : Bool) : Bool :=
  match color with
  | none => true
  | some c => blank || c == "inherit" || c == "currentcolor"

theorem can_apply_current_color_spec (c : String) (blank : Bool) :
    canApplyCurrentColor none blank = true ∧
    (canApplyCurrentColor (some c) false = false ↔ c ≠ "inherit" ∧ c ≠ "currentcolor") := by
  simp [canApplyCurrentColor]

inductive Opener | svg | svgz | vectorDrawable deriving DecidableEq

/-- `Open(path, ...)` dispatch on the lower-cased extension. -/
def opener (ext : String) (isVectorDrawable : Bool) : Opener :=
  if ext = ".svgz" then .svgz
  else if ext = ".xml" && isVectorDrawable then .vectorDrawable
  else .svg

theorem opener_spec (ext : String) (vd : Bool) :
    (opener ext vd = .svgz ↔ ext = ".svgz") ∧
    (opener ext vd = .vectorDrawable ↔ ext = ".xml" ∧ vd = true) := by
  unfold opener
  by_cases h1 : ext = ".svgz"
  · subst h1; cases vd <;> decide
  · by_cases h2 : ext = ".xml"
    · subst h2; cases vd <;> decide
    · simp [h1, h2]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService.Part02"
  let f := "src/Svg.Model/Services/SvgService.Part02.cs"
  [ ⟨``sibling_not_under, .impl, s, f, "L101-L120", [], "A sibling directory sharing a name prefix is not under the base directory."⟩,
    ⟨``non_file_not_under, .impl, s, f, "L101-L120", [], "Only file URIs can be under a file base directory."⟩,
    ⟨``under_has_prefix, .impl, s, f, "L101-L120", [], "Resources under the base start with the separator-terminated base path."⟩,
    ⟨``path_comparison_spec, .impl, s, f, "L133-L138", [], "Paths compare case-insensitively exactly on backslash-separator platforms."⟩,
    ⟨``can_apply_current_color_spec, .impl, s, f, "L140-L150", [], "An explicit root color other than inherit/currentColor blocks the CurrentColor parameter."⟩,
    ⟨``opener_spec, .impl, s, f, "L254-L264", [], ".svgz opens compressed; .xml opens as VectorDrawable only when detected; else SVG."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServicePart02Depth
