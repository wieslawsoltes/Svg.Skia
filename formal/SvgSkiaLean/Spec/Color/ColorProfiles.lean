import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 Chapter 12 Color: the `color` property and color profiles

  * `color` is inherited and provides the value of `currentColor`;
  * `color-profile` property: `auto` uses an embedded profile else sRGB; `sRGB` overrides the
    embedded profile; a `<name>` uses the *last* matching profile description, falling back to
    the embedded one; an `<iri>` overrides;
  * `color-profile` element: `local` is searched before `xlink:href`; the name `sRGB`
    (case-insensitive) is predefined and descriptions using it are ignored.
-/

namespace SvgSkiaLean.Spec.Color.ColorProfiles

/-- A `color-profile` description entry. -/
structure ProfileDesc where
  name : String
  local? : Option String
  href? : Option String
  deriving Repr, DecidableEq

def lower (s : String) : String := String.ofList (s.toList.map Char.toLower)

/-- Descriptions named `sRGB` (any case) are ignored. -/
def usable (d : ProfileDesc) : Bool := lower d.name != "srgb"

/-- Last usable description with a given name. -/
def lastMatch (db : List ProfileDesc) (n : String) : Option ProfileDesc :=
  (db.filter (fun d => usable d && d.name == n)).getLast?

inductive Source | srgb | embedded | profile (d : ProfileDesc) | iri (r : String)
  deriving Repr, DecidableEq

inductive ProfileProp | auto | srgb | name (n : String) | iri (r : String)
  deriving Repr, DecidableEq

/-- Source profile used for a raster image. -/
def sourceProfile (db : List ProfileDesc) (hasEmbedded : Bool) : ProfileProp → Source
  | .auto => if hasEmbedded then .embedded else .srgb
  | .srgb => .srgb
  | .name n => match lastMatch db n with
    | some d => .profile d
    | none => if hasEmbedded then .embedded else .srgb
  | .iri r => .iri r

theorem source_profile_rules (db : List ProfileDesc) (e : Bool) (r : String) :
    sourceProfile db true .auto = .embedded ∧ sourceProfile db false .auto = .srgb ∧
    sourceProfile db e .srgb = .srgb ∧ sourceProfile db e (.iri r) = .iri r := by
  simp [sourceProfile]

/-- The last matching description wins: appending a newer description with the same name
    overrides earlier ones. -/
theorem last_match_wins (db : List ProfileDesc) (d : ProfileDesc) (hu : usable d = true) :
    lastMatch (db ++ [d]) d.name = some d := by
  simp [lastMatch, List.filter_append, hu]

/-- A description named `sRGB`/`SRGB` can never be selected. -/
theorem srgb_name_reserved :
    lastMatch [⟨"sRGB", none, none⟩] "sRGB" = none ∧
    lastMatch [⟨"SRGB", some "x", none⟩] "SRGB" = none := by decide

/-- Location resolution: `local` is searched first, then `xlink:href`. -/
def locate (available : String → Bool) (d : ProfileDesc) : Option String :=
  match d.local? with
  | some l => if available l then some l else d.href?
  | none => d.href?

theorem local_before_href (avail : String → Bool) (l h : String) :
    (avail l = true → locate avail ⟨"p", some l, some h⟩ = some l) ∧
    (avail l = false → locate avail ⟨"p", some l, some h⟩ = some h) := by
  constructor <;> intro hl <;> simp [locate, hl]

/-- `color` is inherited: `currentColor` resolves to the nearest specified `color`. -/
def computedColor {α : Type} (initial : α) : List (Option α) → α
  | [] => initial
  | some c :: _ => c
  | none :: rest => computedColor initial rest

theorem current_color_inherited {α : Type} (init c : α) (n : Nat) :
    computedColor init (List.replicate n none ++ [some c]) = c := by
  induction n with
  | zero => rfl
  | succ n ih => simpa [List.replicate_succ, computedColor] using ih

/-- `rendering-intent` values; `auto` is the default. -/
def renderingIntentValues : List String :=
  ["auto", "perceptual", "relative-colorimetric", "saturation", "absolute-colorimetric"]

theorem rendering_intent_values : renderingIntentValues.head? = some "auto" ∧
    renderingIntentValues.Nodup := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Color"
  [ ⟨``source_profile_rules, .spec, s, "spec:color.html#ColorProfileProperty", "-",
      ["color.ColorProfileProperty", "property.color-profile", "color.ColorProfileDescriptions",
       "color.ColorProfileDescriptionsOverview"],
      "color-profile auto uses the embedded profile else sRGB; sRGB and IRIs override."⟩,
    ⟨``last_match_wins, .spec, s, "spec:color.html#ColorProfileProperty", "-",
      ["color.ColorProfileProperty", "color.ColorProfileAtRule", "color.ColorProfileAlternatives",
       "color.InterfaceSVGColorProfileRule"],
      "Profile names resolve to the last matching description."⟩,
    ⟨``srgb_name_reserved, .spec, s, "spec:color.html#ColorProfileElement", "-",
      ["color.ColorProfileElement", "element.color-profile", "attribute.name"],
      "The name sRGB is predefined; descriptions using it (any case) are ignored."⟩,
    ⟨``local_before_href, .spec, s, "spec:color.html#ColorProfileElement", "-",
      ["color.ColorProfileElement", "attribute.local", "attribute.xlink:href",
       "color.InterfaceSVGColorProfileElement", "color.DOMInterfaces"],
      "A locally stored profile is searched before xlink:href."⟩,
    ⟨``current_color_inherited, .spec, s, "spec:color.html#ColorProperty", "-",
      ["color.ColorProperty", "property.color", "color.ColorIntroduction", "color.Chapter"],
      "color is inherited and supplies currentColor."⟩,
    ⟨``rendering_intent_values, .spec, s, "spec:color.html#ColorProfileElement", "-",
      ["attribute.rendering-intent", "color.ColorProfileElement"],
      "rendering-intent has five distinct values with auto first (default)."⟩ ]

end SvgSkiaLean.Spec.Color.ColorProfiles
