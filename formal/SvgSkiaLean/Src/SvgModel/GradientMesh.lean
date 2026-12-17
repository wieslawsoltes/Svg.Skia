import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Model/GradientMesh.cs, Services/GradientMeshService.cs — mesh gradient fallback.
-/

namespace SvgSkiaLean.Src.SvgModel.GradientMesh

/-- `GradientMeshService.ToShader`: fewer than 2 points → no shader; otherwise a 2-stop linear
    gradient between the first and the last mesh point (documented fallback). -/
def toShader {α : Type} (pts : List α) : Option (α × α) :=
  match pts with
  | [] | [_] => none
  | _ => pts.head?.bind fun a => pts.getLast?.map fun b => (a, b)

theorem fewer_than_two_points_no_shader {α : Type} (p : α) : toShader [] = (none : Option (α × α)) ∧ toShader [p] = none :=
  ⟨rfl, rfl⟩

theorem fallback_uses_endpoints {α : Type} (a b : α) (mid : List α) :
    toShader (a :: mid ++ [b]) = some (a, b) := by
  cases mid with
  | nil => simp [toShader]
  | cons m ms =>
      have hl : ∀ (l : List α), (l ++ [b]).getLast? = some b := by
        intro l; induction l with
        | nil => rfl
        | cons x xs ih => cases xs <;> simp_all [List.getLast?_cons_cons]
      have := hl (m :: ms)
      simp only [List.cons_append] at this
      simp [toShader, this]

/-- Only the endpoints influence the fallback: interior mesh points are ignored (mesh gradients are
    not rendered faithfully — SVG 2 meshgradient is approximated). -/
theorem interior_points_ignored {α : Type} (a b : α) (m1 m2 : List α) :
    toShader (a :: m1 ++ [b]) = toShader (a :: m2 ++ [b]) := by
  rw [fallback_uses_endpoints, fallback_uses_endpoints]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Model/GradientMesh"
  [
    ⟨``fewer_than_two_points_no_shader, .impl, s, "src/Svg.Model/Services/GradientMeshService.cs", "L11-L16", [],
      "Meshes with fewer than two points produce no shader."⟩,
    ⟨``fallback_uses_endpoints, .impl, s, "src/Svg.Model/Services/GradientMeshService.cs", "L17-L30", [],
      "Mesh fallback is a linear gradient between first and last point."⟩,
    ⟨``interior_points_ignored, .impl, s, "src/Svg.Model/GradientMesh.cs", "L1-L20", [],
      "LIMITATION: interior mesh points are ignored by the fallback."⟩ ]

end SvgSkiaLean.Src.SvgModel.GradientMesh
