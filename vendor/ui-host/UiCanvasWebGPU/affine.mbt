///|
/// 2D affine transform `x' = a x + c y + e`, `y' = b x + d y + f` (local
/// DIPs / units to device pixels).
#derive(Eq, Debug)
pub(all) struct CanvasAffine {
  a : Double
  b : Double
  c : Double
  d : Double
  e : Double
  f : Double
}

///|
pub fn CanvasAffine::identity() -> CanvasAffine {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0, }
}

///|
pub fn CanvasAffine::scale(sx : Double, sy : Double) -> CanvasAffine {
  { a: sx, b: 0.0, c: 0.0, d: sy, e: 0.0, f: 0.0, }
}

///|
/// `self` after applying `l` first (Canvas 2D `translate` / `scale` /
/// `rotate` post-multiply the current transform).
pub fn CanvasAffine::then_local(
  self : CanvasAffine,
  l : CanvasAffine,
) -> CanvasAffine {
  {
    a: l.a * self.a + l.b * self.c,
    b: l.a * self.b + l.b * self.d,
    c: l.c * self.a + l.d * self.c,
    d: l.c * self.b + l.d * self.d,
    e: l.e * self.a + l.f * self.c + self.e,
    f: l.e * self.b + l.f * self.d + self.f,
  }
}

///|
pub fn CanvasAffine::translated(
  self : CanvasAffine,
  tx : Double,
  ty : Double,
) -> CanvasAffine {
  {
    ..self,
    e: tx * self.a + ty * self.c + self.e,
    f: tx * self.b + ty * self.d + self.f,
  }
}

///|
pub fn CanvasAffine::apply(
  self : CanvasAffine,
  x : Double,
  y : Double,
) -> (Double, Double) {
  (self.a * x + self.c * y + self.e, self.b * x + self.d * y + self.f)
}

///|
pub fn CanvasAffine::det(self : CanvasAffine) -> Double {
  self.a * self.d - self.b * self.c
}

///|
/// Device pixels per local unit (geometric mean of the axis scales).
pub fn CanvasAffine::px_scale(self : CanvasAffine) -> Double {
  self.det().abs().sqrt()
}

///|
pub fn CanvasAffine::invert(self : CanvasAffine) -> CanvasAffine? {
  let det = self.det()
  if det.abs() < 1.0e-12 {
    return None
  }
  let ia = self.d / det
  let ib = -self.b / det
  let ic = -self.c / det
  let id = self.a / det
  Some({
    a: ia,
    b: ib,
    c: ic,
    d: id,
    e: -(ia * self.e + ic * self.f),
    f: -(ib * self.e + id * self.f),
  })
}

///|
/// No rotation / shear and positive axis scales.
pub fn CanvasAffine::is_axis_aligned(self : CanvasAffine) -> Bool {
  self.b.abs() < 1.0e-9 && self.c.abs() < 1.0e-9 && self.a > 0.0 && self.d > 0.0
}
