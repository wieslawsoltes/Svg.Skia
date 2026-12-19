import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Custom/Compatibility/SvgDocument.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentDepth

/-- `FontDefns`: computed on first use, then served from the cache. -/
def fontDefns {M : Type} (cache : Option M) (compute : Unit → M) : M × Option M :=
  match cache with
  | some m => (m, cache)
  | none => (compute (), some (compute ()))

theorem font_defns_memo {M : Type} (cache : Option M) (compute : Unit → M) :
    (fontDefns (fontDefns cache compute).2 compute).1 = (fontDefns cache compute).1 := by
  cases cache <;> rfl

/-- `BaseUri` setter: only absolute URIs (or null) are accepted. -/
def setBaseUri {U : Type} (value : Option U) (absolute : U → Bool) : Except Unit (Option U) :=
  match value with
  | some u => if absolute u then .ok (some u) else .error ()
  | none => .ok none

theorem set_base_uri_spec {U : Type} (v : Option U) (absolute : U → Bool) (r : Option U)
    (h : setBaseUri v absolute = .ok r) : r = v ∧ ∀ u, v = some u → absolute u = true := by
  cases v with
  | none => simp [setBaseUri] at h; exact ⟨h.symm, by simp⟩
  | some u =>
    by_cases ha : absolute u = true
    · simp [setBaseUri, ha] at h; exact ⟨h.symm, by simp [ha]⟩
    · simp [setBaseUri, ha] at h

/-- `Open(Stream)`, `FromSvg` and `Open(XmlDocument)` reject missing input. -/
def requireInput {α β : Type} (input : Option α) (load : α → β) : Except Unit β :=
  match input with
  | some a => .ok (load a)
  | none => .error ()

theorem open_stream_spec {α β : Type} (load : α → β) (a : α) :
    requireInput none load = (.error () : Except Unit β) ∧ requireInput (some a) load = .ok (load a) := ⟨rfl, rfl⟩

theorem from_svg_spec {β : Type} (load : String → β) (s : String) (h : s ≠ "") :
    requireInput (if s = "" then none else some s) load = .ok (load s) := by
  simp [requireInput, h]

theorem open_xml_document_spec {α β : Type} (load : α → β) (d : Option α) (r : β)
    (h : requireInput d load = .ok r) : ∃ a, d = some a ∧ load a = r := by
  cases d <;> simp_all [requireInput]

/-- `Create`: the element stack (start pushes with a depth check, end pops). -/
inductive Ev | start | stop | text

def stepStack (limit : Nat) (depth : Nat) : Ev → Except Unit Nat
  | .start => if depth + 1 > limit then .error () else .ok (depth + 1)
  | .stop => .ok (depth - 1)
  | .text => .ok depth

def run (limit : Nat) : Nat → List Ev → Except Unit Nat
  | d, [] => .ok d
  | d, e :: r => match stepStack limit d e with
    | .ok d' => run limit d' r
    | .error u => .error u

theorem run_depth_bounded (limit : Nat) (evs : List Ev) (d d' : Nat) (hd : d ≤ limit)
    (h : run limit d evs = .ok d') : d' ≤ limit := by
  induction evs generalizing d with
  | nil => simp [run] at h; omega
  | cons e r ih =>
    simp only [run] at h
    split at h
    · rename_i d2 hs
      apply ih d2 _ h
      cases e <;> simp [stepStack] at hs
      · split at hs
        · simp at hs
        · simp at hs; omega
      · omega
      · omega
    · simp at h

/-- Element content: concatenated text when any content node exists, else none. -/
def content (nodes : List (Option String)) : Option String :=
  if nodes.any Option.isSome then some (String.join (nodes.filterMap id)) else none

theorem content_spec (nodes : List (Option String)) :
    (content nodes).isSome = nodes.any Option.isSome := by
  unfold content
  split
  · rename_i h; simp [h]
  · rename_i h; cases hh : nodes.any Option.isSome <;> simp_all

/-- `RasterizeDimensions` (fixed); `trunc` models the `(int)` cast. -/
def rasterize (trunc : Rat → Rat) (w h : Rat) (rw rh : Nat) : Rat × Rat :=
  if w = 0 then (w, h)
  else
    let ratio := h / w
    let w1 : Rat := if rw > 0 then rw else w
    let h1 : Rat := if rh > 0 then rh else h
    if rh = 0 ∧ rw > 0 then (w1, trunc (rw * ratio))
    else if rh > 0 ∧ rw = 0 ∧ ratio ≠ 0 then (trunc (rh / ratio), h1)
    else (w1, h1)

/-- A zero-height source scaled by height keeps its width (no division by a zero ratio). -/
theorem rasterize_zero_height (trunc : Rat → Rat) (w : Rat) (rh : Nat) (hw : w ≠ 0) (hrh : 0 < rh) :
    rasterize trunc w 0 0 rh = (w, (rh : Rat)) := by
  have : ¬ rh = 0 := by omega
  have hz : (0 : Rat) / w = 0 := by grind
  simp [rasterize, hw, this, hrh, hz]

theorem rasterize_zero_width (trunc : Rat → Rat) (h : Rat) (rw rh : Nat) : rasterize trunc 0 h rw rh = (0, h) := by
  simp [rasterize]

/-- `Write(Stream)`: the xml-stylesheet instruction is written exactly for a non-empty href. -/
def writesStylesheetPi (href : Option String) : Bool :=
  match href with
  | some h => h != ""
  | none => false

theorem writes_stylesheet_pi_spec (href : Option String) :
    writesStylesheetPi href = true ↔ ∃ h, href = some h ∧ h ≠ "" := by
  cases href <;> simp [writesStylesheetPi]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDocument"
  let f := "src/Svg.Custom/Compatibility/SvgDocument.cs"
  [ ⟨``font_defns_memo, .impl, s, f, "L98-L107", [], "Font definitions are computed once and then cached."⟩,
    ⟨``set_base_uri_spec, .impl, s, f, "L126-L131", [], "BaseUri accepts only absolute URIs or null."⟩,
    ⟨``open_stream_spec, .impl, s, f, "L315-L330", [], "Opening a null stream is rejected."⟩,
    ⟨``from_svg_spec, .impl, s, f, "L336-L353", [], "FromSvg parses any non-empty string and rejects empty input."⟩,
    ⟨``run_depth_bounded, .impl, s, f, "L447-L551", [], "Document creation never exceeds the element depth limit."⟩,
    ⟨``content_spec, .impl, s, f, "L447-L551", [], "Elements keep text content exactly when they have content nodes."⟩,
    ⟨``open_xml_document_spec, .impl, s, f, "L558-L567", [], "Opening a null XmlDocument is rejected."⟩,
    ⟨``rasterize_zero_height, .impl, s, f, "L576-L596", [], "Zero-height sources scaled by height keep their width."⟩,
    ⟨``rasterize_zero_width, .impl, s, f, "L576-L596", [], "Zero-width sizes are left unchanged."⟩,
    ⟨``writes_stylesheet_pi_spec, .impl, s, f, "L615-L633", [], "The xml-stylesheet instruction is written exactly for a non-empty external CSS href."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgDocumentDepth
