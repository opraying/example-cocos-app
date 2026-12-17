///|
/// Lowering of `FillPath` / `StrokePath` / `FillBand` to the primitive `"HDB1"`
/// commands (rect spans and line segments), for renderers without native
/// path support. Fills are scanline-converted on a one-unit row grid (no
/// anti-aliasing); gradients are sampled per span chunk.

///|
fn flat_dist(ax : Double, ay : Double, bx : Double, by : Double) -> Double {
  let dx = bx - ax
  let dy = by - ay
  (dx * dx + dy * dy).sqrt()
}

///|
fn curve_steps(len : Double, tolerance : Double) -> Int32 {
  let t = if tolerance > 0.01 { tolerance } else { 0.01 }
  (len / t).sqrt().ceil().to_int().clamp(min=1, max=64)
}

///|
/// Flatten `path` into polylines: `(points, closed)` with points as
/// interleaved `x, y`. Curves are subdivided so the chord error stays
/// around `tolerance` user units.
pub fn flatten_path(
  path : ArrayView[PathVerb],
  tolerance~ : Double = 0.3,
) -> Array[(Array[Double], Bool)] {
  let out : Array[(Array[Double], Bool)] = []
  let mut cur : Array[Double] = []
  let mut sx = 0.0
  let mut sy = 0.0
  let mut px = 0.0
  let mut py = 0.0
  let flush = fn(closed : Bool) {
    if cur.length() >= 4 {
      out.push((cur, closed))
    }
  }
  for v in path {
    match v {
      MoveTo(x, y) => {
        flush(false)
        cur = [x, y]
        sx = x
        sy = y
        px = x
        py = y
      }
      LineTo(x, y) => {
        if cur.is_empty() {
          cur.push(px)
          cur.push(py)
        }
        cur.push(x)
        cur.push(y)
        px = x
        py = y
      }
      QuadTo(cx, cy, x, y) => {
        if cur.is_empty() {
          cur.push(px)
          cur.push(py)
        }
        let n = curve_steps(
          flat_dist(px, py, cx, cy) + flat_dist(cx, cy, x, y),
          tolerance,
        )
        for i in 1..<=n {
          let t = i.to_double() / n.to_double()
          let u = 1.0 - t
          cur.push(u * u * px + 2.0 * u * t * cx + t * t * x)
          cur.push(u * u * py + 2.0 * u * t * cy + t * t * y)
        }
        px = x
        py = y
      }
      CubicTo(c1x, c1y, c2x, c2y, x, y) => {
        if cur.is_empty() {
          cur.push(px)
          cur.push(py)
        }
        let n = curve_steps(
          flat_dist(px, py, c1x, c1y) +
          flat_dist(c1x, c1y, c2x, c2y) +
          flat_dist(c2x, c2y, x, y),
          tolerance,
        )
        for i in 1..<=n {
          let t = i.to_double() / n.to_double()
          let u = 1.0 - t
          let a = u * u * u
          let b = 3.0 * u * u * t
          let c = 3.0 * u * t * t
          let d = t * t * t
          cur.push(a * px + b * c1x + c * c2x + d * x)
          cur.push(a * py + b * c1y + c * c2y + d * y)
        }
        px = x
        py = y
      }
      Close => {
        flush(true)
        cur = []
        px = sx
        py = sy
      }
    }
  }
  flush(false)
  out
}

///|
priv struct FlatEdge {
  x0 : Double
  y0 : Double
  x1 : Double
  y1 : Double
  dir : Int32
}

///|
fn rgba_eq(
  a : (Double, Double, Double, Double),
  b : (Double, Double, Double, Double),
) -> Bool {
  a.0 == b.0 && a.1 == b.1 && a.2 == b.2 && a.3 == b.3
}

///|
/// Scanline-fill `path` into `FillRect` spans appended to `out`.
pub fn lower_fill_path(
  path : ArrayView[PathVerb],
  rule : FillRule,
  paint : CanvasPaint,
  out : Array[DrawBatchCmd],
) -> Unit {
  let edges : Array[FlatEdge] = []
  let mut ymin = 1.0e300
  let mut ymax = -1.0e300
  for poly in flatten_path(path) {
    let (pts, _) = poly
    let n = pts.length() / 2
    for i in 0..<n {
      let j = (i + 1) % n
      let x0 = pts[i * 2]
      let y0 = pts[i * 2 + 1]
      let x1 = pts[j * 2]
      let y1 = pts[j * 2 + 1]
      if y0 != y1 {
        if y0 < y1 {
          edges.push({ x0, y0, x1, y1, dir: 1, })
        } else {
          edges.push({ x0: x1, y0: y1, x1: x0, y1: y0, dir: -1, })
        }
        ymin = ymin.min(y0.min(y1))
        ymax = ymax.max(y0.max(y1))
      }
    }
  }
  if edges.is_empty() {
    return
  }
  edges.sort_by(fn(a, b) { a.y0.compare(b.y0) })
  let solid_rows = match paint {
    Solid(_, _, _, _) => true
    LinearGradient(x0, _, x1, _, _) => (x1 - x0).abs() < 1.0e-6
  }
  let active : Array[FlatEdge] = []
  let xs : Array[(Double, Int32)] = []
  let mut next = 0
  // Pending merged block: spans of the previous row(s), color and extent.
  let mut prev_spans : Array[Double] = []
  let mut prev_color = (0.0, 0.0, 0.0, 0.0)
  let mut block_y = 0.0
  let mut block_h = 0.0
  let flush_block = fn() {
    if block_h > 0.0 {
      let (r, g, b, a) = prev_color
      let mut k = 0
      while k + 1 < prev_spans.length() {
        out.push(
          FillRect(
            prev_spans[k],
            block_y,
            prev_spans[k + 1] - prev_spans[k],
            block_h,
            r,
            g,
            b,
            a,
          ),
        )
        k += 2
      }
    }
  }
  let mut row = ymin.floor()
  let row_end = ymax.ceil()
  while row < row_end {
    let yc = row + 0.5
    while next < edges.length() && edges[next].y0 <= yc {
      active.push(edges[next])
      next += 1
    }
    active.retain(fn(e) { e.y1 > yc })
    xs.clear()
    for e in active {
      if e.y0 <= yc {
        let t = (yc - e.y0) / (e.y1 - e.y0)
        xs.push((e.x0 + (e.x1 - e.x0) * t, e.dir))
      }
    }
    xs.sort_by(fn(a, b) { a.0.compare(b.0) })
    let spans : Array[Double] = []
    let mut wind = 0
    for i in 0..<xs.length() {
      let (x, d) = xs[i]
      let inside_before = match rule {
        NonZero => wind != 0
        EvenOdd => wind % 2 != 0
      }
      wind = match rule {
        NonZero => wind + d
        EvenOdd => wind + 1
      }
      let inside_after = match rule {
        NonZero => wind != 0
        EvenOdd => wind % 2 != 0
      }
      if !inside_before && inside_after {
        spans.push(x)
      } else if inside_before && !inside_after {
        spans.push(x)
      }
    }
    if spans.length() % 2 == 1 {
      ignore(spans.pop())
    }
    if solid_rows {
      let color = paint.color_at(0.0, yc)
      let same = block_h > 0.0 &&
        rgba_eq(color, prev_color) &&
        spans.length() == prev_spans.length() &&
        ({
          let mut eq = true
          for i in 0..<spans.length() {
            if (spans[i] - prev_spans[i]).abs() > 0.25 {
              eq = false
              break
            }
          }
          eq
        })
      if same {
        block_h += 1.0
      } else {
        flush_block()
        prev_spans = spans
        prev_color = color
        block_y = row
        block_h = 1.0
      }
    } else {
      let mut k = 0
      while k + 1 < spans.length() {
        let mut x = spans[k]
        let x_end = spans[k + 1]
        while x < x_end {
          let w = (x_end - x).min(4.0)
          let (r, g, b, a) = paint.color_at(x + w / 2.0, yc)
          out.push(FillRect(x, row, w, 1.0, r, g, b, a))
          x += w
        }
        k += 2
      }
    }
    row += 1.0
  }
  flush_block()
}

///|
/// Split polyline `pts` (interleaved) by an on/off `dash` pattern.
fn dash_polyline(
  pts : Array[Double],
  dash : Array[Double],
  offset : Double,
) -> Array[Array[Double]] {
  let total = dash.fold(init=0.0, fn(s, d) { s + d.max(0.0) })
  if dash.is_empty() || total <= 1.0e-6 {
    return [pts]
  }
  let out : Array[Array[Double]] = []
  // Position in the pattern.
  let mut idx = 0
  let mut left = dash[0].max(0.0)
  let mut skip = offset % total
  if skip < 0.0 {
    skip += total
  }
  while skip > 0.0 {
    if skip >= left {
      skip -= left
      idx = (idx + 1) % dash.length()
      left = dash[idx].max(0.0)
    } else {
      left -= skip
      skip = 0.0
    }
  }
  let mut cur : Array[Double] = []
  if idx % 2 == 0 {
    cur = [pts[0], pts[1]]
  }
  let n = pts.length() / 2
  for i in 1..<n {
    let mut ax = pts[(i - 1) * 2]
    let mut ay = pts[(i - 1) * 2 + 1]
    let bx = pts[i * 2]
    let by = pts[i * 2 + 1]
    let mut seg = flat_dist(ax, ay, bx, by)
    while seg > 0.0 {
      if left >= seg {
        left -= seg
        if idx % 2 == 0 {
          cur.push(bx)
          cur.push(by)
        }
        seg = 0.0
      } else {
        let t = left / seg
        let mx = ax + (bx - ax) * t
        let my = ay + (by - ay) * t
        if idx % 2 == 0 {
          cur.push(mx)
          cur.push(my)
          if cur.length() >= 4 {
            out.push(cur)
          }
          cur = []
        } else {
          cur = [mx, my]
        }
        seg -= left
        ax = mx
        ay = my
        idx = (idx + 1) % dash.length()
        left = dash[idx].max(0.0)
      }
    }
  }
  if idx % 2 == 0 && cur.length() >= 4 {
    out.push(cur)
  }
  out
}

///|
/// Stroke `path` as `DrawLine` segments appended to `out` (round joins
/// and caps become discs).
pub fn lower_stroke_path(
  path : ArrayView[PathVerb],
  stroke : StrokeStyle,
  paint : CanvasPaint,
  out : Array[DrawBatchCmd],
) -> Unit {
  let w = stroke.width
  if w <= 0.0 {
    return
  }
  let discs = w >= 2.0 && stroke.join != Miter
  for poly in flatten_path(path) {
    let (base, closed) = poly
    let pts = if closed {
      let p = base.copy()
      p.push(base[0])
      p.push(base[1])
      p
    } else {
      base
    }
    for piece in dash_polyline(pts, stroke.dash, stroke.dash_offset) {
      let n = piece.length() / 2
      for i in 1..<n {
        let mut ax = piece[(i - 1) * 2]
        let mut ay = piece[(i - 1) * 2 + 1]
        let mut bx = piece[i * 2]
        let mut by = piece[i * 2 + 1]
        if stroke.cap == Square {
          let len = flat_dist(ax, ay, bx, by)
          if len > 1.0e-9 {
            let ex = (bx - ax) / len * w / 2.0
            let ey = (by - ay) / len * w / 2.0
            if i == 1 {
              ax -= ex
              ay -= ey
            }
            if i == n - 1 {
              bx += ex
              by += ey
            }
          }
        }
        let (r, g, b, a) = paint.color_at((ax + bx) / 2.0, (ay + by) / 2.0)
        out.push(DrawLine(ax, ay, bx, by, w, r, g, b, a))
        if discs && i < n - 1 {
          out.push(FillCircle(bx, by, w / 2.0, r, g, b, a))
        }
      }
      if stroke.cap == Round && n >= 2 {
        let (r, g, b, a) = paint.color_at(piece[0], piece[1])
        out.push(FillCircle(piece[0], piece[1], w / 2.0, r, g, b, a))
        let (r2, g2, b2, a2) = paint.color_at(
          piece[(n - 1) * 2],
          piece[(n - 1) * 2 + 1],
        )
        out.push(
          FillCircle(
            piece[(n - 1) * 2],
            piece[(n - 1) * 2 + 1],
            w / 2.0,
            r2,
            g2,
            b2,
            a2,
          ),
        )
      }
    }
  }
}

///|
/// `cmds` with every `FillPath` / `StrokePath` lowered to primitives
/// (`cmds` itself when there are none).
pub fn lower_draw_batch(cmds : Array[DrawBatchCmd]) -> Array[DrawBatchCmd] {
  let has_paths = cmds
    .iter()
    .any(fn(c) {
      c is (FillPath(_, _, _) | StrokePath(_, _, _) | FillBand(_, _, _, _, _))
    })
  if !has_paths {
    return cmds
  }
  let out : Array[DrawBatchCmd] = Array(capacity=cmds.length() * 2)
  for c in cmds {
    match c {
      FillPath(path, rule, paint) => lower_fill_path(path, rule, paint, out)
      StrokePath(path, stroke, paint) =>
        lower_stroke_path(path, stroke, paint, out)
      FillBand(x0, dx, tops, bots, paint) =>
        lower_fill_path(band_path(x0, dx, tops, bots), NonZero, paint, out)
      _ => out.push(c)
    }
  }
  out
}

///|
/// Advance estimate for hosts that cannot measure text (proportional sans:
/// about 0.56 em per Latin glyph, 1 em per CJK glyph, bold 6% wider).
pub fn estimate_text_advance(
  text : String,
  font_size : Double,
  weight~ : Int32 = 400,
) -> Double {
  let mut em = 0.0
  for c in text {
    let cp = c.to_int()
    em += if cp >= 0x2E80 {
      1.0
    } else if c == ' ' ||
      c == '.' ||
      c == ',' ||
      c == ':' ||
      c == 'i' ||
      c == 'l' {
      0.3
    } else if cp >= 0x30 && cp <= 0x39 {
      0.56
    } else if c == 'm' || c == 'w' || c == 'M' || c == 'W' {
      0.85
    } else {
      0.56
    }
  }
  em * font_size * (if weight >= 600 { 1.06 } else { 1.0 })
}

///|
/// The process's text measurer: `(text, font_size, weight) -> advance` in
/// DIPs, from the host's font engine (`install_text_measurer`).
let text_measurer : Ref[((String, Double, Int32) -> Double)?] = { val: None, }

///|
/// Install (`Some`) or drop (`None`) the measurer `measure_text_advance`
/// asks: a host passes its font engine (CoreText, DirectWrite, Pango,
/// `Paint.measureText`, DOM `measureText`), so Canvas 2D `measureText` and
/// text layout agree with what the host draws.
pub fn install_text_measurer(
  measurer : ((String, Double, Int32) -> Double)?,
) -> Unit {
  text_measurer.val = measurer
}

///|
/// Whether a host measurer is installed (otherwise widths are estimates).
pub fn has_text_measurer() -> Bool {
  text_measurer.val is Some(_)
}

///|
/// Advance of `text` at `font_size` DIPs and `weight`: the installed
/// measurer, or `estimate_text_advance`.
pub fn measure_text_advance(
  text : String,
  font_size : Double,
  weight~ : Int32 = 400,
) -> Double {
  match text_measurer.val {
    Some(m) => m(text, font_size, weight)
    None => estimate_text_advance(text, font_size, weight~)
  }
}

///|
/// Left edge of a run of `width` anchored at `x` with `align`.
pub fn text_align_left(align : TextAlign, x : Double, width : Double) -> Double {
  match align {
    Left => x
    Center => x - width / 2.0
    Right => x - width
  }
}
