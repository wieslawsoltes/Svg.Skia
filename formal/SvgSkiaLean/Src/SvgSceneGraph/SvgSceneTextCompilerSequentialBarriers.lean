import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs — sequential barriers and initial offsets

  `ContainsUnsupportedFlattenedTextLengthContent`, `ApplyInitialSequentialOffsets`,
  `ApplyInitialChildContainerOffsets` (with `ApplyBaselineShiftToResetInitialAxes`),
  `HasSequentialTextRunBarriers`, `HasPreparedSequentialTextContainerBarriers`,
  `ContainsPreparedSequentialTextSubtreeBarrier`, `CanRenderTextSubtree`,
  `HasEffectiveSpacingAdjustmentsByScalar`, `HasEffectiveSpacingAdjustments` and
  `HasOwnTextLengthAdjustment`.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialBarriers

/-- Content seen by `ContainsUnsupportedFlattenedTextLengthContent`; a text child carries its own
    flags (rotate, non-baseline shift, vertical, unsupported descendants). -/
inductive Node where
  | textPath
  | tref
  | text (rotate shift vertical nested : Bool)
  | other

def unsupported : List Node → Bool
  | [] => false
  | .textPath :: _ => true
  | .tref :: _ => true
  | .text r s v n :: ns => r || s || v || n || unsupported ns
  | .other :: ns => unsupported ns

theorem unsupported_text_path (ns : List Node) (h : ∃ pre post, ns = pre ++ Node.textPath :: post) :
    unsupported ns = true := by
  obtain ⟨pre, post, rfl⟩ := h
  induction pre with
  | nil => rfl
  | cons n pre ih => cases n <;> simp [unsupported, ih]

theorem unsupported_plain : unsupported [.other, .text false false false false] = false := rfl

/-- `ApplyInitialSequentialOffsets`: only the root text applies its first `dx` / `dy`. -/
def initialOffset (nested : Bool) (d : List Rat) (cur : Rat) : Rat :=
  if nested then cur else cur + d.headD 0

theorem initial_offset_nested (d : List Rat) (c : Rat) : initialOffset true d c = c := rfl

theorem initial_offset_root (v : Rat) (rest : List Rat) (c : Rat) : initialOffset false (v :: rest) c = c + v := rfl

/-- `ApplyInitialChildContainerOffsets`: an absolute `x` resets the pen, `dx` is added, and the
    baseline shift is applied only to the reset axis. -/
def childOffset (x : Option Rat) (dx : Option Rat) (shift cur : Rat) : Rat :=
  let base := x.getD cur
  let moved := base + dx.getD 0
  if x.isSome then moved + shift else moved

theorem child_offset_reset (x d s c : Rat) : childOffset (some x) (some d) s c = x + d + s := rfl

theorem child_offset_relative (d s c : Rat) : childOffset none (some d) s c = c + d := rfl

/-- `HasSequentialTextRunBarriers`. -/
def runBarrier (rotate shift nested : Bool) (counts : List Nat) : Bool :=
  rotate || shift || (counts.any (· > 0) && (nested || counts.any (· > 1)))

theorem run_barrier_nested (c : List Nat) (h : c.any (· > 0) = true) : runBarrier false false true c = true := by
  simp [runBarrier, h]

theorem run_barrier_root_single : runBarrier false false false [1, 1, 0, 0] = false := rfl

/-- `HasPreparedSequentialTextContainerBarriers`. -/
def containerBarrier (run subtree : Bool) : Bool := run || subtree

theorem container_barrier_run (s : Bool) : containerBarrier true s = true := rfl

/-- `ContainsPreparedSequentialTextSubtreeBarrier`: vertical text or an own `textLength`, or a
    renderable child with a barrier. -/
def subtreeBarrier (vertical ownLength : Bool) (children : List (Bool × Bool)) : Bool :=
  vertical || ownLength || children.any fun (renderable, barrier) => renderable && barrier

theorem subtree_hidden_child : subtreeBarrier false false [(false, true)] = false := rfl

theorem subtree_own_length (v : Bool) (c : List (Bool × Bool)) : subtreeBarrier v true c = true := by
  simp [subtreeBarrier]

/-- `CanRenderTextSubtree`. -/
def canRender (features visual canDraw : Bool) : Bool := features && (!visual || canDraw)

theorem can_render_needs_features (v c : Bool) : canRender false v c = false := rfl

/-- `HasEffectiveSpacingAdjustmentsByScalar` over (whitespace, cursive) scalars. -/
def byScalar (letter word : Bool) (cs : List (Bool × Bool)) : Bool :=
  if cs.length < 2 then false else
    let lc := cs.dropLast.any fun c => !c.2
    let wc := cs.dropLast.any (·.1)
    let hc := cs.any fun c => !c.1 && c.2
    let hs := cs.any fun c => !c.1 && !c.2
    (letter && !(hc && !hs) && lc) || (word && wc)

theorem by_scalar_single (l w : Bool) (c : Bool × Bool) : byScalar l w [c] = false := rfl

theorem by_scalar_no_spacing (cs : List (Bool × Bool)) : byScalar false false cs = false := by
  unfold byScalar; split <;> simp

theorem by_scalar_cursive : byScalar true false [(false, true), (false, true)] = false := rfl

theorem by_scalar_word : byScalar false true [(true, false), (false, false)] = true := rfl

/-- `HasEffectiveSpacingAdjustments` over (supports letter spacing, whitespace) code points. -/
def effective (letter word : Bool) (cps : List (Bool × Bool)) : Bool :=
  if cps.length < 2 then false else cps.dropLast.any fun (supports, ws) => (letter && supports) || (word && ws)

theorem effective_short (l w : Bool) (c : Bool × Bool) : effective l w [c] = false := rfl

theorem effective_letter (a b : Bool × Bool) (rest : List (Bool × Bool)) (h : a.1 = true) :
    effective true false (a :: b :: rest) = true := by
  simp [effective, h]

/-- `HasOwnTextLengthAdjustment`: present and not blank. -/
def ownLength (raw : Option (List Char)) : Bool :=
  match raw with
  | some s => !s.all Char.isWhitespace
  | none => false

theorem own_length_blank : ownLength none = false ∧ ownLength (some "  ".toList) = false := by decide

theorem own_length_value : ownLength (some "10".toList) = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneTextCompiler"
  let f := "src/Svg.SceneGraph/SvgSceneTextCompiler.Part36.cs"
  let tl := ["attribute.textLength"]
  let sp := ["property.letter-spacing", "property.word-spacing"]
  [ ⟨``unsupported_text_path, .impl, s, f, "L67-L91", tl, "Text paths are unsupported in flattened textLength layout."⟩,
    ⟨``unsupported_plain, .impl, s, f, "L67-L91", tl, "Plain spans are supported in flattened textLength layout."⟩,
    ⟨``initial_offset_nested, .impl, s, f, "L93-L109", ["attribute.dx"], "Nested text does not reapply its initial offset."⟩,
    ⟨``initial_offset_root, .impl, s, f, "L93-L109", ["attribute.dx"], "Root text applies its first dx."⟩,
    ⟨``child_offset_reset, .impl, s, f, "L111-L138", ["attribute.x", "property.baseline-shift"], "Absolute x resets the pen and receives the baseline shift."⟩,
    ⟨``child_offset_relative, .impl, s, f, "L111-L138", ["attribute.dx"], "Without x the child offset is relative."⟩,
    ⟨``run_barrier_nested, .impl, s, f, "L166-L188", ["attribute.x"], "Positioned nested spans are sequential barriers."⟩,
    ⟨``run_barrier_root_single, .impl, s, f, "L166-L188", ["attribute.x"], "Single root positions are not barriers."⟩,
    ⟨``container_barrier_run, .impl, s, f, "L190-L194", [], "Run barriers are container barriers."⟩,
    ⟨``subtree_hidden_child, .impl, s, f, "L196-L216", [], "Hidden children do not create barriers."⟩,
    ⟨``subtree_own_length, .impl, s, f, "L196-L216", tl, "Own textLength is a subtree barrier."⟩,
    ⟨``can_render_needs_features, .impl, s, f, "L229-L234", ["attribute.requiredFeatures"], "Unsupported features prevent rendering."⟩,
    ⟨``by_scalar_single, .impl, s, f, "L305-L363", sp, "Single scalars have no effective spacing."⟩,
    ⟨``by_scalar_no_spacing, .impl, s, f, "L305-L363", sp, "Without spacing there is nothing to adjust."⟩,
    ⟨``by_scalar_cursive, .impl, s, f, "L305-L363", sp, "Cursive-only text suppresses letter spacing."⟩,
    ⟨``by_scalar_word, .impl, s, f, "L305-L363", sp, "A space before a letter enables word spacing."⟩,
    ⟨``effective_short, .impl, s, f, "L365-L393", sp, "Single code points have no effective spacing."⟩,
    ⟨``effective_letter, .impl, s, f, "L365-L393", sp, "A supporting first code point enables letter spacing."⟩,
    ⟨``own_length_blank, .impl, s, f, "L479-L483", tl, "Blank textLength is not an adjustment."⟩,
    ⟨``own_length_value, .impl, s, f, "L479-L483", tl, "A textLength value is an adjustment."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneTextCompilerSequentialBarriers
