import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — element cascade lookups and feature flags

  * Own cascaded values: the winning style rule (exact name, then case-insensitive), then the
    attribute, then custom attributes; CSS-only and presentation-only variants (SVG 1.1 §6.4:
    presentation attributes have the lowest specificity).
  * Feature flags are conservative summaries used to skip work: a flag is raised only for a
    requested feature whose declaration could change rendering (not blank, `initial`, `unset` or
    the initial value); subtree flags are the union over the subtree (with early exit), always a
    subset of the requested flags. Unknown documents report every feature as possible.
  * Document computed-style caches, with a separate cache inside temporary-parent scopes.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascade

/-! ## Own cascaded values -/

/-- `TryGetOwnCascadedStyleValue`: exact rule, case-insensitive rule, attribute, custom attribute. -/
def ownValue (exact ci attr custom : Option String) : Option String := exact <|> ci <|> attr <|> custom

theorem style_rule_beats_attribute (v : String) (c a u : Option String) : ownValue (some v) c a u = some v := rfl

theorem attribute_beats_custom (a u : String) : ownValue none none (some a) (some u) = some a := rfl

/-- `TryGetOwnCascadedStyleDeclarationValue`: rules only, attributes ignored. -/
def declarationValue (exact ci : Option String) : Option String := exact <|> ci

theorem attribute_not_declaration : declarationValue none none = none := rfl

/-- `TryGetHighestCssDeclaration` over rules sorted by specificity (highest last): the highest rule
    that is not the presentation attribute. -/
def highestCss (presentationKey : Int) (rules : List (Int × String)) : Option String :=
  (rules.reverse.find? (·.1 != presentationKey)).map (·.2)

theorem presentation_only_no_css : highestCss 0 [(0, "red")] = none := by decide

theorem highest_css_wins : highestCss 0 [(0, "red"), (10, "blue"), (100, "green")] = some "green" := by decide

/-- `TryGetOwnCascadedCssDeclarationValue`. -/
def cssDeclaration (presentationKey : Int) (exact ci : Option (List (Int × String))) : Option String :=
  (exact.bind (highestCss presentationKey)) <|> (ci.bind (highestCss presentationKey))

theorem css_declaration_skips_presentation : cssDeclaration 0 (some [(0, "red")]) none = none := by decide

/-- `TryGetOwnPresentationStyleValue`: the presentation-attribute rule only. -/
def presentationValue (presentationKey : Int) (rules : List (Int × String)) : Option String := rules.lookup presentationKey

theorem presentation_value_found : presentationValue 0 [(0, "red"), (10, "blue")] = some "red" := by decide

/-! ## Candidate predicates (normalised, lower-cased values) -/

/-- `IsDeclaredComputedStyleFeatureCandidate`. -/
def featureCandidate (v initial : String) : Bool := !v.isEmpty && v != "initial" && v != "unset" && v != initial

theorem initial_value_not_candidate : featureCandidate "normal" "normal" = false := by decide
theorem inherit_is_candidate : featureCandidate "inherit" "normal" = true := by decide

/-- `IsMarkerReferenceDeclarationCandidateValue`. -/
def markerCandidate (v : String) : Bool := !v.isEmpty && !(["none", "initial", "inherit", "unset"].contains v)

theorem marker_none_not_candidate : markerCandidate "none" = false := by decide
theorem marker_url_candidate : markerCandidate "url(#m)" = true := by decide

/-- `IsCursorDeclarationCandidateValue`. -/
def cursorCandidate (v : String) : Bool := !v.isEmpty && v != "inherit"

theorem cursor_inherit_not_candidate : cursorCandidate "inherit" = false := by decide

/-- `IsEnableBackgroundDeclarationCandidateValue`: `new` optionally followed by a separator. -/
def enableBackgroundCandidate (v : List Char) : Bool :=
  "new".toList.isPrefixOf v && (v.length == 3 || (v.getD 3 'x').isWhitespace || v.getD 3 'x' == ',')

theorem new_candidate : enableBackgroundCandidate "new".toList = true := by decide
theorem new_rect_candidate : enableBackgroundCandidate "new 0 0 1 1".toList = true := by decide
theorem newer_not_candidate : enableBackgroundCandidate "newer".toList = false := by decide
theorem accumulate_not_candidate : enableBackgroundCandidate "accumulate".toList = false := by decide

/-- `IsMarkerReferenceProperty` / `IsGeometryLengthCssProperty` / `IsTextOpenTypeFeatureProperty`. -/
def markerProperty (n : String) : Bool := ["marker", "marker-start", "marker-mid", "marker-end"].contains n

def geometryProperty (n : String) : Bool := ["x", "y", "width", "height", "rx", "ry", "cx", "cy", "r"].contains n

def openTypeInitial (n : String) : Option String :=
  if n = "font-feature-settings" ∨ n = "font-variant-ligatures" then some "normal"
  else if n = "font-kerning" then some "auto" else none

theorem marker_shorthand_property : markerProperty "marker" = true := by decide
theorem fill_not_marker_property : markerProperty "fill" = false := by decide
theorem width_geometry_property : geometryProperty "width" = true := by decide
theorem kerning_initial_auto : openTypeInitial "font-kerning" = some "auto" := by decide
theorem fill_not_open_type : openTypeInitial "fill" = none := by decide

/-! ## Feature flags -/

abbrev Flags := Nat → Bool

def inter (a b : Flags) : Flags := fun f => a f && b f
def union (a b : Flags) : Flags := fun f => a f || b f
def subset (a b : Flags) : Prop := ∀ f, a f = true → b f = true

/-- `GetOwnCascadedStyleFeatureFlags` / `AddCascadedStyleFeatureFlag`: raised flags are requested
    ones whose declaration is a candidate. -/
def ownFlags (requested candidate : Flags) : Flags := inter requested candidate

theorem own_flags_requested (r c : Flags) : subset (ownFlags r c) r := by
  intro f h; simp [ownFlags, inter] at h; exact h.1

theorem nothing_requested_nothing_raised (c : Flags) (f : Nat) : ownFlags (fun _ => false) c f = false := rfl

/-- `GetSubtreeCascadedStyleFeatureFlags` / `GetSubtreeConditionalProcessingFeatureFlags`: union over
    children, each asked only for the flags still missing. -/
def subtreeFlags (requested : Flags) (own : Flags) (children : List Flags) : Flags :=
  children.foldl (fun acc c => union acc (inter (fun f => requested f && !acc f) c)) (inter requested own)

theorem subtree_flags_requested (r o : Flags) (cs : List Flags) : subset (subtreeFlags r o cs) r := by
  unfold subtreeFlags
  suffices ∀ acc, subset acc r → subset (cs.foldl (fun acc c => union acc (inter (fun f => r f && !acc f) c)) acc) r by
    exact this _ (by intro f h; simp [inter] at h; exact h.1)
  induction cs with
  | nil => intro acc h; simpa using h
  | cons c cs ih =>
    intro acc h; simp only [List.foldl_cons]; apply ih
    intro f hf; simp [union, inter] at hf
    rcases hf with hf | hf
    · exact h f hf
    · exact hf.1.1

theorem own_flags_in_subtree (r o : Flags) (cs : List Flags) : subset (inter r o) (subtreeFlags r o cs) := by
  unfold subtreeFlags
  suffices ∀ acc, subset (inter r o) acc → subset (inter r o) (cs.foldl (fun acc c => union acc (inter (fun f => r f && !acc f) c)) acc) by
    exact this _ (fun _ h => h)
  induction cs with
  | nil => intro acc h; simpa using h
  | cons c cs ih =>
    intro acc h; simp only [List.foldl_cons]; apply ih
    intro f hf; simp [union, h f hf]

/-- `GetOwnConditionalProcessingFeatureFlags`: requested conditional attributes that are present. -/
def conditionalFlags (requested present : Flags) : Flags := inter requested present

theorem conditional_flags_requested (r p : Flags) : subset (conditionalFlags r p) r := own_flags_requested r p

/-- `AddStyleRulesFeatureFlag` / `AddAttributeFeatureFlag` / `AddCustomAttributeFeatureFlag`:
    an absent declaration raises nothing. -/
def addFlag (flags : Flags) (declared : Option Bool) (f : Nat) : Flags :=
  match declared with
  | some true => fun g => flags g || g == f
  | _ => flags

theorem absent_declaration_no_flag (fl : Flags) (f : Nat) : addFlag fl none f = fl := rfl

/-- `AddGeometryLengthCssFeatureFlag`: an already raised flag is kept without rescanning. -/
def addGeometry (requested already found : Bool) : Bool := already || (requested && found)

theorem geometry_flag_sticky (r f : Bool) : addGeometry r true f = true := rfl

/-- `MayHaveGeometryLengthCssDeclarations` / `MayHaveTextOpenTypeDeclarations`: without a document
    everything is possible. -/
def mayHave (document : Option Bool) : Bool := document.getD true

theorem detached_may_have : mayHave none = true := rfl

/-- `SvgDocument.GetCascadedStyleFeatureFlags`: cached subtree flags masked by the request. -/
theorem document_flags_requested (r cached : Flags) : subset (inter cached r) r := by
  intro f h; simp [inter] at h; exact h.2

/-- `ConvertAttributeValueToStyleText`: enum attributes serialise through `ToCssText`, others via `ToString`. -/
inductive Attr | paintOrder | whiteSpace | isolation | blend | other
  deriving DecidableEq, Repr

def usesCssText : Attr → Bool | .other => false | _ => true

theorem enum_attributes_css_text : [Attr.paintOrder, .whiteSpace, .isolation, .blend].all usesCssText = true := rfl

/-! ## Document computed-style caches -/

/-- `GetComputedStyle`: temporary-parent scopes use their own (discardable) cache. -/
def cacheFor (scopeDepth : Nat) : Bool := scopeDepth > 0

theorem temporary_scope_separate_cache (d : Nat) (h : 0 < d) : cacheFor d = true := by simp [cacheFor, h]

/-- `EndComputedStyleTemporaryParentScope`: the depth never goes below zero. -/
def endScope (depth : Nat) : Nat := depth - 1

theorem end_scope_floor : endScope 0 = 0 := rfl

/-- `SvgComputedStyleTemporaryParentScope.Dispose` ends the scope once. -/
def disposeScope (alive : Bool) (depth : Nat) : Bool × Nat := if alive then (false, endScope depth) else (false, depth)

theorem dispose_twice_once (d : Nat) : disposeScope (disposeScope true d).1 (disposeScope true d).2 = (false, endScope d) := rfl

/-- `ComputedStyle.get`: detached elements get a fresh, private snapshot. -/
def snapshotSource (hasDocument : Bool) : Bool := hasDocument

theorem detached_private_snapshot : snapshotSource false = false := rfl

theorem dispose_scope_once (d : Nat) : (disposeScope false d).2 = d := rfl

theorem document_may_have_reports (b : Bool) : mayHave (some b) = b := rfl

theorem conditional_subtree_requested (r o : Flags) (cs : List Flags) : subset (subtreeFlags r o cs) r :=
  subtree_flags_requested r o cs

theorem attribute_flag_raised (fl : Flags) (f : Nat) : addFlag fl (some true) f f = true := by simp [addFlag]

theorem non_candidate_attribute_no_flag (fl : Flags) (f : Nat) : addFlag fl (some false) f = fl := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.cs"
  [ ⟨``detached_private_snapshot, .impl, s, f, "L926-L929", [], "Detached elements use a private computed-style snapshot."⟩,
    ⟨``detached_may_have, .impl, s, f, "L931-L938", [], "Without a document geometry CSS is assumed possible."⟩,
    ⟨``document_may_have_reports, .impl, s, f, "L940-L947", [], "With a document the cached OpenType flag decides."⟩,
    ⟨``style_rule_beats_attribute, .impl, s, f, "L949-L983", ["styling.UsingPresentationAttributes"], "Style rules beat presentation attributes."⟩,
    ⟨``attribute_beats_custom, .impl, s, f, "L949-L983", [], "Attributes beat custom attributes."⟩,
    ⟨``attribute_not_declaration, .impl, s, f, "L985-L1005", [], "Declaration lookups ignore attributes."⟩,
    ⟨``css_declaration_skips_presentation, .impl, s, f, "L1007-L1025", ["styling.UsingPresentationAttributes"], "CSS lookups skip the presentation rule."⟩,
    ⟨``presentation_value_found, .impl, s, f, "L1027-L1050", [], "The presentation rule is found by its specificity key."⟩,
    ⟨``presentation_only_no_css, .impl, s, f, "L1052-L1065", [], "Only presentation rules means no CSS declaration."⟩,
    ⟨``highest_css_wins, .impl, s, f, "L1052-L1065", ["styling.Inheritance"], "The highest-specificity CSS rule wins."⟩,
    ⟨``own_flags_requested, .perf, s, f, "L1067-L1263", [], "Own feature flags are a subset of the requested flags."⟩,
    ⟨``nothing_requested_nothing_raised, .perf, s, f, "L1265-L1293", [], "Nothing requested, nothing raised."⟩,
    ⟨``subtree_flags_requested, .perf, s, f, "L1295-L1320", [], "Subtree flags are a subset of the requested flags."⟩,
    ⟨``own_flags_in_subtree, .impl, s, f, "L1295-L1320", [], "Own flags are included in the subtree flags."⟩,
    ⟨``conditional_flags_requested, .impl, s, f, "L1322-L1351", ["struct.ConditionalProcessing"], "Conditional flags are requested attributes that are present."⟩,
    ⟨``conditional_subtree_requested, .impl, s, f, "L1353-L1378", ["struct.ConditionalProcessing"], "Subtree conditional flags are a subset of the request."⟩,
    ⟨``absent_declaration_no_flag, .impl, s, f, "L1380-L1388", [], "Absent style rules raise no flag."⟩,
    ⟨``geometry_flag_sticky, .perf, s, f, "L1390-L1411", [], "A raised geometry flag skips rescanning."⟩,
    ⟨``attribute_flag_raised, .impl, s, f, "L1413-L1421", [], "Candidate attribute declarations raise their flag."⟩,
    ⟨``non_candidate_attribute_no_flag, .impl, s, f, "L1423-L1431", [], "Non-candidate custom attributes raise nothing."⟩,
    ⟨``initial_value_not_candidate, .perf, s, f, "L1433-L1512", [], "Initial values raise no feature flag."⟩,
    ⟨``kerning_initial_auto, .impl, s, f, "L1514-L1531", [], "font-kerning's initial value is auto."⟩,
    ⟨``fill_not_open_type, .impl, s, f, "L1514-L1531", [], "fill is not an OpenType feature property."⟩,
    ⟨``cursor_inherit_not_candidate, .impl, s, f, "L1533-L1538", [], "cursor:inherit raises no cursor flag."⟩,
    ⟨``new_rect_candidate, .impl, s, f, "L1540-L1547", ["filters.AccessingBackgroundImage"], "enable-background:new x y w h is a candidate."⟩,
    ⟨``newer_not_candidate, .impl, s, f, "L1540-L1547", [], "Words starting with new are not candidates."⟩,
    ⟨``marker_shorthand_property, .impl, s, f, "L1563-L1569", ["property.marker"], "marker is a marker reference property."⟩,
    ⟨``width_geometry_property, .impl, s, f, "L1571-L1586", [], "width is a geometry length property."⟩,
    ⟨``marker_none_not_candidate, .impl, s, f, "L1588-L1596", [], "marker:none is not a marker reference."⟩,
    ⟨``inherit_is_candidate, .impl, s, f, "L1598-L1605", [], "inherit may change rendering and is a candidate."⟩,
    ⟨``enum_attributes_css_text, .impl, s, f, "L1607-L1622", [], "Enum attributes serialise through ToCssText."⟩,
    ⟨``temporary_scope_separate_cache, .impl, s, f, "L1634-L1644", [], "Temporary-parent scopes use a separate cache."⟩,
    ⟨``document_flags_requested, .perf, s, f, "L1662-L1684", [], "Document feature flags are masked by the request."⟩,
    ⟨``end_scope_floor, .impl, s, f, "L1692-L1700", [], "Scope depth never becomes negative."⟩,
    ⟨``dispose_scope_once, .impl, s, f, "L1711-L1721", [], "Disposing an ended scope changes nothing."⟩,
    ⟨``dispose_twice_once, .impl, s, f, "L1711-L1721", [], "Disposing a scope twice ends it once."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleCascade
