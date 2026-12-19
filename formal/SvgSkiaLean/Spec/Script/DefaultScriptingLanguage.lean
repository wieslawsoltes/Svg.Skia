import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §18.1 Specifying the scripting language: `contentScriptType`

  The `contentScriptType` attribute of an `svg` element names the default scripting language
  (default `application/ecmascript`). It must be used for every script that does not specify
  its own language — `script` elements without `type` and all event attributes.
-/

namespace SvgSkiaLean.Spec.Script.DefaultScriptingLanguage

def ecmascript : String := "application/ecmascript"

def defaultLanguage (contentScriptType : Option String) : String := contentScriptType.getD ecmascript

/-- A piece of script: a `script` element (with optional `type`) or an event attribute. -/
inductive ScriptSource | element (type : Option String) | eventAttribute
  deriving DecidableEq, Repr

def languageOf (contentScriptType : Option String) : ScriptSource → String
  | .element (some t) => t
  | .element none | .eventAttribute => defaultLanguage contentScriptType

theorem default_language_used (cst : Option String) (srcs : List ScriptSource) :
    ∀ s ∈ srcs, s = .eventAttribute ∨ s = .element none → languageOf cst s = defaultLanguage cst := by
  intro s _ h
  rcases h with rfl | rfl <;> rfl

theorem own_language_kept (cst : Option String) (t : String) :
    languageOf cst (.element (some t)) = t ∧ defaultLanguage none = ecmascript ∧
    languageOf (some "text/x-lua") .eventAttribute = "text/x-lua" := ⟨rfl, rfl, rfl⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let a := "spec:script.html#DefaultScriptingLanguage"
  [ ⟨``default_language_used, .spec, "Spec/Script", a, "-",
      ["script.DefaultScriptingLanguage#1", "attribute.contentScriptType"],
      "Scripts without their own language use the contentScriptType language."⟩,
    ⟨``own_language_kept, .spec, "Spec/Script", a, "-", ["script.DefaultScriptingLanguage#1"],
      "An explicit type wins; the default language is application/ecmascript."⟩ ]

end SvgSkiaLean.Spec.Script.DefaultScriptingLanguage
