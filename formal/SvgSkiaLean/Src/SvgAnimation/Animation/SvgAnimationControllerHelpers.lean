import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController*.cs — helper predicates and caches

  Attribute classification (`IsInheritedPaintServerColorAttribute`, `IsHrefAnimationAttribute`),
  paint interpolation guards (`TryInterpolatePaint`), path-token joining (`AppendPathToken`),
  type/descriptor lookups (`IsPaintServerType`, `GetAttributePropertyDescriptor`) and the
  per-binding memoisation of resolved values and motion sources.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerHelpers

/-- `IsInheritedPaintServerColorAttribute`. -/
def isInheritedColorAttribute (name : String) : Bool := name == "color" || name == "stop-color"

theorem inherited_color_attribute_iff (n : String) :
    isInheritedColorAttribute n = true ↔ n = "color" ∨ n = "stop-color" := by
  simp [isInheritedColorAttribute]

/-- `IsHrefAnimationAttribute` (`nsPrefixed` = starts with `{xlink-namespace}:href`). -/
def isHrefAttribute (name : String) (nsPrefixed : Bool) : Bool :=
  name == "href" || name == "xlink:href" || nsPrefixed

theorem href_names (p : Bool) : isHrefAttribute "href" p = true ∧ isHrefAttribute "xlink:href" p = true := by
  cases p <;> decide

theorem other_attributes_not_href (n : String) (hn : n ≠ "href") (hx : n ≠ "xlink:href") : isHrefAttribute n false = false := by
  simp [isHrefAttribute, hn, hx]

/-- `TryInterpolatePaint`: both end points must be colours. -/
def interpolatePaint (lerp : Nat → Nat → Rat → Nat) (fromColor toColor : Option Nat) (t : Rat) : Option Nat :=
  match fromColor, toColor with
  | some a, some b => some (lerp a b t)
  | _, _ => none

theorem interpolate_paint_needs_colors (lerp : Nat → Nat → Rat → Nat) (o : Option Nat) (t : Rat) :
    interpolatePaint lerp none o t = none ∧ interpolatePaint lerp o none t = none := by
  cases o <;> simp [interpolatePaint]

/-- `AppendPathToken` applied to each token in turn: tokens are separated by single spaces. -/
def appendToken (acc : List Char) (token : List Char) : List Char :=
  if acc.isEmpty then token else acc ++ ' ' :: token

theorem append_tokens_intercalate (t : List Char) (ts : List (List Char)) (ht : t ≠ []) (hts : ∀ x ∈ ts, x ≠ []) :
    ts.foldl appendToken t = (List.intercalate [' '] (t :: ts)) := by
  induction ts generalizing t with
  | nil => simp
  | cons x xs ih =>
    have hne : appendToken t x ≠ [] := by unfold appendToken; cases t <;> simp_all
    simp only [List.foldl_cons]
    rw [ih (appendToken t x) hne (fun y hy => hts y (by simp [hy]))]
    have : appendToken t x = t ++ ' ' :: x := by unfold appendToken; cases t <;> simp_all
    rw [this]
    cases xs with
    | nil => simp [List.intercalate]
    | cons y ys => simp [List.intercalate, List.intersperse_cons_cons, List.append_assoc]

/-- `IsPaintServerType`: a missing type is never a paint-server type. -/
def isPaintServerType (t : Option Nat) (isAssignable : Nat → Bool) : Bool := match t with | some x => isAssignable x | none => false

theorem missing_type_not_paint (f : Nat → Bool) : isPaintServerType none f = false := rfl

/-- `GetAttributePropertyDescriptor`: dictionary lookup, `null` when absent. -/
def descriptor (props : List (String × Nat)) (name : String) : Option Nat := (props.find? (·.1 == name)).map (·.2)

theorem descriptor_found (props : List (String × Nat)) (n : String) (d : Nat) (h : descriptor props n = some d) :
    (n, d) ∈ props := by
  unfold descriptor at h
  cases hf : props.find? (·.1 == n) with
  | none => simp [hf] at h
  | some p =>
    simp [hf] at h; have hm := List.mem_of_find?_eq_some hf; have hp := List.find?_some hf
    simp at hp; obtain ⟨a, b⟩ := p; simp at hp h; subst hp; subst h; exact hm

/-- `AnimationBinding.GetResolvedAnimationValues` / `GetResolvedMotionSource`: memoisation. -/
structure Memo (α : Type) where
  cached : Option α
  factoryCalls : Nat

def Memo.get {α : Type} (m : Memo α) (factory : α) : α × Memo α :=
  match m.cached with
  | some v => (v, m)
  | none => (factory, { cached := some factory, factoryCalls := m.factoryCalls + 1 })

/-- The factory runs at most once and later reads return the first result. -/
theorem memo_once {α : Type} (f g : α) :
    let (v1, m1) := (Memo.mk none 0).get f
    let (v2, m2) := m1.get g
    v1 = f ∧ v2 = f ∧ m2.factoryCalls = 1 := by
  simp [Memo.get]

/-- A cached read never calls the factory again. -/
theorem memo_cached_read {α : Type} (m : Memo α) (v f : α) (h : m.cached = some v) : m.get f = (v, m) := by
  simp [Memo.get, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``inherited_color_attribute_iff, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L231-L235",
      ["property.color", "property.stop-color"], "IsInheritedPaintServerColorAttribute holds exactly for color and stop-color."⟩,
    ⟨``other_attributes_not_href, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs", "L180-L185",
      ["linking.xlinkRefAttrs"], "IsHrefAnimationAttribute accepts href forms only."⟩,
    ⟨``interpolate_paint_needs_colors, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part08.cs", "L126-L132",
      ["animate.AnimateColorElement"], "TryInterpolatePaint needs colours at both ends."⟩,
    ⟨``append_tokens_intercalate, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part08.cs", "L47-L55",
      ["paths.PathDataBNF"], "AppendPathToken joins path tokens with single spaces."⟩,
    ⟨``missing_type_not_paint, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part09.cs", "L151-L154",
      [], "IsPaintServerType is false for a missing type."⟩,
    ⟨``descriptor_found, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.Part09.cs", "L120-L125",
      ["animate.TargetAttributes"], "GetAttributePropertyDescriptor returns the registered descriptor of the attribute."⟩,
    ⟨``memo_once, .impl, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.cs", "L208-L217",
      [], "GetResolvedAnimationValues runs its factory at most once and caches the result."⟩,
    ⟨``memo_cached_read, .perf, "Svg.Animation/SvgAnimationController", "src/Svg.Animation/Animation/SvgAnimationController.cs", "L219-L228",
      [], "GetResolvedMotionSource resolves the motion source once per binding."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerHelpers
