///|
/// A piece of one contour, kept as the original segment so a cut can split
/// a cubic instead of replacing it with a polyline.
priv struct ArcPiece {
  start : (Double, Double)
  seg : Segment
}

///|
fn dist(a : (Double, Double), b : (Double, Double)) -> Double {
  let dx = b.0 - a.0
  let dy = b.1 - a.1
  (dx * dx + dy * dy).sqrt()
}

///|
fn lerp_pt(
  a : (Double, Double),
  b : (Double, Double),
  t : Double,
) -> (Double, Double) {
  (a.0 + (b.0 - a.0) * t, a.1 + (b.1 - a.1) * t)
}

///|
fn cubic_point(
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  p3 : (Double, Double),
  t : Double,
) -> (Double, Double) {
  let u = 1.0 - t
  let (b0, b1, b2, b3) = (
    u * u * u,
    3.0 * u * u * t,
    3.0 * u * t * t,
    t * t * t,
  )
  (
    b0 * p0.0 + b1 * p1.0 + b2 * p2.0 + b3 * p3.0,
    b0 * p0.1 + b1 * p1.1 + b2 * p2.1 + b3 * p3.1,
  )
}

///|
fn cubic_deriv(
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  p3 : (Double, Double),
  t : Double,
) -> (Double, Double) {
  let u = 1.0 - t
  (
    3.0 * u * u * (p1.0 - p0.0) +
    6.0 * u * t * (p2.0 - p1.0) +
    3.0 * t * t * (p3.0 - p2.0),
    3.0 * u * u * (p1.1 - p0.1) +
    6.0 * u * t * (p2.1 - p1.1) +
    3.0 * t * t * (p3.1 - p2.1),
  )
}

///|
fn unit(v : (Double, Double)) -> (Double, Double) {
  let len = (v.0 * v.0 + v.1 * v.1).sqrt()
  if len <= 1.0e-12 {
    (0.0, 0.0)
  } else {
    (v.0 / len, v.1 / len)
  }
}

///|
/// Arc length of a segment by flattening it into `steps` chords.
fn segment_length(
  start : (Double, Double),
  seg : Segment,
  steps : Int32,
) -> Double {
  match seg {
    Line(x, y) => dist(start, (x, y))
    Cubic(x1, y1, x2, y2, x, y) => {
      let mut len = 0.0
      let mut prev = start
      for k in 1..<=steps {
        let t = k.to_double() / steps.to_double()
        let p = cubic_point(start, (x1, y1), (x2, y2), (x, y), t)
        len = len + dist(prev, p)
        prev = p
      }
      len
    }
  }
}

///|
fn contour_pieces(c : Contour) -> Array[ArcPiece] {
  let out = []
  let mut at = c.start
  for s in c.segments {
    out.push({ start: at, seg: s, })
    at = s.end()
  }
  if c.closed && dist(at, c.start) > 1.0e-12 {
    out.push({ start: at, seg: Line(c.start.0, c.start.1), })
  }
  out
}

///|
fn path_pieces(path : Path) -> Array[ArcPiece] {
  let out = []
  for c in path.contours {
    for p in contour_pieces(c) {
      out.push(p)
    }
  }
  out
}

///|
let arc_steps : Int32 = 32

///|
/// Total arc length of every contour, including the closing edge of a
/// closed contour. Gaps between contours are not counted.
pub fn Path::length(self : Path) -> Double {
  let mut len = 0.0
  for p in path_pieces(self) {
    len = len + segment_length(p.start, p.seg, arc_steps)
  }
  len
}

///|
/// Parameter `t` in `[0, 1]` along `seg` where the arc length from the
/// segment start equals `target`.
fn segment_param_at_length(
  start : (Double, Double),
  seg : Segment,
  target : Double,
) -> Double {
  let total = segment_length(start, seg, arc_steps)
  if total <= 1.0e-12 {
    return 0.0
  }
  if target <= 0.0 {
    return 0.0
  }
  if target >= total {
    return 1.0
  }
  match seg {
    Line(_) => target / total
    Cubic(x1, y1, x2, y2, x, y) => {
      let mut lo = 0.0
      let mut hi = 1.0
      for _ in 0..<24 {
        let mid = (lo + hi) / 2.0
        let left = cubic_prefix_length(start, (x1, y1), (x2, y2), (x, y), mid)
        if left < target {
          lo = mid
        } else {
          hi = mid
        }
      }
      (lo + hi) / 2.0
    }
  }
}

///|
fn cubic_prefix_length(
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  p3 : (Double, Double),
  t : Double,
) -> Double {
  let steps = arc_steps
  let mut len = 0.0
  let mut prev = p0
  for k in 1..<=steps {
    let u = t * k.to_double() / steps.to_double()
    let p = cubic_point(p0, p1, p2, p3, u)
    len = len + dist(prev, p)
    prev = p
  }
  len
}

///|
fn locate(path : Path, length : Double) -> (ArcPiece, Double)? {
  let pieces = path_pieces(path)
  if pieces.is_empty() {
    return None
  }
  if length < 0.0 {
    return Some((pieces[0], 0.0))
  }
  let mut remain = length
  for i, p in pieces {
    let len = segment_length(p.start, p.seg, arc_steps)
    if remain <= len || i == pieces.length() - 1 {
      let t = segment_param_at_length(p.start, p.seg, remain)
      return Some((p, t))
    }
    remain = remain - len
  }
  None
}

///|
fn piece_point(piece : ArcPiece, t : Double) -> (Double, Double) {
  match piece.seg {
    Line(x, y) => lerp_pt(piece.start, (x, y), t)
    Cubic(x1, y1, x2, y2, x, y) =>
      cubic_point(piece.start, (x1, y1), (x2, y2), (x, y), t)
  }
}

///|
fn piece_tangent(piece : ArcPiece, t : Double) -> (Double, Double) {
  match piece.seg {
    Line(x, y) => unit((x - piece.start.0, y - piece.start.1))
    Cubic(x1, y1, x2, y2, x, y) =>
      unit(cubic_deriv(piece.start, (x1, y1), (x2, y2), (x, y), t))
  }
}

///|
/// Point at arc length `length`. `None` when the path has no segments, or
/// when `length` is past the end. Negative lengths clamp to the start.
pub fn Path::point_at_length(self : Path, length : Double) -> (Double, Double)? {
  if length > self.length() + 1.0e-9 {
    return None
  }
  match locate(self, length) {
    Some((piece, t)) => Some(piece_point(piece, t))
    None => None
  }
}

///|
/// Unit tangent at arc length `length`, or `None` under the same conditions
/// as `point_at_length`.
pub fn Path::tangent_at_length(
  self : Path,
  length : Double,
) -> (Double, Double)? {
  if length > self.length() + 1.0e-9 {
    return None
  }
  match locate(self, length) {
    Some((piece, t)) => Some(piece_tangent(piece, t))
    None => None
  }
}

///|
fn split_cubic(
  p0 : (Double, Double),
  p1 : (Double, Double),
  p2 : (Double, Double),
  p3 : (Double, Double),
  t : Double,
) -> (Segment, (Double, Double), Segment) {
  let p01 = lerp_pt(p0, p1, t)
  let p12 = lerp_pt(p1, p2, t)
  let p23 = lerp_pt(p2, p3, t)
  let p012 = lerp_pt(p01, p12, t)
  let p123 = lerp_pt(p12, p23, t)
  let mid = lerp_pt(p012, p123, t)
  (
    Cubic(p01.0, p01.1, p012.0, p012.1, mid.0, mid.1),
    mid,
    Cubic(p123.0, p123.1, p23.0, p23.1, p3.0, p3.1),
  )
}

///|
/// Prefix of the path up to arc length `length`. Cubics are split, so the
/// result keeps cubic segments. Lengths past the end return the whole path.
pub fn Path::cut(self : Path, length : Double) -> Path {
  if length <= 0.0 {
    return Path::new()
  }
  let total = self.length()
  if length >= total {
    return self
  }
  let out = Path::new()
  let mut remain = length
  for c in self.contours {
    let pieces = contour_pieces(c)
    if pieces.is_empty() {
      continue
    }
    let mut contour_started = false
    for piece in pieces {
      let len = segment_length(piece.start, piece.seg, arc_steps)
      if remain <= 0.0 {
        return out
      }
      if !contour_started {
        out.contours.push({ start: piece.start, segments: [], closed: false, })
        contour_started = true
      }
      if remain >= len - 1.0e-12 {
        out.current().segments.push(piece.seg)
        remain = remain - len
      } else {
        let t = segment_param_at_length(piece.start, piece.seg, remain)
        match piece.seg {
          Line(x, y) => {
            let p = lerp_pt(piece.start, (x, y), t)
            out.current().segments.push(Line(p.0, p.1))
          }
          Cubic(x1, y1, x2, y2, x, y) => {
            let (left, _, _) = split_cubic(
              piece.start,
              (x1, y1),
              (x2, y2),
              (x, y),
              t,
            )
            out.current().segments.push(left)
          }
        }
        return out
      }
    }
  }
  out
}

///|
/// Stroke dash that draws the path from invisible (`progress = 0`) to full
/// (`progress = 1`): `(dash, offset)` with `dash = length` and
/// `offset = length * (1 - progress)`. The dash is length * 1.5 at progress
/// 0 so a rounded length cannot leave a speck, matching the path evolve
/// used for stroke drawing.
pub fn Path::evolve(self : Path, progress : Double) -> (Double, Double) {
  let length = self.length()
  let p = clamp(progress, 0.0, 1.0)
  if p == 0.0 {
    let extended = length * 1.5
    (extended, extended)
  } else {
    (length, length - p * length)
  }
}
