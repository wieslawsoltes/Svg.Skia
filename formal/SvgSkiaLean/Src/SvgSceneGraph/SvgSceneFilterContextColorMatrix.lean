import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `feColorMatrix` and `feComponentTransfer`

  `CreateColorMatrix` (SVG 1.1 §15.10: `matrix` needs 20 numbers, otherwise identity; translation
  column scaled to the 0–255 backend domain; `saturate` clamped to `[0, 1]`; `luminanceToAlpha`),
  `TryParseFiniteSingle` (both overloads), and the transfer functions `Table`, `Discrete`,
  `Linear`, `Gamma`, `Apply` (SVG 1.1 §15.11), which fill a 256-entry byte lookup table.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextColorMatrix

/-- `TryParseFiniteSingle(string?, fallback)`: blank or unparsable/non-finite text gives the fallback. -/
def parseOr (blank : Bool) (parsed : Option Rat) (fallback : Rat) : Rat :=
  if blank then fallback else parsed.getD fallback

theorem parse_or_fallback (p : Option Rat) (f : Rat) : parseOr true p f = f ∧ parseOr false none f = f ∧
    ∀ v, parseOr false (some v) f = v := ⟨rfl, rfl, fun _ => rfl⟩

/-- `TryParseFiniteSingle(string, out)`: success iff the text parses to a finite value. -/
def parseFinite (parsed : Option Rat) (finite : Bool) : Option Rat := if finite then parsed else none

theorem parse_finite_rejects_nonfinite (p : Option Rat) : parseFinite p false = none ∧ parseFinite p true = p :=
  ⟨rfl, rfl⟩

def identity : List Rat := [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0]

/-- The `matrix` branch: `parts` are the split values (`none` = not a finite number). -/
def matrixBranch (parts : Option (List (Option Rat))) : List Rat :=
  match parts with
  | none => identity
  | some ps =>
    if ps.length = 20 ∧ ps.all Option.isSome then
      (ps.map (·.getD 0)).mapIdx fun i v => if i = 4 ∨ i = 9 ∨ i = 14 ∨ i = 19 then v * 255 else v
    else identity

theorem matrix_wrong_count_identity (ps : List (Option Rat)) (h : ps.length ≠ 20) :
    matrixBranch (some ps) = identity := by
  simp [matrixBranch, h]

theorem matrix_unparsable_identity (ps : List (Option Rat)) (h : none ∈ ps) : matrixBranch (some ps) = identity := by
  have : ps.all Option.isSome = false := by
    simp only [List.all_eq_false]; exact ⟨none, h, by simp⟩
  simp [matrixBranch, this]

/-- A valid matrix keeps every entry except the translation column, which is scaled by 255. -/
theorem matrix_translation_scaled (ps : List Rat) (h : ps.length = 20) (i : Nat) (hi : i < 20) :
    (matrixBranch (some (ps.map some)))[i]? =
      some (if i = 4 ∨ i = 9 ∨ i = 14 ∨ i = 19 then ps[i]! * 255 else ps[i]!) := by
  have hall : (ps.map some).all Option.isSome = true := by simp
  simp only [matrixBranch, List.length_map, h, hall, and_self, ite_true, List.map_map]
  have : (List.map ((fun x => x.getD 0) ∘ some) ps) = ps := by
    clear h hall
    induction ps with
    | nil => rfl
    | cons x xs ih => simp only [List.map_cons, Function.comp_apply, Option.getD_some, ih]
  rw [this, List.getElem?_mapIdx]
  have hi' : i < ps.length := by omega
  simp [hi']

/-- `saturate`: the matrix for a clamped value `s`. -/
def saturate (s : Rat) : List Rat :=
  [0.213 + 0.787 * s, 0.715 - 0.715 * s, 0.072 - 0.072 * s, 0, 0,
   0.213 - 0.213 * s, 0.715 + 0.285 * s, 0.072 - 0.072 * s, 0, 0,
   0.213 - 0.213 * s, 0.715 - 0.715 * s, 0.072 + 0.928 * s, 0, 0,
   0, 0, 0, 1, 0]

def clamp01 (v : Rat) : Rat := if v < 0 then 0 else if v > 1 then 1 else v

/-- `saturate(1)` (the default) is the identity; `saturate(0)` maps every colour row to luminance. -/
theorem saturate_endpoints : saturate (clamp01 1) = identity ∧
    (saturate 0).take 3 = [0.213, 0.715, 0.072] ∧ ((saturate 0).drop 5).take 3 = [0.213, 0.715, 0.072] ∧
    ((saturate 0).drop 10).take 3 = [0.213, 0.715, 0.072] ∧ saturate (clamp01 7) = identity := by
  decide +kernel

/-- `luminanceToAlpha`: alpha = 0.2125 R + 0.7154 G + 0.0721 B; the weights sum to 1. -/
def luminanceToAlpha : List Rat := [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0.2125, 0.7154, 0.0721, 0, 0]

theorem luminance_weights_sum_one : (luminanceToAlpha.drop 15).take 3 = [0.2125, 0.7154, 0.0721] ∧
    (0.2125 : Rat) + 0.7154 + 0.0721 = 1 := by
  decide +kernel

/-- DEFECT: the backend translation column is filled in two domains. `feColorMatrix` scales the SVG
    translation by 255, while the CSS `invert(a)` matrix (same operation: `C' = (1 - 2a) C + a`) passes
    `a` unscaled to the same `SKColorFilter.CreateColorMatrix`; for `a = 1` the two entries differ. -/
def cssInvertRow (a : Rat) : List Rat := [1 - 2 * a, 0, 0, 0, a]

theorem translation_domain_inconsistent :
    ((matrixBranch (some ([cssInvertRow 1, [0, 1, 0, 0, 0], [0, 0, 1, 0, 0], [0, 0, 0, 1, 0]].flatten.map some)))[4]?
      = some 255) ∧ (cssInvertRow 1)[4]? = some 1 := by
  decide +kernel

/-! ## Transfer functions (`Table`, `Discrete`, `Linear`, `Gamma`, `Apply`) -/

/-- `(byte)Math.Max(0, Math.Min(255, v))`. -/
def byteOf (v : Rat) : Int := (if v < 0 then 0 else if v > 255 then 255 else v).floor

theorem byte_range (v : Rat) : 0 ≤ byteOf v ∧ byteOf v ≤ 255 := by
  unfold byteOf
  generalize hc : (if v < 0 then 0 else if v > 255 then 255 else v) = c
  have h0 : 0 ≤ c := by subst hc; split <;> (try split) <;> grind
  have h1 : c ≤ 255 := by subst hc; split <;> (try split) <;> grind
  have a := Rat.floor_monotone h0
  have b := Rat.floor_monotone h1
  have e0 : Rat.floor 0 = 0 := by decide +kernel
  have e1 : Rat.floor 255 = 255 := by decide +kernel
  exact ⟨by rw [e0] at a; exact a, by rw [e1] at b; exact b⟩

/-- `Table`: piecewise-linear interpolation of `vs` at `c = i / 255`. -/
def table (vs : List Rat) (i : Nat) : Int :=
  let n := vs.length
  let c : Rat := i / 255
  let k := (c * (n - 1 : Nat)).floor.toNat
  let v1 := vs.getD k 0
  let v2 := vs.getD (min (k + 1) (n - 1)) 0
  byteOf (255 * (v1 + (c * (n - 1 : Nat) - k) * (v2 - v1)))

/-- `Discrete`: step function, `k = min(floor(c n), n - 1)`. -/
def discrete (vs : List Rat) (i : Nat) : Int :=
  let n := vs.length
  let k := min (((i : Rat) / 255 * n).floor.toNat) (n - 1)
  byteOf (255 * vs.getD k 0)

/-- `Linear`: `slope * i + 255 * intercept`. -/
def linear (slope intercept : Rat) (i : Nat) : Int := byteOf (slope * i + 255 * intercept)

/-- `Gamma`: `255 (amplitude · c^exponent + offset)`; `pow` stands for `Math.Pow`. -/
def gamma (pow : Rat → Rat → Rat) (amplitude exponent offset : Rat) (i : Nat) : Int :=
  byteOf (255 * (amplitude * pow ((i : Rat) / 255) exponent + offset))

inductive FuncType
  | identity | table | discrete | linear | gamma
  deriving DecidableEq, Repr

structure Func where
  type : FuncType
  tableValues : List Rat
  slope : Rat
  intercept : Rat
  amplitude : Rat
  exponent : Rat
  offset : Rat

/-- `Apply` on entry `i` of the lookup table (initialised to `i`); `Table`/`Discrete` with an empty
    `tableValues` leave the entry unchanged. -/
def apply (pow : Rat → Rat → Rat) (f : Func) (i : Nat) : Int :=
  match f.type with
  | .identity => i
  | .table => if f.tableValues.length < 1 then i else table f.tableValues i
  | .discrete => if f.tableValues.length < 1 then i else discrete f.tableValues i
  | .linear => linear f.slope f.intercept i
  | .gamma => gamma pow f.amplitude f.exponent f.offset i

/-- Every non-identity transfer function produces a byte. -/
theorem apply_byte_range (pow : Rat → Rat → Rat) (f : Func) (i : Nat) (hi : i ≤ 255) :
    0 ≤ apply pow f i ∧ apply pow f i ≤ 255 := by
  unfold apply
  split
  · omega
  · split
    · omega
    · exact byte_range _
  · split
    · omega
    · exact byte_range _
  · exact byte_range _
  · exact byte_range _

/-- Empty tables leave the channel unchanged (SVG 1.1: an empty list is an identity transfer). -/
theorem empty_table_identity (pow : Rat → Rat → Rat) (f : Func) (h : f.tableValues = [])
    (ht : f.type = .table ∨ f.type = .discrete) (i : Nat) : apply pow f i = i := by
  rcases ht with ht | ht <;> simp [apply, ht, h]

theorem table_gamma_range (pow : Rat → Rat → Rat) (a e o : Rat) (vs : List Rat) (i : Nat) :
    0 ≤ gamma pow a e o i ∧ gamma pow a e o i ≤ 255 ∧ 0 ≤ table vs i ∧ table vs i ≤ 255 :=
  ⟨(byte_range _).1, (byte_range _).2, (byte_range _).1, (byte_range _).2⟩

theorem transfer_vectors :
    linear 1 0 200 = 200 ∧ linear 2 0 200 = 255 ∧ linear (-1) 1 0 = 255 ∧
    table [0, 1] 128 = 128 ∧ table [1, 0] 0 = 255 ∧ table [1, 0] 255 = 0 ∧
    discrete [0, 1] 127 = 0 ∧ discrete [0, 1] 128 = 255 ∧ discrete [0, (1 / 2), 1] 255 = 255 := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``parse_or_fallback, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L112-L116", ["attribute.values"],
      "Blank or unparsable numbers take the fallback value."⟩,
    ⟨``parse_finite_rejects_nonfinite, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L118-L122", [],
      "TryParseFiniteSingle rejects non-finite values."⟩,
    ⟨``matrix_wrong_count_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L16-L110", ["filters.feColorMatrixElement", "attribute.values"],
      "A matrix with other than 20 values falls back to the identity."⟩,
    ⟨``matrix_unparsable_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L16-L110", ["filters.feColorMatrixElement"],
      "A matrix with an unparsable value falls back to the identity."⟩,
    ⟨``matrix_translation_scaled, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L16-L110", ["filters.feColorMatrixElement"],
      "A valid matrix is passed through with its translation column scaled by 255."⟩,
    ⟨``saturate_endpoints, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L16-L110", ["filters.feColorMatrixElement", "attribute.type"],
      "saturate(1) and clamped larger values are the identity; saturate(0) maps colour rows to luminance."⟩,
    ⟨``luminance_weights_sum_one, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L16-L110", ["filters.feColorMatrixElement"],
      "luminanceToAlpha weights 0.2125/0.7154/0.0721 sum to one."⟩,
    ⟨``translation_domain_inconsistent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L16-L110", ["filters.feColorMatrixElement"],
      "DEFECT: feColorMatrix scales translations by 255 but CSS invert()/contrast() pass unit translations to the same backend call."⟩,
    ⟨``byte_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L169-L180", ["filters.feComponentTransferElement"],
      "Linear transfer outputs are clamped to a byte."⟩,
    ⟨``apply_byte_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L197-L221", ["filters.feComponentTransferElement"],
      "Every transfer function yields a byte for every table entry."⟩,
    ⟨``empty_table_identity, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L128-L146", ["filters.feComponentTransferElement", "attribute.tableValues"],
      "An empty table leaves the channel unchanged."⟩,
    ⟨``transfer_vectors, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L148-L167", ["filters.feComponentTransferElement"],
      "Linear, table and discrete transfer functions on sample entries."⟩,
    ⟨``table_gamma_range, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part07.cs", "L182-L195", ["filters.feComponentTransferElement", "attribute.exponent"],
      "Gamma and table outputs are clamped to a byte."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextColorMatrix
