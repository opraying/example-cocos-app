///|
/// Lossless CSS 2D/3D transform representation, ordered `TransformOp` matrix
/// composition (including `%` translates, `skewX`/`skewY`, non-commutative
/// left-to-right ordering, and `transform-origin`), and W3C QR decomposition.

///|
/// 2D affine view transform decomposed into translation, scale, and rotation (degrees).
#derive(Eq, @debug.Debug)
pub(all) struct Transform2D {
  tx : Double
  ty : Double
  sx : Double
  sy : Double
  rotate_deg : Double
}

///|
/// Identity `Transform2D` (`tx=0, ty=0, sx=1, sy=1, rotate_deg=0`).
pub fn Transform2D::identity() -> Transform2D {
  { tx: 0.0, ty: 0.0, sx: 1.0, sy: 1.0, rotate_deg: 0.0, }
}

///|
/// Return `true` when `self` is the identity transform.
pub fn Transform2D::is_identity(self : Transform2D) -> Bool {
  self.tx == 0.0 &&
  self.ty == 0.0 &&
  self.sx == 1.0 &&
  self.sy == 1.0 &&
  self.rotate_deg == 0.0
}

///|
/// 2D affine transformation matrix `[a c tx; b d ty; 0 0 1]` matching CSS
/// `matrix(a, b, c, d, tx, ty)` and CoreGraphics `CGAffineTransform`.
#derive(Eq, @debug.Debug)
pub(all) struct AffineMatrix2D {
  a : Double
  b : Double
  c : Double
  d : Double
  tx : Double
  ty : Double
}

///|
/// Identity 2D affine matrix.
pub fn AffineMatrix2D::identity() -> AffineMatrix2D {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: 0.0, ty: 0.0, }
}

///|
/// Return `true` when `self` is the identity matrix.
pub fn AffineMatrix2D::is_identity(self : AffineMatrix2D) -> Bool {
  self.a == 1.0 &&
  self.b == 0.0 &&
  self.c == 0.0 &&
  self.d == 1.0 &&
  self.tx == 0.0 &&
  self.ty == 0.0
}

///|
/// Multiply two 2D affine matrices (`self * other`, matching CSS left-to-right composition).
pub fn AffineMatrix2D::mul(
  self : AffineMatrix2D,
  other : AffineMatrix2D,
) -> AffineMatrix2D {
  {
    a: self.a * other.a + self.c * other.b,
    b: self.b * other.a + self.d * other.b,
    c: self.a * other.c + self.c * other.d,
    d: self.b * other.c + self.d * other.d,
    tx: self.a * other.tx + self.c * other.ty + self.tx,
    ty: self.b * other.tx + self.d * other.ty + self.ty,
  }
}

///|
/// Transform point `(x, y)` by `self`.
pub fn AffineMatrix2D::apply_point(
  self : AffineMatrix2D,
  x : Double,
  y : Double,
) -> (Double, Double) {
  (self.a * x + self.c * y + self.tx, self.b * x + self.d * y + self.ty)
}

///|
/// Construct an `AffineMatrix2D` from a legacy `Transform2D` (`T * R * S`).
pub fn AffineMatrix2D::from_transform_2d(tr : Transform2D) -> AffineMatrix2D {
  let rad = tr.rotate_deg * (@math.PI / 180.0)
  let cos_r = if tr.rotate_deg == 0.0 { 1.0 } else { @math.cos(rad) }
  let sin_r = if tr.rotate_deg == 0.0 { 0.0 } else { @math.sin(rad) }
  {
    a: tr.sx * cos_r,
    b: tr.sx * sin_r,
    c: -tr.sy * sin_r,
    d: tr.sy * cos_r,
    tx: tr.tx,
    ty: tr.ty,
  }
}

///|
/// Decomposed 2D affine transform including horizontal shear (`skew_x_deg`),
/// following W3C CSS Transforms Level 1 QR decomposition (`T * R * SkewX * S`).
#derive(Eq, @debug.Debug)
pub(all) struct DecomposedTransform2D {
  tx : Double
  ty : Double
  sx : Double
  sy : Double
  rotate_deg : Double
  skew_x_deg : Double
}

///|
/// Identity `DecomposedTransform2D`.
pub fn DecomposedTransform2D::identity() -> DecomposedTransform2D {
  { tx: 0.0, ty: 0.0, sx: 1.0, sy: 1.0, rotate_deg: 0.0, skew_x_deg: 0.0, }
}

///|
/// Return `true` when `self` is the identity transform.
pub fn DecomposedTransform2D::is_identity(self : DecomposedTransform2D) -> Bool {
  self.tx == 0.0 &&
  self.ty == 0.0 &&
  self.sx == 1.0 &&
  self.sy == 1.0 &&
  self.rotate_deg == 0.0 &&
  self.skew_x_deg == 0.0
}

///|
fn clean_zero(v : Double) -> Double {
  if v.abs() < 1.0e-9 {
    0.0
  } else {
    v
  }
}

///|
/// Decompose `self` into translation, scale, rotation, and X-skew using QR factorization.
pub fn AffineMatrix2D::decompose(
  self : AffineMatrix2D,
) -> DecomposedTransform2D {
  let tx = clean_zero(self.tx)
  let ty = clean_zero(self.ty)
  let a = self.a
  let b = self.b
  let c = self.c
  let d = self.d
  let det = a * d - b * c
  // Preserve axis-aligned reflections (e.g. `-scale-x-100` / `-scale-y-100`) directly.
  if b.abs() < 1.0e-12 && c.abs() < 1.0e-12 && det < 0.0 {
    return {
      tx,
      ty,
      sx: clean_zero(a),
      sy: clean_zero(d),
      rotate_deg: 0.0,
      skew_x_deg: 0.0,
    }
  }
  let sx = (a * a + b * b).sqrt()
  if sx < 1.0e-9 {
    let sy_raw = (c * c + d * d).sqrt()
    let rot = if sy_raw > 1.0e-9 {
      clean_zero(@math.atan2(-c, d) * (180.0 / @math.PI))
    } else {
      0.0
    }
    return {
      tx,
      ty,
      sx: 0.0,
      sy: clean_zero(sy_raw),
      rotate_deg: rot,
      skew_x_deg: 0.0,
    }
  }
  let a0 = a / sx
  let b0 = b / sx
  let shear = a0 * c + b0 * d
  let c1 = c - shear * a0
  let d1 = d - shear * b0
  let mut sy = (c1 * c1 + d1 * d1).sqrt()
  if det < 0.0 {
    sy = -sy
  }
  let rotate_deg = clean_zero(@math.atan2(b0, a0) * (180.0 / @math.PI))
  let skew_x_deg = if sy.abs() > 1.0e-9 {
    clean_zero(@math.atan(shear / sy) * (180.0 / @math.PI))
  } else {
    0.0
  }
  { tx, ty, sx: clean_zero(sx), sy: clean_zero(sy), rotate_deg, skew_x_deg, }
}

///|
/// Project `self` to a legacy `Transform2D` (`tx, ty, sx, sy, rotate_deg`).
pub fn AffineMatrix2D::to_transform_2d(self : AffineMatrix2D) -> Transform2D {
  let d = self.decompose()
  { tx: d.tx, ty: d.ty, sx: d.sx, sy: d.sy, rotate_deg: d.rotate_deg, }
}

///|
fn transform_op_matrix(
  op : @TailwindTokens.TransformOp,
  width : Double,
  height : Double,
) -> AffineMatrix2D {
  match op {
    TranslateX(v) => { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: v, ty: 0.0, }
    TranslateY(v) => { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: 0.0, ty: v, }
    TranslateXPercent(pct) => {
      let tx = width * (pct / 100.0)
      { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx, ty: 0.0, }
    }
    TranslateYPercent(pct) => {
      let ty = height * (pct / 100.0)
      { a: 1.0, b: 0.0, c: 0.0, d: 1.0, tx: 0.0, ty, }
    }
    ScaleX(s) => { a: s, b: 0.0, c: 0.0, d: 1.0, tx: 0.0, ty: 0.0, }
    ScaleY(s) => { a: 1.0, b: 0.0, c: 0.0, d: s, tx: 0.0, ty: 0.0, }
    RotateDeg(deg) | RotateZ(deg) => {
      let rad = deg * (@math.PI / 180.0)
      let cos_r = @math.cos(rad)
      let sin_r = @math.sin(rad)
      { a: cos_r, b: sin_r, c: -sin_r, d: cos_r, tx: 0.0, ty: 0.0, }
    }
    SkewX(deg) => {
      let rad = deg * (@math.PI / 180.0)
      { a: 1.0, b: 0.0, c: @math.tan(rad), d: 1.0, tx: 0.0, ty: 0.0, }
    }
    SkewY(deg) => {
      let rad = deg * (@math.PI / 180.0)
      { a: 1.0, b: @math.tan(rad), c: 0.0, d: 1.0, tx: 0.0, ty: 0.0, }
    }
    // 3D operations are preserved in `ViewVisuals.transform_ops`; their 2D projection is identity.
    TranslateZ(_) | ScaleZ(_) | RotateX(_) | RotateY(_) | Perspective(_) =>
      AffineMatrix2D::identity()
  }
}

///|
/// Compose an ordered list of CSS `TransformOp`s left-to-right into a 2D affine matrix,
/// resolving `TranslateXPercent`/`TranslateYPercent` against `(width, height)`.
pub fn compose_transform_ops(
  ops : ArrayView[@TailwindTokens.TransformOp],
  width~ : Double = 0.0,
  height~ : Double = 0.0,
) -> AffineMatrix2D {
  let mut mat = AffineMatrix2D::identity()
  for op in ops {
    mat = mat.mul(transform_op_matrix(op, width, height))
  }
  mat
}

///|
fn parse_origin_coord(tok : StringView, extent : Double) -> Double? {
  if tok.has_suffix("%") {
    let num_s = tok[:tok.length() - 1]
    let parsed : Double? = Some(@string.parse_double(num_s)) catch { _ => None }
    parsed.map(fn(p) { extent * (p / 100.0) })
  } else if tok.has_suffix("px") {
    let num_s = tok[:tok.length() - 2]
    let parsed : Double? = Some(@string.parse_double(num_s)) catch { _ => None }
    parsed
  } else {
    let parsed : Double? = Some(@string.parse_double(tok)) catch { _ => None }
    parsed
  }
}

///|
fn parse_origin_x(tok : StringView, width : Double) -> Double {
  match tok {
    "left" => 0.0
    "center" => width * 0.5
    "right" => width
    _ => parse_origin_coord(tok, width).unwrap_or(width * 0.5)
  }
}

///|
fn parse_origin_y(tok : StringView, height : Double) -> Double {
  match tok {
    "top" => 0.0
    "center" => height * 0.5
    "bottom" => height
    _ => parse_origin_coord(tok, height).unwrap_or(height * 0.5)
  }
}

///|
/// Parse a CSS `transform-origin` string (e.g. `"center"`, `"top left"`, `"25% 75%"`,
/// `"10px 20px"`) into logical point coordinates `(ox, oy)` relative to `(width, height)`.
/// Defaults to `(width * 0.5, height * 0.5)` when `origin` is `None` or unrecognized.
pub fn parse_transform_origin(
  origin : String?,
  width : Double,
  height : Double,
) -> (Double, Double) {
  guard origin is Some(raw) else { return (width * 0.5, height * 0.5) }
  let toks : Array[StringView] = []
  for part in raw.split(" ") {
    let t = part.trim()
    if !t.is_empty() {
      toks.push(t)
    }
  }
  if toks.is_empty() {
    return (width * 0.5, height * 0.5)
  }
  if toks.length() == 1 {
    match toks[0] {
      "left" => (0.0, height * 0.5)
      "right" => (width, height * 0.5)
      "top" => (width * 0.5, 0.0)
      "bottom" => (width * 0.5, height)
      "center" => (width * 0.5, height * 0.5)
      t => (parse_origin_x(t, width), height * 0.5)
    }
  } else {
    let t0 = toks[0]
    let t1 = toks[1]
    if t0 == "top" || t0 == "bottom" || t1 == "left" || t1 == "right" {
      (parse_origin_x(t1, width), parse_origin_y(t0, height))
    } else {
      (parse_origin_x(t0, width), parse_origin_y(t1, height))
    }
  }
}

///|
fn pivot_matrix_around(
  mat : AffineMatrix2D,
  ox : Double,
  oy : Double,
) -> AffineMatrix2D {
  if ox == 0.0 && oy == 0.0 {
    return mat
  }
  {
    a: mat.a,
    b: mat.b,
    c: mat.c,
    d: mat.d,
    tx: ox + mat.tx - mat.a * ox - mat.c * oy,
    ty: oy + mat.ty - mat.b * ox - mat.d * oy,
  }
}

///|
/// Compose ordered CSS `TransformOp`s pivoted around `origin` (default `"center"` = `(width/2, height/2)`),
/// yielding the top-left-anchored `AffineMatrix2D` (`T(ox, oy) * M * T(-ox, -oy)`).
pub fn compose_transform_ops_around_origin(
  ops : ArrayView[@TailwindTokens.TransformOp],
  width : Double,
  height : Double,
  origin? : String,
) -> AffineMatrix2D {
  let local_mat = compose_transform_ops(ops, width~, height~)
  let (ox, oy) = parse_transform_origin(origin, width, height)
  pivot_matrix_around(local_mat, ox, oy)
}

///|
/// Return `true` when `self` carries any non-identity transform (`transform` or `transform_ops`).
pub fn ViewVisuals::has_transform(self : ViewVisuals) -> Bool {
  !self.transform.is_identity() || !self.transform_ops.is_empty()
}

///|
/// Resolve the final 2D affine matrix for `self` at layout box size `(width, height)`,
/// honoring `transform_ops` (with `%` translates, `skewX`/`skewY`, and exact op order)
/// and `transform_origin`. Set `centered_anchor=true` for hosts whose native anchor
/// point is already `(0.5, 0.5)` (e.g. UIKit / Android).
pub fn ViewVisuals::resolve_transform_matrix(
  self : ViewVisuals,
  width : Double,
  height : Double,
  centered_anchor~ : Bool = false,
) -> AffineMatrix2D {
  let local_mat = if !self.transform_ops.is_empty() {
    compose_transform_ops(self.transform_ops, width~, height~)
  } else if !self.transform.is_identity() {
    AffineMatrix2D::from_transform_2d(self.transform)
  } else {
    return AffineMatrix2D::identity()
  }
  let (ox, oy) = parse_transform_origin(self.transform_origin, width, height)
  if centered_anchor {
    pivot_matrix_around(local_mat, ox - width * 0.5, oy - height * 0.5)
  } else {
    pivot_matrix_around(local_mat, ox, oy)
  }
}

///|
/// Resolve `self`'s transform at layout box size `(width, height)` into a `Transform2D`,
/// expanding any `%` translates (`-translate-x-1/2`, etc.) and respecting op order.
pub fn ViewVisuals::resolve_transform_2d(
  self : ViewVisuals,
  width : Double,
  height : Double,
) -> Transform2D {
  if !self.transform_ops.is_empty() {
    compose_transform_ops(self.transform_ops, width~, height~).to_transform_2d()
  } else {
    self.transform
  }
}

///|
fn extract_transform_2d(
  ops : ArrayView[@TailwindTokens.TransformOp],
) -> Transform2D {
  if ops.is_empty() {
    return Transform2D::identity()
  }
  compose_transform_ops(ops, width=0.0, height=0.0).to_transform_2d()
}

///|
fn transform_2d_to_ops(tr : Transform2D) -> Array[@TailwindTokens.TransformOp] {
  if tr.is_identity() {
    return empty_transform_ops
  }
  let ops : Array[@TailwindTokens.TransformOp] = []
  if tr.tx != 0.0 {
    ops.push(TranslateX(tr.tx))
  }
  if tr.ty != 0.0 {
    ops.push(TranslateY(tr.ty))
  }
  if tr.rotate_deg != 0.0 {
    ops.push(RotateDeg(tr.rotate_deg))
  }
  if tr.sx != 1.0 {
    ops.push(ScaleX(tr.sx))
  }
  if tr.sy != 1.0 {
    ops.push(ScaleY(tr.sy))
  }
  ops
}

///|
fn has_non_decomposable_ops(
  ops : ArrayView[@TailwindTokens.TransformOp],
) -> Bool {
  for op in ops {
    match op {
      TranslateXPercent(_)
      | TranslateYPercent(_)
      | SkewX(_)
      | SkewY(_)
      | TranslateZ(_)
      | ScaleZ(_)
      | RotateX(_)
      | RotateY(_)
      | Perspective(_) => return true
      _ => ()
    }
  }
  false
}
