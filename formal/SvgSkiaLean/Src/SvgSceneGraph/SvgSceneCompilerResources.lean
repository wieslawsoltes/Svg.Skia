import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs — resource keys, retained visual state, parsing

  * Paint servers: only gradients/patterns are resources; deferred references look like `#id`/`url(`;
    conditional processing (SVG 1.1 §5.8) filters referenced elements. Resource keys: clip paths
    apply to graphics and containers, masks and filters to visual elements.
  * Retained visual state: `display:none`, `visibility`, `pointer-events`, `cursor` (not `inherit`),
    `mix-blend-mode` (the 15 separable/non-separable modes), `isolation: isolate` on containers, and
    `enable-background: new [x y w h]` (SVG 1.1 §15.13; negative sizes invalid).
  * Cascaded values: blank/`initial`/`unset`/invalid/initial declare nothing; `inherit` uses the
    computed value. `PruneCompilationRoots`: nested and duplicate roots are dropped.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerResources

/-! ## Paint servers and references -/

inductive Paint | none | inherit | notSet | colour | context | gradient | pattern | deferred (looksLikeReference : Bool) | other
  deriving DecidableEq, Repr

/-- `MayResolvePaintServerResource`. -/
def mayResolve : Paint → Bool
  | .none | .inherit | .notSet | .colour | .context => false
  | .deferred r => r
  | _ => true

/-- `IsPaintServerResource`. -/
def isResource : Paint → Bool | .gradient | .pattern => true | _ => false

theorem colours_not_resources : mayResolve .colour = false ∧ mayResolve .none = false ∧ mayResolve .context = false := ⟨rfl, rfl, rfl⟩

theorem deferred_keyword_not_resource : mayResolve (.deferred false) = false := rfl

/-- `GetResolvedPaintServerElement`: a resource that passes conditional processing. -/
def resolvedServer (p : Paint) (resolved : Paint) (passes : Bool) : Bool :=
  mayResolve p && isResource resolved && passes

theorem failing_condition_unresolved (p r : Paint) : resolvedServer p r false = false := by simp [resolvedServer]

theorem gradient_resolves : resolvedServer .gradient .gradient true = true := rfl

/-- `IsDeferredPaintServerReference`: `#id` or `url(` after trimming (case-insensitive `url(`). -/
def looksLikeReference (trimmed : List Char) : Bool :=
  match trimmed with
  | '#' :: _ => true
  | c1 :: c2 :: c3 :: '(' :: _ => (c1.toLower == 'u' && c2.toLower == 'r' && c3.toLower == 'l')
  | _ => false

theorem hash_reference : looksLikeReference "#g".toList = true := rfl
theorem url_reference_case_insensitive : looksLikeReference "URL(#g)".toList = true := by decide

theorem keyword_not_reference : looksLikeReference "red".toList = false := by decide

/-- `ResolveReference`: missing URIs and conditionally excluded targets resolve to nothing. -/
def resolveReference {E : Type} (uri : Option Nat) (lookup : Nat → Option E) (passes : E → Bool) : Option E :=
  match uri with
  | none => none
  | some u => match lookup u with | some e => if passes e then some e else none | none => none

theorem no_uri_no_reference {E : Type} (l : Nat → Option E) (p : E → Bool) : resolveReference none l p = none := rfl

theorem excluded_reference_dropped {E : Type} (u : Nat) (e : E) (l : Nat → Option E) (p : E → Bool)
    (hl : l u = some e) (hp : p e = false) : resolveReference (some u) l p = none := by
  simp [resolveReference, hl, hp]

/-- `TryGetResourceKey` / `TryGetMaskResourceKey`: a key exists only for a resolved target. -/
def resourceKey {E : Type} (target : Option E) (key : E → Option String) : Option String := target.bind key

theorem unresolved_no_key {E : Type} (k : E → Option String) : resourceKey none k = none := rfl

/-! ## Resource keys per element kind -/

inductive Kind | visual | container | mask | other
  deriving DecidableEq, Repr

/-- `IsClipPathApplicableElement`. -/
def clipApplies : Kind → Bool | .visual | .container => true | _ => false

/-- `AssignRetainedResourceKeys`: which keys an element kind may carry (clip, mask, filter). -/
def keyKinds (k : Kind) : Bool × Bool × Bool :=
  match k with
  | .visual => (true, true, true)
  | .container => (true, false, false)
  | .mask => (false, true, false)
  | .other => (false, false, false)

theorem mask_has_no_filter_key : (keyKinds .mask).2.2 = false := rfl

theorem visual_has_all_keys : keyKinds .visual = (true, true, true) := rfl

theorem clip_key_iff_applicable (k : Kind) : (keyKinds k).1 = clipApplies k := by cases k <;> rfl

/-- Context-aware overload: a key is looked up only when the document may declare that resource. -/
def gatedKey (mayDeclare : Bool) (key : Option String) : Option String := if mayDeclare then key else none

theorem undeclared_resource_skipped (k : Option String) : gatedKey false k = none := rfl

/-! ## Retained visual state -/

/-- `display="none"` detection is trimmed and case-insensitive (normalised input here). -/
def displayNone (normalized : Option String) : Bool := normalized == some "none"

theorem display_none_detected : displayNone (some "none") = true := rfl

theorem display_inline_shown : displayNone (some "inline") = false := rfl

/-- `TryGetCursorAttribute`: blank or `inherit` cursors are not retained. -/
def cursor (trimmed : Option String) (isInherit : Bool) : Option String :=
  match trimmed with | some c => if isInherit || c.isEmpty then none else some c | none => none

theorem inherit_cursor_dropped (c : String) : cursor (some c) true = none := by simp [cursor]

/-- `TryParseMixBlendMode`: every CSS blend mode except `normal` maps to a Skia blend mode. -/
inductive Blend | normal | multiply | screen | overlay | darken | lighten | colorDodge | colorBurn | hardLight
  | softLight | difference | exclusion | hue | saturation | color | luminosity
  deriving DecidableEq, Repr

def blendCode : Blend → Option Nat
  | .normal => none
  | .multiply => some 24 | .screen => some 14 | .overlay => some 15 | .darken => some 16
  | .lighten => some 17 | .colorDodge => some 18 | .colorBurn => some 19 | .hardLight => some 20
  | .softLight => some 21 | .difference => some 22 | .exclusion => some 23 | .hue => some 25
  | .saturation => some 26 | .color => some 27 | .luminosity => some 28

theorem normal_blend_not_layered : blendCode .normal = none := rfl

theorem blend_codes_injective (a b : Blend) (n : Nat) (ha : blendCode a = some n) (hb : blendCode b = some n) : a = b := by
  cases a <;> cases b <;> simp_all [blendCode] <;> omega

/-- `TryParseIsolation`: only an explicit `isolate` on a container creates an isolation group. -/
def isolationGroup (isContainer : Bool) (value : Option String) : Bool := isContainer && value == some "isolate"

theorem auto_isolation_no_group (c : Bool) : isolationGroup c (some "auto") = false := by cases c <;> rfl

theorem graphic_never_isolated (v : Option String) : isolationGroup false v = false := rfl

/-- `TryGetDeclaredComputedStyleValue` / `IsInitialComputedStyleValue`. -/
inductive Decl | blank | inherit (computed : Option String) | initial | unset | value (v : String) (valid : Bool)

def declared (initialValue : Option String) : Decl → Option String
  | .blank | .initial | .unset => none
  | .inherit c => c.bind fun v => if some v = initialValue then none else some v
  | .value v valid => if !valid || some v = initialValue then none else some v

theorem initial_keywords_declare_nothing (i : Option String) :
    declared i .initial = none ∧ declared i .unset = none ∧ declared i .blank = none := ⟨rfl, rfl, rfl⟩

theorem invalid_value_declares_nothing (i : Option String) (v : String) : declared i (.value v false) = none := by
  simp [declared]

theorem initial_value_declares_nothing (v : String) : declared (some v) (.value v true) = none := by simp [declared]

/-! ## Reference URIs and trimming -/

/-- `TryGetTrimmedRange`: the range of the trimmed string; empty when all white space. -/
def trimmedRange (s : List Char) : Option (Nat × Nat) :=
  let lead := (s.takeWhile Char.isWhitespace).length
  let rest := s.drop lead
  let trail := (rest.reverse.takeWhile Char.isWhitespace).length
  if rest.length - trail = 0 then none else some (lead, rest.length - trail)

theorem blank_has_no_range : trimmedRange "   ".toList = none := by decide

theorem trimmed_range_example : trimmedRange "  #a ".toList = some (2, 2) := by decide

/-- `StartsWithRange`: the range is long enough and starts with the expected text. -/
def startsWith (s : List Char) (expected : List Char) : Bool := expected.isPrefixOf (s.map Char.toLower)

theorem url_prefix_detected : startsWith "url(#c)".toList "url(".toList = true := by decide

/-- `GetClipPathReferenceUri` / `GetReferenceUri`: only `url(…)` / `#id` references count. -/
def clipReference (trimmed : List Char) : Bool := looksLikeReference trimmed

theorem clip_none_no_reference : clipReference "none".toList = false := by decide

/-! ## enable-background -/

inductive EnableBackground | accumulate | new_ | newRect (x y w h : Int) | invalid
  deriving DecidableEq, Repr

/-- `TryParseEnableBackground` after parsing: negative sizes are invalid; `accumulate` creates no layer. -/
def backgroundLayer : EnableBackground → Option (Option (Int × Int × Int × Int))
  | .new_ => some none
  | .newRect x y w h => if w < 0 ∨ h < 0 then none else some (some (x, y, w, h))
  | _ => none

theorem accumulate_no_layer : backgroundLayer .accumulate = none := rfl
theorem new_without_rect_layer : backgroundLayer .new_ = some none := rfl

theorem negative_background_rect_invalid (x y w h : Int) (hw : w < 0) : backgroundLayer (.newRect x y w h) = none := by
  simp [backgroundLayer]; omega

/-- `IsFinite`: the parsed numbers must be finite (modelled as an option). -/
def finite (v : Option Int) : Bool := v.isSome

theorem nan_not_finite : finite none = false := rfl

/-! ## Compilation roots -/

/-- `GetDepth`: the number of ancestors. -/
def depth (ancestors : List String) : Nat := ancestors.length

theorem root_depth_zero : depth [] = 0 := rfl

/-- `PruneCompilationRoots` on `(key, ancestorRootKeys)` sorted by depth: a root is kept unless an
    ancestor root or an equal key was already selected. -/
def prune : List (String × List String) → List String → List String
  | [], selected => selected.reverse
  | (k, anc) :: rest, selected =>
    if anc.any (selected.contains ·) || selected.contains k || k.isEmpty then prune rest selected
    else prune rest (k :: selected)

theorem nested_root_pruned : prune [("a", []), ("b", ["a"])] [] = ["a"] := by decide

theorem sibling_roots_kept : prune [("a", []), ("b", [])] [] = ["a", "b"] := by decide

theorem duplicate_root_pruned : prune [("a", []), ("a", [])] [] = ["a"] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs"
  [ ⟨``failing_condition_unresolved, .impl, s, f, "L17-L33", ["struct.ConditionalProcessing"],
      "Paint servers that fail conditional processing are not resources."⟩,
    ⟨``gradient_resolves, .impl, s, f, "L17-L33", ["pservers.Introduction"],
      "Gradients are paint-server resources."⟩,
    ⟨``colours_not_resources, .impl, s, f, "L35-L49", ["painting.SpecifyingPaint"],
      "Colours, none and context paint are not resources."⟩,
    ⟨``deferred_keyword_not_resource, .impl, s, f, "L35-L49", [],
      "Deferred non-reference paints are not resources."⟩,
    ⟨``hash_reference, .impl, s, f, "L56-L67", ["painting.SpecifyingPaint"],
      "#id is a paint reference."⟩,
    ⟨``url_reference_case_insensitive, .impl, s, f, "L56-L67", ["painting.SpecifyingPaint"],
      "url( is recognised case-insensitively."⟩,
    ⟨``keyword_not_reference, .impl, s, f, "L56-L67", [],
      "Colour keywords are not references."⟩,
    ⟨``no_uri_no_reference, .impl, s, f, "L74-L97", ["linking.IRIReference"],
      "A missing URI references nothing."⟩,
    ⟨``excluded_reference_dropped, .impl, s, f, "L74-L97", ["struct.ConditionalProcessing"],
      "Conditionally excluded targets are not referenced."⟩,
    ⟨``unresolved_no_key, .impl, s, f, "L99-L102", [],
      "Unresolved references have no resource key."⟩,
    ⟨``mask_has_no_filter_key, .impl, s, f, "L145-L170", ["masking.Masking"],
      "A mask element carries no filter key."⟩,
    ⟨``visual_has_all_keys, .impl, s, f, "L145-L170", [],
      "Visual elements carry clip, mask and filter keys."⟩,
    ⟨``clip_key_iff_applicable, .impl, s, f, "L410-L413", ["masking.EstablishingANewClippingPath"],
      "Clip keys exist exactly for clip-applicable elements."⟩,
    ⟨``undeclared_resource_skipped, .perf, s, f, "L172-L212", [],
      "Resource lookups are skipped when the document declares none."⟩,
    ⟨``display_none_detected, .impl, s, f, "L214-L271", ["property.display"],
      "display:none is retained on the node."⟩,
    ⟨``display_inline_shown, .impl, s, f, "L214-L271", ["property.display"],
      "Other display values keep the node displayed."⟩,
    ⟨``auto_isolation_no_group, .impl, s, f, "L273-L278", [],
      "isolation:auto creates no isolation group."⟩,
    ⟨``graphic_never_isolated, .impl, s, f, "L273-L278", [],
      "Only containers can be isolation groups."⟩,
    ⟨``normal_blend_not_layered, .impl, s, f, "L280-L339", [],
      "mix-blend-mode:normal needs no blend layer."⟩,
    ⟨``blend_codes_injective, .impl, s, f, "L280-L339", [],
      "Each blend mode maps to a distinct Skia blend mode."⟩,
    ⟨``initial_keywords_declare_nothing, .impl, s, f, "L341-L378", ["styling.Inheritance"],
      "initial/unset/blank declare nothing."⟩,
    ⟨``invalid_value_declares_nothing, .impl, s, f, "L341-L378", ["styling.Inheritance"],
      "Invalid values declare nothing."⟩,
    ⟨``initial_value_declares_nothing, .impl, s, f, "L380-L384", [],
      "Initial values need no retained state."⟩,
    ⟨``clip_none_no_reference, .impl, s, f, "L391-L408", ["masking.EstablishingANewClippingPath"],
      "clip-path:none references nothing."⟩,
    ⟨``url_prefix_detected, .impl, s, f, "L446-L450", [],
      "url( prefixes are detected."⟩,
    ⟨``blank_has_no_range, .impl, s, f, "L427-L444", [],
      "Blank values have no trimmed range."⟩,
    ⟨``trimmed_range_example, .impl, s, f, "L427-L444", [],
      "The trimmed range skips leading and trailing white space."⟩,
    ⟨``inherit_cursor_dropped, .impl, s, f, "L452-L469", ["interact.CursorProperty"],
      "cursor:inherit is not retained on the node."⟩,
    ⟨``accumulate_no_layer, .impl, s, f, "L471-L529", ["filters.AccessingBackgroundImage"],
      "enable-background:accumulate creates no background layer."⟩,
    ⟨``new_without_rect_layer, .impl, s, f, "L471-L529", ["filters.AccessingBackgroundImage"],
      "enable-background:new creates an unclipped background layer."⟩,
    ⟨``negative_background_rect_invalid, .impl, s, f, "L471-L529", ["filters.AccessingBackgroundImage"],
      "Negative enable-background sizes are invalid."⟩,
    ⟨``nan_not_finite, .impl, s, f, "L531-L532", [],
      "Non-finite numbers are rejected."⟩,
    ⟨``nested_root_pruned, .perf, s, f, "L534-L573", [],
      "Compilation roots nested in a selected root are pruned."⟩,
    ⟨``sibling_roots_kept, .impl, s, f, "L534-L573", [],
      "Sibling compilation roots are kept."⟩,
    ⟨``duplicate_root_pruned, .perf, s, f, "L534-L573", [],
      "Duplicate compilation roots are compiled once."⟩,
    ⟨``root_depth_zero, .impl, s, f, "L575-L584", [],
      "A root node has depth 0."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerResources
