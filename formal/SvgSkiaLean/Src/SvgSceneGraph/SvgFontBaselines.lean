import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs — SVG font baselines

  Baseline tables and dominant/alignment baselines for SVG-font text (SVG 1.1 §10.9.2): the
  font-face baseline coordinates with fallbacks, `alignment-baseline` overriding
  `dominant-baseline`, inheritance from the nearest text ancestor, `no-change` keeping the parent's
  table, and the writing-mode default (`central` for vertical, `alphabetic` otherwise).
-/

namespace SvgSkiaLean.Src.SvgSceneGraph.SvgFontBaselines



/-- `GetBaselineCoordinate` with (ascent, descent ≥ 0, alphabetic). -/
inductive Baseline | alphabetic | ideographic | hanging | mathematical | central | middle | before | after
  deriving DecidableEq, Repr

def baseline (b : Baseline) (ascent descent alphabetic : Int) (table : Option Int) (xHeight : Option Int) : Int :=
  let central := (ascent - descent) / 2
  match b with
  | .ideographic => table.getD (-descent)
  | .hanging => table.getD ascent
  | .mathematical => table.getD central
  | .middle => match xHeight with | some x => x / 2 | none => central
  | .central => central
  | .before => ascent
  | .after => -descent
  | .alphabetic => alphabetic

theorem central_between_edges (a d al : Int) (t x : Option Int) (h2 : -d ≤ a) :
    -d ≤ baseline .central a d al t x ∧ baseline .central a d al t x ≤ a := by
  simp only [baseline]; omega

theorem middle_uses_x_height (a d al : Int) (t : Option Int) (x : Int) : baseline .middle a d al t (some x) = x / 2 := rfl

def hasCoordinate (v : Option Int) : Bool := v.isSome

theorem missing_coordinate (_u : Unit) : hasCoordinate none = false := rfl
theorem resolve_coordinate_fallback (f : Int) : (none : Option Int).getD f = f := rfl

/-- `ResolveDominantBaseline` / `TryReadAlignmentBaseline` / `ResolveInheritedDominantBaseline`. -/
def dominant (alignment specified : Option Baseline) (isChild : Bool) (inherited dflt : Baseline) : Baseline :=
  match alignment with
  | some a => a
  | none => match specified with
    | some s => s
    | none => if isChild then inherited else dflt

theorem alignment_baseline_wins (a : Baseline) (s : Option Baseline) (c : Bool) (i d : Baseline) : dominant (some a) s c i d = a := rfl
theorem child_inherits_baseline (i d : Baseline) : dominant none none true i d = i := rfl
theorem root_default_baseline (i d : Baseline) : dominant none none false i d = d := rfl

/-- `GetDefaultDominantBaseline` / `IsVerticalWritingMode`. -/
def defaultBaseline (vertical : Bool) : Baseline := if vertical then .central else .alphabetic

theorem horizontal_alphabetic : defaultBaseline false = .alphabetic := rfl

def verticalMode (v : List Char) : Bool := "vertical".toList.isPrefixOf v || "tb".toList.isPrefixOf v

theorem tb_is_vertical : verticalMode "tb-rl".toList = true := by decide

/-- `CreatesOwnBaselineTable` / `ResolveBaselineTableTextSize` / `TryReadSpecifiedDominantBaseline`. -/
def ownTable (specified : Option String) (isChild : Bool) : Bool :=
  match specified with
  | some v => v != "inherit" && v != "no-change"
  | none => !isChild

theorem no_change_keeps_parent_table : ownTable (some "no-change") true = false := by decide
theorem root_creates_table : ownTable none false = true := rfl

def tableTextSize (own : Bool) (parentSize : Option Int) (fallback : Int) : Int := if own then fallback else parentSize.getD fallback

theorem own_table_uses_own_size (p : Option Int) (f : Int) : tableTextSize true p f = f := rfl

/-- `ResolveTextSize`: user/px sizes directly, then the device value, then the paint, then the fallback. -/
def textSize (direct device paint : Option Int) (fallback : Int) : Int :=
  (direct.filter (· > 0) <|> device.filter (· > 0) <|> paint.filter (· > 0)).getD fallback

theorem text_size_fallback : textSize none none none 16 = 16 := rfl

theorem child_inherits_baseline_parent (i d : Baseline) : dominant none none true i d = i := rfl
theorem specified_baseline_used (sp : Baseline) (c : Bool) (i d : Baseline) : dominant none (some sp) c i d = sp := rfl
open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.SceneGraph/SvgFontTextRenderer"
  let f := "src/Svg.SceneGraph/SvgFontTextRenderer.Part02.cs"
  [ ⟨``own_table_uses_own_size, .impl, s, f, "L444-L462", ["text.BaselineAlignmentProperties"], "A new baseline table uses the element's size."⟩,
    ⟨``no_change_keeps_parent_table, .impl, s, f, "L464-L474", ["text.BaselineAlignmentProperties"], "dominant-baseline:no-change keeps the parent table."⟩,
    ⟨``root_creates_table, .impl, s, f, "L464-L474", [], "The outermost text element creates a baseline table."⟩,
    ⟨``text_size_fallback, .impl, s, f, "L476-L495", [], "Unresolvable font sizes use the fallback."⟩,
    ⟨``child_inherits_baseline, .impl, s, f, "L497-L525", ["text.BaselineAlignmentProperties"], "Child text inherits the dominant baseline."⟩,
    ⟨``root_default_baseline, .impl, s, f, "L497-L525", [], "Root text uses the default baseline."⟩,
    ⟨``alignment_baseline_wins, .impl, s, f, "L527-L552", ["text.BaselineAlignmentProperties"], "alignment-baseline overrides the dominant baseline."⟩,
    ⟨``specified_baseline_used, .impl, s, f, "L554-L570", [], "A specified dominant-baseline is used."⟩,
    ⟨``child_inherits_baseline_parent, .impl, s, f, "L572-L585", [], "Inherited baselines come from the nearest text ancestor."⟩,
    ⟨``horizontal_alphabetic, .impl, s, f, "L587-L588", [], "Horizontal text defaults to the alphabetic baseline."⟩,
    ⟨``tb_is_vertical, .impl, s, f, "L590-L602", ["text.SettingInlineProgressionDirection"], "writing-mode tb is vertical."⟩,
    ⟨``missing_coordinate, .impl, s, f, "L609-L614", [], "Missing baseline coordinates are detected."⟩,
    ⟨``resolve_coordinate_fallback, .impl, s, f, "L616-L619", [], "Missing coordinates use the fallback."⟩,
    ⟨``central_between_edges, .impl, s, f, "L621-L640", ["text.BaselineAlignmentProperties"], "The central baseline lies between the edges."⟩,
    ⟨``middle_uses_x_height, .impl, s, f, "L621-L640", [], "The middle baseline is half the x-height."⟩ ]

end SvgSkiaLean.Src.SvgSceneGraph.SvgFontBaselines
