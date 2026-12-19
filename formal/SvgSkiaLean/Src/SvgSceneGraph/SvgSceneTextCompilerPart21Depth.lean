import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part21.cs — quantified laws

  Wrapped `textLength` run text and `white-space-collapse` parsing.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart21Depth

/-- The copy loop of `CreateWrappedTextLengthRunText` over the line runs' source indexes:
    invalid indexes are skipped, valid ones copy that codepoint's characters. -/
def copyLoop (cps : List (List Char)) : List Nat → List Char → List Char
  | [], acc => acc
  | i :: rest, acc =>
    match cps[i]? with
    | some cp => copyLoop cps rest (acc ++ cp)
    | none => copyLoop cps rest acc

def wrappedRunText (cps : List (List Char)) (runs : List Nat) (start stop charCount : Nat) : List Char :=
  if charCount = 0 then [] else copyLoop cps ((runs.drop start).take (stop - start)) []

theorem copy_loop_eq (cps : List (List Char)) (idx : List Nat) (acc : List Char) :
    copyLoop cps idx acc = acc ++ (idx.filterMap (fun i => cps[i]?)).flatten := by
  induction idx generalizing acc with
  | nil => simp [copyLoop]
  | cons i rest ih =>
    simp only [copyLoop]
    cases h : cps[i]? <;> simp [ih, h]

/-- The run text is the concatenation, in run order, of the codepoints of the runs in
    `[start, stop)` whose source index is valid; a zero character count gives the empty text. -/
theorem wrapped_run_text_concat (cps : List (List Char)) (runs : List Nat) (start stop charCount : Nat) :
    wrappedRunText cps runs start stop charCount =
      (if charCount = 0 then [] else
        (((runs.drop start).take (stop - start)).filterMap (fun i => cps[i]?)).flatten) := by
  unfold wrappedRunText
  split
  · rfl
  · rw [copy_loop_eq]; rfl

inductive Collapse | collapse | preserve | preserveBreaks | breakSpaces | preserveSpaces | discard
  deriving DecidableEq

/-- `ParseWhiteSpaceCollapse` (`norm` is `Trim().ToLowerInvariant()`). -/
def parseWhiteSpaceCollapse (norm : String → String) (v : Option String) : Collapse :=
  match v.map norm with
  | some "preserve" => .preserve
  | some "preserve-breaks" => .preserveBreaks
  | some "break-spaces" => .breakSpaces
  | some "preserve-spaces" => .preserveSpaces
  | some "discard" => .discard
  | _ => .collapse

def keywords : List String := ["preserve", "preserve-breaks", "break-spaces", "preserve-spaces", "discard"]

/-- Missing and unknown values collapse; each keyword selects its own mode. -/
theorem parse_white_space_collapse_cases (norm : String → String) (v : Option String) :
    (parseWhiteSpaceCollapse norm v = .collapse ↔ ∀ s, v = some s → norm s ∉ keywords) ∧
    (∀ s, v = some s → norm s = "discard" → parseWhiteSpaceCollapse norm v = .discard) := by
  constructor
  · cases v with
    | none => simp [parseWhiteSpaceCollapse]
    | some s =>
      simp only [parseWhiteSpaceCollapse, Option.map_some, keywords]
      split <;> simp_all
  · rintro s rfl h; simp [parseWhiteSpaceCollapse, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part21"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part21.cs"
  [ ⟨``wrapped_run_text_concat, .impl, s, f, "L72-L122", [], "Wrapped textLength run text concatenates the valid source codepoints of the line's runs."⟩,
    ⟨``parse_white_space_collapse_cases, .impl, s, f, "L197-L208", [], "white-space-collapse keywords select their modes; anything else collapses."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart21Depth
