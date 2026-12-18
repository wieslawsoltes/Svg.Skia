import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElementFactory.cs — element creation and attribute routing

  The document root must be `svg`; every attribute is routed by prefix and name: namespace
  declarations are recorded, `version` dropped, `style` parsed as inline CSS (SVG 1.1 §6.5), the
  raw `marker` presentation attribute ignored (only CSS `marker` shorthand applies, as in the
  W3C tests), presentation attributes added as styles (§6.4), and the rest bound as properties
  when their namespace is none, SVG, XLink or XML, else stored as custom attributes. Event
  attributes (`onclick`, …) are recognised case-insensitively (§18.4).
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryAttributeRouting

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

/-! ## CreateDocument (L49-L62), CreateElement (L70-L78) -/

def createDocument (hasReader : Bool) (localName : Str) : Except Str Unit :=
  if !hasReader then .error "ArgumentNullException".toList
  else if localName != "svg".toList then .error "InvalidOperationException".toList
  else .ok ()

theorem create_document_requires_svg : createDocument true "g".toList = .error "InvalidOperationException".toList := rfl

theorem create_document_svg : createDocument true "svg".toList = .ok () := rfl

def createElement (hasReader : Bool) : Except Str Unit := if hasReader then .ok () else .error "ArgumentNullException".toList

theorem create_element_null : createElement false = .error "ArgumentNullException".toList := rfl

/-! ## SetAttributes (L123-L223) -/

inductive Route where
  | namespaceDecl | skipped | inlineStyle | ignoredMarker | presentation | property | custom
  deriving DecidableEq

/-- `isStyleAttr` is `IsStyleAttribute`; `bindable` is `CanBindAttributeNamespace`. -/
def route (prefix' name : Str) (isNonSvg isStyleAttr bindable : Bool) : Route :=
  if prefix'.isEmpty && name == "xmlns".toList then .namespaceDecl
  else if prefix'.isEmpty && name == "version".toList then .skipped
  else if prefix' == "xmlns".toList then .namespaceDecl
  else if name == "style".toList && !isNonSvg then .inlineStyle
  else if prefix'.isEmpty && name == "marker".toList then .ignoredMarker
  else if prefix'.isEmpty && isStyleAttr then .presentation
  else if bindable then .property else .custom

theorem route_marker_ignored (b c d : Bool) : route [] "marker".toList b c d = .ignoredMarker := by
  cases b <;> cases c <;> cases d <;> decide

theorem route_examples (a b c : Bool) :
    route [] "xmlns".toList a b c = .namespaceDecl ∧ route "xmlns".toList "xlink".toList a b c = .namespaceDecl ∧
    route [] "style".toList false b c = .inlineStyle ∧ route [] "fill".toList false true c = .presentation ∧
    route [] "foo".toList false false false = .custom := by
  cases a <;> cases b <;> cases c <;> decide

/-! ## Owner document callbacks (L225-L235) -/

/-- The owner is the given document, else the element itself when it is a document. -/
def owner (document elementAsDocument : Option Nat) : Option Nat := document <|> elementAsDocument

theorem owner_falls_back (e : Option Nat) : owner none e = e := by cases e <;> rfl

theorem owner_prefers_document (d : Nat) (e : Option Nat) : owner (some d) e = some d := rfl

/-! ## Names and namespaces (L237-L261) -/

/-- `GetJavaScriptDomAttributeName`. -/
def domAttributeName (prefix' name : Str) : Str :=
  if lower prefix' == "xlink".toList && lower name == "href".toList then "href".toList
  else if prefix'.isEmpty then name else prefix' ++ [':'] ++ name

theorem dom_name_examples :
    domAttributeName "xlink".toList "href".toList = "href".toList ∧
    domAttributeName "xml".toList "space".toList = "xml:space".toList ∧ domAttributeName [] "x".toList = "x".toList := by
  decide

inductive Ns where
  | none | svg | xlink | xml | other
  deriving DecidableEq

def canBind : Ns → Bool
  | .other => false
  | _ => true

theorem can_bind_foreign : canBind .other = false ∧ canBind .xlink = true := ⟨rfl, rfl⟩

def svg2Geometry : List Str :=
  ["cx", "cy", "d", "height", "r", "rx", "ry", "width", "x", "x1", "x2", "y", "y1", "y2"].map String.toList

/-- `IsStyleAttribute`: a style name, not CSS-only, not an SVG 2 geometry property. -/
def isStyleAttribute (isStyleName isCssOnly : Bool) (name : Str) : Bool :=
  isStyleName && !isCssOnly && !svg2Geometry.contains name

theorem geometry_not_presentation : isStyleAttribute true false "width".toList = false := by decide

theorem fill_is_presentation : isStyleAttribute true false "fill".toList = true := by decide

/-! ## Event attributes (L661-L746) -/

def scriptNames : List Str :=
  ["onabort", "onactivate", "onbegin", "onchange", "onclick", "onend", "onerror", "onfocusin", "onfocusout", "onload",
   "onmousedown", "onmousemove", "onmouseout", "onmouseover", "onmouseup", "onmousescroll", "onrepeat", "onresize",
   "onscroll", "onunload", "onzoom"].map String.toList

/-- `IsKnownScriptAttributeName`: case-insensitive membership. -/
def isKnownScript (name : Str) : Bool := scriptNames.contains (lower name)

theorem known_script_examples :
    isKnownScript "onClick".toList = true ∧ isKnownScript "onfoo".toList = false ∧ isKnownScript "on".toList = false := by
  decide

/-- `CreateEventDescriptorAttributeNameSet`: event-typed properties with a name. -/
def eventNames (props : List (Bool × Str)) : List Str := (props.filter (fun p => p.1 && !p.2.isEmpty)).map (lower ·.2)

theorem event_names_example : eventNames [(true, "onclick".toList), (false, "x".toList), (true, [])] = ["onclick".toList] := by
  decide

/-- `IsEventDescriptorAttribute`: known script name and declared by the element type. -/
def isEventAttribute (props : List (Bool × Str)) (name : Str) : Bool :=
  isKnownScript name && (eventNames props).contains (lower name)

theorem event_attribute_requires_declaration : isEventAttribute [] "onclick".toList = false := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElementFactory"
  let f := "src/Svg.Custom/Compatibility/SvgElementFactory.cs"
  [ ⟨``create_document_requires_svg, .impl, s, f, "L49-L62", ["struct.SVGElement"], "The root must be svg."⟩,
    ⟨``create_document_svg, .impl, s, f, "L49-L62", ["struct.SVGElement"], "svg roots create documents."⟩,
    ⟨``create_element_null, .impl, s, f, "L70-L78", ["struct.SVGElement"], "A null reader throws."⟩,
    ⟨``route_marker_ignored, .impl, s, f, "L123-L218", ["painting.MarkerProperties"], "The raw marker attribute is ignored."⟩,
    ⟨``route_examples, .impl, s, f, "L123-L218", ["styling.UsingPresentationAttributes"], "Attributes are routed by kind."⟩,
    ⟨``owner_falls_back, .impl, s, f, "L220-L224", ["styling.StyleAttribute"], "The element can be its own owner."⟩,
    ⟨``owner_prefers_document, .impl, s, f, "L226-L230", ["styling.UsingPresentationAttributes"], "The owner document is used first."⟩,
    ⟨``dom_name_examples, .impl, s, f, "L232-L241", ["linking.xlinkRefAttrs"], "xlink:href is exposed as href."⟩,
    ⟨``can_bind_foreign, .impl, s, f, "L243-L249", ["extend.ForeignNamespaces"], "Foreign namespaces stay custom."⟩,
    ⟨``geometry_not_presentation, .impl, s, f, "L251-L256", ["styling.UsingPresentationAttributes"], "Geometry is not a presentation attribute."⟩,
    ⟨``fill_is_presentation, .impl, s, f, "L251-L256", ["styling.UsingPresentationAttributes"], "fill is a presentation attribute."⟩,
    ⟨``event_attribute_requires_declaration, .impl, s, f, "L557-L569", ["script.EventAttributes"], "Events must be declared by the type."⟩,
    ⟨``known_script_examples, .impl, s, f, "L571-L627", ["script.EventAttributes"], "Script attributes match case-insensitively."⟩,
    ⟨``event_names_example, .impl, s, f, "L629-L642", ["script.EventAttributes"], "Event names come from event properties."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementFactoryAttributeRouting
