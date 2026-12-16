///|
/// One colour stop of a [BackgroundLayer]. `pos` is a fraction of the gradient
/// line (`px == false`) or an absolute length in CSS px (`px == true`).
#derive(Eq, @debug.Debug)
pub(all) struct BackgroundStop {
  color : @TailwindTokens.RgbaColor
  pos : Double
  px : Bool
}

///|
/// Size of a radial gradient's ending shape.
#derive(Eq, @debug.Debug)
pub(all) enum BackgroundRadialSize {
  /// CSS default: the shape reaches the farthest corner of the box.
  FarthestCorner
  /// Radii as fractions of the box width / height (`42% 36%`).
  Fraction(Double, Double)
  /// Radii in CSS px.
  Fixed(Double, Double)
}

///|
/// Geometry of one CSS gradient image.
#derive(Eq, @debug.Debug)
pub(all) enum BackgroundLayerKind {
  /// `linear-gradient(<angle>, ...)`; CSS angle in degrees (`180` = to bottom).
  Linear(Double)
  /// `radial-gradient(<shape> <size> at <cx> <cy>, ...)`: `(circle, cx, cy, size)`
  /// with the centre as fractions of the box.
  Radial(Bool, Double, Double, BackgroundRadialSize)
}

///|
/// One layer of a CSS `background-image` list.
#derive(Eq, @debug.Debug)
pub(all) struct BackgroundLayer {
  kind : BackgroundLayerKind
  stops : Array[BackgroundStop]
  repeating : Bool
}

///|
/// A resolved multi-layer CSS `background-image` (first layer on top), with
/// its `background-size` tile (CSS px; `None` = one image covering the box) and
/// `mix-blend-mode` keyword (`"normal"` when unset).
///
/// `fixed` is `background-attachment: fixed`: the image box is the node's
/// width by the height of the nearest scroll viewport and stays put while the
/// node scrolls (clipped to the node), like a `sticky top-0 h-screen` layer.
#derive(Eq, @debug.Debug)
pub(all) struct BackgroundPaint {
  layers : Array[BackgroundLayer]
  size : (Double, Double)?
  blend : String
  fixed : Bool
}

///|
/// Resolve `var(--name[, fallback])` against the design's free-form variables;
/// any other value is returned trimmed.
pub fn resolve_css_var_value(
  raw : String,
  design : @TailwindTokens.DesignSystemSpec,
) -> String {
  let t = raw.trim().to_owned()
  match t.strip_prefix("var(") {
    Some(rest) =>
      match rest.strip_suffix(")") {
        Some(inner) => {
          let parts = split_top_level(inner.to_owned(), ',')
          if parts.is_empty() {
            return ""
          }
          match design.resolve_var(parts[0].trim()) {
            Some(v) => v.trim().to_owned()
            None =>
              if parts.length() > 1 {
                parts[1].trim().to_owned()
              } else {
                ""
              }
          }
        }
        None => t
      }
    None => t
  }
}

///|
fn bg_parse_double(s : String) -> Double? {
  if s.is_empty() {
    return None
  }
  Some(@string.parse_double(s)) catch {
    _ => None
  }
}

///|
/// `46%` -> `(0.46, false)`, `1.6px` / `0` -> `(1.6, true)`.
fn bg_parse_length(tok : String) -> (Double, Bool)? {
  match tok.strip_suffix("%") {
    Some(n) => bg_parse_double(n.to_owned()).map(fn(v) { (v / 100.0, false) })
    None =>
      match tok.strip_suffix("px") {
        Some(n) => bg_parse_double(n.to_owned()).map(fn(v) { (v, true) })
        None =>
          match bg_parse_double(tok) {
            Some(v) if v == 0.0 => Some((0.0, true))
            _ => None
          }
      }
  }
}

///|
fn bg_rgba(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> @TailwindTokens.RgbaColor {
  let q = fn(v : Double) -> Int32 {
    let i = (v + 0.5).to_int()
    if i < 0 {
      0
    } else if i > 255 {
      255
    } else {
      i
    }
  }
  @TailwindTokens.RgbaColor::rgba(q(r), q(g), q(b), a=q(a))
}

///|
fn bg_join(toks : Array[String], n : Int32) -> String {
  let buf = StringBuilder()
  for i in 0..<n {
    if i > 0 {
      buf.write_char(' ')
    }
    buf.write_string(toks[i])
  }
  buf.to_string()
}

///|
/// Split `<color> [<p>%]` (one side of a `color-mix()`).
fn bg_mix_side(
  raw : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark : Bool,
  current : @TailwindTokens.RgbaColor,
) -> (@TailwindTokens.RgbaColor, Double?)? {
  let toks = split_top_level(raw.trim().to_owned(), ' ')
  if toks.is_empty() {
    return None
  }
  let mut pct : Double? = None
  let mut n = toks.length()
  match toks[n - 1].strip_suffix("%") {
    Some(p) =>
      match bg_parse_double(p.to_owned()) {
        Some(v) => {
          pct = Some(v / 100.0)
          n -= 1
        }
        None => ()
      }
    None => ()
  }
  match resolve_css_paint_color(bg_join(toks, n), design, dark~, current~) {
    Some(c) => Some((c, pct))
    None => None
  }
}

///|
/// Resolve a CSS colour used inside a paint value: `transparent`,
/// `currentColor`, `var(--color-*)`, literals, and
/// `color-mix(in <space>, A p%, B q%)` (mixed premultiplied in sRGB, which is
/// exact when one side is `transparent`).
pub fn resolve_css_paint_color(
  raw : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
  current~ : @TailwindTokens.RgbaColor = @TailwindTokens.RgbaColor::black(),
) -> @TailwindTokens.RgbaColor? {
  let t = raw.trim().to_owned()
  if t == "transparent" {
    return Some(@TailwindTokens.RgbaColor::transparent())
  }
  if t == "currentColor" || t == "currentcolor" {
    return Some(current)
  }
  if t.strip_prefix("var(") is Some(rest) &&
    rest.strip_suffix(")") is Some(inner) {
    let parts = split_top_level(inner.to_owned(), ',')
    if parts.is_empty() {
      return None
    }
    let name = parts[0].trim().to_owned()
    return match design.resolve_color(name, dark~) {
      Some(u) => Some(@TailwindTokens.RgbaColor::from_u32(u))
      None =>
        match design.resolve_var(name) {
          Some(v) => resolve_css_paint_color(v, design, dark~, current~)
          None =>
            if parts.length() > 1 {
              resolve_css_paint_color(parts[1], design, dark~, current~)
            } else {
              None
            }
        }
    }
  }
  if t.strip_prefix("color-mix(") is Some(rest) &&
    rest.strip_suffix(")") is Some(inner) {
    let parts = split_top_level(inner.to_owned(), ',')
    if parts.length() != 3 {
      return None
    }
    guard bg_mix_side(parts[1], design, dark, current) is Some((ca, pa)) else {
      return None
    }
    guard bg_mix_side(parts[2], design, dark, current) is Some((cb, pb)) else {
      return None
    }
    let (wa, wb) = match (pa, pb) {
      (Some(a), Some(b)) => (a, b)
      (Some(a), None) => (a, 1.0 - a)
      (None, Some(b)) => (1.0 - b, b)
      (None, None) => (0.5, 0.5)
    }
    let sum = wa + wb
    if sum <= 0.0 {
      return None
    }
    // Percentages summing below 100% scale the result's alpha.
    let alpha_mul = if sum < 1.0 { sum } else { 1.0 }
    let aa = ca.a().to_double() / 255.0 * (wa / sum)
    let ab = cb.a().to_double() / 255.0 * (wb / sum)
    let alpha = aa + ab
    if alpha <= 0.0 {
      return Some(@TailwindTokens.RgbaColor::transparent())
    }
    let ch = fn(x : Int32, y : Int32) -> Double {
      (x.to_double() * aa + y.to_double() * ab) / alpha
    }
    return Some(
      bg_rgba(
        ch(ca.r(), cb.r()),
        ch(ca.g(), cb.g()),
        ch(ca.b(), cb.b()),
        alpha * alpha_mul * 255.0,
      ),
    )
  }
  match @TailwindTokens.parse_css_color(t) {
    Some(u) => Some(@TailwindTokens.RgbaColor::from_u32(u))
    None => None
  }
}

///|
fn bg_parse_angle(raw : String) -> Double? {
  let t = raw.trim().to_owned()
  match t.strip_suffix("deg") {
    Some(n) => bg_parse_double(n.to_owned())
    None =>
      match t {
        "to top" => Some(0.0)
        "to right" => Some(90.0)
        "to bottom" => Some(180.0)
        "to left" => Some(270.0)
        "to top right" | "to right top" => Some(45.0)
        "to bottom right" | "to right bottom" => Some(135.0)
        "to bottom left" | "to left bottom" => Some(225.0)
        "to top left" | "to left top" => Some(315.0)
        _ => None
      }
  }
}

///|
/// `(fraction, axis)`: axis 0 = either, 1 = x, 2 = y.
fn bg_position_keyword(tok : String) -> (Double, Int32)? {
  match tok {
    "center" => Some((0.5, 0))
    "left" => Some((0.0, 1))
    "right" => Some((1.0, 1))
    "top" => Some((0.0, 2))
    "bottom" => Some((1.0, 2))
    _ =>
      match bg_parse_length(tok) {
        Some((v, false)) => Some((v, 0))
        _ => None
      }
  }
}

///|
/// Parse a radial prelude (`circle at center`, `42% 36% at 14% 16%`, `at top`).
fn bg_parse_radial_prelude(raw : String) -> BackgroundLayerKind? {
  let toks = split_top_level(raw.trim().to_owned(), ' ')
  if toks.is_empty() {
    return None
  }
  let mut circle = false
  let mut size = BackgroundRadialSize::FarthestCorner
  let mut cx = 0.5
  let mut cy = 0.5
  let lens : Array[(Double, Bool)] = []
  let mut i = 0
  let mut seen = false
  while i < toks.length() && toks[i] != "at" {
    let tok = toks[i]
    if tok == "circle" {
      circle = true
      seen = true
    } else if tok == "ellipse" ||
      tok == "farthest-corner" ||
      tok == "farthest-side" ||
      tok == "closest-corner" ||
      tok == "closest-side" {
      seen = true
    } else {
      match bg_parse_length(tok) {
        Some(l) => lens.push(l)
        None => return None
      }
    }
    i += 1
  }
  if lens.length() == 2 {
    match (lens[0], lens[1]) {
      ((a, false), (b, false)) => size = Fraction(a, b)
      ((a, true), (b, true)) => size = Fixed(a, b)
      _ => return None
    }
  } else if lens.length() == 1 {
    match lens[0] {
      (r, true) => {
        circle = true
        size = Fixed(r, r)
      }
      _ => return None
    }
  } else if lens.length() > 2 {
    return None
  }
  if i < toks.length() {
    let pos : Array[(Double, Int32)] = []
    for j in (i + 1)..<toks.length() {
      match bg_position_keyword(toks[j]) {
        Some(p) => pos.push(p)
        None => return None
      }
    }
    if pos.length() == 1 {
      if pos[0].1 == 2 {
        cy = pos[0].0
      } else {
        cx = pos[0].0
      }
    } else if pos.length() == 2 {
      if pos[0].1 == 2 || pos[1].1 == 1 {
        cy = pos[0].0
        cx = pos[1].0
      } else {
        cx = pos[0].0
        cy = pos[1].0
      }
    } else {
      return None
    }
  } else if !seen && lens.is_empty() {
    return None
  }
  Some(Radial(circle, cx, cy, size))
}

///|
fn bg_clear(x : @TailwindTokens.RgbaColor) -> @TailwindTokens.RgbaColor {
  @TailwindTokens.RgbaColor::rgba(x.r(), x.g(), x.b(), a=0)
}

///|
fn bg_parse_layer(
  raw : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark : Bool,
  current : @TailwindTokens.RgbaColor,
) -> BackgroundLayer? {
  let t = raw.trim().to_owned()
  let (repeating, body) = match t.strip_prefix("repeating-") {
    Some(rest) => (true, rest.to_owned())
    None => (false, t)
  }
  let (radial, inner) = if body.strip_prefix("linear-gradient(") is Some(rest) &&
    rest.strip_suffix(")") is Some(inner) {
    (false, inner.to_owned())
  } else if body.strip_prefix("radial-gradient(") is Some(rest) &&
    rest.strip_suffix(")") is Some(inner) {
    (true, inner.to_owned())
  } else {
    return None
  }
  let args = split_top_level(inner, ',')
  if args.is_empty() {
    return None
  }
  let mut start = 0
  let kind : BackgroundLayerKind = if radial {
    match bg_parse_radial_prelude(args[0]) {
      Some(k) => {
        start = 1
        k
      }
      None => Radial(false, 0.5, 0.5, FarthestCorner)
    }
  } else {
    match bg_parse_angle(args[0]) {
      Some(deg) => {
        start = 1
        Linear(deg)
      }
      None => Linear(180.0)
    }
  }
  // (color, position?) with CSS double-position stops expanded.
  let colors : Array[@TailwindTokens.RgbaColor] = []
  let placed : Array[(Double, Bool)?] = []
  for i in start..<args.length() {
    let toks = split_top_level(args[i].trim().to_owned(), ' ')
    let positions : Array[(Double, Bool)] = []
    let mut n = toks.length()
    while n > 1 && positions.length() < 2 {
      match bg_parse_length(toks[n - 1]) {
        Some(l) => {
          positions.insert(0, l)
          n -= 1
        }
        None => break
      }
    }
    guard resolve_css_paint_color(bg_join(toks, n), design, dark~, current~)
      is Some(color) else {
      return None
    }
    if positions.is_empty() {
      colors.push(color)
      placed.push(None)
    } else {
      for p in positions {
        colors.push(color)
        placed.push(Some(p))
      }
    }
  }
  let n = colors.length()
  if n < 2 {
    return None
  }
  // CSS stop fix-up: first defaults to 0, last to 100%, gaps spread evenly.
  if placed[0] is None {
    placed[0] = Some((0.0, false))
  }
  if placed[n - 1] is None {
    placed[n - 1] = Some((1.0, false))
  }
  let mut i = 1
  while i < n - 1 {
    if placed[i] is None {
      let mut j = i
      while placed[j] is None {
        j += 1
      }
      guard placed[i - 1] is Some((a, a_px)) else { return None }
      guard placed[j] is Some((b, b_px)) else { return None }
      if a_px != b_px && a != 0.0 {
        return None
      }
      let span = (j - i + 1).to_double()
      for k in i..<j {
        let f = (k - i + 1).to_double() / span
        placed[k] = Some((a + (b - a) * f, b_px))
      }
      i = j
    } else {
      i += 1
    }
  }
  // A `transparent` stop takes its neighbour's RGB so hosts that interpolate
  // straight (non-premultiplied) colours fade instead of greying out.
  let stops : Array[BackgroundStop] = []
  for i in 0..<n {
    let c = colors[i]
    guard placed[i] is Some((pos, px)) else { return None }
    if c.a() > 0 {
      stops.push({ color: c, pos, px, })
      continue
    }
    let prev = if i > 0 && colors[i - 1].a() > 0 {
      Some(colors[i - 1])
    } else {
      None
    }
    let next = if i + 1 < n && colors[i + 1].a() > 0 {
      Some(colors[i + 1])
    } else {
      None
    }
    match (prev, next) {
      (None, None) => stops.push({ color: c, pos, px, })
      (Some(p), None) => stops.push({ color: bg_clear(p), pos, px, })
      (None, Some(q)) => stops.push({ color: bg_clear(q), pos, px, })
      (Some(p), Some(q)) => {
        stops.push({ color: bg_clear(p), pos, px, })
        if bg_clear(p) != bg_clear(q) {
          stops.push({ color: bg_clear(q), pos, px, })
        }
      }
    }
  }
  Some({ kind, stops, repeating, })
}

///|
/// Parse a CSS `background-image` list (`linear-gradient`, `radial-gradient`
/// and their `repeating-` forms, comma separated) plus optional
/// `background-size`, `mix-blend-mode` and `background-attachment` values. Each value may be a
/// `var(--token)` of `design`. Returns `None` for `none`, or when no layer parses.
pub fn parse_background_paint(
  image : String,
  design : @TailwindTokens.DesignSystemSpec,
  size~ : String = "auto",
  blend~ : String = "normal",
  attachment~ : String = "scroll",
  dark~ : Bool = false,
  current_color~ : @TailwindTokens.RgbaColor = @TailwindTokens.RgbaColor::black(),
) -> BackgroundPaint? {
  let img = resolve_css_var_value(image, design)
  if img.is_empty() || img == "none" {
    return None
  }
  let layers : Array[BackgroundLayer] = []
  for part in split_top_level(img, ',') {
    match bg_parse_layer(part, design, dark, current_color) {
      Some(l) => layers.push(l)
      None => ()
    }
  }
  if layers.is_empty() {
    return None
  }
  let size_toks = split_top_level(resolve_css_var_value(size, design), ' ')
  let tile : (Double, Double)? = if size_toks.length() == 2 {
    match (bg_parse_length(size_toks[0]), bg_parse_length(size_toks[1])) {
      (Some((w, true)), Some((h, true))) if w > 0.0 && h > 0.0 => Some((w, h))
      _ => None
    }
  } else {
    None
  }
  let blend_v = resolve_css_var_value(blend, design)
  Some({
    layers,
    size: tile,
    blend: if blend_v.is_empty() {
      "normal"
    } else {
      blend_v
    },
    fixed: resolve_css_var_value(attachment, design) == "fixed",
  })
}

///|
/// Radial geometry in CSS px for a `w` x `h` box: `(cx, cy, rx, ry)`.
/// Linear layers return the box centre and half extents.
pub fn BackgroundLayer::radial_geometry(
  self : BackgroundLayer,
  w : Double,
  h : Double,
) -> (Double, Double, Double, Double) {
  match self.kind {
    Linear(_) => (w * 0.5, h * 0.5, w * 0.5, h * 0.5)
    Radial(circle, fx, fy, size) => {
      let cx = fx * w
      let cy = fy * h
      match size {
        Fraction(a, b) => (cx, cy, a * w, b * h)
        Fixed(a, b) => (cx, cy, a, b)
        FarthestCorner => {
          let dx = cx.max(w - cx)
          let dy = cy.max(h - cy)
          if circle {
            let r = (dx * dx + dy * dy).sqrt()
            (cx, cy, r, r)
          } else {
            (cx, cy, dx * 1.4142135623730951, dy * 1.4142135623730951)
          }
        }
      }
    }
  }
}

///|
/// Length in CSS px of the gradient line for a `w` x `h` box (the horizontal
/// radius for radial layers).
pub fn BackgroundLayer::line_length(
  self : BackgroundLayer,
  w : Double,
  h : Double,
) -> Double {
  match self.kind {
    Linear(deg) => {
      let a = deg * 3.141592653589793 / 180.0
      (w * @math.sin(a)).abs() + (h * @math.cos(a)).abs()
    }
    Radial(_, _, _, _) => self.radial_geometry(w, h).2
  }
}

///|
/// Stops with positions as monotonic fractions of the gradient line for a
/// `w` x `h` box (what `CAGradientLayer.locations` and friends expect).
pub fn BackgroundLayer::unit_stops(
  self : BackgroundLayer,
  w : Double,
  h : Double,
) -> Array[(@TailwindTokens.RgbaColor, Double)] {
  let len = self.line_length(w, h)
  let out : Array[(@TailwindTokens.RgbaColor, Double)] = []
  let mut last = 0.0
  for s in self.stops {
    let f0 = if s.px {
      if len > 0.0 {
        s.pos / len
      } else {
        0.0
      }
    } else {
      s.pos
    }
    let f = if f0 < last { last } else { f0 }
    last = f
    out.push((s.color, f))
  }
  out
}

///|
/// The repeat tile in CSS px: the explicit `background-size`, or the period
/// of axis-aligned `repeating-linear-gradient` layers with px stops. `None`
/// means one image covers the whole box.
pub fn BackgroundPaint::tile_size(self : BackgroundPaint) -> (Double, Double)? {
  if self.size is Some(t) {
    return Some(t)
  }
  let mut tw = 0.0
  let mut th = 0.0
  for l in self.layers {
    guard l.repeating && l.stops.length() >= 2 else { return None }
    for s in l.stops {
      guard s.px else { return None }
    }
    let period = l.stops[l.stops.length() - 1].pos - l.stops[0].pos
    guard period > 0.0 else { return None }
    match l.kind {
      Linear(deg) if deg == 0.0 || deg == 180.0 => {
        guard th == 0.0 || th == period else { return None }
        th = period
      }
      Linear(deg) if deg == 90.0 || deg == 270.0 => {
        guard tw == 0.0 || tw == period else { return None }
        tw = period
      }
      _ => return None
    }
  }
  if tw == 0.0 && th == 0.0 {
    return None
  }
  Some((if tw == 0.0 { th } else { tw }, if th == 0.0 { tw } else { th }))
}

///|
priv struct BgRasterLayer {
  radial : Bool
  // linear: direction (ax, ay) and line length bx; radial: centre and radii
  ax : Double
  ay : Double
  bx : Double
  by : Double
  repeating : Bool
  stop_count : Int32
  first : Double
  last : Double
  pos : FixedArray[Double]
  // premultiplied 0..1
  r : FixedArray[Double]
  g : FixedArray[Double]
  b : FixedArray[Double]
  a : FixedArray[Double]
}

///|
fn BgRasterLayer::new(
  l : BackgroundLayer,
  w : Double,
  h : Double,
) -> BgRasterLayer? {
  let len = l.line_length(w, h)
  if len <= 0.0 {
    return None
  }
  let stops = l.unit_stops(w, h)
  let n = stops.length()
  if n == 0 {
    return None
  }
  let pos = FixedArray::make(n, 0.0)
  let r = FixedArray::make(n, 0.0)
  let g = FixedArray::make(n, 0.0)
  let b = FixedArray::make(n, 0.0)
  let a = FixedArray::make(n, 0.0)
  let inv255 = 1.0 / 255.0
  for i in 0..<n {
    let (c, f) = stops[i]
    let alpha = c.a().to_double() * inv255
    pos[i] = f * len
    r[i] = c.r().to_double() * inv255 * alpha
    g[i] = c.g().to_double() * inv255 * alpha
    b[i] = c.b().to_double() * inv255 * alpha
    a[i] = alpha
  }
  let first = pos[0]
  let last = pos[n - 1]
  match l.kind {
    Linear(deg) => {
      let t = deg * 3.141592653589793 / 180.0
      Some({
        radial: false,
        ax: @math.sin(t),
        ay: -@math.cos(t),
        bx: len,
        by: 0.0,
        repeating: l.repeating,
        stop_count: n,
        first,
        last,
        pos,
        r,
        g,
        b,
        a,
      })
    }
    Radial(_, _, _, _) => {
      let (cx, cy, rx, ry) = l.radial_geometry(w, h)
      if rx <= 0.0 || ry <= 0.0 {
        return None
      }
      Some({
        radial: true,
        ax: cx,
        ay: cy,
        bx: rx,
        by: ry,
        repeating: l.repeating,
        stop_count: n,
        first,
        last,
        pos,
        r,
        g,
        b,
        a,
      })
    }
  }
}

///|
#inline
fn quantize_bg_channel(v : Double) -> Byte {
  let i = (v * 255.0 + 0.5).to_int()
  if i <= 0 {
    b'\x00'
  } else if i >= 255 {
    b'\xFF'
  } else {
    i.to_byte()
  }
}

///|
/// Rasterize the paint for a box of `width_px / scale` x `height_px / scale`
/// CSS px into tight-row premultiplied RGBA8 (top row first). Hosts without a
/// native gradient primitive (or that need a repeat tile) upload the result.
pub fn BackgroundPaint::rasterize(
  self : BackgroundPaint,
  width_px : Int32,
  height_px : Int32,
  scale~ : Double = 1.0,
) -> Bytes {
  let wp = if width_px < 0 { 0 } else { width_px }
  let hp = if height_px < 0 { 0 } else { height_px }
  let out : FixedArray[Byte] = FixedArray::make(wp * hp * 4, b'\x00')
  if wp == 0 || hp == 0 || scale <= 0.0 {
    return Bytes::from_array(out)
  }
  let w = wp.to_double() / scale
  let h = hp.to_double() / scale
  let layer_len = self.layers.length()
  let layers : Array[BgRasterLayer] = Array(capacity=layer_len)
  // bottom layer first
  for i in 0..<layer_len {
    match BgRasterLayer::new(self.layers[layer_len - 1 - i], w, h) {
      Some(l) => layers.push(l)
      None => ()
    }
  }
  let half_w = w * 0.5
  let half_h = h * 0.5
  let mut o = 0
  for py in 0..<hp {
    let y = (py.to_double() + 0.5) / scale
    for px in 0..<wp {
      let x = (px.to_double() + 0.5) / scale
      let mut or = 0.0
      let mut og = 0.0
      let mut ob = 0.0
      let mut oa = 0.0
      for l in layers {
        let mut t = if l.radial {
          let ux = (x - l.ax) / l.bx
          let uy = (y - l.ay) / l.by
          (ux * ux + uy * uy).sqrt() * l.bx
        } else {
          (x - half_w) * l.ax + (y - half_h) * l.ay + l.bx * 0.5
        }
        let n = l.stop_count
        let first = l.first
        let last = l.last
        if l.repeating && last > first {
          let period = last - first
          let u = (t - first) / period
          t = first + (u - u.floor()) * period
        }
        let mut sr = l.r[0]
        let mut sg = l.g[0]
        let mut sb = l.b[0]
        let mut sa = l.a[0]
        if t >= last {
          sr = l.r[n - 1]
          sg = l.g[n - 1]
          sb = l.b[n - 1]
          sa = l.a[n - 1]
        } else if t > first {
          let mut k = 1
          while k < n - 1 && l.pos[k] <= t {
            k += 1
          }
          let p0 = l.pos[k - 1]
          let p1 = l.pos[k]
          let f = if p1 > p0 { (t - p0) / (p1 - p0) } else { 1.0 }
          sr = l.r[k - 1] + (l.r[k] - l.r[k - 1]) * f
          sg = l.g[k - 1] + (l.g[k] - l.g[k - 1]) * f
          sb = l.b[k - 1] + (l.b[k] - l.b[k - 1]) * f
          sa = l.a[k - 1] + (l.a[k] - l.a[k - 1]) * f
        }
        let inv = 1.0 - sa
        or = sr + or * inv
        og = sg + og * inv
        ob = sb + ob * inv
        oa = sa + oa * inv
      }
      out[o] = quantize_bg_channel(or)
      out[o + 1] = quantize_bg_channel(og)
      out[o + 2] = quantize_bg_channel(ob)
      out[o + 3] = quantize_bg_channel(oa)
      o += 4
    }
  }
  Bytes::from_array(out)
}
