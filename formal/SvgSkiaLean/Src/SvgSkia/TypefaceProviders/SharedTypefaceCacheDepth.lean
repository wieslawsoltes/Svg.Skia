import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/TypefaceProviders/SharedTypefaceCache.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.TypefaceProviders.SharedTypefaceCacheDepth

inductive Provider | default | fontManager (handle : Option Nat) | other

inductive Kind | default | fontManager deriving DecidableEq

/-- `TryCreateProviderTypefaceKey`: `(kind, handle, family)`. -/
def providerKey (p : Provider) (family : String) : Option (Kind × Nat × String) :=
  match p with
  | .default => some (.default, 0, family)
  | .fontManager (some h) => some (.fontManager, h, family)
  | .fontManager none => none
  | .other => none

theorem provider_key_spec (family : String) (h : Nat) :
    providerKey .default family = some (.default, 0, family) ∧
    providerKey (.fontManager (some h)) family = some (.fontManager, h, family) ∧
    providerKey (.fontManager none) family = none ∧ providerKey .other family = none := by
  simp [providerKey]

/-- Keys from different provider kinds never collide. -/
theorem provider_key_kinds_distinct (h : Nat) (f g : String) :
    providerKey .default f ≠ providerKey (.fontManager (some h)) g := by
  simp [providerKey]

/-- `TryGetValidTypeface`: `(found, typeface, keepEntry)`; a dead handle evicts the entry. -/
def validTypeface {T : Type} (entry : Option (Option T)) (alive : T → Bool) : Bool × Option T × Bool :=
  match entry with
  | none => (false, none, false)
  | some none => (true, none, true)
  | some (some t) => if alive t then (true, some t, true) else (false, none, false)

theorem valid_typeface_spec {T : Type} (e : Option (Option T)) (alive : T → Bool) :
    (∀ t, (validTypeface e alive).2.1 = some t → alive t = true) ∧
    ((validTypeface e alive).1 = false → (validTypeface e alive).2.2 = false) := by
  constructor
  · intro t ht
    unfold validTypeface at ht
    split at ht
    · simp at ht
    · simp at ht
    · split at ht
      · simp only [Option.some.injEq] at ht; subst ht; assumption
      · simp at ht
  · unfold validTypeface
    split
    · simp
    · simp
    · split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SharedTypefaceCache"
  let f := "src/Svg.Skia/TypefaceProviders/SharedTypefaceCache.cs"
  [ ⟨``provider_key_spec, .impl, s, f, "L266-L292", [], "Only default and handle-bearing font-manager providers are shareable."⟩,
    ⟨``provider_key_kinds_distinct, .impl, s, f, "L266-L292", [], "Shared keys of different provider kinds never collide."⟩,
    ⟨``valid_typeface_spec, .impl, s, f, "L301-L322", [], "Shared lookups never return disposed typefaces and evict them."⟩ ]

end SvgSkiaLean.Src.SvgSkia.TypefaceProviders.SharedTypefaceCacheDepth
