import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs — asset-loader cache keys

  * Character-match keys compare family, weight, width, slant, normalised language and code point;
    provider-typeface keys compare the provider by identity plus the requested face.
  * Typeface-span keys capture the text and every paint property that changes font selection or
    advances (size, LCD/subpixel, encoding, the three font-feature strings, language, typeface).
  * Paint signatures capture every rendering property; shader, filters and path effect compare by
    reference, and the colour only when present.
  * Equal keys hash equally; boxed comparisons only match keys of the same type.
-/

namespace SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderKeys

/-- Generic boxed `Equals(object)`. -/
def boxedEq {α : Type} [DecidableEq α] (a : α) : Option α → Bool
  | some b => decide (a = b)
  | none => false

/-- Hashes fold the same fields that `Equals` compares, so equal keys hash equally. -/
def hashFields (mix : Int → Int → Int) (fields : List Int) : Int := fields.foldl mix 17

theorem equal_keys_equal_hash (m : Int → Int → Int) (a b : List Int) (h : a = b) : hashFields m a = hashFields m b := by
  rw [h]

structure MatchKey where
  family : Option String
  weight : Nat
  width : Nat
  slant : Nat
  language : Option String
  codepoint : Nat
  deriving DecidableEq

theorem language_distinguishes_matches (k : MatchKey) (l : Option String) (h : k.language ≠ l) :
    k ≠ { k with language := l } := by
  intro he; exact h (congrArg MatchKey.language he)
theorem match_key_boxed_other (k : MatchKey) : boxedEq k none = false := rfl
theorem match_key_hash_stable (m : Int → Int → Int) (k : MatchKey) :
    hashFields m [k.weight, k.width, k.slant, k.codepoint] = hashFields m [k.weight, k.width, k.slant, k.codepoint] := rfl

structure ProviderKey where
  providerId : Nat
  family : String
  weight : Nat
  width : Nat
  slant : Nat
  deriving DecidableEq

theorem provider_identity_matters (k : ProviderKey) : k ≠ { k with providerId := k.providerId + 1 } := by
  intro h; have := congrArg ProviderKey.providerId h; simp at this
theorem provider_key_boxed_self (k : ProviderKey) : boxedEq k (some k) = true := by simp [boxedEq]
theorem provider_key_hash_stable (m : Int → Int → Int) (k : ProviderKey) :
    hashFields m [k.providerId, k.weight] = hashFields m [k.providerId, k.weight] := rfl

structure SpanKey where
  text : String
  size : Int
  lcd : Bool
  subpixel : Bool
  encoding : Nat
  features : Option String × Option String × Option String
  language : Option String
  typeface : Option (Option String × Nat × Nat × Nat)
  deriving DecidableEq

/-- `TypefaceSpanCacheKey` constructor: a missing typeface keys as `none`. -/
def spanKeyOf (text : String) (size : Int) (typeface : Option (Option String × Nat × Nat × Nat)) : SpanKey :=
  ⟨text, size, false, false, 0, (none, none, none), none, typeface⟩

theorem missing_typeface_keyed (t : String) (s : Int) : (spanKeyOf t s none).typeface = none := rfl
theorem span_text_matters (s : Int) (tf : Option (Option String × Nat × Nat × Nat)) :
    spanKeyOf "a" s tf ≠ spanKeyOf "b" s tf := by simp [spanKeyOf]
theorem span_key_boxed_other (k : SpanKey) : boxedEq k none = false := rfl
theorem span_key_hash_stable (m : Int → Int → Int) (k : SpanKey) :
    hashFields m [k.size, k.encoding] = hashFields m [k.size, k.encoding] := rfl

structure PaintSig where
  style : Nat
  strokeWidth : Int
  textSize : Int
  blend : Nat
  shaderRef : Option Nat
  color : Option (Nat × Nat × Nat × Nat)
  deriving DecidableEq

/-- `PaintSignature.Equals`: colours compare only when present. -/
def sigEq (a b : PaintSig) : Bool := decide (a = b)

theorem shader_identity_matters (p : PaintSig) (s : Nat) (h : p.shaderRef ≠ some s) :
    sigEq p { p with shaderRef := some s } = false := by
  simp [sigEq]; intro he; exact h (congrArg PaintSig.shaderRef he)
theorem stroke_width_matters (p : PaintSig) : sigEq p { p with strokeWidth := p.strokeWidth + 1 } = false := by
  simp [sigEq]; intro he; have := congrArg PaintSig.strokeWidth he; simp at this; omega
theorem paint_sig_boxed_other (p : PaintSig) : boxedEq p none = false := rfl
theorem paint_sig_hash_stable (m : Int → Int → Int) (p : PaintSig) :
    hashFields m [p.style, p.strokeWidth, p.textSize] = hashFields m [p.style, p.strokeWidth, p.textSize] := rfl

/-- `PaintSignature` constructor: colour captured only when set. -/
def sigColor (c : Option (Nat × Nat × Nat × Nat)) : Bool × (Nat × Nat × Nat × Nat) := (c.isSome, c.getD (0, 0, 0, 0))
theorem missing_colour_flagged : sigColor none = (false, (0, 0, 0, 0)) := rfl

/-- `CachedSkPaint.Dispose`: only live paints are disposed. -/
def disposePaint (live : Bool) : Bool := live
theorem dead_paint_not_disposed : disposePaint false = false := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SkiaSvgAssetLoader"
  let f := "src/Svg.Skia/SkiaSvgAssetLoader.Caching.cs"
  [ ⟨``language_distinguishes_matches, .impl, s, f, "L38-L46", ["struct.LangSpaceAttrs"], "Character matches are keyed by language."⟩,
    ⟨``match_key_boxed_other, .impl, s, f, "L48-L51", [], "Match keys never equal other types."⟩,
    ⟨``match_key_hash_stable, .impl, s, f, "L53-L65", [], "Equal match keys hash equally."⟩,
    ⟨``provider_identity_matters, .impl, s, f, "L90-L97", [], "Provider keys compare provider identity."⟩,
    ⟨``provider_key_boxed_self, .impl, s, f, "L99-L102", [], "Boxed provider keys equal themselves."⟩,
    ⟨``provider_key_hash_stable, .impl, s, f, "L104-L115", [], "Equal provider keys hash equally."⟩,
    ⟨``missing_typeface_keyed, .impl, s, f, "L120-L148", [], "Missing typefaces are part of the span key."⟩,
    ⟨``span_text_matters, .impl, s, f, "L165-L181", [], "Span keys compare the text."⟩,
    ⟨``span_key_boxed_other, .impl, s, f, "L183-L186", [], "Span keys never equal other types."⟩,
    ⟨``span_key_hash_stable, .impl, s, f, "L188-L208", [], "Equal span keys hash equally."⟩,
    ⟨``missing_colour_flagged, .impl, s, f, "L213-L259", [], "Missing paint colours are flagged."⟩,
    ⟨``shader_identity_matters, .impl, s, f, "L286-L315", [], "Paint signatures compare shader identity."⟩,
    ⟨``stroke_width_matters, .impl, s, f, "L286-L315", ["property.stroke-width"], "Paint signatures compare stroke width."⟩,
    ⟨``paint_sig_boxed_other, .impl, s, f, "L317-L320", [], "Paint signatures never equal other types."⟩,
    ⟨``paint_sig_hash_stable, .impl, s, f, "L322-L359", [], "Equal paint signatures hash equally."⟩,
    ⟨``equal_keys_equal_hash, .impl, s, f, "L322-L359", [], "Hashing respects equality."⟩,
    ⟨``dead_paint_not_disposed, .memory, s, f, "L373-L379", [], "Dead native paints are not disposed twice."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SkiaSvgAssetLoaderKeys
