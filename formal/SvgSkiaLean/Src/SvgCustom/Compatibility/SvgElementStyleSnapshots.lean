import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgElement.DynamicStyles.cs — per-element style snapshots

  To re-run CSS after a DOM change (SVG 1.1 §6.4 presentation attributes, §6.5 `style`), an
  element records its presentation attributes (preserved raw values first; otherwise staged
  presentation styles, then bound attributes, then custom attributes, the first value per name
  winning, blank values skipped) and its inline style text (the `style` attribute, or the
  pending inline rules serialised as `name:value[ !important];`). Restoring clears every style
  attribute and re-applies the snapshot. The raw per-element state keeps the first value per
  name and marks state/restore candidates once.
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementStyleSnapshots

abbrev Str := List Char

def lower (s : Str) : Str := s.map Char.toLower

def blank (s : Str) : Bool := s.all Char.isWhitespace

/-- `AddCompatibilityStyleSnapshotValue` + `AddPresentationAttributeIfAbsent`. -/
def addValue (acc : List (Str × Str)) (n : Str) (v : Option Str) : List (Str × Str) :=
  match v with
  | none => acc
  | some x => if blank x || acc.any (fun e => lower e.1 == lower n) then acc else acc ++ [(n, x)]

theorem add_value_blank (a : List (Str × Str)) (n : Str) : addValue a n (some " ".toList) = a ∧ addValue a n none = a := by
  constructor
  · simp [addValue, blank]
  · rfl

theorem add_value_first_wins :
    addValue [("fill".toList, "red".toList)] "FILL".toList (some "blue".toList) = [("fill".toList, "red".toList)] := by decide

/-! ## Snapshot creation (L12-L113) -/

/-- `AppendInlineStyleRule`. -/
def appendRule (acc n v : Str) (important : Bool) : Str :=
  if blank v then acc else acc ++ n ++ [':'] ++ v ++ (if important then " !important".toList else []) ++ [';']

theorem append_rule_examples :
    appendRule [] "fill".toList "red".toList false = "fill:red;".toList ∧
    appendRule [] "fill".toList "red".toList true = "fill:red !important;".toList ∧
    appendRule "x".toList "fill".toList " ".toList true = "x".toList := by decide

/-- `CreateInlineStyleTextFromPendingRules`: `(name, inline value, important inline value)`. -/
def pendingInlineText (rules : List (Str × Option Str × Option Str)) : Str :=
  rules.foldl (fun acc (n, v, iv) =>
    let acc := match v with
      | some x => appendRule acc n x false
      | none => acc
    match iv with
    | some x => appendRule acc n x true
    | none => acc) []

theorem pending_inline_example :
    pendingInlineText [("fill".toList, some "red".toList, none), ("stroke".toList, none, some "blue".toList)] =
      "fill:red;stroke:blue !important;".toList := by decide

/-- `CreateCompatibilityStyleSnapshot`: `none` stands for the shared empty snapshot. -/
def snapshot (raw : List (Str × Str)) (presStyles attrs customs : List (Str × Option Str))
    (styleAttr : Option Str) (pending : Str) : Option (List (Str × Str) × Str) :=
  let entries :=
    if !raw.isEmpty then raw.foldl (fun a e => addValue a e.1 (some e.2)) []
    else (presStyles ++ attrs ++ customs).foldl (fun a e => addValue a e.1 e.2) []
  let text := styleAttr.getD pending
  if text.isEmpty && entries.isEmpty then none else some (entries, text)

theorem snapshot_empty : snapshot [] [] [] [] none [] = none := rfl

theorem snapshot_raw_wins :
    snapshot [("fill".toList, "red".toList)] [("fill".toList, some "blue".toList)] [] [] none [] =
      some ([("fill".toList, "red".toList)], []) := by decide

theorem snapshot_style_attribute_text (t : Str) (h : t ≠ []) :
    (snapshot [] [] [] [] (some t) "x".toList).map (·.2) = some t := by
  cases t with
  | nil => exact absurd rfl h
  | cons c cs => rfl

/-! ## Restore (L115-L152) -/

/-- `RestoreCompatibilityStyleState`: resulting `style` attribute and re-applied attributes. -/
def restore (entries : List (Str × Str)) (text : Str) : Option Str × List (Str × Str) :=
  (if blank text then none else some text, entries)

theorem restore_blank_text_removes (e : List (Str × Str)) : (restore e " ".toList).1 = none := rfl

theorem restore_reapplies (e : List (Str × Str)) : (restore e "fill:red".toList).2 = e := rfl

theorem add_snapshot_value_creates : addValue [] "fill".toList (some "red".toList) = [("fill".toList, "red".toList)] := by
  decide

/-! ## SvgCompatibilityElementStyleState (L164-L265) -/

structure Raw where
  attrs : List (Str × Str)
  stateMarked : Bool
  restoreMarked : Bool

def hasPresentation (r : Raw) : Bool := !r.attrs.isEmpty

theorem has_presentation_empty (s t : Bool) : hasPresentation ⟨[], s, t⟩ = false := rfl

/-- `PreservePresentationAttribute`: true only for the very first attribute; duplicates are
    ignored case-insensitively. -/
def preserve (r : Raw) (n v : Str) : Raw × Bool :=
  if r.attrs.isEmpty then ({ r with attrs := [(n, v)] }, true)
  else if r.attrs.any (fun e => lower e.1 == lower n) then (r, false)
  else ({ r with attrs := r.attrs ++ [(n, v)] }, false)

theorem preserve_examples :
    (preserve ⟨[], false, false⟩ "fill".toList "red".toList).2 = true ∧
    (preserve ⟨[("fill".toList, "red".toList)], false, false⟩ "FILL".toList "x".toList).1.attrs = [("fill".toList, "red".toList)] ∧
    (preserve ⟨[("fill".toList, "red".toList)], false, false⟩ "stroke".toList "x".toList).2 = false := by decide

def markState (r : Raw) : Raw × Bool := if r.stateMarked then (r, false) else ({ r with stateMarked := true }, true)

def markRestore (r : Raw) : Raw × Bool := if r.restoreMarked then (r, false) else ({ r with restoreMarked := true }, true)

theorem mark_state_once (r : Raw) : (markState (markState r).1).2 = false := by
  unfold markState; split <;> simp_all

theorem mark_restore_once (r : Raw) : (markRestore (markRestore r).1).2 = false := by
  unfold markRestore; split <;> simp_all

/-- `AddPresentationAttributesTo`: raw values are added in order. -/
def addRawTo (acc : List (Str × Str)) (r : Raw) : List (Str × Str) := r.attrs.foldl (fun a e => addValue a e.1 (some e.2)) acc

theorem add_raw_to_empty (s t : Bool) (a : List (Str × Str)) : addRawTo a ⟨[], s, t⟩ = a := rfl

/-- `CloneRawPresentationState`: attributes are copied, marks reset. -/
def cloneRaw (r : Raw) : Raw := ⟨r.attrs.map id, false, false⟩

theorem clone_raw_attrs (r : Raw) : (cloneRaw r).attrs = r.attrs ∧ (cloneRaw r).stateMarked = false := by
  simp [cloneRaw]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgElement.DynamicStyles"
  let f := "src/Svg.Custom/Compatibility/SvgElement.DynamicStyles.cs"
  let r := ["styling.UsingPresentationAttributes"]
  [ ⟨``snapshot_empty, .impl, s, f, "L12-L68", r, "No state gives the empty snapshot."⟩,
    ⟨``snapshot_raw_wins, .impl, s, f, "L12-L68", r, "Preserved raw values win."⟩,
    ⟨``snapshot_style_attribute_text, .impl, s, f, "L12-L68", ["styling.StyleAttribute"], "The style attribute is the inline text."⟩,
    ⟨``pending_inline_example, .impl, s, f, "L70-L94", ["styling.StyleAttribute"], "Pending inline rules serialise."⟩,
    ⟨``append_rule_examples, .impl, s, f, "L96-L113", ["styling.StyleAttribute"], "Blank inline values are skipped."⟩,
    ⟨``restore_blank_text_removes, .impl, s, f, "L115-L138", ["styling.StyleAttribute"], "Blank text removes style."⟩,
    ⟨``restore_reapplies, .impl, s, f, "L115-L138", r, "Snapshot attributes are re-applied."⟩,
    ⟨``add_snapshot_value_creates, .impl, s, f, "L140-L152", r, "Values create the snapshot."⟩,
    ⟨``has_presentation_empty, .impl, s, f, "L164-L166", r, "No attributes, no presentation state."⟩,
    ⟨``preserve_examples, .impl, s, f, "L168-L196", r, "The first value per name is kept."⟩,
    ⟨``mark_state_once, .impl, s, f, "L198-L207", ["styling.StylingWithCSS"], "State candidates mark once."⟩,
    ⟨``mark_restore_once, .impl, s, f, "L209-L218", ["styling.StylingWithCSS"], "Restore candidates mark once."⟩,
    ⟨``add_raw_to_empty, .impl, s, f, "L220-L239", r, "Empty raw state adds nothing."⟩,
    ⟨``clone_raw_attrs, .impl, s, f, "L241-L251", r, "Clones copy the attributes."⟩,
    ⟨``add_value_blank, .impl, s, f, "L253-L265", r, "Blank values are skipped."⟩,
    ⟨``add_value_first_wins, .impl, s, f, "L253-L265", r, "The first value wins."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgElementStyleSnapshots
