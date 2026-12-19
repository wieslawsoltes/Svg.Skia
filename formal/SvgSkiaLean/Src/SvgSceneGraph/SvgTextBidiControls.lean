import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgTextBidiResolver.cs — bidi controls, visual text and code points

  `BidiCodepoint` (char length defaults to the text length), `ApplyBrowserCompatibleControls`
  (the control characters wrapped around the text per `unicode-bidi` and `direction`),
  `TryGetVisualText`, the three `CreateVisualRuns` overloads, `CreateLineVisualRuns` (paragraph runs
  clipped to the line), `ContainsMixedStrongDirections`, `ContainsRightToLeftStrongDirection`,
  `ContainsExplicitBidiControlCodepoint`, `IsAsciiText`, `IsExplicitBidiControlCodepoint`,
  `GetStrongDirection`, `ResolveComputedTextProperty`, `ParseUnicodeBidiMode`,
  `HasDeclaredTextProperty`, `HasRightToLeftWritingMode`, `CreateCodepoints`,
  `AddSourceCodepoints` and `AddSyntheticControls` (zero-length controls).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiControls

/-- `BidiCodepoint`: a negative char length means "use the text length". -/
def charLength (textLength : Nat) (requested : Int) : Nat := if 0 ≤ requested then requested.toNat else textLength

theorem char_length_default (n : Nat) : charLength n (-1) = n := rfl

inductive Mode where
  | normal
  | embed
  | isolate
  | bidiOverride
  | isolateOverride
  | plaintext
  deriving DecidableEq

/-- `ApplyBrowserCompatibleControls` (when no visual reordering was produced). -/
def controls (m : Mode) (rtl : Bool) : String × String :=
  match m, rtl with
  | .bidiOverride, true => ("\u202E", "\u202C")
  | .bidiOverride, false => ("\u202D", "\u202C")
  | .isolateOverride, true => ("\u2067\u202E", "\u202C\u2069")
  | .isolateOverride, false => ("\u2066\u202D", "\u202C\u2069")
  | .embed, true => ("\u202B", "\u202C")
  | .embed, false => ("\u202A", "\u202C")
  | .isolate, true => ("\u2067", "\u2069")
  | .isolate, false => ("\u2066", "\u2069")
  | _, true => ("\u202B", "\u202C")
  | _, false => ("", "")

theorem controls_normal_ltr : controls .normal false = ("", "") := rfl

theorem controls_isolate_rtl : controls .isolate true = ("\u2067", "\u2069") := rfl

/-- `TryGetVisualText`: overrides reverse right-to-left text by code point; otherwise reordering is
    only attempted for mixed or explicitly controlled text with several runs. -/
def visualText (m : Mode) (rtl mixedOrControls : Bool) (runs : Nat) (cps : List String) : Option (List String) :=
  if cps.isEmpty then none
  else if m = .bidiOverride ∨ m = .isolateOverride then (if rtl then some cps.reverse else none)
  else if !mixedOrControls || runs ≤ 1 then none else some cps

theorem visual_text_override_reverses (a b : String) : visualText .bidiOverride true false 0 [a, b] = some [b, a] := rfl

theorem visual_text_unmixed (r : Bool) (n : Nat) (cps : List String) : visualText .normal r false n cps = none := by
  unfold visualText; split
  · rfl
  · simp

/-- `CreateVisualRuns` overloads: no spans use the plain path; empty text has no runs; plaintext
    with paragraph separators resolves each paragraph. -/
inductive Path where
  | none
  | paragraphs
  | single
  deriving DecidableEq

def visualPath (count : Nat) (m : Mode) (separators : Bool) : Path :=
  if count = 0 then .none else if m = .plaintext && separators then .paragraphs else .single

theorem visual_path_empty (m : Mode) (s : Bool) : visualPath 0 m s = .none := rfl

theorem visual_path_plaintext : visualPath 3 .plaintext true = .paragraphs := rfl

theorem visual_path_spans_fallback (n : Nat) (h : 0 < n) : visualPath n .embed true = .single := by
  simp [visualPath]; omega

/-- `CreateLineVisualRuns`: paragraph runs clipped to the line. -/
def clip (lineStart lineEnd : Nat) (run : Nat × Nat) : Option (Nat × Nat) :=
  let s := max lineStart run.1
  let e := min lineEnd (run.1 + run.2)
  if s < e then some (s, e - s) else none

theorem clip_outside (a b : Nat) (r : Nat × Nat) (h : r.1 + r.2 ≤ a) : clip a b r = none := by
  simp [clip]; omega

theorem clip_vector : clip 2 6 (0, 4) = some (2, 2) := rfl

/-- `ContainsMixedStrongDirections` / `ContainsRightToLeftStrongDirection` over strong directions
    (`1` LTR, `-1` RTL, `0` neutral); ASCII text is never mixed. -/
def mixed (ascii : Bool) (dirs : List Int) : Bool := !ascii && dirs.contains 1 && dirs.contains (-1)

theorem mixed_ascii (d : List Int) : mixed true d = false := rfl

def hasRtl (ascii : Bool) (dirs : List Int) : Bool := !ascii && dirs.contains (-1)

theorem has_rtl_vector : hasRtl false [0, -1] = true := rfl

def hasControls (ascii : Bool) (explicit : List Bool) : Bool := !ascii && explicit.any id

theorem has_controls_ascii (e : List Bool) : hasControls true e = false := rfl

/-- `IsAsciiText`: empty text counts as ASCII. -/
def ascii (s : List Char) : Bool := s.all (·.toNat ≤ 0x7F)

theorem ascii_empty : ascii [] = true := rfl

theorem ascii_hebrew : ascii ['a', '\u05D0'] = false := by decide

/-- `IsExplicitBidiControlCodepoint`. -/
def explicitControl (s : Nat) : Bool := [0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069].contains s

theorem explicit_control_vector : explicitControl 0x202E = true ∧ explicitControl 0x200F = false := by decide

/-- `GetStrongDirection(string)`: empty code points are neutral. -/
def strongDirection (s : Option Int) : Int := s.getD 0

theorem strong_direction_empty : strongDirection none = 0 := rfl

/-- `ResolveComputedTextProperty`: blank computed values use the fallback. -/
def computed (value : Option String) (fallback : String) : String :=
  match value with
  | some v => if v.isEmpty then fallback else v
  | none => fallback

theorem computed_missing (f : String) : computed none f = f := rfl

/-- `ParseUnicodeBidiMode`. -/
def parseMode (v : String) : Mode :=
  match v with
  | "embed" => .embed
  | "isolate" => .isolate
  | "bidi-override" => .bidiOverride
  | "isolate-override" => .isolateOverride
  | "plaintext" => .plaintext
  | _ => .normal

theorem parse_mode_vectors : parseMode "bidi-override" = .bidiOverride ∧ parseMode "bogus" = .normal := by decide

/-- `HasDeclaredTextProperty`: any ancestor-or-self declaration. -/
def declared (chain : List Bool) : Bool := chain.any id

theorem declared_ancestor : declared [false, false, true] = true := rfl

/-- `HasRightToLeftWritingMode`: the nearest declaration decides; spans' own attribute is skipped. -/
def rtlWritingMode : List (Bool × Option String) → Bool
  | [] => false
  | (isSpanAttr, v) :: rest =>
    if isSpanAttr then rtlWritingMode rest
    else match v with
      | some w => w = "rl" || w = "rl-tb"
      | none => rtlWritingMode rest

theorem rtl_writing_mode_vectors : rtlWritingMode [(false, none), (false, some "rl-tb")] = true ∧
    rtlWritingMode [(true, some "rl"), (false, some "lr")] = false := by decide

/-- `CreateCodepoints` / `AddSourceCodepoints`: one code point per scalar with its start offset. -/
def offsets : Nat → List Nat → List Nat
  | _, [] => []
  | o, l :: ls => o :: offsets (o + l) ls

theorem offsets_vector : offsets 0 [1, 2, 1] = [0, 1, 3] := rfl

theorem source_offsets_from (s : Nat) (ls : List Nat) (h : ls ≠ []) : (offsets s ls).head? = some s := by
  cases ls with
  | nil => exact absurd rfl h
  | cons l ls => rfl

/-- `AddSyntheticControls`: controls take no source characters. -/
def synthetic (controls : List Nat) (at_ : Nat) : List (Nat × Nat) := controls.map fun _ => (at_, 0)

theorem synthetic_zero_length (cs : List Nat) (a : Nat) (p : Nat × Nat) (h : p ∈ synthetic cs a) : p.2 = 0 := by
  simp [synthetic] at h; obtain ⟨_, _, rfl⟩ := h; rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgTextBidiResolver"
  let f := "src/Svg.SceneGraph/SvgTextBidiResolver.cs"
  let ub := ["property.unicode-bidi"]
  let bidi := ["text.RelationshipWithBiDirectionality"]
  [ ⟨``char_length_default, .impl, s, f, "L76-L84", [], "Code point length defaults to its text length."⟩,
    ⟨``controls_normal_ltr, .impl, s, f, "L163-L190", ub, "Normal left-to-right text needs no controls."⟩,
    ⟨``controls_isolate_rtl, .impl, s, f, "L163-L190", ub, "isolate with rtl uses RLI/PDI."⟩,
    ⟨``visual_text_override_reverses, .impl, s, f, "L192-L228", ub, "Right-to-left overrides reverse the code points."⟩,
    ⟨``visual_text_unmixed, .impl, s, f, "L192-L228", bidi, "Unmixed text needs no visual reordering."⟩,
    ⟨``visual_path_empty, .impl, s, f, "L239-L252", bidi, "Empty text has no visual runs."⟩,
    ⟨``clip_outside, .impl, s, f, "L254-L284", bidi, "Runs outside the line are dropped."⟩,
    ⟨``clip_vector, .impl, s, f, "L254-L284", bidi, "Runs are clipped to the line."⟩,
    ⟨``visual_path_spans_fallback, .impl, s, f, "L286-L305", bidi, "Non-plaintext paragraphs resolve as one."⟩,
    ⟨``visual_path_plaintext, .impl, s, f, "L286-L305", ub, "plaintext resolves each paragraph."⟩,
    ⟨``mixed_ascii, .impl, s, f, "L307-L335", bidi, "ASCII text is never mixed."⟩,
    ⟨``has_rtl_vector, .impl, s, f, "L337-L353", bidi, "Hebrew letters are right-to-left."⟩,
    ⟨``has_controls_ascii, .impl, s, f, "L355-L371", ub, "ASCII text has no bidi controls."⟩,
    ⟨``ascii_empty, .impl, s, f, "L373-L389", [], "Empty text is ASCII."⟩,
    ⟨``ascii_hebrew, .impl, s, f, "L373-L389", [], "Hebrew is not ASCII."⟩,
    ⟨``explicit_control_vector, .impl, s, f, "L391-L395", ub, "Embedding and isolate controls are explicit."⟩,
    ⟨``strong_direction_empty, .impl, s, f, "L397-L410", bidi, "Empty code points are neutral."⟩,
    ⟨``computed_missing, .impl, s, f, "L412-L418", [], "Missing computed values use the fallback."⟩,
    ⟨``parse_mode_vectors, .impl, s, f, "L420-L446", ub, "unicode-bidi keywords are parsed."⟩,
    ⟨``declared_ancestor, .impl, s, f, "L448-L460", [], "Ancestor declarations count."⟩,
    ⟨``rtl_writing_mode_vectors, .impl, s, f, "L462-L482", ["property.writing-mode"], "rl and rl-tb are right-to-left writing modes."⟩,
    ⟨``offsets_vector, .impl, s, f, "L484-L497", ["text.CharactersAndGlyphs"], "Code point offsets accumulate."⟩,
    ⟨``source_offsets_from, .impl, s, f, "L550-L560", [], "Source code points start at the range start."⟩,
    ⟨``synthetic_zero_length, .impl, s, f, "L562-L571", ub, "Synthetic controls take no source characters."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgTextBidiControls
