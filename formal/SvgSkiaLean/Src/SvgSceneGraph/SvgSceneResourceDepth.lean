import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneResource.cs — quantified laws

  Single-`url()` filter declarations, whitespace skipping, mask paints and types, clip geometry
  and payload cache-key equality.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneResourceDepth

/-- `SkipWhitespace(value, ref index)`. -/
def skipWs (v : List Char) (i : Nat) : Nat :=
  if h : i < v.length then (if v[i].isWhitespace then skipWs v (i + 1) else i) else i
termination_by v.length - i

/-- The index only moves forward over whitespace, stays within the text, and stops at the end
    or at a non-whitespace character. -/
theorem skip_ws_spec (v : List Char) (i : Nat) (hi : i ≤ v.length) :
    i ≤ skipWs v i ∧ skipWs v i ≤ v.length ∧
    (∀ j (hj : j < v.length), i ≤ j → j < skipWs v i → v[j].isWhitespace = true) ∧
    (∀ h : skipWs v i < v.length, v[skipWs v i].isWhitespace = false) := by
  induction h : v.length - i generalizing i with
  | zero =>
    have hi' : ¬ i < v.length := by omega
    have e : skipWs v i = i := by rw [skipWs.eq_def]; simp [hi']
    rw [e]
    exact ⟨Nat.le_refl _, hi, fun j _ h1 h2 => absurd h2 (by omega), fun h => absurd h hi'⟩
  | succ n ih =>
    have hlt : i < v.length := by omega
    rw [skipWs.eq_def]
    simp only [hlt, dite_true]
    split
    · rename_i hw
      obtain ⟨a, b, c, d⟩ := ih (i + 1) (by omega) (by omega)
      refine ⟨by omega, b, fun j hj h1 h2 => ?_, d⟩
      by_cases hji : j = i
      · subst hji; exact hw
      · exact c j hj (by omega) h2
    · rename_i hw
      exact ⟨Nat.le_refl _, by omega, fun j _ h1 h2 => absurd h2 (by omega),
        fun _ => by simpa using hw⟩

/-- The `url(` body scan: everything up to the first `)` outside quotes. -/
def scanUrl : List Char → Option Char → List Char → Option (List Char × List Char)
  | [], _, _ => none
  | c :: cs, some q, acc => scanUrl cs (if c = q then none else some q) (acc ++ [c])
  | c :: cs, none, acc =>
    if c = '"' ∨ c = '\'' then scanUrl cs (some c) (acc ++ [c])
    else if c = ')' then some (acc, cs)
    else scanUrl cs none (acc ++ [c])

theorem scan_url_split (s : List Char) (q : Option Char) (acc inner rest : List Char)
    (h : scanUrl s q acc = some (inner, rest)) : ∃ mid, inner = acc ++ mid ∧ s = mid ++ ')' :: rest := by
  induction s generalizing q acc with
  | nil => simp [scanUrl] at h
  | cons c cs ih =>
    cases q with
    | some q =>
      obtain ⟨mid, h1, h2⟩ := ih _ _ h
      exact ⟨c :: mid, by simp [h1], by simp [h2]⟩
    | none =>
      simp only [scanUrl] at h
      split at h
      · obtain ⟨mid, h1, h2⟩ := ih _ _ h
        exact ⟨c :: mid, by simp [h1], by simp [h2]⟩
      · split at h
        · rename_i hc
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          obtain ⟨rfl, rfl⟩ := h
          exact ⟨[], by simp, by simp [hc]⟩
        · obtain ⟨mid, h1, h2⟩ := ih _ _ h
          exact ⟨c :: mid, by simp [h1], by simp [h2]⟩

def url : List Char := ['u', 'r', 'l', '(']

/-- `IsSingleUrlFilterDeclaration`; `clean` trims and unquotes the inner text and `uriOk` is
    `Uri.TryCreate`. -/
def isSingleUrlFilter (clean : List Char → List Char) (uriOk : List Char → Bool) (v : List Char) : Bool :=
  let w := v.dropWhile Char.isWhitespace
  if (w.take 4).map Char.toLower ≠ url then false else
  match scanUrl (w.drop 4) none [] with
  | none => false
  | some (inner, rest) => !(clean inner).isEmpty && uriOk (clean inner) && rest.all Char.isWhitespace

/-- An accepted declaration is optional whitespace, `url(` (any case), a body whose cleaned
    form is a non-empty valid URI, `)`, and nothing but whitespace after it. -/
theorem single_url_filter_shape (clean : List Char → List Char) (uriOk : List Char → Bool) (v : List Char)
    (h : isSingleUrlFilter clean uriOk v = true) :
    ∃ ws pre inner rest, v = ws ++ pre ++ inner ++ ')' :: rest ∧ (∀ c ∈ ws, c.isWhitespace = true) ∧
      pre.map Char.toLower = url ∧ clean inner ≠ [] ∧ uriOk (clean inner) = true ∧
      (∀ c ∈ rest, c.isWhitespace = true) := by
  unfold isSingleUrlFilter at h
  simp only at h
  split at h
  · simp at h
  · rename_i hpre
    simp only [ne_eq, Decidable.not_not] at hpre
    split at h
    · simp at h
    · rename_i inner rest hs
      simp only [Bool.and_eq_true, Bool.not_eq_true', List.isEmpty_eq_false_iff, List.all_eq_true] at h
      obtain ⟨⟨hne, hu⟩, hr⟩ := h
      obtain ⟨mid, hm1, hm2⟩ := scan_url_split _ _ _ _ _ hs
      simp only [List.nil_append] at hm1
      subst hm1
      refine ⟨v.takeWhile Char.isWhitespace, (v.dropWhile Char.isWhitespace).take 4, inner, rest, ?_,
        fun c hc => List.all_eq_true.mp List.all_takeWhile c hc, hpre, hne, hu, hr⟩
      rw [List.append_assoc, List.append_assoc, ← hm2, List.take_append_drop, List.takeWhile_append_dropWhile]

inductive MaskType | alpha | luminance
  deriving DecidableEq

structure MaskPaint where
  dstIn : Bool
  lumaFilter : Bool

/-- `CreateMaskDstInPaint`. -/
def maskDstInPaint (t : MaskType) : MaskPaint := ⟨true, t ≠ .alpha⟩

theorem mask_dst_in_paint_luma (t : MaskType) :
    (maskDstInPaint t).dstIn = true ∧ ((maskDstInPaint t).lumaFilter = true ↔ t = .luminance) := by
  cases t <;> simp [maskDstInPaint]

/-- `GetMaskType` (`norm` is `Trim()` + case folding). -/
def maskType (blank : String → Bool) (norm : String → String) (style : Option String) : MaskType :=
  match style with
  | some s => if blank s then .luminance else if norm s = "alpha" then .alpha else .luminance
  | none => .luminance

theorem mask_type_alpha_iff (blank : String → Bool) (norm : String → String) (style : Option String) :
    maskType blank norm style = .alpha ↔ ∃ s, style = some s ∧ blank s = false ∧ norm s = "alpha" := by
  cases style with
  | none => simp [maskType]
  | some s => cases hb : blank s <;> by_cases hn : norm s = "alpha" <;> simp [maskType, hb, hn]

/-- `HasClipGeometry` along the nested `Clip` chain (each entry a `Clips.Count`). -/
def resourceClipGeometry : List Nat → Bool
  | [] => false
  | n :: rest => if n > 0 then true else resourceClipGeometry rest

theorem resource_clip_geometry_iff (chain : List Nat) :
    resourceClipGeometry chain = true ↔ ∃ n ∈ chain, 0 < n := by
  induction chain with
  | nil => simp [resourceClipGeometry]
  | cons n rest ih => by_cases h : n > 0 <;> simp [resourceClipGeometry, h, ih] <;> omega

/-- `SvgSceneResourcePayloadCacheKey.Equals(object)`: `none` is an object of another type. -/
def equalsObject {K : Type} [DecidableEq K] (k : K) (obj : Option K) : Bool :=
  match obj with
  | some o => decide (k = o)
  | none => false

theorem equals_object_iff {K : Type} [DecidableEq K] (k : K) (obj : Option K) :
    (equalsObject k obj = true ↔ obj = some k) ∧ equalsObject k (some k) = true := by
  cases obj with
  | none => simp [equalsObject]
  | some o => constructor <;> simp [equalsObject, eq_comm]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneResource"
  let f := "src/Svg.SceneGraph/SvgSceneResource.cs"
  [ ⟨``single_url_filter_shape, .impl, s, f, "L265-L323", [], "A single-url filter declaration is url( a valid non-empty URI ) with only whitespace around."⟩,
    ⟨``skip_ws_spec, .impl, s, f, "L325-L331", [], "Whitespace skipping advances over whitespace only and stops at the end or a non-space."⟩,
    ⟨``mask_dst_in_paint_luma, .impl, s, f, "L342-L352", [], "Mask paints always use DstIn and add a luma filter exactly for luminance masks."⟩,
    ⟨``mask_type_alpha_iff, .impl, s, f, "L380-L391", [], "Masks are alpha masks only when mask-type is non-blank and equals alpha."⟩,
    ⟨``resource_clip_geometry_iff, .impl, s, f, "L393-L407", [], "Clip geometry exists when some clip along the nested chain has clips."⟩,
    ⟨``equals_object_iff, .impl, s, f, "L459-L460", [], "Payload cache keys equal only keys of the same type with equal fields."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneResourceDepth
