///|
/// Pure-MoonBit continuous rounded-corner multi-line text selection polygon builder
/// (ported from Loom's `SelectionShape`): snaps inter-line gaps to the midline,
/// traces merged outer contours, prunes duplicate/collinear vertices, and computes
/// adaptive corner radii for both convex outer and concave inner transitions.

///|
/// A single vertex of a closed selection contour paired with its adaptive corner fillet radius.
#derive(Eq, @debug.Debug)
pub(all) struct SelectionCorner {
  x : Double
  y : Double
  radius : Double
}

///|
/// A closed selection polygon whose vertices carry per-corner adaptive fillet radii.
#derive(Eq, @debug.Debug)
pub(all) struct SelectionPolygon {
  corners : Array[SelectionCorner]
}

///|
priv struct LineBox {
  left : Double
  right : Double
  mut top : Double
  mut bottom : Double
}

///|
fn sel_dist(ax : Double, ay : Double, bx : Double, by : Double) -> Double {
  let dx = bx - ax
  let dy = by - ay
  (dx * dx + dy * dy).sqrt()
}

///|
fn prune_polygon_vertices(
  pts : Array[(Double, Double)],
) -> Array[(Double, Double)] {
  let eps = 1.0e-4
  let dedup : Array[(Double, Double)] = []
  for p in pts {
    if dedup.is_empty() {
      dedup.push(p)
    } else {
      let last = dedup[dedup.length() - 1]
      if (p.0 - last.0).abs() > eps || (p.1 - last.1).abs() > eps {
        dedup.push(p)
      }
    }
  }
  while dedup.length() > 1 {
    let first = dedup[0]
    let last = dedup[dedup.length() - 1]
    if (first.0 - last.0).abs() <= eps && (first.1 - last.1).abs() <= eps {
      ignore(dedup.pop())
    } else {
      break
    }
  }
  let mut cur = dedup
  let mut changed = true
  while changed && cur.length() >= 3 {
    changed = false
    let n = cur.length()
    let next : Array[(Double, Double)] = []
    for i = 0; i < n; i = i + 1 {
      let prev = cur[(i + n - 1) % n]
      let p = cur[i]
      let nxt = cur[(i + 1) % n]
      let cross = (p.0 - prev.0) * (nxt.1 - p.1) -
        (p.1 - prev.1) * (nxt.0 - p.0)
      if cross.abs() <= eps {
        changed = true
      } else {
        next.push(p)
      }
    }
    cur = next
  }
  if cur.length() < 3 {
    []
  } else {
    cur
  }
}

///|
fn build_run_polygon(
  run : Array[LineBox],
  max_radius : Double?,
) -> SelectionPolygon? {
  if run.is_empty() {
    return None
  }
  let mut min_h = run[0].bottom - run[0].top
  let raw : Array[(Double, Double)] = []
  for b in run {
    let h = b.bottom - b.top
    if h < min_h {
      min_h = h
    }
    raw.push((b.right, b.top))
    raw.push((b.right, b.bottom))
  }
  for i = run.length() - 1; i >= 0; i = i - 1 {
    let b = run[i]
    raw.push((b.left, b.bottom))
    raw.push((b.left, b.top))
  }
  let verts = prune_polygon_vertices(raw)
  let n = verts.length()
  if n < 3 {
    return None
  }
  let default_r = if min_h > 0.0 { min_h * 0.25 } else { 0.0 }
  let base_r = match max_radius {
    Some(r) => if r < 0.0 { 0.0 } else { r.min(default_r) }
    None => default_r
  }
  let corners : Array[SelectionCorner] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    let prev = verts[(i + n - 1) % n]
    let p = verts[i]
    let nxt = verts[(i + 1) % n]
    let d_prev = sel_dist(prev.0, prev.1, p.0, p.1)
    let d_next = sel_dist(p.0, p.1, nxt.0, nxt.1)
    let r = base_r.min((d_prev * 0.5).min(d_next * 0.5))
    corners.push({ x: p.0, y: p.1, radius: r, })
  }
  Some({ corners, })
}

///|
/// Normalize a horizontal (or vertical) BiDi interval `[x0, x1]` to
/// `(min(x0, x1), max(x0, x1))`, making selection and link hit-testing immune
/// to RTL coordinate reversal (`x0 > x1`).
pub fn normalize_bidi_interval(x0 : Double, x1 : Double) -> (Double, Double) {
  if x0 <= x1 {
    (x0, x1)
  } else {
    (x1, x0)
  }
}

///|
/// Return `true` when `x` falls within the normalized BiDi interval
/// `[min(x0, x1), max(x0, x1)]` (empty zero-width intervals never match).
pub fn bidi_interval_contains(x : Double, x0 : Double, x1 : Double) -> Bool {
  let (lo, hi) = normalize_bidi_interval(x0, x1)
  hi > lo && x >= lo && x <= hi
}

///|
/// Normalize a `Rect` whose `w` or `h` may be negative due to RTL coordinate
/// reversal (`x1 - x0 < 0`), returning a canonical positive-extent `Rect`.
pub fn normalize_bidi_rect(rect : Rect) -> Rect {
  let (x0, x1) = normalize_bidi_interval(rect.x, rect.x + rect.w)
  let (y0, y1) = normalize_bidi_interval(rect.y, rect.y + rect.h)
  Rect::new(x=x0, y=y0, w=x1 - x0, h=y1 - y0)
}

///|
/// Normalize a slice of BiDi `Rect`s so all widths and heights are non-negative.
pub fn normalize_bidi_rects(rects : ArrayView[Rect]) -> Array[Rect] {
  let out : Array[Rect] = Array(capacity=rects.length())
  for r in rects {
    out.push(normalize_bidi_rect(r))
  }
  out
}

///|
/// Construct a normalized `Rect` from raw BiDi span endpoints `(x0, x1)` and
/// vertical line bounds `(y, h)`.
pub fn bidi_rect_from_span(
  x0 : Double,
  x1 : Double,
  y : Double,
  h : Double,
) -> Rect {
  let (lo, hi) = normalize_bidi_interval(x0, x1)
  let (y0, y1) = normalize_bidi_interval(y, y + h)
  Rect::new(x=lo, y=y0, w=hi - lo, h=y1 - y0)
}

///|
/// Hit-test a pointer `(x, y)` against an inline link bounding span
/// `(x0..x1, y0..y1)`, normalizing both axes with `min..max` so RTL runs where
/// `x0 > x1` still hit-test accurately.
pub fn bidi_link_hit_test(
  x : Double,
  y : Double,
  x0 : Double,
  x1 : Double,
  y0 : Double,
  y1 : Double,
) -> Bool {
  bidi_interval_contains(x, x0, x1) && bidi_interval_contains(y, y0, y1)
}

///|
/// Compute the axis-aligned bounding box of a `SelectionPolygon`.
pub fn selection_polygon_bounds(poly : SelectionPolygon) -> Rect {
  if poly.corners.is_empty() {
    return Rect::zero()
  }
  let mut min_x = poly.corners[0].x
  let mut max_x = poly.corners[0].x
  let mut min_y = poly.corners[0].y
  let mut max_y = poly.corners[0].y
  for c in poly.corners {
    if c.x < min_x {
      min_x = c.x
    }
    if c.x > max_x {
      max_x = c.x
    }
    if c.y < min_y {
      min_y = c.y
    }
    if c.y > max_y {
      max_y = c.y
    }
  }
  Rect::new(x=min_x, y=min_y, w=max_x - min_x, h=max_y - min_y)
}

///|
/// Build continuous rounded-corner selection polygons from line `rects`.
/// Incoming rects are BiDi-normalized (`min..max`) so RTL reversed spans never
/// produce degenerate polygons. Adjacent lines that overlap horizontally with
/// vertical gap `<= 0.5 * min(h1, h2)` are snapped to their midline and merged.
pub fn build_selection_polygons(
  rects : ArrayView[Rect],
  max_radius? : Double,
) -> Array[SelectionPolygon] {
  let boxes : Array[LineBox] = []
  for r in rects {
    let nr = normalize_bidi_rect(r)
    if nr.w > 0.0 && nr.h > 0.0 {
      boxes.push({
        left: nr.x,
        right: nr.x + nr.w,
        top: nr.y,
        bottom: nr.y + nr.h,
      })
    }
  }
  if boxes.is_empty() {
    return []
  }
  for i = 1; i < boxes.length(); i = i + 1 {
    let key = boxes[i]
    let key_mid = (key.top + key.bottom) * 0.5
    let mut j = i - 1
    while j >= 0 && (boxes[j].top + boxes[j].bottom) * 0.5 > key_mid {
      boxes[j + 1] = boxes[j]
      j -= 1
    }
    boxes[j + 1] = key
  }
  let out : Array[SelectionPolygon] = []
  let mut run : Array[LineBox] = [boxes[0]]
  for i = 1; i < boxes.length(); i = i + 1 {
    let prev = run[run.length() - 1]
    let cur = boxes[i]
    let horiz_overlap = prev.right.min(cur.right) > prev.left.max(cur.left)
    let gap = cur.top - prev.bottom
    let min_h = (prev.bottom - prev.top).min(cur.bottom - cur.top)
    if horiz_overlap && gap <= 0.5 * min_h {
      let mid = (prev.bottom + cur.top) * 0.5
      prev.bottom = mid
      cur.top = mid
      run.push(cur)
    } else {
      match build_run_polygon(run, max_radius) {
        Some(poly) => out.push(poly)
        None => ()
      }
      run = [cur]
    }
  }
  match build_run_polygon(run, max_radius) {
    Some(poly) => out.push(poly)
    None => ()
  }
  out
}
