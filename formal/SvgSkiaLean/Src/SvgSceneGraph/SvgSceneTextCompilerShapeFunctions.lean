import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part24.cs — CSS basic-shape helpers

  `NormalizeCssCornerRadii` (CSS Backgrounds 3 §5.5 corner overlap: all radii are scaled by
  `f = min(1, side / (sum of the two radii on that side))`), `CssCornerRadii.IsEmpty`,
  `GetCircleShapeRadius` / `GetEllipseShapeRadius` (`closest-side` / `farthest-side`),
  `IsCssIdentifierBoundary`, `TryGetCssFunctionArguments`, and the top-level scans of
  `TrySplitCssShapeSlash` and `TrySplitCssShapeKeyword` (outside parentheses and quotes).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeFunctions

/-- The local `Reduce` of `NormalizeCssCornerRadii`. -/
def reduce (f sum basis : Rat) : Rat := if 0 < sum ∧ basis < sum then min f (basis / sum) else f

theorem reduce_le (f s b : Rat) : reduce f s b ≤ f := by
  unfold reduce; split <;> grind

theorem reduce_nonneg (f s b : Rat) (hf : 0 ≤ f) (hb : 0 ≤ b) : 0 ≤ reduce f s b := by
  unfold reduce; split
  · rename_i h
    have hs : 0 < s := h.1
    have hi : 0 < s⁻¹ := Rat.inv_pos.mpr hs
    have : 0 ≤ b * s⁻¹ := Rat.mul_nonneg hb (Rat.le_of_lt hi)
    have : b / s = b * s⁻¹ := Rat.div_def b s
    grind
  · exact hf

theorem reduce_bound (f s b : Rat) (hs : 0 < s) (hf : f ≤ 1) : reduce f s b * s ≤ b := by
  unfold reduce; split
  · rename_i h
    have hm : min f (b / s) ≤ b / s := by grind
    have hs' : s ≠ 0 := by grind
    have : b / s * s = b := by grind
    have h2 : min f (b / s) * s ≤ b / s * s := Rat.mul_le_mul_of_nonneg_right hm (Rat.le_of_lt hs)
    grind
  · rename_i h
    have : f * s ≤ 1 * s := Rat.mul_le_mul_of_nonneg_right hf (Rat.le_of_lt hs)
    grind

/-- The factor of `NormalizeCssCornerRadii` for the four side sums. -/
def factor (top bottom left right w h : Rat) : Rat :=
  reduce (reduce (reduce (reduce 1 top w) bottom w) left h) right h

/-- After scaling by the factor no two radii on one side overlap (sum ≤ side length), and the
    factor never enlarges the radii. -/
theorem factor_fits (top bottom left right w h : Rat) (hw : 0 ≤ w) (hh : 0 ≤ h) :
    let k := factor top bottom left right w h
    0 ≤ k ∧ k ≤ 1 ∧ (0 < top → k * top ≤ w) ∧ (0 < right → k * right ≤ h) := by
  intro k
  have a1 := reduce_le 1 top w
  have a2 := reduce_le (reduce 1 top w) bottom w
  have a3 := reduce_le (reduce (reduce 1 top w) bottom w) left h
  have a4 := reduce_le (reduce (reduce (reduce 1 top w) bottom w) left h) right h
  have n1 := reduce_nonneg 1 top w (by decide) hw
  have n2 := reduce_nonneg _ bottom w n1 hw
  have n3 := reduce_nonneg _ left h n2 hh
  have n4 := reduce_nonneg _ right h n3 hh
  refine ⟨n4, by simp only [k, factor]; grind, ?_, ?_⟩
  · intro ht
    have b1 := reduce_bound 1 top w ht (by decide)
    have : k * top ≤ reduce 1 top w * top :=
      Rat.mul_le_mul_of_nonneg_right (by simp only [k, factor]; grind) (Rat.le_of_lt ht)
    grind
  · intro hr
    exact reduce_bound _ right h hr (by grind)

theorem factor_vector : factor 60 20 10 10 40 100 = 2/3 ∧ factor 10 10 10 10 40 40 = 1 := by decide +kernel

/-- `CssCornerRadii.IsEmpty`. -/
def radiiEmpty (rs : List Rat) : Bool := rs.all (· ≤ 0)

theorem radii_empty_scaled (rs : List Rat) (k : Rat) (hk : 0 < k) : radiiEmpty (rs.map (k * ·)) = radiiEmpty rs := by
  simp only [radiiEmpty, List.all_map]
  congr 1; funext x; simp only [Function.comp, decide_eq_decide]
  constructor
  · intro h
    by_cases hx : x ≤ 0
    · exact hx
    · have : 0 < k * x := Rat.mul_pos hk (by grind)
      grind
  · intro h; have : k * x ≤ k * 0 := Rat.mul_le_mul_of_nonneg_left h (Rat.le_of_lt hk); grind

def absR (r : Rat) : Rat := if r < 0 then -r else r

/-- `GetCircleShapeRadius` / `GetEllipseShapeRadius`. -/
def sideRadius (distances : List Rat) (closest : Bool) : Rat :=
  match distances with
  | [] => 0
  | d :: ds => if closest then ds.foldl min d else ds.foldl max d

theorem fold_min_le_max (ds : List Rat) : ∀ a b : Rat, a ≤ b → ds.foldl min a ≤ ds.foldl max b := by
  induction ds with
  | nil => intro a b h; exact h
  | cons d ds ih => intro a b h; exact ih _ _ (by grind)

/-- `closest-side` never exceeds `farthest-side`. -/
theorem closest_le_farthest (ds : List Rat) : sideRadius ds true ≤ sideRadius ds false := by
  cases ds with
  | nil => exact Rat.le_refl
  | cons d ds => exact fold_min_le_max ds d d (Rat.le_refl)

theorem circle_radius_vector :
    sideRadius [absR (30 - 0), absR (100 - 30), absR (10 - 0), absR (50 - 10)] true = 10 ∧
    sideRadius [absR (30 - 0), absR (100 - 30), absR (10 - 0), absR (50 - 10)] false = 70 := by decide +kernel

/-- `IsCssIdentifierBoundary`. -/
def isBoundary (v : List Char) (i : Int) : Bool :=
  decide (i < 0) || decide (v.length ≤ i) ||
  match v[i.toNat]? with
  | some c => c.isWhitespace || c = ',' || c = '/'
  | none => true

theorem boundary_outside (v : List Char) : isBoundary v (-1) = true ∧ isBoundary v v.length = true := by
  simp [isBoundary]

/-- `TryGetCssFunctionArguments` (name lower-cased): `name(` … `)`. -/
def functionArgs (v : List Char) (name : List Char) : Option (List Char) :=
  let pre := name ++ ['(']
  if pre.isPrefixOf v && v.getLast? == some ')' then some ((v.drop pre.length).dropLast) else none

theorem function_args_vector : functionArgs "inset(1px 2px)".toList "inset".toList = some "1px 2px".toList ∧
    functionArgs "circle(1px".toList "circle".toList = none := by decide

/-- The scan shared by `TrySplitCssShapeSlash` / `TrySplitCssShapeKeyword`: the index of the
    first top-level `target` character (state: index, depth, quote). -/
def firstTopLevel (target : Char) : Nat → Nat → Option Char → List Char → Option Nat
  | _, _, _, [] => none
  | i, d, some q, c :: cs => firstTopLevel target (i + 1) d (if c = q then none else some q) cs
  | i, d, none, c :: cs =>
    if c = '\'' ∨ c = '"' then firstTopLevel target (i + 1) d (some c) cs
    else if c = '(' then firstTopLevel target (i + 1) (d + 1) none cs
    else if c = ')' ∧ d > 0 then firstTopLevel target (i + 1) (d - 1) none cs
    else if d = 0 ∧ c = target then some i
    else firstTopLevel target (i + 1) d none cs

theorem first_top_level_lt (t : Char) : ∀ (cs : List Char) (i d : Nat) (q : Option Char) (k : Nat),
    firstTopLevel t i d q cs = some k → i ≤ k ∧ k < i + cs.length
  | [], _, _, _, _, h => by simp [firstTopLevel] at h
  | c :: cs, i, d, some q, k, h => by
    simp only [firstTopLevel] at h; have := first_top_level_lt t cs _ _ _ k h; simp; omega
  | c :: cs, i, d, none, k, h => by
    simp only [firstTopLevel] at h
    repeat' split at h
    all_goals first
      | (have := first_top_level_lt t cs _ _ _ k h; simp; omega)
      | (simp only [Option.some.injEq] at h; subst h; simp)

/-- The `/` of `border-radius`-style lists is only found at the top level. -/
theorem slash_vector : firstTopLevel '/' 0 0 none "10px calc(4px / 2) / 5px".toList = some 19 ∧
    firstTopLevel '/' 0 0 none "url('a/b')".toList = none := by decide

/-- `TrySplitCssShapeKeyword`: the first boundary-delimited match of the keyword at parenthesis
    depth 0 (the model tracks parentheses only, not quotes). -/
def splitKeyword (v kw : List Char) : Option (List Char × List Char) :=
  (List.range (v.length + 1 - kw.length)).findSome? fun (i : Nat) =>
    if isBoundary v ((i : Int) - 1) ∧
        isBoundary v ((i + kw.length : Nat) : Int) ∧ (v.drop i).take kw.length = kw ∧
        ((v.take i).foldl (fun d c => if c = '(' then d + 1 else if c = ')' ∧ d > 0 then d - 1 else d) 0) = 0
    then some (v.take i, v.drop (i + kw.length)) else none

theorem split_keyword_vector :
    splitKeyword "10px round 5px".toList "round".toList = some ("10px ".toList, " 5px".toList) ∧
    splitKeyword "10px rounded".toList "round".toList = none := by decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part24.cs"
  [ ⟨``factor_fits, .impl, s, f, "L159-L187", [], "NormalizeCssCornerRadii scales radii so adjacent radii fit their side."⟩,
    ⟨``reduce_le, .impl, s, f, "L163-L169", [], "The Reduce step never enlarges the scale factor."⟩,
    ⟨``split_keyword_vector, .impl, s, f, "L189-L238", [], "TrySplitCssShapeKeyword matches whole keywords only."⟩,
    ⟨``slash_vector, .impl, s, f, "L240-L286", [], "TrySplitCssShapeSlash splits at the first top-level slash."⟩,
    ⟨``boundary_outside, .impl, s, f, "L288-L294", [], "Positions outside the value are identifier boundaries."⟩,
    ⟨``closest_le_farthest, .impl, s, f, "L426-L435", [], "closest-side radius never exceeds farthest-side."⟩,
    ⟨``circle_radius_vector, .impl, s, f, "L519-L526", [], "Side radii take the min/max distance to the reference box."⟩,
    ⟨``function_args_vector, .impl, s, f, "L577-L589", [], "TryGetCssFunctionArguments needs name( … )."⟩,
    ⟨``first_top_level_lt, .impl, s, f, "L240-L286", [], "The top-level scan returns an index inside the value."⟩,
    ⟨``radii_empty_scaled, .impl, s, "src/Svg.SceneGraph/SvgSceneTextCompiler.cs", "L129-L133", [], "CssCornerRadii.IsEmpty is invariant under positive scaling."⟩,
    ⟨``factor_vector, .impl, s, f, "L159-L187", [], "Corner-radii scale factor vectors."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerShapeFunctions
