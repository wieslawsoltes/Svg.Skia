import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Animation/Animation/SvgAnimationController.cs — construction and queries

  `AnimationBinding` construction (begin defaults to `0`, end to none; static instances are
  precomputed only for static timing), the controller's lookups (`TryGetBaseAttributeValue` with
  namespace-tolerant attribute matching), animated target listing (distinct, non-root),
  `getStartTime` (SVG 1.1 §19.5 `ElementTimeControl`/`SVGAnimationElement.getStartTime`: the current
  interval's begin, else the next future begin), timeline callbacks (none when time runs backwards,
  ordered by time) and animated-document creation (unanimated documents are plain clones).
-/

namespace SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerQueries

/-- `AnimationBinding`: static instances only when the timing is static. -/
def staticInstances (dynamic : Bool) (precomputed : List Nat) : List Nat := if dynamic then [] else precomputed

theorem dynamic_timing_not_precomputed (p : List Nat) : staticInstances true p = [] := rfl

theorem static_timing_precomputed (p : List Nat) : staticInstances false p = p := rfl

/-- The binding key is `target|attribute`, so distinct attributes of one target never collide. -/
def bindingKey (target attr : String) : String := target ++ "|" ++ attr

theorem binding_key_attribute_injective (t a b : String) (h : bindingKey t a = bindingKey t b) : a = b := by
  simp [bindingKey] at h
  exact h

/-- `SvgAnimationController(...)`: the controller exposes animations iff some binding exists. -/
def hasAnimations (bindings : Nat) : Bool := bindings > 0

theorem no_bindings_no_animations : hasAnimations 0 = false := rfl

/-- `TryGetAnimatedTopLevelChildIndexes`: absent or empty index sets disable the optimisation. -/
def topLevel (indexes : Option (List Nat)) : Option (List Nat) :=
  match indexes with | some (i :: is) => some (i :: is) | _ => none

theorem empty_indexes_disabled : topLevel (some []) = none ∧ topLevel none = none := ⟨rfl, rfl⟩

/-- `HasDocumentRootAnimationTargets`: a blank target key is the root. -/
def rootTargeted (keys : List String) : Bool := keys.any (·.isEmpty)

theorem root_detected (rest : List String) : rootTargeted ("" :: rest) = true := rfl

/-- `GetAnimatedTargetAddressKeys`: distinct, non-blank target keys in first-seen order. -/
def targetKeys : List String → List String → List String
  | [], _ => []
  | k :: ks, seen => if k.isEmpty || seen.contains k then targetKeys ks seen else k :: targetKeys ks (k :: seen)

theorem target_keys_example : targetKeys ["a", "", "b", "a"] [] = ["a", "b"] := by decide

theorem target_keys_skip_root (ks seen : List String) : targetKeys ("" :: ks) seen = targetKeys ks seen := by
  simp [targetKeys]

/-- `TryGetBaseAttributeValue` / `TryGetBindingByAttributeName`: exact key, then the local name of a
    prefixed name, then `xlink:` + name for an unprefixed one. -/
def lookupOrder (attr : String) (localName : Option String) : List String :=
  attr :: (match localName with | some l => [l] | none => ["xlink:" ++ attr])

theorem href_finds_xlink_href : lookupOrder "href" none = ["href", "xlink:href"] := rfl

theorem prefixed_finds_local : lookupOrder "xlink:href" (some "href") = ["xlink:href", "href"] := rfl

def baseValue (blankArgs : Bool) (binding : Option (Option String)) : Option String :=
  if blankArgs then none else binding.map (·.getD "")

theorem blank_attribute_no_base (b : Option (Option String)) : baseValue true b = none := rfl

theorem bound_attribute_base (v : Option String) : baseValue false (some v) = some (v.getD "") := rfl

/-- `TryGetStartTime`: the active interval's begin, else the first future begin. -/
def startTime (active : Option Nat) (begins : List Nat) (now : Nat) : Option Nat :=
  match active with
  | some b => some b
  | none => begins.find? (· > now)

theorem start_time_active (b : Nat) (bs : List Nat) (n : Nat) : startTime (some b) bs n = some b := rfl

theorem start_time_future (bs : List Nat) (n t : Nat) (h : startTime none bs n = some t) : n < t := by
  simp [startTime] at h
  have := List.find?_some h
  simpa using this

theorem no_start_time_when_finished (n : Nat) (bs : List Nat) (h : ∀ b ∈ bs, b ≤ n) : startTime none bs n = none := by
  simp only [startTime, List.find?_eq_none]
  intro x hx; simpa using h x hx

/-- `GetTimelineCallbacks`: nothing when time runs backwards or nothing is tracked. -/
def timelineAllowed (tracked : Nat) (previous : Option Nat) (current : Nat) : Bool :=
  tracked > 0 && (match previous with | some p => decide (p ≤ current) | none => true)

theorem backwards_time_no_callbacks (t p c : Nat) (h : c < p) : timelineAllowed t (some p) c = false := by
  simp [timelineAllowed]; omega

theorem untracked_no_callbacks (p : Option Nat) (c : Nat) : timelineAllowed 0 p c = false := rfl

/-- `CreateAnimatedDocument`: negative times clamp; documents without bindings are plain clones. -/
inductive Doc | clone | animatedClone
  deriving DecidableEq, Repr

def animatedDocument (bindings : Nat) : Doc := if bindings = 0 then .clone else .animatedClone

theorem unanimated_plain_clone : animatedDocument 0 = .clone := rfl

def documentTime (t : Int) : Nat := t.toNat

theorem animated_document_time_clamped (t : Int) (h : t < 0) : documentTime t = 0 := by
  simp [documentTime]; omega

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Animation/SvgAnimationController"
  let f := "src/Svg.Animation/Animation/SvgAnimationController.cs"
  [ ⟨``dynamic_timing_not_precomputed, .perf, s, f, "L137-L158", [],
      "Dynamic timing is not precomputed."⟩,
    ⟨``static_timing_precomputed, .perf, s, f, "L137-L158", ["animate.TimingAttributes"],
      "Static timing is precomputed once per binding."⟩,
    ⟨``binding_key_attribute_injective, .impl, s, f, "L137-L158", [],
      "Binding keys of one target are distinct per attribute."⟩,
    ⟨``no_bindings_no_animations, .impl, s, f, "L301-L317", [],
      "A document without bindings has no animations."⟩,
    ⟨``empty_indexes_disabled, .perf, s, f, "L346-L356", [],
      "Without animated top-level children the partial update is disabled."⟩,
    ⟨``root_detected, .impl, s, f, "L358-L369", [],
      "Animations of the root element are detected."⟩,
    ⟨``target_keys_example, .impl, s, f, "L371-L393", [],
      "Animated target keys are distinct and exclude the root."⟩,
    ⟨``target_keys_skip_root, .impl, s, f, "L371-L393", [],
      "The root key is not listed as an animated target."⟩,
    ⟨``blank_attribute_no_base, .impl, s, f, "L414-L430", [],
      "A blank attribute name has no base value."⟩,
    ⟨``bound_attribute_base, .impl, s, f, "L414-L430", ["animate.AdditionAttributes"],
      "A bound attribute reports its base value."⟩,
    ⟨``href_finds_xlink_href, .impl, s, f, "L432-L450", ["animate.TargetAttributes#1"],
      "href lookups also find xlink:href bindings."⟩,
    ⟨``prefixed_finds_local, .impl, s, f, "L432-L450", ["animate.TargetAttributes#1"],
      "Prefixed lookups fall back to the local name."⟩,
    ⟨``start_time_active, .impl, s, f, "L452-L487", ["animate.InterfaceSVGAnimationElement"],
      "getStartTime returns the active interval's begin."⟩,
    ⟨``start_time_future, .impl, s, f, "L452-L487", ["animate.InterfaceSVGAnimationElement"],
      "Otherwise getStartTime returns a future begin."⟩,
    ⟨``no_start_time_when_finished, .impl, s, f, "L452-L487", ["animate.InterfaceSVGAnimationElement"],
      "A finished animation has no start time."⟩,
    ⟨``backwards_time_no_callbacks, .impl, s, f, "L489-L521", ["animate.InterfaceTimeEvent"],
      "Seeking backwards fires no timeline callbacks."⟩,
    ⟨``untracked_no_callbacks, .perf, s, f, "L489-L521", [],
      "Without tracked bindings no callbacks are collected."⟩,
    ⟨``animated_document_time_clamped, .impl, s, f, "L528-L538", [],
      "Animated documents for negative times use time 0."⟩,
    ⟨``unanimated_plain_clone, .impl, s, f, "L540-L556", [],
      "Documents without bindings are plain clones."⟩ ]

end SvgSkiaLean.Src.SvgAnimation.Animation.SvgAnimationControllerQueries
