///|
#derive(Eq, Debug)
pub(all) enum Segment {
  Line(Double, Double)
  Cubic(Double, Double, Double, Double, Double, Double)
}

///|
#derive(Eq, Debug)
pub(all) struct Contour {
  mut start : (Double, Double)
  segments : Array[Segment]
  mut closed : Bool
}

///|
/// Cubic Bezier contours in the node's local space.
#derive(Eq, Debug)
pub(all) struct Path {
  contours : Array[Contour]
}

///|
pub fn Path::new() -> Path {
  { contours: [], }
}

///|
fn Path::current(self : Path) -> Contour {
  if self.contours.is_empty() {
    self.contours.push({ start: (0.0, 0.0), segments: [], closed: false, })
  }
  self.contours[self.contours.length() - 1]
}

///|
pub fn Path::move_to(self : Path, x : Double, y : Double) -> Path {
  self.contours.push({ start: (x, y), segments: [], closed: false, })
  self
}

///|
pub fn Path::line_to(self : Path, x : Double, y : Double) -> Path {
  self.current().segments.push(Line(x, y))
  self
}

///|
pub fn Path::cubic_to(
  self : Path,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  x : Double,
  y : Double,
) -> Path {
  self.current().segments.push(Cubic(x1, y1, x2, y2, x, y))
  self
}

///|
/// Quadratic curve, stored as the equivalent cubic.
pub fn Path::quad_to(
  self : Path,
  qx : Double,
  qy : Double,
  x : Double,
  y : Double,
) -> Path {
  let (x0, y0) = self.current().end()
  self.cubic_to(
    x0 + 2.0 / 3.0 * (qx - x0),
    y0 + 2.0 / 3.0 * (qy - y0),
    x + 2.0 / 3.0 * (qx - x),
    y + 2.0 / 3.0 * (qy - y),
    x,
    y,
  )
}

///|
pub fn Path::close(self : Path) -> Path {
  self.current().closed = true
  self
}

///|
pub fn Path::polygon(
  points : Array[(Double, Double)],
  closed~ : Bool = true,
) -> Path {
  let p = Path::new()
  for i, pt in points {
    if i == 0 {
      ignore(p.move_to(pt.0, pt.1))
    } else {
      ignore(p.line_to(pt.0, pt.1))
    }
  }
  if closed && !points.is_empty() {
    ignore(p.close())
  }
  p
}

///|
let kappa : Double = 0.5522847498307936

///|
/// The outline of a rect with rounded corners in `[0, w] x [0, h]`: always
/// the same elements, so outlines of any size and radius interpolate.
pub fn Path::round_rect(w : Double, h : Double, r : Double) -> Path {
  let k = kappa * r
  Path::new()
  .move_to(r, 0.0)
  .line_to(w - r, 0.0)
  .cubic_to(w - r + k, 0.0, w, r - k, w, r)
  .line_to(w, h - r)
  .cubic_to(w, h - r + k, w - r + k, h, w - r, h)
  .line_to(r, h)
  .cubic_to(r - k, h, 0.0, h - r + k, 0.0, h - r)
  .line_to(0.0, r)
  .cubic_to(0.0, r - k, r - k, 0.0, r, 0.0)
  .close()
}

///|
/// The ellipse inscribed in `[0, w] x [0, h]`, starting at 3 o'clock.
pub fn Path::oval(w : Double, h : Double) -> Path {
  let (cx, cy, rx, ry) = (w / 2.0, h / 2.0, w / 2.0, h / 2.0)
  let (kx, ky) = (kappa * rx, kappa * ry)
  Path::new()
  .move_to(cx + rx, cy)
  .cubic_to(cx + rx, cy + ky, cx + kx, cy + ry, cx, cy + ry)
  .cubic_to(cx - kx, cy + ry, cx - rx, cy + ky, cx - rx, cy)
  .cubic_to(cx - rx, cy - ky, cx - kx, cy - ry, cx, cy - ry)
  .cubic_to(cx + kx, cy - ry, cx + rx, cy - ky, cx + rx, cy)
  .close()
}

///|
pub fn Segment::end(self : Segment) -> (Double, Double) {
  match self {
    Line(x, y) | Cubic(_, _, _, _, x, y) => (x, y)
  }
}

///|
pub fn Contour::end(self : Contour) -> (Double, Double) {
  if self.segments.is_empty() {
    self.start
  } else {
    self.segments[self.segments.length() - 1].end()
  }
}

///|
fn Path::points_into(self : Path, out : Array[Double]) -> Unit {
  for c in self.contours {
    out.push(c.start.0)
    out.push(c.start.1)
    for s in c.segments {
      match s {
        Line(x, y) => {
          out.push(x)
          out.push(y)
        }
        Cubic(a, b, c, d, x, y) => {
          out.push(a)
          out.push(b)
          out.push(c)
          out.push(d)
          out.push(x)
          out.push(y)
        }
      }
    }
  }
}

///|
fn Path::with_points(self : Path, p : ArrayView[Double]) -> Path {
  let mut i = 0
  let contours = self.contours.map(c => {
    let start = (p[i], p[i + 1])
    i += 2
    let segments = c.segments.map(s => {
      match s {
        Line(_, _) => {
          i += 2
          Segment::Line(p[i - 2], p[i - 1])
        }
        Cubic(_) => {
          i += 6
          Cubic(p[i - 6], p[i - 5], p[i - 4], p[i - 3], p[i - 2], p[i - 1])
        }
      }
    })
    { start, segments, closed: c.closed, }
  })
  { contours, }
}

///|
/// Same contours, closed flags and segment kinds: the paths interpolate
/// point by point (and so does Core Animation).
pub fn Path::same_structure(self : Path, other : Path) -> Bool {
  if self.contours.length() != other.contours.length() {
    return false
  }
  for i, a in self.contours {
    let b = other.contours[i]
    if a.closed != b.closed || a.segments.length() != b.segments.length() {
      return false
    }
    for j, s in a.segments {
      if (s is Line(_, _)) != (b.segments[j] is Line(_, _)) {
        return false
      }
    }
  }
  true
}

///|
fn as_cubic(from : (Double, Double), s : Segment) -> Segment {
  match s {
    Cubic(_) => s
    Line(x, y) => {
      let (x0, y0) = from
      Cubic(
        x0 + (x - x0) / 3.0,
        y0 + (y - y0) / 3.0,
        x0 + 2.0 * (x - x0) / 3.0,
        y0 + 2.0 * (y - y0) / 3.0,
        x,
        y,
      )
    }
  }
}

///|
fn split_half(from : (Double, Double), s : Segment) -> (Segment, Segment) {
  guard s is Cubic(x1, y1, x2, y2, x3, y3) else { abort("split a line") }
  let m = (a : Double, b : Double) => (a + b) / 2.0
  let (x0, y0) = from
  let (ax, ay) = (m(x0, x1), m(y0, y1))
  let (bx, by) = (m(x1, x2), m(y1, y2))
  let (cx, cy) = (m(x2, x3), m(y2, y3))
  let (dx, dy) = (m(ax, bx), m(ay, by))
  let (ex, ey) = (m(bx, cx), m(by, cy))
  let (fx, fy) = (m(dx, ex), m(dy, ey))
  (Cubic(ax, ay, dx, dy, fx, fy), Cubic(ex, ey, cx, cy, x3, y3))
}

///|
fn cubic_contour(c : Contour, closed : Bool) -> Contour {
  let segments = []
  let mut at = c.start
  for s in c.segments {
    segments.push(as_cubic(at, s))
    at = s.end()
  }
  if closed && !c.closed {
    segments.push(as_cubic(at, Line(c.start.0, c.start.1)))
  }
  { start: c.start, segments, closed, }
}

///|
/// Splits the longest segments until the contour has `n` of them.
fn grow(c : Contour, n : Int32) -> Contour {
  let segments = c.segments.copy()
  if segments.is_empty() {
    for _ in 0..<n {
      segments.push(
        Cubic(c.start.0, c.start.1, c.start.0, c.start.1, c.start.0, c.start.1),
      )
    }
    return { start: c.start, segments, closed: c.closed, }
  }
  while segments.length() < n {
    let mut best = 0
    let mut best_len = -1.0
    let mut at = c.start
    let mut best_from = at
    for i, s in segments {
      let (x, y) = s.end()
      let len = ((x - at.0) * (x - at.0) + (y - at.1) * (y - at.1)).sqrt()
      if len > best_len {
        best_len = len
        best = i
        best_from = at
      }
      at = (x, y)
    }
    let (l, r) = split_half(best_from, segments[best])
    segments[best] = l
    segments.insert(best + 1, r)
  }
  { start: c.start, segments, closed: c.closed, }
}

///|
/// Rotate a closed contour so segment `k` becomes the first. Open contours
/// are unchanged.
fn rotate_contour(c : Contour, k : Int32) -> Contour {
  let n = c.segments.length()
  if !c.closed || n == 0 {
    return c
  }
  let mut kk = k % n
  if kk < 0 {
    kk = kk + n
  }
  if kk == 0 {
    return c
  }
  let mut at = c.start
  for i in 0..<kk {
    at = c.segments[i].end()
  }
  let segments = []
  for i in 0..<n {
    segments.push(c.segments[(i + kk) % n])
  }
  { start: at, segments, closed: true, }
}

///|
/// Correspondence cost between two same-length cubic contours: squared
/// distance of starts, ends and cubic handles.
fn contour_pair_cost(a : Contour, b : Contour) -> Double {
  let mut cost = dist(a.start, b.start)
  cost = cost * cost
  let mut at_a = a.start
  let mut at_b = b.start
  let n = a.segments.length()
  for i in 0..<n {
    match (a.segments[i], b.segments[i]) {
      (Cubic(x1, y1, x2, y2, x, y), Cubic(u1, v1, u2, v2, ux, uy)) => {
        let d1 = dist((x1, y1), (u1, v1))
        let d2 = dist((x2, y2), (u2, v2))
        let d3 = dist((x, y), (ux, uy))
        cost = cost + d1 * d1 + d2 * d2 + d3 * d3
        at_a = (x, y)
        at_b = (ux, uy)
      }
      (sa, sb) => {
        let ea = sa.end()
        let eb = sb.end()
        let d = dist(ea, eb)
        cost = cost + d * d
        at_a = ea
        at_b = eb
      }
    }
  }
  ignore(at_a)
  ignore(at_b)
  cost
}

///|
/// Reverse a closed contour's winding, keeping the same start point.
fn reverse_contour(c : Contour) -> Contour {
  if !c.closed || c.segments.is_empty() {
    return c
  }
  let n = c.segments.length()
  let froms = [c.start]
  let mut at = c.start
  for s in c.segments {
    at = s.end()
    froms.push(at)
  }
  let segments = []
  for j in 0..<n {
    let i = n - 1 - j
    let to = froms[i]
    match c.segments[i] {
      Line(_) => segments.push(Line(to.0, to.1))
      Cubic(x1, y1, x2, y2, _x, _y) =>
        segments.push(Cubic(x2, y2, x1, y1, to.0, to.1))
    }
  }
  { start: c.start, segments, closed: true, }
}

///|
/// For two closed contours of equal length, cyclically rotate (and maybe
/// reverse) `a` so its vertices best match `b`.
fn align_closed_starts(a : Contour, b : Contour) -> Contour {
  if !(a.closed && b.closed) {
    return a
  }
  let n = a.segments.length()
  if n == 0 || n != b.segments.length() {
    return a
  }
  fn best_rotation(src : Contour) -> (Contour, Double) {
    let mut best_c = src
    let mut best = contour_pair_cost(src, b)
    for k in 1..<n {
      let rotated = rotate_contour(src, k)
      let c = contour_pair_cost(rotated, b)
      if c < best {
        best = c
        best_c = rotated
      }
    }
    (best_c, best)
  }
  let (fwd, cf) = best_rotation(a)
  let (rev, cr) = best_rotation(reverse_contour(a))
  if cr < cf {
    rev
  } else {
    fwd
  }
}

///|
/// Rewrites `a` and `b` (same shapes) to one structure so they morph:
/// lines become cubics, the contour with fewer segments is subdivided,
/// a missing contour is a point at the other's start, and an open contour
/// paired with a closed one gets its closing segment.
pub fn Path::compatible(a : Path, b : Path) -> (Path, Path) {
  let n = if a.contours.length() > b.contours.length() {
    a.contours.length()
  } else {
    b.contours.length()
  }
  let point = (c : Contour) => {
    start: c.start,
    segments: [],
    closed: c.closed,
  }
  let ca = []
  let cb = []
  for i in 0..<n {
    let x = if i < a.contours.length() {
      a.contours[i]
    } else {
      point(b.contours[i])
    }
    let y = if i < b.contours.length() {
      b.contours[i]
    } else {
      point(a.contours[i])
    }
    let closed = x.closed || y.closed
    let x = cubic_contour(x, closed)
    let y = cubic_contour(y, closed)
    let m = if x.segments.length() > y.segments.length() {
      x.segments.length()
    } else {
      y.segments.length()
    }
    let x = grow(x, m)
    let y = grow(y, m)
    // Closed contours: rotate `x` so starts/handles match `y` (oval at
    // 3 o'clock vs round_rect at top must not twist through the middle).
    let x = align_closed_starts(x, y)
    ca.push(x)
    cb.push(y)
  }
  ({ contours: ca, }, { contours: cb, })
}

///|
/// Each contour as a polyline, `steps` points per cubic; closed contours
/// end at their start.
pub fn Path::flatten(
  self : Path,
  steps~ : Int32 = 16,
) -> Array[Array[(Double, Double)]] {
  self.contours.map(c => {
    let out = [c.start]
    let mut at = c.start
    for s in c.segments {
      match s {
        Line(x, y) => out.push((x, y))
        Cubic(x1, y1, x2, y2, x3, y3) =>
          for k in 1..<=steps {
            let t = k.to_double() / steps.to_double()
            let u = 1.0 - t
            let (b0, b1, b2, b3) = (
              u * u * u,
              3.0 * u * u * t,
              3.0 * u * t * t,
              t * t * t,
            )
            out.push(
              (
                b0 * at.0 + b1 * x1 + b2 * x2 + b3 * x3,
                b0 * at.1 + b1 * y1 + b2 * y2 + b3 * y3,
              ),
            )
          }
      }
      at = s.end()
    }
    if c.closed {
      out.push(c.start)
    }
    out
  })
}

///|
/// Non-zero winding test of the filled area (contours are filled closed).
pub fn Path::contains(self : Path, x : Double, y : Double) -> Bool {
  let mut winding = 0
  for poly in self.flatten() {
    let n = poly.length()
    for i in 0..<n {
      let (x0, y0) = poly[i]
      let (x1, y1) = poly[(i + 1) % n]
      if y0 <= y {
        if y1 > y && (x1 - x0) * (y - y0) - (x - x0) * (y1 - y0) > 0.0 {
          winding += 1
        }
      } else if y1 <= y && (x1 - x0) * (y - y0) - (x - x0) * (y1 - y0) < 0.0 {
        winding -= 1
      }
    }
  }
  winding != 0
}

///|
/// Distance from a point to the outline.
pub fn Path::distance(self : Path, x : Double, y : Double) -> Double {
  let mut best = 1.0 / 0.0
  for poly in self.flatten() {
    for i in 0..<(poly.length() - 1) {
      let (ax, ay) = poly[i]
      let (bx, by) = poly[i + 1]
      let (dx, dy) = (bx - ax, by - ay)
      let len2 = dx * dx + dy * dy
      let t = if len2 <= 0.0 {
        0.0
      } else {
        clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0.0, 1.0)
      }
      let (px, py) = (ax + t * dx - x, ay + t * dy - y)
      let d = (px * px + py * py).sqrt()
      if d < best {
        best = d
      }
    }
    if poly.length() == 1 {
      let (px, py) = (poly[0].0 - x, poly[0].1 - y)
      let d = (px * px + py * py).sqrt()
      if d < best {
        best = d
      }
    }
  }
  best
}

///|
#inline
pub fn clamp(x : Double, low : Double, high : Double) -> Double {
  if x < low {
    low
  } else if x > high {
    high
  } else {
    x
  }
}

///|
/// Insertion sort by key, keeping the order of equal keys.
pub fn[T] stable_sort(items : Array[T], key : (T) -> Double) -> Unit {
  for i in 1..<items.length() {
    let x = items[i]
    let k = key(x)
    let mut j = i
    while j > 0 && key(items[j - 1]) > k {
      items[j] = items[j - 1]
      j -= 1
    }
    items[j] = x
  }
}

///|
fn dist2(a : (Double, Double), b : (Double, Double)) -> Double {
  let dx = a.0 - b.0
  let dy = a.1 - b.1
  dx * dx + dy * dy
}

///|
fn dedup_poly(pts : Array[(Double, Double)]) -> Array[(Double, Double)] {
  let out : Array[(Double, Double)] = []
  for p in pts {
    if out.is_empty() || dist2(out[out.length() - 1], p) > 1.0e-12 {
      out.push(p)
    }
  }
  out
}

///|
fn seg_left_normal(
  a : (Double, Double),
  b : (Double, Double),
) -> (Double, Double) {
  let dx = b.0 - a.0
  let dy = b.1 - a.1
  let len = (dx * dx + dy * dy).sqrt()
  if len <= 1.0e-12 {
    (0.0, 0.0)
  } else {
    (-dy / len, dx / len)
  }
}

///|
/// Offset a vertex by `dist` along the miter of its adjacent left normals.
fn offset_vertex(
  prev : (Double, Double),
  cur : (Double, Double),
  next : (Double, Double),
  dist : Double,
) -> (Double, Double) {
  let n1 = seg_left_normal(prev, cur)
  let n2 = seg_left_normal(cur, next)
  let ax = n1.0 + n2.0
  let ay = n1.1 + n2.1
  let alen = (ax * ax + ay * ay).sqrt()
  if alen <= 1.0e-9 {
    return (cur.0 + n2.0 * dist, cur.1 + n2.1 * dist)
  }
  let ux = ax / alen
  let uy = ay / alen
  let mut dot = ux * n2.0 + uy * n2.1
  if dot.abs() < 0.2 {
    dot = if dot < 0.0 { -0.2 } else { 0.2 }
  }
  let miter = dist / dot
  (cur.0 + ux * miter, cur.1 + uy * miter)
}

///|
fn polyline_contour(pts : Array[(Double, Double)], closed : Bool) -> Contour {
  let segments : Array[Segment] = []
  for i in 1..<pts.length() {
    segments.push(Line(pts[i].0, pts[i].1))
  }
  { start: pts[0], segments, closed, }
}

///|
/// Expand a stroke into a filled outline in the path's own coordinates.
/// The caller applies the node transform afterwards, so the stroke width
/// scales with that transform. A closed contour becomes an outer ring and
/// an inner hole (use even-odd fill). Open contours get butt caps.
pub fn Path::stroke_outline(self : Path, stroke_width : Double) -> Path {
  if stroke_width <= 0.0 {
    return Path::new()
  }
  let half = stroke_width / 2.0
  let contours : Array[Contour] = []
  for poly in self.flatten(steps=12) {
    let pts = dedup_poly(poly)
    let closed = pts.length() >= 3 &&
      dist2(pts[0], pts[pts.length() - 1]) <= 1.0e-8
    if closed {
      ignore(pts.pop())
    }
    if pts.length() < 2 {
      continue
    }
    let n = pts.length()
    let left : Array[(Double, Double)] = []
    let right : Array[(Double, Double)] = []
    for i in 0..<n {
      let prev = if i == 0 {
        if closed {
          pts[n - 1]
        } else {
          pts[0]
        }
      } else {
        pts[i - 1]
      }
      let next = if i == n - 1 {
        if closed {
          pts[0]
        } else {
          pts[n - 1]
        }
      } else {
        pts[i + 1]
      }
      let prev_use = if !closed && i == 0 { pts[1] } else { prev }
      let next_use = if !closed && i == n - 1 { pts[n - 2] } else { next }
      // Open endpoints: offset along the single adjacent segment normal.
      if !closed && i == 0 {
        let nor = seg_left_normal(pts[0], pts[1])
        left.push((pts[0].0 + nor.0 * half, pts[0].1 + nor.1 * half))
        right.push((pts[0].0 - nor.0 * half, pts[0].1 - nor.1 * half))
      } else if !closed && i == n - 1 {
        let nor = seg_left_normal(pts[n - 2], pts[n - 1])
        left.push((pts[n - 1].0 + nor.0 * half, pts[n - 1].1 + nor.1 * half))
        right.push((pts[n - 1].0 - nor.0 * half, pts[n - 1].1 - nor.1 * half))
      } else {
        left.push(offset_vertex(prev_use, pts[i], next_use, half))
        right.push(offset_vertex(prev_use, pts[i], next_use, -half))
      }
    }
    if closed {
      contours.push(polyline_contour(left, true))
      let inner = right.rev()
      contours.push(polyline_contour(inner, true))
    } else {
      let outline = left.copy()
      for i = right.length() - 1; i >= 0; i = i - 1 {
        outline.push(right[i])
      }
      contours.push(polyline_contour(outline, true))
    }
  }
  { contours, }
}

///|
/// Collapse several closed contours into one contour joined by keyhole
/// bridges. Lottie stores a single contour per shape, so a stroke outline
/// (outer ring + inner hole) has to be one path. The bridge is traversed
/// out and back, so nonzero winding still leaves the hole empty when the
/// inner contour runs opposite to the outer one.
pub fn Path::keyhole(self : Path) -> Path {
  if self.contours.length() <= 1 {
    return self
  }
  let segments : Array[Segment] = []
  let start = self.contours[0].start
  fn append_closed(c : Contour) -> Unit {
    for s in c.segments {
      segments.push(s)
    }
    let end = c.end()
    if dist2(end, c.start) > 1.0e-8 {
      segments.push(Line(c.start.0, c.start.1))
    }
  }
  append_closed(self.contours[0])
  for i in 1..<self.contours.length() {
    let c = self.contours[i]
    segments.push(Line(c.start.0, c.start.1))
    append_closed(c)
    segments.push(Line(start.0, start.1))
  }
  { contours: [{ start, segments, closed: true, }], }
}
