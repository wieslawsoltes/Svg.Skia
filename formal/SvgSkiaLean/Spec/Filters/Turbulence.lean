import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Core.Models.Rat

/-!
  # SVG 1.1 §15.24 `feTurbulence`

  The normative reference code: the Park–Miller generator (`RAND_m = 2³¹-1`, `RAND_a = 16807`)
  in Schrage form, the seed set-up, the octave sum (frequency doubles and amplitude halves per
  octave; `turbulence` sums `|noise|`), the color mapping (`fractalNoise: (v·255 + 255)/2`,
  `turbulence: v·255`, clamped to `[0,255]`) and `stitchTiles` frequency adjustment.
  The lattice noise itself is abstracted as any function bounded by 1.
-/

namespace SvgSkiaLean.Spec.Filters.Turbulence
open SvgSkiaLean.Core.Models.Rat

def randM : Int := 2147483647
def randA : Int := 16807

/-- `setup_seed` (C `%` truncates towards zero: `Int.tmod`). -/
def setupSeed (s : Int) : Int :=
  let s1 := if s ≤ 0 then -(s.tmod (randM - 1)) + 1 else s
  if s1 > randM - 1 then randM - 1 else s1

/-- `random` in Schrage form (`q = 127773`, `r = 2836`). -/
def randomStep (s : Int) : Int :=
  let r := 16807 * (s % 127773) - 2836 * (s / 127773)
  if r ≤ 0 then r + 2147483647 else r

/-- Seeds are normalised into `[1, m-1]`. -/
theorem setup_seed_range (s : Int) : 1 ≤ setupSeed s ∧ setupSeed s ≤ randM - 1 := by
  simp only [setupSeed, randM]
  have := Int.tmod_lt_of_pos s (show (0:Int) < 2147483647 - 1 by decide)
  have := Int.lt_tmod_of_pos s (show (0:Int) < 2147483647 - 1 by decide)
  have : s ≤ 0 → s.tmod (2147483647 - 1) ≤ 0 := fun h => by
    have e : s = -(-s) := by omega
    rw [e, Int.neg_tmod, Int.tmod_eq_emod_of_nonneg (by omega)]; omega
  split <;> split <;> omega

/-- Schrage's method computes `16807·s mod (2³¹ - 1)` without overflow, staying in `[1, m]`. -/
theorem random_step_spec (s : Int) (h1 : 1 ≤ s) (h2 : s ≤ randM - 1) :
    randomStep s % randM = (randA * s) % randM ∧ 1 ≤ randomStep s ∧ randomStep s ≤ randM := by
  simp only [randomStep, randM, randA] at *
  split <;> omega

/-- Octave sum: `Σ_{i<n} g(noise(2^i·x)) / 2^i` with `g = id` (fractalNoise) or `|·|`
    (turbulence). -/
def octaveSum (noise : Rat → Rat) (turb : Bool) : Nat → Rat → Rat
  | 0, _ => 0
  | n + 1, x =>
    let v := noise x
    (if turb then (if v < 0 then -v else v) else v) + octaveSum noise turb n (2 * x) / 2

/-- With `|noise| ≤ 1` the sum is bounded by `2 - 2/2ⁿ < 2`; for `turbulence` it is ≥ 0. -/
theorem octave_sum_bound (noise : Rat → Rat) (hn : ∀ x, -1 ≤ noise x ∧ noise x ≤ 1) (turb : Bool) :
    ∀ n x, -(2 - 2 / 2 ^ n) ≤ octaveSum noise turb n x ∧ octaveSum noise turb n x ≤ 2 - 2 / 2 ^ n ∧
      (turb = true → 0 ≤ octaveSum noise turb n x) := by
  intro n
  induction n with
  | zero => intro x; simp [octaveSum]; grind
  | succ n ih =>
    intro x
    obtain ⟨a, b, c⟩ := ih (2 * x)
    have hb := hn x
    have hp : (2 : Rat) ^ (n + 1) = 2 * 2 ^ n := by rw [Rat.pow_succ]; grind
    have hpos : (0 : Rat) < 2 ^ n := Rat.pow_pos (by grind)
    have e : 2 / (2 : Rat) ^ (n + 1) = (2 / 2 ^ n) / 2 := by rw [hp]; grind
    simp only [octaveSum, e]
    refine ⟨?_, ?_, fun ht => ?_⟩
    · split <;> (try split) <;> grind
    · split <;> (try split) <;> grind
    · subst ht; simp only [ite_true]; have := c rfl; split <;> grind

/-- Color mapping of a turbulence function result (before quantisation). -/
def colorValue (turb : Bool) (v : Rat) : Rat :=
  clamp 0 255 (if turb then v * 255 else (v * 255 + 255) / 2)

/-- `numOctaves = 0` gives black for `turbulence` and mid-gray for `fractalNoise`. -/
theorem zero_octaves (noise : Rat → Rat) (x : Rat) :
    colorValue true (octaveSum noise true 0 x) = 0 ∧
    colorValue false (octaveSum noise false 0 x) = 255 / 2 := by
  simp only [colorValue, octaveSum, clamp, rmax, rmin]; constructor <;> grind

/-- `stitchTiles="stitch"`: the base frequency is moved to `⌊w·f⌋/w` or `⌈w·f⌉/w`, so the tile
    width spans a whole number of lattice periods. -/
def stitchFreq (w f : Rat) : Rat :=
  let lo := ((w * f).floor : Rat) / w
  let hi := ((w * f).ceil : Rat) / w
  if lo ≠ 0 ∧ f / lo < hi / f then lo else hi

theorem stitch_freq_integral (w f : Rat) (hw : w ≠ 0) :
    ∃ k : Int, w * stitchFreq w f = k := by
  simp only [stitchFreq]
  split
  · exact ⟨(w * f).floor, by grind⟩
  · exact ⟨(w * f).ceil, by grind⟩

/-- Type and stitch constants of `SVGFETurbulenceElement`. -/
def turbulenceTypes : List (String × Nat) := [("fractalNoise", 1), ("turbulence", 2)]
def stitchTypes : List (String × Nat) := [("stitch", 1), ("noStitch", 2)]

theorem turbulence_constants :
    turbulenceTypes.map (·.2) = [1, 2] ∧ stitchTypes.map (·.2) = [1, 2] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Filters"
  let a := "spec:filters.html#feTurbulenceElement"
  let ids := ["filters.feTurbulenceElement", "element.feTurbulence",
    "filters.InterfaceSVGFETurbulenceElement"]
  [ ⟨``setup_seed_range, .spec, s, a, "-", ids ++ ["attribute.seed"],
      "setup_seed maps every seed into [1, 2^31-2]."⟩,
    ⟨``random_step_spec, .spec, s, a, "-", ids ++ ["attribute.seed"],
      "Schrage's random() computes 16807*s mod (2^31-1)."⟩,
    ⟨``octave_sum_bound, .spec, s, a, "-", ids ++ ["filters.feTurbulenceElement#3", "attribute.numOctaves", "attribute.baseFrequency"],
      "Octave sums of bounded noise stay within +-(2 - 2/2^n); turbulence sums are >= 0."⟩,
    ⟨``zero_octaves, .spec, s, a, "-", ids ++ ["filters.feTurbulenceElement#3", "attribute.numOctaves", "attribute.type"],
      "Color mapping: zero octaves give 0 (turbulence) or 127.5 (fractalNoise)."⟩,
    ⟨``stitch_freq_integral, .spec, s, a, "-", ids ++ ["attribute.stitchTiles"],
      "stitchTiles adjusts the base frequency to an integral number of periods per tile."⟩,
    ⟨``turbulence_constants, .spec, s, a, "-", ids ++ ["attribute.type", "attribute.stitchTiles"],
      "SVG_TURBULENCE_TYPE_* and SVG_STITCHTYPE_* codes."⟩ ]

end SvgSkiaLean.Spec.Filters.Turbulence
