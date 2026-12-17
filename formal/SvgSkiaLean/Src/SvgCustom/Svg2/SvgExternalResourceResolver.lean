import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs, SvgDocumentLoadOptions.cs, SvgDocument.Svg2.cs — external resource policy lattice.
-/

namespace SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolver

inductive Policy | disabled | sameDocData | sameOrigin | enabled
  deriving DecidableEq

def Policy.rank : Policy → Nat | .disabled => 0 | .sameDocData => 1 | .sameOrigin => 2 | .enabled => 3

/-- `AllowsExternalResource` given the classification of the URI. -/
def allows (p : Policy) (isData sameDoc sameOrigin : Bool) : Bool :=
  match p with
  | .enabled => true
  | .sameOrigin => isData || sameDoc || sameOrigin
  | .sameDocData => isData || sameDoc
  | .disabled => sameDoc

/-- The policies form a chain: a stricter policy never allows more. -/
theorem policy_monotone (p q : Policy) (h : p.rank ≤ q.rank) (d s o : Bool) :
    allows p d s o = true → allows q d s o = true := by
  cases p <;> cases q <;> simp [Policy.rank] at h <;> simp [allows] <;> (try omega) <;> intros <;> simp_all

/-- Secure processing modes clamp `enabled`/`sameOrigin` to `sameDocData`. -/
def effective (secure : Bool) (p : Policy) : Policy :=
  if secure ∧ (p = .enabled ∨ p = .sameOrigin) then .sameDocData else p

theorem secure_mode_no_network (p : Policy) (d s o : Bool) :
    allows (effective true p) d s o = true → d = true ∨ s = true := by
  cases p <;> simp [effective, allows] <;> intro h <;> simp_all

/-- Same-document references are allowed under every policy. -/
theorem same_document_always_allowed (p : Policy) (d o : Bool) : allows p d true o = true := by
  cases p <;> simp [allows]

/-- SECURITY POSTURE: default `SvgDocumentLoadOptions` are `ExternalResources = Enabled` with static
    (non-secure) processing, i.e. every external URI is allowed by default. -/
theorem default_options_allow_everything : allows (effective false .enabled) false false false = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgExternalResourceResolver"
  [
    ⟨``policy_monotone, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L103-L137", ["linking.IRIandURI", "struct.ImageElement"],
      "External resource policies form a monotone chain."⟩,
    ⟨``secure_mode_no_network, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L25-L40", ["linking.Introduction"],
      "Secure processing modes only allow data: and same-document resources."⟩,
    ⟨``same_document_always_allowed, .impl, s, "src/Svg.Custom/Svg2/SvgDocument.Svg2.cs", "L1-L16", ["linking.IRIReference"],
      "Same-document references are always allowed."⟩,
    ⟨``default_options_allow_everything, .impl, s, "src/Svg.Custom/Svg2/SvgDocumentLoadOptions.cs", "L10-L20", ["linking.IRIandURI"],
      "SECURITY POSTURE: default load options allow all external resources."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolver
