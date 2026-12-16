///|
/// A parsed CSS `font` shorthand: what HDB1 text carries (size, weight)
/// plus the family list, kept for `font`'s getter.
#derive(Eq, Debug)
pub(all) struct CanvasFont {
  size : Double
  weight : Int32
  italic : Bool
  family : String
}

///|
pub fn CanvasFont::default() -> CanvasFont {
  { size: 10.0, weight: 400, italic: false, family: "sans-serif", }
}

///|
/// `font`'s serialization: `[italic ][bold |<n> ]<size>px <family>`.
pub fn CanvasFont::to_css(self : CanvasFont) -> String {
  let style = if self.italic { "italic " } else { "" }
  let weight = match self.weight {
    400 => ""
    700 => "bold "
    w => "\{w} "
  }
  "\{style}\{weight}\{format_number(self.size)}px \{self.family}"
}

///|
/// Parse the CSS `font` shorthand (`"italic bold 14px/1.2 Inter, sans-serif"`).
/// Sizes in `px`, `pt`, `em` / `rem` (16 px) and `%`; weights `normal`,
/// `bold`, `bolder`, `lighter` and 1-1000. `None` without a size, as the
/// canvas ignores such an assignment.
pub fn parse_css_font(css : String) -> CanvasFont? {
  let tokens = css
    .trim()
    .split(" ")
    .filter(fn(t) { t != "" })
    .map(fn(t) { t.to_owned() })
    .collect()
  let mut weight = 400
  let mut italic = false
  let mut size : Double? = None
  let mut i = 0
  while i < tokens.length() && size is None {
    let t = tokens[i].to_lower()
    match t {
      "normal" | "small-caps" => ()
      "italic" | "oblique" => italic = true
      "bold" | "bolder" => weight = 700
      "lighter" => weight = 300
      _ =>
        match parse_font_size(t) {
          Some(s) => size = Some(s)
          None =>
            match parse_weight_number(t) {
              Some(w) => weight = w
              None => return None
            }
        }
    }
    i += 1
  }
  guard size is Some(px) && px > 0.0 else { return None }
  let family = if i < tokens.length() {
    tokens[i:].iter().join(" ")
  } else {
    "sans-serif"
  }
  Some({ size: px, weight, italic, family, })
}

///|
fn parse_weight_number(t : String) -> Int32? {
  let n = parse_decimal(t)
  match n {
    Some(v) if v >= 1.0 && v <= 1000.0 && v == v.floor() => Some(v.to_int())
    _ => None
  }
}

///|
/// `14px`, `10.5pt`, `1.2em`, `120%`, with an optional `/line-height`.
fn parse_font_size(token : String) -> Double? {
  let t = match token.find("/") {
    Some(slash) => token.clamped_view(start=0, end=slash).to_owned()
    None => token
  }
  let units = [
    ("px", 1.0),
    ("pt", 4.0 / 3.0),
    ("rem", 16.0),
    ("em", 16.0),
    ("%", 0.16),
  ]
  for unit in units {
    if t.has_suffix(unit.0) {
      let num = t
        .clamped_view(start=0, end=t.length() - unit.0.length())
        .to_owned()
      return parse_decimal(num).map(fn(v) { v * unit.1 })
    }
  }
  None
}

///|
/// A plain decimal (`12`, `10.5`, `.5`); `None` for anything else.
fn parse_decimal(s : String) -> Double? {
  if s == "" {
    return None
  }
  let mut int_part = 0.0
  let mut frac = 0.0
  let mut scale = 1.0
  let mut seen_dot = false
  let mut digits = 0
  for c in s {
    if c == '.' && !seen_dot {
      seen_dot = true
    } else if c >= '0' && c <= '9' {
      let d = (c.to_int() - '0'.to_int()).to_double()
      digits += 1
      if seen_dot {
        scale = scale / 10.0
        frac = frac + d * scale
      } else {
        int_part = int_part * 10.0 + d
      }
    } else {
      return None
    }
  }
  if digits == 0 {
    None
  } else {
    Some(int_part + frac)
  }
}

///|
fn format_number(v : Double) -> String {
  if v == v.floor() {
    v.to_int().to_string()
  } else {
    v.to_string()
  }
}

///|
/// Alpha as browsers print it: the shortest of 2 or 3 decimals that maps
/// back to the same 8-bit alpha.
fn alpha_css(a : Double) -> String {
  let a8 = (a * 255.0).round()
  let two = (a * 100.0).round() / 100.0
  if (two * 255.0).round() == a8 {
    format_number(two)
  } else {
    format_number((a * 1000.0).round() / 1000.0)
  }
}

///|
/// A CSS color as straight RGBA in 0-1, or `None` when it does not parse
/// (`"#rgb"`, `"#rrggbbaa"`, `rgb()`, `hsl()`, named colors, ...).
pub fn parse_css_rgba(css : String) -> (Double, Double, Double, Double)? {
  @color.Color::parse(css.trim()).map(fn(c) {
    (
      c.r().to_double() / 255.0,
      c.g().to_double() / 255.0,
      c.b().to_double() / 255.0,
      c.a().to_double() / 255.0,
    )
  })
}

///|
/// The canvas serialization of a color: `#rrggbb` when opaque, otherwise
/// `rgba(r, g, b, a)`.
pub fn rgba_to_canvas_css(
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> String {
  let to8 = fn(v : Double) { (v.max(0.0).min(1.0) * 255.0).round().to_int() }
  if a >= 1.0 {
    let hex = fn(v : Int32) {
      let digits = "0123456789abcdef"
      digits[v / 16].unsafe_to_char().to_string() +
      digits[v % 16].unsafe_to_char().to_string()
    }
    "#\{hex(to8(r))}\{hex(to8(g))}\{hex(to8(b))}"
  } else {
    "rgba(\{to8(r)}, \{to8(g)}, \{to8(b)}, \{alpha_css(a.max(0.0))})"
  }
}
