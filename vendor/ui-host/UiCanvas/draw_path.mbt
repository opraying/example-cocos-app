///|
/// Vector paths, paints and stroke styles for `"HDB1"` `FillPath` /
/// `StrokePath` commands. Coordinates are in the batch's user space (the
/// current transform applies, as for every other command).

///|
/// One verb of a canvas path.
#derive(Eq, Debug)
pub(all) enum PathVerb {
  MoveTo(Double, Double)
  LineTo(Double, Double)
  /// Quadratic Bezier: control point, end point.
  QuadTo(Double, Double, Double, Double)
  /// Cubic Bezier: two control points, end point.
  CubicTo(Double, Double, Double, Double, Double, Double)
  Close
}

///|
/// One color stop of a gradient; `offset` in `[0, 1]`, color components in
/// `[0, 1]` (straight alpha).
#derive(Eq, Debug)
pub(all) struct GradientStop {
  offset : Double
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
/// What a path is filled or stroked with.
#derive(Eq, Debug)
pub(all) enum CanvasPaint {
  /// Straight-alpha RGBA in `[0, 1]`.
  Solid(Double, Double, Double, Double)
  /// Linear gradient from `(x0, y0)` to `(x1, y1)` (user space), padded
  /// with the end colors outside the segment.
  LinearGradient(Double, Double, Double, Double, Array[GradientStop])
}

///|
#derive(Eq, Debug)
pub(all) enum FillRule {
  NonZero
  EvenOdd
}

///|
#derive(Eq, Debug)
pub(all) enum LineCap {
  Butt
  Round
  Square
}

///|
#derive(Eq, Debug)
pub(all) enum LineJoin {
  Miter
  Round
  Bevel
}

///|
/// Horizontal anchor of `DrawText`'s `x`: the run's left edge, center or
/// right edge (the host measures the run with its own fonts).
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Left
  Center
  Right
}

///|
/// Stroke geometry of `StrokePath`. `dash` alternates on / off lengths in
/// user units (empty: solid); `dash_offset` shifts the pattern start.
#derive(Eq, Debug)
pub(all) struct StrokeStyle {
  width : Double
  cap : LineCap
  join : LineJoin
  miter_limit : Double
  dash : Array[Double]
  dash_offset : Double
}

///|
pub fn StrokeStyle::new(
  width : Double,
  cap~ : LineCap = Butt,
  join~ : LineJoin = Miter,
  miter_limit~ : Double = 10.0,
  dash~ : Array[Double] = [],
  dash_offset~ : Double = 0.0,
) -> StrokeStyle {
  { width, cap, join, miter_limit, dash, dash_offset, }
}

///|
/// Solid paint from a packed `0xRRGGBB` color and an alpha.
pub fn CanvasPaint::rgb(rgb : UInt32, alpha~ : Double = 1.0) -> CanvasPaint {
  Solid(
    ((rgb >> 16) & 0xFFU).reinterpret_as_int().to_double() / 255.0,
    ((rgb >> 8) & 0xFFU).reinterpret_as_int().to_double() / 255.0,
    (rgb & 0xFFU).reinterpret_as_int().to_double() / 255.0,
    alpha,
  )
}

///|
/// Color of `paint` at user-space point `(x, y)` (straight alpha).
pub fn CanvasPaint::color_at(
  self : CanvasPaint,
  x : Double,
  y : Double,
) -> (Double, Double, Double, Double) {
  match self {
    Solid(r, g, b, a) => (r, g, b, a)
    LinearGradient(x0, y0, x1, y1, stops) => {
      if stops.is_empty() {
        return (0.0, 0.0, 0.0, 0.0)
      }
      let dx = x1 - x0
      let dy = y1 - y0
      let len2 = dx * dx + dy * dy
      let t = if len2 <= 1.0e-12 {
        0.0
      } else {
        ((x - x0) * dx + (y - y0) * dy) / len2
      }
      gradient_sample(stops, t)
    }
  }
}

///|
fn gradient_sample(
  stops : Array[GradientStop],
  t : Double,
) -> (Double, Double, Double, Double) {
  let first = stops[0]
  if t <= first.offset {
    return (first.r, first.g, first.b, first.a)
  }
  for i in 1..<stops.length() {
    let s1 = stops[i]
    if t <= s1.offset {
      let s0 = stops[i - 1]
      let span = s1.offset - s0.offset
      let k = if span <= 1.0e-12 { 1.0 } else { (t - s0.offset) / span }
      return (
        s0.r + (s1.r - s0.r) * k,
        s0.g + (s1.g - s0.g) * k,
        s0.b + (s1.b - s0.b) * k,
        s0.a + (s1.a - s0.a) * k,
      )
    }
  }
  let last = stops[stops.length() - 1]
  (last.r, last.g, last.b, last.a)
}

///|
/// Polyline through `(xs[i], ys[i])` (`closed` appends `Close`). NaN
/// points break the line into separate sub-paths.
pub fn path_polyline(
  xs : ArrayView[Double],
  ys : ArrayView[Double],
  closed~ : Bool = false,
) -> Array[PathVerb] {
  let n = xs.length().min(ys.length())
  let out : Array[PathVerb] = Array(capacity=n + 1)
  let mut pen = false
  for i in 0..<n {
    let x = xs[i]
    let y = ys[i]
    if x.is_nan() || y.is_nan() {
      pen = false
    } else if pen {
      out.push(LineTo(x, y))
    } else {
      out.push(MoveTo(x, y))
      pen = true
    }
  }
  if closed && !out.is_empty() {
    out.push(Close)
  }
  out
}

///|
/// Monotone cubic (Fritsch-Carlson) curve through points sorted by x: no
/// overshoot between samples, so a smoothed series never invents peaks.
/// NaN points break the curve.
pub fn path_monotone(
  xs : ArrayView[Double],
  ys : ArrayView[Double],
) -> Array[PathVerb] {
  let n = xs.length().min(ys.length())
  let out : Array[PathVerb] = Array(capacity=n + 1)
  let mut i = 0
  while i < n {
    while i < n && (xs[i].is_nan() || ys[i].is_nan()) {
      i = i + 1
    }
    let start = i
    while i < n && !(xs[i].is_nan() || ys[i].is_nan()) {
      i = i + 1
    }
    monotone_run(xs[start:i], ys[start:i], out)
  }
  out
}

///|
fn monotone_run(
  xs : ArrayView[Double],
  ys : ArrayView[Double],
  out : Array[PathVerb],
) -> Unit {
  let n = xs.length()
  if n == 0 {
    return
  }
  out.push(MoveTo(xs[0], ys[0]))
  if n == 1 {
    return
  }
  if n == 2 {
    out.push(LineTo(xs[1], ys[1]))
    return
  }
  // Secant slopes, then tangents limited so each segment stays monotone.
  let d : Array[Double] = Array::make(n - 1, 0.0)
  for k in 0..<(n - 1) {
    let h = xs[k + 1] - xs[k]
    d[k] = if h.abs() <= 1.0e-12 { 0.0 } else { (ys[k + 1] - ys[k]) / h }
  }
  let m : Array[Double] = Array::make(n, 0.0)
  m[0] = d[0]
  m[n - 1] = d[n - 2]
  for k in 1..<(n - 1) {
    m[k] = if d[k - 1] * d[k] <= 0.0 { 0.0 } else { (d[k - 1] + d[k]) / 2.0 }
  }
  for k in 0..<(n - 1) {
    if d[k] == 0.0 {
      m[k] = 0.0
      m[k + 1] = 0.0
    } else {
      let a = m[k] / d[k]
      let b = m[k + 1] / d[k]
      let s = a * a + b * b
      if s > 9.0 {
        let t = 3.0 / s.sqrt()
        m[k] = t * a * d[k]
        m[k + 1] = t * b * d[k]
      }
    }
  }
  for k in 0..<(n - 1) {
    let h = (xs[k + 1] - xs[k]) / 3.0
    out.push(
      CubicTo(
        xs[k] + h,
        ys[k] + m[k] * h,
        xs[k + 1] - h,
        ys[k + 1] - m[k + 1] * h,
        xs[k + 1],
        ys[k + 1],
      ),
    )
  }
}

///|
fn hdb_push_paint(buf : Array[Byte], paint : CanvasPaint) -> Unit {
  match paint {
    Solid(r, g, b, a) => {
      buf.push(b'\x00')
      hdb_push_f32_le(buf, r)
      hdb_push_f32_le(buf, g)
      hdb_push_f32_le(buf, b)
      hdb_push_f32_le(buf, a)
    }
    LinearGradient(x0, y0, x1, y1, stops) => {
      buf.push(b'\x01')
      hdb_push_f32_le(buf, x0)
      hdb_push_f32_le(buf, y0)
      hdb_push_f32_le(buf, x1)
      hdb_push_f32_le(buf, y1)
      let n = stops.length().min(255)
      hdb_push_u16_le(buf, n)
      for i in 0..<n {
        let s = stops[i]
        hdb_push_f32_le(buf, s.offset)
        hdb_push_f32_le(buf, s.r)
        hdb_push_f32_le(buf, s.g)
        hdb_push_f32_le(buf, s.b)
        hdb_push_f32_le(buf, s.a)
      }
    }
  }
}

///|
fn hdb_push_path(buf : Array[Byte], path : ArrayView[PathVerb]) -> Unit {
  hdb_push_u32_le(buf, path.length().reinterpret_as_uint())
  for v in path {
    match v {
      MoveTo(x, y) => {
        buf.push(b'\x00')
        hdb_push_f32_le(buf, x)
        hdb_push_f32_le(buf, y)
      }
      LineTo(x, y) => {
        buf.push(b'\x01')
        hdb_push_f32_le(buf, x)
        hdb_push_f32_le(buf, y)
      }
      QuadTo(cx, cy, x, y) => {
        buf.push(b'\x02')
        hdb_push_f32_le(buf, cx)
        hdb_push_f32_le(buf, cy)
        hdb_push_f32_le(buf, x)
        hdb_push_f32_le(buf, y)
      }
      CubicTo(c1x, c1y, c2x, c2y, x, y) => {
        buf.push(b'\x03')
        hdb_push_f32_le(buf, c1x)
        hdb_push_f32_le(buf, c1y)
        hdb_push_f32_le(buf, c2x)
        hdb_push_f32_le(buf, c2y)
        hdb_push_f32_le(buf, x)
        hdb_push_f32_le(buf, y)
      }
      Close => buf.push(b'\x04')
    }
  }
}

///|
fn line_cap_code(c : LineCap) -> Byte {
  match c {
    Butt => b'\x00'
    Round => b'\x01'
    Square => b'\x02'
  }
}

///|
fn line_join_code(j : LineJoin) -> Byte {
  match j {
    Miter => b'\x00'
    Round => b'\x01'
    Bevel => b'\x02'
  }
}

///|
fn text_align_code(a : TextAlign) -> Byte {
  match a {
    Left => b'\x00'
    Center => b'\x01'
    Right => b'\x02'
  }
}

///|
fn text_align_of_code(b : Int32) -> TextAlign {
  match b {
    1 => Center
    2 => Right
    _ => Left
  }
}

///|
/// Fill `path` (sub-paths close implicitly) with `paint`.
pub fn DrawBatchBuilder::fill_path(
  self : DrawBatchBuilder,
  path : ArrayView[PathVerb],
  paint : CanvasPaint,
  rule~ : FillRule = NonZero,
) -> Unit {
  if path.is_empty() {
    return
  }
  self.buf.push(DRAW_BATCH_OP_FILL_PATH)
  self.buf.push(
    match rule {
      NonZero => b'\x00'
      EvenOdd => b'\x01'
    },
  )
  hdb_push_paint(self.buf, paint)
  hdb_push_path(self.buf, path)
  self.bump()
}

///|
/// Stroke `path` with `stroke` geometry and `paint`.
pub fn DrawBatchBuilder::stroke_path(
  self : DrawBatchBuilder,
  path : ArrayView[PathVerb],
  stroke : StrokeStyle,
  paint : CanvasPaint,
) -> Unit {
  if path.is_empty() {
    return
  }
  self.buf.push(DRAW_BATCH_OP_STROKE_PATH)
  hdb_push_f32_le(self.buf, stroke.width)
  self.buf.push(line_cap_code(stroke.cap))
  self.buf.push(line_join_code(stroke.join))
  hdb_push_f32_le(self.buf, stroke.miter_limit)
  hdb_push_f32_le(self.buf, stroke.dash_offset)
  let nd = stroke.dash.length().min(64)
  hdb_push_u16_le(self.buf, nd)
  for i in 0..<nd {
    hdb_push_f32_le(self.buf, stroke.dash[i])
  }
  hdb_push_paint(self.buf, paint)
  hdb_push_path(self.buf, path)
  self.bump()
}

///|
/// Fill the band between two curves sampled on a regular x grid: sample
/// `i` is at `x0 + i * dx` with `tops[i]` and `bots[i]` (either order),
/// joined linearly; NaN in either curve breaks the band. The same region
/// as `fill_path(band_path(x0, dx, tops, bots), paint)`, but hosts can
/// rasterize it per pixel column, so dense chart lines, areas and ranges
/// cost the plot width instead of a general polygon fill.
pub fn DrawBatchBuilder::fill_band(
  self : DrawBatchBuilder,
  x0 : Double,
  dx : Double,
  tops : ArrayView[Double],
  bots : ArrayView[Double],
  paint : CanvasPaint,
) -> Unit {
  let n = tops.length().min(bots.length())
  if n < 2 || !(dx > 0.0) {
    return
  }
  self.buf.push(DRAW_BATCH_OP_FILL_BAND)
  hdb_push_f32_le(self.buf, x0)
  hdb_push_f32_le(self.buf, dx)
  hdb_push_u32_le(self.buf, n.reinterpret_as_uint())
  for i in 0..<n {
    hdb_push_f32_le(self.buf, tops[i])
  }
  for i in 0..<n {
    hdb_push_f32_le(self.buf, bots[i])
  }
  hdb_push_paint(self.buf, paint)
  self.bump()
}

///|
/// The outline of a `FillBand`: per NaN-free run of at least two samples,
/// the tops left to right, then the bottoms back, closed.
pub fn band_path(
  x0 : Double,
  dx : Double,
  tops : ArrayView[Double],
  bots : ArrayView[Double],
) -> Array[PathVerb] {
  let n = tops.length().min(bots.length())
  let out : Array[PathVerb] = Array(capacity=2 * n + 2)
  let gap = fn(i : Int32) { tops[i].is_nan() || bots[i].is_nan() }
  let mut i = 0
  while i < n {
    while i < n && gap(i) {
      i = i + 1
    }
    let s = i
    while i < n && !gap(i) {
      i = i + 1
    }
    if i - s < 2 {
      continue
    }
    out.push(MoveTo(x0 + dx * s.to_double(), tops[s]))
    for k in (s + 1)..<i {
      out.push(LineTo(x0 + dx * k.to_double(), tops[k]))
    }
    let mut k = i - 1
    while k >= s {
      out.push(LineTo(x0 + dx * k.to_double(), bots[k]))
      k = k - 1
    }
    out.push(Close)
  }
  out
}

///|
/// Append an already-built command (the inverse of `draw_batch_decode`).
pub fn DrawBatchBuilder::push_cmd(
  self : DrawBatchBuilder,
  cmd : DrawBatchCmd,
) -> Unit {
  match cmd {
    Save => self.save()
    Restore => self.restore()
    Translate(x, y) => self.translate(x, y)
    Scale(x, y) => self.scale(x, y)
    Rotate(a) => self.rotate(a)
    SetAlpha(a) => self.set_alpha(a)
    ClipRect(x, y, w, h) => self.clip_rect(x, y, w, h)
    ClipRoundRect(x, y, w, h, rx, ry) =>
      self.clip_round_rect(x, y, w, h, rx, ry)
    ClearRect(x, y, w, h) => self.clear_rect(x, y, w, h)
    FillRect(x, y, w, h, r, g, b, a) => self.fill_rect(x, y, w, h, r, g, b, a~)
    StrokeRect(x, y, w, h, lw, r, g, b, a) =>
      self.stroke_rect(x, y, w, h, lw, r, g, b, a~)
    FillRoundRect(x, y, w, h, rx, ry, r, g, b, a) =>
      self.fill_round_rect(x, y, w, h, rx, ry, r, g, b, a~)
    StrokeRoundRect(x, y, w, h, rx, ry, lw, r, g, b, a) =>
      self.stroke_round_rect(x, y, w, h, rx, ry, lw, r, g, b, a~)
    DrawLine(x1, y1, x2, y2, lw, r, g, b, a) =>
      self.draw_line(x1, y1, x2, y2, lw, r, g, b, a~)
    FillCircle(cx, cy, rad, r, g, b, a) =>
      self.fill_circle(cx, cy, rad, r, g, b, a~)
    StrokeCircle(cx, cy, rad, lw, r, g, b, a) =>
      self.stroke_circle(cx, cy, rad, lw, r, g, b, a~)
    DrawArc(cx, cy, rad, a0, a1, lw, r, g, b, a, stroke, ccw) =>
      self.draw_arc(
        cx,
        cy,
        rad,
        a0,
        a1,
        lw,
        r,
        g,
        b,
        a~,
        stroke~,
        counterclockwise=ccw,
      )
    DrawText(text, x, y, size, weight, align, r, g, b, a) =>
      self.draw_text(text, x, y, size, r, g, b, a~, font_weight=weight, align~)
    DrawBitmapRgba(dx, dy, dw, dh, iw, ih, pix, alpha, premul) =>
      ignore(
        self.draw_bitmap_rgba(
          dx,
          dy,
          dw,
          dh,
          iw,
          ih,
          pix,
          alpha~,
          premultiplied=premul,
        ),
      )
    FillPath(path, rule, paint) => self.fill_path(path, paint, rule~)
    StrokePath(path, stroke, paint) => self.stroke_path(path, stroke, paint)
    FillBand(x0, dx, tops, bots, paint) =>
      self.fill_band(x0, dx, tops, bots, paint)
  }
}

///|
/// Reads `"HDB1"` path payloads; every reader returns `None` on a short
/// or malformed buffer.
priv struct HdbReader {
  bytes : Bytes
  mut pos : Int32
}

///|
fn HdbReader::has(self : HdbReader, k : Int32) -> Bool {
  self.pos + k <= self.bytes.length()
}

///|
fn HdbReader::f32(self : HdbReader) -> Double {
  let v = hdb_rd_f32_le(self.bytes, self.pos)
  self.pos += 4
  v
}

///|
fn HdbReader::u8(self : HdbReader) -> Int32 {
  let v = self.bytes[self.pos].to_int()
  self.pos += 1
  v
}

///|
fn HdbReader::u16(self : HdbReader) -> Int32 {
  let v = hdb_rd_u16_le(self.bytes, self.pos)
  self.pos += 2
  v
}

///|
fn hdb_read_paint(rd : HdbReader) -> CanvasPaint? {
  guard rd.has(1) else { return None }
  match rd.u8() {
    0 => {
      guard rd.has(16) else { return None }
      let r = rd.f32()
      let g = rd.f32()
      let b = rd.f32()
      let a = rd.f32()
      Some(Solid(r, g, b, a))
    }
    1 => {
      guard rd.has(18) else { return None }
      let x0 = rd.f32()
      let y0 = rd.f32()
      let x1 = rd.f32()
      let y1 = rd.f32()
      let n = rd.u16()
      guard rd.has(n * 20) else { return None }
      let stops : Array[GradientStop] = Array(capacity=n)
      for _ in 0..<n {
        let offset = rd.f32()
        let r = rd.f32()
        let g = rd.f32()
        let b = rd.f32()
        let a = rd.f32()
        stops.push({ offset, r, g, b, a, })
      }
      Some(LinearGradient(x0, y0, x1, y1, stops))
    }
    _ => None
  }
}

///|
fn hdb_read_path(rd : HdbReader) -> Array[PathVerb]? {
  guard rd.has(4) else { return None }
  let nu = hdb_rd_u32_le(rd.bytes, rd.pos)
  rd.pos += 4
  if nu > 4000000U {
    return None
  }
  let n = nu.reinterpret_as_int()
  let out : Array[PathVerb] = Array(capacity=n)
  for _ in 0..<n {
    guard rd.has(1) else { return None }
    match rd.u8() {
      0 => {
        guard rd.has(8) else { return None }
        let x = rd.f32()
        let y = rd.f32()
        out.push(MoveTo(x, y))
      }
      1 => {
        guard rd.has(8) else { return None }
        let x = rd.f32()
        let y = rd.f32()
        out.push(LineTo(x, y))
      }
      2 => {
        guard rd.has(16) else { return None }
        let cx = rd.f32()
        let cy = rd.f32()
        let x = rd.f32()
        let y = rd.f32()
        out.push(QuadTo(cx, cy, x, y))
      }
      3 => {
        guard rd.has(24) else { return None }
        let c1x = rd.f32()
        let c1y = rd.f32()
        let c2x = rd.f32()
        let c2y = rd.f32()
        let x = rd.f32()
        let y = rd.f32()
        out.push(CubicTo(c1x, c1y, c2x, c2y, x, y))
      }
      4 => out.push(Close)
      _ => return None
    }
  }
  Some(out)
}

///|
/// Decode a `FillPath` payload at `pos`: `(cmd, next_pos)`.
fn hdb_decode_fill_path(bytes : Bytes, pos : Int32) -> (DrawBatchCmd, Int32)? {
  let rd = { bytes, pos, }
  guard rd.has(1) else { return None }
  let rule : FillRule = if rd.u8() == 1 { EvenOdd } else { NonZero }
  guard hdb_read_paint(rd) is Some(paint) else { return None }
  guard hdb_read_path(rd) is Some(path) else { return None }
  Some((FillPath(path, rule, paint), rd.pos))
}

///|
/// Decode a `StrokePath` payload at `pos`: `(cmd, next_pos)`.
fn hdb_decode_stroke_path(bytes : Bytes, pos : Int32) -> (DrawBatchCmd, Int32)? {
  let rd = { bytes, pos, }
  guard rd.has(16) else { return None }
  let width = rd.f32()
  let cap : LineCap = match rd.u8() {
    1 => Round
    2 => Square
    _ => Butt
  }
  let join : LineJoin = match rd.u8() {
    1 => Round
    2 => Bevel
    _ => Miter
  }
  let miter_limit = rd.f32()
  let dash_offset = rd.f32()
  let nd = rd.u16()
  guard rd.has(nd * 4) else { return None }
  let dash : Array[Double] = Array(capacity=nd)
  for _ in 0..<nd {
    dash.push(rd.f32())
  }
  guard hdb_read_paint(rd) is Some(paint) else { return None }
  guard hdb_read_path(rd) is Some(path) else { return None }
  Some(
    (
      StrokePath(
        path,
        { width, cap, join, miter_limit, dash, dash_offset, },
        paint,
      ),
      rd.pos,
    ),
  )
}

///|
/// Decode a `FillBand` payload at `pos`: `(cmd, next_pos)`.
fn hdb_decode_fill_band(bytes : Bytes, pos : Int32) -> (DrawBatchCmd, Int32)? {
  let rd = { bytes, pos, }
  guard rd.has(12) else { return None }
  let x0 = rd.f32()
  let dx = rd.f32()
  let nu = hdb_rd_u32_le(rd.bytes, rd.pos)
  rd.pos += 4
  if nu > 4000000U {
    return None
  }
  let n = nu.reinterpret_as_int()
  guard rd.has(n * 8) else { return None }
  let tops : Array[Double] = Array(capacity=n)
  for _ in 0..<n {
    tops.push(rd.f32())
  }
  let bots : Array[Double] = Array(capacity=n)
  for _ in 0..<n {
    bots.push(rd.f32())
  }
  guard hdb_read_paint(rd) is Some(paint) else { return None }
  Some((FillBand(x0, dx, tops, bots, paint), rd.pos))
}
