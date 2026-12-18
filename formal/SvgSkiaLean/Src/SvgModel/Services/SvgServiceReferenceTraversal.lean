import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/Services/SvgService.cs — effective hrefs and reference-cycle detection

  `GetEffectiveHrefString` / `GetEffectiveReferenceUri` pick the element's `href` (SVG 1.1
  §5.3.2 xlink:href) or a fallback. `ElementReferencesUri` walks the reference graph with an
  explicit stack, keeping a set of active reference keys: meeting an active key is a cycle
  (an error per §5.6 / §13.2.4 for recursive references); exit frames remove a key once its
  referenced subtree is done, so shared acyclic subgraphs are not cycles. `GetUri` and
  `GetUriElementReference` read an IRI attribute and resolve it unless it is recursive.

  Elements and reference keys are natural numbers; URI parsing is a parameter.
-/

namespace SvgSkiaLean.Src.SvgModel.Services.SvgServiceReferenceTraversal

def blank (s : String) : Bool := s.toList.all Char.isWhitespace

/-! ## Effective href (L388-L425) -/

/-- `GetEffectiveReferenceUri(element, Uri fallback)` (L388-L404): `href` is `some text` when
    the element has an effective href. A present but blank href yields no URI. -/
def effectiveUri {α : Type} (href : Option String) (parse : String → Option α) (fallback : Option α) : Option α :=
  match href with
  | some t => if blank t then none else parse t
  | none => fallback

theorem effective_uri_absent {α : Type} (p : String → Option α) (fb : Option α) :
    effectiveUri none p fb = fb := rfl

theorem effective_uri_blank_overrides {α : Type} (p : String → Option α) (fb : Option α) :
    effectiveUri (some " ") p fb = none := by simp [effectiveUri, blank]

/-- `GetEffectiveHrefString` (L420-L425). -/
def effectiveHref (href fallback : Option String) : Option String :=
  match href with
  | some t => some t
  | none => fallback

theorem effective_href_prefers_href (t : String) (fb : Option String) : effectiveHref (some t) fb = some t := rfl

theorem effective_href_fallback (fb : Option String) : effectiveHref none fb = fb := rfl

/-- `GetEffectiveReferenceUri(element, string fallback)` (L406-L418). -/
def effectiveUriText {α : Type} (href fallback : Option String) (parse : String → Option α) : Option α :=
  match effectiveHref href fallback with
  | some t => if blank t then none else parse t
  | none => none

theorem effective_uri_text_blank_fallback {α : Type} (p : String → Option α) :
    effectiveUriText none (some "") p = none ∧ effectiveUriText none none p = none := by
  simp [effectiveUriText, effectiveHref, blank]

theorem effective_uri_text_href {α : Type} (p : String → Option α) (fb : Option String) :
    effectiveUriText (some "#a") fb p = p "#a" := by
  simp [effectiveUriText, effectiveHref, blank]

/-! ## ElementReferencesUri (L432-L508) -/

/-- The reference graph: `isT` elements carry a reference (`ref` = its key); `resolve` maps a
    key to the referenced element; other elements are walked through their children. -/
structure Graph where
  isT : Nat → Bool
  ref : Nat → Option Nat
  resolve : Nat → Option Nat
  children : Nat → List Nat

structure Frame where
  el : Nat
  depth : Nat
  child : Nat
  exit : Option Nat

def lookupDepth (k : Nat) : List (Nat × Nat) → Option Nat
  | [] => none
  | (k', d) :: rest => if k = k' then some d else lookupDepth k rest

/-- The traversal loop with fuel; `none` means the fuel ran out. -/
def run (g : Graph) : Nat → List Frame → List Nat → List (Nat × Nat) → Option Bool
  | 0, _, _, _ => none
  | _ + 1, [], _, _ => some false
  | n + 1, fr :: st, act, val =>
    match fr.exit with
    | some k => run g n st (act.erase k) ((k, fr.depth) :: val)
    | none =>
      if g.isT fr.el then
        match g.ref fr.el with
        | none => run g n st act val
        | some k =>
          if k ∈ act then some true
          else if (lookupDepth k val).any (fr.depth + 1 ≤ ·) then run g n st act val
          else match g.resolve k with
            | some e => run g n (⟨e, fr.depth + 1, 0, none⟩ :: ⟨fr.el, fr.depth + 1, 0, some k⟩ :: st) (k :: act) val
            | none => run g n st act val
      else
        match (g.children fr.el)[fr.child]? with
        | some c => run g n (⟨c, fr.depth, 0, none⟩ :: ⟨fr.el, fr.depth, fr.child + 1, none⟩ :: st) act val
        | none => run g n st act val

def elementReferencesUri (g : Graph) (fuel : Nat) (active : List Nat) : Option Nat → Option Bool
  | none => some false
  | some e => run g fuel [⟨e, 1, 0, none⟩] active []

theorem references_null_false (g : Graph) (n : Nat) (a : List Nat) : elementReferencesUri g n a none = some false := rfl

/-- `1 → 2 → 1`: starting from 1 with key 1 active, the cycle is found. -/
def cycle : Graph := ⟨fun _ => true, fun e => if e = 1 then some 2 else if e = 2 then some 1 else none, some, fun _ => []⟩

/-- `1 → 2 → 3`: an acyclic chain. -/
def chain : Graph := ⟨fun _ => true, fun e => if e = 1 then some 2 else if e = 2 then some 3 else none, some, fun _ => []⟩

/-- Container 10 with children 11 and 12 that both reference 5. -/
def diamond : Graph :=
  ⟨fun e => e != 10, fun e => if e = 11 ∨ e = 12 then some 5 else none, some,
   fun e => if e = 10 then [11, 12] else []⟩

theorem references_cycle_detected : elementReferencesUri cycle 20 [1] (some 1) = some true := by decide

theorem references_chain_acyclic : elementReferencesUri chain 20 [1] (some 1) = some false := by decide

/-- Two siblings sharing a referenced element are not a cycle (the exit frame drops the key). -/
theorem references_shared_not_cycle : elementReferencesUri diamond 30 [] (some 10) = some false := by decide

/-- A `T` element whose reference key is already active is a cycle at once. -/
theorem references_active_key (g : Graph) (n : Nat) (e k : Nat) (act : List Nat) (hT : g.isT e = true)
    (hr : g.ref e = some k) (hk : k ∈ act) : elementReferencesUri g (n + 1) act (some e) = some true := by
  simp [elementReferencesUri, run, hT, hr, hk]

/-! ## GetUri (L533-L541) and GetUriElementReference (L548-L563) -/

def getUri {α : Type} (attr : Option String) (mk : String → α) : Option α := attr.map mk

theorem get_uri_missing {α : Type} (mk : String → α) : getUri none mk = none := rfl

theorem get_uri_present {α : Type} (mk : String → α) (s : String) : getUri (some s) mk = some (mk s) := rfl

def uriElementReference {α β : Type} (uri : Option α) (recursive : Bool) (resolve : α → Option β) : Option β :=
  match uri with
  | none => none
  | some u => if recursive then none else resolve u

theorem uri_reference_recursive_none {α β : Type} (u : Option α) (r : α → Option β) :
    uriElementReference u true r = none := by cases u <;> rfl

theorem uri_reference_resolves {α β : Type} (u : α) (r : α → Option β) :
    uriElementReference (some u) false r = r u := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/SvgService"
  let f := "src/Svg.Model/Services/SvgService.cs"
  [ ⟨``effective_uri_absent, .impl, s, f, "L388-L404", ["linking.xlinkRefAttrs"], "Without href the fallback URI is used."⟩,
    ⟨``effective_uri_blank_overrides, .impl, s, f, "L388-L404", ["linking.xlinkRefAttrs"], "A blank href yields no URI."⟩,
    ⟨``effective_uri_text_blank_fallback, .impl, s, f, "L406-L418", ["linking.xlinkRefAttrs"], "Blank or missing text yields no URI."⟩,
    ⟨``effective_uri_text_href, .impl, s, f, "L406-L418", ["linking.xlinkRefAttrs"], "A present href is parsed."⟩,
    ⟨``effective_href_prefers_href, .impl, s, f, "L420-L425", ["linking.xlinkRefAttrs"], "The href wins over the fallback."⟩,
    ⟨``effective_href_fallback, .impl, s, f, "L420-L425", ["linking.xlinkRefAttrs"], "Without href the fallback is used."⟩,
    ⟨``references_null_false, .impl, s, f, "L432-L508", ["linking.IRIReference"], "A null referenced element is no cycle."⟩,
    ⟨``references_cycle_detected, .impl, s, f, "L432-L508", ["linking.IRIReference", "struct.UseElement"], "A reference cycle is detected."⟩,
    ⟨``references_chain_acyclic, .impl, s, f, "L432-L508", ["linking.IRIReference"], "Acyclic chains are not cycles."⟩,
    ⟨``references_shared_not_cycle, .impl, s, f, "L432-L508", ["linking.IRIReference"], "Shared references are not cycles."⟩,
    ⟨``references_active_key, .impl, s, f, "L432-L508", ["linking.IRIReference"], "An active key closes a cycle."⟩,
    ⟨``get_uri_missing, .impl, s, f, "L533-L541", ["linking.IRIReference"], "Missing attributes give no URI."⟩,
    ⟨``get_uri_present, .impl, s, f, "L533-L541", ["linking.IRIReference"], "Present attributes become URIs."⟩,
    ⟨``uri_reference_recursive_none, .impl, s, f, "L548-L563", ["linking.IRIReference"], "Recursive references resolve to null."⟩,
    ⟨``uri_reference_resolves, .impl, s, f, "L548-L563", ["linking.IRIReference"], "Non-recursive references resolve."⟩ ]

end SvgSkiaLean.Src.SvgModel.Services.SvgServiceReferenceTraversal
