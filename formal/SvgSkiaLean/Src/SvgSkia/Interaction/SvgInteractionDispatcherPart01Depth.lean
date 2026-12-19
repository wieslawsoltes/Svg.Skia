import SvgSkiaLean.Core.LawEntry

/-! # src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs — quantified laws (#612) -/

namespace SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherPart01Depth

/-- One bubbling step: the script prevented the default, and whether the route stops here
    (a shared handler handled it or the script cancelled bubbling). -/
structure Step where
  prevented : Bool
  stop : Bool

/-- `DispatchRoutedEventCore` route loop: returns `(handled, defaultPrevented)`. -/
def route : List Step → Bool → Bool → Bool × Bool
  | [], h, d => (h, d)
  | s :: rest, h, d =>
    if s.stop then (true, d || s.prevented) else route rest (h || s.prevented) (d || s.prevented)

/-- A prevented default always counts as handled. -/
theorem route_prevented_implies_handled (steps : List Step) (h d : Bool) (inv : d = true → h = true) :
    (route steps h d).2 = true → (route steps h d).1 = true := by
  induction steps generalizing h d with
  | nil => simpa [route] using inv
  | cons s rest ih =>
    simp only [route]
    split
    · simp
    · apply ih
      intro hd
      cases hp : s.prevented <;> simp_all

/-- Once a step stops the route, later elements are never consulted. -/
theorem route_stops (pre post : List Step) (s : Step) (hs : s.stop = true) (h d : Bool) :
    route (pre ++ s :: post) h d = route (pre ++ [s]) h d := by
  induction pre generalizing h d with
  | nil => simp [route, hs]
  | cons x rest ih =>
    simp only [List.cons_append, route]
    split
    · rfl
    · exact ih _ _

/-- `ResolveCursor` over the ancestor chain (values already trimmed and folded; blank = none). -/
def resolveCursor : List (Option String) → Option String
  | [] => none
  | none :: rest => resolveCursor rest
  | some c :: rest => if c = "inherit" then resolveCursor rest else some c

theorem resolve_cursor_spec (chain : List (Option String)) (c : String) :
    resolveCursor chain = some c → c ≠ "inherit" ∧ some c ∈ chain := by
  induction chain with
  | nil => simp [resolveCursor]
  | cons x rest ih =>
    cases x with
    | none => intro h; have := ih h; exact ⟨this.1, List.mem_cons_of_mem _ this.2⟩
    | some v =>
      simp only [resolveCursor]
      split
      · intro h; have := ih h; exact ⟨this.1, List.mem_cons_of_mem _ this.2⟩
      · intro h; simp only [Option.some.injEq] at h; subst h; simp_all

/-- `ResolveFocusableElement`: the nearest focusable ancestor-or-self. -/
theorem resolve_focusable_spec {α : Type} (focusable : α → Bool) (chain : List α) (e : α) :
    chain.find? focusable = some e → focusable e = true ∧ e ∈ chain := by
  intro h
  exact ⟨List.find?_some h, List.mem_of_find?_eq_some h⟩

/-- `TryGetBooleanAttribute` on the trimmed, lower-cased value. -/
def boolAttr (folded : Option String) : Option Bool :=
  match folded with
  | some "true" => some true
  | some "false" => some false
  | _ => none

theorem bool_attr_spec (v : Option String) (b : Bool) :
    boolAttr v = some b ↔ v = some (if b then "true" else "false") := by
  unfold boolAttr
  split <;> cases b <;> simp_all

/-- `TryGetTabIndex`. -/
theorem tab_index_spec (raw : Option String) (parse : String → Option Int) (i : Int) :
    raw.bind parse = some i ↔ ∃ r, raw = some r ∧ parse r = some i := by
  cases raw <;> simp

/-- `RefreshAnimationFrame`: refreshes only when dirty and a document is attached. -/
def refreshes (dirty hasSvg : Bool) : Bool := dirty && hasSvg

theorem refresh_spec (dirty hasSvg : Bool) : refreshes dirty hasSvg = true ↔ dirty = true ∧ hasSvg = true := by
  simp [refreshes]

/-- `EnsureEventBridge`: returns the registered root and whether the registry was rebuilt. -/
def ensureBridge {α : Type} [DecidableEq α] (raise : Bool) (root registered : Option α) : Option α × Bool :=
  if !raise then (registered, false)
  else if root = registered then (registered, false)
  else (root, true)

theorem ensure_bridge_idempotent {α : Type} [DecidableEq α] (raise : Bool) (root reg : Option α) :
    (ensureBridge raise root (ensureBridge raise root reg).1).2 = false := by
  cases raise
  · simp [ensureBridge]
  · by_cases h : root = reg <;> simp [ensureBridge, h]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SvgInteractionDispatcher.Part01"
  let f := "src/Svg.Skia/Interaction/SvgInteractionDispatcher.Part01.cs"
  [ ⟨``route_prevented_implies_handled, .impl, s, f, "L24-L88", [], "A script-prevented default always reports the event as handled."⟩,
    ⟨``route_stops, .impl, s, f, "L24-L88", [], "Handled or bubble-cancelled events never reach later ancestors."⟩,
    ⟨``refresh_spec, .impl, s, f, "L116-L122", [], "The animation frame refreshes only when dirty with an attached document."⟩,
    ⟨``ensure_bridge_idempotent, .impl, s, f, "L202-L222", [], "Ensuring the event bridge twice for the same root rebuilds at most once."⟩,
    ⟨``resolve_cursor_spec, .impl, s, f, "L242-L260", [], "The resolved cursor is an ancestor's explicit non-inherit value."⟩,
    ⟨``resolve_focusable_spec, .impl, s, f, "L262-L273", [], "The focus target is the nearest focusable ancestor-or-self."⟩,
    ⟨``bool_attr_spec, .impl, s, f, "L292-L315", [], "Boolean attributes accept exactly true/false (any case)."⟩,
    ⟨``tab_index_spec, .impl, s, f, "L317-L322", [], "A tab index exists exactly when the attribute parses as an integer."⟩ ]

end SvgSkiaLean.Src.SvgSkia.Interaction.SvgInteractionDispatcherPart01Depth
