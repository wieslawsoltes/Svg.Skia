import SvgSkiaLean.Spec.Script.DefaultScriptingLanguage

/-!
  # SVG 1.1 §18.2 The `script` element

  * Before executing a `script` element its resolved media type is inspected; a script in a
    language the user agent does not support is not executed.
  * Without `type`, the `contentScriptType` of the `svg` element is used (default
    `application/ecmascript`); a `script` outside the outermost `svg` defaults to
    `application/ecmascript`.
  * `onactivate` should be preferred to `onclick`: activation covers pointer, keyboard and
    other modalities, a click only pointer devices.
-/

namespace SvgSkiaLean.Spec.Script.ScriptElement

open SvgSkiaLean.Spec.Script.DefaultScriptingLanguage (ecmascript)

/-- Resolved media type of a `script` element. -/
def resolvedType (type : Option String) (insideSvg : Bool) (contentScriptType : Option String) : String :=
  match type with
  | some t => t
  | none => if insideSvg then contentScriptType.getD ecmascript else ecmascript

inductive Step | inspect (mediaType : String) | execute
  deriving DecidableEq, Repr

/-- Processing of a `script` element: inspect the resolved type, then execute if supported. -/
def process (supported : String → Bool) (type : Option String) (insideSvg : Bool)
    (cst : Option String) : List Step :=
  let t := resolvedType type insideSvg cst
  .inspect t :: (if supported t then [.execute] else [])

def executes (supported : String → Bool) (type : Option String) (insideSvg : Bool)
    (cst : Option String) : Bool :=
  (process supported type insideSvg cst).contains .execute

theorem unsupported_not_executed (supported : String → Bool) (type cst : Option String) (inside : Bool) :
    (process supported type inside cst).head? = some (.inspect (resolvedType type inside cst)) ∧
    (executes supported type inside cst = true ↔ supported (resolvedType type inside cst) = true) := by
  refine ⟨rfl, ?_⟩
  unfold executes process
  cases h : supported (resolvedType type inside cst) <;> simp [h]

theorem type_defaults (cst : Option String) :
    resolvedType none true cst = cst.getD ecmascript ∧ resolvedType none true none = ecmascript ∧
    resolvedType none false cst = ecmascript ∧
    (∀ t inside, resolvedType (some t) inside cst = t) := ⟨rfl, rfl, rfl, fun _ _ => rfl⟩

theorem unsupported_example :
    executes (· == ecmascript) (some "text/x-lua") true none = false ∧
    executes (· == ecmascript) none false (some "text/x-lua") = true := by decide

inductive Activation | pointerClick | keyboardEnter | voiceCommand
  deriving DecidableEq, Repr

def onclickFires : Activation → Bool | .pointerClick => true | _ => false
def onactivateFires (_ : Activation) : Bool := true

theorem onactivate_reaches_more_users :
    (∀ a, onclickFires a = true → onactivateFires a = true) ∧
    onclickFires .keyboardEnter = false ∧ onactivateFires .keyboardEnter = true := by
  refine ⟨fun _ _ => rfl, rfl, rfl⟩

/-- For any audience (the activation modalities its users rely on), `onactivate` reaches every
  user `onclick` reaches, and strictly more as soon as one user does not click a pointer. -/
theorem onactivate_reaches_widest_range (users : List Activation) :
    (users.filter onclickFires).length ≤ (users.filter onactivateFires).length ∧
    ((∃ u ∈ users, u ≠ .pointerClick) →
      (users.filter onclickFires).length < (users.filter onactivateFires).length) := by
  have hall : users.filter onactivateFires = users := List.filter_eq_self.mpr (fun _ _ => rfl)
  rw [hall]
  refine ⟨List.length_filter_le _ _, fun ⟨u, hu, hne⟩ => ?_⟩
  apply List.length_filter_lt_length_iff_exists.mpr
  refine ⟨u, hu, ?_⟩
  cases u <;> simp_all [onclickFires]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Script"
  let a := "spec:script.html#ScriptElement"
  [ ⟨``unsupported_not_executed, .spec, s, a, "-",
      ["script.ScriptElement#2", "script.ScriptElement#3", "element.script"],
      "A script runs only if its resolved media type is a supported language."⟩,
    ⟨``type_defaults, .spec, s, a, "-", ["script.ScriptElement#4", "script.ScriptElement#5"],
      "Missing type: contentScriptType inside svg, application/ecmascript outside."⟩,
    ⟨``unsupported_example, .spec, s, a, "-", ["script.ScriptElement#3"],
      "A script in an unsupported language is not executed."⟩,
    ⟨``onactivate_reaches_widest_range, .spec, s, a, "-", ["script.ScriptElement#1", "attribute.onactivate"],
      "For every audience, onactivate reaches at least the onclick users, more if any don't click."⟩,
    ⟨``onactivate_reaches_more_users, .spec, s, a, "-", ["script.ScriptElement#1"],
      "onactivate fires for every activation modality, onclick only for pointer clicks."⟩ ]

end SvgSkiaLean.Spec.Script.ScriptElement
