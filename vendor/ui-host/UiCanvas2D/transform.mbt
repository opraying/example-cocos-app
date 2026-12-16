///|
/// A 2D affine transform, the `DOMMatrix` 2D subset: a point maps to
/// `(a x + c y + e, b x + d y + f)`.
#derive(Eq, Debug)
pub(all) struct Transform2D {
  a : Double
  b : Double
  c : Double
  d : Double
  e : Double
  f : Double
}

///|
pub fn Transform2D::identity() -> Transform2D {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0, }
}

///|
pub fn Transform2D::translation(x : Double, y : Double) -> Transform2D {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: x, f: y, }
}

///|
pub fn Transform2D::scaling(sx : Double, sy : Double) -> Transform2D {
  { a: sx, b: 0.0, c: 0.0, d: sy, e: 0.0, f: 0.0, }
}

///|
/// Rotation by `angle` radians, clockwise on screen (y down).
pub fn Transform2D::rotation(angle : Double) -> Transform2D {
  let cs = @math.cos(angle)
  let sn = @math.sin(angle)
  { a: cs, b: sn, c: -sn, d: cs, e: 0.0, f: 0.0, }
}

///|
/// `self` after `m`: `m` applies to a point first (`ctx.transform(m)`).
pub fn Transform2D::multiply(
  self : Transform2D,
  m : Transform2D,
) -> Transform2D {
  {
    a: self.a * m.a + self.c * m.b,
    b: self.b * m.a + self.d * m.b,
    c: self.a * m.c + self.c * m.d,
    d: self.b * m.c + self.d * m.d,
    e: self.a * m.e + self.c * m.f + self.e,
    f: self.b * m.e + self.d * m.f + self.f,
  }
}

///|
pub fn Transform2D::apply(
  self : Transform2D,
  x : Double,
  y : Double,
) -> (Double, Double) {
  (self.a * x + self.c * y + self.e, self.b * x + self.d * y + self.f)
}

///|
pub fn Transform2D::is_identity(self : Transform2D) -> Bool {
  self == Transform2D::identity()
}

///|
/// The inverse, or `None` for a singular transform (a zero scale).
pub fn Transform2D::invert(self : Transform2D) -> Transform2D? {
  let det = self.a * self.d - self.b * self.c
  if det.abs() < 1.0e-12 {
    return None
  }
  let a = self.d / det
  let b = -self.b / det
  let c = -self.c / det
  let d = self.a / det
  Some({
    a,
    b,
    c,
    d,
    e: -(a * self.e + c * self.f),
    f: -(b * self.e + d * self.f),
  })
}

///|
/// `(tx, ty, phi, sx, sy, theta)` with `self` == translate(tx, ty) ·
/// rotate(phi) · scale(sx, sy) · rotate(theta): any affine transform in the
/// translate / rotate / scale operations HDB1 carries (a reflection becomes
/// a negative `sy`).
pub fn Transform2D::decompose(
  self : Transform2D,
) -> (Double, Double, Double, Double, Double, Double) {
  let e = (self.a + self.d) / 2.0
  let f = (self.a - self.d) / 2.0
  let g = (self.b + self.c) / 2.0
  let h = (self.b - self.c) / 2.0
  let q = (e * e + h * h).sqrt()
  let r = (f * f + g * g).sqrt()
  let a1 = @math.atan2(g, f)
  let a2 = @math.atan2(h, e)
  (self.e, self.f, (a2 + a1) / 2.0, q + r, q - r, (a2 - a1) / 2.0)
}
