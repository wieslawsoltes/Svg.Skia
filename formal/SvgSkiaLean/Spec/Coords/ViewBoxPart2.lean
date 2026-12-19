import SvgSkiaLean.Core.LawEntry
import SvgSkiaLean.Spec.Coords.ViewBox

/-!
  # SVG 1.1 §7.7 `viewBox`: syntax and stretch-to-fit, quantified

  * The value is four numbers `<min-x> <min-y> <width> <height>` separated by white space
    and/or a comma (`splitList` of §4.2 `list-of-Ts`), each decoded with a number parser;
  * when the viewport has the viewBox's aspect ratio, every `preserveAspectRatio` maps the
    viewBox rectangle exactly onto the viewport bounds (the content stretches to fit).
-/

namespace SvgSkiaLean.Spec.Coords.ViewBoxPart2
open SvgSkiaLean.Core.Models.Rat
open SvgSkiaLean.Core.Models.Geometry
open SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Spec.Coords.PreserveAspectRatio
open SvgSkiaLean.Spec.Types.Numbers

/-- A token: non-empty, no comma/white-space. A separator: non-empty, only comma/white-space. -/
def IsToken (t : List Char) : Prop := t ≠ [] ∧ ∀ c ∈ t, isListSep c = false
def IsSep (s : List Char) : Prop := s ≠ [] ∧ ∀ c ∈ s, isListSep c = true

private theorem split_aux_word (t r acc : List Char) (ht : ∀ c ∈ t, isListSep c = false) :
    splitAux (t ++ r) acc = splitAux r (t.reverse ++ acc) := by
  induction t generalizing acc with
  | nil => rfl
  | cons c cs ih =>
    have hc := ht c (by simp)
    simp only [List.cons_append, splitAux, hc, Bool.false_eq_true, ite_false]
    rw [ih _ (fun x hx => ht x (by simp [hx]))]
    simp

private theorem split_aux_seps (s r : List Char) (hs : ∀ c ∈ s, isListSep c = true) :
    splitAux (s ++ r) [] = splitAux r [] := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
    simp only [List.cons_append, splitAux, hs c (by simp), ite_true, List.isEmpty_nil]
    exact ih (fun x hx => hs x (by simp [hx]))

theorem split_list_token_sep (t s r : List Char) (ht : IsToken t) (hs : IsSep s) :
    splitList (t ++ s ++ r) = t :: splitList r := by
  obtain ⟨c, cs, rfl⟩ : ∃ c cs, s = c :: cs := by
    cases s with
    | nil => exact absurd rfl hs.1
    | cons c cs => exact ⟨c, cs, rfl⟩
  unfold splitList
  rw [List.append_assoc, split_aux_word _ _ _ ht.2, List.append_nil, List.cons_append]
  have hne : t.reverse.isEmpty = false := by simpa using ht.1
  have hc : isListSep c = true := hs.2 c (by simp)
  simp only [splitAux, hc, ite_true, hne, Bool.false_eq_true, ite_false,
    List.reverse_reverse, List.cons.injEq, true_and]
  exact split_aux_seps cs r (fun x hx => hs.2 x (by simp [hx]))

theorem split_list_token (t : List Char) (ht : IsToken t) : splitList t = [t] := by
  have := split_aux_word t [] [] ht.2
  simp only [List.append_nil] at this
  unfold splitList; rw [this]
  simp [splitAux, ht.1]

/-- `viewBox` value: exactly four numbers, else the attribute is in error (`none`). -/
def parseViewBox (num : List Char → Option Rat) (cs : List Char) : Option ViewBox :=
  match splitList cs with
  | [a, b, c, d] => do
    let x ← num a; let y ← num b; let w ← num c; let h ← num d
    pure ⟨x, y, w, h⟩
  | _ => none

/-- Four number tokens, with any white-space/comma separators, give the rectangle
  `<min-x> <min-y> <width> <height>` in that order. -/
theorem parse_view_box_four_numbers (num : List Char → Option Rat) (t1 t2 t3 t4 s1 s2 s3 : List Char)
    (h1 : IsToken t1) (h2 : IsToken t2) (h3 : IsToken t3) (h4 : IsToken t4)
    (g1 : IsSep s1) (g2 : IsSep s2) (g3 : IsSep s3) (x y w h : Rat)
    (n1 : num t1 = some x) (n2 : num t2 = some y) (n3 : num t3 = some w) (n4 : num t4 = some h) :
    parseViewBox num (t1 ++ s1 ++ (t2 ++ s2 ++ (t3 ++ s3 ++ t4))) = some ⟨x, y, w, h⟩ := by
  unfold parseViewBox
  rw [split_list_token_sep _ _ _ h1 g1, split_list_token_sep _ _ _ h2 g2,
    split_list_token_sep _ _ _ h3 g3, split_list_token _ h4]
  simp [n1, n2, n3, n4]

/-- Fewer or more than four list items are an error. -/
theorem parse_view_box_needs_four (num : List Char → Option Rat) (cs : List Char)
    (h : (splitList cs).length ≠ 4) : parseViewBox num cs = none := by
  unfold parseViewBox
  split
  · rename_i a b c d e; simp [e] at h
  · rfl

/-- Stretch to fit: if the viewport has the viewBox's aspect ratio (`vp = k · vb`), every
  `preserveAspectRatio` maps the viewBox corners exactly onto the viewport corners. -/
theorem viewbox_stretches_to_fit (vb : ViewBox) (vp : Viewport) (par : PAR) (k : Rat)
    (hw : 0 < vb.w) (hh : 0 < vb.h) (ew : vp.w = k * vb.w) (eh : vp.h = k * vb.h) :
    let t := preserveAspectRatioTransform vb vp par
    t.map ⟨vb.minX, vb.minY⟩ = ⟨vp.x, vp.y⟩ ∧
    t.map ⟨vb.minX + vb.w, vb.minY + vb.h⟩ = ⟨vp.x + vp.w, vp.y + vp.h⟩ := by
  have kx : vp.w / vb.w = k := by rw [ew]; grind
  have ky : vp.h / vb.h = k := by rw [eh]; grind
  obtain ⟨d, al, m⟩ := par
  cases al with
  | none =>
    simp only [preserveAspectRatioTransform, parScale, kx, ky, Mat.map, Point.mk.injEq]
    refine ⟨⟨?_, ?_⟩, ?_, ?_⟩ <;> grind
  | xy ax ay =>
    cases m <;> cases ax <;> cases ay <;>
      simp only [preserveAspectRatioTransform, parScale, kx, ky, rmin, rmax, Rat.le_refl, ite_true,
        alignStart, Mat.map, Point.mk.injEq] <;> refine ⟨⟨?_, ?_⟩, ?_, ?_⟩ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Coords"
  let v := "spec:coords.html#ViewBoxAttribute"
  [ ⟨``parse_view_box_four_numbers, .spec, s, v, "-", ["coords.ViewBoxAttribute#1", "attribute.viewBox"],
      "viewBox is four numbers min-x, min-y, width, height separated by white space and/or comma."⟩,
    ⟨``parse_view_box_needs_four, .spec, s, v, "-", ["coords.ViewBoxAttribute#1"],
      "A viewBox list without exactly four items is not a viewBox value."⟩,
    ⟨``split_list_token_sep, .spec, s, v, "-", ["coords.ViewBoxAttribute#1", "types.BasicDataTypes"],
      "Any white-space/comma separator run splits exactly one list item off the front."⟩,
    ⟨``viewbox_stretches_to_fit, .spec, s, v, "-", ["coords.ViewBoxAttribute#3", "coords.ViewBoxAttribute#1"],
      "With matching aspect ratio, the viewBox rectangle maps exactly onto the viewport bounds."⟩ ]

end SvgSkiaLean.Spec.Coords.ViewBoxPart2
