import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §G.5 Conforming SVG servers

  * A server's requirements include every generator requirement.
  * Stand-alone SVG files are served as `image/svg+xml`.
  * Compression is announced: on-the-fly compression with `Transfer-Encoding`, stored
    compressed content (`.svgz`) with `Content-Encoding`, naming gzip or deflate. A client
    decoding by those headers then recovers the original file.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGServers

inductive Req | conformingOutput | atagPriority1 | svgMediaType | compressionHeaders
  deriving DecidableEq, Repr

def generatorReqs : List Req := [.conformingOutput, .atagPriority1]
def serverReqs : List Req := generatorReqs ++ [.svgMediaType, .compressionHeaders]

theorem server_includes_generator : ∀ r ∈ generatorReqs, r ∈ serverReqs := by
  intro r hr; simp [serverReqs, hr]

inductive Enc | gzip | deflate
  deriving DecidableEq, Repr

structure StoredFile where
  /-- stand-alone SVG file (`.svg` / `.svgz`) -/
  svg : Bool
  /-- compression the file is stored with (`.svgz` → gzip) -/
  stored : Option Enc
  deriving DecidableEq, Repr

structure Response where
  contentType : String
  contentEncoding : Option Enc
  transferEncoding : Option Enc
  deriving DecidableEq, Repr

def serve (f : StoredFile) (onTheFly : Option Enc) : Response :=
  ⟨if f.svg then "image/svg+xml" else "application/octet-stream", f.stored, onTheFly⟩

theorem svg_media_type (f : StoredFile) (t : Option Enc) (h : f.svg = true) :
    (serve f t).contentType = "image/svg+xml" := by simp [serve, h]

theorem compression_headers (f : StoredFile) (t : Option Enc) :
    (serve f t).contentEncoding = f.stored ∧ (serve f t).transferEncoding = t := by
  simp [serve]

variable {B : Type}

/-- Client decoding: undo transfer coding, then content coding. -/
def clientDecode (dec : Enc → B → B) (r : Response) (body : B) : B :=
  let b := match r.transferEncoding with | some e => dec e body | none => body
  match r.contentEncoding with | some e => dec e b | none => b

/-- Server body: stored bytes (possibly compressed), compressed again if on the fly. -/
def wireBody (comp : Enc → B → B) (f : StoredFile) (t : Option Enc) (original : B) : B :=
  let stored := match f.stored with | some e => comp e original | none => original
  match t with | some e => comp e stored | none => stored

theorem headers_make_content_decodable (comp dec : Enc → B → B)
    (inv : ∀ e b, dec e (comp e b) = b) (f : StoredFile) (t : Option Enc) (original : B) :
    clientDecode dec (serve f t) (wireBody comp f t original) = original := by
  cases hs : f.stored <;> cases t <;> simp [clientDecode, serve, wireBody, hs, inv]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let a := "spec:conform.html#ConformingSVGServers"
  [ ⟨``server_includes_generator, .spec, s, a, "-", ["conform.ConformingSVGServers#1"],
      "Every Conforming SVG Generator requirement is a server requirement."⟩,
    ⟨``svg_media_type, .spec, s, a, "-", ["conform.ConformingSVGServers#2"],
      "Stand-alone SVG files are served with media type image/svg+xml."⟩,
    ⟨``compression_headers, .spec, s, a, "-",
      ["conform.ConformingSVGServers#3", "conform.ConformingSVGServers#4"],
      "Stored compression is sent as Content-Encoding, on-the-fly compression as Transfer-Encoding."⟩,
    ⟨``headers_make_content_decodable, .spec, s, a, "-",
      ["conform.ConformingSVGServers#3", "conform.ConformingSVGServers#4"],
      "With those headers a client recovers the original file by undoing both codings."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGServers
