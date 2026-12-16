/// - **Overlay**: builder-values — Pure-MoonBit CSS `linear-gradient(...)`, `radial-gradient(...)`, and `conic-gradient(...)` parser into `GradientSpec`.

///|
fn grad_parse_double(s : StringView) -> Double? {
  let t = s.trim()
  let len = t.length()
  if len == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  let c0 = t.unsafe_get(0)
  if c0 == 45 {
    neg = true
    i = 1
  } else if c0 == 43 {
    i = 1
  }
  let mut digits = 0
  let mut seen_dot = false
  let mut acc = 0.0
  let mut frac_div = 1.0
  while i < len {
    let ch = t.unsafe_get(i)
    if ch >= 48 && ch <= 57 {
      digits += 1
      let d = (ch - 48).to_double()
      if seen_dot {
        frac_div *= 10.0
        acc += d / frac_div
      } else {
        acc = acc * 10.0 + d
      }
    } else if ch == 46 && !seen_dot {
      seen_dot = true
    } else {
      return None
    }
    i += 1
  }
  if digits == 0 {
    None
  } else if neg {
    Some(-acc)
  } else {
    Some(acc)
  }
}

///|
fn grad_split_top_level_commas(s : StringView) -> Array[String] {
  let out : Array[String] = []
  let len = s.length()
  let mut depth = 0
  let mut start = 0
  for i in 0..<len {
    let ch = s.unsafe_get(i)
    if ch == 40 {
      depth += 1
    } else if ch == 41 && depth > 0 {
      depth -= 1
    } else if ch == 44 && depth == 0 {
      out.push(s.clamped_view(start~, end=i).trim().to_owned())
      start = i + 1
    }
  }
  let tail = s.clamped_view(start~, end=len).trim().to_owned()
  if tail != "" {
    out.push(tail)
  }
  out
}

///|
fn grad_parse_angle(arg : StringView) -> Double? {
  let t = arg.trim().to_owned().to_lower()
  match t {
    "to top" => return Some(0.0)
    "to top right" | "to right top" => return Some(45.0)
    "to right" => return Some(90.0)
    "to bottom right" | "to right bottom" => return Some(135.0)
    "to bottom" => return Some(180.0)
    "to bottom left" | "to left bottom" => return Some(225.0)
    "to left" => return Some(270.0)
    "to top left" | "to left top" => return Some(315.0)
    _ => ()
  }
  match t.strip_suffix("deg") {
    Some(n) => return grad_parse_double(n)
    None => ()
  }
  match t.strip_suffix("turn") {
    Some(n) => return grad_parse_double(n).map(fn(v) { v * 360.0 })
    None => ()
  }
  match t.strip_suffix("rad") {
    Some(n) => return grad_parse_double(n).map(fn(v) { v * 57.29577951308232 })
    None => ()
  }
  None
}

///|
fn grad_parse_alpha_mod(m : StringView) -> Double? {
  let t = m.trim()
  let len = t.length()
  if len >= 3 && t.unsafe_get(0) == 91 && t.unsafe_get(len - 1) == 93 {
    let inner = t.clamped_view(start=1, end=len - 1).trim()
    match inner.strip_suffix("%") {
      Some(p) =>
        grad_parse_double(p).map(fn(v) { (v / 100.0).clamp(min=0.0, max=1.0) })
      None => grad_parse_double(inner).map(fn(v) { v.clamp(min=0.0, max=1.0) })
    }
  } else {
    grad_parse_double(t).map(fn(v) { (v / 100.0).clamp(min=0.0, max=1.0) })
  }
}

///|
fn grad_split_alpha(tok : StringView) -> (StringView, Double?) {
  let len = tok.length()
  let mut b_depth = 0
  let mut p_depth = 0
  let mut slash_idx = -1
  for i in 0..<len {
    let ch = tok.unsafe_get(i)
    if ch == 91 {
      b_depth += 1
    } else if ch == 93 && b_depth > 0 {
      b_depth -= 1
    } else if ch == 40 {
      p_depth += 1
    } else if ch == 41 && p_depth > 0 {
      p_depth -= 1
    } else if ch == 47 && b_depth == 0 && p_depth == 0 {
      slash_idx = i
    }
  }
  if slash_idx > 0 && slash_idx + 1 < len {
    let base = tok.clamped_view(start=0, end=slash_idx)
    let mod_s = tok.clamped_view(start=slash_idx + 1, end=len)
    match grad_parse_alpha_mod(mod_s) {
      Some(a) => (base, Some(a))
      None => (tok, None)
    }
  } else {
    (tok, None)
  }
}

///|
/// Resolve a CSS gradient stop color expression, returning `(rgba, uses_theme, uses_current)`.
fn grad_resolve_stop_color(
  raw : StringView,
  design : DesignSystemSpec,
  dark : Bool,
  current_color : UInt32,
) -> (UInt32, Bool, Bool)? {
  let trimmed = raw.trim()
  let (base, alpha_opt) = grad_split_alpha(trimmed)
  let apply_alpha = fn(c : UInt32) -> UInt32 {
    match alpha_opt {
      Some(a) => rgba_u32_with_alpha(c, a)
      None => c
    }
  }
  if base.has_prefix("var(") && base.has_suffix(")") {
    let inner = base.clamped_view(start=4, end=base.length() - 1)
    let (var_name, fallback_opt) = match inner.split_once(",") {
      Some((lhs, rhs)) => (lhs.trim(), Some(rhs.trim()))
      None => (inner.trim(), None)
    }
    match design.resolve_color(var_name, dark~) {
      Some(c) => return Some((apply_alpha(c), true, false))
      None =>
        match fallback_opt {
          Some(fb) =>
            match parse_css_color(fb) {
              Some(c) => return Some((apply_alpha(c), true, false))
              None => return None
            }
          None => return None
        }
    }
  }
  if base == "transparent" {
    return Some((0x00000000U, false, false))
  }
  if base == "black" {
    return Some((apply_alpha(0x000000FFU), false, false))
  }
  if base == "white" {
    return Some((apply_alpha(0xFFFFFFFFU), false, false))
  }
  if base == "current" || base == "currentColor" || base == "currentcolor" {
    return Some((apply_alpha(current_color), false, true))
  }
  if base.length() >= 5 &&
    base.unsafe_get(0) == 40 &&
    base.unsafe_get(base.length() - 1) == 41 {
    let inner = base.clamped_view(start=1, end=base.length() - 1).trim()
    if inner.has_prefix("--") {
      match design.resolve_color(inner, dark~) {
        Some(c) => return Some((apply_alpha(c), true, false))
        None => ()
      }
    }
  }
  match parse_css_color(trimmed) {
    Some(c) => return Some((c, false, false))
    None => ()
  }
  match parse_css_color(base) {
    Some(c) => return Some((apply_alpha(c), false, false))
    None => ()
  }
  match design.resolve_color(base, dark~) {
    Some(c) => return Some((apply_alpha(c), true, false))
    None => ()
  }
  match palette_v4_rgb(base) {
    Some(rgb) => return Some((apply_alpha(rgb_u32(rgb)), false, false))
    None => ()
  }
  match palette_rgb(base) {
    Some(rgb) => return Some((apply_alpha(rgb_u32(rgb)), false, false))
    None => ()
  }
  None
}

///|
fn grad_parse_css_stop(
  part : StringView,
  design : DesignSystemSpec,
  dark : Bool,
  current_color : UInt32,
) -> (UInt32, Double?, Bool, Bool)? {
  let t = part.trim()
  let len = t.length()
  if len == 0 {
    return None
  }
  let mut depth = 0
  let mut last_sp = -1
  for i in 0..<len {
    let ch = t.unsafe_get(i)
    if ch == 40 {
      depth += 1
    } else if ch == 41 && depth > 0 {
      depth -= 1
    } else if ch == 32 && depth == 0 {
      last_sp = i
    }
  }
  let (col_s, pos_opt) = if last_sp > 0 && last_sp + 1 < len {
    let tail = t.clamped_view(start=last_sp + 1, end=len).trim()
    match tail.strip_suffix("%") {
      Some(pct_s) =>
        match grad_parse_double(pct_s) {
          Some(pct) =>
            (
              t.clamped_view(start=0, end=last_sp).trim(),
              Some((pct / 100.0).clamp(min=0.0, max=1.0)),
            )
          None => (t, None)
        }
      None => (t, None)
    }
  } else {
    (t, None)
  }
  grad_resolve_stop_color(col_s, design, dark, current_color).map(fn(r) {
    (r.0, pos_opt, r.1, r.2)
  })
}

///|
/// Parse a CSS `linear-gradient(...)`, `radial-gradient(...)`, or
/// `conic-gradient(...)` expression into `(GradientSpec, uses_theme, uses_current)`.
/// Supports optional `image:` prefix, direction keywords/angles, `var(--token)`
/// and semantic theme color stops, `/alpha` modifiers, and `%` stop positions.
pub fn parse_css_gradient_with_deps(
  expr : StringView,
  design~ : DesignSystemSpec = default_design_system(),
  dark~ : Bool = false,
  current_color~ : UInt32 = 0x000000FFU,
) -> (GradientSpec, Bool, Bool)? {
  let raw = expr.trim()
  let clean = match raw.strip_prefix("image:") {
    Some(rest) => rest.trim()
    None => raw
  }
  let (kind_tag, inner_opt) = if clean.has_prefix("linear-gradient(") &&
    clean.has_suffix(")") {
    (1, Some(clean.clamped_view(start=16, end=clean.length() - 1)))
  } else if clean.has_prefix("radial-gradient(") && clean.has_suffix(")") {
    (2, Some(clean.clamped_view(start=16, end=clean.length() - 1)))
  } else if clean.has_prefix("conic-gradient(") && clean.has_suffix(")") {
    (3, Some(clean.clamped_view(start=15, end=clean.length() - 1)))
  } else {
    (0, None)
  }
  let inner = match inner_opt {
    Some(s) => s
    None => return None
  }
  let parts = grad_split_top_level_commas(inner)
  if parts.length() < 2 {
    return None
  }
  let mut start_idx = 0
  let kind : GradientKindSpec = if kind_tag == 1 {
    match grad_parse_angle(parts[0]) {
      Some(deg) => {
        start_idx = 1
        Linear(deg)
      }
      None => Linear(180.0)
    }
  } else if kind_tag == 2 {
    let p0 = parts[0].to_lower()
    if p0.contains("circle") ||
      p0.contains("ellipse") ||
      p0.has_prefix("at ") ||
      p0.contains("closest-") ||
      p0.contains("farthest-") {
      start_idx = 1
    }
    Radial
  } else {
    let p0 = parts[0].to_lower()
    match p0.strip_prefix("from ") {
      Some(rest) => {
        start_idx = 1
        let deg_tok = match rest.split_once(" ") {
          Some((lhs, _)) => lhs
          None => rest
        }
        ConicFrom(grad_parse_angle(deg_tok).unwrap_or(0.0), "")
      }
      None => Conic
    }
  }
  let raw_stops : Array[(UInt32, Double?)] = []
  let mut uses_theme = false
  let mut uses_current = false
  for i in start_idx..<parts.length() {
    match grad_parse_css_stop(parts[i], design, dark, current_color) {
      Some((col, pos_opt, is_theme, is_cur)) => {
        raw_stops.push((col, pos_opt))
        if is_theme {
          uses_theme = true
        }
        if is_cur {
          uses_current = true
        }
      }
      None => return None
    }
  }
  let n = raw_stops.length()
  if n < 2 {
    return None
  }
  let stops : Array[GradientStop] = Array(capacity=n)
  for i in 0..<n {
    let (col, pos_opt) = raw_stops[i]
    let pos = pos_opt.unwrap_or(i.to_double() / (n - 1).to_double())
    stops.push(GradientStop::new(col, pos))
  }
  Some((GradientSpec::new(kind, stops), uses_theme, uses_current))
}

///|
/// Parse a CSS `linear-gradient(...)`, `radial-gradient(...)`, or
/// `conic-gradient(...)` expression into a typed `GradientSpec`.
pub fn parse_css_gradient_spec(
  expr : StringView,
  design~ : DesignSystemSpec = default_design_system(),
  dark~ : Bool = false,
  current_color~ : UInt32 = 0x000000FFU,
) -> GradientSpec? {
  parse_css_gradient_with_deps(expr, design~, dark~, current_color~).map(fn(r) {
    r.0
  })
}
