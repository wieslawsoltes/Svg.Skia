import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/SvgAttributeCollection.cs — attribute storage and change notification

  * Attribute writes raise a change event (and invalidate computed styles) only when the value
    actually changes: units, booleans, ints, floats and view boxes compare by value; other value
    types always count as changes; reference types compare by identity.
  * Reading `fill`/`stroke` as a paint server returns its serialisation form.
  * Inherited `currentColor` paint servers are deep-copied per consumer, so a child that overrides
    `color` resolves its own colour (CSS Color 4 `currentcolor` inheritance).
  * Writing `text-decoration` drops the stale raw decoration value.
-/

namespace SvgSkiaLean.Src.SvgCustom.SvgAttributeStore

inductive V | unit (n : Int) | bool (b : Bool) | int (n : Int) | float (n : Int) | viewBox (n : Int) | enumV (n : Int) | ref (id : Nat)
  deriving DecidableEq

/-- `TryUnboxedCheck`: does a write count as a change? -/
def changed : V → V → Bool
  | .unit a, .unit b | .int a, .int b | .float a, .float b | .viewBox a, .viewBox b => a != b
  | .bool a, .bool b => a != b
  | .enumV _, _ => true
  | .ref a, .ref b => a != b
  | _, _ => true

theorem equal_unit_not_changed (n : Int) : changed (.unit n) (.unit n) = false := by simp [changed]
theorem other_value_types_always_change (a b : Int) : changed (.enumV a) (.enumV b) = true := rfl
theorem same_reference_not_changed (i : Nat) : changed (.ref i) (.ref i) = false := by simp [changed]
theorem unboxed_compare (a : Bool) : changed (.bool a) (.bool (!a)) = true := by cases a <;> rfl

/-- Indexer `set`: (stored, event raised). -/
def write (old : Option V) (new : V) : V × Bool :=
  match old with
  | none => (new, true)
  | some o => if changed o new then (new, true) else (o, false)

theorem first_write_raises (v : V) : write none v = (v, true) := rfl
theorem idempotent_write_silent (n : Int) : write (some (.int n)) (.int n) = (.int n, false) := by simp [write, changed]

/-- `IsValueType`. -/
def isValueType : V → Bool | .ref _ => false | _ => true
theorem reference_not_value_type (i : Nat) : isValueType (.ref i) = false := rfl

/-- `OnAttributeChanged` (both collections): computed styles are invalidated before notifying. -/
def onChanged (hasDocument : Bool) : List String := (if hasDocument then ["invalidate"] else []) ++ ["notify"]
theorem invalidate_before_notify : onChanged true = ["invalidate", "notify"] := rfl
theorem custom_invalidate_before_notify : (onChanged true).head? = some "invalidate" := rfl

/-- `SvgCustomAttributeCollection` setter: string values raise on change or insert. -/
def writeCustom (old : Option String) (new : String) : Bool :=
  match old with | none => true | some o => o != new
theorem same_custom_value_silent (s : String) : writeCustom (some s) s = false := by simp [writeCustom]

/-- `RemoveStaleRawTextDecoration`. -/
def afterWrite (name : String) (rawPresent : Bool) : Bool := if name = "text-decoration" then false else rawPresent
theorem text_decoration_drops_raw : afterWrite "text-decoration" true = false := by decide
theorem other_attribute_keeps_raw : afterWrite "fill" true = true := by decide

/-- `GetAttribute`: missing or null values give the default; fill/stroke paints are serialised. -/
def getAttr (stored : Option (Option Nat)) (default : Nat) (serialize : Nat → Nat) (isPaint : Bool) : Nat :=
  match stored with
  | some (some v) => if isPaint then serialize v else v
  | _ => default

theorem missing_attribute_default (d : Nat) (s : Nat → Nat) (p : Bool) : getAttr none d s p = d := rfl
theorem null_attribute_default (d : Nat) (s : Nat → Nat) (p : Bool) : getAttr (some none) d s p = d := rfl

/-- `CloneInheritedCurrentColorPaintServer`: only inherited `currentColor` is copied. -/
inductive Inh | currentColor (id : Nat) | other (id : Nat)
  deriving DecidableEq
def cloneInherited (fresh : Nat) : Inh → Inh
  | .currentColor _ => .currentColor fresh
  | v => v
theorem current_color_copied (i f : Nat) : cloneInherited f (.currentColor i) = .currentColor f := rfl
theorem other_paint_shared (i f : Nat) : cloneInherited f (.other i) = .other i := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SvgAttributeCollection"
  let f := "src/Svg.Custom/SvgAttributeCollection.cs"
  [ ⟨``missing_attribute_default, .impl, s, f, "L29-L44", [], "Missing attributes give the default."⟩,
    ⟨``null_attribute_default, .impl, s, f, "L29-L44", [], "Null attributes give the default."⟩,
    ⟨``current_color_copied, .impl, s, f, "L100-L111", ["property.color"], "Inherited currentColor is copied per consumer."⟩,
    ⟨``other_paint_shared, .perf, s, f, "L100-L111", [], "Other inherited paints are shared."⟩,
    ⟨``text_decoration_drops_raw, .impl, s, f, "L141-L147", [], "text-decoration writes drop the raw value."⟩,
    ⟨``other_attribute_keeps_raw, .impl, s, f, "L141-L147", [], "Other writes keep the raw value."⟩,
    ⟨``equal_unit_not_changed, .perf, s, f, "L149-L168", [], "Equal units are not changes."⟩,
    ⟨``other_value_types_always_change, .impl, s, f, "L149-L168", [], "Other value types always count as changes."⟩,
    ⟨``same_reference_not_changed, .impl, s, f, "L149-L168", [], "The same reference is not a change."⟩,
    ⟨``unboxed_compare, .impl, s, f, "L149-L168", [], "Booleans compare by value."⟩,
    ⟨``reference_not_value_type, .impl, s, f, "L175-L178", [], "References are not value types."⟩,
    ⟨``invalidate_before_notify, .impl, s, f, "L182-L188", [], "Changes invalidate computed styles first."⟩,
    ⟨``same_custom_value_silent, .perf, s, f, "L203-L217", [], "Rewriting the same custom value is silent."⟩,
    ⟨``custom_invalidate_before_notify, .impl, s, f, "L222-L228", [], "Custom changes invalidate computed styles first."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SvgAttributeStore
