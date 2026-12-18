import SvgSkiaLean.Core.LawEntry

/-!
  # Scene compiler helpers in the split part files

  * `SvgSceneClipCompiler.ToFillRule` / `TryConsumePathFillRule` (Part01): `clip-rule`
    resolution and the CSS `path(evenodd, …)` fill-rule prefix (SVG 1.1 §14.3.5).
  * `SvgSceneCompiler.AddInitialAddressKeyCapacity` / `PushDocumentFonts` (Part01): saturating,
    overflow-safe cache pre-sizing, and font scoping only when a document and a font loader exist.
  * `SvgSceneCompiler.CreateLocalCullRect` / `CreateLocalMaskClip` (Part09).
  * `SvgSceneDocument.CompilationRootKeySet` (Part03) and `ApplyMutation*` (base file).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerHelpers

/-! ## Clip rules -/

inductive Rule | nonZero | evenOdd
  deriving DecidableEq, Repr

/-- `ToFillRule`: the child's own explicit `clip-rule`, else the `<clipPath>`'s, else the
    child's inherited value. -/
def toFillRule (own clipPathRule : Option Rule) (elementRule : Rule) : Rule :=
  if (own.orElse fun _ => clipPathRule).getD elementRule = .evenOdd then .evenOdd else .nonZero

theorem clip_path_rule_overrides (r e : Rule) : toFillRule none (some r) e = r := by
  cases r <;> rfl

theorem element_rule_default (e : Rule) : toFillRule none none e = e := by
  cases e <;> rfl

/-- `TryConsumePathFillRule(ref string, out rule)`: try the `evenodd` prefix first, then `nonzero`;
    `consume kw` is the keyword-specific overload (remaining data on success). -/
def consumeFillRule (consume : String → Option String) : Option (Rule × String) :=
  match consume "evenodd" with
  | some rest => some (.evenOdd, rest)
  | none => (consume "nonzero").map (fun rest => (.nonZero, rest))

theorem consume_prefers_evenodd (consume : String → Option String) (rest : String)
    (h : consume "evenodd" = some rest) : consumeFillRule consume = some (.evenOdd, rest) := by
  simp [consumeFillRule, h]

theorem consume_none_keeps_data (consume : String → Option String)
    (h1 : consume "evenodd" = none) (h2 : consume "nonzero" = none) : consumeFillRule consume = none := by
  simp [consumeFillRule, h1, h2]

/-! ## Compiler -/

/-- `PushDocumentFonts`: a scope is pushed only with a document and a font-capable loader. -/
def pushFonts (hasDocument loaderIsFontLoader : Bool) : Bool := hasDocument && loaderIsFontLoader

theorem fonts_need_document_and_loader (d l : Bool) : pushFonts d l = true ↔ d = true ∧ l = true := by
  simp [pushFonts]

/-- `AddInitialAddressKeyCapacity` with cap `maxCap` (16 Ki in the code). Additions are modelled
    as `Int` so the `addition <= 0` guard is visible; overflow is subsumed by the cap check. -/
def addCapacity (maxCap capacity : Nat) (addition : Int) : Nat :=
  if addition ≤ 0 ∨ maxCap ≤ capacity then capacity
  else if capacity + addition.toNat > maxCap then maxCap else capacity + addition.toNat

theorem add_capacity_bounded (maxCap c : Nat) (a : Int) (h : c ≤ maxCap) : addCapacity maxCap c a ≤ maxCap := by
  unfold addCapacity; split <;> (try split) <;> omega

theorem add_capacity_never_shrinks (maxCap c : Nat) (a : Int) : c ≤ addCapacity maxCap c a := by
  unfold addCapacity; split <;> (try split) <;> omega

theorem add_capacity_nonpositive_noop (maxCap c : Nat) (a : Int) (h : a ≤ 0) : addCapacity maxCap c a = c := by
  simp [addCapacity, h]

theorem add_capacity_exact_below_cap (maxCap c : Nat) (a : Int) (h0 : 0 < a) (h : c + a.toNat ≤ maxCap) (hc : c < maxCap) :
    addCapacity maxCap c a = c + a.toNat := by
  unfold addCapacity; split <;> (try split) <;> omega

/-- `CreateLocalCullRect`: an origin-anchored rect `(0, 0, |left| + w, |top| + h)`; empty stays empty. -/
def cullSize (left top width height : Int) (empty : Bool) : Int × Int :=
  if empty then (0, 0) else ((if left < 0 then -left else left) + width, (if top < 0 then -top else top) + height)

/-- The local cull rect reaches at least the bounds' far corner. -/
theorem cull_contains_bounds (l t w h : Int) :
    l + w ≤ (cullSize l t w h false).1 ∧ t + h ≤ (cullSize l t w h false).2 := by
  simp only [cullSize, Bool.false_eq_true, ite_false]; constructor <;> split <;> omega

theorem cull_empty (l t w h : Int) : cullSize l t w h true = (0, 0) := rfl

/-- `CreateLocalMaskClip`: identity keeps the rect; an invertible transform maps it back through
    the inverse; a singular one keeps it. -/
def localMaskClip {R : Type} (isIdentity : Bool) (inverse : Option (R → R)) (r : R) : R :=
  if isIdentity then r else match inverse with | some f => f r | none => r

theorem identity_mask_clip {R : Type} (inv : Option (R → R)) (r : R) : localMaskClip true inv r = r := rfl

theorem singular_mask_clip {R : Type} (b : Bool) (r : R) : localMaskClip b none r = r := by
  cases b <;> rfl

/-! ## Scene document -/

/-- `CompilationRootKeySet`: two inline slots plus an overflow array prefix. -/
structure KeySet where
  first : Option String
  second : Option String
  additional : List String

def KeySet.count (k : KeySet) : Nat :=
  (if k.first.isSome then 1 else 0) + (if k.second.isSome then 1 else 0) + k.additional.length

/-- `GetEnumerator`: first, second, then the used overflow prefix. -/
def KeySet.toList (k : KeySet) : List String := k.first.toList ++ k.second.toList ++ k.additional

/-- `Count` equals the number of enumerated keys. -/
theorem count_matches_enumeration (k : KeySet) : k.count = k.toList.length := by
  rcases k with ⟨f, s, a⟩
  cases f <;> cases s <;> simp [KeySet.count, KeySet.toList] <;> omega

/-- `ApplyMutation(addressKey)` / `ApplyMutationById`: an unresolved target yields
    `(false, 0, 0)` and never reaches the element overload. -/
def applyMutation {E : Type} (resolved : Option E) (apply : E → Bool × Nat × Nat) : Bool × Nat × Nat :=
  match resolved with | some e => apply e | none => (false, 0, 0)

theorem unresolved_mutation_noop {E : Type} (f : E → Bool × Nat × Nat) : applyMutation none f = (false, 0, 0) := rfl

theorem resolved_mutation_delegates {E : Type} (e : E) (f : E → Bool × Nat × Nat) : applyMutation (some e) f = f e := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler"
  [ ⟨``clip_path_rule_overrides, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs", "L617-L626", ["property.clip-rule"],
      "Without its own clip-rule a child uses the clipPath's."⟩,
    ⟨``element_rule_default, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs", "L617-L626", ["property.clip-rule"],
      "ToFillRule falls back to the child's clip-rule."⟩,
    ⟨``consume_prefers_evenodd, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs", "L101-L113", ["property.clip-rule"],
      "TryConsumePathFillRule tries the evenodd prefix first."⟩,
    ⟨``consume_none_keeps_data, .impl, s, "src/Svg.SceneGraph/SvgSceneClipCompiler.Part01.cs", "L101-L113", ["property.clip-rule"],
      "Without a fill-rule prefix nothing is consumed."⟩,
    ⟨``fonts_need_document_and_loader, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs", "L103-L112", ["element.font-face"],
      "PushDocumentFonts scopes fonts only for a document with a font-capable loader."⟩,
    ⟨``add_capacity_bounded, .memory, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs", "L137-L148", [],
      "The initial address-key capacity never exceeds the cap."⟩,
    ⟨``add_capacity_never_shrinks, .memory, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs", "L137-L148", [],
      "AddInitialAddressKeyCapacity never lowers the capacity (overflow saturates)."⟩,
    ⟨``add_capacity_nonpositive_noop, .memory, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs", "L137-L148", [],
      "Non-positive additions leave the capacity unchanged."⟩,
    ⟨``add_capacity_exact_below_cap, .memory, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part01.cs", "L137-L148", [],
      "Below the cap the capacity grows by exactly the addition."⟩,
    ⟨``cull_contains_bounds, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L17-L29", [],
      "The local cull rect covers the bounds' far corner."⟩,
    ⟨``cull_empty, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L17-L29", [],
      "Empty bounds give an empty cull rect."⟩,
    ⟨``identity_mask_clip, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L125-L135", ["element.mask"],
      "An identity mask-content transform keeps the mask clip."⟩,
    ⟨``singular_mask_clip, .impl, s, "src/Svg.SceneGraph/SvgSceneCompiler.Part09.cs", "L125-L135", ["element.mask"],
      "A non-invertible mask-content transform keeps the mask clip."⟩,
    ⟨``count_matches_enumeration, .impl, "Svg.SceneGraph/SvgSceneDocument", "src/Svg.SceneGraph/SvgSceneDocument.Part03.cs", "L17-L122", [],
      "CompilationRootKeySet.Count equals the number of keys enumerated."⟩,
    ⟨``unresolved_mutation_noop, .impl, "Svg.SceneGraph/SvgSceneDocument", "src/Svg.SceneGraph/SvgSceneDocument.cs", "L205-L217", [],
      "ApplyMutation by address key or id is a no-op for unresolved targets."⟩,
    ⟨``resolved_mutation_delegates, .impl, "Svg.SceneGraph/SvgSceneDocument", "src/Svg.SceneGraph/SvgSceneDocument.cs", "L205-L217", [],
      "A resolved target is mutated by the element overload."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerHelpers
