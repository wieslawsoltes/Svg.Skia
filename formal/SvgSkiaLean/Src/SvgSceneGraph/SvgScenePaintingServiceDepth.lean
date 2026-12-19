import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.cs — quantified laws

  Hit-test paint-server validity with depth-bounded deferred resolution.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingServiceDepth

/-- What a paint server is for hit testing: `none`, a deferred reference (resolved target and
    fallback), or a concrete server. -/
inductive Kind (S : Type) | noneServer | deferred (resolved fallback : Option S) | concrete

/-- `IsValidHitTestPaintServer(server, owner, depth)` (resolution depth limit 8). -/
def validHitTestServer {S : Type} (kind : S → Kind S) (depth : Nat) (s : Option S) : Bool :=
  if _h : depth ≥ 8 then false else
  match s with
  | none => false
  | some x =>
    match kind x with
    | .noneServer => false
    | .concrete => true
    | .deferred (some r) _ => validHitTestServer kind (depth + 1) (some r)
    | .deferred none fb => validHitTestServer kind (depth + 1) fb
termination_by 8 - depth

/-- Validity needs a resolution depth below 8; concrete servers are valid below it; and a
    deferred server that resolves to itself is never valid (the cycle is cut by the limit). -/
theorem valid_hit_test_server_bounded {S : Type} (kind : S → Kind S) (depth : Nat) (s : Option S) :
    (validHitTestServer kind depth s = true → depth < 8) ∧
    (∀ x, s = some x → kind x = .concrete → depth < 8 → validHitTestServer kind depth s = true) ∧
    (∀ x fb, s = some x → kind x = .deferred (some x) fb → validHitTestServer kind depth s = false) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    rw [validHitTestServer.eq_def] at h
    split at h
    · simp at h
    · omega
  · rintro x rfl hk hd
    rw [validHitTestServer.eq_def]
    simp [show ¬ depth ≥ 8 by omega, hk]
  · rintro x fb rfl hk
    induction h : 8 - depth generalizing depth with
    | zero =>
      rw [validHitTestServer.eq_def]; simp [show depth ≥ 8 by omega]
    | succ n ih =>
      rw [validHitTestServer.eq_def]
      simp only [show ¬ depth ≥ 8 by omega, dite_false, hk]
      exact ih (depth + 1) (by omega)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService"
  let f := "src/Svg.SceneGraph/SvgScenePaintingService.cs"
  [ ⟨``valid_hit_test_server_bounded, .impl, s, f, "L202-L222", [], "Hit-test paint servers are valid only below depth 8; self-referencing deferred servers never are."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingServiceDepth
