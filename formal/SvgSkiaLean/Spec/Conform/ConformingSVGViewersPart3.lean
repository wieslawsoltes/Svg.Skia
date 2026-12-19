import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §G.8 Conforming SVG viewers: printing, resolution, HTTP encodings, screen updates

  * Printing renders the same primitives as display: colours are kept and geometry is scaled
    from the display resolution to the printer resolution.
  * The parent environment passes the physical device resolution when known, otherwise a
    reasonable default (96 dpi, within the common 72–300 dpi range).
  * HTTP: the request advertises at least gzip and deflate; gzip/deflate-coded bodies are
    decompressed; compressed content whose coding headers are missing or mismatched is not
    rendered and the document is in error.
  * Restricted screen updates: only the damaged region is redrawn; outside it the frame buffer
    is untouched, and if every change lies inside it the result equals a full redraw.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGViewersPart3

structure Prim where
  x : Rat
  y : Rat
  color : Nat
  deriving DecidableEq, Repr

/-- Render primitives in user units (96 per inch) onto a device of `dpi` dots per inch. -/
def renderAt (dpi : Rat) (ps : List Prim) : List Prim :=
  ps.map fun p => ⟨p.x * (dpi / 96), p.y * (dpi / 96), p.color⟩

theorem printing_same_features (ps : List Prim) (printerDpi : Rat) :
    (renderAt printerDpi ps).map (·.color) = (renderAt 96 ps).map (·.color) ∧
    (renderAt printerDpi ps).length = (renderAt 96 ps).length ∧
    renderAt 96 ps = ps := by
  refine ⟨by simp [renderAt], by simp [renderAt], ?_⟩
  have h : (96 : Rat) / 96 = 1 := by decide +kernel
  simp [renderAt, h]

def defaultDpi : Rat := 96

def deviceResolution (physical : Option Rat) : Rat := physical.getD defaultDpi

theorem device_resolution_passed (r : Rat) :
    deviceResolution (some r) = r ∧ deviceResolution none = 96 ∧
    72 ≤ deviceResolution none ∧ deviceResolution none ≤ 300 := by
  refine ⟨rfl, rfl, ?_, ?_⟩ <;> decide

inductive Coding | gzip | deflate | br
  deriving DecidableEq, Repr

def acceptEncoding : List Coding := [.gzip, .deflate]

def decompresses (c : Coding) : Bool := c == .gzip || c == .deflate

inductive Outcome | render | inError
  deriving DecidableEq, Repr

/-- Compressed content with compression `applied`; headers announce the codings. -/
def receiveCompressed (applied : Coding) (contentEnc transferEnc : Option Coding) : Outcome :=
  if contentEnc = some applied ∨ transferEnc = some applied then .render else .inError

theorem http_codings :
    Coding.gzip ∈ acceptEncoding ∧ Coding.deflate ∈ acceptEncoding ∧
    ∀ c ∈ acceptEncoding, decompresses c = true := by decide

theorem compressed_headers_must_match (applied : Coding) (ce te : Option Coding) :
    (receiveCompressed applied ce te = .render ↔ (ce = some applied ∨ te = some applied)) ∧
    receiveCompressed applied none none = .inError ∧
    (applied ≠ .deflate → receiveCompressed applied (some .deflate) none = .inError) := by
  refine ⟨?_, by simp [receiveCompressed], fun h => ?_⟩
  · unfold receiveCompressed; split <;> simp_all
  · simp [receiveCompressed]; exact fun e => h e.symm

/-! ### Compressed streams, quantified

  `compress`/`inflate` are the RFC 1952 (gzip) and RFC 1951 (deflate) codecs, abstracted by their
  defining round-trip property. -/

/-- Client-side decoding of a received stream: the content type is carried through untouched
  and plays no part in the decision to decompress. -/
def decodeStream (inflate : Coding → List Nat → List Nat) (contentType : String)
    (enc : Option Coding) (body : List Nat) : String × List Nat :=
  match enc with
  | some c => if decompresses c then (contentType, inflate c body) else (contentType, body)
  | none => (contentType, body)

/-- gzip and deflate streams are decompressed for every content type (SVG, script, images). -/
theorem compressed_streams_any_content_type (compress inflate : Coding → List Nat → List Nat)
    (hrt : ∀ c ∈ acceptEncoding, ∀ bs, inflate c (compress c bs) = bs)
    (contentType : String) (c : Coding) (hc : c = .gzip ∨ c = .deflate) (bs : List Nat) :
    decodeStream inflate contentType (some c) (compress c bs) = (contentType, bs) := by
  have hm : c ∈ acceptEncoding := by rcases hc with rfl | rfl <;> decide
  have hd : decompresses c = true := by rcases hc with rfl | rfl <;> rfl
  simp [decodeStream, hd, hrt c hm]

/-- HTTP fetch: the client sends `Accept-Encoding: gzip, deflate`; a server honouring that header
  picks a content coding from it (or none); the client decompresses what it receives. -/
def httpFetch (compress inflate : Coding → List Nat → List Nat)
    (server : List Coding → Option Coding) (contentType : String) (bs : List Nat) :
    String × List Nat :=
  match server acceptEncoding with
  | some c => decodeStream inflate contentType (some c) (compress c bs)
  | none => decodeStream inflate contentType none bs

theorem http_fetch_recovers_resource (compress inflate : Coding → List Nat → List Nat)
    (hrt : ∀ c ∈ acceptEncoding, ∀ bs, inflate c (compress c bs) = bs)
    (server : List Coding → Option Coding)
    (hs : ∀ acc c, server acc = some c → c ∈ acc) (contentType : String) (bs : List Nat) :
    httpFetch compress inflate server contentType bs = (contentType, bs) ∧
    Coding.gzip ∈ acceptEncoding ∧ Coding.deflate ∈ acceptEncoding := by
  refine ⟨?_, by decide, by decide⟩
  unfold httpFetch
  split
  · rename_i c hc
    have hm := hs _ _ hc
    have : c = .gzip ∨ c = .deflate := by simpa [acceptEncoding] using hm
    exact compressed_streams_any_content_type compress inflate hrt contentType c this bs
  · rfl

abbrev Frame := Nat → Nat → Nat

structure Rect where
  x0 : Nat
  y0 : Nat
  x1 : Nat
  y1 : Nat

def Rect.contains (r : Rect) (x y : Nat) : Bool := r.x0 ≤ x && x < r.x1 && r.y0 ≤ y && y < r.y1

/-- Redraw only the damaged rectangle. -/
def restrictedUpdate (old new : Frame) (dirty : Rect) : Frame :=
  fun x y => if dirty.contains x y then new x y else old x y

theorem restricted_updates (old new : Frame) (dirty : Rect) :
    (∀ x y, dirty.contains x y = false → restrictedUpdate old new dirty x y = old x y) ∧
    ((∀ x y, new x y ≠ old x y → dirty.contains x y = true) → restrictedUpdate old new dirty = new) := by
  refine ⟨fun x y h => by simp [restrictedUpdate, h], fun h => ?_⟩
  funext x y
  unfold restrictedUpdate
  split
  · rfl
  · rename_i hc
    exact Decidable.byContradiction fun hne => hc (h x y (Ne.symm hne))

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let a := "spec:conform.html#ConformingSVGViewers"
  [ ⟨``printing_same_features, .spec, s, a, "-", ["conform.ConformingSVGViewers#4"],
      "Printing keeps every primitive and its colour, scaling geometry to printer resolution."⟩,
    ⟨``device_resolution_passed, .spec, s, a, "-",
      ["conform.ConformingSVGViewers#5", "conform.ConformingSVGViewers#6"],
      "Known physical resolution is passed through; otherwise a reasonable default (96 dpi)."⟩,
    ⟨``compressed_streams_any_content_type, .spec, s, a, "-", ["conform.ConformingSVGViewers#10"],
      "gzip- and deflate-encoded streams are decompressed for any content type."⟩,
    ⟨``http_fetch_recovers_resource, .spec, s, a, "-",
      ["conform.ConformingSVGViewers#11", "conform.ConformingSVGViewers#10"],
      "Accept-Encoding lists gzip and deflate; any server choice from it is decompressed back."⟩,
    ⟨``http_codings, .spec, s, a, "-", ["conform.ConformingSVGViewers#11"],
      "Accept-Encoding advertises gzip and deflate, and both are decompressed."⟩,
    ⟨``compressed_headers_must_match, .spec, s, a, "-", ["conform.ConformingSVGViewers#12"],
      "Compressed content with missing or mismatched coding headers is an error, not rendered."⟩,
    ⟨``restricted_updates, .spec, s, a, "-", ["conform.ConformingSVGViewers#23"],
      "Restricted updates touch only the damaged area yet equal a full redraw."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGViewersPart3
