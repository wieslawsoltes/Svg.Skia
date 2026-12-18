import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs / Part02.cs — applying rules

  * Three passes over the expanded stylesheet: custom properties, raw SVG geometry properties,
    then ExCSS style rules. Each pass reads only block statements; `@media` blocks whose condition
    matches are applied recursively; other at-rules are skipped.
  * Selector lists are applied branch by branch with each branch's own specificity
    (Selectors 3 §16); the outermost `svg` is matched by `svg`/`:root` selectors even
    when the scope root is detached.
  * `:link` rules on an `<a>` that is the only non-blank child of a text element are also applied
    to the text container (SVG 1.1 §17.1).
  * Inside a `<use>` instance the scoped child temporarily has the `use` element as parent.
  * Imported sheets are expanded in place: leading `@import`s, then flattened matching `@media`
    blocks, to a bounded depth.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRuleApplication

/-! ## Rule passes -/

inductive St | rule (sel : String) (decls : List String) | media (applies : Bool) (nested : List St)
  | otherAtRule | nonBlock

/-- One pass (`ApplyCustomPropertyRules`, `ApplyRawSvgStaticPropertyRules`, `ApplyStyleRules`):
    the (selector, declarations) pairs that are applied, in order; `keep` filters declarations. -/
def pass (keep : String → Bool) : List St → List (String × List String)
  | [] => []
  | .rule sel ds :: r =>
    let ds' := ds.filter keep
    (if ds'.isEmpty then [] else [(sel, ds')]) ++ pass keep r
  | .media true nested :: r => pass keep nested ++ pass keep r
  | .media false _ :: r => pass keep r
  | .otherAtRule :: r => pass keep r
  | .nonBlock :: r => pass keep r

theorem non_block_statements_ignored (k : String → Bool) (r : List St) : pass k (.nonBlock :: r) = pass k r := by simp [pass]
theorem other_at_rules_ignored (k : String → Bool) (r : List St) : pass k (.otherAtRule :: r) = pass k r := by simp [pass]
theorem unmatched_media_skipped (k : String → Bool) (n r : List St) : pass k (.media false n :: r) = pass k r := by simp [pass]
theorem matched_media_flattened :
    pass (fun _ => true) [.media true [.rule "a" ["fill:red"]], .rule "b" ["r:1"]] =
      [("a", ["fill:red"]), ("b", ["r:1"])] := by simp [pass]
theorem empty_rules_skipped (k : String → Bool) (sel : String) (r : List St) :
    pass k (.rule sel [] :: r) = pass k r := by simp [pass]
theorem pass_order_preserved :
    pass (fun _ => true) [.rule "a" ["x"], .rule "b" ["y"]] = [("a", ["x"]), ("b", ["y"])] := by simp [pass]

/-- `ApplyCore`: nothing happens without styles or with blank CSS; the scope root's parent is
    restored afterwards. -/
def applyCore (stylesCount : Nat) (cssBlank : Bool) (parent : Nat) : Bool × Nat :=
  if stylesCount = 0 then (false, parent) else if cssBlank then (false, parent) else (true, parent)

theorem no_styles_no_work (b : Bool) (p : Nat) : applyCore 0 b p = (false, p) := rfl
theorem blank_css_no_work (n p : Nat) : (applyCore n true p).1 = false := by
  unfold applyCore; split <;> rfl
theorem scope_parent_restored (n : Nat) (b : Bool) (p : Nat) : (applyCore n b p).2 = p := by
  unfold applyCore; split <;> (try split) <;> rfl

/-- `CreateAppliedDeclarations`: blank declarations are dropped. -/
def appliedDecls (ds : List (String × Bool)) : List String :=
  (ds.filter fun d => !d.2).map (·.1)

theorem blank_declarations_dropped : appliedDecls [("fill:red", false), ("", true)] = ["fill:red"] := rfl

/-! ## Selectors -/

inductive Sel | pseudo (name : String) | simple (text : String) | compound (parts : List Sel)
  | complex (parts : List Sel) | list (branches : List Sel)

/-- `EnumerateSelectorBranches`. -/
def branches : Sel → List Sel
  | .list bs => bs
  | s => [s]

theorem list_split_into_branches (bs : List Sel) : branches (.list bs) = bs := rfl
theorem simple_single_branch (t : String) : (branches (.simple t)).length = 1 := rfl

/-- `ContainsLinkPseudoClass` (pseudo-class names lower-cased). -/
def containsLink : Sel → Bool
  | .pseudo n => n == "link"
  | .simple _ => false
  | .compound ps => anyLink ps
  | .complex ps => anyLink ps
  | .list bs => anyLink bs
where
  anyLink : List Sel → Bool
    | [] => false
    | s :: r => containsLink s || anyLink r

theorem link_in_compound : containsLink (.compound [.simple "a", .pseudo "link"]) = true := by
  simp [containsLink, containsLink.anyLink]
theorem hover_not_link : containsLink (.compound [.simple "a", .pseudo "hover"]) = false := by
  simp [containsLink, containsLink.anyLink]
theorem link_in_complex_list : containsLink (.list [.complex [.simple "text", .pseudo "link"]]) = true := by
  simp [containsLink, containsLink.anyLink]

/-- `GetSelectorText`. -/
def selectorText (text fallback : String) : String := if text.isEmpty then fallback else text

theorem blank_text_uses_fallback (f : String) : selectorText "" f = f := rfl

/-- `QuerySelectorAllIncludingSvgRoot`: the document root is appended when matched textually. -/
def queryWithRoot (matched : List Nat) (rootMatches : Bool) (root : Nat) : List Nat :=
  if rootMatches then matched ++ [root] else matched

theorem root_appended (m : List Nat) (r : Nat) : r ∈ queryWithRoot m true r := by simp [queryWithRoot]
theorem matched_kept (m : List Nat) (b : Bool) (r : Nat) : ∀ x ∈ m, x ∈ queryWithRoot m b r := by
  intro x hx; unfold queryWithRoot; split <;> simp [hx]

/-- `SelectorListMatchesSvgRoot` / `SelectorSegmentMatchesSvgRoot` over split segments. -/
def segmentMatches (bare suffixMatches : Bool) : Bool := bare || suffixMatches
def listMatches (segments : List (Bool × Bool)) : Bool := segments.any fun s => segmentMatches s.1 s.2

theorem root_keyword_matches (s : Bool) : segmentMatches true s = true := by simp [segmentMatches]
theorem any_segment_matches (a : Bool × Bool) (r : List (Bool × Bool)) (h : a.1 = true) :
    listMatches (a :: r) = true := by simp [listMatches, segmentMatches, h]
theorem no_segments_no_match : listMatches [] = false := rfl

/-- `WithUseInstanceParent`: (parent during the action, parent afterwards). -/
def withUseParent (useEl : Option Nat) (parent : Nat) : Nat × Nat :=
  match useEl with
  | none => (parent, parent)
  | some u => (u, parent)

theorem use_parent_during_action (u p : Nat) : (withUseParent (some u) p).1 = u := rfl
theorem parent_restored_after (u : Option Nat) (p : Nat) : (withUseParent u p).2 = p := by cases u <;> rfl

/-! ## Link text containers -/

inductive Child | anchor | blankText | text | element
  deriving DecidableEq

/-- `TryGetLinkTextContainer`: the anchor (with an href) must be the only non-blank child. -/
def linkContainer (hasHref parentIsText preserve : Bool) (siblings : List Child) : Bool :=
  hasHref && parentIsText && siblings.all fun c => c == .anchor || (!preserve && c == .blankText)

theorem sole_link_projects : linkContainer true true false [.blankText, .anchor, .blankText] = true := by decide
theorem preserved_space_blocks : linkContainer true true true [.blankText, .anchor] = false := by decide
theorem other_text_blocks : linkContainer true true false [.text, .anchor] = false := by decide
theorem hrefless_anchor_blocks (p : Bool) (s : List Child) : linkContainer false true p s = false := rfl

/-! ## Expansion -/

/-- `ExpandImportedStyles` capacity: saturating sum of sources plus newlines. -/
def capacity (maxCap : Nat) (sizes : List Nat) (nl : Nat) : Nat :=
  sizes.foldl (fun acc s => min maxCap (min maxCap (acc + s) + nl)) 0

theorem capacity_bounded (m nl : Nat) (sizes : List Nat) : capacity m sizes nl ≤ m := by
  unfold capacity
  suffices ∀ a, a ≤ m → sizes.foldl (fun acc s => min m (min m (acc + s) + nl)) a ≤ m from this 0 (Nat.zero_le _)
  induction sizes with
  | nil => intro a h; simpa using h
  | cons x xs ih => intro a _; simp only [List.foldl]; exact ih _ (Nat.min_le_left _ _)

inductive Src | imp (loaded : Option (List String)) | charset | media (applies : Bool) (nested : List String)
  | rule (text : String)

/-- `EnumerateExpandedStyleSource`: emitted rule texts. -/
def expandSource : Bool → List Src → List String
  | _, [] => []
  | true, .imp l :: r => l.getD [] ++ expandSource true r
  | false, .imp _ :: r => expandSource false r
  | lead, .charset :: r => expandSource lead r
  | _, .media true ns :: r => ns ++ expandSource false r
  | _, .media false _ :: r => expandSource false r
  | _, .rule t :: r => t :: expandSource false r

theorem media_ends_import_section :
    expandSource true [.media false [], .imp (some ["a"])] = [] := by simp [expandSource]
theorem matching_media_flattened :
    expandSource true [.media true ["a{}"], .rule "b{}"] = ["a{}", "b{}"] := by simp [expandSource]
theorem charset_not_emitted : expandSource true [.charset, .rule "b{}"] = ["b{}"] := by simp [expandSource]
theorem leading_imports_inlined :
    expandSource true [.imp (some ["x{}"]), .rule "b{}"] = ["x{}", "b{}"] := by simp [expandSource]

/-- `EnumerateExpandedStyleSources`: per-source expansion, concatenated; nothing for no sources. -/
def expandAll (sources : List (List Src)) : List String := sources.flatMap (expandSource true)

theorem no_sources_nothing : expandAll [] = [] := rfl
theorem sources_concatenated (a b : List Src) : expandAll [a, b] = expandSource true a ++ expandSource true b := by
  simp [expandAll]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgCssCompatibilityProcessor"
  let f := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs"
  let g := "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.Part02.cs"
  [ ⟨``no_styles_no_work, .perf, s, f, "L74-L128", [], "Without styles nothing is processed."⟩,
    ⟨``blank_css_no_work, .perf, s, f, "L74-L128", [], "Blank expanded CSS is not parsed."⟩,
    ⟨``scope_parent_restored, .impl, s, f, "L74-L128", [], "The scope root's parent is restored."⟩,
    ⟨``non_block_statements_ignored, .impl, s, f, "L139-L224", ["styling.StylingWithCSS"], "Non-block statements are ignored."⟩,
    ⟨``empty_rules_skipped, .perf, s, f, "L139-L224", [], "Rules without relevant declarations are skipped."⟩,
    ⟨``other_at_rules_ignored, .impl, s, f, "L226-L318", [], "Unknown at-rules are ignored."⟩,
    ⟨``unmatched_media_skipped, .impl, s, f, "L226-L318", ["attribute.media"], "Non-matching @media blocks are skipped."⟩,
    ⟨``matched_media_flattened, .impl, s, f, "L320-L426", ["attribute.media"], "Matching @media blocks apply their rules."⟩,
    ⟨``pass_order_preserved, .impl, s, f, "L320-L426", ["styling.Inheritance"], "Rules apply in document order."⟩,
    ⟨``blank_declarations_dropped, .impl, s, f, "L428-L442", [], "Blank declarations are dropped."⟩,
    ⟨``list_split_into_branches, .impl, s, f, "L444-L457", [], "Selector lists are applied per branch."⟩,
    ⟨``simple_single_branch, .impl, s, f, "L444-L457", [], "Other selectors are one branch."⟩,
    ⟨``root_appended, .impl, s, f, "L459-L473", [], "The svg root is added when matched."⟩,
    ⟨``matched_kept, .impl, s, f, "L459-L473", [], "Query results are kept."⟩,
    ⟨``use_parent_during_action, .impl, s, f, "L475-L493", ["struct.UseElement"], "Inside use, the instance parent is the use."⟩,
    ⟨``parent_restored_after, .impl, s, f, "L475-L493", [], "The original parent is restored."⟩,
    ⟨``blank_text_uses_fallback, .impl, s, f, "L495-L500", [], "Blank selector text falls back."⟩,
    ⟨``any_segment_matches, .impl, s, f, "L502-L549", [], "Any matching segment matches the root."⟩,
    ⟨``no_segments_no_match, .impl, s, f, "L502-L549", [], "No segments match nothing."⟩,
    ⟨``root_keyword_matches, .impl, s, f, "L551-L565", [], "svg and :root match the root."⟩,
    ⟨``sole_link_projects, .impl, s, g, "L325-L364", ["linking.Links"], "A sole link's styles project to its text."⟩,
    ⟨``preserved_space_blocks, .impl, s, g, "L325-L364", [], "Preserved white space counts as content."⟩,
    ⟨``other_text_blocks, .impl, s, g, "L325-L364", [], "Other text blocks projection."⟩,
    ⟨``hrefless_anchor_blocks, .impl, s, g, "L325-L364", [], "Anchors without href do not project."⟩,
    ⟨``link_in_compound, .impl, s, g, "L366-L409", [], ":link inside a compound is found."⟩,
    ⟨``hover_not_link, .impl, s, g, "L366-L409", [], ":hover is not :link."⟩,
    ⟨``link_in_complex_list, .impl, s, g, "L366-L409", [], ":link inside lists and complexes is found."⟩,
    ⟨``capacity_bounded, .memory, s, g, "L411-L434", [], "Expansion capacity is bounded."⟩,
    ⟨``no_sources_nothing, .impl, s, g, "L436-L461", [], "No sources expand to nothing."⟩,
    ⟨``sources_concatenated, .impl, s, g, "L436-L461", [], "Sources expand in order."⟩,
    ⟨``media_ends_import_section, .impl, s, g, "L463-L551", [], "@media ends the import section."⟩,
    ⟨``matching_media_flattened, .impl, s, g, "L463-L551", [], "Matching @media blocks are flattened."⟩,
    ⟨``charset_not_emitted, .impl, s, g, "L463-L551", [], "@charset is not emitted."⟩,
    ⟨``leading_imports_inlined, .impl, s, g, "L463-L551", ["styling.ReferencingExternalStyleSheets"], "Leading imports are inlined."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssRuleApplication
