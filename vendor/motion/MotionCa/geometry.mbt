///|
fn mutable_path() -> @Objc2Runtime.CFRetained[@CoreGraphics.CGMutablePath] {
  match @CoreGraphics.cg_path_create_mutable() {
    Some(path) => path
    None => abort("CGPathCreateMutable")
  }
}

///|
/// A core path as a Core Graphics path (same elements, so per-point
/// interpolation between compatible paths is exact).
pub fn cg_path(
  path : @MotionCore.Path,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGMutablePath] {
  let retained = mutable_path()
  let p = Some(retained.raw())
  for c in path.contours {
    @CoreGraphics.cg_path_move_to_point(p, None, c.start.0, c.start.1)
    for s in c.segments {
      match s {
        Line(x, y) => @CoreGraphics.cg_path_add_line_to_point(p, None, x, y)
        Cubic(x1, y1, x2, y2, x, y) =>
          @CoreGraphics.cg_path_add_curve_to_point(
            p,
            None,
            x1,
            y1,
            x2,
            y2,
            x,
            y,
          )
      }
    }
    if c.closed {
      @CoreGraphics.cg_path_close_subpath(p)
    }
  }
  retained
}

///|
pub fn outline_path(
  geometry : @MotionLower.Geometry,
) -> @Objc2Runtime.CFRetained[@CoreGraphics.CGMutablePath] {
  cg_path(geometry.path())
}

///|
/// The path flattened to points, `steps` per curve. Core Animation may hand
/// back an interpolated path with lines turned into cubics or the reverse, so
/// outlines are compared as shapes, not element lists.
pub fn path_polyline(
  path : @CoreGraphics.CGPath,
  steps~ : Int32 = 24,
) -> Array[(Double, Double)] {
  let out = []
  let current = Ref((0.0, 0.0))
  let start = Ref((0.0, 0.0))
  path.apply_with_block(element => {
    let kind = element.read_i32(offset=0L)
    let points = element.read_ptr(1L)
    let pt = (i : Int32) => {
      (
        points.read_f64(offset=(i * 16).to_int64()),
        points.read_f64(offset=(i * 16 + 8).to_int64()),
      )
    }
    if kind == @CoreGraphics.kCGPathElementMoveToPoint {
      current.val = pt(0)
      start.val = pt(0)
      out.push(pt(0))
    } else if kind == @CoreGraphics.kCGPathElementAddLineToPoint {
      current.val = pt(0)
      out.push(pt(0))
    } else if kind == @CoreGraphics.kCGPathElementCloseSubpath {
      current.val = start.val
      out.push(start.val)
    } else {
      let quad = kind == @CoreGraphics.kCGPathElementAddQuadCurveToPoint
      let (x0, y0) = current.val
      let (c1, c2, end) = if quad {
        let (qx, qy) = pt(0)
        let (ex, ey) = pt(1)
        (
          (x0 + 2.0 / 3.0 * (qx - x0), y0 + 2.0 / 3.0 * (qy - y0)),
          (ex + 2.0 / 3.0 * (qx - ex), ey + 2.0 / 3.0 * (qy - ey)),
          (ex, ey),
        )
      } else {
        (pt(0), pt(1), pt(2))
      }
      for k in 1..<=steps {
        let s = k.to_double() / steps.to_double()
        let u = 1.0 - s
        let b0 = u * u * u
        let b1 = 3.0 * u * u * s
        let b2 = 3.0 * u * s * s
        let b3 = s * s * s
        out.push(
          (
            b0 * x0 + b1 * c1.0 + b2 * c2.0 + b3 * end.0,
            b0 * y0 + b1 * c1.1 + b2 * c2.1 + b3 * end.1,
          ),
        )
      }
      current.val = end
    }
  })
  out
}

///|
fn segment_distance(
  p : (Double, Double),
  a : (Double, Double),
  b : (Double, Double),
) -> Double {
  let (dx, dy) = (b.0 - a.0, b.1 - a.1)
  let len2 = dx * dx + dy * dy
  let t = if len2 <= 0.0 {
    0.0
  } else {
    let raw = ((p.0 - a.0) * dx + (p.1 - a.1) * dy) / len2
    if raw < 0.0 {
      0.0
    } else if raw > 1.0 {
      1.0
    } else {
      raw
    }
  }
  let (x, y) = (a.0 + t * dx - p.0, a.1 + t * dy - p.1)
  (x * x + y * y).sqrt()
}

///|
fn directed(a : Array[(Double, Double)], b : Array[(Double, Double)]) -> Double {
  let mut worst = 0.0
  for p in a {
    let mut best = 1.0 / 0.0
    for i in 0..<(b.length() - 1) {
      let d = segment_distance(p, b[i], b[i + 1])
      if d < best {
        best = d
      }
    }
    if b.length() == 1 {
      best = segment_distance(p, b[0], b[0])
    }
    if best > worst {
      worst = best
    }
  }
  worst
}

///|
/// Symmetric Hausdorff distance between two flattened paths.
pub fn shape_distance(
  a : Array[(Double, Double)],
  b : Array[(Double, Double)],
) -> Double {
  if a.is_empty() || b.is_empty() {
    return if a.length() == b.length() { 0.0 } else { 1.0 / 0.0 }
  }
  let x = directed(a, b)
  let y = directed(b, a)
  if x > y {
    x
  } else {
    y
  }
}
