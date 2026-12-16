///|
/// Appends the arc from (`x0`, `y0`) to (`x`, `y`) as cubics of at most a
/// quarter turn each (SVG implementation notes F.6).
fn arc_to(
  path : @MotionCore.Path,
  x0 : Double,
  y0 : Double,
  rx : Double,
  ry : Double,
  rotation : Double,
  large : Bool,
  sweep : Bool,
  x : Double,
  y : Double,
) -> Unit {
  if x0 == x && y0 == y {
    return
  }
  let mut rx = rx.abs()
  let mut ry = ry.abs()
  if rx == 0.0 || ry == 0.0 {
    ignore(path.line_to(x, y))
    return
  }
  let phi = rotation * @math.PI / 180.0
  let (cos, sin) = (@math.cos(phi), @math.sin(phi))
  let (dx, dy) = ((x0 - x) / 2.0, (y0 - y) / 2.0)
  let x1 = cos * dx + sin * dy
  let y1 = -sin * dx + cos * dy
  let lambda = x1 * x1 / (rx * rx) + y1 * y1 / (ry * ry)
  if lambda > 1.0 {
    let k = lambda.sqrt()
    rx = rx * k
    ry = ry * k
  }
  let num = rx * rx * ry * ry - rx * rx * y1 * y1 - ry * ry * x1 * x1
  let den = rx * rx * y1 * y1 + ry * ry * x1 * x1
  let q = num / den
  let root = (if q > 0.0 { q } else { 0.0 }).sqrt()
  let coef = if large != sweep { root } else { -root }
  let cxp = coef * rx * y1 / ry
  let cyp = -coef * ry * x1 / rx
  let cx = cos * cxp - sin * cyp + (x0 + x) / 2.0
  let cy = sin * cxp + cos * cyp + (y0 + y) / 2.0
  let (ux, uy) = ((x1 - cxp) / rx, (y1 - cyp) / ry)
  let (vx, vy) = ((-x1 - cxp) / rx, (-y1 - cyp) / ry)
  let start = @math.atan2(uy, ux)
  let mut delta = @math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)
  if !sweep && delta > 0.0 {
    delta = delta - 2.0 * @math.PI
  } else if sweep && delta < 0.0 {
    delta = delta + 2.0 * @math.PI
  }
  let n = (delta.abs() / (@math.PI / 2.0) - 1.0e-9).ceil().to_int()
  let n = if n < 1 { 1 } else { n }
  let step = delta / n.to_double()
  let k = 4.0 / 3.0 * @math.tan(step / 4.0)
  let at = (a : Double) => {
    let (c, s) = (@math.cos(a), @math.sin(a))
    (
      cx + cos * rx * c - sin * ry * s,
      cy + sin * rx * c + cos * ry * s,
      -cos * rx * s - sin * ry * c,
      -sin * rx * s + cos * ry * c,
    )
  }
  for i in 0..<n {
    let a1 = start + step * i.to_double()
    let a2 = a1 + step
    let (px, py, dx1, dy1) = at(a1)
    let (qx, qy, dx2, dy2) = at(a2)
    let (ex, ey) = if i == n - 1 { (x, y) } else { (qx, qy) }
    ignore(
      path.cubic_to(
        px + k * dx1,
        py + k * dy1,
        qx - k * dx2,
        qy - k * dy2,
        ex,
        ey,
      ),
    )
  }
}

///|
/// Parses path data (all commands, arcs as cubics). Parsing stops at the
/// first malformed token; what precedes it is kept.
fn parse_path(d : String, warn : (String) -> Unit) -> @MotionCore.Path {
  let path = @MotionCore.Path::new()
  let sc = Scanner::new(d)
  let mut cx = 0.0
  let mut cy = 0.0
  let mut sx = 0.0
  let mut sy = 0.0
  // Last cubic / quadratic control point, for S and T reflection.
  let mut lcx = 0.0
  let mut lcy = 0.0
  let mut last = ' '
  let mut fresh = true
  let mut pending = true
  let mut cmd = ' '
  let begin = () => {
    if pending {
      ignore(path.move_to(cx, cy))
      sx = cx
      sy = cy
      pending = false
    }
  }
  while true {
    sc.skip_sep()
    guard sc.peek() is Some(c) else { break }
    let letter = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
    if letter {
      cmd = c
      sc.pos += 1
      if fresh && cmd != 'M' && cmd != 'm' {
        warn("path data must start with a moveto")
        break
      }
      fresh = false
      if cmd == 'Z' || cmd == 'z' {
        if !pending {
          ignore(path.close())
          cx = sx
          cy = sy
          pending = true
        }
        last = 'Z'
        continue
      }
    } else if cmd == ' ' || cmd == 'Z' || cmd == 'z' {
      warn("path data: unexpected '\{c}'")
      break
    }
    let rel = cmd >= 'a'
    let (ox, oy) = if rel { (cx, cy) } else { (0.0, 0.0) }
    let mut ok = true
    match cmd {
      'M' | 'm' =>
        match (sc.number(), sc.number()) {
          (Some(x), Some(y)) => {
            cx = ox + x
            cy = oy + y
            pending = true
            sx = cx
            sy = cy
            // Further pairs are implicit linetos.
            cmd = if rel { 'l' } else { 'L' }
            last = 'M'
            continue
          }
          _ => ok = false
        }
      'L' | 'l' =>
        match (sc.number(), sc.number()) {
          (Some(x), Some(y)) => {
            begin()
            cx = ox + x
            cy = oy + y
            ignore(path.line_to(cx, cy))
          }
          _ => ok = false
        }
      'H' | 'h' =>
        match sc.number() {
          Some(x) => {
            begin()
            cx = (if rel { cx } else { 0.0 }) + x
            ignore(path.line_to(cx, cy))
          }
          None => ok = false
        }
      'V' | 'v' =>
        match sc.number() {
          Some(y) => {
            begin()
            cy = (if rel { cy } else { 0.0 }) + y
            ignore(path.line_to(cx, cy))
          }
          None => ok = false
        }
      'C' | 'c' =>
        match
          (
            sc.number(),
            sc.number(),
            sc.number(),
            sc.number(),
            sc.number(),
            sc.number(),
          ) {
          (Some(x1), Some(y1), Some(x2), Some(y2), Some(x), Some(y)) => {
            begin()
            ignore(
              path.cubic_to(ox + x1, oy + y1, ox + x2, oy + y2, ox + x, oy + y),
            )
            lcx = ox + x2
            lcy = oy + y2
            cx = ox + x
            cy = oy + y
          }
          _ => ok = false
        }
      'S' | 's' =>
        match (sc.number(), sc.number(), sc.number(), sc.number()) {
          (Some(x2), Some(y2), Some(x), Some(y)) => {
            begin()
            let (x1, y1) = if last == 'C' || last == 'S' {
              (2.0 * cx - lcx, 2.0 * cy - lcy)
            } else {
              (cx, cy)
            }
            ignore(path.cubic_to(x1, y1, ox + x2, oy + y2, ox + x, oy + y))
            lcx = ox + x2
            lcy = oy + y2
            cx = ox + x
            cy = oy + y
          }
          _ => ok = false
        }
      'Q' | 'q' =>
        match (sc.number(), sc.number(), sc.number(), sc.number()) {
          (Some(x1), Some(y1), Some(x), Some(y)) => {
            begin()
            ignore(path.quad_to(ox + x1, oy + y1, ox + x, oy + y))
            lcx = ox + x1
            lcy = oy + y1
            cx = ox + x
            cy = oy + y
          }
          _ => ok = false
        }
      'T' | 't' =>
        match (sc.number(), sc.number()) {
          (Some(x), Some(y)) => {
            begin()
            let (x1, y1) = if last == 'Q' || last == 'T' {
              (2.0 * cx - lcx, 2.0 * cy - lcy)
            } else {
              (cx, cy)
            }
            ignore(path.quad_to(x1, y1, ox + x, oy + y))
            lcx = x1
            lcy = y1
            cx = ox + x
            cy = oy + y
          }
          _ => ok = false
        }
      'A' | 'a' =>
        match
          (
            sc.number(),
            sc.number(),
            sc.number(),
            sc.flag(),
            sc.flag(),
            sc.number(),
            sc.number(),
          ) {
          (
            Some(rx),
            Some(ry),
            Some(rot),
            Some(large),
            Some(sweep),
            Some(x),
            Some(y),
          ) => {
            begin()
            arc_to(path, cx, cy, rx, ry, rot, large, sweep, ox + x, oy + y)
            cx = ox + x
            cy = oy + y
          }
          _ => ok = false
        }
      _ => {
        warn("path data: unknown command '\{cmd}'")
        break
      }
    }
    if !ok {
      warn("path data: bad arguments for '\{cmd}'")
      break
    }
    last = match cmd {
      'C' | 'c' => 'C'
      'S' | 's' => 'S'
      'Q' | 'q' => 'Q'
      'T' | 't' => 'T'
      _ => 'L'
    }
  }
  path
}

///|
/// Maps every point of `p` through `m`.
fn transform_path(
  p : @MotionCore.Path,
  m : @MotionCore.Matrix,
) -> @MotionCore.Path {
  let out = @MotionCore.Path::new()
  for c in p.contours {
    out.contours.push({
      start: m.apply(c.start.0, c.start.1),
      closed: c.closed,
      segments: c.segments.map(s => {
        match s {
          Line(x, y) => {
            let (x, y) = m.apply(x, y)
            @MotionCore.Segment::Line(x, y)
          }
          Cubic(x1, y1, x2, y2, x, y) => {
            let (x1, y1) = m.apply(x1, y1)
            let (x2, y2) = m.apply(x2, y2)
            let (x, y) = m.apply(x, y)
            @MotionCore.Segment::Cubic(x1, y1, x2, y2, x, y)
          }
        }
      }),
    })
  }
  out
}

///|
/// Axis-aligned bounds (x0, y0, x1, y1) of the extremes of `p`, or `None`
/// for an empty path.
fn path_bounds(p : @MotionCore.Path) -> (Double, Double, Double, Double)? {
  let mut box : (Double, Double, Double, Double)? = None
  let add = (x : Double, y : Double) => {
    box = match box {
      None => Some((x, y, x, y))
      Some((x0, y0, x1, y1)) =>
        Some(
          (
            if x < x0 {
              x
            } else {
              x0
            },
            if y < y0 {
              y
            } else {
              y0
            },
            if x > x1 {
              x
            } else {
              x1
            },
            if y > y1 {
              y
            } else {
              y1
            },
          ),
        )
    }
  }
  for c in p.contours {
    add(c.start.0, c.start.1)
    let mut cur = c.start
    for s in c.segments {
      match s {
        Line(x, y) => add(x, y)
        Cubic(x1, y1, x2, y2, x, y) => {
          add(x, y)
          for t in cubic_extrema(cur.0, x1, x2, x) {
            add(cubic_at(cur.0, x1, x2, x, t), cubic_at(cur.1, y1, y2, y, t))
          }
          for t in cubic_extrema(cur.1, y1, y2, y) {
            add(cubic_at(cur.0, x1, x2, x, t), cubic_at(cur.1, y1, y2, y, t))
          }
        }
      }
      cur = s.end()
    }
  }
  box
}

///|
fn cubic_at(
  p0 : Double,
  p1 : Double,
  p2 : Double,
  p3 : Double,
  t : Double,
) -> Double {
  let u = 1.0 - t
  u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3
}

///|
/// Parameters in (0, 1) where one axis of a cubic has a zero derivative.
fn cubic_extrema(
  p0 : Double,
  p1 : Double,
  p2 : Double,
  p3 : Double,
) -> Array[Double] {
  let (d0, d1, d2) = (p1 - p0, p2 - p1, p3 - p2)
  let a = d0 - 2.0 * d1 + d2
  let b = 2.0 * (d1 - d0)
  let c = d0
  let out = []
  let keep = (t : Double) => if t > 0.0 && t < 1.0 { out.push(t) }
  if a.abs() < 1.0e-12 {
    if b.abs() > 1.0e-12 {
      keep(-c / b)
    }
  } else {
    let disc = b * b - 4.0 * a * c
    if disc >= 0.0 {
      let r = disc.sqrt()
      keep((-b + r) / (2.0 * a))
      keep((-b - r) / (2.0 * a))
    }
  }
  out
}
