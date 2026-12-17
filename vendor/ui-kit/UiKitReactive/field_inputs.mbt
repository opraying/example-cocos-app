///|
/// Styled specialized field inputs: `secure_field` (password + show/hide toggle)
/// and `number_input` (stepper buttons, min/max clamping, step) (`holt/ui/components`).

///|
/// Clamp a numeric value within optional `[min, max]` bounds.
pub fn clamp_number(
  v : Double,
  min~ : Double? = None,
  max~ : Double? = None,
) -> Double {
  let lo = match min {
    Some(m) => if v < m { m } else { v }
    None => v
  }
  match max {
    Some(m) => if lo > m { m } else { lo }
    None => lo
  }
}

///|
/// Parse a trimmed decimal number string (optional leading `-`, digits, optional `.`).
pub fn parse_number_text(raw : String) -> Double? {
  let s = raw.trim().to_owned()
  if s == "" {
    return None
  }
  let mut neg = false
  let mut idx = 0
  let chars = s.to_array()
  if chars[0] == '-' {
    neg = true
    idx = 1
  } else if chars[0] == '+' {
    idx = 1
  }
  if idx >= chars.length() {
    return None
  }
  let mut int_part = 0.0
  let mut frac_part = 0.0
  let mut frac_scale = 0.1
  let mut seen_dot = false
  let mut seen_digit = false
  while idx < chars.length() {
    let ch = chars[idx]
    if ch == '.' {
      if seen_dot {
        return None
      }
      seen_dot = true
    } else if ch >= '0' && ch <= '9' {
      seen_digit = true
      let d = (ch.to_int() - '0'.to_int()).to_double()
      if seen_dot {
        frac_part = frac_part + d * frac_scale
        frac_scale = frac_scale * 0.1
      } else {
        int_part = int_part * 10.0 + d
      }
    } else {
      return None
    }
    idx += 1
  }
  if !seen_digit {
    return None
  }
  let total = int_part + frac_part
  Some(if neg { -total } else { total })
}

///|
/// Format a numeric value cleanly (integer form when whole, otherwise 2-decimal rounded).
pub fn format_number_text(v : Double) -> String {
  let rounded = v.round()
  if (v - rounded).abs() < 0.000001 {
    "\{rounded.to_int()}"
  } else {
    let scaled = (v * 100.0).round() / 100.0
    "\{scaled}"
  }
}
