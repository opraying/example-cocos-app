///|
/// Parses a transform list: `matrix`, `translate`, `scale`, `rotate`
/// (with optional centre), `skewX` and `skewY`, composed left to right.
fn parse_transform(s : String, warn : (String) -> Unit) -> @MotionCore.Matrix {
  let len = s.length()
  let mut m = @MotionCore.identity
  let mut i = 0
  while i < len {
    while i < len {
      let cu = s.unsafe_get(i).to_int()
      if is_space_u16(cu) || cu == 44 {
        i += 1
      } else {
        break
      }
    }
    if i >= len {
      break
    }
    let start = i
    while i < len {
      let cu = s.unsafe_get(i).to_int()
      if cu == 40 || is_space_u16(cu) {
        break
      }
      i += 1
    }
    let name = s[start:i]
    while i < len && is_space_u16(s.unsafe_get(i).to_int()) {
      i += 1
    }
    if i >= len || s.unsafe_get(i).to_int() != 40 {
      warn("bad transform '\{s}'")
      return m
    }
    let args_start = i + 1
    while i < len && s.unsafe_get(i).to_int() != 41 {
      i += 1
    }
    if i >= len {
      warn("bad transform '\{s}'")
      return m
    }
    let a = numbers_sv(s[args_start:i])
    i += 1
    let next : @MotionCore.Matrix? = match a.length() {
      6 if sv_eq_lit(name, "matrix") =>
        Some({ a: a[0], b: a[1], c: a[2], d: a[3], e: a[4], f: a[5], })
      1 if sv_eq_lit(name, "translate") =>
        Some(@MotionCore.Matrix::translate(a[0], 0.0))
      2 if sv_eq_lit(name, "translate") =>
        Some(@MotionCore.Matrix::translate(a[0], a[1]))
      1 if sv_eq_lit(name, "scale") =>
        Some(@MotionCore.Matrix::rotate_scale(0.0, a[0], a[0]))
      2 if sv_eq_lit(name, "scale") =>
        Some(@MotionCore.Matrix::rotate_scale(0.0, a[0], a[1]))
      1 if sv_eq_lit(name, "rotate") =>
        Some(@MotionCore.Matrix::rotate_scale(a[0], 1.0, 1.0))
      3 if sv_eq_lit(name, "rotate") =>
        Some(
          @MotionCore.Matrix::translate(a[1], a[2])
          .multiply(@MotionCore.Matrix::rotate_scale(a[0], 1.0, 1.0))
          .multiply(@MotionCore.Matrix::translate(-a[1], -a[2])),
        )
      1 if sv_eq_lit(name, "skewX") =>
        Some({ ..@MotionCore.identity, c: @math.tan(a[0] * @math.PI / 180.0), })
      1 if sv_eq_lit(name, "skewY") =>
        Some({ ..@MotionCore.identity, b: @math.tan(a[0] * @math.PI / 180.0), })
      _ => None
    }
    match next {
      Some(n) => m = m.multiply(n)
      None => {
        warn("bad transform '\{name}(...)'")
        return m
      }
    }
  }
  m
}

///|
/// Splits `m` into rotation (degrees) and scale such that
/// `m = R(rotation) S(sx, sy)`, or `None` when it has skew or collapses.
fn decompose(m : @MotionCore.Matrix) -> (Double, Double, Double)? {
  let sx = (m.a * m.a + m.b * m.b).sqrt()
  if sx < 1.0e-12 {
    return None
  }
  let det = m.a * m.d - m.b * m.c
  let sy = det / sx
  if sy.abs() < 1.0e-12 {
    return None
  }
  let (cos, sin) = (m.a / sx, m.b / sx)
  if (m.c + sin * sy).abs() > 1.0e-9 * (1.0 + sy.abs()) ||
    (m.d - cos * sy).abs() > 1.0e-9 * (1.0 + sy.abs()) {
    return None
  }
  Some((@math.atan2(sin, cos) * 180.0 / @math.PI, sx, sy))
}

///|
fn named_color(name : String) -> @MotionCore.Color? {
  let hex = (rgb : Int32) => Some(@MotionCore.Color::hex(rgb))
  match name {
    "black" => hex(0x000000)
    "white" => hex(0xFFFFFF)
    "red" => hex(0xFF0000)
    "green" => hex(0x008000)
    "blue" => hex(0x0000FF)
    "yellow" => hex(0xFFFF00)
    "orange" => hex(0xFFA500)
    "purple" => hex(0x800080)
    "gray" | "grey" => hex(0x808080)
    "silver" => hex(0xC0C0C0)
    "cyan" | "aqua" => hex(0x00FFFF)
    "magenta" | "fuchsia" => hex(0xFF00FF)
    "pink" => hex(0xFFC0CB)
    "brown" => hex(0xA52A2A)
    "lime" => hex(0x00FF00)
    "navy" => hex(0x000080)
    "teal" => hex(0x008080)
    "maroon" => hex(0x800000)
    "olive" => hex(0x808000)
    "gold" => hex(0xFFD700)
    "coral" => hex(0xFF7F50)
    "salmon" => hex(0xFA8072)
    "tomato" => hex(0xFF6347)
    "indigo" => hex(0x4B0082)
    "violet" => hex(0xEE82EE)
    "skyblue" => hex(0x87CEEB)
    "transparent" => Some(@MotionCore.clear)
    _ => None
  }
}

///|
fn hex_digit(c : Char) -> Int32? {
  if c >= '0' && c <= '9' {
    Some(c.to_int() - '0'.to_int())
  } else if c >= 'a' && c <= 'f' {
    Some(c.to_int() - 'a'.to_int() + 10)
  } else if c >= 'A' && c <= 'F' {
    Some(c.to_int() - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
/// A CSS colour: `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb()`,
/// `rgba()` (numbers or percentages) or a common colour name.
fn parse_color(s : String) -> @MotionCore.Color? {
  let s = s.trim().to_owned()
  if s.has_prefix("#") {
    let ds = []
    for c in s[1:].to_owned() {
      match hex_digit(c) {
        Some(d) => ds.push(d)
        None => return None
      }
    }
    let byte = (hi : Int32, lo : Int32) => (hi * 16 + lo).to_double() / 255.0
    return match ds.length() {
      3 =>
        Some({
          r: byte(ds[0], ds[0]),
          g: byte(ds[1], ds[1]),
          b: byte(ds[2], ds[2]),
          a: 1.0,
        })
      4 =>
        Some({
          r: byte(ds[0], ds[0]),
          g: byte(ds[1], ds[1]),
          b: byte(ds[2], ds[2]),
          a: byte(ds[3], ds[3]),
        })
      6 =>
        Some({
          r: byte(ds[0], ds[1]),
          g: byte(ds[2], ds[3]),
          b: byte(ds[4], ds[5]),
          a: 1.0,
        })
      8 =>
        Some({
          r: byte(ds[0], ds[1]),
          g: byte(ds[2], ds[3]),
          b: byte(ds[4], ds[5]),
          a: byte(ds[6], ds[7]),
        })
      _ => None
    }
  }
  if s.has_prefix("rgb") {
    guard s.find("(") is Some(open) && s.rev_find(")") is Some(close) else {
      return None
    }
    let body = s[open + 1:close].to_owned()
    let parts = body.split(",").map(p => p.trim().to_owned()).collect()
    let parts = if parts.length() == 1 {
      body
      .split(" ")
      .filter(p => !p.is_empty())
      .map(p => p.to_owned())
      .collect()
    } else {
      parts
    }
    if parts.length() < 3 || parts.length() > 4 {
      return None
    }
    let chan = (p : String) => {
      if p.has_suffix("%") {
        parse_length(p, whole=1.0).map(x => clamp01(x))
      } else {
        parse_length(p).map(x => clamp01(x / 255.0))
      }
    }
    let alpha = if parts.length() == 4 {
      parse_length(parts[3], whole=1.0).map(clamp01)
    } else {
      Some(1.0)
    }
    return match (chan(parts[0]), chan(parts[1]), chan(parts[2]), alpha) {
      (Some(r), Some(g), Some(b), Some(a)) => Some({ r, g, b, a, })
      _ => None
    }
  }
  named_color(s.to_lower())
}

///|
fn clamp01(x : Double) -> Double {
  if x < 0.0 {
    0.0
  } else if x > 1.0 {
    1.0
  } else {
    x
  }
}

///|
priv enum PaintSpec {
  NoPaint
  Flat(@MotionCore.Color)
  Url(String)
}

///|
/// The presentation properties that inherit down the tree.
priv struct Style {
  fill : PaintSpec
  stroke : PaintSpec
  stroke_width : Double
  fill_opacity : Double
  stroke_opacity : Double
  cap : @MotionCore.Cap
  join : @MotionCore.Join
  dashes : Array[Double]
  dash_offset : Double
  color : @MotionCore.Color
  visible : Bool
}

///|
fn Style::initial() -> Style {
  {
    fill: Flat(@MotionCore.black),
    stroke: NoPaint,
    stroke_width: 1.0,
    fill_opacity: 1.0,
    stroke_opacity: 1.0,
    cap: Butt,
    join: Miter,
    dashes: [],
    dash_offset: 0.0,
    color: @MotionCore.black,
    visible: true,
  }
}

///|
fn parse_paint(s : String, current : @MotionCore.Color) -> PaintSpec? {
  let s = s.trim().to_owned()
  if s == "none" {
    return Some(NoPaint)
  }
  if s == "currentColor" {
    return Some(Flat(current))
  }
  if s.has_prefix("url(") {
    guard s.find("#") is Some(hash) else { return None }
    let end = match s.find(")") {
      Some(e) => e
      None => s.length()
    }
    return Some(
      Url(
        s[hash + 1:end]
        .to_owned()
        .trim()
        .to_owned()
        .replace(old="'", new="")
        .replace(old="\"", new=""),
      ),
    )
  }
  parse_color(s).map(c => PaintSpec::Flat(c))
}

///|
/// A `style="a: b; c: d"` attribute as (property, value) pairs.
fn parse_declarations(s : String) -> Array[(String, String)] {
  let out = []
  for decl in s.split(";") {
    guard decl.find(":") is Some(i) else { continue }
    let key = decl[:i].to_owned().trim().to_owned()
    let value = decl[i + 1:].to_owned().trim().to_owned()
    if !key.is_empty() {
      out.push((key, value))
    }
  }
  out
}

///|
/// Properties an element may carry as attributes or in its `style`.
let style_props : Array[String] = [
  "fill", "stroke", "stroke-width", "fill-opacity", "stroke-opacity", "stroke-linecap",
  "stroke-linejoin", "stroke-dasharray", "stroke-dashoffset", "fill-rule", "color",
  "visibility", "opacity", "display", "stop-color", "stop-opacity", "clip-path",
  "mask", "filter",
]

///|
/// All properties of an element: attributes first, then `style` over them.
fn properties(attrs : Map[String, String]) -> Map[String, String] {
  let out : Map[String, String] = Map([])
  for key in style_props {
    if attrs.get(key) is Some(v) {
      out[key] = v.trim().to_owned()
    }
  }
  if attrs.get("style") is Some(css) {
    for entry in parse_declarations(css) {
      if style_props.contains(entry.0) {
        out[entry.0] = entry.1
      }
    }
  }
  out
}

///|
/// `parent` with the inheritable properties in `props` applied.
fn Style::apply(
  self : Style,
  props : Map[String, String],
  warn : (String) -> Unit,
) -> Style {
  let mut s = self
  if props.get("color") is Some(v) {
    match parse_color(v) {
      Some(c) => s = { ..s, color: c, }
      None => warn("unknown color '\{v}'")
    }
  }
  if props.get("fill") is Some(v) {
    match parse_paint(v, s.color) {
      Some(p) => s = { ..s, fill: p, }
      None => warn("unknown fill '\{v}'")
    }
  }
  if props.get("stroke") is Some(v) {
    match parse_paint(v, s.color) {
      Some(p) => s = { ..s, stroke: p, }
      None => warn("unknown stroke '\{v}'")
    }
  }
  if props.get("stroke-width") is Some(v) {
    match parse_length(v) {
      Some(x) => s = { ..s, stroke_width: x, }
      None => warn("unknown stroke-width '\{v}'")
    }
  }
  if props.get("fill-opacity") is Some(v) {
    match parse_length(v, whole=1.0) {
      Some(x) => s = { ..s, fill_opacity: clamp01(x), }
      None => warn("unknown fill-opacity '\{v}'")
    }
  }
  if props.get("stroke-opacity") is Some(v) {
    match parse_length(v, whole=1.0) {
      Some(x) => s = { ..s, stroke_opacity: clamp01(x), }
      None => warn("unknown stroke-opacity '\{v}'")
    }
  }
  if props.get("stroke-linecap") is Some(v) {
    match v {
      "butt" => s = { ..s, cap: Butt, }
      "round" => s = { ..s, cap: Round, }
      "square" => s = { ..s, cap: Square, }
      _ => warn("unknown stroke-linecap '\{v}'")
    }
  }
  if props.get("stroke-linejoin") is Some(v) {
    match v {
      "miter" | "miter-clip" | "arcs" => s = { ..s, join: Miter, }
      "round" => s = { ..s, join: Round, }
      "bevel" => s = { ..s, join: Bevel, }
      _ => warn("unknown stroke-linejoin '\{v}'")
    }
  }
  if props.get("stroke-dasharray") is Some(v) {
    if v == "none" {
      s = { ..s, dashes: [], }
    } else {
      let d = numbers(v).filter(x => x >= 0.0)
      let d = if d.length() % 2 == 1 { [..d, ..d] } else { d }
      s = { ..s, dashes: if d.iter().all(x => x == 0.0) { [] } else { d }, }
    }
  }
  if props.get("stroke-dashoffset") is Some(v) {
    s = { ..s, dash_offset: parse_length(v).unwrap_or(0.0), }
  }
  if props.get("visibility") is Some(v) {
    s = { ..s, visible: v != "hidden" && v != "collapse", }
  }
  if props.get("fill-rule") is Some("evenodd") {
    warn("fill-rule evenodd is drawn as nonzero")
  }
  s
}
