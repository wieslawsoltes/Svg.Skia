import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneFilterContext.cs — `GetInputFilter`, `GetLinkedFilter`

  SVG 1.1 §15.7.2 (`in`): with no `in`, the first primitive reads `SourceGraphic` and later ones
  read the previous result; a named result is looked up; the six keywords build their standard
  inputs (all sRGB); `BackgroundImage`/`BackgroundAlpha` are transparent black when background
  inputs are disabled or no background is available (§15.6); `FillPaint`/`StrokePaint` are the
  paint masked by `SourceAlpha`. Any other name is unresolved.

  `GetLinkedFilter` follows the filter's `xlink:href` chain and stops at a recursive reference.
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInputs

inductive CS
  | srgb
  | linear
  deriving DecidableEq, Repr

inductive Pic
  | source | background | fill | stroke
  deriving DecidableEq, Repr

/-- Symbolic input filters. -/
inductive F
  | stored (n : Nat)
  | picture (p : Pic)
  | alpha (f : F)
  | transparent
  | transparentAlpha
  | srcOver (mask paint : F)
  deriving DecidableEq, Repr

structure Res where
  key : String
  filter : F
  cs : CS
  deriving DecidableEq, Repr

structure Env where
  results : List (String × Res)
  last : Option Res
  /-- Whether the filter source returns a picture for that input. -/
  pic : Pic → Bool
  /-- `IsFilterBackgroundInputEnabled`. -/
  bgEnabled : Bool

def mk (k : String) (f : F) : Res := ⟨k, f, .srgb⟩

/-- Result plus the `_usesTargetSourcePicture` flag the call raises. -/
abbrev Out := Option Res × Bool

def lookupOr (e : Env) (k : String) (f : Unit → Out) : Out :=
  match e.results.lookup k with
  | some r => (some r, false)
  | none => f ()

def sourceGraphic (e : Env) : Out :=
  (if e.pic .source then some (mk "SourceGraphic" (.picture .source)) else none, true)

def sourceAlpha (e : Env) : Out :=
  match e.results.lookup "SourceGraphic" with
  | some g => (some (mk "SourceAlpha" (.alpha g.filter)), false)
  | none => (if e.pic .source then some (mk "SourceAlpha" (.alpha (.picture .source))) else none, true)

def backgroundImage (e : Env) : Out :=
  if !e.bgEnabled then (some (mk "BackgroundImage" .transparent), false)
  else (some (mk "BackgroundImage" (if e.pic .background then .picture .background else .transparent)), true)

def backgroundAlpha (e : Env) : Out :=
  if !e.bgEnabled then (some (mk "BackgroundAlpha" .transparentAlpha), false)
  else match e.results.lookup "BackgroundImage" with
    | some b => (some (mk "BackgroundAlpha" (.alpha b.filter)), false)
    | none => (some (mk "BackgroundAlpha"
        (if e.pic .background then .alpha (.picture .background) else .transparentAlpha)), true)

def paintInput (e : Env) (which : Pic) (k : String) : Out :=
  if e.pic which then
    let sa := (lookupOr e "SourceAlpha" fun _ => sourceAlpha e).1
    (some (mk k (match sa with
      | some a => .srcOver a.filter (.picture which)
      | none => .picture which)), true)
  else (none, true)

/-- `GetInputFilter` (`blankKey` = `string.IsNullOrWhiteSpace(inputKey)`). -/
def getInput (e : Env) (key : String) (blankKey isFirst : Bool) : Out :=
  if blankKey then
    if !isFirst then (e.last, false)
    else lookupOr e "SourceGraphic" fun _ => sourceGraphic e
  else lookupOr e key fun _ =>
    if key = "SourceGraphic" then sourceGraphic e
    else if key = "SourceAlpha" then sourceAlpha e
    else if key = "BackgroundImage" then backgroundImage e
    else if key = "BackgroundAlpha" then backgroundAlpha e
    else if key = "FillPaint" then paintInput e .fill "FillPaint"
    else if key = "StrokePaint" then paintInput e .stroke "StrokePaint"
    else (none, false)

def keywords : List String :=
  ["SourceGraphic", "SourceAlpha", "BackgroundImage", "BackgroundAlpha", "FillPaint", "StrokePaint"]

/-- No `in` on a later primitive: the previous result, without touching the source picture. -/
theorem implicit_input_chains (e : Env) (k : String) : getInput e k true false = (e.last, false) := by
  simp [getInput]

/-- No `in` on the first primitive: `SourceGraphic` (taken from the target's source picture). -/
theorem implicit_first_is_source_graphic (e : Env) (k : String) (h0 : e.results.lookup "SourceGraphic" = none)
    (h1 : e.pic .source = true) :
    getInput e k true true = (some (mk "SourceGraphic" (.picture .source)), true) := by
  simp [getInput, lookupOr, h0, sourceGraphic, h1]

/-- A stored result named by `in` is returned as is. -/
theorem named_result_resolves (e : Env) (k : String) (r : Res) (h : e.results.lookup k = some r) (f : Bool) :
    getInput e k false f = (some r, false) := by
  simp [getInput, lookupOr, h]

/-- A name that is neither stored nor a keyword is unresolved. -/
theorem unknown_reference_unresolved (e : Env) (k : String) (h : e.results.lookup k = none)
    (hk : k ∉ keywords) (f : Bool) : getInput e k false f = (none, false) := by
  simp only [keywords, List.mem_cons, List.not_mem_nil, or_false, not_or] at hk
  simp [getInput, lookupOr, h, hk]

/-- Freshly built keyword inputs are always tagged sRGB. -/
theorem keyword_inputs_srgb (e : Env) (k : String) (hk : k ∈ keywords) (h : e.results.lookup k = none)
    (r : Res) (f : Bool) (hr : (getInput e k false f).1 = some r) : r.cs = .srgb := by
  simp only [keywords, List.mem_cons, List.not_mem_nil, or_false] at hk
  simp only [getInput, lookupOr, h, Bool.false_eq_true, ite_false] at hr
  rcases hk with rfl | rfl | rfl | rfl | rfl | rfl <;>
    simp only [sourceGraphic, sourceAlpha, backgroundImage, backgroundAlpha, paintInput, lookupOr,
      ite_true, ite_false, String.reduceEq] at hr <;>
    repeat (first | split at hr | (simp only [Option.some.injEq] at hr; subst hr; rfl) | simp at hr)

/-- Disabled background inputs give transparent black without reading the target picture. -/
theorem background_disabled_transparent (e : Env) (h : e.bgEnabled = false)
    (h1 : e.results.lookup "BackgroundImage" = none) (h2 : e.results.lookup "BackgroundAlpha" = none) (f : Bool) :
    getInput e "BackgroundImage" false f = (some (mk "BackgroundImage" .transparent), false) ∧
    getInput e "BackgroundAlpha" false f = (some (mk "BackgroundAlpha" .transparentAlpha), false) := by
  simp [getInput, lookupOr, h1, h2, backgroundImage, backgroundAlpha, h]

/-- An enabled but unavailable background is transparent black as well. -/
theorem background_missing_transparent (e : Env) (h : e.bgEnabled = true) (hp : e.pic .background = false)
    (h1 : e.results.lookup "BackgroundImage" = none) (f : Bool) :
    getInput e "BackgroundImage" false f = (some (mk "BackgroundImage" .transparent), true) := by
  simp [getInput, lookupOr, h1, backgroundImage, h, hp]

/-- `SourceAlpha` reuses an already-resolved `SourceGraphic` (alpha channel only). -/
theorem source_alpha_from_source_graphic (e : Env) (g : Res) (h0 : e.results.lookup "SourceAlpha" = none)
    (h1 : e.results.lookup "SourceGraphic" = some g) (f : Bool) :
    getInput e "SourceAlpha" false f = (some (mk "SourceAlpha" (.alpha g.filter)), false) := by
  simp [getInput, lookupOr, h0, sourceAlpha, h1]

/-- `FillPaint` is the fill paint drawn over (masked by) `SourceAlpha`. -/
theorem fill_paint_masked (e : Env) (g : Res) (h0 : e.results.lookup "FillPaint" = none)
    (hsa : e.results.lookup "SourceAlpha" = none) (h1 : e.results.lookup "SourceGraphic" = some g)
    (hp : e.pic .fill = true) (f : Bool) :
    getInput e "FillPaint" false f =
      (some (mk "FillPaint" (.srcOver (.alpha g.filter) (.picture .fill))), true) := by
  simp [getInput, lookupOr, h0, paintInput, hp, hsa, sourceAlpha, h1, mk]

/-! ## `GetLinkedFilter` -/

/-- The `xlink:href` walk: `href` resolves a filter's reference (`none` when absent or unresolved);
    the walk stops when the next reference is already active (`HasRecursiveReference`). -/
def linked (href : Nat → Option Nat) : Nat → List Nat → Nat → List Nat
  | 0, _, cur => [cur]
  | fuel + 1, seen, cur =>
    match href cur with
    | none => [cur]
    | some nxt => if nxt ∈ seen then [cur] else cur :: linked href fuel (nxt :: seen) nxt

/-- `GetLinkedFilter`: `none` when the reference itself does not resolve. -/
def getLinked (resolve : Option Nat) (href : Nat → Option Nat) (fuel : Nat) : Option (List Nat) :=
  resolve.map fun f => linked href fuel [f] f

theorem linked_nodup (href : Nat → Option Nat) : ∀ fuel seen cur, cur ∈ seen →
    (linked href fuel seen cur).Nodup ∧ ∀ x ∈ linked href fuel seen cur, x = cur ∨ x ∉ seen := by
  intro fuel
  induction fuel with
  | zero => intro _ cur _; simp [linked]
  | succ n ih =>
    intro seen cur hc
    simp only [linked]
    split
    · simp
    · rename_i nxt _
      split
      · simp
      · rename_i hn
        obtain ⟨hnd, hmem⟩ := ih (nxt :: seen) nxt List.mem_cons_self
        refine ⟨List.nodup_cons.mpr ⟨fun hx => ?_, hnd⟩, fun x hx => ?_⟩
        · rcases hmem cur hx with rfl | h
          · exact hn hc
          · exact h (List.mem_cons_of_mem _ hc)
        · rcases List.mem_cons.mp hx with rfl | hx
          · exact Or.inl rfl
          · right
            rcases hmem x hx with rfl | h
            · exact hn
            · exact fun hs => h (List.mem_cons_of_mem _ hs)

/-- The chain starts with the referenced filter and never visits a filter twice (cycle-safe). -/
theorem linked_chain_wellformed (resolve : Option Nat) (href : Nat → Option Nat) (fuel : Nat) (l : List Nat)
    (h : getLinked resolve href fuel = some l) : l.head? = resolve ∧ l.Nodup := by
  simp only [getLinked, Option.map_eq_some_iff] at h
  obtain ⟨f, hf, rfl⟩ := h
  refine ⟨?_, (linked_nodup href fuel [f] f List.mem_cons_self).1⟩
  cases fuel with
  | zero => simp [linked, hf]
  | succ n => simp only [linked, hf]; split <;> (try split) <;> simp

/-- An unresolved reference yields no chain (the element is then not rendered). -/
theorem unresolved_no_chain (href : Nat → Option Nat) (fuel : Nat) : getLinked none href fuel = none := rfl

theorem self_reference_stops : linked (fun _ => some 7) 10 [7] 7 = [7] := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneFilterContext"
  [ ⟨``implicit_input_chains, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["filters.CommonAttributes", "attribute.in"],
      "A later primitive without in reads the previous result."⟩,
    ⟨``implicit_first_is_source_graphic, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["filters.CommonAttributes", "attribute.in"],
      "The first primitive without in reads SourceGraphic."⟩,
    ⟨``named_result_resolves, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["attribute.in", "attribute.result"],
      "An in naming a stored result returns that result."⟩,
    ⟨``unknown_reference_unresolved, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["attribute.in"],
      "An in naming neither a stored result nor a keyword is unresolved."⟩,
    ⟨``keyword_inputs_srgb, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["attribute.in", "property.color-interpolation-filters"],
      "Freshly built keyword inputs are tagged sRGB."⟩,
    ⟨``background_disabled_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["filters.AccessingBackgroundImage"],
      "Disabled background inputs are transparent black and do not read the target picture."⟩,
    ⟨``background_missing_transparent, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["filters.AccessingBackgroundImage"],
      "An unavailable background image is transparent black."⟩,
    ⟨``source_alpha_from_source_graphic, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["attribute.in"],
      "SourceAlpha is the alpha channel of an already-resolved SourceGraphic."⟩,
    ⟨``fill_paint_masked, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L44-L241", ["attribute.in"],
      "FillPaint is the fill paint composited over SourceAlpha."⟩,
    ⟨``linked_chain_wellformed, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L293-L318", ["filters.FilterElement", "attribute.xlink:href"],
      "The linked filter chain starts at the referenced filter and visits no filter twice."⟩,
    ⟨``unresolved_no_chain, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L293-L318", ["filters.FilterProperty"],
      "An unresolved filter reference yields no chain."⟩,
    ⟨``self_reference_stops, .impl, s, "src/Svg.SceneGraph/SvgSceneFilterContext.Part06.cs", "L293-L318", ["attribute.xlink:href"],
      "A self-referencing filter is listed once."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneFilterContextInputs
