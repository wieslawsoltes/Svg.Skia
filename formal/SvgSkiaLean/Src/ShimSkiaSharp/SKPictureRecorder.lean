import SvgSkiaLean.Core.LawEntry

/-!
  # src/ShimSkiaSharp/SKPictureRecorder.cs — begin/end recording lifecycle.
-/

namespace SvgSkiaLean.Src.ShimSkiaSharp.SKPictureRecorder

/-- Recorder lifecycle: `BeginRecording` creates a fresh command list; `EndRecording` returns it and
    resets the recorder (subsequent `EndRecording` yields an empty picture). -/
structure Rec where
  active : Option (List Nat)

def begin (_r : Rec) : Rec := ⟨some []⟩
def record (r : Rec) (c : Nat) : Rec := ⟨r.active.map (· ++ [c])⟩
def finish (r : Rec) : List Nat × Rec := (r.active.getD [], ⟨none⟩)

theorem begin_record_end (cs : List Nat) (r : Rec) :
    (finish (cs.foldl record (begin r))).1 = cs := by
  suffices h : ∀ acc, (cs.foldl record ⟨some acc⟩).active = some (acc ++ cs) by
    simp [finish, begin, h]
  induction cs with
  | nil => intro acc; simp
  | cons c cs ih => intro acc; simp [record, ih]

theorem end_resets (r : Rec) : (finish (finish r).2).1 = [] := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "ShimSkiaSharp/SKPictureRecorder"
  [
    ⟨``begin_record_end, .impl, s, "src/ShimSkiaSharp/SKPictureRecorder.cs", "L14-L31", [],
      "EndRecording returns exactly the commands recorded since BeginRecording."⟩,
    ⟨``end_resets, .impl, s, "src/ShimSkiaSharp/SKPictureRecorder.cs", "L23-L31", [],
      "EndRecording resets the recorder."⟩ ]

end SvgSkiaLean.Src.ShimSkiaSharp.SKPictureRecorder
