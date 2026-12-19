import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/SkiaModel.Caching.Part03.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.SkiaModelCachingPart03Depth

/-- `TryAddPaintRevision`: null paints add word 0; otherwise the paint revision, if any. -/
def paintWord (paint : Option Nat) (revision : Nat → Option Nat) : Option Nat :=
  match paint with
  | none => some 0
  | some p => revision p

theorem paint_word_spec (rev : Nat → Option Nat) :
    paintWord none rev = some 0 ∧ (∀ x, paintWord (some x) rev = rev x) := by
  simp [paintWord]

/-- `CreateRenderPaint`: a missing colour becomes `SKColor.Empty`. -/
def renderColor {C K : Type} (color : Option C) (toColor : C → K) (empty : K) : K := (color.map toColor).getD empty

theorem render_color_spec {C K : Type} (f : C → K) (e : K) :
    renderColor none f e = e ∧ ∀ x, renderColor (some x) f e = f x := by
  simp [renderColor]

/-- A native-object cache entry: revision, object, handle alive. -/
structure Entry (V : Type) where
  rev : Nat
  obj : V
  alive : Bool

/-- Revision-validated lookup shared by `GetRenderPaint`, `GetRenderShader`, `GetRenderPathEffect`
    and `GetRenderPath`: `(returned, entry')`. -/
def lookup {V : Type} (e : Option (Entry V)) (rev : Nat) (create : Option V) : Option V × Option (Entry V) :=
  match e with
  | some en =>
    if en.rev = rev ∧ en.alive = true then (some en.obj, e)
    else match create with
      | none => (none, e)
      | some c => (some c, some ⟨rev, c, true⟩)
  | none =>
    match create with
    | none => (none, none)
    | some c => (some c, some ⟨rev, c, true⟩)

/-- Lookups never return an object cached for another revision or with a dead handle. -/
theorem lookup_never_stale {V : Type} (e : Option (Entry V)) (rev : Nat) (create : Option V) (v : V)
    (h : (lookup e rev create).1 = some v) :
    create = some v ∨ ∃ en, e = some en ∧ en.rev = rev ∧ en.alive = true ∧ en.obj = v := by
  unfold lookup at h
  split at h
  · rename_i en
    split at h
    · rename_i hc
      simp only [Option.some.injEq] at h
      exact Or.inr ⟨en, rfl, hc.1, hc.2, h⟩
    · split at h
      · simp at h
      · simp only [Option.some.injEq] at h; subst h; exact Or.inl rfl
  · split at h
    · simp at h
    · simp only [Option.some.injEq] at h; subst h; exact Or.inl rfl

/-- After a successful lookup, the same revision hits the cache. -/
theorem lookup_stable {V : Type} (e : Option (Entry V)) (rev : Nat) (create create' : Option V) (v : V)
    (h : (lookup e rev create).1 = some v) : (lookup (lookup e rev create).2 rev create').1 = some v := by
  cases e with
  | none =>
    cases create with
    | none => simp [lookup] at h
    | some c => simp only [lookup, Option.some.injEq] at h; subst h; simp [lookup]
  | some en =>
    by_cases hc : en.rev = rev ∧ en.alive = true
    · simp only [lookup, hc, and_self, ↓reduceIte, Option.some.injEq] at h ⊢
      exact h
    · cases create with
      | none => simp [lookup, hc] at h
      | some c => simp only [lookup, hc, ↓reduceIte, Option.some.injEq] at h ⊢; subst h; simp

/-- `GetRenderPaint` routing: complex paints bypass the cache unless complex caching is on
    and they have a revision. -/
def paintCached (simple complexEnabled revisionOk : Bool) : Bool :=
  simple || (complexEnabled && revisionOk)

theorem paint_cached_spec (s c r : Bool) :
    paintCached s c r = false ↔ s = false ∧ (c = false ∨ r = false) := by
  cases s <;> cases c <;> cases r <;> decide

/-- `GetRenderShader` / `GetRenderPathEffect`: uncacheable resources are converted directly. -/
def cacheOrDirect {V : Type} (revision : Option Nat) (e : Option (Entry V)) (create : Option V) : Option V :=
  match revision with
  | none => create
  | some r => (lookup e r create).1

theorem cache_or_direct_uncacheable {V : Type} (e : Option (Entry V)) (create : Option V) :
    cacheOrDirect none e create = create := rfl

theorem shader_cache_never_stale {V : Type} (r : Nat) (e : Option (Entry V)) (create : Option V) (v : V)
    (h : cacheOrDirect (some r) e create = some v) :
    create = some v ∨ ∃ en, e = some en ∧ en.rev = r ∧ en.alive = true ∧ en.obj = v :=
  lookup_never_stale e r create v h

theorem path_effect_cache_stable {V : Type} (r : Nat) (e : Option (Entry V)) (create c' : Option V) (v : V)
    (h : (lookup e r create).1 = some v) : cacheOrDirect (some r) (lookup e r create).2 c' = some v :=
  lookup_stable e r create c' v h

/-- `GetRenderPath`: an identity miss with a live value-cache hit reuses that path and records it
    under the identity key. -/
def pathLookup {V : Type} (identity : Option (Entry V)) (rev : Nat) (valueHit : Option V) (create : V) :
    V × Entry V :=
  match identity with
  | some en => if en.rev = rev ∧ en.alive = true then (en.obj, en) else
      match valueHit with
      | some v => (v, ⟨rev, v, true⟩)
      | none => (create, ⟨rev, create, true⟩)
  | none =>
    match valueHit with
    | some v => (v, ⟨rev, v, true⟩)
    | none => (create, ⟨rev, create, true⟩)

theorem path_lookup_records_identity {V : Type} (i : Option (Entry V)) (rev : Nat) (vh : Option V) (c : V) :
    (pathLookup i rev vh c).2.obj = (pathLookup i rev vh c).1 ∧ (pathLookup i rev vh c).2.rev = rev := by
  unfold pathLookup
  split
  · rename_i en
    split
    · rename_i hc; exact ⟨rfl, hc.1⟩
    · split <;> simp
  · split <;> simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaModel.Caching.Part03"
  let f := "src/Svg.Skia/SkiaModel.Caching.Part03.cs"
  [ ⟨``paint_word_spec, .impl, s, f, "L13-L28", [], "Null paints hash as 0; others contribute their revision or abort."⟩,
    ⟨``render_color_spec, .impl, s, f, "L30-L60", [], "Paints without a colour render with SKColor.Empty."⟩,
    ⟨``lookup_never_stale, .impl, s, f, "L62-L100", [], "Native paint lookups never return objects for another revision or a dead handle."⟩,
    ⟨``paint_cached_spec, .impl, s, f, "L62-L100", [], "Complex paints bypass the cache unless complex caching applies."⟩,
    ⟨``shader_cache_never_stale, .impl, s, f, "L102-L133", [], "Native shader lookups never return stale objects."⟩,
    ⟨``cache_or_direct_uncacheable, .impl, s, f, "L102-L133", [], "Shaders without a revision are converted directly."⟩,
    ⟨``path_effect_cache_stable, .impl, s, f, "L168-L199", [], "A converted path effect is reused at the same revision."⟩,
    ⟨``lookup_stable, .impl, s, f, "L168-L199", [], "After a successful lookup, the same revision hits the cache."⟩,
    ⟨``path_lookup_records_identity, .impl, s, f, "L234-L277", [], "The returned native path is always recorded under its identity at the current revision."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaModelCachingPart03Depth
