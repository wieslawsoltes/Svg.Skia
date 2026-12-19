import SvgSkiaLean.Core.LawEntry

/-!
  # SkiaModel helpers in the split part files

  * `SkiaModel.Part01.cs`: typeface style matching. `CompareStyleMatch` is the lexicographic
    order on (slant mismatch, |Δweight|, |Δwidth|) (CSS 2 font matching as used by SVG 1.1 §20),
    `IsExactStyleMatch` and `IsAcceptableResolvedFamily`.
  * `SkiaModel.Part03.cs`: shim ↔ SkiaSharp enum mapping (round trip) and text-blob disposal.
  * `SkiaModel.Part05.cs`: `ToWireframePaint` keeps the paint's geometry but forces a hairline
    grey stroke.
  * `SkiaModel.Caching.Part02.cs`: revision hashing of path effects is cycle-safe.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelHelpers

/-! ## Typeface style matching -/

structure Style where
  slant : Nat
  weight : Int
  width : Int

def dist (a b : Int) : Int := if a - b < 0 then b - a else a - b

theorem dist_nonneg (a b : Int) : 0 ≤ dist a b := by unfold dist; split <;> omega

/-- The `CompareStyleMatch` key: smaller is better. -/
def key (c r : Style) : Nat × Int × Int := (if c.slant = r.slant then 0 else 1, dist c.weight r.weight, dist c.width r.width)

/-- `CompareStyleMatch(candidate, current, requested) < 0`. -/
def better (cand cur r : Style) : Bool :=
  let a := key cand r
  let b := key cur r
  decide (a.1 < b.1) || (decide (a.1 = b.1) && (decide (a.2.1 < b.2.1) || (decide (a.2.1 = b.2.1) && decide (a.2.2 < b.2.2))))

def exact (c r : Style) : Bool := c.slant == r.slant && c.weight == r.weight && c.width == r.width

/-- `IsBetterStyleMatch` is irreflexive, so ties keep the current typeface. -/
theorem better_irreflexive (c r : Style) : better c c r = false := by
  simp [better]

/-- Nothing beats an exact style match. -/
theorem exact_match_optimal (c cur r : Style) (h : exact c r = true) : better cur c r = false := by
  rcases c with ⟨cs, cw, cd⟩
  rcases r with ⟨rs, rw, rd⟩
  simp only [exact, Bool.and_eq_true, beq_iff_eq] at h
  obtain ⟨⟨rfl, rfl⟩, rfl⟩ := h
  have h1 := dist_nonneg cur.weight cw
  have h2 := dist_nonneg cur.width cd
  have h3 : dist cw cw = 0 := by simp [dist]
  have h4 : dist cd cd = 0 := by simp [dist]
  simp only [better, key]
  simp [h3, h4]; omega

/-- A slant match beats any slant mismatch regardless of weight and width. -/
theorem slant_dominates (c cur r : Style) (hc : c.slant = r.slant) (hcur : cur.slant ≠ r.slant) :
    better c cur r = true := by
  simp [better, key, hc, hcur]

/-- `IsAcceptableResolvedFamily`: generic names are always acceptable; otherwise the resolved family
    must equal the request (case-insensitively; `eqi` abstracts the comparison). -/
def acceptable (isGeneric isBrowserGeneric familyMatches : Bool) : Bool := isGeneric || isBrowserGeneric || familyMatches

theorem generic_always_acceptable (b m : Bool) : acceptable true b m = true := rfl

theorem substituted_family_rejected : acceptable false false false = false := rfl

/-! ## Enum mapping -/

inductive Fill | winding | evenOdd | inverseWinding | inverseEvenOdd
  deriving DecidableEq, Repr

inductive SkFill | winding | evenOdd | inverseWinding | inverseEvenOdd
  deriving DecidableEq, Repr

def toSk : Fill → SkFill | .evenOdd => .evenOdd | _ => .winding
def fromSk : SkFill → Fill | .evenOdd => .evenOdd | _ => .winding

/-- `ToSKPathFillType` ∘ `FromSKPathFillType` round-trips the two SVG fill rules. -/
theorem fill_round_trip (f : Fill) (h : f = .winding ∨ f = .evenOdd) : fromSk (toSk f) = f := by
  rcases h with rfl | rfl <;> rfl

inductive ClipOp | difference | intersect
  deriving DecidableEq, Repr

/-- `ToSKClipOperation` is injective on the defined values (the fallback is `Difference`). -/
def clipOpCode : ClipOp → Nat | .difference => 0 | .intersect => 1

theorem clip_op_injective (a b : ClipOp) (h : clipOpCode a = clipOpCode b) : a = b := by
  cases a <;> cases b <;> simp_all [clipOpCode]

/-- `DisposeCachedTextBlob`: disposes only live (non-null handle) blobs. -/
def disposesBlob (present liveHandle : Bool) : Bool := present && liveHandle

theorem dead_blob_not_disposed (p : Bool) : disposesBlob p false = false := by cases p <;> rfl

/-! ## Wireframe paint -/

structure Paint where
  stroke : Bool
  strokeWidth : Nat
  miter : Nat
  color : Nat × Nat × Nat × Nat
  cap : Nat
  join : Nat

/-- `ToWireframePaint`: hairline grey stroke; a missing source paint gives butt/miter/4. -/
def wireframe (src : Option Paint) : Paint :=
  { stroke := true, strokeWidth := 0, color := (128, 128, 128, 255),
    miter := (src.map (·.miter)).getD 4, cap := (src.map (·.cap)).getD 0, join := (src.map (·.join)).getD 0 }

theorem wireframe_hairline (src : Option Paint) :
    (wireframe src).stroke = true ∧ (wireframe src).strokeWidth = 0 ∧ (wireframe src).color = (128, 128, 128, 255) := by
  simp [wireframe]

theorem wireframe_keeps_geometry (p : Paint) :
    (wireframe (some p)).miter = p.miter ∧ (wireframe (some p)).cap = p.cap ∧ (wireframe (some p)).join = p.join := by
  simp [wireframe]

theorem wireframe_default_miter : (wireframe none).miter = 4 := rfl

/-! ## Revision hashing -/

/-- `TryGetPathEffectRevision`: null hashes to 0; a revisit (cycle) or an unknown effect fails. -/
def pathEffectRevision (effect : Option Nat) (visited : List Nat) (isDash : Bool) (hash : Nat → Nat) : Option Nat :=
  match effect with
  | none => some 0
  | some e => if e ∈ visited then none else if isDash then some (hash e) else none

theorem null_effect_revision (v : List Nat) (d : Bool) (h : Nat → Nat) : pathEffectRevision none v d h = some 0 := rfl

theorem cyclic_effect_fails (e : Nat) (v : List Nat) (d : Bool) (h : Nat → Nat) (hv : e ∈ v) :
    pathEffectRevision (some e) v d h = none := by
  simp [pathEffectRevision, hv]

theorem unknown_effect_uncacheable (e : Nat) (v : List Nat) (h : Nat → Nat) : pathEffectRevision (some e) v false h = none := by
  simp [pathEffectRevision]

/-! ## Interaction dispatcher -/

/-- `SetCurrentCursor` raises `CursorChanged` only on an actual change. -/
def cursorEvent (current next : Option String) : Option (Option String × Option String) :=
  if current = next then none else some (current, next)

theorem same_cursor_silent (c : Option String) : cursorEvent c c = none := by simp [cursorEvent]

theorem cursor_event_reports_change (c n : Option String) (h : c ≠ n) : cursorEvent c n = some (c, n) := by
  simp [cursorEvent, h]

/-- `FocusElement`: non-focusable targets clear focus instead of focusing. -/
def focusTarget {E : Type} (element : Option E) (focusable : E → Bool) : Option E :=
  match element with | some e => if focusable e then some e else none | none => none

theorem unfocusable_not_focused {E : Type} (e : E) (f : E → Bool) (h : f e = false) : focusTarget (some e) f = none := by
  simp [focusTarget, h]

/-- `SvgEventCallerRegistry.Invoke`: an action runs only when registered with the matching arity. -/
def invoke (registered : Option Nat) (arity : Nat) : Bool := registered == some arity

theorem unregistered_not_invoked (a : Nat) : invoke none a = false := rfl

theorem arity_mismatch_not_invoked (r a : Nat) (h : r ≠ a) : invoke (some r) a = false := by
  simp [invoke, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel"
  let i := "Svg.Skia/Interaction"
  [ ⟨``better_irreflexive, .impl, s, "src/Svg.Skia/SkiaModel.Part01.cs", "L211-L248", ["attribute.font-style"],
      "IsBetterStyleMatch is irreflexive: ties keep the current typeface."⟩,
    ⟨``exact_match_optimal, .impl, s, "src/Svg.Skia/SkiaModel.Part01.cs", "L204-L248", ["attribute.font-weight"],
      "No typeface beats an exact style match."⟩,
    ⟨``slant_dominates, .impl, s, "src/Svg.Skia/SkiaModel.Part01.cs", "L224-L253", ["attribute.font-style"],
      "Slant agreement outranks weight and width distance."⟩,
    ⟨``generic_always_acceptable, .impl, s, "src/Svg.Skia/SkiaModel.Part01.cs", "L255-L260", ["attribute.font-family"],
      "Generic family names accept any resolved typeface."⟩,
    ⟨``substituted_family_rejected, .impl, s, "src/Svg.Skia/SkiaModel.Part01.cs", "L255-L260", ["attribute.font-family"],
      "A substituted (different) family is rejected for a non-generic request."⟩,
    ⟨``fill_round_trip, .backend, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L309-L326", ["property.fill-rule"],
      "Path fill types round-trip through SkiaSharp."⟩,
    ⟨``clip_op_injective, .backend, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L299-L307", [],
      "ToSKClipOperation keeps the two clip operations distinct."⟩,
    ⟨``dead_blob_not_disposed, .memory, s, "src/Svg.Skia/SkiaModel.Part03.cs", "L291-L297", [],
      "Cached text blobs with a dead handle are not disposed again."⟩,
    ⟨``wireframe_hairline, .backend, s, "src/Svg.Skia/SkiaModel.Part05.cs", "L53-L75", [],
      "Wireframe paint is a grey hairline stroke."⟩,
    ⟨``wireframe_keeps_geometry, .backend, s, "src/Svg.Skia/SkiaModel.Part05.cs", "L53-L75", [],
      "Wireframe paint keeps the source miter, cap and join."⟩,
    ⟨``wireframe_default_miter, .backend, s, "src/Svg.Skia/SkiaModel.Part05.cs", "L53-L75", ["property.stroke-miterlimit"],
      "Without a source paint the wireframe uses the initial miter limit 4."⟩,
    ⟨``null_effect_revision, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part02.cs", "L13-L50", [],
      "A null path effect has revision 0."⟩,
    ⟨``cyclic_effect_fails, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part02.cs", "L13-L50", [],
      "Revision hashing fails on cycles instead of recursing forever."⟩,
    ⟨``unknown_effect_uncacheable, .perf, s, "src/Svg.Skia/SkiaModel.Caching.Part02.cs", "L13-L50", [],
      "Unknown path effects are not cacheable."⟩,
    ⟨``same_cursor_silent, .impl, i, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs", "L645-L655", ["property.cursor"],
      "SetCurrentCursor does not raise CursorChanged without a change."⟩,
    ⟨``cursor_event_reports_change, .impl, i, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs", "L645-L655", ["property.cursor"],
      "CursorChanged reports the previous and new cursor."⟩,
    ⟨``unfocusable_not_focused, .impl, i, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs", "L529-L539", [],
      "FocusElement never focuses a non-focusable element."⟩,
    ⟨``unregistered_not_invoked, .impl, i, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs", "L793-L817", [],
      "Invoke ignores unregistered RPC ids."⟩,
    ⟨``arity_mismatch_not_invoked, .impl, i, "src/Svg.Skia/Interaction/SvgInteractionDispatcher.cs", "L793-L817", [],
      "Invoke ignores actions registered with another signature."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelHelpers
