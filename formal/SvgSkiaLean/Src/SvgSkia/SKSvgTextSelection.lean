import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Skia/SKSvg.Model.Part04.cs / Part05.cs — text selection

  The selection model behind `selectSubString` (SVG 1.1 §10.17 `SVGTextContentElement`) and the
  interactive anchor/focus API: one active range; a range selection covers both endpoint characters
  (`[min, max]`), its direction is decided by visual order (lines top to bottom, then left to right,
  or right to left for `direction: rtl`, falling back to logical order); collapsed selections
  (anchor = focus) keep a caret; metrics are cached per mutation version; stale selections whose
  element or range disappeared are dropped on refresh.
-/

namespace SvgSkiaLean.Src.SvgSkia.SKSvgTextSelection

/-! ## Range construction -/

/-- `TryCreateTextRangeSelection`: both endpoints must be existing characters. -/
def rangeSelection (anchor focus count : Int) : Option (Int × Int) :=
  if anchor < 0 ∨ focus < 0 ∨ anchor ≥ count ∨ focus ≥ count then none
  else some (min anchor focus, max anchor focus + 1 - min anchor focus)

theorem range_covers_both_ends (a f n c k : Int) (h : rangeSelection a f n = some (c, k)) :
    c ≤ a ∧ c ≤ f ∧ a < c + k ∧ f < c + k := by
  unfold rangeSelection at h; split at h
  · simp at h
  · simp at h; obtain ⟨rfl, rfl⟩ := h; omega

theorem range_symmetric (a f n : Int) : rangeSelection a f n = rangeSelection f a n := by
  unfold rangeSelection
  have h1 : min a f = min f a := Int.min_comm a f
  have h2 : max a f = max f a := Int.max_comm a f
  rw [h1, h2]
  by_cases h : a < 0 ∨ f < 0 ∨ a ≥ n ∨ f ≥ n
  · have h' : f < 0 ∨ a < 0 ∨ f ≥ n ∨ a ≥ n := by omega
    simp [h, h']
  · have h' : ¬(f < 0 ∨ a < 0 ∨ f ≥ n ∨ a ≥ n) := by omega
    simp [h, h']

theorem out_of_range_endpoint (a n : Int) (h : a ≥ n) : rangeSelection a 0 n = none := by
  simp [rangeSelection]; omega

/-! ## Direction -/

inductive Dir | none | forward | backward
  deriving DecidableEq, Repr

/-- `ResolveTextSelectionDirection`: equal endpoints → none; visual comparison when decisive,
    else logical order. -/
def direction (anchor focus : Int) (visual : Option Int) : Dir :=
  if anchor = focus then .none
  else match visual with
    | some c => if c < 0 then .forward else if c > 0 then .backward else (if anchor < focus then .forward else .backward)
    | none => if anchor < focus then .forward else .backward

theorem collapsed_no_direction (a : Int) (v : Option Int) : direction a a v = .none := by simp [direction]

theorem logical_fallback_forward (a f : Int) (h : a < f) : direction a f none = .forward := by
  simp [direction, h]; omega

theorem visual_order_wins (a f : Int) (h : a ≠ f) : direction a f (some 1) = .backward := by
  simp [direction, h]

/-- `TryCompareTextSelectionVisualOrder`: different lines compare by top; the same line by left edge
    (by right edge, reversed, for right-to-left text). -/
def visualCompare (sameLine rtl : Bool) (top1 top2 left1 left2 right1 right2 : Int) : Int :=
  if !sameLine then (if top1 < top2 then -1 else if top1 > top2 then 1 else 0)
  else if rtl then (if right2 < right1 then -1 else if right2 > right1 then 1 else 0)
  else (if left1 < left2 then -1 else if left1 > left2 then 1 else 0)

theorem earlier_line_first (t1 t2 l1 l2 r1 r2 : Int) (r : Bool) (h : t1 < t2) :
    visualCompare false r t1 t2 l1 l2 r1 r2 = -1 := by simp [visualCompare, h]

theorem rtl_reverses_order (t l1 l2 r1 r2 : Int) (h : r2 < r1) : visualCompare true true t t l1 l2 r1 r2 = -1 := by
  simp [visualCompare, h]

/-- `IsRightToLeftTextSelection`: the nearest declared `direction` decides; `initial` is ltr. -/
inductive Decl | rtl | ltr | initial | other
  deriving DecidableEq, Repr

def rightToLeft : List (Option Decl) → Bool
  | [] => false
  | none :: rest => rightToLeft rest
  | some .rtl :: _ => true
  | some .ltr :: _ | some .initial :: _ => false
  | some .other :: rest => rightToLeft rest

theorem nearest_direction_wins (rest : List (Option Decl)) : rightToLeft (some .ltr :: some .rtl :: rest) = false := rfl
theorem inherited_rtl (rest : List (Option Decl)) : rightToLeft (none :: some .rtl :: rest) = true := rfl
theorem default_ltr : rightToLeft [] = false := rfl

/-! ## Setting and reading selections -/

/-- `SetTextSelection`: replaces the active selection; a zero-length forward request clears it,
    a direction-less caret is kept. -/
def setSelection (nchars : Int) (dir : Dir) (sel : Nat) : List Nat :=
  if nchars > 0 ∨ dir = .none then [sel] else []

theorem empty_request_clears (s : Nat) : setSelection 0 .forward s = [] := by simp [setSelection]
theorem caret_kept (s : Nat) : setSelection 0 .none s = [s] := by simp [setSelection]
theorem single_active_selection (n : Int) (d : Dir) (s : Nat) : (setSelection n d s).length ≤ 1 := by
  unfold setSelection; split <;> simp

/-- `SetTextSelection(charnum, nchars, metrics)` focus: the last selected character, bounded by the text. -/
def focusOf (charnum nchars count : Int) : Int :=
  if nchars ≤ 0 then charnum else if charnum + nchars ≥ count then count - 1 else charnum + nchars - 1

theorem focus_of_empty (c n k : Int) (h : n ≤ 0) : focusOf c n k = c := by simp [focusOf, h]

/-- `TryGetTextSelection()` / `(element)`: the first (only) selection, or the one for the element. -/
def firstSelection {S : Type} (sels : List S) : Option S := sels.head?
def selectionFor {S : Type} (forElement : S → Bool) (sels : List S) : Option S := sels.find? forElement

theorem no_selection_none {S : Type} : firstSelection ([] : List S) = none := rfl
theorem selection_for_other_element {S : Type} (s : S) (f : S → Bool) (h : f s = false) : selectionFor f [s] = none := by
  simp [selectionFor, h]

/-- `IsTextSelectionForElement`: element identity, else address key, else id. -/
def forElement (sameRef : Option Bool) (addressMatch idMatch : Bool) : Bool :=
  match sameRef with | some b => b | none => addressMatch || idMatch

theorem reference_identity_decides (a i : Bool) : forElement (some false) a i = false := rfl
theorem detached_selection_by_id : forElement none false true = true := rfl

/-- `TrySelectTextSubString` / `SelectTextSubString`: invalid ranges fail (or throw) without changing
    the selection; `TryBeginTextSelection` needs a caret position. -/
def trySelect (valid : Bool) (current next : List Nat) : Bool × List Nat := if valid then (true, next) else (false, current)

theorem invalid_range_keeps_selection (c n : List Nat) : trySelect false c n = (false, c) := rfl

/-- `TryExtendTextSelection`: needs an active selection on the same element; extending to the anchor
    collapses to a caret. -/
inductive Extend | fail | caret | range
  deriving DecidableEq, Repr

def extend (hasSelection sameElement : Bool) (anchor focus : Int) : Extend :=
  if !hasSelection || !sameElement then .fail else if focus = anchor then .caret else .range

theorem extend_without_selection (s : Bool) (a f : Int) : extend false s a f = .fail := rfl
theorem extend_to_anchor_caret (a : Int) : extend true true a a = .caret := by simp [extend]

/-- Point-based variants: positions outside the text (charnum < 0) fail. -/
def atPoint (charnum : Int) : Bool := charnum ≥ 0

theorem outside_text_fails : atPoint (-1) = false := by decide

/-! ## Metrics refresh -/

/-- `GetMetrics`: cached per element, invalidated by a new mutation version. -/
def metricsCacheValid (cachedVersion currentVersion : Nat) : Bool := cachedVersion == currentVersion

theorem mutation_invalidates_metrics (v : Nat) : metricsCacheValid v (v + 1) = false := by simp [metricsCacheValid]

/-- `RefreshTextSelectionMetrics` / `TryRefreshTextSelectionMetrics`: selections that no longer
    resolve are dropped; the rest are kept in order. -/
def refresh {S : Type} (sels : List S) (still : S → Option S) : List S := sels.filterMap still

theorem refresh_never_grows {S : Type} (ss : List S) (f : S → Option S) : (refresh ss f).length ≤ ss.length :=
  List.length_filterMap_le _ _

theorem refresh_empty {S : Type} (f : S → Option S) : refresh ([] : List S) f = [] := rfl

/-- `TryResolveTextSelectionElement`: the live element, else the element with the stored id. -/
def resolveElement (live byId : Option Nat) : Option Nat := live <|> byId

theorem live_element_first (l : Nat) (b : Option Nat) : resolveElement (some l) b = some l := rfl

theorem first_selection_head {S : Type} (x : S) (xs : List S) : firstSelection (x :: xs) = some x := rfl
theorem valid_range_selects (c n : List Nat) : trySelect true c n = (true, n) := rfl
theorem inside_text_point (n : Int) (h : 0 ≤ n) : atPoint n = true := by simp [atPoint]; omega
theorem extend_other_element (a f : Int) : extend true false a f = .fail := rfl
theorem stale_selection_dropped {S : Type} (x : S) : refresh [x] (fun _ => none) = [] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Skia/SKSvg"
  let f := "src/Svg.Skia/SKSvg.Model.Part04.cs"
  let g := "src/Svg.Skia/SKSvg.Model.Part05.cs"
  [ ⟨``no_selection_none, .impl, s, f, "L95-L100", [], "Without a selection nothing is reported."⟩,
    ⟨``mutation_invalidates_metrics, .perf, s, f, "L102-L123", [], "Text metrics are recomputed after a mutation."⟩,
    ⟨``focus_of_empty, .impl, s, f, "L127-L141", [], "An empty substring focuses its start."⟩,
    ⟨``empty_request_clears, .impl, s, f, "L143-L177", ["text.InterfaceSVGTextContentElement"], "selectSubString with nchars 0 clears the selection."⟩,
    ⟨``caret_kept, .impl, s, f, "L143-L177", [], "A collapsed interactive selection keeps a caret."⟩,
    ⟨``single_active_selection, .impl, s, f, "L143-L177", [], "At most one selection is active."⟩,
    ⟨``selection_for_other_element, .impl, s, f, "L179-L192", [], "Selections are reported for their element only."⟩,
    ⟨``first_selection_head, .impl, s, f, "L194-L216", [], "The active selection is the first range."⟩,
    ⟨``invalid_range_keeps_selection, .impl, s, f, "L224-L238", ["text.InterfaceSVGTextContentElement"], "Invalid selectSubString ranges change nothing."⟩,
    ⟨``valid_range_selects, .impl, s, f, "L240-L262", [], "TrySelectTextSubString reports invalid ranges."⟩,
    ⟨``outside_text_fails, .impl, s, f, "L264-L290", [], "Beginning a selection outside the text fails."⟩,
    ⟨``inside_text_point, .impl, s, f, "L292-L306", [], "Point-based selection needs a character under the point."⟩,
    ⟨``extend_without_selection, .impl, s, f, "L308-L333", [], "Extending needs an active selection."⟩,
    ⟨``extend_to_anchor_caret, .impl, s, f, "L308-L333", [], "Extending to the anchor collapses to a caret."⟩,
    ⟨``extend_other_element, .impl, s, f, "L335-L349", [], "Selections of another element cannot be extended."⟩,
    ⟨``range_covers_both_ends, .impl, s, f, "L351-L384", [], "A range selection covers both endpoint characters."⟩,
    ⟨``range_symmetric, .impl, s, f, "L386-L406", [], "Anchor and focus can be given in either order."⟩,
    ⟨``refresh_never_grows, .impl, s, f, "L428-L458", [], "Refreshing never adds selections."⟩,
    ⟨``refresh_empty, .perf, s, f, "L428-L458", [], "Without selections nothing is refreshed."⟩,
    ⟨``stale_selection_dropped, .impl, s, f, "L460-L499", [], "Ranges that no longer exist are dropped."⟩,
    ⟨``live_element_first, .impl, s, f, "L501-L518", [], "Selections resolve to their live element first."⟩,
    ⟨``reference_identity_decides, .impl, s, f, "L520-L535", [], "A live selection matches its element by identity."⟩,
    ⟨``detached_selection_by_id, .impl, s, f, "L520-L535", [], "Detached selections match by id."⟩,
    ⟨``out_of_range_endpoint, .impl, s, f, "L537-L563", [], "Endpoints beyond the text are rejected."⟩,
    ⟨``collapsed_no_direction, .impl, s, f, "L565-L583", [], "Collapsed selections have no direction."⟩,
    ⟨``logical_fallback_forward, .impl, s, f, "L565-L583", [], "Without visual order the logical order decides."⟩,
    ⟨``visual_order_wins, .impl, s, f, "L565-L583", ["text.RelationshipWithBiDirectionality"], "Visual order decides the direction."⟩,
    ⟨``earlier_line_first, .impl, s, g, "L17-L42", [], "Earlier lines come first visually."⟩,
    ⟨``rtl_reverses_order, .impl, s, g, "L17-L42", ["property.direction"], "Right-to-left lines order by right edge."⟩,
    ⟨``nearest_direction_wins, .impl, s, g, "L44-L68", ["property.direction"], "The nearest direction declaration wins."⟩,
    ⟨``inherited_rtl, .impl, s, g, "L44-L68", ["property.direction"], "direction is inherited."⟩,
    ⟨``default_ltr, .impl, s, g, "L44-L68", [], "Text is left-to-right by default."⟩ ]

end SvgSkiaLean.Src.SvgSkia.SKSvgTextSelection
