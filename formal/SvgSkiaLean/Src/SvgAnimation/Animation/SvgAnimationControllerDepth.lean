import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Animation/Animation/SvgAnimationController.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerDepth

/-- `AnimationBinding.GetResolvedMotionSource`: the motion path is built once and then reused. -/
def getMotion {M : Type} (cached : Option M) (factory : Unit → M) : M × Option M :=
  match cached with
  | some m => (m, some m)
  | none => (factory (), some (factory ()))

theorem get_motion_memoised {M : Type} (cached : Option M) (factory factory' : Unit → M) :
    (getMotion (getMotion cached factory).2 factory').1 = (getMotion cached factory).1 := by
  cases cached <;> rfl

/-- Constructor: a null document is rejected; the wallclock origin defaults to "now". -/
def construct {D : Type} (doc : Option D) (origin : Option Int) (now : Int) : Except String (D × Int) :=
  match doc with
  | none => .error "sourceDocument"
  | some d => .ok (d, origin.getD now)

theorem construct_spec {D : Type} (d : D) (origin : Option Int) (now : Int) :
    construct (none : Option D) origin now = .error "sourceDocument" ∧
    construct (some d) origin now = .ok (d, origin.getD now) := ⟨rfl, rfl⟩

/-- `TryGetAnimatedTopLevelChildIndexes`: succeeds only with a non-empty index list. -/
def topLevelIndexes (indexes : Option (List Nat)) : Option (List Nat) :=
  match indexes with
  | some (i :: is) => some (i :: is)
  | _ => none

theorem top_level_indexes_spec (indexes : Option (List Nat)) (r : List Nat) :
    topLevelIndexes indexes = some r ↔ r ≠ [] ∧ indexes = some r := by
  cases indexes with
  | none => simp [topLevelIndexes]
  | some l =>
      cases l with
      | nil => simp [topLevelIndexes]
      | cons i is =>
          simp only [topLevelIndexes, Option.some.injEq]
          constructor
          · rintro rfl; exact ⟨List.cons_ne_nil _ _, rfl⟩
          · rintro ⟨_, h⟩; exact h

/-- `TryGetBindingByAttributeName`: exact key first; a prefixed name falls back to its local name;
    an unprefixed name falls back to its `xlink:` form. -/
def bindingFor {B : Type} (lookup : List Char → Option B) (name : List Char) : Option B :=
  match lookup name with
  | some b => some b
  | none => if ':' ∈ name then lookup ((name.dropWhile (· != ':')).drop 1) else lookup ("xlink:".toList ++ name)

theorem binding_for_spec {B : Type} (lookup : List Char → Option B) (name : List Char) :
    (∀ b, lookup name = some b → bindingFor lookup name = some b) ∧
    (lookup name = none → ':' ∉ name → bindingFor lookup name = lookup ("xlink:".toList ++ name)) := by
  constructor
  · intro b h; simp [bindingFor, h]
  · intro h1 h2; simp [bindingFor, h1, h2]

/-- `CreateAnimatedDocument`: a disposed controller throws; without bindings the clone is returned
    unchanged, otherwise the frame state is applied to it. -/
def createAnimated {D : Type} (disposed : Bool) (clone : D) (bindings : Nat) (apply : D → D) : Except String D :=
  if disposed then .error "disposed" else .ok (if bindings = 0 then clone else apply clone)

theorem create_animated_spec {D : Type} (clone : D) (n : Nat) (apply : D → D) :
    createAnimated true clone n apply = .error "disposed" ∧
    createAnimated false clone 0 apply = .ok clone ∧
    (n ≠ 0 → createAnimated false clone n apply = .ok (apply clone)) := by
  refine ⟨rfl, rfl, fun h => ?_⟩
  simp [createAnimated, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.cs"
  [ ⟨``get_motion_memoised, .impl, s, f, "L219-L228", [], "The resolved motion source is computed once and reused."⟩,
    ⟨``construct_spec, .impl, s, f, "L301-L317", [], "The controller rejects a null document and defaults the wallclock origin to now."⟩,
    ⟨``top_level_indexes_spec, .impl, s, f, "L346-L356", [], "Animated top-level child indexes are reported only when non-empty."⟩,
    ⟨``binding_for_spec, .impl, s, f, "L432-L450", [], "Binding lookup tries the exact name, then the local or xlink: form."⟩,
    ⟨``create_animated_spec, .impl, s, f, "L540-L556", [], "Animated documents are clones; frame state is applied only with bindings."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerDepth
