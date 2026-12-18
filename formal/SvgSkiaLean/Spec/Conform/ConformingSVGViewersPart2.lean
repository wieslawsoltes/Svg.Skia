import SvgSkiaLean.Core.LawEntry

/-!
  # SVG 1.1 §G.8 Conforming SVG viewers: required features per class and environment

  The viewer obligations are modelled as the list of features required of a viewer class in a
  given user environment; each theorem states one environment-conditioned obligation, and the
  class hierarchy (dynamic ⊇ static, high-quality ⊇ base) is proved as list inclusion.
-/

namespace SvgSkiaLean.Spec.Conform.ConformingSVGViewersPart2

inductive Feature
  | zoomPan | activateLinks | printAtPrinterResolution | xml10 | xmlNamespaces
  | searchSelectText | copyToClipboard | ecmascriptDom
  | professionalQuality | smoothEdges | iccColor | hqResampling | doublePrecision
  | progressiveRendering | restrictedUpdates | backgroundDownloading
  | cssStyling | css2Conformance | svgWhereverRaster
  deriving DecidableEq, Repr

inductive Cls | static | dynamic | hqStatic | hqDynamic
  deriving DecidableEq, Repr

def Cls.isDynamic : Cls → Bool | .dynamic | .hqDynamic => true | _ => false
def Cls.isHq : Cls → Bool | .hqStatic | .hqDynamic => true | _ => false

structure Env where
  interactive : Bool
  printing : Bool
  webBrowser : Bool
  display : Bool
  css : Bool
  htmlOrCssXml : Bool
  deriving DecidableEq, Repr

def required (c : Cls) (e : Env) : List Feature :=
  [.xml10, .xmlNamespaces] ++
  (if e.interactive then [.zoomPan, .activateLinks] else []) ++
  (if e.printing then [.printAtPrinterResolution] else []) ++
  (if e.css then [.cssStyling, .css2Conformance] else []) ++
  (if e.htmlOrCssXml then [.svgWhereverRaster] else []) ++
  (if c.isDynamic then
    [.ecmascriptDom] ++ (if e.webBrowser then [.searchSelectText] else []) ++
      (if e.display then [.copyToClipboard] else []) else []) ++
  (if c.isHq then [.professionalQuality, .smoothEdges, .iccColor, .hqResampling, .doublePrecision]
   else []) ++
  (if c = .hqDynamic then [.progressiveRendering, .restrictedUpdates, .backgroundDownloading] else [])

def conforms (c : Cls) (e : Env) (supported : List Feature) : Prop :=
  ∀ f ∈ required c e, f ∈ supported

theorem interactive_obligations (c : Cls) (e : Env) (h : e.interactive = true) :
    Feature.zoomPan ∈ required c e ∧ Feature.activateLinks ∈ required c e := by
  simp [required, h]

theorem printing_obligation (c : Cls) (e : Env) (h : e.printing = true) :
    Feature.printAtPrinterResolution ∈ required c e := by simp [required, h]

theorem w3c_recommendations (c : Cls) (e : Env) :
    Feature.xml10 ∈ required c e ∧ Feature.xmlNamespaces ∈ required c e := by simp [required]

theorem dynamic_obligations (c : Cls) (e : Env) (hc : c.isDynamic = true) :
    Feature.ecmascriptDom ∈ required c e ∧
    (e.webBrowser = true → Feature.searchSelectText ∈ required c e) ∧
    (e.display = true → Feature.copyToClipboard ∈ required c e) := by
  refine ⟨by simp [required, hc], fun h => by simp [required, hc, h], fun h => by simp [required, hc, h]⟩

theorem high_quality_obligations (c : Cls) (e : Env) (hc : c.isHq = true) :
    ∀ f ∈ [Feature.professionalQuality, .smoothEdges, .iccColor, .hqResampling, .doublePrecision],
      f ∈ required c e := by
  intro f hf; simp at hf; rcases hf with rfl | rfl | rfl | rfl | rfl <;> simp [required, hc]

theorem high_quality_dynamic_obligations (e : Env) :
    Feature.progressiveRendering ∈ required .hqDynamic e ∧
    Feature.restrictedUpdates ∈ required .hqDynamic e ∧
    Feature.backgroundDownloading ∈ required .hqDynamic e := by simp [required]

theorem css_and_raster_obligations (c : Cls) (e : Env) :
    (e.css = true → Feature.cssStyling ∈ required c e ∧ Feature.css2Conformance ∈ required c e) ∧
    (e.htmlOrCssXml = true → Feature.svgWhereverRaster ∈ required c e) := by
  constructor <;> intro h <;> simp [required, h]

theorem class_hierarchy (e : Env) (s : List Feature) :
    (conforms .dynamic e s → conforms .static e s) ∧ (conforms .hqStatic e s → conforms .static e s) ∧
    (conforms .hqDynamic e s → conforms .dynamic e s ∧ conforms .hqStatic e s) := by
  refine ⟨fun h f hf => h f ?_, fun h f hf => h f ?_, fun h => ⟨fun f hf => h f ?_, fun f hf => h f ?_⟩⟩ <;>
    simp only [required, List.mem_append] at hf ⊢ <;> simp [Cls.isDynamic, Cls.isHq] at hf ⊢ <;> grind

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Spec/Conform"
  let a := "spec:conform.html#ConformingSVGViewers"
  [ ⟨``interactive_obligations, .spec, s, a, "-",
      ["conform.ConformingSVGViewers#2", "conform.ConformingSVGViewers#3"],
      "Interactive environments require zoom/pan and hyperlink activation."⟩,
    ⟨``printing_obligation, .spec, s, a, "-", ["conform.ConformingSVGViewers#4"],
      "Printing support requires printing at printer resolution."⟩,
    ⟨``w3c_recommendations, .spec, s, a, "-", ["conform.ConformingSVGViewers#14"],
      "Every viewer must support XML 1.0 and Namespaces in XML."⟩,
    ⟨``dynamic_obligations, .spec, s, a, "-",
      ["conform.ConformingSVGViewers#17", "conform.ConformingSVGViewers#18",
       "conform.ConformingSVGViewers#19"],
      "Dynamic viewers need ECMAScript DOM, text search/select (browsers), clipboard copy (displays)."⟩,
    ⟨``high_quality_obligations, .spec, s, a, "-", ["conform.ConformingSVGViewers#20"],
      "High-quality viewers need quality, smoothing, ICC, HQ resampling and double precision."⟩,
    ⟨``high_quality_dynamic_obligations, .spec, s, a, "-",
      ["conform.ConformingSVGViewers#22", "conform.ConformingSVGViewers#23"],
      "High-quality dynamic viewers need progressive rendering, restricted updates, background loads."⟩,
    ⟨``css_and_raster_obligations, .spec, s, a, "-",
      ["conform.ConformingSVGViewers#26", "conform.ConformingSVGViewers#27"],
      "CSS agents must implement CSS2 conformantly; HTML/CSS agents must accept SVG as images."⟩,
    ⟨``class_hierarchy, .spec, s, a, "-", ["conform.ConformingSVGViewers#20", "conform.ConformingSVGViewers#22"],
      "Dynamic and high-quality viewer classes include the base static requirements."⟩ ]

end SvgSkiaLean.Spec.Conform.ConformingSVGViewersPart2
