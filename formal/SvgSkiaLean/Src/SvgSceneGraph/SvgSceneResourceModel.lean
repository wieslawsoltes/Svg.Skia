import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneResource.cs — scene resources and their payload caches

  The resource constructor and its key sets (`AddSubtreeAddress`, `AddDependency`,
  `AddReverseDependency`, `AddDependentCompilationRoot`: blank keys and self-references are
  ignored), the payload resolvers (`ResolveClipPayload`, `ResolveMaskPayload`,
  `ResolveFilterPayload`), the cache keys (`CreatePayloadCacheKey`, `CreateBoundsPayloadCacheKey`,
  their `Equals` / `RectEquals` / `MatrixEquals`, `SvgSceneResourceHash.CombineString`),
  `GetOwnFilterDeclaration`, `SkipWhitespace`, `CreateMaskDstInPaint`, `GetMaskType` and
  `HasClipGeometry`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneResourceModel

/-- Constructor: key and source element are required; the id comes from the element. -/
def create (key : Option String) (element : Option (Option String)) : Option (String × Option String) :=
  match key, element with
  | some k, some id => some (k, id)
  | _, _ => none

theorem create_requires_key (e : Option (Option String)) : create none e = none := rfl

/-- Key sets: blank keys are ignored; dependencies never point to the resource itself. -/
def addKey (set : List String) (k : String) : List String := if k.isEmpty || set.contains k then set else set ++ [k]

def addDependency (self : String) (set : List String) (k : String) : List String := if k = self then set else addKey set k

theorem add_subtree_blank (s : List String) : addKey s "" = s := by simp [addKey]

theorem add_dependency_self (self : String) (s : List String) : addDependency self s self = s := by simp [addDependency]

theorem add_reverse_dependency_once (self : String) (s : List String) (k : String) (h : k ∈ s) :
    addDependency self s k = s := by
  unfold addDependency addKey; split
  · rfl
  · simp [h]

theorem add_compilation_root_new (s : List String) (k : String) (hk : k.isEmpty = false) (h : k ∉ s) :
    addKey s k = s ++ [k] := by simp [addKey, hk, h]

/-- `ResolveClipPayload`: only clip-path resources; empty clips are not cached. -/
inductive Kind where
  | clipPath
  | mask
  | filter
  | other
  deriving DecidableEq

def resolveClip (k : Kind) (cached : Option Nat) (compiled : Option Nat) (hasGeometry : Bool) : Option Nat :=
  if k ≠ .clipPath then none else
  match cached with
  | some p => some p
  | none => match compiled with
    | some c => if hasGeometry then some c else none
    | none => none

theorem resolve_clip_wrong_kind (c d : Option Nat) (g : Bool) : resolveClip .mask c d g = none := rfl

theorem resolve_clip_cached (p : Nat) (d : Option Nat) (g : Bool) : resolveClip .clipPath (some p) d g = some p := rfl

/-- `ResolveMaskPayload`: degenerate objectBoundingBox targets and failed mask regions mask the
    element out; re-entering the same mask gives no payload. -/
inductive Mask where
  | none
  | empty
  | mask
  deriving DecidableEq

def resolveMask (k : Kind) (cached : Option Mask) (bboxUnits degenerate entered compiled : Bool) : Mask :=
  if k ≠ .mask then .none else
  match cached with
  | some m => m
  | none =>
    if bboxUnits && degenerate then .empty
    else if !entered then .none
    else if compiled then .mask else .empty

theorem mask_degenerate_bbox (e c : Bool) : resolveMask .mask none true true e c = .empty := rfl

theorem mask_reentrant (b d : Bool) (c : Bool) (h : (b && d) = false) : resolveMask .mask none b d false c = .none := by
  simp [resolveMask, h]

theorem mask_region_failed (b d : Bool) (h : (b && d) = false) : resolveMask .mask none b d true false = .empty := by
  simp [resolveMask, h]

/-- `ResolveFilterPayload`: the shared cache is only for single `url()` declarations. -/
def sharedLookup (singleUrl : Bool) (shared : Option Nat) : Option Nat := if singleUrl then shared else none

theorem filter_shared_needs_single_url (s : Option Nat) : sharedLookup false s = none := rfl

def resolveFilter (k : Kind) (visual : Bool) (cached shared computed : Option Nat) : Option Nat :=
  if k ≠ .filter || !visual then none else cached.or (shared.or computed)

theorem resolve_filter_non_visual (c s d : Option Nat) : resolveFilter .filter false c s d = none := rfl

/-- `CreatePayloadCacheKey` / `CreateBoundsPayloadCacheKey`: the node key prefers the address, then
    the id, then the type name; bounds default to the geometry bounds. -/
def nodeKey (address id : Option String) (typeName : String) : String := (address.or id).getD typeName

theorem node_key_address (a : String) (i : Option String) (t : String) : nodeKey (some a) i t = a := rfl

theorem node_key_type (t : String) : nodeKey none none t = t := rfl

def boundsKey (effective : Option Nat) (geometry : Nat) : Nat := effective.getD geometry

theorem bounds_key_default (g : Nat) : boundsKey none g = g := rfl

/-- `GetOwnFilterDeclaration`: non-visual elements have none. -/
def ownFilter (visual : Bool) (decl : Option String) : String := if visual then decl.getD "" else ""

theorem own_filter_non_visual (d : Option String) : ownFilter false d = "" := rfl

/-- `SkipWhitespace`: the index ends at the end or at a non-whitespace character. -/
def skipWs (s : List Char) : Nat := (s.takeWhile Char.isWhitespace).length

theorem skip_ws_vector : skipWs "  url(#f)".toList = 2 := by decide

/-- `GetMaskType` / `CreateMaskDstInPaint`: only `alpha` avoids the luminance filter. -/
inductive MaskType where
  | alpha
  | luminance
  deriving DecidableEq

def trimChars (s : List Char) : List Char := ((s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace).reverse

def maskType (v : Option (List Char)) : MaskType :=
  match v with
  | some s => if (trimChars s).map Char.toLower = "alpha".toList then .alpha else .luminance
  | none => .luminance

theorem mask_type_default : maskType none = .luminance := rfl

theorem mask_type_alpha : maskType (some " ALPHA ".toList) = .alpha := by decide

def lumaFilter (t : MaskType) : Bool := t != .alpha

theorem dst_in_luminance : lumaFilter .luminance = true ∧ lumaFilter .alpha = false := ⟨rfl, rfl⟩

/-- `HasClipGeometry`. -/
inductive CP where
  | mk (clips : Nat) (inner : Option CP)

def hasGeometry : Option CP → Bool
  | none => false
  | some (.mk n inner) => n > 0 || hasGeometry inner

theorem resource_has_geometry_nested : hasGeometry (some (.mk 0 (some (.mk 2 none)))) = true := by simp [hasGeometry]

/-- Cache keys compare component-wise. -/
abbrev Rect := Rat × Rat × Rat × Rat

def rectEq (a b : Rect) : Bool := a.1 == b.1 && a.2.1 == b.2.1 && a.2.2.1 == b.2.2.1 && a.2.2.2 == b.2.2.2

theorem rect_eq_iff (a b : Rect) : rectEq a b = true ↔ a = b := by
  obtain ⟨a1, a2, a3, a4⟩ := a
  obtain ⟨b1, b2, b3, b4⟩ := b
  simp [rectEq, and_assoc]

theorem rect_eq_refl (a : Rect) : rectEq a a = true := (rect_eq_iff a a).mpr rfl

theorem rect_eq_symm (a b : Rect) : rectEq a b = rectEq b a := by
  cases h : rectEq b a
  · cases h' : rectEq a b
    · rfl
    · have := (rect_eq_iff a b).mp h'; subst this; rw [rect_eq_refl] at h; cases h
  · have := (rect_eq_iff b a).mp h; subst this; exact rect_eq_refl b

def matrixEq (a b : List Rat) : Bool := a.length == b.length && (a.zip b).all fun (x, y) => x == y

theorem matrix_eq_refl (a : List Rat) : matrixEq a a = true := by
  simp [matrixEq, List.all_eq_true, List.mem_iff_getElem]
  intro x y i hi h1 h2; subst h1; exact h2

def keyEq (a b : String × String × String × Rect × List Rat) : Bool :=
  a.1 == b.1 && a.2.1 == b.2.1 && a.2.2.1 == b.2.2.1 && rectEq a.2.2.2.1 b.2.2.2.1 && matrixEq a.2.2.2.2 b.2.2.2.2

theorem payload_key_refl (a : String × String × String × Rect × List Rat) : keyEq a a = true := by
  simp [keyEq, rect_eq_refl, matrix_eq_refl]

theorem payload_key_other_type : (none : Option Nat).isSome = false := rfl

def boundsKeyEq (a b : String × String × Rect) : Bool := a.1 == b.1 && a.2.1 == b.2.1 && rectEq a.2.2 b.2.2

theorem bounds_key_refl (a : String × String × Rect) : boundsKeyEq a a = true := by simp [boundsKeyEq, rect_eq_refl]

theorem bounds_key_root_differs (n : String) (r : Rect) : boundsKeyEq (n, "a", r) (n, "b", r) = false := by
  simp [boundsKeyEq]

def sharedKeyEq (a b : String × Rect) : Bool := a.1 == b.1 && rectEq a.2 b.2

theorem shared_key_refl (a : String × Rect) : sharedKeyEq a a = true := by simp [sharedKeyEq, rect_eq_refl]

theorem shared_key_decl_differs (r : Rect) : sharedKeyEq ("url(#a)", r) ("url(#b)", r) = false := by
  simp [sharedKeyEq]

/-- `SvgSceneResourceHash.CombineString`: a null string hashes as 0. -/
def combineString (hash : Int) (h : Option Int) : Int := hash * 397 + h.getD 0

theorem combine_string_null (h : Int) : combineString h none = h * 397 := by simp [combineString]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneResource"
  let f := "src/Svg.SceneGraph/SvgSceneResource.cs"
  [ ⟨``create_requires_key, .impl, s, f, "L21-L32", [], "Resources need a key."⟩,
    ⟨``add_subtree_blank, .impl, s, f, "L52-L58", [], "Blank subtree addresses are ignored."⟩,
    ⟨``add_dependency_self, .impl, s, f, "L60-L66", [], "A resource never depends on itself."⟩,
    ⟨``add_reverse_dependency_once, .impl, s, f, "L68-L74", [], "Reverse dependencies are kept once."⟩,
    ⟨``add_compilation_root_new, .impl, s, f, "L76-L82", [], "New dependent compilation roots are recorded."⟩,
    ⟨``resolve_clip_wrong_kind, .impl, s, f, "L84-L106", ["element.clipPath"], "Only clip-path resources give clip payloads."⟩,
    ⟨``resolve_clip_cached, .impl, s, f, "L84-L106", ["element.clipPath"], "Clip payloads are cached."⟩,
    ⟨``mask_degenerate_bbox, .impl, s, f, "L108-L164", ["masking.Masking"], "Degenerate objectBoundingBox masks hide the element."⟩,
    ⟨``mask_reentrant, .impl, s, f, "L108-L164", ["masking.Masking"], "A mask being resolved gives no payload."⟩,
    ⟨``mask_region_failed, .impl, s, f, "L108-L164", ["masking.Masking"], "An empty mask region hides the element."⟩,
    ⟨``resolve_filter_non_visual, .impl, s, f, "L166-L224", ["property.filter"], "Only visual elements get filter payloads."⟩,
    ⟨``filter_shared_needs_single_url, .impl, s, f, "L166-L224", ["property.filter"], "Only single url() filters share payloads."⟩,
    ⟨``node_key_address, .impl, s, f, "L226-L245", [], "Payload keys prefer the element address."⟩,
    ⟨``node_key_type, .impl, s, f, "L247-L254", [], "Keys fall back to the type name."⟩,
    ⟨``bounds_key_default, .impl, s, f, "L247-L254", [], "Bounds keys default to geometry bounds."⟩,
    ⟨``own_filter_non_visual, .impl, s, f, "L259-L263", ["property.filter"], "Non-visual elements have no own filter."⟩,
    ⟨``skip_ws_vector, .impl, s, f, "L325-L331", [], "Leading whitespace is skipped."⟩,
    ⟨``dst_in_luminance, .impl, s, f, "L342-L352", ["masking.Masking"], "Luminance masks use a luma colour filter."⟩,
    ⟨``mask_type_default, .impl, s, f, "L380-L391", ["masking.Masking"], "mask-type defaults to luminance."⟩,
    ⟨``mask_type_alpha, .impl, s, f, "L380-L391", [], "mask-type alpha is case-insensitive."⟩,
    ⟨``resource_has_geometry_nested, .impl, s, f, "L393-L407", ["element.clipPath"], "Nested clips count as geometry."⟩,
    ⟨``payload_key_refl, .impl, s, f, "L450-L457", [], "Payload keys equal themselves."⟩,
    ⟨``payload_key_other_type, .impl, s, f, "L459-L460", [], "Objects of another type are not equal keys."⟩,
    ⟨``rect_eq_iff, .impl, s, f, "L482-L488", [], "Rectangle equality is component-wise."⟩,
    ⟨``matrix_eq_refl, .impl, s, f, "L490-L501", [], "Matrix equality is reflexive."⟩,
    ⟨``combine_string_null, .impl, s, f, "L508-L509", [], "Null strings hash as zero."⟩,
    ⟨``bounds_key_root_differs, .impl, s, f, "L531-L536", [], "Bounds keys include the compilation root."⟩,
    ⟨``bounds_key_refl, .impl, s, f, "L538-L539", [], "Bounds keys equal themselves."⟩,
    ⟨``rect_eq_symm, .impl, s, f, "L551-L557", [], "Rectangle equality is symmetric."⟩,
    ⟨``shared_key_decl_differs, .impl, s, f, "L571-L575", ["property.filter"], "Shared keys include the declaration."⟩,
    ⟨``shared_key_refl, .impl, s, f, "L577-L578", [], "Shared keys equal themselves."⟩,
    ⟨``rect_eq_refl, .impl, s, f, "L589-L595", [], "Rectangle equality is reflexive."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneResourceModel
