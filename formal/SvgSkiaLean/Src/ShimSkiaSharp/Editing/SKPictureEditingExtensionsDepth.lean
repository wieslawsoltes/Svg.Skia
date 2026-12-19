import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/Editing/SKPictureEditingExtensions.cs — quantified laws (#612)
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPictureEditingExtensionsDepth

/-- Canvas commands as seen by the paint/path editors (`P` paints, `Q` paths). -/
inductive Cmd (P Q : Type) where
  | drawImage (paint : Option P)
  | drawPath (path : Option Q) (paint : Option P)
  | positionedText (paint : Option P)
  | textBlob (paint : Option P)
  | text (paint : Option P)
  | textOnPath (path : Option Q) (paint : Option P)
  | saveLayer (paint : Option P)
  | other

/-- `TryGetPaint`: `some paint` for the seven paint-carrying commands, `none` otherwise. -/
def tryGetPaint {P Q : Type} : Cmd P Q → Option (Option P)
  | .drawImage p | .drawPath _ p | .positionedText p | .textBlob p | .text p
  | .textOnPath _ p | .saveLayer p => some p
  | .other => none

/-- `ReplacePaint`. -/
def replacePaint {P Q : Type} (c : Cmd P Q) (p : Option P) : Cmd P Q :=
  match c with
  | .drawImage _ => .drawImage p
  | .drawPath q _ => .drawPath q p
  | .positionedText _ => .positionedText p
  | .textBlob _ => .textBlob p
  | .text _ => .text p
  | .textOnPath q _ => .textOnPath q p
  | .saveLayer _ => .saveLayer p
  | .other => .other

theorem get_after_replace_paint {P Q : Type} (c : Cmd P Q) (p : Option P) (h : tryGetPaint c ≠ none) :
    tryGetPaint (replacePaint c p) = some p := by
  cases c <;> simp_all [tryGetPaint, replacePaint]

theorem replace_paint_paintless_noop {P Q : Type} (c : Cmd P Q) (p : Option P) (h : tryGetPaint c = none) :
    replacePaint c p = c := by
  cases c <;> simp_all [tryGetPaint, replacePaint]

/-- `TryGetPath`: only `DrawPath` and `DrawTextOnPath` carry a path. -/
def tryGetPath {P Q : Type} : Cmd P Q → Option (Option Q)
  | .drawPath q _ | .textOnPath q _ => some q
  | _ => none

/-- `ReplacePath`. -/
def replacePath {P Q : Type} (c : Cmd P Q) (q : Option Q) : Cmd P Q :=
  match c with
  | .drawPath _ p => .drawPath q p
  | .textOnPath _ p => .textOnPath q p
  | c => c

theorem get_after_replace_path {P Q : Type} (c : Cmd P Q) (q : Option Q) (h : tryGetPath c ≠ none) :
    tryGetPath (replacePath c q) = some q ∧ tryGetPaint (replacePath c q) = tryGetPaint c := by
  cases c <;> simp_all [tryGetPath, replacePath, tryGetPaint]

theorem replace_path_pathless_noop {P Q : Type} (c : Cmd P Q) (q : Option Q) (h : tryGetPath c = none) :
    replacePath c q = c := by
  cases c <;> simp_all [tryGetPath, replacePath]

/-- `ReplaceCommands`: null arguments are rejected; otherwise the walk starts with the root picture
    already marked visited. -/
def replaceCommands {α β : Type} (picture : Option α) (replace : Option β) : Except String (List α) :=
  match picture, replace with
  | none, _ => .error "picture"
  | _, none => .error "replace"
  | some p, some _ => .ok [p]

theorem replace_commands_validates {α β : Type} (p : Option α) (f : Option β) :
    (p = none → replaceCommands p f = .error "picture") ∧
    (∀ x, p = some x → f = none → replaceCommands p f = .error "replace") ∧
    (∀ x g, p = some x → f = some g → replaceCommands p f = .ok [x]) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h; subst h; rfl
  · intro x h1 h2; subst h1; subst h2; rfl
  · intro x g h1 h2; subst h1; subst h2; rfl

/-- `UpdatePathsRecursive` over the path ids of a command list: a matching path is updated only the
    first time it is seen (`visited.Add`). -/
def updated (pred : Nat → Bool) : List Nat → List (Option Nat) → List Nat
  | _, [] => []
  | v, none :: cs => updated pred v cs
  | v, some p :: cs => if pred p && !(v.contains p) then p :: updated pred (p :: v) cs else updated pred v cs

theorem updated_fresh (pred : Nat → Bool) (cs : List (Option Nat)) :
    ∀ v x, x ∈ updated pred v cs → x ∉ v ∧ pred x = true := by
  induction cs with
  | nil => intro v x h; simp [updated] at h
  | cons c cs ih =>
      intro v x h
      cases c with
      | none => exact ih v x (by simpa [updated] using h)
      | some p =>
          simp only [updated] at h
          split at h
          · rename_i hp
            simp only [Bool.and_eq_true, Bool.not_eq_true'] at hp
            have hnot : p ∉ v := by
              intro hm; have := List.contains_iff_mem.mpr hm; simp_all
            rcases List.mem_cons.mp h with rfl | h
            · exact ⟨hnot, hp.1⟩
            · have := ih (p :: v) x h
              exact ⟨fun hx => this.1 (List.mem_cons_of_mem _ hx), this.2⟩
          · exact ih v x h

/-- Each path is updated at most once, and only paths that match the predicate. -/
theorem updated_nodup (pred : Nat → Bool) (cs : List (Option Nat)) :
    ∀ v, (updated pred v cs).Nodup := by
  induction cs with
  | nil => intro v; simp [updated]
  | cons c cs ih =>
      intro v
      cases c with
      | none => simpa [updated] using ih v
      | some p =>
          simp only [updated]
          split
          · refine List.nodup_cons.mpr ⟨fun hp => ?_, ih (p :: v)⟩
            exact (updated_fresh pred cs (p :: v) p hp).1 (List.mem_cons_self ..)
          · exact ih v

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/Editing/SKPictureEditingExtensions"
  let f := "src/ShimSkiaSharp/Editing/SKPictureEditingExtensions.cs"
  [ ⟨``replace_commands_validates, .impl, s, f, "L66-L80", [], "ReplaceCommands rejects null arguments and starts with the root picture visited."⟩,
    ⟨``updated_nodup, .impl, s, f, "L272-L361", [], "UpdatePathsRecursive updates each matching path at most once."⟩,
    ⟨``updated_fresh, .impl, s, f, "L272-L361", [], "Only predicate-matching paths not yet visited are updated."⟩,
    ⟨``get_after_replace_paint, .impl, s, f, "L363-L392", [], "Replacing the paint of a paint-carrying command makes TryGetPaint return it."⟩,
    ⟨``replace_paint_paintless_noop, .impl, s, f, "L394-L407", [], "ReplacePaint leaves commands without a paint unchanged."⟩,
    ⟨``get_after_replace_path, .impl, s, f, "L409-L423", [], "Replacing a path is read back and keeps the command's paint."⟩,
    ⟨``replace_path_pathless_noop, .impl, s, f, "L425-L433", [], "ReplacePath leaves commands without a path unchanged."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.Editing.SKPictureEditingExtensionsDepth
