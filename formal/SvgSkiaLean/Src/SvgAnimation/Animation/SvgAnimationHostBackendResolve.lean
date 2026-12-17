import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationHostBackend.cs — backend resolution.

  `Resolve(requested, capabilities, hasAnimations)` picks the effective animation host backend.
  The model returns the effective backend; fallback reasons are not modelled.
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationHostBackendResolve

inductive Backend | default | manual | dispatcherTimer | renderLoop | nativeComposition
  deriving DecidableEq, Repr

structure Caps where
  hostReady : Bool
  dispatcherTimer : Bool
  renderLoop : Bool
  nativeComposition : Bool
  deriving DecidableEq, Repr

/-- `SupportsAutomaticTicks`. -/
def automaticTicks (c : Caps) : Bool := c.renderLoop || c.dispatcherTimer

/-- `ResolveNativeCompositionFallback`. -/
def nativeFallback (c : Caps) : Backend :=
  if c.renderLoop then .renderLoop else if c.dispatcherTimer then .dispatcherTimer else .manual

def resolve (req : Backend) (c : Caps) (hasAnimations : Bool) : Backend :=
  if req = .manual then .manual
  else if !hasAnimations then .manual
  else if !c.hostReady then .manual
  else match req with
    | .dispatcherTimer => if c.dispatcherTimer then .dispatcherTimer else .manual
    | .nativeComposition =>
        if c.nativeComposition && automaticTicks c then .nativeComposition else nativeFallback c
    | .renderLoop =>
        if c.renderLoop then .renderLoop else if c.dispatcherTimer then .dispatcherTimer else .manual
    | _ =>
        if c.nativeComposition && automaticTicks c then .nativeComposition
        else if c.renderLoop then .renderLoop
        else if c.dispatcherTimer then .dispatcherTimer else .manual

/-- What a capability set can actually drive. -/
def supported (c : Caps) : Backend → Bool
  | .manual => true
  | .dispatcherTimer => c.hostReady && c.dispatcherTimer
  | .renderLoop => c.hostReady && c.renderLoop
  | .nativeComposition => c.hostReady && c.nativeComposition && automaticTicks c
  | .default => false

/-- Soundness: the resolved backend is always one the host supports (never `Default`). -/
theorem resolve_supported (req : Backend) (c : Caps) (h : Bool) :
    supported c (resolve req c h) = true := by
  obtain ⟨r, d, l, n⟩ := c
  cases req <;> cases h <;> cases r <;> cases d <;> cases l <;> cases n <;> decide

theorem manual_request_stays_manual (c : Caps) (h : Bool) : resolve .manual c h = .manual := by
  simp [resolve]

theorem no_animations_is_manual (req : Backend) (c : Caps) : resolve req c false = .manual := by
  simp [resolve]

theorem host_not_ready_is_manual (req : Backend) (c : Caps) (h : Bool) (hr : c.hostReady = false) :
    resolve req c h = .manual := by
  simp [resolve, hr]

/-- A supported explicit request is honoured exactly. -/
theorem supported_request_honoured (req : Backend) (c : Caps) (hreq : req ≠ .default)
    (hs : supported c req = true) : resolve req c true = req := by
  obtain ⟨r, d, l, n⟩ := c
  revert hreq hs
  cases req <;> cases r <;> cases d <;> cases l <;> cases n <;> decide

/-- Native composition is never chosen without an automatic tick source. -/
theorem native_requires_ticks (req : Backend) (c : Caps) (h : Bool)
    (hn : resolve req c h = .nativeComposition) : automaticTicks c = true := by
  obtain ⟨r, d, l, n⟩ := c
  revert hn
  cases req <;> cases h <;> cases r <;> cases d <;> cases l <;> cases n <;> decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationHostBackend"
  let f := "src/Svg.Animation/Animation/SvgAnimationHostBackend.cs"
  [
    ⟨``resolve_supported, .impl, s, f, "L62-L200", ["animate.Introduction"],
      "The resolved animation backend is always supported by the host."⟩,
    ⟨``manual_request_stays_manual, .impl, s, f, "L67-L73", [],
      "A Manual request stays Manual."⟩,
    ⟨``no_animations_is_manual, .impl, s, f, "L75-L81", ["animate.AnimationElements"],
      "Documents without animation elements never start a timer."⟩,
    ⟨``host_not_ready_is_manual, .impl, s, f, "L83-L89", [],
      "Without an attached host playback is Manual."⟩,
    ⟨``supported_request_honoured, .impl, s, f, "L91-L170", [],
      "A supported explicit backend request is honoured."⟩,
    ⟨``native_requires_ticks, .impl, s, f, "L104-L115", [],
      "NativeComposition is chosen only with an automatic tick source."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationHostBackendResolve
