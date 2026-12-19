import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Animation/SvgSemicolonNumberCollectionConverter.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgSemicolonNumberCollectionConverterDepth

inductive Ty | string | other deriving DecidableEq

/-- `CanConvertFrom` / `CanConvertTo`. -/
def canConvert (t : Ty) (base : Bool) : Bool := if t = .string then true else base

theorem can_convert_from_spec (t : Ty) (base : Bool) : canConvert t base = (t == .string || base) := by
  cases t <;> simp [canConvert]

theorem can_convert_to_spec (base : Bool) : canConvert .string base = true := by simp [canConvert]

/-- `ConvertTo`: numbers joined with `;`. -/
def joinSemi : List (List Char) → List Char
  | [] => []
  | [x] => x
  | x :: y :: r => x ++ ';' :: joinSemi (y :: r)

theorem join_semi_separators (l : List (List Char)) (h : ∀ x ∈ l, ';' ∉ x) :
    (joinSemi l).count ';' = l.length - 1 := by
  induction l with
  | nil => simp [joinSemi]
  | cons x r ih =>
    cases r with
    | nil => simp [joinSemi, List.count_eq_zero.2 (h x List.mem_cons_self)]
    | cons y t =>
      have hx := List.count_eq_zero.2 (h x List.mem_cons_self)
      simp only [joinSemi, List.count_append, List.count_cons_self, hx, List.length_cons]
      rw [ih (fun z hz => h z (List.mem_cons_of_mem _ hz))]
      simp

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgSemicolonNumberCollectionConverter"
  let f := "src/Svg.Custom/Animation/SvgSemicolonNumberCollectionConverter.cs"
  [ ⟨``can_convert_from_spec, .impl, s, f, "L11-L19", [], "Strings convert; other types defer to the base converter."⟩,
    ⟨``can_convert_to_spec, .impl, s, f, "L21-L29", [], "Number lists always convert to strings."⟩,
    ⟨``join_semi_separators, .impl, s, f, "L60-L68", [], "n numbers serialise with n-1 ';' separators."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgSemicolonNumberCollectionConverterDepth
