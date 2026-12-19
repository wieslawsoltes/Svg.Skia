import SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenConversions

/-!
  # src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs — general laws of the C# literal emitters

  Quantified companions of `SkiaCSharpCodeGenConversions`:
  * every enum emitter (`ToSKFontStyleWeight`, `ToSKFontStyleWidth`, `ToSKFontStyleSlant`,
    `ToSKPaintStyle`, `ToSKStrokeCap`, `ToSKStrokeJoin`, `ToSKTextAlign`, `ToSKTextEncoding`,
    `ToSKFontEdging`, `ToSKShaderTileMode`) emits `Type.Member` for each declared member, falls back
    to the first member otherwise, and is injective on declared members;
  * array literals declare their item count and end every item with `, `;
  * verbatim escaping only doubles quotes and is the identity on quote-free text;
  * gradient positions are an array exactly when every value is finite;
  * point and colour arrays separate items without a trailing separator.
-/

namespace SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenConversionsGeneral

open SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenConversions

/-! ## Enum emitters -/

theorem emit_enum_member (ty : String) (names : List String) (i : Nat) (h : i < names.length) :
    emitEnum ty names i = ty ++ "." ++ names[i] := by
  simp [emitEnum, List.getD, List.getElem?_eq_getElem h]

theorem emit_enum_out_of_range (ty : String) (names : List String) (i : Nat) (h : names.length ≤ i) :
    emitEnum ty names i = ty ++ "." ++ names.headD "" := by
  simp [emitEnum, List.getD, List.getElem?_eq_none h]

/-- Emitting is injective on the declared members of a duplicate-free enum. -/
theorem emit_enum_injective (ty : String) (names : List String) (hn : names.Nodup) (i j : Nat)
    (hi : i < names.length) (hj : j < names.length) (h : emitEnum ty names i = emitEnum ty names j) :
    i = j := by
  rw [emit_enum_member ty names i hi, emit_enum_member ty names j hj] at h
  have h' := congrArg String.toList h
  simp only [String.toList_append] at h'
  have hij : names[i] = names[j] := String.toList_injective (List.append_cancel_left h')
  exact (hn.getElem_inj).mp hij

/-- Every emitted enum value names its type: the text starts with `Type.`. -/
theorem emit_enum_prefix (ty : String) (names : List String) (i : Nat) :
    ∃ m, emitEnum ty names i = ty ++ "." ++ m :=
  ⟨_, rfl⟩

/-- `ToSKFontStyleWeight`: the eleven declared weights keep their names, undeclared values are Invisible. -/
theorem weight_emit_total (i : Nat) :
    (i < 11 → emitEnum "SKFontStyleWeight" weights i = "SKFontStyleWeight." ++ weights.getD i "") ∧
    (11 ≤ i → emitEnum "SKFontStyleWeight" weights i = "SKFontStyleWeight.Invisible") := by
  refine ⟨fun h => ?_, fun h => ?_⟩
  · rw [emit_enum_member _ _ _ (by simpa [weights] using h)]
    simp [List.getD, List.getElem?_eq_getElem (show i < weights.length by simpa [weights] using h)]
  · rw [emit_enum_out_of_range _ _ _ (by simpa [weights] using h)]
    rfl

theorem weight_emit_injective (i j : Nat) (hi : i < 11) (hj : j < 11)
    (h : emitEnum "SKFontStyleWeight" weights i = emitEnum "SKFontStyleWeight" weights j) : i = j :=
  emit_enum_injective _ _ weights_distinct.1 i j (by simpa [weights] using hi) (by simpa [weights] using hj) h

/-- `ToSKFontStyleWidth`: the nine declared widths keep their names, undeclared values are UltraCondensed. -/
theorem width_emit_total (i : Nat) :
    (i < 9 → emitEnum "SKFontStyleWidth" widths i = "SKFontStyleWidth." ++ widths.getD i "") ∧
    (9 ≤ i → emitEnum "SKFontStyleWidth" widths i = "SKFontStyleWidth.UltraCondensed") := by
  refine ⟨fun h => ?_, fun h => ?_⟩
  · rw [emit_enum_member _ _ _ (by simpa [widths] using h)]
    simp [List.getD, List.getElem?_eq_getElem (show i < widths.length by simpa [widths] using h)]
  · rw [emit_enum_out_of_range _ _ _ (by simpa [widths] using h)]
    rfl

theorem width_emit_injective (i j : Nat) (hi : i < 9) (hj : j < 9)
    (h : emitEnum "SKFontStyleWidth" widths i = emitEnum "SKFontStyleWidth" widths j) : i = j :=
  emit_enum_injective _ _ widths_distinct.1 i j (by simpa [widths] using hi) (by simpa [widths] using hj) h

/-- The three-member emitters (`ToSKFontStyleSlant`, `ToSKPaintStyle`, `ToSKStrokeCap`,
    `ToSKStrokeJoin`, `ToSKTextAlign`, `ToSKFontEdging`) fall back to their first member. -/
theorem three_member_default (ty : String) (names : List String) (h3 : names.length = 3) (n : String)
    (hh : names.headD "" = n) (i : Nat) (hi : 3 ≤ i) : emitEnum ty names i = ty ++ "." ++ n := by
  rw [emit_enum_out_of_range _ _ _ (by omega), hh]

theorem slant_emit_injective (i j : Nat) (hi : i < 3) (hj : j < 3)
    (h : emitEnum "SKFontStyleSlant" slants i = emitEnum "SKFontStyleSlant" slants j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [slants] using hi) (by simpa [slants] using hj) h

theorem style_emit_injective (i j : Nat) (hi : i < 3) (hj : j < 3)
    (h : emitEnum "SKPaintStyle" styles i = emitEnum "SKPaintStyle" styles j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [styles] using hi) (by simpa [styles] using hj) h

theorem cap_emit_injective (i j : Nat) (hi : i < 3) (hj : j < 3)
    (h : emitEnum "SKStrokeCap" caps i = emitEnum "SKStrokeCap" caps j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [caps] using hi) (by simpa [caps] using hj) h

theorem join_emit_injective (i j : Nat) (hi : i < 3) (hj : j < 3)
    (h : emitEnum "SKStrokeJoin" joins i = emitEnum "SKStrokeJoin" joins j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [joins] using hi) (by simpa [joins] using hj) h

theorem align_emit_injective (i j : Nat) (hi : i < 3) (hj : j < 3)
    (h : emitEnum "SKTextAlign" aligns i = emitEnum "SKTextAlign" aligns j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [aligns] using hi) (by simpa [aligns] using hj) h

theorem edging_emit_injective (i j : Nat) (hi : i < 3) (hj : j < 3)
    (h : emitEnum "SKFontEdging" edgings i = emitEnum "SKFontEdging" edgings j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [edgings] using hi) (by simpa [edgings] using hj) h

theorem encoding_emit_injective (i j : Nat) (hi : i < 4) (hj : j < 4)
    (h : emitEnum "SKTextEncoding" encodings i = emitEnum "SKTextEncoding" encodings j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [encodings] using hi) (by simpa [encodings] using hj) h

theorem tile_mode_emit_injective (i j : Nat) (hi : i < 4) (hj : j < 4)
    (h : emitEnum "SKShaderTileMode" tileModes i = emitEnum "SKShaderTileMode" tileModes j) : i = j :=
  emit_enum_injective _ _ (by decide) i j (by simpa [tileModes] using hi) (by simpa [tileModes] using hj) h

/-! ## Literals -/

theorem bool_literal_injective (a b : Bool) (h : boolLit a = boolLit b) : a = b := by
  cases a <;> cases b <;> first | rfl | (exact absurd h (by decide))

/-- The item body of an array literal. -/
def arrayBody (items : List String) : String := String.join (items.map (· ++ ", "))

theorem array_literal_shape (ty : String) (items : List String) :
    arrayLit ty items = "new " ++ ty ++ "[" ++ toString items.length ++ "] { " ++ arrayBody items ++ " }" := rfl

/-- Every item is followed by `, ` (C# accepts the trailing comma). -/
theorem array_body_cons (x : String) (xs : List String) :
    arrayBody (x :: xs) = x ++ ", " ++ arrayBody xs := by
  simp [arrayBody, String.join_cons]

theorem array_body_append (xs ys : List String) :
    arrayBody (xs ++ ys) = arrayBody xs ++ arrayBody ys := by
  simp [arrayBody, String.join_append]

theorem array_body_length (items : List String) :
    (arrayBody items).length = (items.map String.length).sum + 2 * items.length := by
  induction items with
  | nil => simp [arrayBody]
  | cons x xs ih =>
    rw [array_body_cons, String.length_append, String.length_append, ih]
    simp only [List.map_cons, List.sum_cons, List.length_cons]
    have : ", ".length = 2 := by decide
    omega

/-- Verbatim escaping grows the text by one character per quote. -/
theorem verbatim_length (s : List Char) : (verbatim s).length = s.length + s.count '"' := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
    simp only [verbatim, List.flatMap_cons, List.length_append] at ih ⊢
    rw [ih]
    by_cases hc : c = '"'
    · subst hc; simp; omega
    · simp [hc]; omega

theorem verbatim_quote_free (s : List Char) (h : '"' ∉ s) : verbatim s = s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
    have hc : c ≠ '"' := fun e => h (e ▸ List.mem_cons_self)
    have hcs : '"' ∉ cs := fun m => h (List.mem_cons_of_mem _ m)
    have := ih hcs
    simp only [verbatim, List.flatMap_cons] at this ⊢
    simp [hc, this]

theorem verbatim_append (s t : List Char) : verbatim (s ++ t) = verbatim s ++ verbatim t := by
  simp [verbatim, List.flatMap_append]

/-! ## Gradient positions -/

def isFinite : F → Bool
  | .finite _ => true
  | _ => false

theorem positions_all_finite (l : List F) (h : ∀ f ∈ l, isFinite f = true) :
    positionsLit (some l) = arrayLit "float" (l.map floatLit) := by
  simp only [positionsLit]
  split
  · rename_i hc
    obtain ⟨f, hf, hm⟩ := List.any_eq_true.mp hc
    have := h f hf
    cases f <;> simp_all [isFinite]
  · rfl

theorem positions_non_finite (l : List F) (f : F) (hf : f ∈ l) (h : isFinite f = false) :
    positionsLit (some l) = "null" := by
  simp only [positionsLit]
  split
  · rfl
  · rename_i hc
    exact absurd (List.any_eq_true.mpr ⟨f, hf, by cases f <;> simp_all [isFinite]⟩) hc

/-! ## Point and colour arrays -/

/-- `ToSKPoints` / `ToSKColors`: consecutive items are separated by exactly one `, `. -/
theorem points_literal_cons_cons (a b : String) (rest : List String) :
    ", ".intercalate (a :: b :: rest) = a ++ ", " ++ ", ".intercalate (b :: rest) := by
  simp [String.intercalate_cons_cons]

/-- `ToSKColors` shares the separator rule of `ToSKPoints`. -/
theorem colors_literal_cons_cons (a b : String) (rest : List String) :
    ", ".intercalate (a :: b :: rest) = a ++ ", " ++ ", ".intercalate (b :: rest) :=
  points_literal_cons_cons a b rest

theorem points_literal_declares_count (items : List String) :
    pointsLit items = "new SKPoint[" ++ toString items.length ++ "] { " ++ ", ".intercalate items ++ " }" := rfl

/-! ## Typefaces -/

/-- `ToSKTypeface` emits a font-manager lookup exactly when a non-empty family list exists. -/
theorem typeface_lookup_iff (family : Option (List String)) :
    typefaceKind family = true ↔ ∃ names, family = some names ∧ names ≠ [] := by
  cases family with
  | none => simp [typefaceKind]
  | some names => cases names <;> simp [typefaceKind]

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.CodeGen.Skia/SkiaCSharpModelExtensions"
  let f := "src/Svg.CodeGen.Skia/SkiaCSharpModelExtensions.cs"
  [ ⟨``bool_literal_injective, .backend, s, f, "L22-L22", [], "Distinct booleans emit distinct literals."⟩,
    ⟨``array_literal_shape, .backend, s, f, "L97-L111", [], "Byte arrays declare their item count before the items."⟩,
    ⟨``array_body_length, .backend, s, f, "L97-L111", [], "Array bodies hold every item plus a two-character separator each."⟩,
    ⟨``array_body_cons, .backend, s, f, "L113-L125", [], "Every float item is followed by a separator."⟩,
    ⟨``array_body_append, .backend, s, f, "L113-L125", [], "Array bodies of concatenated lists concatenate."⟩,
    ⟨``verbatim_length, .backend, s, f, "L127-L139", [], "Verbatim escaping adds one character per quote."⟩,
    ⟨``verbatim_quote_free, .backend, s, f, "L127-L139", [], "Quote-free strings are emitted unchanged."⟩,
    ⟨``verbatim_append, .backend, s, f, "L127-L139", [], "Verbatim escaping distributes over concatenation."⟩,
    ⟨``positions_all_finite, .backend, s, f, "L141-L149", ["pservers.LinearGradients"],
      "Finite gradient positions are emitted as a float array."⟩,
    ⟨``positions_non_finite, .backend, s, f, "L141-L149", ["pservers.LinearGradients"],
      "Any non-finite gradient position makes the positions null."⟩,
    ⟨``points_literal_declares_count, .backend, s, f, "L161-L178", [], "Point arrays declare their item count."⟩,
    ⟨``points_literal_cons_cons, .backend, s, f, "L161-L178", [], "Consecutive points are separated by one separator."⟩,
    ⟨``style_emit_injective, .backend, s, f, "L219-L231", [], "Paint style emission is injective."⟩,
    ⟨``cap_emit_injective, .backend, s, f, "L233-L245", ["property.stroke-linecap"], "Stroke cap emission is injective."⟩,
    ⟨``join_emit_injective, .backend, s, f, "L247-L259", ["property.stroke-linejoin"], "Stroke join emission is injective."⟩,
    ⟨``align_emit_injective, .backend, s, f, "L261-L273", [], "Text alignment emission is injective."⟩,
    ⟨``encoding_emit_injective, .backend, s, f, "L275-L289", [], "Text encoding emission is injective."⟩,
    ⟨``edging_emit_injective, .backend, s, f, "L291-L303", [], "Font edging emission is injective."⟩,
    ⟨``weight_emit_total, .backend, s, f, "L305-L333", ["property.font-weight"],
      "Declared weights keep their names; every other value emits Invisible."⟩,
    ⟨``weight_emit_injective, .backend, s, f, "L305-L333", ["property.font-weight"], "Weight emission is injective."⟩,
    ⟨``width_emit_total, .backend, s, f, "L335-L359", ["property.font-stretch"],
      "Declared widths keep their names; every other value emits UltraCondensed."⟩,
    ⟨``width_emit_injective, .backend, s, f, "L335-L359", ["property.font-stretch"], "Width emission is injective."⟩,
    ⟨``slant_emit_injective, .backend, s, f, "L361-L373", ["property.font-style"], "Slant emission is injective."⟩,
    ⟨``three_member_default, .backend, s, f, "L361-L373", [], "Three-member enums fall back to their first member."⟩,
    ⟨``typeface_lookup_iff, .backend, s, f, "L375-L423", [],
      "A font-manager lookup is emitted exactly when a non-empty family list exists."⟩,
    ⟨``colors_literal_cons_cons, .backend, s, f, "L435-L452", [], "Consecutive colours are separated by one separator."⟩,
    ⟨``emit_enum_injective, .backend, s, f, "L219-L231", [], "Every enum emitter is injective on declared members."⟩,
    ⟨``emit_enum_member, .backend, s, f, "L478-L492", [], "Declared members emit Type.Member."⟩,
    ⟨``emit_enum_out_of_range, .backend, s, f, "L478-L492", [], "Undeclared values emit the first member."⟩,
    ⟨``tile_mode_emit_injective, .backend, s, f, "L478-L492", [], "Tile mode emission is injective."⟩ ]

end SvgSkiaLean.Src.SvgCodeGenSkia.SkiaCSharpCodeGenConversionsGeneral
