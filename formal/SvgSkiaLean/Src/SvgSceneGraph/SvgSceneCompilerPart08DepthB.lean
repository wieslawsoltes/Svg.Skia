import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs — quantified laws (retained state)

  Retained resource keys, retained visual state, finiteness and node depth.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart08DepthB

/-- Element classes for resource keys; `clipOk` is `IsClipPathApplicableElement`. -/
inductive El | mask (clipOk : Bool) | visual (clipOk : Bool) | other (clipOk : Bool)

def El.clipOk : El → Bool
  | .mask c | .visual c | .other c => c

/-- Resolved keys `(clip, mask, filter)` before gating. -/
structure Keys (K : Type) where
  clip : Option K
  mask : Option K
  filter : Option K

/-- `AssignRetainedResourceKeys(node, element, getElementAddressKey)`. -/
def assignKeys {K : Type} (k : Keys K) : Option El → Keys K
  | none => ⟨none, none, none⟩
  | some e =>
    let clip := if e.clipOk then k.clip else none
    match e with
    | .mask _ => ⟨clip, k.mask, none⟩
    | .visual _ => ⟨clip, k.mask, k.filter⟩
    | .other _ => ⟨clip, none, none⟩

/-- Filter keys exist only on visual elements, mask keys only on masks and visual elements,
    clip keys only on clip-applicable elements; no element means no keys. -/
theorem assign_keys_by_element {K : Type} (k : Keys K) (e : Option El) :
    ((assignKeys k e).filter ≠ none → ∃ c, e = some (.visual c)) ∧
    ((assignKeys k e).mask ≠ none → ∃ c, e = some (.visual c) ∨ e = some (.mask c)) ∧
    ((assignKeys k e).clip ≠ none → ∃ x, e = some x ∧ x.clipOk = true) := by
  rcases e with _ | (c | c | c) <;> (try cases c) <;> simp [assignKeys, El.clipOk]

/-- `AssignRetainedResourceKeys(node, element, compileContext)`: the same keys, each gated by
    whether the document may contain that kind of declaration. -/
def assignKeysGated {K : Type} (mayClip mayMask mayFilter : Bool) (k : Keys K) (e : Option El) : Keys K :=
  match e with
  | none => ⟨none, none, none⟩
  | some e =>
    let clip := if mayClip && e.clipOk then k.clip else none
    match e with
    | .mask _ => ⟨clip, if mayMask then k.mask else none, none⟩
    | .visual _ => ⟨clip, if mayMask then k.mask else none, if mayFilter then k.filter else none⟩
    | .other _ => ⟨clip, none, none⟩

/-- With every declaration kind possible the gated assignment equals the ungated one, and a
    kind the document cannot contain never gets a key. -/
theorem assign_keys_gated_agrees {K : Type} (mc mm mf : Bool) (k : Keys K) (e : Option El) :
    assignKeysGated true true true k e = assignKeys k e ∧
    (mc = false → (assignKeysGated mc mm mf k e).clip = none) ∧
    (mm = false → (assignKeysGated mc mm mf k e).mask = none) ∧
    (mf = false → (assignKeysGated mc mm mf k e).filter = none) := by
  rcases e with _ | (c | c | c) <;> (try cases c) <;> cases mc <;> cases mm <;> cases mf <;>
    simp [assignKeysGated, assignKeys, El.clipOk]

/-- Inputs of `AssignRetainedVisualState` for a present element. -/
structure VisualInfo (C B M : Type) where
  visual : Option (Nat × Bool × Bool)   -- pointer-events, visible, display:none
  isContainer : Bool
  cursor : Option C
  enableBackground : Option B
  blend : Option M
  isolation : Bool

structure VisualState (C B M : Type) where
  pointerEvents : Nat
  visible : Bool
  displayNone : Bool
  cursor : Option C
  background : Option B
  isolation : Bool
  blend : Option M

/-- `AssignRetainedVisualState` (`0` is `VisiblePainted`); the four flags are the
    "may contain … declarations" gates. -/
def visualState {C B M : Type} (mayBlend mayIso mayCursor mayBg : Bool) :
    Option (VisualInfo C B M) → VisualState C B M
  | none => ⟨0, true, false, none, none, false, none⟩
  | some i =>
    let (pe, vis, dn) := i.visual.getD (0, true, false)
    ⟨pe, vis, dn,
     if mayCursor then i.cursor else none,
     if mayBg && i.isContainer then i.enableBackground else none,
     mayIso && i.isContainer && i.isolation,
     if mayBlend then i.blend else none⟩

/-- No element gives the defaults; background layers and isolation groups need a container;
    closed gates leave their fields at the defaults. -/
theorem visual_state_gates {C B M : Type} (mb mi mc mbg : Bool) (e : Option (VisualInfo C B M)) :
    visualState mb mi mc mbg e = (if e.isNone then ⟨0, true, false, none, none, false, none⟩ else visualState mb mi mc mbg e) ∧
    ((visualState mb mi mc mbg e).isolation = true → mi = true ∧ ∃ i, e = some i ∧ i.isContainer = true) ∧
    ((visualState mb mi mc mbg e).background ≠ none → mbg = true ∧ ∃ i, e = some i ∧ i.isContainer = true) ∧
    (mc = false → (visualState mb mi mc mbg e).cursor = none) ∧
    (mb = false → (visualState mb mi mc mbg e).blend = none) := by
  rcases e with _ | ⟨vis, ic, cur, bg, bl, iso⟩
  · simp [visualState]
  · cases mb <;> cases mi <;> cases mc <;> cases mbg <;> cases ic <;> simp [visualState]

inductive F | nan | posInf | negInf | finite (v : Int)

/-- `IsFinite(float)`. -/
def isFinite : F → Bool
  | .nan | .posInf | .negInf => false
  | .finite _ => true

theorem is_finite_iff (x : F) : isFinite x = true ↔ ∃ v, x = .finite v := by
  cases x <;> simp [isFinite]

/-- Scene nodes by their parent chain. -/
inductive Node | root | child (parent : Node)

/-- `GetDepth`: count the ancestors by walking `Parent` links. -/
def depthLoop : Node → Nat → Nat
  | .root, d => d
  | .child p, d => depthLoop p (d + 1)

def getDepth : Node → Nat
  | .root => 0
  | .child p => depthLoop p 1

theorem depth_loop_add (n : Node) (d : Nat) : depthLoop n d = depthLoop n 0 + d := by
  induction n generalizing d with
  | root => simp [depthLoop]
  | child p ih => simp only [depthLoop]; rw [ih (d + 1), ih 1]; omega

/-- A root has depth 0 and each child is exactly one deeper than its parent. -/
theorem get_depth_child (p : Node) : getDepth .root = 0 ∧ getDepth (.child p) = getDepth p + 1 := by
  refine ⟨rfl, ?_⟩
  cases p with
  | root => rfl
  | child q => simp only [getDepth, depthLoop]; rw [depth_loop_add q 2, depth_loop_add q 1]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part08"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part08.cs"
  [ ⟨``assign_keys_by_element, .impl, s, f, "L145-L170", [], "Resource keys attach only to elements of the matching kind."⟩,
    ⟨``assign_keys_gated_agrees, .impl, s, f, "L172-L212", [], "Gated resource keys equal the ungated ones when all declarations may exist, else stay empty."⟩,
    ⟨``visual_state_gates, .impl, s, f, "L214-L271", [], "Retained visual state defaults without an element, gates fields and needs containers for layers."⟩,
    ⟨``is_finite_iff, .impl, s, f, "L531-L532", [], "Only finite floats are finite."⟩,
    ⟨``get_depth_child, .impl, s, f, "L592-L601", [], "A node's depth is one more than its parent's, roots having depth 0."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart08DepthB
