import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs — `SvgFontRegistry`

  Registration and lookup of SVG fonts: embedded `<font>`s, external `<font-face>` with
  `<font-face-uri>`, and CSS `@font-face { src: url(#id) }`; per-family entry lists in
  registration order; a glyph index where the first registration of a glyph wins; and
  `TryResolveGlyphName`, which searches the requested families in order and, inside a family,
  the first variant/style-compatible entry that has the glyph (SVG 1.1 §20.4, §20.8).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontRegistry

structure Entry where
  order : Nat
  compatible : Bool
  glyphs : List String
  deriving DecidableEq, Repr

/-- `TryResolveGlyphName` over the per-family entry lists of the requested families. -/
def resolveGlyphName (families : List (List Entry)) (name : String) : Option Entry :=
  families.findSome? (fun es => es.find? (fun e => e.compatible && e.glyphs.contains name))

/-- A resolved entry is compatible with the request and has the glyph. -/
theorem resolve_sound (fs : List (List Entry)) (n : String) (e : Entry) (h : resolveGlyphName fs n = some e) :
    e.compatible = true ∧ n ∈ e.glyphs := by
  unfold resolveGlyphName at h
  obtain ⟨es, _, hes⟩ := List.exists_of_findSome?_eq_some h
  have := List.find?_some hes
  simp at this; exact ⟨this.1, this.2⟩

/-- Earlier families win: if the first requested family can serve the glyph it is used. -/
theorem first_family_wins (es : List Entry) (rest : List (List Entry)) (n : String) (e : Entry)
    (h : es.find? (fun e => e.compatible && e.glyphs.contains n) = some e) :
    resolveGlyphName (es :: rest) n = some e := by
  simp only [resolveGlyphName, List.findSome?_cons]; rw [h]

/-- Families that cannot serve the glyph are skipped. -/
theorem skip_unusable_family (es : List Entry) (rest : List (List Entry)) (n : String)
    (h : es.find? (fun e => e.compatible && e.glyphs.contains n) = none) :
    resolveGlyphName (es :: rest) n = resolveGlyphName rest n := by
  simp only [resolveGlyphName, List.findSome?_cons]; rw [h]

/-- `TryGetEntries`: an unknown family yields no entries. -/
def entries (byFamily : List (String × List Entry)) (family : String) : Option (List Entry) :=
  (byFamily.find? (·.1 == family)).map (·.2)

theorem entries_unknown (byFamily : List (String × List Entry)) (f : String)
    (h : ∀ p ∈ byFamily, p.1 ≠ f) : entries byFamily f = none := by
  unfold entries
  rw [List.find?_eq_none.mpr (by intro p hp; simpa using h p hp)]; rfl

/-- `AddEntry` glyph index: the first registration of a glyph wins. -/
def addGlyph (index : List (Nat × Nat)) (glyph entry : Nat) : List (Nat × Nat) :=
  if index.any (·.1 == glyph) then index else index ++ [(glyph, entry)]

def lookup (index : List (Nat × Nat)) (g : Nat) : Option Nat := (index.find? (·.1 == g)).map (·.2)

theorem add_glyph_keeps_first (index : List (Nat × Nat)) (g e : Nat) (x : Nat)
    (h : lookup index g = some x) : lookup (addGlyph index g e) g = some x := by
  unfold addGlyph
  have : index.any (·.1 == g) = true := by
    unfold lookup at h
    cases hf : index.find? (·.1 == g) with
    | none => simp [hf] at h
    | some p => have := List.find?_some hf; exact List.any_eq_true.mpr ⟨p, List.mem_of_find?_eq_some hf, this⟩
  simp [this, h]

theorem add_glyph_new (index : List (Nat × Nat)) (g e : Nat) (h : lookup index g = none) :
    lookup (addGlyph index g e) g = some e := by
  have hf : index.find? (·.1 == g) = none := by
    unfold lookup at h; cases hq : index.find? (·.1 == g) <;> simp_all
  have hn : index.any (·.1 == g) = false := by
    rw [List.find?_eq_none] at hf
    simp only [List.any_eq_false]; intro p hp; simpa using hf p hp
  simp only [addGlyph, hn, Bool.false_eq_true, ite_false, lookup, List.find?_append, hf]
  simp

/-- `CanResolveSvgFontReference`: only references with a fragment can name an SVG font. -/
def canResolve (isAbsolute : Bool) (fragmentNonBlank : Bool) (hasHash : Bool) : Bool :=
  if isAbsolute then fragmentNonBlank else hasHash

theorem without_fragment_rejected : canResolve true false true = false ∧ canResolve false false false = false := by decide

/-- Blank text (only whitespace). -/
def blank (t : List Char) : Bool := t.all Char.isWhitespace

/-- `AddExternalFontFaces` family: the `font-face`'s own non-blank `font-family` wins over the
    referenced font's metrics face; with neither the face is skipped. -/
def externalFamily (declared metrics : Option (List Char)) : Option (List Char) :=
  let nonBlank (o : Option (List Char)) := o.bind fun t => if blank t then none else some t
  match nonBlank declared with
  | some d => some d
  | none => nonBlank metrics

theorem declared_family_wins (d : List Char) (m : Option (List Char)) (h : blank d = false) :
    externalFamily (some d) m = some d := by simp [externalFamily, h]

theorem external_family_nonblank (d m : Option (List Char)) (f : List Char) (h : externalFamily d m = some f) :
    blank f = false := by
  unfold externalFamily at h
  cases d with
  | none => cases m with
    | none => simp at h
    | some t => by_cases hb : blank t <;> simp_all
  | some t =>
    by_cases hb : blank t
    · simp [hb] at h; cases m with
      | none => simp at h
      | some u => by_cases hu : blank u <;> simp_all
    · simp [hb] at h; subst h; simpa using hb

/-- `AddEmbeddedFonts`: fonts without a metrics face or a non-blank family are skipped. -/
def embedded (fonts : List (Option (List Char))) : List (List Char) :=
  fonts.filterMap (fun f => f.bind fun fam => if blank fam then none else some fam)

theorem embedded_families_nonblank (fonts : List (Option (List Char))) : ∀ f ∈ embedded fonts, blank f = false := by
  intro f hf
  simp only [embedded, List.mem_filterMap] at hf
  obtain ⟨o, _, ho⟩ := hf
  cases o with
  | none => simp at ho
  | some fam => by_cases h : blank fam <;> simp_all

def isQuote (c : Char) : Bool := c == '"' || c == '\''

/-- `ParseCssFontFaces`: a face needs a `font-family` and a `src: url(...)`; quotes around the
    family are trimmed and a blank family is rejected. -/
def cssFace (family : Option (List Char)) (src : Option (List Char)) : Option (List Char) :=
  match family, src with
  | some f, some _ =>
    let t := ((f.dropWhile isQuote).reverse.dropWhile isQuote).reverse
    if t.isEmpty || blank t then none else some t
  | _, _ => none

theorem css_face_requires_src (f : Option (List Char)) : cssFace f none = none := by cases f <;> rfl

theorem css_face_vectors :
    cssFace (some "'Foo'".toList) (some "url(#f)".toList) = some "Foo".toList ∧
    cssFace (some "  ".toList) (some "url(#f)".toList) = none := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  [ ⟨``entries_unknown, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L29-L39", ["fonts.FontFaceElement"],
      "TryGetEntries yields nothing for an unregistered family."⟩,
    ⟨``resolve_sound, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L44-L72", ["fonts.GlyphSelectionRules"],
      "TryResolveGlyphName returns a compatible entry that has the glyph."⟩,
    ⟨``first_family_wins, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L44-L72", ["fonts.GlyphSelectionRules"],
      "Requested families are searched in order; the first that can serve the glyph wins."⟩,
    ⟨``embedded_families_nonblank, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L83-L101", ["fonts.FontElement"],
      "AddEmbeddedFonts registers only fonts with a metrics face and a non-blank family."⟩,
    ⟨``declared_family_wins, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L103-L136", ["fonts.FontFaceURIElement"],
      "AddExternalFontFaces: the font-face's own family wins over the referenced font's."⟩,
    ⟨``css_face_requires_src, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L138-L165", ["fonts.FontDescriptions"],
      "AddCssFontFaces only uses @font-face rules with a src."⟩,
    ⟨``without_fragment_rejected, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L167-L180", ["fonts.FontFaceURIElement"],
      "CanResolveSvgFontReference requires a fragment."⟩,
    ⟨``add_glyph_keeps_first, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L182-L199", ["fonts.GlyphElement"],
      "AddEntry: the first registration of a glyph wins."⟩,
    ⟨``add_glyph_new, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L182-L199", [],
      "AddEntry indexes glyphs not yet registered."⟩,
    ⟨``css_face_vectors, .impl, "Svg.SceneGraph/SvgFontTextRenderer", "src/Svg.SceneGraph/SvgFontTextRenderer.Part01.cs", "L201-L239", ["fonts.FontDescriptions"],
      "ParseCssFontFaces trims family quotes and rejects blank families."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontRegistry
