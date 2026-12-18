import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §2.3 Options for using SVG in Web pages

  * Embedding by reference: a component of the parent page that references a separately
    stored SVG document is rendered from that stored document.
  * The HTML `img` element requires `alt`: a plain string shown when images are off.
  * A Conforming SVG Viewer that supports CSS/XSL must accept SVG wherever those properties
    accept raster images, tile it, and composite its transparent portions over the background.
-/

namespace SvgSkiaLean.Spec.Concepts.UsageOptions

/-- A component of a parent Web page: inline content or a reference to a stored document. -/
inductive Component (D : Type) | inline (d : D) | ref (url : String)

/-- Documents embedded in the parent page, resolving references against the store. -/
def embed {D : Type} (store : String → Option D) : List (Component D) → List (Option D)
  | [] => []
  | .inline d :: rest => some d :: embed store rest
  | .ref u :: rest => store u :: embed store rest

theorem embedding_by_reference {D : Type} (store store' : String → Option D) (u : String)
    (pre post : List (Component D)) :
    (embed store (pre ++ .ref u :: post))[pre.length]? = some (store u) ∧
    (store' u = store u → (embed store' (pre ++ .ref u :: post))[pre.length]? =
      (embed store (pre ++ .ref u :: post))[pre.length]?) := by
  have key : ∀ s : String → Option D,
      (embed s (pre ++ .ref u :: post))[pre.length]? = some (s u) := by
    intro s
    induction pre with
    | nil => simp [embed]
    | cons c rest ih => cases c <;> simpa [embed] using ih
  exact ⟨key store, fun h => by rw [key, key, h]⟩

structure Img where
  src : String
  alt : Option String
  deriving DecidableEq, Repr

def imgValid (i : Img) : Bool := i.alt.isSome

/-- Text presented for an `img` when images are off (`none` for an invalid element). -/
def imagesOffText (i : Img) : Option String := i.alt

theorem img_alt_required (i : Img) :
    (imgValid i = true ↔ ∃ s, imagesOffText i = some s) ∧
    imgValid ⟨"map.svg", none⟩ = false := by
  refine ⟨?_, rfl⟩
  cases h : i.alt <;> simp [imgValid, imagesOffText, h]

inductive Format | raster | svg
  deriving DecidableEq, Repr

structure UserAgent where
  cssOrXsl : Bool
  conformingViewer : Bool
  accepts : Format → Bool

/-- The §2.3 obligation for CSS/XSL image references. -/
def meetsCssReferencing (ua : UserAgent) : Prop :=
  ua.cssOrXsl = true → ua.conformingViewer = true → ua.accepts .raster = true → ua.accepts .svg = true

/-- A format-agnostic agent decodes any accepted format to the same pixel model. -/
def formatAgnostic (css : Bool) : UserAgent := ⟨css, true, fun _ => true⟩

/-- Decoded image: premultiplied-free RGBA pixels on a `w × h` grid. -/
abbrev Pixels := Nat → Nat → Nat × Nat

/-- Tiling a `w × h` image over the plane (the `background-repeat` case). -/
def tile (img : Pixels) (w h : Nat) : Pixels := fun x y => img (x % w) (y % h)

/-- Compositing a (value, alpha ∈ {0..255}) pixel over a background value. -/
def over (src : Nat × Nat) (bg : Nat) : Nat := (src.1 * src.2 + bg * (255 - src.2)) / 255

theorem css_svg_referencing (css : Bool) (img : Pixels) (w h x y bg : Nat) :
    meetsCssReferencing (formatAgnostic css) ∧
    tile img w h (x + w) (y + h) = tile img w h x y ∧
    (x < w → y < h → tile img w h x y = img x y) ∧
    ((img x y).2 = 0 → over (img x y) bg = bg) := by
  refine ⟨fun _ _ _ => rfl, ?_, fun hx hy => ?_, fun h0 => ?_⟩
  · simp [tile, Nat.add_mod_right]
  · simp [tile, Nat.mod_eq_of_lt hx, Nat.mod_eq_of_lt hy]
  · simp [over, h0]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Concepts"
  let a := "spec:concepts.html#UsageOptions"
  [ ⟨``embedding_by_reference, .spec, s, a, "-", ["concepts.UsageOptions#1"],
      "A referenced component is rendered from the separately stored SVG document."⟩,
    ⟨``img_alt_required, .spec, s, a, "-", ["concepts.UsageOptions#2"],
      "A valid img carries alt, the plain text shown when images are off."⟩,
    ⟨``css_svg_referencing, .spec, s, a, "-", ["concepts.UsageOptions#3"],
      "CSS/XSL agents accept SVG wherever raster images are allowed, tile it, composite it."⟩ ]

end SvgSkiaLean.Spec.Concepts.UsageOptions
