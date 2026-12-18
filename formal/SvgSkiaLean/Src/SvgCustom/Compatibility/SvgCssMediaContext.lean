import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs — `@media` evaluation context.

  Without an owning document, media queries are evaluated against a static 480×360 screen
  (the standalone viewport used by the W3C suite); with a document, against its resolved
  viewport.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssMediaContext

structure MediaContext where
  width : Rat
  height : Rat
  deriving DecidableEq, Repr

def staticScreen : MediaContext := ⟨480, 360⟩

/-- `ShouldApplyMediaForCurrentContext(condition, document)`; `resolve` abstracts
    `ResolveMediaContext`, `eval` the condition evaluator. -/
def applies {Doc : Type} (eval : MediaContext → Bool) (resolve : Doc → MediaContext) (doc : Option Doc) : Bool :=
  eval (match doc with | none => staticScreen | some d => resolve d)

theorem no_document_uses_static_screen {Doc : Type} (eval : MediaContext → Bool) (resolve : Doc → MediaContext) :
    applies eval resolve none = eval staticScreen := rfl

/-- Without a document the result does not depend on any document resolver. -/
theorem no_document_resolver_independent {Doc : Type} (eval : MediaContext → Bool)
    (r1 r2 : Doc → MediaContext) : applies eval r1 none = applies eval r2 none := rfl

theorem document_context_used {Doc : Type} (eval : MediaContext → Bool) (resolve : Doc → MediaContext) (d : Doc) :
    applies eval resolve (some d) = eval (resolve d) := rfl

/-- The static screen is landscape 4:3. -/
theorem static_screen_aspect : staticScreen.width * 3 = staticScreen.height * 4 := by
  simp only [staticScreen]; decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Compatibility/SvgCssCompatibilityProcessor"
  [
    ⟨``no_document_uses_static_screen, .impl, s, "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs", "L130-L137", ["attribute.media"],
      "Media queries without a document use the static 480x360 screen."⟩,
    ⟨``no_document_resolver_independent, .impl, s, "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs", "L130-L137", ["attribute.media"],
      "Documentless media evaluation is deterministic."⟩,
    ⟨``document_context_used, .impl, s, "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs", "L130-L137", ["attribute.media"],
      "With a document, its resolved viewport is used."⟩,
    ⟨``static_screen_aspect, .impl, s, "src/Svg.Custom/Compatibility/SvgCssCompatibilityProcessor.cs", "L26-L27", [],
      "The static media screen is 4:3."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgCssMediaContext
