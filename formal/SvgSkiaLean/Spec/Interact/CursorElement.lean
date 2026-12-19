import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §16.8.3 The `cursor` element: image formats and transparency

  User agents must support PNG images as `xlink:href` targets of `cursor`. The transparency
  mask defines the cursor shape: from an alpha channel (PNG), or from a designated transparent
  colour; formats without a determinable mask yield an opaque rectangle, which is why other
  formats should support a mask.
-/

namespace SvgSkiaLean.Spec.Interact.CursorElement

inductive MaskKind | alphaChannel | colorKey (key : Nat) | none
  deriving DecidableEq, Repr

inductive Format | png | gif | bmp
  deriving DecidableEq, Repr

def maskKind : Format → MaskKind
  | .png => .alphaChannel
  | .gif => .colorKey 0
  | .bmp => .none

/-- A pixel: (colour, alpha). -/
abbrev Pixel := Nat × Nat

/-- Cursor shape: which pixels are part of the cursor. -/
def shape (k : MaskKind) (img : List Pixel) : List Bool :=
  img.map fun p => match k with
    | .alphaChannel => p.2 != 0
    | .colorKey key => p.1 != key
    | .none => true

/-- Formats every conforming user agent must accept for `cursor` `xlink:href`. -/
def requiredFormats : List Format := [.png]

theorem png_required_with_alpha_mask (img : List Pixel) :
    Format.png ∈ requiredFormats ∧ shape (maskKind .png) img = img.map (fun p => p.2 != 0) := by
  simp [requiredFormats, maskKind, shape]

theorem maskless_formats_opaque (img : List Pixel) :
    shape .none img = img.map (fun _ => true) ∧
    shape (maskKind .gif) [(0, 255), (7, 255)] = [false, true] ∧
    shape (maskKind .bmp) [(0, 0), (7, 255)] = [true, true] := by
  simp [shape, maskKind]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:interact.html#CursorElement"
  [ ⟨``png_required_with_alpha_mask, .spec, "Spec/Interact", a, "-",
      ["interact.CursorElement#2", "element.cursor"],
      "PNG is a required cursor image format and its alpha channel defines the cursor shape."⟩,
    ⟨``maskless_formats_opaque, .spec, "Spec/Interact", a, "-", ["interact.CursorElement#1"],
      "Without a transparency mask a cursor is an opaque rectangle; colour keys give a shape."⟩ ]

end SvgSkiaLean.Spec.Interact.CursorElement
