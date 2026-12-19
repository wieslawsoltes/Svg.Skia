import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs — quantified laws

  Percentage `startOffset`, arc sampling, safe normalisation and positioned text chunks.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart35Depth

/-- `IsPercentageStartOffset`: a percentage unit, or a raw attribute ending in `%` (trailing
    whitespace ignored). -/
def isPercentageStartOffset (isPercentUnit : Bool) (raw : Option (List Char)) : Bool :=
  isPercentUnit ||
    (match raw with
     | some r => (r.reverse.dropWhile Char.isWhitespace).head? == some '%'
     | none => false)

theorem is_percentage_start_offset_cases (u : Bool) (raw : Option (List Char)) (r : List Char) :
    (u = true → isPercentageStartOffset u raw = true) ∧
    (u = false → raw = none → isPercentageStartOffset u raw = false) ∧
    (u = false → isPercentageStartOffset u (some (r ++ ['%'])) = true) := by
  refine ⟨fun h => by simp [isPercentageStartOffset, h], fun h1 h2 => by simp [isPercentageStartOffset, h1, h2], ?_⟩
  intro h
  have : ('%'.isWhitespace) = false := by decide
  simp [isPercentageStartOffset, h, this]

/-- `TryAppendArcSamples`: `(succeeded, appended samples)`. -/
def appendArcSamples {Q S : Type} (params : Option Q) (samples : Q → List S) : Bool × List S :=
  match params with
  | some p => (true, samples p)
  | none => (false, [])

theorem append_arc_samples_cases {Q S : Type} (params : Option Q) (samples : Q → List S) :
    ((appendArcSamples params samples).1 = false → (appendArcSamples params samples).2 = []) ∧
    (∀ p, params = some p → appendArcSamples params samples = (true, samples p)) := by
  cases params <;> simp [appendArcSamples]

/-- `Normalize`: the unit vector, or `(1, 0)` when the vector cannot be normalised. -/
def normalize (tryNormalize : Int × Int → Option (Int × Int)) (v : Int × Int) : Int × Int :=
  match tryNormalize v with
  | some n => n
  | none => (1, 0)

theorem normalize_never_zero (tryNormalize : Int × Int → Option (Int × Int))
    (h : ∀ v n, tryNormalize v = some n → n ≠ (0, 0)) (v : Int × Int) :
    normalize tryNormalize v ≠ (0, 0) ∧ (tryNormalize v = none → normalize tryNormalize v = (1, 0)) := by
  constructor
  · unfold normalize
    split
    · rename_i n hn; exact h v n hn
    · simp
  · intro hn; simp [normalize, hn]

/-- `StartsPositionedTextChunk`. -/
def startsChunk (x y dx dy : Option Nat) (baselineShift : Bool) : Bool :=
  x.getD 0 > 0 || y.getD 0 > 0 || dx.getD 0 > 0 || dy.getD 0 > 0 || baselineShift

theorem starts_chunk_iff (x y dx dy : Option Nat) (b : Bool) :
    startsChunk x y dx dy b = false ↔
      x.getD 0 = 0 ∧ y.getD 0 = 0 ∧ dx.getD 0 = 0 ∧ dy.getD 0 = 0 ∧ b = false := by
  simp only [startsChunk, Bool.or_eq_false_iff, decide_eq_false_iff_not, Nat.not_lt, Nat.le_zero, and_assoc]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler.Part35"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part35.cs"
  [ ⟨``is_percentage_start_offset_cases, .impl, s, f, "L179-L188", [], "startOffset is a percentage for % units or raw values ending in %."⟩,
    ⟨``append_arc_samples_cases, .impl, s, f, "L313-L323", [], "Arc sampling appends samples only when the arc parameters resolve."⟩,
    ⟨``normalize_never_zero, .impl, s, f, "L528-L533", [], "Normalisation never yields the zero vector, defaulting to (1, 0)."⟩,
    ⟨``starts_chunk_iff, .impl, s, f, "L558-L565", [], "A positioned chunk starts with any position value or a baseline shift."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerPart35Depth
