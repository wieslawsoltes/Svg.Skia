import SvgSkiaLean.Core.Models.Geometry

/-!
  # SvgSkiaLean.Core.Models.Affine

  Exact affine 2×3 matrices mirroring `ShimSkiaSharp.SKMatrix` (perspective row fixed to
  `0 0 1`, exactly as `SKMatrix.Concat`/`TryInvert` produce). Field order follows SKMatrix:
  `ScaleX SkewX TransX / SkewY ScaleY TransY`.
  This is also the SVG 1.1 `matrix(a b c d e f)` with `a=sx b=ky c=kx d=sy e=tx f=ty`.
-/

namespace SvgSkiaLean.Core.Models.Affine
open SvgSkiaLean.Core.Models.Geometry

structure Mat where
  sx : Rat
  kx : Rat
  tx : Rat
  ky : Rat
  sy : Rat
  ty : Rat
  deriving Repr, DecidableEq, Inhabited

@[ext] theorem Mat.ext' {a b : Mat} (h1 : a.sx = b.sx) (h2 : a.kx = b.kx) (h3 : a.tx = b.tx)
    (h4 : a.ky = b.ky) (h5 : a.sy = b.sy) (h6 : a.ty = b.ty) : a = b := by
  cases a; cases b; simp_all

def Mat.id : Mat := ⟨1, 0, 0, 0, 1, 0⟩
def Mat.translate (x y : Rat) : Mat := ⟨1, 0, x, 0, 1, y⟩
def Mat.scale (x y : Rat) : Mat := ⟨x, 0, 0, 0, y, 0⟩
/-- `SKMatrix.CreateScale(x, y, px, py)`. -/
def Mat.scaleAbout (x y px py : Rat) : Mat := ⟨x, 0, px - x * px, 0, y, py - y * py⟩
def Mat.skew (x y : Rat) : Mat := ⟨1, x, 0, y, 1, 0⟩
/-- Rotation from an exact `(cos, sin)` pair (`SetSinCos`). -/
def Mat.rotCS (c s : Rat) : Mat := ⟨c, -s, 0, s, c, 0⟩
/-- `SetSinCos` with pivot. -/
def Mat.rotCSAbout (c s px py : Rat) : Mat :=
  ⟨c, -s, s * py + (1 - c) * px, s, c, -s * px + (1 - c) * py⟩
/-- SVG `matrix(a b c d e f)`. -/
def Mat.ofSvg (a b c d e f : Rat) : Mat := ⟨a, c, e, b, d, f⟩

/-- `SKMatrix.Concat(a, b)` = `a.PreConcat(b)`: apply `b` first, then `a`. -/
def Mat.concat (a b : Mat) : Mat :=
  ⟨a.sx * b.sx + a.kx * b.ky, a.sx * b.kx + a.kx * b.sy, a.sx * b.tx + a.kx * b.ty + a.tx,
   a.ky * b.sx + a.sy * b.ky, a.ky * b.kx + a.sy * b.sy, a.ky * b.tx + a.sy * b.ty + a.ty⟩

def Mat.map (m : Mat) (p : Point) : Point :=
  ⟨p.x * m.sx + p.y * m.kx + m.tx, p.x * m.ky + p.y * m.sy + m.ty⟩

def Mat.det (m : Mat) : Rat := m.sx * m.sy - m.kx * m.ky

/-- `SKMatrix.TryInvert` (returns `none` exactly when `det = 0`). -/
def Mat.inv? (m : Mat) : Option Mat :=
  if m.det = 0 then none else
    let d := m.det⁻¹
    some ⟨m.sy * d, -m.kx * d, (m.kx * m.ty - m.sy * m.tx) * d,
          -m.ky * d, m.sx * d, (m.ky * m.tx - m.sx * m.ty) * d⟩

theorem concat_assoc (a b c : Mat) : (a.concat b).concat c = a.concat (b.concat c) := by
  ext <;> simp only [Mat.concat] <;> grind

theorem concat_id_left (a : Mat) : Mat.id.concat a = a := by
  ext <;> simp only [Mat.concat, Mat.id] <;> grind

theorem concat_id_right (a : Mat) : a.concat Mat.id = a := by
  ext <;> simp only [Mat.concat, Mat.id] <;> grind

theorem map_concat (a b : Mat) (p : Point) : (a.concat b).map p = a.map (b.map p) := by
  simp [Mat.map, Mat.concat]; constructor <;> grind

theorem map_id (p : Point) : Mat.id.map p = p := by
  cases p; simp only [Mat.map, Mat.id, Point.mk.injEq]; constructor <;> grind

theorem det_concat (a b : Mat) : (a.concat b).det = a.det * b.det := by
  simp [Mat.det, Mat.concat]; grind

theorem det_id : Mat.id.det = 1 := by simp only [Mat.det, Mat.id]; grind

theorem inv_none_iff (m : Mat) : m.inv? = none ↔ m.det = 0 := by
  unfold Mat.inv?; split <;> simp_all

theorem inv_concat_left {m i : Mat} (h : m.inv? = some i) : i.concat m = Mat.id := by
  unfold Mat.inv? at h
  split at h
  · cases h
  · rename_i hd
    cases h
    unfold Mat.det at hd
    have hinv : (m.sx * m.sy - m.kx * m.ky) * (m.sx * m.sy - m.kx * m.ky)⁻¹ = 1 :=
      Rat.mul_inv_cancel _ hd
    ext <;> simp only [Mat.concat, Mat.id, Mat.det] <;> grind

theorem inv_concat_right {m i : Mat} (h : m.inv? = some i) : m.concat i = Mat.id := by
  unfold Mat.inv? at h
  split at h
  · cases h
  · rename_i hd
    cases h
    unfold Mat.det at hd
    have hinv : (m.sx * m.sy - m.kx * m.ky) * (m.sx * m.sy - m.kx * m.ky)⁻¹ = 1 :=
      Rat.mul_inv_cancel _ hd
    ext <;> simp only [Mat.concat, Mat.id, Mat.det] <;> grind

/-- Inverse round-trips every point. -/
theorem inv_map_roundtrip {m i : Mat} (h : m.inv? = some i) (p : Point) : i.map (m.map p) = p := by
  rw [← map_concat, inv_concat_left h, map_id]

theorem translate_concat (a b c d : Rat) :
    (Mat.translate a b).concat (Mat.translate c d) = Mat.translate (a + c) (b + d) := by
  ext <;> simp only [Mat.concat, Mat.translate] <;> grind

theorem scale_concat (a b c d : Rat) :
    (Mat.scale a b).concat (Mat.scale c d) = Mat.scale (a * c) (b * d) := by
  ext <;> simp only [Mat.concat, Mat.scale] <;> grind

/-- `CreateScale(x,y,px,py)` = translate(p) ∘ scale ∘ translate(-p), so it fixes the pivot. -/
theorem scale_about_eq (x y px py : Rat) :
    Mat.scaleAbout x y px py =
      ((Mat.translate px py).concat (Mat.scale x y)).concat (Mat.translate (-px) (-py)) := by
  ext <;> simp only [Mat.scaleAbout, Mat.concat, Mat.translate, Mat.scale] <;> grind

theorem scale_about_fixes_pivot (x y px py : Rat) :
    (Mat.scaleAbout x y px py).map ⟨px, py⟩ = ⟨px, py⟩ := by
  simp [Mat.map, Mat.scaleAbout]; constructor <;> grind

theorem rot_about_fixes_pivot (c s px py : Rat) :
    (Mat.rotCSAbout c s px py).map ⟨px, py⟩ = ⟨px, py⟩ := by
  simp [Mat.map, Mat.rotCSAbout]; constructor <;> grind

theorem rot_det_one {c s : Rat} (h : c * c + s * s = 1) : (Mat.rotCS c s).det = 1 := by
  simp [Mat.det, Mat.rotCS]; grind

/-- Rotation is an isometry (squared distance from origin preserved). -/
theorem rot_isometry {c s : Rat} (h : c * c + s * s = 1) (p : Point) :
    let q := (Mat.rotCS c s).map p
    q.x * q.x + q.y * q.y = p.x * p.x + p.y * p.y := by
  simp only [Mat.map, Mat.rotCS]
  have e : ∀ x y : Rat, (x * c + y * -s + 0) * (x * c + y * -s + 0) +
      (x * s + y * c + 0) * (x * s + y * c + 0) = (c * c + s * s) * (x * x + y * y) := by
    intro x y; grind
  rw [e, h]; grind

theorem rot_compose {c1 s1 c2 s2 : Rat} :
    (Mat.rotCS c1 s1).concat (Mat.rotCS c2 s2) =
      Mat.rotCS (c1 * c2 - s1 * s2) (s1 * c2 + c1 * s2) := by
  ext <;> simp only [Mat.concat, Mat.rotCS] <;> grind

theorem of_svg_map (a b c d e f : Rat) (p : Point) :
    (Mat.ofSvg a b c d e f).map p = ⟨a * p.x + c * p.y + e, b * p.x + d * p.y + f⟩ := by
  simp [Mat.map, Mat.ofSvg]; constructor <;> grind

/-- Singular matrices (e.g. `scale(0)`) have no inverse — callers must handle `TryInvert=false`. -/
theorem scale_zero_singular (y : Rat) : (Mat.scale 0 y).inv? = none := by
  rw [inv_none_iff]; simp only [Mat.det, Mat.scale]; grind

end SvgSkiaLean.Core.Models.Affine
