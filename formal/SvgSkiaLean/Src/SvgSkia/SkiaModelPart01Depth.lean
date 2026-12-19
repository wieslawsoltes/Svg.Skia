import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelPart01Depth

/-- `IsGenericFontFamilyName` on the lower-cased candidate. -/
def isGeneric (folded : String) : Bool := folded ∈ ["serif", "sans-serif", "monospace", "cursive", "fantasy"]

theorem is_generic_spec (s : String) :
    isGeneric s = true ↔ s = "serif" ∨ s = "sans-serif" ∨ s = "monospace" ∨ s = "cursive" ∨ s = "fantasy" := by
  simp [isGeneric]

inductive Kind | color | linear | radial | conical | picture | fractalNoise | turbulence | unknown
  deriving DecidableEq

/-- The relevant inputs of a model shader. -/
structure Shader (M : Type) where
  kind : Kind
  colorsPresent : Bool
  srcPresent : Bool
  localMatrix : Option M

def isGradient : Kind → Bool
  | .linear | .radial | .conical => true
  | _ => false

/-- `ToSKShader`: `none` = null native shader; otherwise the kind and the forwarded local matrix. -/
def toNative {M : Type} (s : Shader M) : Option (Kind × Option M) :=
  match s.kind with
  | .color | .fractalNoise | .turbulence => some (s.kind, none)
  | .linear | .radial | .conical => if s.colorsPresent then some (s.kind, s.localMatrix) else none
  | .picture => if s.srcPresent then some (.picture, s.localMatrix) else none
  | .unknown => none

theorem to_native_gradient_spec {M : Type} (s : Shader M) (hg : isGradient s.kind = true) :
    (toNative s).isSome = s.colorsPresent ∧ (∀ r, toNative s = some r → r = (s.kind, s.localMatrix)) := by
  obtain ⟨k, c, p, m⟩ := s
  cases k <;> simp [isGradient] at hg <;> cases c <;> simp [toNative]

theorem to_native_kind_preserved {M : Type} (s : Shader M) (r : Kind × Option M) (h : toNative s = some r) :
    r.1 = s.kind ∧ s.kind ≠ .unknown := by
  obtain ⟨k, c, p, m⟩ := s
  cases k <;> cases c <;> cases p <;> simp [toNative] at h ⊢ <;> subst h <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Part01"
  let f := "src/Svg.Skia/SkiaModel.Part01.cs"
  [ ⟨``is_generic_spec, .impl, s, f, "L302-L309", [], "Exactly the five CSS generic families are generic (any case)."⟩,
    ⟨``to_native_gradient_spec, .impl, s, f, "L376-L524", [], "Gradients convert exactly when colours exist, forwarding the local matrix."⟩,
    ⟨``to_native_kind_preserved, .impl, s, f, "L376-L524", [], "Native shaders keep the model shader kind; unknown kinds convert to null."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelPart01Depth
