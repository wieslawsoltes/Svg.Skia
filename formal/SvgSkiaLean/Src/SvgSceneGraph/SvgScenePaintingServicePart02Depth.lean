import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs — quantified laws

  Visible-overflow pattern tiles: bounded repeat searches and copies only when they add content.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingServicePart02Depth

/-- `MaxVisiblePatternOverflowCopies`. -/
def maxCopies : Int := 256

/-- `IsRepeatSearchTooLarge` (64-bit arithmetic, exact here). -/
def repeatSearchTooLarge (minX maxX minY maxY : Int) : Bool :=
  let w := maxX - minX + 1
  let h := maxY - minY + 1
  decide (w ≤ 0) || decide (h ≤ 0) || decide (w * h > maxCopies)

/-- An accepted search grid is non-empty with at most 256 cells, so each side is at most 256. -/
theorem repeat_search_bounded (minX maxX minY maxY : Int)
    (h : repeatSearchTooLarge minX maxX minY maxY = false) :
    1 ≤ maxX - minX + 1 ∧ 1 ≤ maxY - minY + 1 ∧ (maxX - minX + 1) * (maxY - minY + 1) ≤ 256 ∧
    maxX - minX + 1 ≤ 256 ∧ maxY - minY + 1 ≤ 256 := by
  simp only [repeatSearchTooLarge, maxCopies, Bool.or_eq_false_iff, decide_eq_false_iff_not] at h
  obtain ⟨⟨hw, hh⟩, hwh⟩ := h
  have hw1 : 1 ≤ maxX - minX + 1 := by omega
  have hh1 : 1 ≤ maxY - minY + 1 := by omega
  have a1 : (maxX - minX + 1) * 1 ≤ (maxX - minX + 1) * (maxY - minY + 1) :=
    Int.mul_le_mul_of_nonneg_left hh1 (by omega)
  have a2 : 1 * (maxY - minY + 1) ≤ (maxX - minX + 1) * (maxY - minY + 1) :=
    Int.mul_le_mul_of_nonneg_right hw1 (by omega)
  have := of_decide_eq_false hwh
  omega

/-- Integer range `[lo, hi]`. -/
def irange (lo hi : Int) : List Int := (List.range (hi - lo + 1).toNat).map (fun k : Nat => lo + (k : Int))

/-- `CreateVisibleOverflowPatternPicture`: `none` keeps the original picture; otherwise the list
    of repeat offsets whose shifted source bounds intersect the tile is drawn. -/
def overflowCopies (tileOk srcOk : Bool) (minX maxX minY maxY : Int) (hits : Int → Int → Bool) :
    Option (List (Int × Int)) :=
  if !tileOk || !srcOk then none else
  if repeatSearchTooLarge minX maxX minY maxY then none else
  let cells := (irange minY maxY).flatMap (fun y =>
    (irange minX maxX).filterMap (fun x => if hits x y then some (x, y) else none))
  if cells.length = 0 ∨ (cells.length = 1 ∧ hits 0 0 = true) ∨ cells.length > 256 then none else some cells

/-- A new picture is recorded only for positive tiles and bounded searches, when it draws
    between 1 and 256 intersecting copies and is not just the original tile; every drawn copy
    intersects the tile. -/
theorem overflow_copies_useful (tileOk srcOk : Bool) (minX maxX minY maxY : Int)
    (hits : Int → Int → Bool) (cells : List (Int × Int))
    (h : overflowCopies tileOk srcOk minX maxX minY maxY hits = some cells) :
    tileOk = true ∧ srcOk = true ∧ repeatSearchTooLarge minX maxX minY maxY = false ∧
    1 ≤ cells.length ∧ cells.length ≤ 256 ∧ ¬(cells.length = 1 ∧ hits 0 0 = true) ∧
    ∀ c ∈ cells, hits c.1 c.2 = true := by
  unfold overflowCopies at h
  cases tileOk <;> cases srcOk <;> simp only [Bool.not_false, Bool.not_true, Bool.or_true,
    Bool.or_false, ↓reduceIte, reduceCtorEq, Bool.false_eq_true] at h
  split at h
  · simp at h
  · rename_i hl
    simp only [Bool.not_eq_true] at hl
    split at h
    · simp at h
    · rename_i hc
      simp only [Option.some.injEq] at h
      subst h
      simp only [not_or, not_and] at hc
      obtain ⟨h1, h2, h3⟩ := hc
      refine ⟨rfl, rfl, hl, by omega, by omega, fun ⟨a, b⟩ => h2 a b, ?_⟩
      intro c hc'
      simp only [List.mem_flatMap, List.mem_filterMap] at hc'
      obtain ⟨y, _, x, _, hx⟩ := hc'
      split at hx
      · rename_i hxy; simp only [Option.some.injEq] at hx; subst hx; exact hxy
      · simp at hx

inductive F | nan | posInf | negInf | finite (v : Int)

/-- `IsFinite(float)`. -/
def isFinite : F → Bool
  | .nan | .posInf | .negInf => false
  | .finite _ => true

theorem is_finite_only_finite (x : F) : isFinite x = true ↔ ∃ v, x = .finite v := by
  cases x <;> simp [isFinite]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService.Part02"
  let f := "src/Svg.SceneGraph/SvgScenePaintingService.Part02.cs"
  [ ⟨``overflow_copies_useful, .impl, s, f, "L383-L437", [], "Overflow pattern pictures are built only for 1–256 intersecting copies beyond the original tile."⟩,
    ⟨``repeat_search_bounded, .impl, s, f, "L472-L479", [], "Accepted repeat searches cover a non-empty grid of at most 256 cells."⟩,
    ⟨``is_finite_only_finite, .impl, s, f, "L493-L494", [], "Only finite floats are finite."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingServicePart02Depth
