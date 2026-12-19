import SvgSkiaLean.Core.LawEntry

/-! # src/ShimSkiaSharp/SKPath.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPathDepth

/-- `AddPolyPathCommand.EnsurePointList`: an existing list is returned as is; otherwise the inline
    points are copied, in order, into a new list. -/
def ensurePointList {P : Type} (list : Option (List P)) (inline : List P) : List P :=
  match list with
  | some l => l
  | none => inline

theorem ensure_point_list_preserves {P : Type} (list : Option (List P)) (inline : List P) :
    ensurePointList none inline = inline ∧
    ensurePointList (some (ensurePointList list inline)) [] = ensurePointList list inline := by
  cases list <;> simp [ensurePointList]

/-- `InlinePointEnumerator.Current`: positions 0–3 return the stored points, anything else throws. -/
def current {P : Type} (pts : List P) (i : Nat) : Option P := if i < 4 then pts[i]? else none

theorem current_in_range {P : Type} (p0 p1 p2 p3 : P) (i : Nat) :
    (i < 4 → current [p0, p1, p2, p3] i = [p0, p1, p2, p3][i]?) ∧
    (4 ≤ i → current [p0, p1, p2, p3] i = none) := by
  constructor
  · intro h; simp [current, h]
  · intro h; have : ¬ i < 4 := by omega
    simp [current, this]

/-- `FillType` setter: the version is bumped exactly when the value changes. -/
def setFillType (cur : Nat × Nat) (v : Nat) : Nat × Nat :=
  if cur.1 = v then cur else (v, cur.2 + 1)

theorem set_fill_type_versions (ft version v : Nat) :
    (setFillType (ft, version) v).1 = v ∧
    ((setFillType (ft, version) v).2 = version ↔ ft = v) := by
  unfold setFillType; split <;> simp_all

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPath"
  let f := "src/ShimSkiaSharp/SKPath.cs"
  [ ⟨``ensure_point_list_preserves, .impl, s, f, "L281-L301", [], "EnsurePointList keeps an existing list and copies inline points in order."⟩,
    ⟨``current_in_range, .impl, s, f, "L323-L333", [], "The inline point enumerator returns the stored point for positions 0-3 and fails otherwise."⟩,
    ⟨``set_fill_type_versions, .impl, s, f, "L404-L413", [], "Setting FillType bumps the version exactly when the value changes."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPathDepth
