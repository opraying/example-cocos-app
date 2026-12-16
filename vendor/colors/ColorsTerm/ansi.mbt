///| Terminal / TUI color quantization (TrueColor 24-bit, xterm 256-color, ANSI 16-color)
/// and ANSI SGR escape sequence formatting.

///|
#derive(Eq, Debug)
pub(all) enum TermColorMode {
  TrueColor
  Ansi256
  Ansi16
}

///|
/// ANSI SGR reset sequence.
pub let ansi_reset : String = "\u001b[0m"

///|
let ansi16_palette : ReadOnlyArray[(Int32, Int32, Int32)] = [
  (0, 0, 0),
  (128, 0, 0),
  (0, 128, 0),
  (128, 128, 0),
  (0, 0, 128),
  (128, 0, 128),
  (0, 128, 128),
  (192, 192, 192),
  (128, 128, 128),
  (255, 0, 0),
  (0, 255, 0),
  (255, 255, 0),
  (0, 0, 255),
  (255, 0, 255),
  (0, 255, 255),
  (255, 255, 255),
]

///|
let cube_levels : ReadOnlyArray[Int32] = [0, 95, 135, 175, 215, 255]

///|
fn dist_sq(
  r1 : Int32,
  g1 : Int32,
  b1 : Int32,
  r2 : Int32,
  g2 : Int32,
  b2 : Int32,
) -> Int32 {
  let dr = r1 - r2
  let dg = g1 - g2
  let db = b1 - b2
  dr * dr + dg * dg + db * db
}

///|
/// Convert an xterm 256-color index (`0..255`) back to packed `@Colors.Color`.
pub fn xterm256_to_color(idx : Int32) -> @Colors.Color {
  let i = idx.clamp(min=0, max=255)
  if i < 16 {
    let (r, g, b) = ansi16_palette[i]
    @Colors.Color::rgb(r~, g~, b~)
  } else if i < 232 {
    let n = i - 16
    let r = cube_levels[n / 36]
    let g = cube_levels[n / 6 % 6]
    let b = cube_levels[n % 6]
    @Colors.Color::rgb(r~, g~, b~)
  } else {
    let v = 8 + (i - 232) * 10
    @Colors.Color::rgb(r=v, g=v, b=v)
  }
}

///|
fn nearest_cube(v : Int32) -> (Int32, Int32) {
  if v <= 47 {
    (0, 0)
  } else if v <= 115 {
    (1, 95)
  } else if v <= 155 {
    (2, 135)
  } else if v <= 195 {
    (3, 175)
  } else if v <= 235 {
    (4, 215)
  } else {
    (5, 255)
  }
}

///|
/// Quantize a packed `Color` to the nearest xterm 256-color index (`16..255`).
pub fn to_xterm256(c : @Colors.Color) -> Int32 {
  let r = c.r()
  let g = c.g()
  let b = c.b()
  let (cr, vr) = nearest_cube(r)
  let (cg, vg) = nearest_cube(g)
  let (cb, vb) = nearest_cube(b)
  let cube_idx = 16 + 36 * cr + 6 * cg + cb
  let cube_d = dist_sq(r, g, b, vr, vg, vb)

  let gray_avg = (r + g + b) / 3
  let gray_step = ((gray_avg - 8 + 5) / 10).clamp(min=0, max=23)
  let gray_val = 8 + gray_step * 10
  let gray_idx = 232 + gray_step
  let gray_d = dist_sq(r, g, b, gray_val, gray_val, gray_val)

  if gray_d < cube_d {
    gray_idx
  } else {
    cube_idx
  }
}

///|
/// Quantize a packed `Color` to the nearest standard ANSI 16-color index (`0..15`).
pub fn to_ansi16(c : @Colors.Color) -> Int32 {
  let r = c.r()
  let g = c.g()
  let b = c.b()
  let mut best = 0
  let mut best_d = 1000000
  for i in 0..<16 {
    let (pr, pg, pb) = ansi16_palette[i]
    let d = dist_sq(r, g, b, pr, pg, pb)
    if d < best_d {
      best_d = d
      best = i
    }
  }
  best
}

///|
/// Format foreground ANSI SGR escape sequence for `c`.
pub fn ansi_fg(c : @Colors.Color, mode~ : TermColorMode = TrueColor) -> String {
  match mode {
    TrueColor => "\u001b[38;2;\{c.r()};\{c.g()};\{c.b()}m"
    Ansi256 => "\u001b[38;5;\{to_xterm256(c)}m"
    Ansi16 => {
      let idx = to_ansi16(c)
      let code = if idx < 8 { 30 + idx } else { 90 + (idx - 8) }
      "\u001b[\{code}m"
    }
  }
}

///|
/// Format background ANSI SGR escape sequence for `c`.
pub fn ansi_bg(c : @Colors.Color, mode~ : TermColorMode = TrueColor) -> String {
  match mode {
    TrueColor => "\u001b[48;2;\{c.r()};\{c.g()};\{c.b()}m"
    Ansi256 => "\u001b[48;5;\{to_xterm256(c)}m"
    Ansi16 => {
      let idx = to_ansi16(c)
      let code = if idx < 8 { 40 + idx } else { 100 + (idx - 8) }
      "\u001b[\{code}m"
    }
  }
}
