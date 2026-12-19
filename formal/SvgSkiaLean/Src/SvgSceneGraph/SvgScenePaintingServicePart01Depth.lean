import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs — quantified laws

  Solid colour application, fallback paint servers, gradient `href` chains and gradient stops.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingServicePart01Depth

inductive Interp | auto | sRGB | linearRGB
  deriving DecidableEq

/-- How the paint ends up coloured: a plain colour, or a colour shader in sRGB/linear space. -/
inductive Applied (C : Type) | color (c : C) | shader (c : C) (linear : Bool)
  deriving DecidableEq

/-- `TryApplyColor`: `shaderOk` is whether `SKShader.CreateColor` returned a shader. -/
def tryApplyColor {C : Type} (toLinear : C → C) (interp : Interp) (c : C) (shaderOk : Bool) : Option (Applied C) :=
  if interp = .sRGB then some (.color c)
  else if !shaderOk then none
  else if interp = .linearRGB then some (.shader (toLinear c) true) else some (.shader c false)

theorem try_apply_color_cases {C : Type} (toLinear : C → C) (interp : Interp) (c : C) (ok : Bool) :
    (interp = .sRGB → tryApplyColor toLinear interp c ok = some (.color c)) ∧
    (interp = .linearRGB → ok = true → tryApplyColor toLinear interp c ok = some (.shader (toLinear c) true)) ∧
    (interp = .auto → ok = true → tryApplyColor toLinear interp c ok = some (.shader c false)) ∧
    (tryApplyColor toLinear interp c ok = none ↔ interp ≠ .sRGB ∧ ok = false) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · rintro rfl; rfl
  · rintro rfl rfl; rfl
  · rintro rfl rfl; rfl
  · cases interp <;> cases ok <;> simp [tryApplyColor]

inductive Fallback (C S : Type) | null | none | notSet | colour (c : C) | server (s : S)

inductive FallbackAction (C S : Type) | fail | applyColour (c : C) | applyServer (s : S) (depth : Nat)

/-- `TryApplyFallbackPaintServer`. -/
def fallbackAction {C S : Type} (depth : Nat) : Fallback C S → FallbackAction C S
  | .null | .none | .notSet => .fail
  | .colour c => .applyColour c
  | .server s => .applyServer s (depth + 1)

/-- Missing fallbacks fail, colours are applied directly, and a fallback paint server is applied
    exactly one context-paint level deeper. -/
theorem fallback_action_depth {C S : Type} (depth : Nat) (f : Fallback C S) :
    (∀ s d, fallbackAction depth f = .applyServer s d → f = .server s ∧ d = depth + 1) ∧
    ((f = .null ∨ f = .none ∨ f = .notSet) → fallbackAction depth f = .fail) := by
  constructor
  · intro s d h; cases f <;> simp [fallbackAction] at h ⊢; exact ⟨h.1, h.2.symm⟩
  · rintro (rfl | rfl | rfl) <;> rfl

/-- The `href` loop of `GetLinkedGradientServers` (fuel stands for the reference-depth limit). -/
def chainLoop {G : Type} [DecidableEq G] (next : G → Option G) (passes : G → Bool) :
    Nat → G → List G → List G
  | 0, _, acc => acc
  | fuel + 1, g, acc =>
    if g ∈ acc then acc
    else if !passes g then acc
    else match next g with
      | none => acc ++ [g]
      | some g' => chainLoop next passes fuel g' (acc ++ [g])

def linkedGradientServers {G : Type} [DecidableEq G] (next : G → Option G) (passes : G → Bool)
    (hasHref : Bool) (fuel : Nat) (root : G) : List G :=
  if !passes root then [] else if !hasHref then [root] else chainLoop next passes fuel root []

theorem chain_loop_inv {G : Type} [DecidableEq G] (next : G → Option G) (passes : G → Bool)
    (fuel : Nat) (g : G) (acc : List G) (hn : acc.Nodup) (hp : ∀ x ∈ acc, passes x = true) :
    (chainLoop next passes fuel g acc).Nodup ∧ ∀ x ∈ chainLoop next passes fuel g acc, passes x = true := by
  induction fuel generalizing g acc with
  | zero => exact ⟨hn, hp⟩
  | succ n ih =>
    simp only [chainLoop]
    split
    · exact ⟨hn, hp⟩
    · rename_i hg
      split
      · exact ⟨hn, hp⟩
      · rename_i hpg
        simp only [Bool.not_eq_true', Bool.not_eq_false] at hpg
        have hn' : (acc ++ [g]).Nodup := List.nodup_append.mpr ⟨hn, by simp, fun a ha b hb => by
          simp only [List.mem_singleton] at hb; subst hb; exact fun e => hg (e ▸ ha)⟩
        have hp' : ∀ x ∈ acc ++ [g], passes x = true := by
          intro x hx; rcases List.mem_append.mp hx with hx | hx
          · exact hp x hx
          · simp at hx; subst hx; exact hpg
        split
        · exact ⟨hn', hp'⟩
        · exact ih _ _ hn' hp'

/-- The gradient chain never repeats a server (reference cycles stop) and contains only servers
    that pass conditional processing; a root without `href` is its own chain. -/
theorem linked_gradient_servers_acyclic {G : Type} [DecidableEq G] (next : G → Option G)
    (passes : G → Bool) (hasHref : Bool) (fuel : Nat) (root : G) :
    (linkedGradientServers next passes hasHref fuel root).Nodup ∧
    (∀ x ∈ linkedGradientServers next passes hasHref fuel root, passes x = true) ∧
    (passes root = true → hasHref = false → linkedGradientServers next passes hasHref fuel root = [root]) := by
  unfold linkedGradientServers
  refine ⟨?_, ?_, ?_⟩
  · split
    · simp
    · split
      · simp
      · exact (chain_loop_inv next passes fuel root [] (by simp) (by simp)).1
  · split
    · simp
    · split
      · rename_i h1 _; simp only [Bool.not_eq_true', Bool.not_eq_false] at h1; simpa using h1
      · exact (chain_loop_inv next passes fuel root [] (by simp) (by simp)).2
  · intro hp hh; simp [hp, hh]

inductive Stops (C : Type) | empty | single (c : C) | multi (cs : List C)
  deriving DecidableEq

/-- `TryCreateGradientStops` (uncached path): each server's stops with their colours, `none`
    for an unusable stop colour; branches as in the C# (one-stop shortcut, then the fill). -/
def createStops {C : Type} : List (List (Option C)) → Stops C
  | [] => .empty
  | s :: rest =>
    match s with
    | [] => createStops rest
    | [x] => match x with
      | some c => .single c
      | none => createStops rest
    | _ =>
      match s.filterMap id with
      | [] => createStops rest
      | [c] => .single c
      | l => .multi l

/-- Specification: the first server with a usable stop decides; one usable stop is a solid
    colour, several form the gradient. -/
def stopsSpec {C : Type} : List (List (Option C)) → Stops C
  | [] => .empty
  | s :: rest =>
    match s.filterMap id with
    | [] => stopsSpec rest
    | [c] => .single c
    | l => .multi l

theorem stops_spec_multi {C : Type} (servers : List (List (Option C))) :
    ∀ l, stopsSpec servers = .multi l → 2 ≤ l.length := by
  induction servers with
  | nil => simp [stopsSpec]
  | cons s rest ih =>
    intro l h
    simp only [stopsSpec] at h
    generalize s.filterMap id = f at h
    rcases f with _ | ⟨a, _ | ⟨b, t⟩⟩
    · exact ih l h
    · simp at h
    · simp only [Stops.multi.injEq] at h; subst h; simp

/-- The one-stop shortcut agrees with the general fill, so stops are taken from the first linked
    server with a usable stop; a multi-stop result always has at least two stops. -/
theorem create_stops_spec {C : Type} (servers : List (List (Option C))) :
    createStops servers = stopsSpec servers ∧
    (∀ l, createStops servers = .multi l → 2 ≤ l.length) := by
  have h1 : createStops servers = stopsSpec servers := by
    induction servers with
    | nil => rfl
    | cons s rest ih =>
      match s with
      | [] => simp [createStops, stopsSpec, ih]
      | [none] => simp [createStops, stopsSpec, ih]
      | [some c] => simp [createStops, stopsSpec]
      | _ :: _ :: _ => simp only [createStops, stopsSpec, ih]
  refine ⟨h1, ?_⟩
  rw [h1]
  exact stops_spec_multi servers

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgScenePaintingService.Part01"
  let f := "src/Svg.SceneGraph/SvgScenePaintingService.Part01.cs"
  [ ⟨``try_apply_color_cases, .impl, s, f, "L56-L88", [], "sRGB colours are set directly; other spaces use a (linearised) colour shader."⟩,
    ⟨``fallback_action_depth, .impl, s, f, "L125-L161", [], "Fallback paint servers recurse exactly one level deeper; missing fallbacks fail."⟩,
    ⟨``linked_gradient_servers_acyclic, .impl, s, f, "L259-L292", [], "Gradient href chains never repeat a server and only include passing servers."⟩,
    ⟨``create_stops_spec, .impl, s, f, "L294-L387", [], "Gradient stops come from the first linked server with a usable stop."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgScenePaintingServicePart01Depth
