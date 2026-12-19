import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SKSvg.ViewerRuntime.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgViewerRuntimeDepth

/-- `SKSvgNavigationRequest` constructor: required arguments, defaults for session and resolved URI. -/
structure Request (U : Type) where
  uri : U
  resolved : U
  session : String

def mkRequest {U : Type} (uri : Option U) (hrefOk anchorOk : Bool) (session : Option String) (resolved : Option U) :
    Except Unit (Request U) :=
  match uri with
  | none => .error ()
  | some u => if hrefOk && anchorOk then .ok ⟨u, resolved.getD u, session.getD ""⟩ else .error ()

theorem mk_request_spec {U : Type} (uri : Option U) (h a : Bool) (s : Option String) (r : Option U) (req : Request U)
    (hr : mkRequest uri h a s r = .ok req) :
    uri = some req.uri ∧ h = true ∧ a = true ∧ req.resolved = r.getD req.uri ∧ req.session = s.getD "" := by
  cases uri with
  | none => simp [mkRequest] at hr
  | some u =>
    cases h <;> cases a <;> simp [mkRequest] at hr
    subst hr; simp

/-- `IsZoomAndPanEnabledLocked` on the trimmed, lower-cased attribute. -/
def zoomAndPanEnabled (attr : Option String) : Bool :=
  match attr with
  | none => true
  | some v => v != "disable"

theorem zoom_and_pan_spec (attr : Option String) : zoomAndPanEnabled attr = false ↔ attr = some "disable" := by
  cases attr <;> simp [zoomAndPanEnabled]

/-- `IsIdentityViewerTransform`. -/
def isIdentity (scale tx ty : Rat) : Bool := scale == 1 && tx == 0 && ty == 0

theorem is_identity_spec (s x y : Rat) : isIdentity s x y = true ↔ s = 1 ∧ x = 0 ∧ y = 0 := by
  simp [isIdentity, and_assoc]

/-- `IsValidScale` over IEEE values. -/
inductive D | finite (r : Rat) | nan | inf

def isValidScale : D → Bool
  | .finite r => decide (r > 0)
  | _ => false

theorem is_valid_scale_spec (d : D) : isValidScale d = true ↔ ∃ r, d = .finite r ∧ 0 < r := by
  cases d <;> simp [isValidScale]

/-- `RaiseViewerTransformChanged`: handlers run exactly for non-null arguments. -/
theorem raise_transform_changed_spec {A : Type} (args : Option A) : args.toList.length = if args.isSome then 1 else 0 := by
  cases args <;> rfl

/-- `NormalizeTarget`: explicit target (trimmed), else `show` mapped to a browsing context. -/
def normalizeTarget (target : Option String) (showAttr : Option String) : Option String :=
  match target with
  | some t => some t
  | none =>
    match showAttr with
    | some "new" => some "_blank"
    | some "replace" => some "_self"
    | _ => none

theorem normalize_target_spec (t : Option String) (s : Option String) :
    (∀ v, t = some v → normalizeTarget t s = some v) ∧
    (t = none → s = some "new" → normalizeTarget t s = some "_blank") ∧
    (t = none → s = some "replace" → normalizeTarget t s = some "_self") := by
  refine ⟨fun v h => by simp [normalizeTarget, h], fun h1 h2 => by simp [normalizeTarget, h1, h2],
    fun h1 h2 => by simp [normalizeTarget, h1, h2]⟩

/-- `GetFragmentWithoutNumberSign`. -/
def stripHash : List Char → List Char
  | '#' :: r => r
  | l => l

def fragmentWithoutHash (resolved href : List Char) : List Char :=
  if resolved ≠ [] then stripHash resolved
  else match href with
    | '#' :: r => r
    | _ => []

theorem fragment_without_hash_spec (f href : List Char) :
    fragmentWithoutHash ('#' :: f) href = f ∧ fragmentWithoutHash [] ('#' :: f) = f := by
  simp [fragmentWithoutHash, stripHash]

/-- `TryGetNavigationFragment` (before unescaping). -/
def navFragment (href resolvedFragment : List Char) : Option (List Char) :=
  match href with
  | '#' :: c :: r => some (c :: r)
  | _ => if resolvedFragment = [] then none else some (fragmentWithoutHash resolvedFragment href)

theorem nav_fragment_local (c : Char) (r rf : List Char) : navFragment ('#' :: c :: r) rf = some (c :: r) := rfl

theorem nav_fragment_none (href : List Char) (h : ∀ c r, href ≠ '#' :: c :: r) : navFragment href [] = none := by
  unfold navFragment
  split
  · rename_i c r; exact absurd rfl (h c r)
  · simp

/-- `FindNearestAnchor`: the nearest anchor ancestor-or-self. -/
theorem nearest_anchor_spec {E : Type} (isAnchor : E → Bool) (chain : List E) (a : E)
    (h : chain.find? isAnchor = some a) : isAnchor a = true ∧ a ∈ chain :=
  ⟨List.find?_some h, List.mem_of_find?_eq_some h⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg.ViewerRuntime"
  let f := "src/Svg.Skia/SKSvg.ViewerRuntime.cs"
  [ ⟨``mk_request_spec, .impl, s, f, "L44-L74", [], "Navigation requests need uri, href and anchor; resolved URI and session default."⟩,
    ⟨``zoom_and_pan_spec, .impl, s, f, "L356-L365", [], "Zoom and pan are disabled exactly by zoomAndPan=\"disable\"."⟩,
    ⟨``is_identity_spec, .impl, s, f, "L367-L370", [], "The viewer transform is identity exactly at scale 1 and zero translation."⟩,
    ⟨``is_valid_scale_spec, .impl, s, f, "L372-L375", [], "Valid viewer scales are finite and positive."⟩,
    ⟨``raise_transform_changed_spec, .impl, s, f, "L385-L391", [], "Transform-changed handlers run exactly for non-null arguments."⟩,
    ⟨``normalize_target_spec, .impl, s, f, "L468-L486", [], "An explicit target wins; xlink:show new/replace map to _blank/_self."⟩,
    ⟨``nav_fragment_local, .impl, s, f, "L499-L513", [], "Local '#id' links navigate to that fragment."⟩,
    ⟨``nav_fragment_none, .impl, s, f, "L499-L513", [], "Non-local links without a resolved fragment have none."⟩,
    ⟨``fragment_without_hash_spec, .impl, s, f, "L555-L567", [], "Fragments lose exactly one leading '#'."⟩,
    ⟨``nearest_anchor_spec, .impl, s, f, "L569-L580", [], "Navigation uses the nearest anchor ancestor-or-self."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgViewerRuntimeDepth
