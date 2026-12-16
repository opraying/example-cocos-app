///|
/// Path morph and warp, adapted for the structured Contour/Segment Path.
/// Algorithms follow remotion.mbt/paths `interpolate_path` / `warp_path`
/// (MIT; paths/LICENSE.md). Remotion transitions/core/noise are not used.

///|
/// Morph `a` into `b` at `t` in `[0, 1]`. Ends return the original paths;
/// in between, `Path::compatible` aligns topology then control points lerp.
/// Matches remotion `interpolate_path` behaviour on structured paths.
pub fn Path::interpolate(a : Path, b : Path, t : Double) -> Path {
  if t <= 0.0 {
    return a
  }
  if t >= 1.0 {
    return b
  }
  let (ca, cb) = Path::compatible(a, b)
  match mix(Path(ca), Path(cb), t) {
    Path(p) => p
    _ => ca
  }
}

///|
/// Axis-aligned bounds of every control point, or `(0,0,0,0)` when empty.
pub fn Path::bounds(self : Path) -> (Double, Double, Double, Double) {
  let contours = self.contours
  if contours.is_empty() {
    return (0.0, 0.0, 0.0, 0.0)
  }
  let mut x1 = contours[0].start.0
  let mut y1 = contours[0].start.1
  let mut x2 = x1
  let mut y2 = y1
  for c in contours {
    let sx = c.start.0
    let sy = c.start.1
    if sx < x1 {
      x1 = sx
    }
    if sy < y1 {
      y1 = sy
    }
    if sx > x2 {
      x2 = sx
    }
    if sy > y2 {
      y2 = sy
    }
    for seg in c.segments {
      match seg {
        Line(x, y) => {
          if x < x1 {
            x1 = x
          }
          if y < y1 {
            y1 = y
          }
          if x > x2 {
            x2 = x
          }
          if y > y2 {
            y2 = y
          }
        }
        Cubic(ax, ay, bx, by, x, y) => {
          if ax < x1 {
            x1 = ax
          }
          if ay < y1 {
            y1 = ay
          }
          if ax > x2 {
            x2 = ax
          }
          if ay > y2 {
            y2 = ay
          }
          if bx < x1 {
            x1 = bx
          }
          if by < y1 {
            y1 = by
          }
          if bx > x2 {
            x2 = bx
          }
          if by > y2 {
            y2 = by
          }
          if x < x1 {
            x1 = x
          }
          if y < y1 {
            y1 = y
          }
          if x > x2 {
            x2 = x
          }
          if y > y2 {
            y2 = y
          }
        }
      }
    }
  }
  (x1, y1, x2, y2)
}

///|
fn chord_len(pts : Array[(Double, Double)]) -> Double {
  let a = pts[0]
  let b = pts[pts.length() - 1]
  dist(a, b)
}

///|
/// de Casteljau split of a polyline of control points (line = 2, cubic = 4).
fn warp_split_pts(
  p : Array[(Double, Double)],
  t : Double,
) -> (Array[(Double, Double)], Array[(Double, Double)]) {
  let seg0 = []
  let seg1 = []
  let orders = [p]
  while orders.length() < p.length() {
    let q = orders[orders.length() - 1]
    let r = []
    for i in 1..<q.length() {
      let q0 = q[i - 1]
      let q1 = q[i]
      r.push((q0.0 + (q1.0 - q0.0) * t, q0.1 + (q1.1 - q0.1) * t))
    }
    orders.push(r)
  }
  for i in 0..<orders.length() {
    seg0.push(orders[i][0])
    seg1.push(orders[orders.length() - 1 - i][i])
  }
  (seg0, seg1)
}

///|
fn interpolate_until(
  points : Array[(Double, Double)],
  threshold : Double,
) -> Array[Array[(Double, Double)]] {
  let stack = [points]
  let segments = []
  while stack.pop() is Some(current) {
    if chord_len(current) > threshold && current.length() >= 2 {
      let (left, right) = warp_split_pts(current, 0.5)
      stack.push(right)
      stack.push(left)
    } else {
      segments.push(current)
    }
  }
  segments
}

///|
fn pts_to_segment(pts : Array[(Double, Double)]) -> Segment {
  match pts.length() {
    2 => Line(pts[1].0, pts[1].1)
    4 => Cubic(pts[1].0, pts[1].1, pts[2].0, pts[2].1, pts[3].0, pts[3].1)
    3 => {
      // Treat quadratic controls as a cubic (same as Path::quad_to).
      let p0 = pts[0]
      let q = pts[1]
      let p = pts[2]
      Cubic(
        p0.0 + 2.0 / 3.0 * (q.0 - p0.0),
        p0.1 + 2.0 / 3.0 * (q.1 - p0.1),
        p.0 + 2.0 / 3.0 * (q.0 - p.0),
        p.1 + 2.0 / 3.0 * (q.1 - p.1),
        p.0,
        p.1,
      )
    }
    _ => Line(pts[pts.length() - 1].0, pts[pts.length() - 1].1)
  }
}

///|
fn subdivide_contour(c : Contour, threshold : Double) -> Contour {
  let segments = []
  let mut at = c.start
  for s in c.segments {
    let pts = [at]
    match s {
      Line(x, y) => pts.push((x, y))
      Cubic(x1, y1, x2, y2, x, y) => {
        pts.push((x1, y1))
        pts.push((x2, y2))
        pts.push((x, y))
      }
    }
    for piece in interpolate_until(pts, threshold) {
      segments.push(pts_to_segment(piece))
    }
    at = s.end()
  }
  { start: c.start, segments, closed: c.closed, }
}

///|
fn map_contour(
  c : Contour,
  transformer : ((Double, Double)) -> (Double, Double),
) -> Contour {
  let start = transformer(c.start)
  let segments = c.segments.map(s => {
    match s {
      Line(x, y) => {
        let p = transformer((x, y))
        Line(p.0, p.1)
      }
      Cubic(x1, y1, x2, y2, x, y) => {
        let c1 = transformer((x1, y1))
        let c2 = transformer((x2, y2))
        let p = transformer((x, y))
        Cubic(c1.0, c1.1, c2.0, c2.1, p.0, p.1)
      }
    }
  })
  { start, segments, closed: c.closed, }
}

///|
/// Remap every control point. Lines and cubics are first subdivided until
/// each piece's end-to-end chord is shorter than `threshold` (defaults to
/// 1% of the longer side of the path bounds). Adapted from remotion
/// `warp_path`.
pub fn Path::warp(
  self : Path,
  transformer : ((Double, Double)) -> (Double, Double),
  threshold? : Double,
) -> Path {
  let thr = match threshold {
    Some(t) => t
    None => {
      let (x1, y1, x2, y2) = self.bounds()
      let longer = if x2 - x1 > y2 - y1 { x2 - x1 } else { y2 - y1 }
      if longer <= 0.0 {
        1.0
      } else {
        longer * 0.01
      }
    }
  }
  let contours = self.contours.map(c => {
    map_contour(subdivide_contour(c, thr), transformer)
  })
  { contours, }
}

///|
/// Apply an affine matrix to every control point (no subdivision).
pub fn Path::transform(self : Path, m : Matrix) -> Path {
  self.warp(p => m.apply(p.0, p.1), threshold=1.0e9)
}

///|
fn fmt_path_num(x : Double, places : Int32) -> String {
  let mut p = 1
  for _ in 0..<places {
    p = p * 10
  }
  let scaled = (x.abs() * p.to_double() + 0.5).to_int64()
  let whole = scaled / p.to_int64()
  let frac = (scaled % p.to_int64()).to_int()
  let sign = if x < 0.0 && scaled != 0L { "-" } else { "" }
  if frac == 0 {
    return "\{sign}\{whole}"
  }
  let mut digits = frac.to_string()
  while digits.length() < places {
    digits = "0\{digits}"
  }
  while digits.has_suffix("0") {
    digits = digits[:digits.length() - 1].to_owned()
  }
  "\{sign}\{whole}.\{digits}"
}

///|
/// SVG path `d` attribute: absolute M/L/C/Z for every contour.
/// Precision defaults to 3 decimal places (motionir svg lower style).
pub fn Path::to_svg_d(self : Path, precision~ : Int32 = 3) -> String {
  let n = (x : Double) => fmt_path_num(x, precision)
  let out = StringBuilder()
  let mut first = true
  for c in self.contours {
    if !first {
      out.write_string(" ")
    }
    first = false
    out.write_string("M\{n(c.start.0)} \{n(c.start.1)}")
    for s in c.segments {
      match s {
        Line(x, y) => out.write_string("L\{n(x)} \{n(y)}")
        Cubic(x1, y1, x2, y2, x, y) =>
          out.write_string(
            "C\{n(x1)} \{n(y1)} \{n(x2)} \{n(y2)} \{n(x)} \{n(y)}",
          )
      }
    }
    if c.closed {
      out.write_string("Z")
    }
  }
  out.to_string()
}

///|
/// Small SVG that shows `Path::interpolate` at several `t` and a `Path::warp`
/// sine remap — for film/recording smoke checks, not a scene.
pub fn morph_warp_demo_svg() -> String {
  let a = Path::oval(120.0, 80.0)
  let b = Path::round_rect(120.0, 80.0, 16.0)
  let line = Path::new().move_to(0.0, 30.0).line_to(200.0, 30.0)
  let warped = line.warp(
    p => (p.0, p.1 + 14.0 * @math.sin(p.0 / 18.0)),
    threshold=6.0,
  )
  let out = StringBuilder()
  out.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 640 280\" width=\"640\" height=\"280\">",
  )
  out.write_string("<title>mbt-motion Path::interpolate + Path::warp</title>")
  out.write_string("<rect width=\"100%\" height=\"100%\" fill=\"#0f1115\"/>")
  out.write_string(
    "<text x=\"24\" y=\"36\" fill=\"#e8eaed\" font-family=\"ui-sans-serif,system-ui\" font-size=\"18\">Path::interpolate (oval → round_rect) · Path::warp (sine)</text>",
  )
  let samples = [0.0, 0.35, 0.65, 1.0]
  for i, t in samples {
    let p = Path::interpolate(a, b, t)
    let x = 24.0 + i.to_double() * 150.0
    out.write_string("<g transform=\"translate(\{fmt_path_num(x, 1)} 70)\">")
    out.write_string(
      "<path fill=\"none\" stroke=\"#5ac8fa\" stroke-width=\"3\" d=\"\{p.to_svg_d()}\"/>",
    )
    out.write_string(
      "<text x=\"0\" y=\"110\" fill=\"#9aa0a6\" font-size=\"12\">t=\{fmt_path_num(t, 2)}</text>",
    )
    out.write_string("</g>")
  }
  out.write_string("<g transform=\"translate(24 200)\">")
  out.write_string(
    "<path fill=\"none\" stroke=\"#bf5af2\" stroke-width=\"3\" d=\"\{warped.to_svg_d()}\"/>",
  )
  out.write_string(
    "<text x=\"0\" y=\"60\" fill=\"#9aa0a6\" font-size=\"12\">warp: y += 14*sin(x/18), threshold=6</text>",
  )
  out.write_string("</g></svg>\n")
  out.to_string()
}
