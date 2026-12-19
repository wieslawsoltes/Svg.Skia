import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.Part01.cs — quantified laws

  Line-stats cache keys and bounded prepared-text caches.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPreparedTextPart01Depth

/-- The identity-bearing parts of `LineStatsCacheKey`. -/
structure LineStatsKey where
  loader : Nat
  document : Nat
  altGlyph : Nat
  text : String

/-- `TryCreateLineStatsCacheKey`: no key for empty text; the document hash is 0 without an owner
    document and the element identity is included only for `altGlyph`. -/
def lineStatsKey (loaderHash : Nat) (docHash : Option Nat) (isAltGlyph : Bool) (elementHash : Nat)
    (text : String) : Option LineStatsKey :=
  if text.isEmpty then none
  else some ⟨loaderHash, docHash.getD 0, if isAltGlyph then elementHash else 0, text⟩

theorem line_stats_key_fields (lh : Nat) (dh : Option Nat) (alt : Bool) (eh : Nat) (text : String) :
    ((lineStatsKey lh dh alt eh text).isNone ↔ text.isEmpty = true) ∧
    (∀ k, lineStatsKey lh dh alt eh text = some k →
      k.text = text ∧ k.loader = lh ∧ (dh = none → k.document = 0) ∧ (alt = false → k.altGlyph = 0)) := by
  constructor
  · unfold lineStatsKey; split <;> simp_all
  · intro k h
    unfold lineStatsKey at h
    split at h
    · simp at h
    · simp only [Option.some.injEq] at h
      subst h
      refine ⟨rfl, rfl, fun hd => by simp [hd], fun ha => by simp [ha]⟩

def trim {E : Type} (limit : Nat) (cache : List E) : List E := if cache.length > limit then [] else cache

/-- `TrimLineStatsCacheIfNeeded` (`LineStatsCacheLimit = 4096`). -/
theorem trim_line_stats_cache_bounded {E : Type} (cache : List E) :
    (trim 4096 cache).length ≤ 4096 ∧ (cache.length ≤ 4096 → trim 4096 cache = cache) ∧
    (4096 < cache.length → trim 4096 cache = []) := by
  unfold trim; split <;> simp_all <;> omega

/-- `TrimNaturalTextAdvanceCacheIfNeeded` (`NaturalTextAdvanceCacheLimit = 2048`). -/
theorem trim_natural_text_cache_bounded {E : Type} (cache : List E) :
    (trim 2048 cache).length ≤ 2048 ∧ (cache.length ≤ 2048 → trim 2048 cache = cache) ∧
    (2048 < cache.length → trim 2048 cache = []) := by
  unfold trim; split <;> simp_all <;> omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.Part01"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.PreparedText.Part01.cs"
  [ ⟨``line_stats_key_fields, .impl, s, f, "L392-L438", [], "Line-stats keys exist only for non-empty text and include identities only where needed."⟩,
    ⟨``trim_line_stats_cache_bounded, .impl, s, f, "L440-L446", [], "The line-stats cache is cleared only past 4096 entries."⟩,
    ⟨``trim_natural_text_cache_bounded, .impl, s, f, "L448-L454", [], "The natural text advance cache is cleared only past 2048 entries."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPreparedTextPart01Depth
