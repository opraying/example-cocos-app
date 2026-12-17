///|
fn is_digits(s : StringView) -> Bool {
  s.length() > 0 && s.iter().all(c => c >= '0' && c <= '9')
}

///|
/// `\d+(?:\.\d+)?`
fn is_decimal(s : StringView) -> Bool {
  match s.find(".") {
    None => is_digits(s)
    Some(i) => is_digits(s[:i]) && is_digits(s[i + 1:])
  }
}

///|
fn parse_decimal(s : String) -> Double? {
  Some(@string.parse_double(s)) catch {
    _ => None
  }
}

///|
/// TS `spacing`: `[12px]` / `[-3.5]` are px, `4` is 4 × 4 px.
fn spacing(part : StringView) -> Double? {
  if part.has_prefix("[") && part.has_suffix("]") {
    let inner = part[1:part.length() - 1]
    let inner = if inner.has_suffix("px") {
      inner[:inner.length() - 2]
    } else {
      inner
    }
    let digits = if inner.has_prefix("-") { inner[1:] } else { inner }
    return if is_decimal(digits) {
      parse_decimal(inner.to_owned())
    } else {
      None
    }
  }
  if is_decimal(part) {
    match parse_decimal(part.to_owned()) {
      Some(n) => Some(n * 4.0)
      None => None
    }
  } else {
    None
  }
}

///|
fn is_space(c : Char) -> Bool {
  c == ' ' ||
  c == '\t' ||
  c == '\n' ||
  c == '\r' ||
  c == '\u{0b}' ||
  c == '\u{0c}'
}

///|
fn class_tokens(cls : String) -> Array[String] {
  let out = []
  let buf = StringBuilder()
  for c in cls {
    if is_space(c) {
      if buf.to_string() != "" {
        out.push(buf.to_string())
        buf.reset()
      }
    } else {
      buf.write_char(c)
    }
  }
  if buf.to_string() != "" {
    out.push(buf.to_string())
  }
  out
}

///|
/// Padding utilities on a class literal, on the compiler spacing scale.
pub fn padding_from_class(cls : String?) -> Insets {
  let mut t = 0.0
  let mut r = 0.0
  let mut b = 0.0
  let mut l = 0.0
  guard cls is Some(cls) && cls != "" else { return zero }
  for token in class_tokens(cls) {
    guard token.find("-") is Some(dash) else { continue }
    let key = token[:dash].to_owned()
    let rest = token[dash + 1:]
    guard ["p", "px", "py", "pt", "pr", "pb", "pl"].contains(key) &&
      rest.length() > 0 &&
      spacing(rest) is Some(n) else {
      continue
    }
    if key == "p" || key == "pt" || key == "py" {
      t = n
    }
    if key == "p" || key == "pr" || key == "px" {
      r = n
    }
    if key == "p" || key == "pb" || key == "py" {
      b = n
    }
    if key == "p" || key == "pl" || key == "px" {
      l = n
    }
  }
  { t, r, b, l, }
}
