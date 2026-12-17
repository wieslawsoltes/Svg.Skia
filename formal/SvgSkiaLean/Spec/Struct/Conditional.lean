import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §5.8 Conditional processing

  * `requiredFeatures` / `requiredExtensions`: absent ⇒ true; empty ⇒ false; otherwise true iff
    *all* listed items are supported;
  * `systemLanguage`: true iff some user language equals a listed tag, or equals a prefix of
    one followed by `-` (user `en` matches `en-US`, user `en-US` does not match `en`);
  * `switch` renders only its first direct child whose test attributes are all true;
  * outside `switch`, a false test removes the element (and children) from rendering; test
    attributes do not affect non-rendered resources (`mask`, `clipPath`, gradients, `pattern`,
    `defs`, `cursor`), and a false test prevents animations from ever triggering.
-/

namespace SvgSkiaLean.Spec.Struct.Conditional

/-- Evaluation of a list-valued test attribute (`none` = absent). -/
def allSupported (supported : String → Bool) : Option (List String) → Bool
  | none => true
  | some [] => false
  | some xs => xs.all supported

theorem all_supported_rules (sup : String → Bool) (x : String) (xs : List String) :
    allSupported sup none = true ∧ allSupported sup (some []) = false ∧
    allSupported sup (some (x :: xs)) = (sup x && xs.all sup) := by
  simp [allSupported]

/-- `requiredExtensions` value: IRI references separated by white space. -/
def wsTokens : List Char → List Char → List (List Char)
  | [], acc => if acc.isEmpty then [] else [acc.reverse]
  | c :: cs, acc =>
    if c == ' ' || c == '\t' || c == '\n' || c == '\r' then
      (if acc.isEmpty then wsTokens cs [] else acc.reverse :: wsTokens cs [])
    else wsTokens cs (c :: acc)

theorem required_extensions_list :
    wsTokens "http://a/x  http://b/y\thttp://c".toList [] =
      ["http://a/x".toList, "http://b/y".toList, "http://c".toList] ∧
    allSupported (fun x => x == "http://a/x") (some ["http://a/x", "http://b/y"]) = false := by
  decide

/-- BCP 47 prefix rule. -/
def langMatches (user tag : String) : Bool :=
  user == tag || (user.toList ++ ['-']).isPrefixOf tag.toList

def systemLanguage (userLangs : List String) : Option (List String) → Bool
  | none => true
  | some tags => tags.any (fun t => userLangs.any (fun u => langMatches u t))

theorem system_language_examples :
    systemLanguage ["en"] (some ["en-US"]) = true ∧
    systemLanguage ["en-US"] (some ["en"]) = false ∧
    systemLanguage ["fr", "de"] (some ["en", "de-CH"]) = true ∧
    systemLanguage ["en"] (some ["eng"]) = false ∧
    systemLanguage ["en"] none = true := by decide

/-- Test attributes of an element. -/
structure Tests where
  features : Option (List String) := none
  extensions : Option (List String) := none
  languages : Option (List String) := none

def evalTests (feat ext : String → Bool) (userLangs : List String) (t : Tests) : Bool :=
  allSupported feat t.features && allSupported ext t.extensions && systemLanguage userLangs t.languages

/-- `switch`: index of the first child whose tests pass. -/
def switchChoice (feat ext : String → Bool) (userLangs : List String) (children : List Tests) :
    Option Nat :=
  children.findIdx? (evalTests feat ext userLangs)

theorem switch_first_true (feat ext : String → Bool) (ul : List String) (t : Tests) (ts : List Tests)
    (h : evalTests feat ext ul t = true) : switchChoice feat ext ul (t :: ts) = some 0 := by
  simp [switchChoice, List.findIdx?_cons, h]

theorem switch_skips_false (feat ext : String → Bool) (ul : List String) (t : Tests) (ts : List Tests)
    (h : evalTests feat ext ul t = false) :
    switchChoice feat ext ul (t :: ts) = (switchChoice feat ext ul ts).map (· + 1) := by
  simp [switchChoice, List.findIdx?_cons, h]

/-- An element without test attributes is always chosen when reached; an empty `switch`
    renders nothing. -/
theorem switch_default_child (feat ext : String → Bool) (ul : List String) (ts : List Tests) :
    switchChoice feat ext ul ({} :: ts) = some 0 ∧ switchChoice feat ext ul [] = none := by
  simp [switchChoice, List.findIdx?_cons, evalTests, allSupported, systemLanguage]

/-- Applicability: whether test attributes influence an element. -/
def testsApply (element : String) : Bool :=
  !["mask", "clipPath", "linearGradient", "radialGradient", "pattern", "defs", "cursor"].contains element

/-- Effect on an element: rendered / animation triggerable. -/
def conditionallyActive (element : String) (testsTrue : Bool) : Bool :=
  !testsApply element || testsTrue

theorem applicability_rules :
    conditionallyActive "mask" false = true ∧ conditionallyActive "rect" false = false ∧
    conditionallyActive "animate" false = false ∧ conditionallyActive "defs" false = true := by
  decide

/-- `SVGTests.hasExtension`. -/
def hasExtension (ext : String → Bool) (uri : String) : Bool := ext uri

theorem has_extension_consistent (ext : String → Bool) (uri : String) :
    allSupported ext (some [uri]) = hasExtension ext uri := by
  simp [allSupported, hasExtension]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Struct"
  [ ⟨``required_extensions_list, .spec, s,
      "spec:struct.html#ConditionalProcessingRequiredExtensionsAttribute", "-",
      ["struct.ConditionalProcessingRequiredExtensionsAttribute#2", "attribute.requiredExtensions"],
      "requiredExtensions is a white-space separated IRI list; all must be supported."⟩,
    ⟨``all_supported_rules, .spec, s, "spec:struct.html#ConditionalProcessingRequiredFeaturesAttribute",
      "-", ["struct.ConditionalProcessingRequiredExtensionsAttribute#1", "struct.ConditionalProcessingRequiredFeaturesAttribute",
        "struct.ConditionalProcessingRequiredExtensionsAttribute", "attribute.requiredFeatures",
        "attribute.requiredExtensions", "struct.ConditionalProcessingOverview",
        "struct.ConditionalProcessing"],
      "requiredFeatures/Extensions: absent true, empty false, else all supported."⟩,
    ⟨``system_language_examples, .spec, s,
      "spec:struct.html#ConditionalProcessingSystemLanguageAttribute", "-",
      ["struct.ConditionalProcessingSystemLanguageAttribute", "attribute.systemLanguage"],
      "systemLanguage matches exact tags or user prefixes followed by '-'."⟩,
    ⟨``switch_first_true, .spec, s, "spec:struct.html#SwitchElement", "-",
      ["struct.SwitchElement", "element.switch", "struct.InterfaceSVGSwitchElement"],
      "switch renders the first child whose tests evaluate to true."⟩,
    ⟨``switch_skips_false, .spec, s, "spec:struct.html#SwitchElement", "-",
      ["struct.SwitchElement", "element.switch"],
      "switch bypasses children whose tests evaluate to false."⟩,
    ⟨``switch_default_child, .spec, s, "spec:struct.html#SwitchElement", "-",
      ["struct.SwitchElement", "element.switch"],
      "A child without tests acts as the switch's default; an empty switch renders nothing."⟩,
    ⟨``applicability_rules, .spec, s, "spec:struct.html#ApplicabilityOfTestAttributes", "-",
      ["struct.ApplicabilityOfTestAttributes"],
      "Test attributes do not affect resources; false tests disable rendering and animations."⟩,
    ⟨``has_extension_consistent, .spec, s, "spec:types.html#InterfaceSVGTests", "-",
      ["types.InterfaceSVGTests"],
      "SVGTests.hasExtension agrees with a one-item requiredExtensions."⟩ ]

end SvgSkiaLean.Spec.Struct.Conditional
