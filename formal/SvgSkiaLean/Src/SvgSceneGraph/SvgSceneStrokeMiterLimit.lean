import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — `ResolveStrokeMiterLimit`

  SVG 1.1 §11.4: `stroke-miterlimit` must be a number ≥ 1; any other value is an error, so the
  declaration is ignored and the inherited value (or the initial value `4`) applies. The model
  walks the element's ancestor chain (element first); each entry is the element's own declared
  value, `none` when it declares none.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneStrokeMiterLimit

def initial : Rat := 4

/-- `IsValidStrokeMiterLimit` (finite floats; infinities are rejected in C#). -/
def valid (v : Rat) : Bool := decide (1 ≤ v)

/-- `ResolveStrokeMiterLimit`. -/
def resolve : List (Option Rat) → Rat
  | [] => initial
  | some v :: rest => if valid v then v else resolve rest
  | none :: rest => resolve rest

/-- The miter limit handed to the backend is always a legal value (≥ 1). -/
theorem resolved_is_valid : ∀ chain, 1 ≤ resolve chain := by
  intro chain
  induction chain with
  | nil => simp [resolve, initial]; decide
  | cons x rest ih =>
    cases x with
    | none => simpa [resolve] using ih
    | some v =>
      by_cases h : valid v = true
      · simp only [resolve, h, ite_true]; simpa [valid] using h
      · simp only [resolve, h]; simpa using ih

/-- An invalid declaration (< 1) is ignored: the value is the one inherited from the parent. -/
theorem invalid_declaration_ignored (v : Rat) (rest : List (Option Rat)) (h : v < 1) :
    resolve (some v :: rest) = resolve rest := by
  have : valid v = false := by simp [valid]; grind
  simp [resolve, this]

/-- A valid declaration wins over everything inherited. -/
theorem valid_declaration_wins (v : Rat) (rest : List (Option Rat)) (h : 1 ≤ v) :
    resolve (some v :: rest) = v := by
  have : valid v = true := by simp [valid, h]
  simp [resolve, this]

/-- With no valid declaration anywhere on the chain the initial value 4 applies. -/
theorem no_valid_declaration_is_initial :
    ∀ chain : List (Option Rat), (∀ v, some v ∈ chain → v < 1) → resolve chain = initial := by
  intro chain
  induction chain with
  | nil => intro _; rfl
  | cons x rest ih =>
    intro h
    cases x with
    | none => simp only [resolve]; exact ih (fun v hv => h v (List.mem_cons_of_mem _ hv))
    | some v =>
      rw [invalid_declaration_ignored v rest (h v (by simp))]
      exact ih (fun w hw => h w (List.mem_cons_of_mem _ hw))

/-- `stroke-miterlimit="0.5"` on a shape inside a group with `2` resolves to `2`;
    on its own it resolves to `4` (it used to be passed to Skia unchanged). -/
theorem miter_limit_vectors :
    resolve [some (1 / 2), none, some 2] = 2 ∧ resolve [some (1 / 2)] = 4 ∧
    resolve [some 1] = 1 := by
  decide +kernel

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  [ ⟨``resolved_is_valid, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L30-L52",
      ["painting.StrokeProperties#7", "property.stroke-miterlimit"],
      "ResolveStrokeMiterLimit always yields a miter limit >= 1."⟩,
    ⟨``invalid_declaration_ignored, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L30-L52",
      ["painting.StrokeProperties#8", "implnote.ErrorProcessing"],
      "A stroke-miterlimit below 1 is an error: the declaration is ignored and the inherited value applies."⟩,
    ⟨``valid_declaration_wins, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L30-L52", ["painting.StrokeProperties#7"],
      "A valid stroke-miterlimit declaration is used as is."⟩,
    ⟨``no_valid_declaration_is_initial, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L30-L52", ["painting.StrokeProperties"],
      "Without a valid declaration on the ancestor chain the initial value 4 applies."⟩,
    ⟨``miter_limit_vectors, .impl, s, "src/Svg.SceneGraph/SvgScenePaintingService.cs", "L30-L52", ["painting.StrokeProperties#8"],
      "Concrete stroke-miterlimit resolution vectors (0.5 under 2 gives 2; lone 0.5 gives 4)."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneStrokeMiterLimit
