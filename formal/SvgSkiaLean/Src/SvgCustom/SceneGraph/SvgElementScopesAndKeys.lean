import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/SceneGraph, Svg2 and Text — scopes, address keys, options and path ownership

  * `WithUseInstanceStyleScope` runs the factory with the `use` element as a temporary parent and
    restores the original parent afterwards, even when the factory throws.
  * Element addresses are child-index paths, keyed as indexes joined by `/` (empty for the root).
  * Setting `LoadOptions` stores a clone, and `null` resets it to the defaults.
  * Setting `textPath`'s `path` moves ownership from the old segment list to the new one and marks the path dirty.
-/

namespace SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementScopesAndKeys

/-- Temporary parent: the result is computed under the use element; the parent is then restored. -/
def withParent {α : Type} (original useEl : Nat) (factory : Nat → α) : α × Nat := (factory useEl, original)
theorem use_scope_restores_parent {α : Type} (o u : Nat) (f : Nat → α) : (withParent o u f).2 = o := rfl
theorem use_scope_runs_under_use {α : Type} (o u : Nat) (f : Nat → α) : (withParent o u f).1 = f u := rfl

/-- `CreateKey`. -/
def createKey (idx : List Nat) : String := "/".intercalate (idx.map toString)
theorem root_key_empty : createKey [] = "" := rfl
theorem nested_key_slashes : createKey [0, 12, 3] = "0/12/3" := by decide
theorem single_key_plain : createKey [7] = "7" := by decide

/-- `LoadOptions` setter: clone, or the defaults when null. -/
structure Opts where
  maxDepth : Nat
  deriving DecidableEq
def defaults : Opts := ⟨64⟩
def setOptions (v : Option Opts) : Opts := match v with | some o => { maxDepth := o.maxDepth } | none => defaults
theorem null_options_reset : setOptions none = defaults := rfl
theorem options_cloned (o : Opts) : setOptions (some o) = o := rfl

/-- `PathData` setter: (old owner cleared, new owner set, dirty). -/
structure PathSet where
  oldOwned : Bool
  newOwned : Bool
  dirty : Bool
  deriving DecidableEq
def setPath (hadOld hasNew : Bool) : PathSet := ⟨false && hadOld, hasNew, true⟩
theorem old_path_released (o n : Bool) : (setPath o n).oldOwned = false := rfl
theorem new_path_owned : (setPath true true).newOwned = true := rfl
theorem path_set_dirty (o n : Bool) : (setPath o n).dirty = true := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/SceneGraph"
  [ ⟨``use_scope_restores_parent, .impl, s, "src/Svg.Custom/SceneGraph/SvgElement.SceneGraphRuntime.cs", "L37-L41", ["struct.UseElement"], "use instance scopes restore the parent."⟩,
    ⟨``use_scope_runs_under_use, .impl, s, "src/Svg.Custom/SceneGraph/SvgElement.SceneGraphRuntime.cs", "L37-L41", [], "use instance scopes evaluate under the use element."⟩,
    ⟨``root_key_empty, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L106-L125", [], "The root address key is empty."⟩,
    ⟨``nested_key_slashes, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L106-L125", [], "Address keys join indexes with slashes."⟩,
    ⟨``single_key_plain, .impl, s, "src/Svg.Custom/SceneGraph/SvgElementAddress.cs", "L106-L125", [], "Single-index keys have no separator."⟩,
    ⟨``null_options_reset, .impl, s, "src/Svg.Custom/Svg2/SvgDocument.Svg2.cs", "L13-L13", [], "Null load options reset to defaults."⟩,
    ⟨``options_cloned, .impl, s, "src/Svg.Custom/Svg2/SvgDocument.Svg2.cs", "L13-L13", [], "Load options are stored as a clone."⟩,
    ⟨``old_path_released, .impl, s, "src/Svg.Custom/Text/SvgText2Properties.cs", "L190-L205", [], "The old textPath path loses its owner."⟩,
    ⟨``new_path_owned, .impl, s, "src/Svg.Custom/Text/SvgText2Properties.cs", "L190-L205", [], "The new textPath path is owned."⟩,
    ⟨``path_set_dirty, .impl, s, "src/Svg.Custom/Text/SvgText2Properties.cs", "L190-L205", [], "Setting the path marks it dirty."⟩ ]

end SvgSkiaLean.Src.SvgCustom.SceneGraph.SvgElementScopesAndKeys
