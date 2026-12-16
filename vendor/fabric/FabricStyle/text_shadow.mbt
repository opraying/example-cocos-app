///|
/// One resolved CSS `text-shadow` layer: offsets and blur in points (`em`
/// already multiplied by the node's font size), colour resolved against the
/// node's design system.
#derive(Eq, @debug.Debug)
pub(all) struct TextShadow {
  dx : Double
  dy : Double
  blur : Double
  color : @TailwindTokens.RgbaColor
}

///|
fn split_top_level_sv(raw : StringView, sep : Char) -> Array[StringView] {
  let out : Array[StringView] = []
  let n = raw.length()
  let sep_u = sep.to_int()
  let mut depth = 0
  let mut start = 0
  for i in 0..<n {
    let cu = raw.unsafe_get(i).to_int()
    if cu == 40 {
      depth += 1
    } else if cu == 41 {
      depth -= 1
    }
    let is_sep = depth == 0 &&
      (cu == sep_u || (sep_u == 32 && (cu == 9 || cu == 10)))
    if is_sep {
      if i > start {
        out.push(raw[start:i])
      }
      start = i + 1
    }
  }
  if n > start {
    out.push(raw[start:n])
  }
  out
}

///|
fn split_top_level(raw : String, sep : Char) -> Array[String] {
  let parts = split_top_level_sv(raw[:], sep)
  let out : Array[String] = Array(capacity=parts.length())
  for p in parts {
    out.push(p.to_owned())
  }
  out
}

///|
fn text_shadow_length(tok : StringView, font_size : Double) -> Double? {
  let (num, mul) = match tok.strip_suffix("rem") {
    Some(n) => (n, 16.0)
    None =>
      match tok.strip_suffix("em") {
        Some(n) => (n, font_size)
        None =>
          match tok.strip_suffix("px") {
            Some(n) => (n, 1.0)
            None => (tok, 1.0)
          }
      }
  }
  if num.is_empty() {
    return None
  }
  let v : Double? = Some(@string.parse_double(num)) catch { _ => None }
  v.map(fn(x) { x * mul })
}

///|
/// Parse a CSS `text-shadow` value (`<dx> <dy> [<blur>] [<color>]`, comma
/// separated; `px` / `em` / `rem` lengths; `var(--color-*)` or literal colours).
/// Layers that do not parse are dropped.
pub fn parse_text_shadows(
  raw : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark~ : Bool = false,
  font_size~ : Double = 14.0,
  current_color~ : @TailwindTokens.RgbaColor = @TailwindTokens.RgbaColor::black(),
) -> Array[TextShadow] {
  let trimmed = raw.trim()
  if trimmed.is_empty() || sv_eq(trimmed, "none") {
    return empty_text_shadows
  }
  let out : Array[TextShadow] = []
  for layer in split_top_level_sv(trimmed, ',') {
    let lens : Array[Double] = []
    let mut color = current_color
    let mut ok = true
    for tok in split_top_level_sv(layer, ' ') {
      match text_shadow_length(tok, font_size) {
        Some(v) => lens.push(v)
        None => {
          let name = match tok.strip_prefix("var(") {
            Some(rest) =>
              match rest.strip_suffix(")") {
                Some(inner) => Some(inner.trim().to_owned())
                None => None
              }
            None => None
          }
          let resolved = match name {
            Some(n) => design.resolve_color(n, dark~)
            None =>
              if sv_eq(tok, "currentColor") || sv_eq(tok, "currentcolor") {
                Some(current_color.to_u32())
              } else {
                @TailwindTokens.parse_css_color(tok.to_owned())
              }
          }
          match resolved {
            Some(u) => color = @TailwindTokens.RgbaColor::from_u32(u)
            None => ok = false
          }
        }
      }
    }
    if ok && lens.length() >= 2 && color.a() > 0 {
      out.push({
        dx: lens[0],
        dy: lens[1],
        blur: if lens.length() >= 3 {
          lens[2].max(0.0)
        } else {
          0.0
        },
        color,
      })
    }
  }
  if out.is_empty() {
    empty_text_shadows
  } else {
    out
  }
}
