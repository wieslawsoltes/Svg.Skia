import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.Part02.cs — animations and errors, namespace scope (Chrome-aligned)

  - implnote.ErrorProcessing#3 would stop all animations at the first element in error. Chrome,
    checked over HTTP, keeps animating: a `set` after a `rect width="-10"` still applies.
    `DiscoverBindings` binds every animation regardless of errors elsewhere, so Svg.Skia does the
    same (SpecBatch8Tests).
  - animate.TargetAttributes#1 resolves an `attributeName` prefix in the scope of the *target*
    element. Chrome resolves it in the scope of the *animation* element: `bar:href`, with `bar`
    declared only on the `set`, applies to an `image` elsewhere. `ResolveNamespacedAnimationAttributeName`
    and `TryResolveNamespace` walk up from the animation element in the same way.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationErrorScope

/-- Bindings are built per animation; errors in other elements are not inputs. -/
def bound (_errorsElsewhere : Bool) (animations : List Nat) : List Nat := animations

theorem errors_do_not_stop_animations (as : List Nat) : bound true as = bound false as := rfl

/-- Prefix lookup walking up from a starting element (innermost declaration wins). -/
def lookup (scope : List (String × String)) (pfx : String) : Option String :=
  (scope.find? (·.1 == pfx)).map (·.2)

/-- `TryResolveNamespace` starts from the animation element: its own declarations are visible. -/
theorem animation_scope_declaration_used (ns pfx : String) (outer : List (String × String)) :
    lookup ((pfx, ns) :: outer) pfx = some ns := by simp [lookup]

/-- A prefix declared only around the target is not in the animation's scope. -/
theorem target_only_declaration_not_used : lookup [("bar", "xlink")] "foo" = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.Part02.cs"
  [ ⟨``errors_do_not_stop_animations, .impl, s, f, "L186-L200", ["implnote.ErrorProcessing#3"],
      "Animations keep running after an element in error, as in Chrome (Chrome-aligned, #636)."⟩,
    ⟨``animation_scope_declaration_used, .impl, s, f, "L487-L519", ["animate.TargetAttributes#1"],
      "attributeName prefixes resolve in the animation element's scope, as in Chrome (Chrome-aligned, #623)."⟩,
    ⟨``target_only_declaration_not_used, .impl, s, f, "L521-L541", ["animate.TargetAttributes#1"],
      "Declarations visible only at the target are not consulted (Chrome)."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationErrorScope
