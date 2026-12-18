import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Painting/SvgDeferredPaintServer.cs, Svg2/SvgElementHrefExtensions.cs

  * `currentColor` (SVG 1.1 §11.2, CSS `color`) resolves to the nearest ancestor-or-self with an
    explicit colour (attribute or cascaded style), else black.
  * Paint references resolve once per document binding against the document that defined them,
    falling back to the fallback paint (or `none`); re-binding clears the cache.
  * Effective `href` (SVG 2 §5.6 / SVG 1.1 `xlink:href`): a runtime change wins; otherwise `href`
    is preferred over `xlink:href` (or the reverse when SVG 2 preference is off).
-/

namespace SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintReferences

/-! ## currentColor -/

inductive Paint | none | notSet | inherit | colour (c : Nat) | server (id : Nat)
  deriving DecidableEq

/-- `IsConcreteCurrentColor`. -/
def concrete : Paint → Bool | .colour _ => true | _ => false

theorem keywords_not_concrete : concrete .none = false ∧ concrete .inherit = false ∧ concrete .notSet = false := by decide

/-- `EnsureServer` for `currentColor`: nearest concrete ancestor colour, else black (0). -/
def currentColor (chain : List Paint) : Nat :=
  match chain.find? concrete with
  | some (.colour c) => c
  | _ => 0

theorem own_colour_wins (c : Nat) (rest : List Paint) : currentColor (.colour c :: rest) = c := by
  simp [currentColor, List.find?, concrete]
theorem inherited_colour (c : Nat) : currentColor [.notSet, .colour c] = c := by simp [currentColor, List.find?, concrete]
theorem default_black : currentColor [.notSet, .inherit] = 0 := by decide

/-- `GetOwnColor`: the attribute wins; otherwise a non-blank cascaded style value. -/
def ownColor (attr : Option Paint) (style : Option Paint) : Paint :=
  match attr with
  | some p => p
  | none => style.getD .notSet
theorem attribute_beats_style (a s : Paint) : ownColor (some a) (some s) = a := rfl
theorem no_colour_not_set : ownColor none none = .notSet := rfl

/-! ## Server resolution -/

/-- `TryGet`: concrete server, else fallback (`none` when absent). -/
def resolve (concreteServer : Option Nat) (fallback : Option Paint) : Paint :=
  match concreteServer with
  | some s => .server s
  | none => fallback.getD .none

theorem missing_server_uses_fallback (f : Paint) : resolve none (some f) = f := rfl
theorem missing_everything_none : resolve none none = .none := rfl

/-- Cache state: (loaded, concrete). `RebindDocument` clears it. -/
def rebind (_loaded : Bool) (_c : Option Nat) : Bool × Option Nat := (false, none)
theorem rebind_clears (l : Bool) (c : Option Nat) : rebind l c = (false, none) := rfl

/-- `ValidateAncestorDepth`: depth is checked before walking ancestors. -/
def depthOk (depth limit : Nat) : Bool := depth ≤ limit
theorem deep_tree_rejected : depthOk 300 256 = false := rfl

/-- `Equals` / `GetHashCode`: deferred servers compare by id. -/
def eqById (a b : Option String) : Bool := a == b
theorem same_id_equal (i : String) : eqById (some i) (some i) = true := by simp [eqById]
def hashId (h : String → Int) (i : Option String) : Int := match i with | none => 0 | some s => h s
theorem null_id_hash_zero (h : String → Int) : hashId h none = 0 := rfl

/-- `ToString`: id, then fallback separated by a space. -/
def render (id : String) (fallback : Option String) : String :=
  if id.isEmpty then "" else match fallback with | some f => id ++ " " ++ f | none => id
theorem fallback_appended : render "url(#g)" (some "red") = "url(#g) red" := rfl
theorem empty_id_empty_string (f : Option String) : render "" f = "" := by cases f <;> rfl

/-! ## href -/

inductive Source | changed | svg2 | xlink | customSvg2 | customXlink | attr
  deriving DecidableEq

/-- `TryGetEffectiveHrefString` source order. -/
def order (preferSvg2 : Bool) : List Source :=
  if preferSvg2 then [.changed, .svg2, .customSvg2, .xlink, .customXlink, .attr]
  else [.changed, .xlink, .customXlink, .svg2, .customSvg2, .attr]

def effective (preferSvg2 : Bool) (present : Source → Bool) : Option Source := (order preferSvg2).find? present

theorem svg2_href_preferred : effective true (fun s => s = .svg2 || s = .xlink) = some .svg2 := by decide
theorem xlink_preferred_when_asked : effective false (fun s => s = .svg2 || s = .xlink) = some .xlink := by decide
theorem runtime_change_wins (p : Bool) : effective p (fun _ => true) = some .changed := by cases p <;> decide

/-- `TryGetEffectiveHref`: blank hrefs do not resolve. -/
def effectiveHref (text : Option String) (parses : Bool) : Bool :=
  match text with | some t => !t.isEmpty && parses | none => false
theorem blank_href_none (p : Bool) : effectiveHref (some "") p = false := rfl

/-- `GetEffectiveDeferredPaintServer`: blank href → none; missing → fallback. -/
def deferred (text : Option String) (fallback : Option String) : Option String :=
  match text with | some t => if t.isEmpty then none else some t | none => fallback
theorem missing_href_keeps_fallback (f : Option String) : deferred none f = f := rfl

/-- `IsSvg2HrefPreferred`: on unless explicitly disabled. -/
def preferSvg2 (option : Option Bool) : Bool := option != some false
theorem svg2_preferred_by_default : preferSvg2 none = true := rfl

/-- `TryGetChangedCurrentHref`: a current value differing from the parsed one wins. -/
def changedHref (current parsed : Option String) : Option String :=
  match current with
  | none => none
  | some c => if parsed = some c then none else some c
theorem unchanged_href_ignored (c : String) : changedHref (some c) (some c) = none := by simp [changedHref]
theorem new_href_wins (c : String) : changedHref (some c) none = some c := rfl

/-- `TryGetCurrentHrefValue` / `HrefValuesEqual` / `TryConvertHrefValue`. -/
def current (attrs : List (String × String)) : Option String := attrs.lookup "href"
theorem current_from_attributes : current [("href", "#a")] = some "#a" := by decide
def convert (v : Option String) : String := v.getD ""
theorem null_converts_empty : convert none = "" := rfl
theorem equal_texts_equal (a : String) : (convert (some a) == convert (some a)) = true := by simp

/-- `TryGetCustomHref`. -/
def custom (attrs : List (String × String)) (k : String) : Option String := attrs.lookup k
theorem custom_xlink_found : custom [("xlink:href", "#p")] "xlink:href" = some "#p" := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgDeferredPaintServer"
  let f := "src/Svg.Custom/Painting/SvgDeferredPaintServer.cs"
  let h := "src/Svg.Custom/Svg2/SvgElementHrefExtensions.cs"
  [ ⟨``own_colour_wins, .impl, s, f, "L79-L125", ["painting.SpecifyingPaint"], "currentColor uses the element's own colour."⟩,
    ⟨``inherited_colour, .impl, s, f, "L79-L125", ["property.color"], "currentColor inherits the nearest colour."⟩,
    ⟨``default_black, .impl, s, f, "L79-L125", [], "currentColor defaults to black."⟩,
    ⟨``missing_server_uses_fallback, .impl, s, f, "L79-L125", ["painting.SpecifyingPaint"], "Missing servers use the fallback."⟩,
    ⟨``deep_tree_rejected, .memory, s, f, "L127-L136", [], "Over-deep trees are rejected."⟩,
    ⟨``rebind_clears, .impl, s, f, "L157-L169", [], "Rebinding clears the cache."⟩,
    ⟨``same_id_equal, .impl, s, f, "L171-L178", [], "Deferred servers compare by id."⟩,
    ⟨``null_id_hash_zero, .impl, s, f, "L180-L183", [], "Null ids hash to 0."⟩,
    ⟨``fallback_appended, .impl, s, f, "L185-L193", [], "Fallbacks follow the reference."⟩,
    ⟨``empty_id_empty_string, .impl, s, f, "L185-L193", [], "Empty ids serialise empty."⟩,
    ⟨``missing_everything_none, .impl, s, f, "L195-L203", [], "Without server or fallback the paint is none."⟩,
    ⟨``keywords_not_concrete, .impl, s, f, "L205-L216", [], "Paint keywords are not concrete colours."⟩,
    ⟨``attribute_beats_style, .impl, s, f, "L218-L233", [], "The color attribute wins."⟩,
    ⟨``no_colour_not_set, .impl, s, f, "L218-L233", [], "Without a colour the value is unset."⟩,
    ⟨``blank_href_none, .impl, s, h, "L16-L32", ["attribute.xlink:href"], "Blank hrefs do not resolve."⟩,
    ⟨``missing_href_keeps_fallback, .impl, s, h, "L108-L121", [], "Missing hrefs keep the fallback."⟩,
    ⟨``svg2_preferred_by_default, .impl, s, h, "L123-L126", [], "SVG 2 href is preferred by default."⟩,
    ⟨``unchanged_href_ignored, .impl, s, h, "L128-L148", [], "Unchanged hrefs are ignored."⟩,
    ⟨``new_href_wins, .impl, s, h, "L128-L148", [], "Runtime href changes win."⟩,
    ⟨``current_from_attributes, .impl, s, h, "L150-L160", [], "The current href comes from the attributes."⟩,
    ⟨``equal_texts_equal, .impl, s, h, "L162-L178", [], "Equal href texts are equal."⟩,
    ⟨``null_converts_empty, .impl, s, h, "L180-L200", [], "Null hrefs convert to empty."⟩,
    ⟨``custom_xlink_found, .impl, s, h, "L207-L216", [], "Custom xlink:href attributes are found."⟩,
    ⟨``svg2_href_preferred, .impl, s, h, "L16-L32", [], "href beats xlink:href."⟩,
    ⟨``xlink_preferred_when_asked, .impl, s, h, "L16-L32", [], "xlink:href wins when SVG 2 preference is off."⟩,
    ⟨``runtime_change_wins, .impl, s, h, "L16-L32", [], "Runtime changes win."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Painting.SvgPaintReferences
