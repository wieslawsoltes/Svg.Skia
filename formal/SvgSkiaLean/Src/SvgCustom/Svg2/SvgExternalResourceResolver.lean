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

/-- Before #609 the default `Enabled` policy allowed every URI, including a remote document reading
    local files. -/
theorem default_options_allowed_everything : allows (effective false .enabled) false false false = true := rfl

/-- Fixed (#609): whatever the policy, a document with a non-file base URI never reads a local `file:`
    resource (`IsRemoteToLocalFileAccess`). -/
def allowsFinal (p : Policy) (isData sameDoc sameOrigin remoteToFile : Bool) : Bool :=
  allows p isData sameDoc sameOrigin && !remoteToFile

/-- A remote-to-file read is never data, same-document or same-origin (a `file:` resource is not under
    a remote base), so it is denied under every policy. -/
theorem remote_document_never_reads_files (p : Policy) (d s o : Bool) :
    allowsFinal p d s o true = false := by
  simp [allowsFinal]

/-- Local documents keep the default behaviour: `Enabled` allows every other resource. -/
theorem enabled_keeps_other_resources (d s o : Bool) : allowsFinal .enabled d s o false = true := by
  simp [allowsFinal, allows]

/-- `ForUntrustedContent()`: secure static processing with `SameDocumentAndDataOnly` allows only
    `data:` and same-document references (no network, no local files). -/
theorem untrusted_preset_data_or_same_document (d s o r : Bool)
    (h : allowsFinal (effective true .sameDocData) d s o r = true) : d = true ∨ s = true := by
  simp [allowsFinal, effective, allows] at h
  exact h.1

/-- The final check is still monotone in the policy. -/
theorem allows_final_monotone (p q : Policy) (h : p.rank ≤ q.rank) (d s o r : Bool) :
    allowsFinal p d s o r = true → allowsFinal q d s o r = true := by
  simp only [allowsFinal, Bool.and_eq_true]
  intro ⟨h1, h2⟩
  exact ⟨policy_monotone p q h d s o h1, h2⟩

/-- `IsRemoteToLocalFileAccess`: an absolute non-file, non-data base and an absolute `file:` resource. -/
inductive Scheme | file | data | other
  deriving DecidableEq

def remoteToFile (base : Option Scheme) (resource : Option Scheme) : Bool :=
  match base, resource with
  | some b, some .file => b != .file && b != .data
  | _, _ => false

theorem remote_to_file_iff (b r : Option Scheme) :
    remoteToFile b r = true ↔ r = some .file ∧ b = some .other := by
  rcases b with _ | _ | _ | _ <;> rcases r with _ | _ | _ | _ <;> simp [remoteToFile]

/-- `GetPolicyBaseUri`: a document's own base URI, otherwise the owner document's. -/
def policyBase {U : Type} (isDocument : Bool) (own owner : Option U) : Option U := if isDocument then own else owner

theorem policy_base_cases {U : Type} (d : Bool) (own owner : Option U) :
    policyBase d own owner = own ∨ policyBase d own owner = owner := by
  unfold policyBase; split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgExternalResourceResolver"
  [
    ⟨``policy_monotone, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L103-L137", ["linking.IRIandURI", "struct.ImageElement"],
      "External resource policies form a monotone chain."⟩,
    ⟨``secure_mode_no_network, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L25-L40", ["linking.Links"],
      "Secure processing modes only allow data: and same-document resources."⟩,
    ⟨``same_document_always_allowed, .impl, s, "src/Svg.Custom/Svg2/SvgDocument.Svg2.cs", "L1-L16", ["linking.IRIReference"],
      "Same-document references are always allowed."⟩,
    ⟨``default_options_allowed_everything, .impl, s, "src/Svg.Custom/Svg2/SvgDocumentLoadOptions.cs", "L10-L20", ["linking.IRIandURI"],
      "Witness: before #609 the default policy allowed every external resource."⟩,
    ⟨``remote_document_never_reads_files, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L103-L137", ["linking.IRIandURI"],
      "Fixed (#609): documents with a remote base never read local files, under any policy."⟩,
    ⟨``enabled_keeps_other_resources, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L103-L137", [],
      "The Enabled policy still allows every other resource."⟩,
    ⟨``untrusted_preset_data_or_same_document, .impl, s, "src/Svg.Custom/Svg2/SvgDocumentLoadOptions.cs", "L10-L20", ["linking.IRIandURI"],
      "ForUntrustedContent allows only data: and same-document resources."⟩,
    ⟨``allows_final_monotone, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L103-L137", [],
      "The final resource check stays monotone in the policy."⟩,
    ⟨``remote_to_file_iff, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L167-L176", ["linking.IRIandURI"],
      "Remote-to-file access is exactly a file: resource under a remote base."⟩,
    ⟨``policy_base_cases, .impl, s, "src/Svg.Custom/Svg2/SvgExternalResourceResolver.cs", "L178-L182", [],
      "The policy base is the document's own or its owner's base URI."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Svg2.SvgExternalResourceResolver
