# SVG 1.1 (Second Edition) formalisation notes

These notes go with the `SvgSkiaLean/Spec/` tree. They list places where the normative text is
ambiguous, internally inconsistent, or rounded. They also list implementation questions that
the Svg.Skia C# code should be checked against. The Lean module that pins down each point is
given in brackets.

## Normative ambiguities and inconsistencies

1. **Absolute units: 90 dpi vs 96 dpi** [`Types/Lengths`]. In §7.10 the prose uses 90 dpi
   (`1in = 90px`, `1pt = 1.25px`), but the *Units* example in the same section treats `4in` as
   `384` user units, which is 96 dpi. The printed `1mm = 3.543307px` and `1cm = 35.43307px` are
   7-digit roundings of `90/25.4`, not exact values. The model makes dpi a parameter and keeps
   the absolute units exact relative to each other.
2. **Diagonal percentage formula** [`Types/Lengths`]. The prose formula
   `sqrt((actual-width)**2 + (actual-height)**2))/sqrt(2)` has unbalanced parentheses. The
   model uses the evident meaning, through its square `(w² + h²)/2`.
3. **Number grammar differs between chapters** [`Types/Numbers`, `Shapes/BasicShapes`]. The
   `<number>` grammar in §4.2 rejects `1.` (it needs digits after the dot). The points BNF in
   §9.7.1 and the path-data BNF in §8.3.9 accept `digit-sequence "."`.
4. **White space in lists** [`Types/Numbers`]. The prose for `<list-of-Ts>` counts form feed
   (U+000C) as white space, but the EBNF `wsp` production does not include it. The model
   accepts it.
5. **`rect` negative `rx`/`ry`** [`Shapes/Rect`]. The attribute definitions say a negative
   value is an error. The effective-value algorithm treats an invalid value as "not properly
   specified" and falls back to the other radius. The model follows the algorithm.
6. **`circle`/`ellipse` direction** [`Shapes/BasicShapes`]. "Begins at 3 o'clock and
   progresses towards 9 o'clock" does not say whether the path goes through 6 o'clock or
   12 o'clock. The model goes through 6 o'clock (positive angle in y-down space), which is what
   SVG 2 specifies.
7. **Odd `points` count** [`Shapes/BasicShapes`]. The text only says "error, same as an
   incorrectly specified path". The model keeps the complete pairs before the dangling
   coordinate, as a path in error renders up to the error.
8. **Miter-limit example** [`Painting/Stroke`]. "A miter limit of 1.414 converts miters to
   bevels for theta less than 90 degrees" is off at the boundary. `1/sin(45°) = √2 ≈ 1.41421`,
   which is greater than 1.414, so a 90° join is already bevelled. The examples for limits 4
   and 10 are consistent with `cos θ = 7/8` and `cos θ = 0.98`.
9. **Marker orientation at a discontinuity** [`Painting/Markers`]. "The slope is the average of
   the slopes of the two segments" does not say whether angles or direction vectors are
   averaged, and slopes are undefined for vertical segments. The model uses the bisector of the
   two unit tangents.
10. **Gradient interpolation space** [`Pservers/Stops`]. SVG 1.1 does not say whether stop
    colors are interpolated premultiplied or not. The model interpolates one channel and leaves
    the choice open.
11. **`textLength` / `lengthAdjust="spacing"`** [`Text/Positioning`]. Only the start and end
    positions are required, and how the extra space is spread across glyphs is not given. The
    model spreads it equally over the `n` advances.
12. **`clip: rect()` coordinates** [`Masking/Clipping`]. §14.3.4 tells authors to set `clip`
    to "the same rectangle as specified on the viewBox". That implies the `rect()` values are
    in the viewBox user space, but the CSS2 definition is relative to the element box. The text
    also notes that the parameter order differs (`top right bottom left`).
13. **`feColorMatrix` luminance constants** [`Filters/ColorMatrix`]. `saturate`/`hueRotate`
    use `0.213 / 0.715 / 0.072`, while `luminanceToAlpha` (and therefore masking) uses
    `0.2125 / 0.7154 / 0.0721`. The rounded `hueRotate` matrix is not exactly luminance
    preserving: the red channel drifts by `0.000212·sin θ`. This is proved.
14. **Zero-size morphology vs blur** [`Filters/Convolve`, `Filters/Blur`]. `feMorphology`
    `radius="0"` gives *transparent black*, but `feGaussianBlur` `stdDeviation="0"` passes the
    input *through*. Filter Effects 1 later changed morphology to pass the input through.
15. **`feComposite arithmetic`** [`Filters/Blend`]. Each channel is clamped to `[0,1]`, but
    nothing requires `color ≤ alpha`, so the premultiplied invariant can break.
16. **`feComponentTransfer`** [`Filters/ComponentTransfer`]. `C'` is described as lying in
    `[0,1]`, but `linear`/`gamma` can leave that range and no explicit clamp is stated.
17. **Lighting normals** [`Filters/Lighting`]. All the Sobel kernels with their `FACTOR`s
    consistently estimate *twice* the per-pixel slope (for `I = a·x` the normal is
    `(-2·surfaceScale·a, …, 1)`). This is proved for the interior and corner kernels. Diffuse
    `N·L` can be negative, and no clamp is stated.
18. **Unknown `in` names** [`Filters/Region`]. Forward references are errors, but a reference
    to a `result` name that never occurs is not specified. The model treats it as an error.
19. **`feTurbulence` reference code** [`Filters/Turbulence`]. With `stitchTiles="stitch"`,
    `fBaseFreqX / fLoFreq` divides by zero when `⌊tileWidth·freq⌋ = 0`; C doubles give
    `inf` and so pick `fHiFreq`. The model guards that case explicitly. The `seed` attribute is
    a `<number>` but the code takes a `long`, and truncation vs rounding is not specified.
20. **Inverse sRGB transfer** [`Filters/ColorSpaces`]. Only sRGB → linearRGB is given, with a
    threshold of `0.04045`. The inverse is not specified. Implementations use `0.0031308`,
    which is within `10⁻⁸` of `0.04045/12.92` but not equal to it.
21. **Circular font metric defaults** [`Fonts/FontFace`]. `ascent` defaults to
    `units-per-em − vert-origin-y`, and `vert-origin-y` defaults to `ascent`. When both are
    omitted, the only consistent assignment is `units-per-em / 2`. This is proved.
22. **`xlink:show` / `xlink:actuate`** [`Linking/Links`]. The common XLink attribute section
    of the SVG 1.1 document says these attributes are "provided for backwards compatibility
    with SVG 1.1", which looks like text carried over from SVG Tiny. It lists
    `new|replace|embed|other|none` and `onLoad`, while the `a` element restricts them to
    `new|replace` and `onRequest`.
23. **Container element definition** [`Intro/Definitions`]. §1.6 lists `glyph` and
    `missing-glyph` (font elements) as container elements.
24. **`systemLanguage` prefix rule is one-directional** [`Struct/Conditional`]. A user
    language `en` matches `en-US`, but a user language `en-US` does not match `en`.
25. **`animateTransform` `to` animations** are explicitly undefined in SVG 1.1, because
    additive transforms are post-multiplied [`Animate/Composition`].
26. **`feTurbulence` defaults** [`Filters/ColorSpaces`]. Its defaults (`turbulence`,
    `noStitch`) are the *second* DOM constants. Every other `fe*` enumeration defaults to
    constant 1.

## Implementation questions for Svg.Skia (to check against the C# code)

1. Which dpi is used for `in/cm/mm/pt/pc` (90 vs 96)? Are `mm`/`cm` computed exactly from it?
2. Do percentage lengths that are neither x nor y (`r`, `stroke-width`, `stroke-dasharray`,
   `startOffset` lengths) resolve against `sqrt((w²+h²)/2)`?
3. Are all ten `<align>` values implemented for both meet and slice? Is `defer` honoured on
   `image` only? Is `preserveAspectRatio` ignored without a `viewBox`?
4. Does a `viewBox` with zero width or height disable rendering, and a negative one count as
   an error?
5. `rect`: is the auto rule (`rx` only ⇒ `ry = rx`) applied before clamping each axis
   independently? Is a negative `rx` treated as unspecified?
6. Arcs: out-of-range radii scaled by `sqrt(Λ)`, zero radius ⇒ line, coincident endpoints ⇒
   segment omitted, radii taken in absolute value?
7. Path data: `S`/`T` after a non-curve command use the current point; chained `T` reuses the
   computed control point; after `Z` the next non-moveto command starts at the subpath start;
   a leading `m` is treated as absolute.
8. Number parsing of `1.`, `.5`, `1e5`, `1.5E-3` in attributes vs CSS, and in path/points
   data. How are odd `points` counts handled?
9. `stroke-dasharray`: odd lists repeated, negative values ⇒ error, all zeros ⇒ solid,
   negative `stroke-dashoffset` allowed. `stroke-miterlimit < 1` rejected. Miter cutoff exactly
   at `limit² · (1 − cos θ) ≥ 2`.
10. Markers: a single-vertex path gets both start and end markers; `orient="auto"` bisects the
    tangents; `markerUnits="strokeWidth"` scales by `stroke-width`; `refX`/`refY` are mapped
    through the marker `viewBox`.
11. Gradients: offsets clamped and made monotone (running max); equal offsets ⇒ the later stop
    wins; one stop ⇒ solid; no stops ⇒ `none`; `x1 = x2 ∧ y1 = y2` or `r = 0` ⇒ last stop
    color; focal point outside the circle moved onto it; `fx`/`fy` default to `cx`/`cy`.
12. `xlink:href` template inheritance for gradients and patterns: attributes and stops
    inherited transitively, stops only when the element has none.
13. Group `opacity` applied to an offscreen layer (not to each child), and filter → clip →
    mask → opacity in that order.
14. Masks: luminance coefficients `0.2125/0.7154/0.0721` on non-premultiplied values, the
    `color-interpolation` linearRGB path, the default region `-10%/-10%/120%/120%`, and
    `maskContentUnits`.
15. Filter region default `-10%/120%`. Default primitive subregion: union of the inputs, but the
    full filter region for standard inputs, no inputs, or `feTile`. Duplicate `result` names
    bind to the closest preceding primitive. A missing `filter` reference ⇒ element not
    rendered.
16. `feMorphology radius="0"`: transparent black (SVG 1.1) or passthrough (Filter Effects /
    browsers)?
17. `feGaussianBlur`: box sizes `d = ⌊s·3·sqrt(2π)/4 + 0.5⌋`, offsets of the even-`d` case,
    and `stdDeviation` zero in only one axis.
18. `feConvolveMatrix`: kernel rotated by 180°, default divisor (sum, or 1 when the sum is 0),
    `bias · ALPHA`, `edgeMode`, `preserveAlpha`, default `targetX = ⌊orderX/2⌋`.
19. `feComposite arithmetic`: clamping, and whether color is re-clamped to alpha.
20. `feTurbulence`: `setup_seed` and rounding of fractional seeds, Schrage `random`, `stitchTiles`
    when `⌊w·f⌋ = 0`, and the color mapping `(v·255+255)/2` vs `v·255`.
21. Lighting: Sobel normal scale (2× slope), spot cone cutoff (`-L·S < cos(cone)` ⇒ dark),
    specular alpha = `max(R,G,B)`, diffuse alpha = 1, negative `N·L` clamping.
22. `feColorMatrix`: `hueRotate`/`saturate` constants, and `saturate` values outside `[0,1]`.
23. `color-interpolation-filters` default `linearRGB` and the inverse transfer threshold.
24. Text: `text-anchor` applied per text chunk (each absolute `x`/`y` starts a chunk), with
    start/end swapped for `direction: rtl`; `rotate` propagates the last value; nested
    `tspan` precedence; `xml:space` default (strip and collapse) vs `preserve`; `textPath`
    glyphs whose midpoint is off the path are culled; percent `startOffset`.
25. `switch`: first passing child only; `systemLanguage` prefix rule direction; an empty
    `requiredFeatures`/`requiredExtensions` evaluates to false.
26. `use`: `translate(x,y)` appended *after* the `use` transform; `symbol` width/height default
    100%; instances inherit from the `use`, not from the original parents (`visibility`
    override).
27. Styling: presentation attribute < author CSS < `style` attribute; `inherit` on
    non-inherited properties; the 18 non-inherited properties (for example `opacity`,
    `stop-color`, `flood-color`, `text-decoration`) are not inherited.
28. `display: none` on any ancestor removes the subtree; a `visibility: visible` child of a
    hidden group is painted.
29. Animation: active duration with `repeatCount`/`repeatDur`/`end`/`min`/`max` (min > max
    ignored); frozen value at an exact multiple of `dur` uses the end-of-iteration value;
    additive `animateTransform` post-multiplies; `accumulate`; default `calcMode` (`paced` for
    `animateMotion`); default `keyTimes`; `keySplines`; clock-value parsing (`h`, `min`, `s`,
    `ms`, `hh:mm:ss.frac`, `mm:ss.frac`, rejection of fields ≥ 60).
30. `animateMotion`: CTM order `parent · motion · rotate · transform`; `auto-reverse` = auto
    + 180°; precedence `mpath > path > values > from/to`.
