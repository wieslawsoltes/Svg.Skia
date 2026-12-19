import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 Appendix G — conformance classes

  Conformance classes are modelled as capability sets; each class requires a superset of the
  requirements of the class it builds upon (viewer ⊇ interpreter; stand-alone file ⊇ fragment;
  generator/server produce conforming documents).
-/

namespace SvgSkiaLean.Spec.Conform.ConformanceClasses

inductive Cap | parse | dom | render | userInterface | outputsConforming | servesMime | standalone
  deriving DecidableEq, Repr

def fragment : List Cap := [.parse]
def standAloneFile : List Cap := [.parse, .standalone]
def generator : List Cap := [.outputsConforming]
def server : List Cap := [.servesMime]
def domSubtree : List Cap := [.parse, .dom]
def interpreter : List Cap := [.parse, .dom]
def viewer : List Cap := [.parse, .dom, .render, .userInterface]

def Sub (a b : List Cap) : Bool := a.all (fun x => b.contains x)

theorem standalone_extends_fragment : Sub fragment standAloneFile = true := by decide
theorem viewer_extends_interpreter : Sub interpreter viewer = true := by decide
theorem interpreter_supports_dom_subtree : Sub domSubtree interpreter = true := by decide
theorem viewer_renders : Cap.render ∈ viewer ∧ Cap.render ∉ interpreter := by decide
theorem generator_server_distinct : generator ≠ server := by decide

theorem sub_iff (a b : List Cap) : Sub a b = true ↔ ∀ c ∈ a, c ∈ b := by
  simp [Sub]

/-- Every requirement of a Conforming SVG Interpreter is a requirement of a Conforming Viewer. -/
theorem viewer_is_interpreter : ∀ c, c ∈ interpreter → c ∈ viewer :=
  (sub_iff _ _).mp viewer_extends_interpreter

/-- Hence any program meeting the viewer requirements meets the interpreter requirements. -/
theorem viewer_program_is_interpreter (caps : List Cap) (h : Sub viewer caps = true) :
    Sub interpreter caps = true := by
  rw [sub_iff] at *
  exact fun c hc => h c (viewer_is_interpreter c hc)

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let f := "spec:conform.html"
  [ ⟨``standalone_extends_fragment, .spec, s, f, "-", ["conform.ConformingSVGStandAloneFiles", "conform.ConformingSVGDocuments", "conform.Chapter"],
      "Conforming stand-alone files are conforming fragments."⟩,
    ⟨``viewer_extends_interpreter, .spec, s, f, "-", ["conform.ConformingSVGViewers#1", "conform.ConformingSVGViewers", "conform.ConformingSVGInterpreters"],
      "Conforming viewers satisfy all interpreter requirements."⟩,
    ⟨``interpreter_supports_dom_subtree, .spec, s, f, "-", ["conform.ConformingSVGDOMSubtree", "conform.Introduction"],
      "Interpreters support conforming DOM subtrees."⟩,
    ⟨``viewer_is_interpreter, .spec, s, f, "-", ["conform.ConformingSVGViewers#1"],
      "Every interpreter capability is a viewer capability."⟩,
    ⟨``viewer_program_is_interpreter, .spec, s, f, "-", ["conform.ConformingSVGViewers#1"],
      "Any program satisfying the viewer requirements is also a conforming interpreter."⟩,
    ⟨``viewer_renders, .spec, s, f, "-", ["conform.ConformingSVGViewers"], "Only viewers must render."⟩,
    ⟨``generator_server_distinct, .spec, s, f, "-", ["conform.ConformingSVGGenerators", "conform.ConformingSVGServers"],
      "Generators and servers are distinct conformance classes."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformanceClasses
