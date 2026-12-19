import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs — quantified laws

  Broken-image placeholders and marker vertex extraction. Vertices are `(point, startsSubpath)`;
  tangents do not influence which vertices exist, so they are abstracted away. Coordinates are
  integral in the model (`AreSamePoint` is exact equality).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart05Depth

inductive PlaceholderCmd | fillBackground | strokeBorder | strokeDiagonals
  deriving DecidableEq

/-- `CreateBrokenImagePlaceholderModel` over the destination size. -/
def brokenImagePlaceholder (w h : Int) : Option (List PlaceholderCmd) :=
  if w ≤ 0 ∨ h ≤ 0 then none
  else
    let cmds := [PlaceholderCmd.fillBackground, .strokeBorder, .strokeDiagonals]
    if cmds.isEmpty then none else some cmds

/-- A placeholder exists exactly for a non-empty destination, and paints the background before
    the border and the diagonals. -/
theorem broken_image_placeholder_iff (w h : Int) :
    (brokenImagePlaceholder w h).isSome = true ↔ 0 < w ∧ 0 < h ∧
      brokenImagePlaceholder w h = some [.fillBackground, .strokeBorder, .strokeDiagonals] := by
  unfold brokenImagePlaceholder
  by_cases hw : w ≤ 0 <;> by_cases hh : h ≤ 0 <;> simp [hw, hh] <;> omega

abbrev P := Int × Int
abbrev V := P × Bool

/-- `AddMarkerSegment` (vertex part). -/
def addSeg (vs : List V) (s e : P) : List V :=
  (if vs.getLast?.map (·.1) = some s then vs else vs ++ [(s, true)]) ++ [(e, false)]

/-- `AddCloseMarkerSegment` (vertex part). -/
def addClose (vs : List V) (cur start : P) : List V :=
  if vs = [] then vs else if cur = start then vs else vs ++ [(start, false)]

structure St where
  vs : List V
  cur : P
  start : P
  haveCurrent : Bool

def segStep (st : St) (e : P) : St := { st with vs := addSeg st.vs st.cur e, cur := e }

/-- `AppendPolyMarkerVertices`. -/
def appendPoly (st : St) (pts : List P) (close : Bool) : St :=
  match pts with
  | [] => st
  | p :: ps =>
    let st2 := ps.foldl segStep { vs := st.vs ++ [(p, true)], cur := p, start := p, haveCurrent := true }
    if close then { st2 with vs := addClose st2.vs st2.cur st2.start, cur := st2.start } else st2

/-- Path commands; line/quad/cubic/arc segments contribute the same vertices (`seg end`). -/
inductive Cmd | moveTo (p : P) | seg (e : P) | close | poly (pts : List P) (close : Bool)

def step (st : St) : Cmd → St
  | .moveTo p => { vs := st.vs ++ [(p, true)], cur := p, start := p, haveCurrent := true }
  | .seg e => if st.haveCurrent then segStep st e else st
  | .close => if st.haveCurrent then { st with vs := addClose st.vs st.cur st.start, cur := st.start } else st
  | .poly pts c => appendPoly st pts c

def init : St := { vs := [], cur := (0, 0), start := (0, 0), haveCurrent := false }

/-- `CreateMarkerVertices`. -/
def markerVertices (cmds : List Cmd) : List V := (cmds.foldl step init).vs

theorem add_seg_prefix (vs : List V) (s e : P) : vs <+: addSeg vs s e := by
  unfold addSeg; split
  · exact List.prefix_append _ _
  · rw [List.append_assoc]; exact List.prefix_append _ _

theorem add_close_prefix (vs : List V) (c s : P) : vs <+: addClose vs c s := by
  unfold addClose; split
  · exact List.prefix_refl _
  · split
    · exact List.prefix_refl _
    · exact List.prefix_append _ _

theorem foldl_seg_prefix (ps : List P) (st : St) : st.vs <+: (ps.foldl segStep st).vs := by
  induction ps generalizing st with
  | nil => exact List.prefix_refl _
  | cons p ps ih =>
    simp only [List.foldl_cons]
    exact (add_seg_prefix st.vs st.cur p).trans (ih (segStep st p))

theorem step_prefix (st : St) (c : Cmd) : st.vs <+: (step st c).vs := by
  cases c with
  | moveTo p => exact List.prefix_append _ _
  | seg e => simp only [step]; split
             · exact add_seg_prefix _ _ _
             · exact List.prefix_refl _
  | close => simp only [step]; split
             · exact add_close_prefix _ _ _
             · exact List.prefix_refl _
  | poly pts c =>
    simp only [step, appendPoly]
    split
    · exact List.prefix_refl _
    · rename_i q qs
      have h1 := (List.prefix_append st.vs [(q, true)]).trans
        (foldl_seg_prefix qs { vs := st.vs ++ [(q, true)], cur := q, start := q, haveCurrent := true })
      split
      · exact h1.trans (add_close_prefix _ _ _)
      · exact h1

theorem foldl_step_prefix (cmds : List Cmd) (st : St) : st.vs <+: (cmds.foldl step st).vs := by
  induction cmds generalizing st with
  | nil => exact List.prefix_refl _
  | cons c cs ih => exact (step_prefix st c).trans (ih _)

def isSegOrClose : Cmd → Bool
  | .seg _ | .close => true
  | _ => false

theorem foldl_no_current (cmds : List Cmd) (h : ∀ c ∈ cmds, isSegOrClose c = true) :
    cmds.foldl step init = init := by
  induction cmds with
  | nil => rfl
  | cons c cs ih =>
    cases c with
    | seg e => simpa [step, init] using ih (fun x hx => h x (by simp [hx]))
    | close => simpa [step, init] using ih (fun x hx => h x (by simp [hx]))
    | moveTo p => simp [isSegOrClose] at h
    | poly pts cl => simp [isSegOrClose] at h

/-- Segments and closes before any current point produce no vertices; a path starting with
    `moveTo p` has `p` as its first vertex, starting a subpath; later commands only append. -/
theorem marker_vertices_need_current_point (cmds : List Cmd) (p : P) :
    ((∀ c ∈ cmds, isSegOrClose c = true) → markerVertices cmds = []) ∧
    (markerVertices (.moveTo p :: cmds)).head? = some (p, true) ∧
    (∀ c, markerVertices cmds <+: markerVertices (cmds ++ [c])) := by
  refine ⟨fun h => by rw [markerVertices, foldl_no_current cmds h]; rfl, ?_, ?_⟩
  · have := foldl_step_prefix cmds (step init (.moveTo p))
    simp only [markerVertices, List.foldl_cons]
    obtain ⟨t, ht⟩ := this
    rw [← ht]; simp [step, init]
  · intro c
    simp only [markerVertices, List.foldl_append, List.foldl_cons, List.foldl_nil]
    exact step_prefix _ c

/-- `AppendRectMarkerVertices` over `(left, top, right, bottom)`. -/
def appendRect (st : St) (l t r b : Int) : St :=
  if r - l ≤ 0 ∨ b - t ≤ 0 then st else appendPoly st [(l, t), (r, t), (r, b), (l, b)] true

/-- A degenerate rectangle adds nothing; a proper one adds its four corners clockwise from the
    top-left (starting a subpath) and closes back to the top-left. -/
theorem append_rect_vertices (st : St) (l t r b : Int) :
    (r - l ≤ 0 ∨ b - t ≤ 0 → appendRect st l t r b = st) ∧
    (0 < r - l → 0 < b - t → (appendRect st l t r b).vs =
      st.vs ++ [((l, t), true), ((r, t), false), ((r, b), false), ((l, b), false), ((l, t), false)]) := by
  refine ⟨fun h => by simp [appendRect, h], fun hw hh => ?_⟩
  have h1 : ¬(r - l ≤ 0 ∨ b - t ≤ 0) := by omega
  have hb : b ≠ t := by omega
  have hr : l ≠ r := by omega
  simp [appendRect, h1, appendPoly, segStep, addSeg, addClose, hb]

/-- `AppendRoundRectMarkerVertices`: radii clamped to half the size (integral model). -/
def appendRoundRect (st : St) (l t r b rx ry : Int) : St :=
  if r - l ≤ 0 ∨ b - t ≤ 0 then st else
  let rx' := min (rx.natAbs : Int) ((r - l) / 2)
  let ry' := min (ry.natAbs : Int) ((b - t) / 2)
  if rx' ≤ 0 ∨ ry' ≤ 0 then appendRect st l t r b else
  let s : P := (l + rx', t)
  let st1 : St := { vs := st.vs ++ [(s, true)], cur := s, start := s, haveCurrent := true }
  [(r - rx', t), (r, t + ry'), (r, b - ry'), (r - rx', b), (l + rx', b), (l, b - ry'), (l, t + ry'), s].foldl segStep st1

theorem foldl_seg_chain (ps : List P) (st : St) (h : st.vs.getLast?.map (·.1) = some st.cur) :
    (ps.foldl segStep st).vs = st.vs ++ ps.map (fun p => (p, false)) := by
  induction ps generalizing st with
  | nil => simp
  | cons p ps ih =>
    simp only [List.foldl_cons, List.map_cons]
    rw [ih (segStep st p) (by simp [segStep, addSeg, h])]
    simp [segStep, addSeg, h]

/-- A rounded rectangle with a zero radius is the plain rectangle; with positive clamped radii
    it adds one subpath of nine vertices that ends where it started. -/
theorem append_round_rect_vertices (st : St) (l t r b rx ry : Int) :
    (r - l ≤ 0 ∨ b - t ≤ 0 → appendRoundRect st l t r b rx ry = st) ∧
    (rx = 0 → appendRoundRect st l t r b rx ry = appendRect st l t r b) ∧
    (∃ tail : List V, (appendRoundRect st l t r b rx ry).vs = st.vs ++ tail ∧
      (tail = [] ∨ tail.length = 5 ∨ (tail.length = 9 ∧ tail.head?.map (·.1) = tail.getLast?.map (·.1)))) := by
  refine ⟨fun h => by simp [appendRoundRect, h], fun h => ?_, ?_⟩
  · subst h
    unfold appendRoundRect
    split
    · rename_i h; simp [appendRect, h]
    · have : min ((0 : Int).natAbs : Int) ((r - l) / 2) ≤ 0 := by simp; omega
      simp only [this, true_or, ↓reduceIte]
  · unfold appendRoundRect
    dsimp only
    split
    · exact ⟨[], by simp, Or.inl rfl⟩
    · split
      · rename_i h0 _
        by_cases hd : 0 < r - l ∧ 0 < b - t
        · exact ⟨_, (append_rect_vertices st l t r b).2 hd.1 hd.2, Or.inr (Or.inl rfl)⟩
        · exact absurd (by omega) h0
      · generalize min (↑rx.natAbs : Int) ((r - l) / 2) = a
        generalize min (↑ry.natAbs : Int) ((b - t) / 2) = c
        rw [foldl_seg_chain _ _ (by simp)]
        exact ⟨((l + a, t), true) :: List.map (fun p => (p, false)) [(r - a, t), (r, t + c), (r, b - c),
          (r - a, b), (l + a, b), (l, b - c), (l, t + c), (l + a, t)], by simp, Or.inr (Or.inr ⟨rfl, rfl⟩)⟩

/-- `AppendOvalMarkerVertices`: start at the right-most point and visit the quadrant ends. -/
def appendOval (st : St) (l t r b : Int) : St :=
  if r - l ≤ 0 ∨ b - t ≤ 0 then st else
  let cx := (l + r) / 2
  let cy := (t + b) / 2
  let rx := (r - l) / 2
  let ry := (b - t) / 2
  let s : P := (cx + rx, cy)
  [(cx, cy + ry), (cx - rx, cy), (cx, cy - ry), s].foldl segStep
    { vs := st.vs ++ [(s, true)], cur := s, start := s, haveCurrent := true }

/-- An empty oval adds nothing; otherwise it adds five vertices: a subpath start, the three
    other quadrant ends and the start again. -/
theorem append_oval_vertices (st : St) (l t r b : Int) :
    (r - l ≤ 0 ∨ b - t ≤ 0 → appendOval st l t r b = st) ∧
    (0 < r - l → 0 < b - t → ∃ s m1 m2 m3 : P,
      (appendOval st l t r b).vs = st.vs ++ [(s, true), (m1, false), (m2, false), (m3, false), (s, false)]) := by
  refine ⟨fun h => by simp [appendOval, h], fun hw hh => ?_⟩
  have h1 : ¬(r - l ≤ 0 ∨ b - t ≤ 0) := by omega
  simp only [appendOval, h1, ↓reduceIte]
  rw [foldl_seg_chain _ _ (by simp)]
  exact ⟨((l + r) / 2 + (r - l) / 2, (t + b) / 2), ((l + r) / 2, (t + b) / 2 + (b - t) / 2),
    ((l + r) / 2 - (r - l) / 2, (t + b) / 2), ((l + r) / 2, (t + b) / 2 - (b - t) / 2), by simp⟩

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgSceneCompiler.Part05"
  let f := "src/Svg.SceneGraph/SvgSceneCompiler.Part05.cs"
  [ ⟨``broken_image_placeholder_iff, .impl, s, f, "L110-L159", [], "A broken-image placeholder exists exactly for non-empty destinations, background first."⟩,
    ⟨``marker_vertices_need_current_point, .impl, s, f, "L339-L450", [], "Marker vertices need a current point; moveTo starts a subpath and later commands only append."⟩,
    ⟨``append_rect_vertices, .impl, s, f, "L485-L505", [], "Rectangles add four corners and a closing vertex; degenerate ones add nothing."⟩,
    ⟨``append_round_rect_vertices, .impl, s, f, "L507-L544", [], "Rounded rectangles fall back to rectangles at zero radius and otherwise add a closed 9-vertex subpath."⟩,
    ⟨``append_oval_vertices, .impl, s, f, "L546-L574", [], "Ovals add a closed five-vertex subpath; empty ovals add nothing."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgSceneCompilerPart05Depth
