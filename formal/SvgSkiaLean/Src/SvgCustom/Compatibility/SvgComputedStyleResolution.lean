import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Compatibility/SvgComputedStyle.cs — computed-value resolution (snapshot)

  CSS Cascade 4 §7 as implemented by `SvgComputedStyleSnapshot.ResolveProperty`: the element's own
  cascaded value (after trimming) — `inherit` takes the parent's computed value, `initial` the
  initial value, `unset` behaves as `inherit` for inherited properties and `initial` otherwise, a
  valid value is used as is — then the same for the `white-space` shorthand (expanded to the
  requested longhand), and finally inheritance or the initial value (SVG 1.1 §6.15). Values are
  computed once per element and property (`GetOrCreate`, `TryGetPropertyValue`).
-/

namespace SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleResolution

inductive Decl | absent | blank | inherit | initial | unset | value (v : String) (valid : Bool)
  deriving DecidableEq, Repr

structure Meta where
  initial : Option String
  inherited : Bool

/-- One declaration level: `some r` decides the value, `none` falls through. -/
def level (m : Meta) (parent : Option String) (expandShorthand : String → Option String) : Decl → Option (Option String)
  | .absent | .blank => none
  | .inherit => some parent
  | .initial => some m.initial
  | .unset => some (if m.inherited then parent else m.initial)
  | .value v valid => match expandShorthand v with
    | some l => some (some l)
    | none => if valid then some (some v) else none

/-- `ResolveProperty`: own declaration, shorthand declaration, then inheritance/initial value. -/
def resolve (m : Meta) (parent : Option String) (own shorthand : Decl) (expand : String → Option String) : Option String :=
  match level m parent (fun _ => none) own with
  | some r => r
  | none => match level m parent expand shorthand with
    | some r => r
    | none => if m.inherited then parent else m.initial

/-- `ResolveInheritedProperty`: the parent's value, or the initial value at the root. -/
def inheritedValue (m : Meta) (parent : Option (Option String)) : Option String :=
  match parent with | some p => p | none => m.initial

theorem inherit_uses_parent (m : Meta) (p : Option String) (s : Decl) (e : String → Option String) :
    resolve m p .inherit s e = p := rfl

theorem initial_keyword (m : Meta) (p : Option String) (s : Decl) (e : String → Option String) :
    resolve m p .initial s e = m.initial := rfl

theorem unset_inherited (m : Meta) (h : m.inherited = true) (p : Option String) (s : Decl) (e : String → Option String) :
    resolve m p .unset s e = p := by simp [resolve, level, h]

theorem unset_not_inherited (m : Meta) (h : m.inherited = false) (p : Option String) (s : Decl) (e : String → Option String) :
    resolve m p .unset s e = m.initial := by simp [resolve, level, h]

theorem valid_own_value (m : Meta) (p : Option String) (v : String) (s : Decl) (e : String → Option String) :
    resolve m p (.value v true) s e = some v := rfl

theorem invalid_own_falls_to_shorthand (m : Meta) (p : Option String) (v w : String) (e : String → Option String) :
    resolve m p (.value v false) (.value w true) e = (match e w with | some l => some l | none => some w) := by
  simp [resolve, level]; cases e w <;> rfl

theorem shorthand_expands (m : Meta) (p : Option String) (w l : String) (e : String → Option String) (h : e w = some l) :
    resolve m p .absent (.value w false) e = some l := by simp [resolve, level, h]

theorem undeclared_inherited (m : Meta) (h : m.inherited = true) (p : Option String) (e : String → Option String) :
    resolve m p .absent .absent e = p := by simp [resolve, level, h]

theorem undeclared_not_inherited (m : Meta) (h : m.inherited = false) (p : Option String) (e : String → Option String) :
    resolve m p .blank .absent e = m.initial := by simp [resolve, level, h]

theorem root_inherits_initial (m : Meta) : inheritedValue m none = m.initial := rfl

/-- `Normalize`: values are trimmed, `null` becomes empty (modelled on char lists). -/
def normalize (v : Option (List Char)) : List Char := ((v.getD []).dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace |>.reverse

theorem null_normalizes_empty : normalize none = [] := rfl

theorem normalize_trims : normalize (some "  red ".toList) = "red".toList := by decide

/-! ## Typed getters -/

/-- `TryGetPaintOrder` / `TryGetIsolation` / `TryGetMixBlendMode`: no computed value or an
    unparsable one yields the default and `false`. -/
def typed {T : Type} (dflt : T) (value : Option String) (parse : String → Option T) : Bool × T :=
  match value.bind parse with | some t => (true, t) | none => (false, dflt)

theorem typed_absent {T : Type} (d : T) (p : String → Option T) : typed d none p = (false, d) := rfl

theorem typed_unparsable {T : Type} (d : T) (v : String) (p : String → Option T) (h : p v = none) :
    typed d (some v) p = (false, d) := by simp [typed, h]

theorem isolation_absent {T : Type} (d : T) (p : String → Option T) : (typed d none p).1 = false := rfl

theorem blend_unparsable_default {T : Type} (d : T) (v : String) (p : String → Option T) (h : p v = none) :
    (typed d (some v) p).2 = d := by simp [typed, h]

/-- `GetPropertyValueOrDefault` / `GetPropertyValueOrNull`. -/
def orDefault (value : Option String) (d : String) : String := value.getD d

theorem or_default_missing (d : String) : orDefault none d = d := rfl

/-- `GetPropertyValueOrNull`: a missing value stays missing. -/
def orNull (value : Option String) : Option String := value

theorem or_null_missing : orNull none = none := rfl

/-- `TryGetWhiteSpace`: non-initial longhands win over the shorthand value; with neither, fail. -/
def whiteSpace (longhandsNonInitial : Bool) (longhands : Option Nat) (shorthand : Option (Option Nat)) (anyLonghand : Bool) : Option Nat :=
  match (if longhandsNonInitial then longhands else none) with
  | some w => some w
  | none => match shorthand with
    | some r => r
    | none => if anyLonghand then longhands else none

theorem longhands_win (w : Nat) (s : Option (Option Nat)) (a : Bool) : whiteSpace true (some w) s a = some w := rfl

theorem nothing_declared_no_white_space (l : Option Nat) : whiteSpace false l none false = none := rfl

/-! ## Caches -/

/-- `GetOrCreate` / `TryGetPropertyValue`: memoised per key, so repeated queries agree. -/
def memo {K V : Type} [DecidableEq K] (cache : List (K × V)) (k : K) (f : K → V) : V × List (K × V) :=
  match cache.lookup k with | some v => (v, cache) | none => (f k, (k, f k) :: cache)

theorem memo_repeat {K V : Type} [DecidableEq K] (c : List (K × V)) (k : K) (f g : K → V) :
    (memo (memo c k f).2 k g).1 = (memo c k f).1 := by
  unfold memo; cases h : c.lookup k <;> simp [h, List.lookup]

theorem memo_first {K V : Type} [DecidableEq K] (k : K) (f : K → V) : (memo [] k f).1 = f k := rfl

/-- `TryResolveShorthandLonghand`: only the `white-space` shorthand expands, and only to its three longhands. -/
inductive Longhand | collapse | wrapMode | trim | other
  deriving DecidableEq, Repr

def expandWhiteSpace (isWhiteSpaceShorthand : Bool) (parsed : Option (String × String × String)) : Longhand → Option String
  | l => if !isWhiteSpaceShorthand then none else parsed.bind fun (c, w, t) =>
    match l with | .collapse => some c | .wrapMode => some w | .trim => some t | .other => none

theorem other_shorthands_not_expanded (p : Option (String × String × String)) (l : Longhand) : expandWhiteSpace false p l = none := rfl

theorem unrelated_longhand_not_expanded (p : Option (String × String × String)) : expandWhiteSpace true p .other = none := by
  cases p <;> rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgComputedStyle"
  let f := "src/Svg.Custom/Compatibility/SvgComputedStyle.cs"
  [ ⟨``memo_first, .perf, s, f, "L42-L51", [], "Snapshots are created once per element."⟩,
    ⟨``memo_repeat, .perf, s, f, "L227-L244", [], "Computed values are resolved once per property."⟩,
    ⟨``typed_absent, .impl, s, f, "L81-L92", [], "Missing computed values report false."⟩,
    ⟨``typed_unparsable, .impl, s, f, "L94-L103", [], "Unparsable paint-order falls back to normal."⟩,
    ⟨``longhands_win, .impl, s, f, "L105-L143", ["text.WhiteSpace"], "Non-initial white-space longhands win."⟩,
    ⟨``nothing_declared_no_white_space, .impl, s, f, "L105-L143", [], "Without declarations there is no white-space value."⟩,
    ⟨``isolation_absent, .impl, s, f, "L195-L204", [], "Missing isolation reports auto."⟩,
    ⟨``blend_unparsable_default, .impl, s, f, "L206-L215", [], "Unparsable mix-blend-mode reports normal."⟩,
    ⟨``or_default_missing, .impl, s, f, "L217-L220", [], "Missing values use the supplied default."⟩,
    ⟨``or_null_missing, .impl, s, f, "L222-L225", [], "Missing values read as null."⟩,
    ⟨``inherit_uses_parent, .impl, s, f, "L246-L309", ["styling.Inheritance"], "inherit takes the parent's computed value."⟩,
    ⟨``initial_keyword, .impl, s, f, "L246-L309", [], "initial takes the initial value."⟩,
    ⟨``unset_inherited, .impl, s, f, "L246-L309", ["styling.Inheritance"], "unset inherits inherited properties."⟩,
    ⟨``unset_not_inherited, .impl, s, f, "L246-L309", [], "unset resets non-inherited properties."⟩,
    ⟨``valid_own_value, .impl, s, f, "L246-L309", [], "A valid own value is used."⟩,
    ⟨``invalid_own_falls_to_shorthand, .impl, s, f, "L246-L309", [], "Invalid own values fall back to the shorthand."⟩,
    ⟨``shorthand_expands, .impl, s, f, "L246-L309", [], "Shorthands provide their longhands."⟩,
    ⟨``undeclared_inherited, .impl, s, f, "L246-L309", ["styling.Inheritance"], "Undeclared inherited properties inherit."⟩,
    ⟨``undeclared_not_inherited, .impl, s, f, "L246-L309", [], "Undeclared other properties take the initial value."⟩,
    ⟨``root_inherits_initial, .impl, s, f, "L311-L317", ["styling.Inheritance"], "The root inherits initial values."⟩,
    ⟨``normalize_trims, .impl, s, f, "L319-L322", [], "Declared values are trimmed."⟩,
    ⟨``other_shorthands_not_expanded, .impl, s, f, "L324-L360", [], "Only white-space is expanded."⟩,
    ⟨``unrelated_longhand_not_expanded, .impl, s, f, "L324-L360", [], "Only its three longhands are expanded."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Compatibility.SvgComputedStyleResolution
