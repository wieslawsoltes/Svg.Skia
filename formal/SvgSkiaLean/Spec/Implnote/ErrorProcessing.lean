import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §F.2 Error processing

  When a document is in error:
  * it is rendered up to, but not including, the first element with an error;
  * animations stop at the moment the error is encountered and the presentation shows the
    animated state at that moment;
  * a highly perceivable error indication is given.
  Error processing happens only when the presentation is updated, and never while redraw is
  suspended (`suspendRedraw`), so transient script-induced errors between updates are ignored.
-/

namespace SvgSkiaLean.Spec.Implnote.ErrorProcessing

structure Elem where
  id : Nat
  hasError : Bool
  deriving DecidableEq, Repr

/-- Elements rendered: up to but not including the first erroneous one. -/
def renderUpToError (els : List Elem) : List Elem := els.takeWhile (!·.hasError)

theorem render_prefix (els : List Elem) :
    (∃ rest, els = renderUpToError els ++ rest) ∧ ∀ e ∈ renderUpToError els, e.hasError = false := by
  refine ⟨⟨els.dropWhile (!·.hasError), (List.takeWhile_append_dropWhile).symm⟩, fun e he => ?_⟩
  induction els with
  | nil => simp [renderUpToError] at he
  | cons x xs ih =>
    unfold renderUpToError at he ih
    cases hx : x.hasError
    · simp only [List.takeWhile_cons, hx, Bool.not_false, ite_true, List.mem_cons] at he
      rcases he with rfl | he
      · exact hx
      · exact ih he
    · simp [hx] at he

theorem render_maximal (els : List Elem) (e : Elem) (rest : List Elem)
    (h : els.dropWhile (!·.hasError) = e :: rest) : e.hasError = true := by
  induction els with
  | nil => simp at h
  | cons x xs ih =>
    cases hx : x.hasError
    · simp only [List.dropWhile_cons, hx, Bool.not_false, ite_true] at h; exact ih h
    · simp only [List.dropWhile_cons, hx, Bool.not_true] at h
      simp at h; rw [← h.1]; exact hx

theorem render_first_error (pre post : List Elem) (e : Elem) (hpre : ∀ x ∈ pre, x.hasError = false)
    (he : e.hasError = true) : renderUpToError (pre ++ e :: post) = pre := by
  unfold renderUpToError
  rw [List.takeWhile_append_of_pos (by simpa using hpre)]
  simp [he]

structure Presentation where
  rendered : List Elem
  animTime : Rat
  errorIndicator : Bool
  deriving DecidableEq, Repr

/-- Presentation at document time `t`; `errAt` is when (if ever) the error was encountered. -/
def present (els : List Elem) (errAt : Option Rat) (t : Rat) : Presentation :=
  match errAt with
  | none => ⟨els, t, false⟩
  | some te => ⟨renderUpToError els, if t ≤ te then t else te, true⟩

theorem error_presentation (els : List Elem) (te t : Rat) (ht : te ≤ t) :
    present els (some te) t = ⟨renderUpToError els, te, true⟩ ∧
    (present els (some te) t).errorIndicator = true ∧
    (present els none t).errorIndicator = false := by
  refine ⟨?_, rfl, rfl⟩
  simp only [present]
  by_cases h : t ≤ te
  · have : t = te := by grind
    subst this; simp
  · simp [h]

theorem animations_frozen_at_error (els : List Elem) (te t1 t2 : Rat) (h1 : te ≤ t1) (h2 : te ≤ t2) :
    present els (some te) t1 = present els (some te) t2 := by
  rw [(error_presentation els te t1 h1).1, (error_presentation els te t2 h2).1]

/-- One step of document evolution under scripting. -/
structure Step where
  inError : Bool
  presentationUpdate : Bool
  redrawSuspended : Bool
  deriving DecidableEq, Repr

def errorProcessed (s : Step) : Bool := s.inError && s.presentationUpdate && !s.redrawSuspended

def errorTriggered (trace : List Step) : Bool := trace.any errorProcessed

theorem error_processing_only_at_updates (trace : List Step) (h : errorTriggered trace = true) :
    ∃ s ∈ trace, s.inError = true ∧ s.presentationUpdate = true ∧ s.redrawSuspended = false := by
  simp only [errorTriggered, List.any_eq_true, errorProcessed, Bool.and_eq_true, Bool.not_eq_true'] at h
  obtain ⟨s, hs, ⟨⟨a, b⟩, c⟩⟩ := h
  exact ⟨s, hs, a, b, c⟩

theorem transient_and_suspended_errors_ignored :
    errorTriggered [⟨true, false, false⟩, ⟨false, true, false⟩] = false ∧
    errorTriggered [⟨true, true, true⟩, ⟨false, true, false⟩] = false ∧
    errorTriggered [⟨true, true, false⟩] = true := by decide

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Implnote"
  let a := "spec:implnote.html#ErrorProcessing"
  [ ⟨``render_prefix, .spec, s, a, "-", ["implnote.ErrorProcessing#1", "implnote.ErrorProcessing#2"],
      "The rendered elements are an error-free prefix of the document."⟩,
    ⟨``render_maximal, .spec, s, a, "-", ["implnote.ErrorProcessing#2"],
      "Rendering stops exactly at the first element that has an error."⟩,
    ⟨``render_first_error, .spec, s, a, "-", ["implnote.ErrorProcessing#2"],
      "Everything before the first error is rendered, nothing from it on."⟩,
    ⟨``error_presentation, .spec, s, a, "-",
      ["implnote.ErrorProcessing#1", "implnote.ErrorProcessing#3", "implnote.ErrorProcessing#4"],
      "In error: prefix rendering, animation state at the error time, perceivable indication."⟩,
    ⟨``animations_frozen_at_error, .spec, s, a, "-", ["implnote.ErrorProcessing#3"],
      "After an error the presentation no longer changes with time."⟩,
    ⟨``error_processing_only_at_updates, .spec, s, a, "-",
      ["implnote.ErrorProcessing#5", "implnote.ErrorProcessing#6"],
      "Error processing happens only at unsuspended presentation updates."⟩,
    ⟨``transient_and_suspended_errors_ignored, .spec, s, a, "-",
      ["implnote.ErrorProcessing#5", "implnote.ErrorProcessing#6"],
      "Errors between updates or while redraw is suspended do not trigger error processing."⟩ ]

end SvgSkiaLean.Spec.Implnote.ErrorProcessing
