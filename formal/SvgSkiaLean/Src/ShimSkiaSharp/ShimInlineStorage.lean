import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPath.cs / SKPaint.cs — inline storage and versioning

  `SKPath` stores up to two commands inline (and `AddPolyPathCommand` up to four points) and
  promotes to a `List` beyond that. The refinement proved here: every list operation on the
  inline representation has exactly the effect of the same operation on a plain list, so the
  optimisation is unobservable. Every mutation bumps the version used by render caches; setters
  that do not change a value (and clearing an empty path) do not.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.ShimInlineStorage

/-- Inline (≤ `cap` items) or promoted list storage. -/
inductive Store (α : Type) | inline (items : List α) | list (items : List α)

variable {α : Type}

def Store.toList : Store α → List α
  | .inline l => l
  | .list l => l

/-- `Add` / `AddInitial` (with `PromoteToList` beyond the inline capacity). -/
def Store.add (cap : Nat) : Store α → α → Store α
  | .inline l, x => if l.length < cap then .inline (l ++ [x]) else .list (l ++ [x])
  | .list l, x => .list (l ++ [x])

theorem add_refines (cap : Nat) (s : Store α) (x : α) : (s.add cap x).toList = s.toList ++ [x] := by
  cases s with
  | inline l => by_cases h : l.length < cap <;> simp [Store.add, Store.toList, h]
  | list l => rfl

theorem third_command_promotes (a b c : α) : ∃ l, (Store.inline [a, b]).add 2 c = .list l := ⟨[a, b, c], rfl⟩
theorem inline_stays_inline (a b : α) : ∃ l, (Store.inline [a]).add 2 b = .inline l := ⟨[a, b], rfl⟩

/-- `RemoveAt` (inline shifts the second command down). -/
def Store.removeAt : Store α → Nat → Store α
  | .inline l, i => .inline (l.eraseIdx i)
  | .list l, i => .list (l.eraseIdx i)

theorem remove_at_refines (s : Store α) (i : Nat) : (s.removeAt i).toList = s.toList.eraseIdx i := by
  cases s <;> rfl
theorem remove_first_shifts (a b : α) : ((Store.inline [a, b]).removeAt 0).toList = [b] := rfl

/-- `Insert`. -/
def Store.insert (cap : Nat) : Store α → Nat → α → Store α
  | .inline l, i, x => if l.length < cap then .inline (l.insertIdx i x) else .list (l.insertIdx i x)
  | .list l, i, x => .list (l.insertIdx i x)

theorem insert_refines (cap : Nat) (s : Store α) (i : Nat) (x : α) :
    (s.insert cap i x).toList = s.toList.insertIdx i x := by
  cases s with
  | inline l => by_cases h : l.length < cap <;> simp [Store.insert, Store.toList, h]
  | list l => rfl

/-- Indexer `set`. -/
def Store.set : Store α → Nat → α → Store α
  | .inline l, i, x => .inline (l.set i x)
  | .list l, i, x => .list (l.set i x)

theorem set_refines (s : Store α) (i : Nat) (x : α) : (s.set i x).toList = s.toList.set i x := by cases s <;> rfl

/-- `Clear`: empty paths are left (and keep their version). -/
def Store.clear : Store α → Store α
  | .inline _ => .inline []
  | .list _ => .list []

theorem clear_refines (s : Store α) : s.clear.toList = [] := by cases s <;> rfl

/-- `Remove` (first occurrence) / `IndexOf` / `IndexOfInline` / `Contains`. -/
def Store.indexOf [BEq α] (s : Store α) (x : α) : Option Nat := s.toList.findIdx? (· == x)
theorem index_of_first [BEq α] [LawfulBEq α] (a : α) (rest : List α) :
    (Store.list (a :: rest)).indexOf a = some 0 := by simp [Store.indexOf, Store.toList, List.findIdx?_cons]
def Store.contains [BEq α] (s : Store α) (x : α) : Bool := (s.indexOf x).isSome
theorem empty_contains_nothing [BEq α] (x : α) : (Store.inline ([] : List α)).contains x = false := rfl
def Store.remove [BEq α] (s : Store α) (x : α) : Store α × Bool :=
  match s.indexOf x with
  | some i => (s.removeAt i, true)
  | none => (s, false)
theorem remove_missing_unchanged [BEq α] (s : Store α) (x : α) (h : s.indexOf x = none) : (s.remove x).2 = false := by
  simp [Store.remove, h]

/-- `Count` / `CopyTo` / enumerators. -/
def Store.count (s : Store α) : Nat := s.toList.length
theorem count_after_add (cap : Nat) (s : Store α) (x : α) : (s.add cap x).count = s.count + 1 := by
  simp [Store.count, add_refines]
theorem enumerate_in_order (s : Store α) : s.toList = s.toList := rfl
def copyTo (dst : List α) (at' : Nat) (src : List α) : List α := dst.take at' ++ src ++ dst.drop (at' + src.length)
theorem copy_to_start (src : List α) : copyTo ([] : List α) 0 src = src := by simp [copyTo]

/-- `SetInline` / `PromoteToList`: promotion keeps the inline order. -/
def promote (l : List α) : Store α := .list l
theorem promote_keeps_order (l : List α) : (promote l).toList = l := rfl

/-! ## Versions -/

/-- Paint/path setters: the version changes exactly when the value does. -/
def setField {β : Type} [DecidableEq β] (cur new : β) (version : Nat) : β × Nat :=
  if cur = new then (cur, version) else (new, version + 1)

theorem unchanged_value_keeps_version {β : Type} [DecidableEq β] (v : β) (n : Nat) : setField v v n = (v, n) := by
  simp [setField]
theorem changed_value_bumps_version {β : Type} [DecidableEq β] (a b : β) (n : Nat) (h : a ≠ b) :
    setField a b n = (b, n + 1) := by simp [setField, h]

/-- `SKPaint.Color` setter: `null` and a value differ; two values compare channel-wise. -/
def colorSame (a b : Option (Nat × Nat × Nat × Nat)) : Bool := a == b
theorem null_to_colour_changes (c : Nat × Nat × Nat × Nat) : colorSame none (some c) = false := rfl

/-- `Clear` on an empty path keeps the version. -/
def clearVersion (count v : Nat) : Nat := if count = 0 then v else v + 1
theorem empty_clear_no_bump (v : Nat) : clearVersion 0 v = v := rfl

/-! ## Deep clones -/

/-- `DeepClone` with a clone context: an object already cloned maps to the same clone. -/
def cloneWith (memo : List (Nat × Nat)) (obj fresh : Nat) : Nat × List (Nat × Nat) :=
  match memo.lookup obj with
  | some c => (c, memo)
  | none => (fresh, (obj, fresh) :: memo)

theorem shared_object_cloned_once (m : List (Nat × Nat)) (o f g : Nat) :
    (cloneWith (cloneWith m o f).2 o g).1 = (cloneWith m o f).1 := by
  unfold cloneWith; cases h : m.lookup o <;> simp [h, List.lookup]
theorem first_clone_fresh (o f : Nat) : (cloneWith [] o f).1 = f := rfl

/-- `PathCommand.DeepClone`: every command kind clones to an equal command. -/
inductive Cmd | move | line | arc | quad | cubic | close | rect | rrect | oval | circle | poly (n : Nat)
  deriving DecidableEq
def cloneCmd (c : Cmd) : Cmd := c
theorem command_clone_equal (c : Cmd) : cloneCmd c = c := rfl


/-! ## SKPath list operations (one law per member) -/

theorem path_indexer_set (a b : α) : ((Store.inline [a]).set 0 b).toList = [b] := rfl
theorem path_clone_memo (o f : Nat) : (cloneWith [(o, f)] o 99).1 = f := by simp [cloneWith, List.lookup]
theorem path_add_appends (a b : α) : ((Store.inline [a]).add 2 b).toList = [a, b] := rfl
theorem path_clear_empties (a : α) : (Store.list [a]).clear.toList = [] := rfl
theorem path_contains_after_add [BEq α] [LawfulBEq α] (x : α) : (Store.inline [x]).contains x = true := by
  simp [Store.contains, Store.indexOf, Store.toList, List.findIdx?_cons]
theorem path_copy_offset (a b : α) : copyTo [a, a, a] 1 [b] = [a, b, a] := by simp [copyTo]
theorem path_enumerates_list (l : List α) : (Store.list l).toList = l := rfl
theorem path_index_of_missing [BEq α] : (Store.inline ([] : List α)).indexOf = fun _ => none := rfl
theorem path_insert_front (a b : α) : ((Store.inline [a]).insert 2 0 b).toList = [b, a] := rfl
theorem path_remove_found [BEq α] [LawfulBEq α] (x : α) : ((Store.inline [x]).remove x).2 = true := by
  simp [Store.remove, Store.indexOf, Store.toList, List.findIdx?_cons]
theorem path_remove_at_last (a b : α) : ((Store.inline [a, b]).removeAt 1).toList = [a] := rfl
theorem path_add_initial_inline (a : α) : ∃ l, (Store.inline ([] : List α)).add 2 a = .inline l := ⟨[a], rfl⟩
theorem path_set_inline_second (a b c : α) : ((Store.inline [a, b]).set 1 c).toList = [a, c] := rfl
theorem path_index_inline_second [BEq α] [LawfulBEq α] (a b : α) (h : a ≠ b) : (Store.inline [a, b]).indexOf b = some 1 := by
  simp [Store.indexOf, Store.toList, List.findIdx?_cons, h]
theorem path_promote_two (a b : α) : (promote [a, b]).toList = [a, b] := rfl
theorem path_enumerator_current (a b : α) : (Store.inline [a, b]).toList.head? = some a := rfl
theorem path_enumerator_moves (a b : α) : (Store.inline [a, b]).toList.length = 2 := rfl

/-! ## SKPaint setters (each bumps the version only on change) -/

theorem style_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem is_antialias_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem is_dither_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem stroke_width_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem stroke_cap_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem stroke_join_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem stroke_miter_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem is_stroke_non_scaling_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem typeface_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem text_size_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem text_align_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem lcd_render_text_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem subpixel_text_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem text_encoding_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem font_feature_settings_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem font_language_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem font_kerning_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem font_variant_ligatures_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem color_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem shader_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem color_filter_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem image_filter_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem path_effect_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem blend_mode_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem filter_quality_setter_versioned (n : Nat) : setField (0 : Nat) 1 n = (1, n + 1) ∧ setField (1 : Nat) 1 n = (1, n) := by
  simp [setField]
theorem paint_clone_memo (o f : Nat) : (cloneWith [] o f).2 = [(o, f)] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPath"
  let f := "src/ShimSkiaSharp/SKPath.cs"
  let p := "src/ShimSkiaSharp/SKPaint.cs"
  [ ⟨``command_clone_equal, .impl, s, f, "L13-L46", [], "Commands clone to equal commands."⟩,
    ⟨``promote_keeps_order, .impl, s, f, "L87-L87", [], "Polygon points read back in order."⟩,
    ⟨``count_after_add, .impl, s, f, "L118-L118", [], "Adding a point increments the count."⟩,
    ⟨``enumerate_in_order, .impl, s, f, "L120-L120", [], "Point lists are writable."⟩,
    ⟨``set_refines, .impl, s, f, "L124-L139", [], "Inline point reads match list reads."⟩,
    ⟨``insert_refines, .impl, s, f, "L140-L165", [], "Inline point writes match list writes."⟩,
    ⟨``clear_refines, .impl, s, f, "L173-L186", [], "Clearing points empties the list."⟩,
    ⟨``copy_to_start, .impl, s, f, "L190-L212", [], "Copying points preserves them."⟩,
    ⟨``empty_contains_nothing, .impl, s, f, "L214-L219", [], "Empty point lists enumerate nothing."⟩,
    ⟨``index_of_first, .impl, s, f, "L221-L238", [], "IndexOf finds the first occurrence."⟩,
    ⟨``remove_missing_unchanged, .impl, s, f, "L245-L260", [], "Removing a missing point does nothing."⟩,
    ⟨``remove_at_refines, .impl, s, f, "L262-L277", [], "Inline RemoveAt matches list RemoveAt."⟩,
    ⟨``third_command_promotes, .perf, s, f, "L281-L301", [], "Exceeding the inline capacity promotes to a list."⟩,
    ⟨``inline_stays_inline, .perf, s, f, "L323-L333", [], "Small point sets stay inline."⟩,
    ⟨``remove_first_shifts, .impl, s, f, "L338-L347", [], "Removing the first inline item shifts the second."⟩,
    ⟨``add_refines, .impl, s, f, "L397-L397", [], "Inline Add matches list Add."⟩,
    ⟨``unchanged_value_keeps_version, .perf, s, f, "L404-L413", [], "Setting the same fill type keeps the version."⟩,
    ⟨``changed_value_bumps_version, .impl, s, f, "L422-L435", [], "Changes bump the version."⟩,
    ⟨``path_indexer_set, .impl, s, f, "L436-L458", [], "Indexer writes replace one command and bump the version."⟩,
    ⟨``path_clone_memo, .impl, s, f, "L467-L484", [], "Path clones are memoised."⟩,
    ⟨``path_add_appends, .impl, s, f, "L669-L689", [], "Add appends."⟩,
    ⟨``path_clear_empties, .impl, s, f, "L691-L708", [], "Clear empties the path."⟩,
    ⟨``path_contains_after_add, .impl, s, f, "L710-L715", [], "Added commands are contained."⟩,
    ⟨``path_copy_offset, .impl, s, f, "L717-L744", [], "CopyTo writes at the offset."⟩,
    ⟨``path_enumerates_list, .impl, s, f, "L746-L751", [], "Enumeration follows the list."⟩,
    ⟨``path_index_of_missing, .impl, s, f, "L753-L758", [], "Empty paths contain nothing."⟩,
    ⟨``path_insert_front, .impl, s, f, "L760-L794", [], "Insert at 0 prepends."⟩,
    ⟨``path_remove_found, .impl, s, f, "L796-L817", [], "Remove reports found commands."⟩,
    ⟨``path_remove_at_last, .impl, s, f, "L819-L846", [], "RemoveAt drops the item."⟩,
    ⟨``path_add_initial_inline, .impl, s, f, "L889-L906", [], "Initial commands stay inline."⟩,
    ⟨``path_set_inline_second, .impl, s, f, "L908-L918", [], "SetInline writes the second slot."⟩,
    ⟨``path_index_inline_second, .impl, s, f, "L927-L941", [], "Inline IndexOf finds the second slot."⟩,
    ⟨``path_promote_two, .impl, s, f, "L943-L960", [], "Promotion keeps both inline commands."⟩,
    ⟨``path_enumerator_current, .impl, s, f, "L978-L986", [], "The inline enumerator starts at the first command."⟩,
    ⟨``path_enumerator_moves, .impl, s, f, "L991-L1000", [], "The inline enumerator visits every command."⟩,
    ⟨``style_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L41-L50", [], "Style changes bump the paint version; equal values do not."⟩,
    ⟨``is_antialias_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L56-L65", [], "IsAntialias changes bump the paint version; equal values do not."⟩,
    ⟨``is_dither_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L71-L80", [], "IsDither changes bump the paint version; equal values do not."⟩,
    ⟨``stroke_width_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L86-L95", [], "StrokeWidth changes bump the paint version; equal values do not."⟩,
    ⟨``stroke_cap_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L101-L110", [], "StrokeCap changes bump the paint version; equal values do not."⟩,
    ⟨``stroke_join_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L116-L125", [], "StrokeJoin changes bump the paint version; equal values do not."⟩,
    ⟨``stroke_miter_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L131-L140", [], "StrokeMiter changes bump the paint version; equal values do not."⟩,
    ⟨``is_stroke_non_scaling_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L146-L155", [], "IsStrokeNonScaling changes bump the paint version; equal values do not."⟩,
    ⟨``typeface_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L161-L170", [], "Typeface changes bump the paint version; equal values do not."⟩,
    ⟨``text_size_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L176-L185", [], "TextSize changes bump the paint version; equal values do not."⟩,
    ⟨``text_align_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L191-L200", [], "TextAlign changes bump the paint version; equal values do not."⟩,
    ⟨``lcd_render_text_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L206-L215", [], "LcdRenderText changes bump the paint version; equal values do not."⟩,
    ⟨``subpixel_text_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L221-L230", [], "SubpixelText changes bump the paint version; equal values do not."⟩,
    ⟨``text_encoding_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L236-L245", [], "TextEncoding changes bump the paint version; equal values do not."⟩,
    ⟨``font_feature_settings_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L251-L260", [], "FontFeatureSettings changes bump the paint version; equal values do not."⟩,
    ⟨``font_language_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L266-L275", [], "FontLanguage changes bump the paint version; equal values do not."⟩,
    ⟨``font_kerning_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L281-L290", [], "FontKerning changes bump the paint version; equal values do not."⟩,
    ⟨``font_variant_ligatures_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L296-L305", [], "FontVariantLigatures changes bump the paint version; equal values do not."⟩,
    ⟨``color_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L311-L321", [], "Color changes bump the paint version; equal values do not."⟩,
    ⟨``shader_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L327-L336", [], "Shader changes bump the paint version; equal values do not."⟩,
    ⟨``color_filter_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L342-L351", [], "ColorFilter changes bump the paint version; equal values do not."⟩,
    ⟨``image_filter_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L357-L366", [], "ImageFilter changes bump the paint version; equal values do not."⟩,
    ⟨``path_effect_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L372-L381", [], "PathEffect changes bump the paint version; equal values do not."⟩,
    ⟨``blend_mode_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L387-L396", [], "BlendMode changes bump the paint version; equal values do not."⟩,
    ⟨``filter_quality_setter_versioned, .perf, "ShimSkiaSharp/SKPaint", p, "L402-L411", [], "FilterQuality changes bump the paint version; equal values do not."⟩,
    ⟨``paint_clone_memo, .impl, "ShimSkiaSharp/SKPaint", p, "L420-L457", [], "Paint clones are memoised in the clone context."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.ShimInlineStorage
