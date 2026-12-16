///|
/// `textAlign`. `Start` / `End` follow left-to-right text.
#derive(Eq, Debug)
pub(all) enum TextAlign {
  Start
  End
  Left
  Right
  Center
}

///|
/// `textBaseline`, placed with the 0.8 / 0.2 em ascent / descent HDB1 text
/// assumes.
#derive(Eq, Debug)
pub(all) enum TextBaseline {
  Alphabetic
  Top
  Hanging
  Middle
  Ideographic
  Bottom
}

///|
/// `createLinearGradient(x0, y0, x1, y1)` with its color stops, in the user
/// space of the draw that paints with it.
pub struct CanvasGradient {
  x0 : Double
  y0 : Double
  x1 : Double
  y1 : Double
  priv stops : Array[@UiCanvas.GradientStop]
}

///|
pub fn CanvasGradient::linear(
  x0 : Double,
  y0 : Double,
  x1 : Double,
  y1 : Double,
) -> CanvasGradient {
  { x0, y0, x1, y1, stops: [], }
}

///|
/// `addColorStop(offset, color)`; `false` (and no stop) for an offset
/// outside 0-1 or a color that does not parse.
pub fn CanvasGradient::add_color_stop(
  self : CanvasGradient,
  offset : Double,
  color : String,
) -> Bool {
  match parse_css_rgba(color) {
    Some((r, g, b, a)) => self.add_color_stop_rgba(offset, r, g, b, a)
    None => false
  }
}

///|
pub fn CanvasGradient::add_color_stop_rgba(
  self : CanvasGradient,
  offset : Double,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Bool {
  if !(offset >= 0.0 && offset <= 1.0) {
    return false
  }
  // Stops stay sorted; equal offsets keep insertion order (a hard edge).
  let mut at = self.stops.length()
  while at > 0 && self.stops[at - 1].offset > offset {
    at -= 1
  }
  self.stops.insert(at, { offset, r, g, b, a, })
  true
}

///|
priv enum Paint {
  Rgba(Double, Double, Double, Double)
  Gradient(CanvasGradient)
}

///|
/// `measureText`'s result. Widths come from the host font engine when one
/// is installed (`UiCanvas.install_text_measurer`); vertical metrics use
/// a 0.8 / 0.2 em ascent / descent.
#derive(Eq, Debug)
pub(all) struct TextMetrics {
  width : Double
  actual_bounding_box_left : Double
  actual_bounding_box_right : Double
  font_bounding_box_ascent : Double
  font_bounding_box_descent : Double
}

///|
priv struct State {
  mut fill : Paint
  mut stroke : Paint
  mut line_width : Double
  mut line_cap : @UiCanvas.LineCap
  mut line_join : @UiCanvas.LineJoin
  mut miter_limit : Double
  mut dash : Array[Double]
  mut dash_offset : Double
  mut alpha : Double
  mut font : CanvasFont
  mut text_align : TextAlign
  mut text_baseline : TextBaseline
  mut ctm : Transform2D
}

///|
fn State::default() -> State {
  {
    fill: Rgba(0.0, 0.0, 0.0, 1.0),
    stroke: Rgba(0.0, 0.0, 0.0, 1.0),
    line_width: 1.0,
    line_cap: Butt,
    line_join: Miter,
    miter_limit: 10.0,
    dash: [],
    dash_offset: 0.0,
    alpha: 1.0,
    font: CanvasFont::default(),
    text_align: Start,
    text_baseline: Alphabetic,
    ctm: Transform2D::identity(),
  }
}

///|
fn State::copy(self : State) -> State {
  { ..self, dash: self.dash.copy(), }
}

///|
/// A `CanvasRenderingContext2D` recording into an HDB1 batch (`to_bytes`)
/// that a `ui:custom:canvas` / `ui:custom:gpu` view presents. Method names
/// are the web API's in snake case.
///
/// Like the web canvas, path points take the transform current when they
/// are added (the path lives in canvas space), while draws take the
/// transform current at the draw. `clip()` clips to the path's bounds
/// (HDB1 clips are rectangles); `strokeText` fills with the stroke style;
/// `globalCompositeOperation` and shadows are not recorded.
pub struct Context2D {
  priv builder : @UiCanvas.DrawBatchBuilder
  priv mut state : State
  priv stack : Array[State]
  // Current path in canvas space (the transform already applied).
  priv path : Array[@UiCanvas.PathVerb]
  priv mut subpath_start : (Double, Double)?
  priv mut current : (Double, Double)?
}

///|
pub fn Context2D::new() -> Context2D {
  {
    builder: @UiCanvas.DrawBatchBuilder::new(),
    state: State::default(),
    stack: [],
    path: [],
    subpath_start: None,
    current: None,
  }
}

///|
/// The underlying batch builder, for mixing fast-path HDB1 commands in.
pub fn Context2D::builder(self : Context2D) -> @UiCanvas.DrawBatchBuilder {
  self.builder
}

///|
/// The recorded HDB1 batch.
pub fn Context2D::to_bytes(self : Context2D) -> Bytes {
  self.builder.to_bytes()
}

///|
/// Commands recorded since the last `clear`.
pub fn Context2D::command_count(self : Context2D) -> Int32 {
  self.builder.len()
}

///|
/// Drop the recorded commands, keeping the drawing state (a new frame).
/// Undo the transform the recorded batch had built up first, so the next
/// frame's commands start from the current transform.
pub fn Context2D::clear(self : Context2D) -> Unit {
  self.builder.clear()
  self.stack.clear()
  if !self.state.ctm.is_identity() {
    emit_transform(self.builder, self.state.ctm)
  }
}

///|
/// `reset()`: drop the commands, the state stack, the path and every
/// setting.
pub fn Context2D::reset(self : Context2D) -> Unit {
  self.builder.clear()
  self.stack.clear()
  self.state = State::default()
  self.path.clear()
  self.subpath_start = None
  self.current = None
}

// ---- state ------------------------------------------------------------------

///|
pub fn Context2D::save(self : Context2D) -> Unit {
  self.stack.push(self.state.copy())
  self.builder.save()
}

///|
pub fn Context2D::restore(self : Context2D) -> Unit {
  match self.stack.pop() {
    Some(s) => {
      self.state = s
      self.builder.restore()
    }
    None => ()
  }
}

///|
pub fn Context2D::set_global_alpha(self : Context2D, a : Double) -> Unit {
  if a >= 0.0 && a <= 1.0 {
    self.state.alpha = a
  }
}

///|
pub fn Context2D::global_alpha(self : Context2D) -> Double {
  self.state.alpha
}

///|
/// `fillStyle = "<css color>"`; `false` (no change) when it does not parse.
pub fn Context2D::set_fill_style(self : Context2D, css : String) -> Bool {
  match parse_css_rgba(css) {
    Some((r, g, b, a)) => {
      self.state.fill = Rgba(r, g, b, a)
      true
    }
    None => false
  }
}

///|
pub fn Context2D::set_fill_rgba(
  self : Context2D,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.state.fill = Rgba(r, g, b, a)
}

///|
pub fn Context2D::set_fill_gradient(
  self : Context2D,
  g : CanvasGradient,
) -> Unit {
  self.state.fill = Gradient(g)
}

///|
/// `fillStyle` as the web serializes it (`#rrggbb` / `rgba(...)`);
/// `None` for a gradient.
pub fn Context2D::fill_style(self : Context2D) -> String? {
  paint_css(self.state.fill)
}

///|
pub fn Context2D::set_stroke_style(self : Context2D, css : String) -> Bool {
  match parse_css_rgba(css) {
    Some((r, g, b, a)) => {
      self.state.stroke = Rgba(r, g, b, a)
      true
    }
    None => false
  }
}

///|
pub fn Context2D::set_stroke_rgba(
  self : Context2D,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.state.stroke = Rgba(r, g, b, a)
}

///|
pub fn Context2D::set_stroke_gradient(
  self : Context2D,
  g : CanvasGradient,
) -> Unit {
  self.state.stroke = Gradient(g)
}

///|
pub fn Context2D::stroke_style(self : Context2D) -> String? {
  paint_css(self.state.stroke)
}

///|
fn paint_css(p : Paint) -> String? {
  match p {
    Rgba(r, g, b, a) => Some(rgba_to_canvas_css(r, g, b, a))
    Gradient(_) => None
  }
}

///|
pub fn Context2D::set_line_width(self : Context2D, w : Double) -> Unit {
  if w > 0.0 && w == w {
    self.state.line_width = w
  }
}

///|
pub fn Context2D::line_width(self : Context2D) -> Double {
  self.state.line_width
}

///|
pub fn Context2D::miter_limit(self : Context2D) -> Double {
  self.state.miter_limit
}

///|
pub fn Context2D::line_dash_offset(self : Context2D) -> Double {
  self.state.dash_offset
}

///|
pub fn Context2D::set_line_cap(
  self : Context2D,
  cap : @UiCanvas.LineCap,
) -> Unit {
  self.state.line_cap = cap
}

///|
pub fn Context2D::line_cap(self : Context2D) -> @UiCanvas.LineCap {
  self.state.line_cap
}

///|
pub fn Context2D::set_line_join(
  self : Context2D,
  join : @UiCanvas.LineJoin,
) -> Unit {
  self.state.line_join = join
}

///|
pub fn Context2D::line_join(self : Context2D) -> @UiCanvas.LineJoin {
  self.state.line_join
}

///|
pub fn Context2D::set_miter_limit(self : Context2D, v : Double) -> Unit {
  if v > 0.0 {
    self.state.miter_limit = v
  }
}

///|
/// `setLineDash(segments)`: ignored when a value is negative; an odd count
/// repeats the list, as the web does.
pub fn Context2D::set_line_dash(self : Context2D, dash : Array[Double]) -> Unit {
  for v in dash {
    if !(v >= 0.0) {
      return
    }
  }
  self.state.dash = if dash.length() % 2 == 1 {
    dash + dash
  } else {
    dash.copy()
  }
}

///|
pub fn Context2D::line_dash(self : Context2D) -> Array[Double] {
  self.state.dash.copy()
}

///|
pub fn Context2D::set_line_dash_offset(self : Context2D, v : Double) -> Unit {
  self.state.dash_offset = v
}

///|
/// `font = "<css font>"`; `false` (no change) when it does not parse.
pub fn Context2D::set_font(self : Context2D, css : String) -> Bool {
  match parse_css_font(css) {
    Some(f) => {
      self.state.font = f
      true
    }
    None => false
  }
}

///|
/// Size (px) and weight directly, without a CSS string.
pub fn Context2D::set_font_px(
  self : Context2D,
  size : Double,
  weight~ : Int32 = 400,
) -> Unit {
  if size > 0.0 {
    self.state.font = { ..self.state.font, size, weight, }
  }
}

///|
pub fn Context2D::font(self : Context2D) -> String {
  self.state.font.to_css()
}

///|
pub fn Context2D::set_text_align(self : Context2D, align : TextAlign) -> Unit {
  self.state.text_align = align
}

///|
pub fn Context2D::text_align(self : Context2D) -> TextAlign {
  self.state.text_align
}

///|
pub fn Context2D::set_text_baseline(
  self : Context2D,
  baseline : TextBaseline,
) -> Unit {
  self.state.text_baseline = baseline
}

///|
pub fn Context2D::text_baseline(self : Context2D) -> TextBaseline {
  self.state.text_baseline
}

// ---- transforms ---------------------------------------------------------------

///|
pub fn Context2D::translate(self : Context2D, x : Double, y : Double) -> Unit {
  self.state.ctm = self.state.ctm.multiply(Transform2D::translation(x, y))
  self.builder.translate(x, y)
}

///|
pub fn Context2D::scale(self : Context2D, x : Double, y : Double) -> Unit {
  self.state.ctm = self.state.ctm.multiply(Transform2D::scaling(x, y))
  self.builder.scale(x, y)
}

///|
pub fn Context2D::rotate(self : Context2D, angle : Double) -> Unit {
  self.state.ctm = self.state.ctm.multiply(Transform2D::rotation(angle))
  self.builder.rotate(angle)
}

///|
/// `transform(a, b, c, d, e, f)`: multiply the current transform.
pub fn Context2D::transform(self : Context2D, m : Transform2D) -> Unit {
  self.state.ctm = self.state.ctm.multiply(m)
  emit_transform(self.builder, m)
}

///|
/// `setTransform(a, b, c, d, e, f)`. From a singular current transform the
/// batch cannot get back, so later draws are dropped until `restore`.
pub fn Context2D::set_transform(self : Context2D, m : Transform2D) -> Unit {
  match self.state.ctm.invert() {
    Some(inv) => emit_transform(self.builder, inv.multiply(m))
    None => ()
  }
  self.state.ctm = m
}

///|
pub fn Context2D::reset_transform(self : Context2D) -> Unit {
  self.set_transform(Transform2D::identity())
}

///|
/// `getTransform()`.
pub fn Context2D::get_transform(self : Context2D) -> Transform2D {
  self.state.ctm
}

///|
/// Record `m` as HDB1 translate / rotate / scale / rotate.
fn emit_transform(b : @UiCanvas.DrawBatchBuilder, m : Transform2D) -> Unit {
  if m.is_identity() {
    return
  }
  let (tx, ty, phi, sx, sy, theta) = m.decompose()
  if tx != 0.0 || ty != 0.0 {
    b.translate(tx, ty)
  }
  if phi != 0.0 {
    b.rotate(phi)
  }
  if sx != 1.0 || sy != 1.0 {
    b.scale(sx, sy)
  }
  if theta != 0.0 {
    b.rotate(theta)
  }
}

// ---- paths --------------------------------------------------------------------

///|
pub fn Context2D::begin_path(self : Context2D) -> Unit {
  self.path.clear()
  self.subpath_start = None
  self.current = None
}

///|
fn Context2D::to_canvas(
  self : Context2D,
  x : Double,
  y : Double,
) -> (Double, Double) {
  self.state.ctm.apply(x, y)
}

///|
pub fn Context2D::move_to(self : Context2D, x : Double, y : Double) -> Unit {
  let p = self.to_canvas(x, y)
  self.path.push(MoveTo(p.0, p.1))
  self.subpath_start = Some(p)
  self.current = Some(p)
}

///|
/// Start a subpath at canvas-space `p` unless one is open.
fn Context2D::ensure_subpath(self : Context2D, p : (Double, Double)) -> Unit {
  if self.current is None {
    self.path.push(MoveTo(p.0, p.1))
    self.subpath_start = Some(p)
    self.current = Some(p)
  }
}

///|
pub fn Context2D::line_to(self : Context2D, x : Double, y : Double) -> Unit {
  let p = self.to_canvas(x, y)
  if self.current is None {
    self.ensure_subpath(p)
    return
  }
  self.path.push(LineTo(p.0, p.1))
  self.current = Some(p)
}

///|
pub fn Context2D::quadratic_curve_to(
  self : Context2D,
  cpx : Double,
  cpy : Double,
  x : Double,
  y : Double,
) -> Unit {
  let c = self.to_canvas(cpx, cpy)
  let p = self.to_canvas(x, y)
  self.ensure_subpath(c)
  self.path.push(QuadTo(c.0, c.1, p.0, p.1))
  self.current = Some(p)
}

///|
pub fn Context2D::bezier_curve_to(
  self : Context2D,
  cp1x : Double,
  cp1y : Double,
  cp2x : Double,
  cp2y : Double,
  x : Double,
  y : Double,
) -> Unit {
  let c1 = self.to_canvas(cp1x, cp1y)
  let c2 = self.to_canvas(cp2x, cp2y)
  let p = self.to_canvas(x, y)
  self.ensure_subpath(c1)
  self.path.push(CubicTo(c1.0, c1.1, c2.0, c2.1, p.0, p.1))
  self.current = Some(p)
}

///|
pub fn Context2D::close_path(self : Context2D) -> Unit {
  match self.subpath_start {
    Some(start) if self.current is Some(_) => {
      self.path.push(Close)
      self.current = Some(start)
    }
    _ => ()
  }
}

///|
/// `rect(x, y, w, h)`: a closed subpath; the current point ends at (x, y).
pub fn Context2D::rect(
  self : Context2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.move_to(x, y)
  self.line_to(x + w, y)
  self.line_to(x + w, y + h)
  self.line_to(x, y + h)
  self.close_path()
}

///|
/// `roundRect(x, y, w, h, radii)`: `radii` is 1-4 numbers as on the web
/// (all corners; top-left+bottom-right / top-right+bottom-left; ...).
/// Radii that overlap are scaled down together.
pub fn Context2D::round_rect(
  self : Context2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  radii : Array[Double],
) -> Unit {
  let (tl, tr, br, bl) = match radii {
    [] => (0.0, 0.0, 0.0, 0.0)
    [r] => (r, r, r, r)
    [a, b] => (a, b, a, b)
    [a, b, c] => (a, b, c, b)
    [a, b, c, d, ..] => (a, b, c, d)
  }
  let left = if w < 0.0 { x + w } else { x }
  let top = if h < 0.0 { y + h } else { y }
  let aw = w.abs()
  let ah = h.abs()
  let mut tl = tl.max(0.0)
  let mut tr = tr.max(0.0)
  let mut br = br.max(0.0)
  let mut bl = bl.max(0.0)
  let mut k = 1.0
  for pair in [(tl + tr, aw), (bl + br, aw), (tl + bl, ah), (tr + br, ah)] {
    if pair.0 > pair.1 && pair.0 > 0.0 {
      k = k.min(pair.1 / pair.0)
    }
  }
  tl = tl * k
  tr = tr * k
  br = br * k
  bl = bl * k
  let half_pi = 1.5707963267948966
  let pi = 3.141592653589793
  self.move_to(left + tl, top)
  self.line_to(left + aw - tr, top)
  self.ellipse_segments(
    left + aw - tr,
    top + tr,
    tr,
    tr,
    0.0,
    -half_pi,
    half_pi,
  )
  self.line_to(left + aw, top + ah - br)
  self.ellipse_segments(
    left + aw - br,
    top + ah - br,
    br,
    br,
    0.0,
    0.0,
    half_pi,
  )
  self.line_to(left + bl, top + ah)
  self.ellipse_segments(left + bl, top + ah - bl, bl, bl, 0.0, half_pi, half_pi)
  self.line_to(left, top + tl)
  self.ellipse_segments(left + tl, top + tl, tl, tl, 0.0, pi, half_pi)
  self.close_path()
  self.move_to(left, top)
}

///|
/// `arc(x, y, radius, startAngle, endAngle, counterclockwise)`. Angles in
/// radians from +x, clockwise on screen. Joins the current point with a
/// line, as on the web.
pub fn Context2D::arc(
  self : Context2D,
  x : Double,
  y : Double,
  radius : Double,
  start_angle : Double,
  end_angle : Double,
  counterclockwise~ : Bool = false,
) -> Unit {
  self.ellipse(
    x,
    y,
    radius,
    radius,
    0.0,
    start_angle,
    end_angle,
    counterclockwise~,
  )
}

///|
/// `ellipse(x, y, rx, ry, rotation, startAngle, endAngle, counterclockwise)`.
pub fn Context2D::ellipse(
  self : Context2D,
  x : Double,
  y : Double,
  rx : Double,
  ry : Double,
  rotation : Double,
  start_angle : Double,
  end_angle : Double,
  counterclockwise~ : Bool = false,
) -> Unit {
  if rx < 0.0 || ry < 0.0 {
    return
  }
  let two_pi = 6.283185307179586
  let sweep = if !counterclockwise && end_angle - start_angle >= two_pi {
    two_pi
  } else if counterclockwise && start_angle - end_angle >= two_pi {
    -two_pi
  } else {
    let mut s = end_angle - start_angle
    if counterclockwise {
      s = -num_mod(-s, two_pi)
    } else {
      s = num_mod(s, two_pi)
    }
    s
  }
  let start = ellipse_point(x, y, rx, ry, rotation, start_angle)
  if self.current is None {
    self.move_to(start.0, start.1)
  } else {
    self.line_to(start.0, start.1)
  }
  self.ellipse_segments(x, y, rx, ry, rotation, start_angle, sweep)
}

///|
fn num_mod(a : Double, m : Double) -> Double {
  let r = a - (a / m).floor() * m
  if r < 0.0 {
    r + m
  } else {
    r
  }
}

///|
fn ellipse_point(
  x : Double,
  y : Double,
  rx : Double,
  ry : Double,
  rotation : Double,
  t : Double,
) -> (Double, Double) {
  let px = rx * @math.cos(t)
  let py = ry * @math.sin(t)
  let cr = @math.cos(rotation)
  let sr = @math.sin(rotation)
  (x + px * cr - py * sr, y + px * sr + py * cr)
}

///|
/// Append the arc from `start` over `sweep` (user space) as cubic Béziers
/// of at most a quarter turn each.
fn Context2D::ellipse_segments(
  self : Context2D,
  x : Double,
  y : Double,
  rx : Double,
  ry : Double,
  rotation : Double,
  start : Double,
  sweep : Double,
) -> Unit {
  if sweep == 0.0 || (rx == 0.0 && ry == 0.0) {
    return
  }
  let half_pi = 1.5707963267948966
  let n = (sweep.abs() / half_pi).ceil().to_int().max(1)
  let delta = sweep / n.to_double()
  let k = 4.0 / 3.0 * @math.tan(delta / 4.0)
  let cr = @math.cos(rotation)
  let sr = @math.sin(rotation)
  let map = fn(ux : Double, uy : Double) {
    let px = rx * ux
    let py = ry * uy
    (x + px * cr - py * sr, y + px * sr + py * cr)
  }
  let start_pt = map(@math.cos(start), @math.sin(start))
  self.ensure_subpath(self.to_canvas(start_pt.0, start_pt.1))
  let mut t0 = start
  for _ in 0..<n {
    let t1 = t0 + delta
    let c0 = @math.cos(t0)
    let s0 = @math.sin(t0)
    let c1 = @math.cos(t1)
    let s1 = @math.sin(t1)
    let p1 = map(c0 - k * s0, s0 + k * c0)
    let p2 = map(c1 + k * s1, s1 - k * c1)
    let p3 = map(c1, s1)
    let q1 = self.to_canvas(p1.0, p1.1)
    let q2 = self.to_canvas(p2.0, p2.1)
    let q3 = self.to_canvas(p3.0, p3.1)
    self.path.push(CubicTo(q1.0, q1.1, q2.0, q2.1, q3.0, q3.1))
    self.current = Some(q3)
    t0 = t1
  }
}

///|
/// `arcTo(x1, y1, x2, y2, radius)`: a line toward (x1, y1) rounded into
/// the line toward (x2, y2).
pub fn Context2D::arc_to(
  self : Context2D,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  radius : Double,
) -> Unit {
  if radius < 0.0 {
    return
  }
  let p0 = match (self.current, self.state.ctm.invert()) {
    (Some(c), Some(inv)) => inv.apply(c.0, c.1)
    (None, _) => {
      self.move_to(x1, y1)
      return
    }
    _ => return
  }
  let v1x = p0.0 - x1
  let v1y = p0.1 - y1
  let v2x = x2 - x1
  let v2y = y2 - y1
  let l1 = (v1x * v1x + v1y * v1y).sqrt()
  let l2 = (v2x * v2x + v2y * v2y).sqrt()
  let cross = v1x * v2y - v1y * v2x
  if radius == 0.0 || l1 == 0.0 || l2 == 0.0 || cross.abs() < 1.0e-9 {
    self.line_to(x1, y1)
    return
  }
  let u1x = v1x / l1
  let u1y = v1y / l1
  let u2x = v2x / l2
  let u2y = v2y / l2
  let cos_a = (u1x * u2x + u1y * u2y).max(-1.0).min(1.0)
  let angle = @math.acos(cos_a)
  let dist = radius / @math.tan(angle / 2.0)
  let t1 = (x1 + u1x * dist, y1 + u1y * dist)
  let t2 = (x1 + u2x * dist, y1 + u2y * dist)
  let bx = u1x + u2x
  let by = u1y + u2y
  let bl = (bx * bx + by * by).sqrt()
  let h = radius / @math.sin(angle / 2.0)
  let cx = x1 + bx / bl * h
  let cy = y1 + by / bl * h
  let a0 = @math.atan2(t1.1 - cy, t1.0 - cx)
  let a1 = @math.atan2(t2.1 - cy, t2.0 - cx)
  let pi = 3.141592653589793
  let mut sweep = a1 - a0
  while sweep > pi {
    sweep -= 2.0 * pi
  }
  while sweep < -pi {
    sweep += 2.0 * pi
  }
  self.line_to(t1.0, t1.1)
  self.ellipse_segments(cx, cy, radius, radius, 0.0, a0, sweep)
}

///|
/// The path in the current user space (HDB1 draws under the transform).
fn Context2D::user_path(self : Context2D) -> Array[@UiCanvas.PathVerb]? {
  if self.state.ctm.is_identity() {
    return Some(self.path.copy())
  }
  guard self.state.ctm.invert() is Some(inv) else { return None }
  let pt = fn(x : Double, y : Double) { inv.apply(x, y) }
  Some(
    self.path.map(fn(v) {
      match v {
        MoveTo(x, y) => {
          let p = pt(x, y)
          MoveTo(p.0, p.1)
        }
        LineTo(x, y) => {
          let p = pt(x, y)
          LineTo(p.0, p.1)
        }
        QuadTo(cx, cy, x, y) => {
          let c = pt(cx, cy)
          let p = pt(x, y)
          QuadTo(c.0, c.1, p.0, p.1)
        }
        CubicTo(ax, ay, bx, by, x, y) => {
          let a = pt(ax, ay)
          let b = pt(bx, by)
          let p = pt(x, y)
          CubicTo(a.0, a.1, b.0, b.1, p.0, p.1)
        }
        Close => Close
      }
    }),
  )
}

///|
fn Context2D::paint(self : Context2D, p : Paint) -> @UiCanvas.CanvasPaint {
  let alpha = self.state.alpha
  match p {
    Rgba(r, g, b, a) => Solid(r, g, b, a * alpha)
    Gradient(gr) =>
      LinearGradient(
        gr.x0,
        gr.y0,
        gr.x1,
        gr.y1,
        gr.stops.map(fn(s) { { ..s, a: s.a * alpha, } }),
      )
  }
}

///|
/// `fill(fillRule)`: non-zero winding by default.
pub fn Context2D::fill(
  self : Context2D,
  rule~ : @UiCanvas.FillRule = NonZero,
) -> Unit {
  guard self.user_path() is Some(verbs) && !verbs.is_empty() else { return }
  self.builder.fill_path(verbs, self.paint(self.state.fill), rule~)
}

///|
fn Context2D::stroke_style_now(self : Context2D) -> @UiCanvas.StrokeStyle {
  @UiCanvas.StrokeStyle::new(
    self.state.line_width,
    cap=self.state.line_cap,
    join=self.state.line_join,
    miter_limit=self.state.miter_limit,
    dash=self.state.dash.copy(),
    dash_offset=self.state.dash_offset,
  )
}

///|
pub fn Context2D::stroke(self : Context2D) -> Unit {
  guard self.user_path() is Some(verbs) && !verbs.is_empty() else { return }
  self.builder.stroke_path(
    verbs,
    self.stroke_style_now(),
    self.paint(self.state.stroke),
  )
}

///|
/// `clip()`: HDB1 clips are rectangles, so this clips to the bounds of the
/// path in the current user space (exact for `rect()` paths).
pub fn Context2D::clip(self : Context2D) -> Unit {
  guard self.user_path() is Some(verbs) else { return }
  let mut x0 = @double.infinity
  let mut y0 = @double.infinity
  let mut x1 = @double.neg_infinity
  let mut y1 = @double.neg_infinity
  let add = fn(x : Double, y : Double) {
    x0 = x0.min(x)
    y0 = y0.min(y)
    x1 = x1.max(x)
    y1 = y1.max(y)
  }
  for v in verbs {
    match v {
      MoveTo(x, y) | LineTo(x, y) => add(x, y)
      QuadTo(cx, cy, x, y) => {
        add(cx, cy)
        add(x, y)
      }
      CubicTo(ax, ay, bx, by, x, y) => {
        add(ax, ay)
        add(bx, by)
        add(x, y)
      }
      Close => ()
    }
  }
  if x1 >= x0 && y1 >= y0 {
    self.builder.clip_rect(x0, y0, x1 - x0, y1 - y0)
  } else {
    self.builder.clip_rect(0.0, 0.0, 0.0, 0.0)
  }
}

///|
/// A rectangle clip without building a path (fast path).
pub fn Context2D::clip_rect(
  self : Context2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.builder.clip_rect(x, y, w, h)
}

// ---- rectangles ----------------------------------------------------------------

///|
pub fn Context2D::fill_rect(
  self : Context2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  match self.paint(self.state.fill) {
    Solid(r, g, b, a) => self.builder.fill_rect(x, y, w, h, r, g, b, a~)
    paint =>
      self.builder.fill_path(
        [
          MoveTo(x, y),
          LineTo(x + w, y),
          LineTo(x + w, y + h),
          LineTo(x, y + h),
          Close,
        ],
        paint,
      )
  }
}

///|
pub fn Context2D::stroke_rect(
  self : Context2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  match self.paint(self.state.stroke) {
    Solid(r, g, b, a) if self.state.dash.is_empty() &&
      self.state.line_join == Miter =>
      self.builder.stroke_rect(x, y, w, h, self.state.line_width, r, g, b, a~)
    paint =>
      self.builder.stroke_path(
        [
          MoveTo(x, y),
          LineTo(x + w, y),
          LineTo(x + w, y + h),
          LineTo(x, y + h),
          Close,
        ],
        self.stroke_style_now(),
        paint,
      )
  }
}

///|
pub fn Context2D::clear_rect(
  self : Context2D,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.builder.clear_rect(x, y, w, h)
}

// ---- text ----------------------------------------------------------------------

///|
pub fn Context2D::measure_text(self : Context2D, text : String) -> TextMetrics {
  let f = self.state.font
  let width = @UiCanvas.measure_text_advance(text, f.size, weight=f.weight)
  let left = match self.state.text_align {
    Start | Left => 0.0
    Center => width / 2.0
    End | Right => width
  }
  {
    width,
    actual_bounding_box_left: left,
    actual_bounding_box_right: width - left,
    font_bounding_box_ascent: f.size * 0.8,
    font_bounding_box_descent: f.size * 0.2,
  }
}

///|
/// Offset from the `textBaseline` anchor down to the alphabetic baseline.
fn Context2D::baseline_shift(self : Context2D) -> Double {
  let size = self.state.font.size
  match self.state.text_baseline {
    Alphabetic => 0.0
    Top | Hanging => size * 0.8
    Middle => size * 0.3
    Ideographic | Bottom => -size * 0.2
  }
}

///|
fn Context2D::draw_text_with(
  self : Context2D,
  paint : Paint,
  text : String,
  x : Double,
  y : Double,
  max_width : Double?,
) -> Unit {
  let f = self.state.font
  let (r, g, b, a) = match self.paint(paint) {
    Solid(r, g, b, a) => (r, g, b, a)
    LinearGradient(_, _, _, _, stops) =>
      match stops {
        [] => (0.0, 0.0, 0.0, 0.0)
        [s, ..] => (s.r, s.g, s.b, s.a)
      }
  }
  let align : @UiCanvas.TextAlign = match self.state.text_align {
    Start | Left => Left
    Center => Center
    End | Right => Right
  }
  let by = y + self.baseline_shift()
  let squeeze = match max_width {
    Some(mw) if mw >= 0.0 => {
      let w = @UiCanvas.measure_text_advance(text, f.size, weight=f.weight)
      if w > mw && w > 0.0 {
        Some(mw / w)
      } else {
        None
      }
    }
    _ => None
  }
  match squeeze {
    Some(k) => {
      self.builder.save()
      self.builder.translate(x, by)
      self.builder.scale(k, 1.0)
      self.builder.draw_text(
        text,
        0.0,
        0.0,
        f.size,
        r,
        g,
        b,
        a~,
        font_weight=f.weight,
        align~,
      )
      self.builder.restore()
    }
    None =>
      self.builder.draw_text(
        text,
        x,
        by,
        f.size,
        r,
        g,
        b,
        a~,
        font_weight=f.weight,
        align~,
      )
  }
}

///|
/// `fillText(text, x, y, maxWidth?)`: a run wider than `max_width` is
/// squeezed horizontally to fit.
pub fn Context2D::fill_text(
  self : Context2D,
  text : String,
  x : Double,
  y : Double,
  max_width? : Double,
) -> Unit {
  self.draw_text_with(self.state.fill, text, x, y, max_width)
}

///|
/// `strokeText`: HDB1 has no outlined text; the run is filled with the
/// stroke style.
pub fn Context2D::stroke_text(
  self : Context2D,
  text : String,
  x : Double,
  y : Double,
  max_width? : Double,
) -> Unit {
  self.draw_text_with(self.state.stroke, text, x, y, max_width)
}

// ---- images ----------------------------------------------------------------------

///|
/// `drawImage(image, dx, dy, dw?, dh?)` for straight RGBA8 pixels
/// (`ImageData.data`). `false` when the pixel buffer does not match.
pub fn Context2D::draw_image_rgba(
  self : Context2D,
  rgba : Bytes,
  width : Int32,
  height : Int32,
  dx : Double,
  dy : Double,
  dw? : Double,
  dh? : Double,
  premultiplied~ : Bool = false,
) -> Bool {
  self.builder.draw_bitmap_rgba(
    dx,
    dy,
    dw.unwrap_or(width.to_double()),
    dh.unwrap_or(height.to_double()),
    width,
    height,
    rgba,
    alpha=self.state.alpha,
    premultiplied~,
  )
}

///|
/// `putImageData(data, dx, dy)`: device pixels at (dx, dy), ignoring the
/// transform and global alpha as on the web.
pub fn Context2D::put_image_data(
  self : Context2D,
  rgba : Bytes,
  width : Int32,
  height : Int32,
  dx : Double,
  dy : Double,
  premultiplied~ : Bool = false,
) -> Bool {
  guard self.state.ctm.invert() is Some(inv) else { return false }
  self.builder.save()
  emit_transform(self.builder, inv)
  let ok = self.builder.draw_bitmap_rgba(
    dx,
    dy,
    width.to_double(),
    height.to_double(),
    width,
    height,
    rgba,
    premultiplied~,
  )
  self.builder.restore()
  ok
}
