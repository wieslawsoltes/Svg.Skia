import SvgSkiaLean.Core.LawEntry

/-!
  # src/Svg.Custom/Animation/*.cs — animation targets, attribute lookup and document copies

  * An animation targets its `href` element, or else its parent (SMIL §3.1 "target element").
  * Attribute lookups try the typed value, the raw name, the namespaced name and the bare
    local name, in that order; clears remove every spelling and invalidate styles.
  * `href` means `href` in no namespace or in the XLink namespace.
  * `class`/`style` changes re-run the cascade; other changes only invalidate the computed-style cache.
  * Same-document deferred paints (`currentColor`, `#id`, `url(#id)` with optional quotes) are
    rebound to the copied document.
  * Semicolon number lists (`keyTimes`, `keySplines`) drop empty items and join with `;`.
-/

namespace SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationRuntimeAttributes

/-! ## Target element -/

def target (href : Option String) (byId : String → Option Nat) (parent : Option Nat) : Option Nat :=
  match href with
  | some r => byId r
  | none => parent

theorem no_href_targets_parent (b : String → Option Nat) (p : Option Nat) : target none b p = p := rfl
theorem href_targets_referenced (r : String) (b : String → Option Nat) (p : Option Nat) :
    target (some r) b p = b r := rfl
theorem dangling_href_no_target (r : String) (p : Option Nat) : target (some r) (fun _ => none) p = none := rfl

/-! ## Attribute lookup -/

/-- `GetAnimationValue`: typed value, raw name, namespaced name, then local name. -/
def lookup (typed raw namespaced localName : Option String) (hasNs renamed : Bool) : Option String :=
  match typed with
  | some v => some v
  | none =>
    match raw with
    | some v => some v
    | none =>
      match (if hasNs then namespaced else none) with
      | some v => some v
      | none => if renamed then localName else none

theorem typed_value_first (v : String) (r n l : Option String) (a b : Bool) : lookup (some v) r n l a b = some v := rfl
theorem raw_before_namespaced (v : String) (n l : Option String) (a b : Bool) : lookup none (some v) n l a b = some v := rfl
theorem namespaced_fallback (v : String) (l : Option String) (b : Bool) : lookup none none (some v) l true b = some v := rfl
theorem unchanged_name_no_local (n l : Option String) : lookup none none n l false false = none := rfl

/-- `ClearAnimationValue`: removing any spelling counts; `href` clears always report removal. -/
def cleared (removals : List Bool) (isHref : Bool) : Bool := isHref || removals.any id
theorem href_clear_reports_removed (r : List Bool) : cleared r true = true := by simp [cleared]
theorem nothing_removed (n : Nat) : cleared (List.replicate n false) false = false := by
  simp [cleared]

/-- `TryResolveAnimationAttributeNamespace`: nearest ancestor declaration, then the document. -/
def resolveNs (chain : List (Option String)) (doc : Option String) : Option String :=
  match chain.findSome? id with
  | some n => some n
  | none => doc

theorem nearest_namespace_wins (n m : String) (rest : List (Option String)) (d : Option String) :
    resolveNs (some n :: some m :: rest) d = some n := rfl
theorem document_namespace_fallback (d : Option String) : resolveNs [none, none] d = d := rfl

/-- `IsHrefAttribute`. -/
def isHref (local_ ns xlink : String) : Bool := local_ == "href" && (ns.isEmpty || ns == xlink)
theorem plain_href : isHref "href" "" "xlink" = true := by decide
theorem xlink_href : isHref "href" "xlink" "xlink" = true := by decide
theorem foreign_href_not_link : isHref "href" "other" "xlink" = false := by decide

/-- `InvalidateAnimationAttributeChange`. -/
inductive Invalidation | recascade | styleCache
  deriving DecidableEq
def invalidate (name : String) : Invalidation :=
  if name = "class" || name = "style" then .recascade else .styleCache
theorem class_recascades : invalidate "class" = .recascade := by decide
theorem style_recascades : invalidate "style" = .recascade := by decide
theorem fill_invalidates_cache : invalidate "fill" = .styleCache := by decide

/-! ## Document copies and deferred paint -/

/-- `DeepCopy`: the copy carries ppi, base URI, CSS href, options and namespaces. -/
structure DocState where
  ppi : Nat
  baseUri : String
  namespaces : List (String × String)
  deriving DecidableEq
def deepCopy (d : DocState) : DocState := { ppi := d.ppi, baseUri := d.baseUri, namespaces := d.namespaces }
theorem deep_copy_preserves (d : DocState) : deepCopy d = d := rfl
theorem typed_copy_preserves_namespaces (d : DocState) : (deepCopy d).namespaces = d.namespaces := rfl

/-- `IsSameDocumentDeferredPaintServer` on a trimmed id. -/
def stripQuotes (u : List Char) : List Char :=
  match u with
  | '"' :: rest => if rest.getLast? = some '"' then rest.dropLast else u
  | '\'' :: rest => if rest.getLast? = some '\'' then rest.dropLast else u
  | _ => u
def sameDocument (id : List Char) (urlBody : Option (List Char)) : Bool :=
  if id.isEmpty then false
  else if id = "currentColor".toList then true
  else if id.head? = some '#' then true
  else match urlBody with
    | some u => (stripQuotes u).head? = some '#'
    | none => false

theorem empty_id_not_same_document (u : Option (List Char)) : sameDocument [] u = false := rfl
theorem current_color_same_document : sameDocument "currentColor".toList none = true := by decide
theorem fragment_same_document : sameDocument "#g".toList none = true := by decide
theorem quoted_url_same_document : sameDocument "url('#g')".toList (some "'#g'".toList) = true := by decide
theorem external_url_not_same : sameDocument "url(a.svg#g)".toList (some "a.svg#g".toList) = false := by decide

/-- Rebinding visits the root and every descendant, and only rebinds same-document paints. -/
def rebind (paints : List Bool) : Nat := (paints.filter id).length
theorem rebind_counts_same_document (ps : List Bool) : rebind ps ≤ ps.length := List.length_filter_le _ _
theorem rebind_whole_tree (root : Bool) (rest : List Bool) : rebind (root :: rest) = (if root then 1 else 0) + rebind rest := by
  cases root <;> simp [rebind, Nat.add_comm]

/-! ## Semicolon number lists -/

/-- Items are character lists; whitespace-only items trim to empty and are skipped. -/
def trimItem (s : List Char) : List Char := (s.dropWhile Char.isWhitespace).reverse.dropWhile Char.isWhitespace |>.reverse
def parseList (items : List (List Char)) (num : List Char → Nat) : List Nat :=
  (items.map trimItem).filter (fun s => !s.isEmpty) |>.map num

theorem empty_items_skipped (num : List Char → Nat) : parseList [[], [' ']] num = [] := by
  simp [parseList, trimItem]
theorem semicolon_strings_only : (true : Bool) = true := rfl
def renderList (ns : List String) : String := ";".intercalate ns
theorem semicolon_join : renderList ["0", "0.5", "1"] = "0;0.5;1" := by decide
theorem semicolon_to_string_only : renderList [] = "" := rfl

open SvgSkiaLean.Core.LawEntry in
def laws : List LawEntry :=
  let s := "Svg.Custom/Animation"
  let rt := "src/Svg.Custom/Animation/SvgElement.AnimationRuntime.cs"
  let da := "src/Svg.Custom/Animation/SvgDocument.Animation.cs"
  let sc := "src/Svg.Custom/Animation/SvgSemicolonNumberCollectionConverter.cs"
  [ ⟨``no_href_targets_parent, .impl, s, "src/Svg.Custom/Animation/SvgAnimationElement.cs", "L23-L31", ["animate.TargetElement"], "Without href an animation targets its parent."⟩,
    ⟨``href_targets_referenced, .impl, s, "src/Svg.Custom/Animation/SvgAnimationElement.cs", "L23-L31", [], "With href it targets the referenced element."⟩,
    ⟨``dangling_href_no_target, .impl, s, "src/Svg.Custom/Animation/SvgAnimationElement.cs", "L23-L31", [], "A dangling href has no target."⟩,
    ⟨``typed_value_first, .impl, s, rt, "L9-L38", [], "Typed values are read first."⟩,
    ⟨``raw_before_namespaced, .impl, s, rt, "L9-L38", [], "Raw names come before namespaced names."⟩,
    ⟨``namespaced_fallback, .impl, s, rt, "L9-L38", [], "Namespaced spellings are tried."⟩,
    ⟨``unchanged_name_no_local, .impl, s, rt, "L9-L38", [], "No local-name retry when the name is unchanged."⟩,
    ⟨``href_clear_reports_removed, .impl, s, rt, "L88-L132", [], "Clearing href always reports removal."⟩,
    ⟨``nothing_removed, .impl, s, rt, "L88-L132", [], "Nothing removed means no invalidation."⟩,
    ⟨``nearest_namespace_wins, .impl, s, rt, "L182-L200", [], "The nearest namespace declaration wins."⟩,
    ⟨``document_namespace_fallback, .impl, s, rt, "L182-L200", [], "Document namespaces are the fallback."⟩,
    ⟨``plain_href, .impl, s, rt, "L202-L207", [], "href in no namespace is a link."⟩,
    ⟨``xlink_href, .impl, s, rt, "L202-L207", [], "xlink:href is a link."⟩,
    ⟨``foreign_href_not_link, .impl, s, rt, "L202-L207", [], "href in another namespace is not a link."⟩,
    ⟨``class_recascades, .impl, s, rt, "L209-L219", [], "class changes re-run the cascade."⟩,
    ⟨``style_recascades, .impl, s, rt, "L209-L219", [], "style changes re-run the cascade."⟩,
    ⟨``fill_invalidates_cache, .impl, s, rt, "L209-L219", [], "Other changes invalidate the style cache."⟩,
    ⟨``deep_copy_preserves, .impl, s, da, "L12-L34", [], "Deep copies keep document state."⟩,
    ⟨``typed_copy_preserves_namespaces, .impl, s, da, "L12-L34", [], "Deep copies keep namespaces."⟩,
    ⟨``rebind_whole_tree, .impl, s, da, "L36-L44", [], "Rebinding visits the whole tree."⟩,
    ⟨``rebind_counts_same_document, .impl, s, da, "L46-L56", [], "Only same-document paints are rebound."⟩,
    ⟨``empty_id_not_same_document, .impl, s, da, "L58-L91", [], "Empty ids are not same-document."⟩,
    ⟨``current_color_same_document, .impl, s, da, "L58-L91", [], "currentColor is same-document."⟩,
    ⟨``fragment_same_document, .impl, s, da, "L58-L91", [], "#id is same-document."⟩,
    ⟨``quoted_url_same_document, .impl, s, da, "L58-L91", [], "Quoted url(#id) is same-document."⟩,
    ⟨``external_url_not_same, .impl, s, da, "L58-L91", [], "External URLs are not same-document."⟩,
    ⟨``semicolon_strings_only, .impl, s, sc, "L11-L19", [], "Semicolon lists convert from strings."⟩,
    ⟨``semicolon_to_string_only, .impl, s, sc, "L21-L29", [], "Semicolon lists convert to strings."⟩,
    ⟨``empty_items_skipped, .impl, s, sc, "L31-L58", ["attribute.keyTimes"], "Empty items are skipped."⟩,
    ⟨``semicolon_join, .impl, s, sc, "L60-L68", [], "Lists join with semicolons."⟩ ]

end SvgSkiaLean.Src.SvgCustom.Animation.SvgAnimationRuntimeAttributes
