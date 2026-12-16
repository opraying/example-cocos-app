/// - **Overlay**: builder-values — Tailwind v4 value, arbitrary-expression, color-alpha, and compound-variant parsers.

///|
fn tw_split_ws(s : StringView) -> Array[String] {
  let out : Array[String] = []
  let len = s.length()
  let mut i = 0
  while i < len {
    while i < len && is_ws_cu(s.unsafe_get(i)) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let start = i
    while i < len && !is_ws_cu(s.unsafe_get(i)) {
      i = i + 1
    }
    out.push(s.clamped_view(start~, end=i).to_owned())
  }
  out
}

///|
let f64_nan : Double = 0x7FF8000000000000UL.reinterpret_as_double()

///|
fn parse_double_nan(s : StringView) -> Double {
  if s.length() == 0 {
    return f64_nan
  }
  @string.parse_double(s) catch {
    _ => f64_nan
  }
}

///|
fn parse_int_opt(s : StringView) -> Int32? {
  if s.length() == 0 {
    return None
  }
  Some(@string.parse_int(s)) catch {
    _ => None
  }
}

///|
fn parse_bare_nonneg_num(s : StringView) -> Double {
  if s.length() == 0 {
    return f64_nan
  }
  let c0 = s.unsafe_get(0)
  if c0 == 45 || c0 == 43 {
    return f64_nan
  }
  let n = parse_double_nan(s)
  if !n.is_nan() && n >= 0.0 {
    n
  } else {
    f64_nan
  }
}

///|
fn parse_bare_nonneg_int(s : StringView) -> Int32? {
  let len = s.length()
  if len == 0 {
    return None
  }
  for i = 0; i < len; i = i + 1 {
    let cu = s.unsafe_get(i)
    if cu < 48 || cu > 57 {
      return None
    }
  }
  parse_int_opt(s)
}

///|
/// Extract `[inner]` converting unescaped `_` to space outside `url(...)`.
fn unwrap_bracket(v : StringView) -> String? {
  let vlen = v.length()
  if vlen < 3 || v.unsafe_get(0) != 91 || v.unsafe_get(vlen - 1) != 93 {
    return None
  }
  let inner = v.clamped_view(start=1, end=vlen - 1)
  let len = inner.length()
  let mut has_underscore = false
  for i = 0; i < len; i = i + 1 {
    if inner.unsafe_get(i) == 95 {
      has_underscore = true
      break
    }
  }
  if !has_underscore {
    return Some(inner.to_owned())
  }
  let out = StringBuilder()
  let mut seg_start = 0
  let mut i = 0
  let mut url_depth = 0
  while i < len {
    let cu = inner.unsafe_get(i)
    if url_depth == 0 &&
      i + 4 <= len &&
      (cu == 117 || cu == 85) &&
      (inner.unsafe_get(i + 1) == 114 || inner.unsafe_get(i + 1) == 82) &&
      (inner.unsafe_get(i + 2) == 108 || inner.unsafe_get(i + 2) == 76) &&
      inner.unsafe_get(i + 3) == 40 {
      url_depth = 1
      i = i + 4
      continue
    }
    if url_depth > 0 {
      if cu == 40 {
        url_depth = url_depth + 1
      } else if cu == 41 {
        url_depth = url_depth - 1
      }
      i = i + 1
      continue
    }
    if cu == 92 && i + 1 < len && inner.unsafe_get(i + 1) == 95 {
      if i > seg_start {
        out.write_view(inner.clamped_view(start=seg_start, end=i))
      }
      out.write_char('_')
      i = i + 2
      seg_start = i
    } else if cu == 95 {
      if i > seg_start {
        out.write_view(inner.clamped_view(start=seg_start, end=i))
      }
      out.write_char(' ')
      i = i + 1
      seg_start = i
    } else {
      i = i + 1
    }
  }
  if seg_start < len {
    out.write_view(inner.clamped_view(start=seg_start, end=len))
  }
  let s = out.to_string()
  if s.length() == 0 {
    None
  } else {
    Some(s)
  }
}

///|
/// Extract `(var)` or `(hint:var)` Tailwind v4 CSS-variable shorthand.
fn unwrap_paren_var(v : StringView) -> (String?, String)? {
  let vlen = v.length()
  if vlen < 4 || v.unsafe_get(0) != 40 || v.unsafe_get(vlen - 1) != 41 {
    return None
  }
  let inner = v.clamped_view(start=1, end=vlen - 1)
  match inner.split_once(":") {
    Some((h, rest)) =>
      if starts_with(rest, "--") {
        Some((Some(h.to_owned()), rest.to_owned()))
      } else {
        None
      }
    None =>
      if starts_with(inner, "--") {
        Some((None, inner.to_owned()))
      } else {
        None
      }
  }
}

///|
/// Extract `var(--name)` from a bracket expression like `[var(--my-var)]`.
fn unwrap_var_fn(raw : StringView) -> String? {
  let t = raw.trim()
  match t.strip_prefix("var(") {
    Some(rest) =>
      match rest.strip_suffix(")") {
        Some(inner) => {
          let name = match inner.split_once(",") {
            Some((lhs, _)) => lhs.trim()
            None => inner.trim()
          }
          if starts_with(name, "--") {
            Some(name.to_owned())
          } else {
            None
          }
        }
        None => None
      }
    None => None
  }
}

///|
fn strip_hint_view(s : StringView, hint : StringView) -> StringView {
  let hlen = hint.length()
  if s.length() > hlen && s.has_prefix(hint) && s.unsafe_get(hlen) == 58 {
    s.clamped_view(start=hlen + 1)
  } else {
    s
  }
}

///|
fn strip_hint(s : String, hint : String) -> String {
  let hlen = hint.length()
  if s.length() > hlen && s.has_prefix(hint) && s.unsafe_get(hlen) == 58 {
    s.clamped_view(start=hlen + 1).to_owned()
  } else {
    s
  }
}

///|
fn parse_css_length_px(s : StringView, rem~ : Double = 16.0) -> Double {
  let t = s.trim()
  if t == "0" {
    return 0.0
  }
  match t.strip_suffix("px") {
    Some(n) => return parse_double_nan(n)
    None => ()
  }
  match t.strip_suffix("rem") {
    Some(n) => {
      let v = parse_double_nan(n)
      return if !v.is_nan() { v * rem } else { f64_nan }
    }
    None => ()
  }
  match t.strip_suffix("pt") {
    Some(n) => return parse_double_nan(n)
    None => ()
  }
  parse_double_nan(t)
}

///|
fn parse_fraction(s : StringView) -> Double {
  match s.split_once("/") {
    Some((a_s, b_s)) =>
      match (parse_bare_nonneg_int(a_s), parse_bare_nonneg_int(b_s)) {
        (Some(a), Some(b)) =>
          if b > 0 {
            a.to_double() / b.to_double()
          } else {
            f64_nan
          }
        _ => f64_nan
      }
    None => f64_nan
  }
}

///|
fn parse_alpha_modifier(m : StringView) -> Double {
  match unwrap_bracket(m) {
    Some(a) => {
      let t = a.trim()
      match t.strip_suffix("%") {
        Some(p) => {
          let v = parse_double_nan(p)
          if !v.is_nan() {
            (v / 100.0).clamp(min=0.0, max=1.0)
          } else {
            f64_nan
          }
        }
        None => {
          let v = parse_double_nan(t)
          if !v.is_nan() {
            v.clamp(min=0.0, max=1.0)
          } else {
            f64_nan
          }
        }
      }
    }
    None => {
      let n = parse_bare_nonneg_num(m)
      if !n.is_nan() {
        (n / 100.0).clamp(min=0.0, max=1.0)
      } else {
        f64_nan
      }
    }
  }
}

///|
priv enum ParsedColor {
  Static(UInt32)
  Current(Double)
  Theme(String, Double)
  CssVar(String, Double)
}

///|
fn css_var_color_expr(var_name : String, alpha : Double) -> String {
  if alpha >= 0.9999 {
    "var(\{var_name})"
  } else {
    let pct = (alpha * 1000.0).round() / 10.0
    "color-mix(in oklab, var(\{var_name}) \{pct}%, transparent)"
  }
}

///|
fn parse_color_token(design : DesignSystemSpec, v : StringView) -> ParsedColor? {
  let (base, mod_opt) : (StringView, StringView?) = if starts_with(v, "[") {
    match v.find("]") {
      Some(end_idx) => {
        let b = v.clamped_view(end=end_idx + 1)
        let rest = v.clamped_view(start=end_idx + 1)
        let m = match rest.strip_prefix("/") {
          Some(mm) => Some(mm)
          None => if rest.length() == 0 { None } else { return None }
        }
        (b, m)
      }
      None => return None
    }
  } else if starts_with(v, "(") {
    match v.find(")") {
      Some(end_idx) => {
        let b = v.clamped_view(end=end_idx + 1)
        let rest = v.clamped_view(start=end_idx + 1)
        let m = match rest.strip_prefix("/") {
          Some(mm) => Some(mm)
          None => if rest.length() == 0 { None } else { return None }
        }
        (b, m)
      }
      None => return None
    }
  } else {
    match v.rev_find("/") {
      Some(idx) =>
        (v.clamped_view(end=idx), Some(v.clamped_view(start=idx + 1)))
      None => (v, None)
    }
  }
  let alpha = match mod_opt {
    Some(m) => {
      let a = parse_alpha_modifier(m)
      if a.is_nan() {
        return None
      }
      a
    }
    None => 1.0
  }
  if base == "transparent" {
    return Some(Static(0x00000000U))
  }
  if base == "current" || base == "currentColor" {
    return Some(Current(alpha))
  }
  if base == "white" {
    return Some(Static(@tokens.rgba_u32_with_alpha(0xFFFFFFFFU, alpha)))
  }
  if base == "black" {
    return Some(Static(@tokens.rgba_u32_with_alpha(0x000000FFU, alpha)))
  }
  match unwrap_paren_var(base) {
    Some((hint, var_name)) => {
      if hint is Some(h) && h != "color" {
        return None
      }
      if design.resolve_color(var_name, dark=false) is Some(_) ||
        design.resolve_color(var_name, dark=true) is Some(_) {
        return Some(Theme(@tokens.strip_css_var_prefix(var_name), alpha))
      }
      return Some(CssVar(var_name, alpha))
    }
    None => ()
  }
  match unwrap_bracket(base) {
    Some(raw) => {
      let cstr = strip_hint_view(raw, "color")
      if cstr == "currentColor" {
        return Some(Current(alpha))
      }
      match unwrap_var_fn(cstr) {
        Some(var_name) => {
          if design.resolve_color(var_name, dark=false) is Some(_) ||
            design.resolve_color(var_name, dark=true) is Some(_) {
            return Some(Theme(@tokens.strip_css_var_prefix(var_name), alpha))
          }
          return Some(CssVar(var_name, alpha))
        }
        None => ()
      }
      match @tokens.parse_css_color(cstr) {
        Some(c) => return Some(Static(@tokens.rgba_u32_with_alpha(c, alpha)))
        None => return None
      }
    }
    None => ()
  }
  match @tokens.palette_v4_rgb(base) {
    Some(rgb) =>
      return Some(
        Static(@tokens.rgba_u32_with_alpha(@tokens.rgb_u32(rgb), alpha)),
      )
    None => ()
  }
  if design.resolve_color(base, dark=false) is Some(_) ||
    design.resolve_color(base, dark=true) is Some(_) {
    return Some(Theme(base.to_owned(), alpha))
  }
  None
}

///|
fn parse_length_val(
  design : DesignSystemSpec,
  v : StringView,
  neg : Bool,
  allow_auto : Bool,
  allow_frac : Bool,
) -> CssLength? {
  let sign = if neg { -1.0 } else { 1.0 }
  if v == "0" {
    return Some(CssLength::Points(0.0))
  }
  if v == "px" {
    return Some(CssLength::Points(sign * 1.0))
  }
  if v == "auto" {
    return if allow_auto && !neg { Some(CssLength::Auto) } else { None }
  }
  if v == "full" {
    return if allow_frac {
      Some(CssLength::Percent(sign * 100.0))
    } else {
      None
    }
  }
  let steps = parse_bare_nonneg_num(v)
  if !steps.is_nan() {
    return Some(CssLength::Points(sign * steps * design.tokens.spacing_unit))
  }
  if allow_frac && v.contains("/") && !starts_with(v, "[") {
    let f = parse_fraction(v)
    return if !f.is_nan() {
      Some(CssLength::Percent(sign * f * 100.0))
    } else {
      None
    }
  }
  match unwrap_paren_var(v) {
    Some((hint, var_name)) => {
      if hint is Some(h) && h != "length" {
        return None
      }
      match design.resolve_number(var_name) {
        Some(n) => return Some(CssLength::Points(sign * n))
        None =>
          return Some(
            CssLength::Raw(
              if neg {
                "calc(var(\{var_name}) * -1)"
              } else {
                "var(\{var_name})"
              },
            ),
          )
      }
    }
    None => ()
  }
  match unwrap_bracket(v) {
    Some(raw) => {
      let s = strip_hint_view(raw, "length").trim()
      if s == "auto" {
        return if allow_auto && !neg { Some(CssLength::Auto) } else { None }
      }
      match unwrap_var_fn(s) {
        Some(var_name) =>
          return match design.resolve_number(var_name) {
            Some(n) => Some(CssLength::Points(sign * n))
            None =>
              Some(
                CssLength::Raw(
                  if neg {
                    "calc(var(\{var_name}) * -1)"
                  } else {
                    "var(\{var_name})"
                  },
                ),
              )
          }
        None => ()
      }
      if starts_with(s, "calc(") ||
        starts_with(s, "min(") ||
        starts_with(s, "max(") ||
        starts_with(s, "clamp(") {
        let norm = normalize_css_math_spaces(s)
        return Some(
          CssLength::Raw(if neg { "calc((\{norm}) * -1)" } else { norm }),
        )
      }
      match s.strip_suffix("%") {
        Some(p) => {
          let pct = parse_double_nan(p)
          return if !pct.is_nan() {
            Some(CssLength::Percent(sign * pct))
          } else {
            None
          }
        }
        None => ()
      }
      match s.strip_suffix("ch") {
        Some(n) => {
          let val = parse_double_nan(n)
          if !val.is_nan() {
            return Some(CssLength::Ch(sign * val))
          }
        }
        None => ()
      }
      let px = parse_css_length_px(s)
      if !px.is_nan() {
        return Some(CssLength::Points(sign * px))
      }
      match parse_css_raw_unit_length(s, neg) {
        Some(raw_len) => return Some(raw_len)
        None => ()
      }
    }
    None => ()
  }
  None
}

///|
let css_raw_length_units : FixedArray[String] = [
  "dvw", "dvh", "svw", "svh", "lvw", "lvh", "cqw", "cqh", "cqi", "cqb", "cqmin",
  "cqmax", "vmin", "vmax", "rlh", "dvi", "dvb", "svi", "svb", "lvi", "lvb", "vw",
  "vh", "em", "ex", "cap", "ic", "lh", "vi", "vb",
]

///|
fn parse_css_raw_unit_length(s : StringView, neg : Bool) -> CssLength? {
  for u in css_raw_length_units {
    match s.strip_suffix(u) {
      Some(num_s) => {
        let v = parse_double_nan(num_s)
        if !v.is_nan() {
          let signed = if neg { -v } else { v }
          return Some(CssLength::Raw("\{signed}\{u}"))
        }
      }
      None => ()
    }
  }
  None
}

///|
fn is_math_lhs_cu(cu : UInt16) -> Bool {
  (cu >= 48 && cu <= 57) ||
  cu == 37 ||
  cu == 41 ||
  (cu >= 97 && cu <= 122) ||
  (cu >= 65 && cu <= 90)
}

///|
/// Insert required spaces around binary `+` and `-` operators inside CSS `calc()`/`min()`/`max()`/`clamp()`.
fn normalize_css_math_spaces(s : StringView) -> String {
  let len = s.length()
  let out = StringBuilder()
  let mut seg_start = 0
  let mut var_depth = 0
  let mut i = 0
  while i < len {
    let cu = s.unsafe_get(i)
    if i + 4 <= len &&
      cu == 118 &&
      s.unsafe_get(i + 1) == 97 &&
      s.unsafe_get(i + 2) == 114 &&
      s.unsafe_get(i + 3) == 40 {
      var_depth = var_depth + 1
      i = i + 4
      continue
    }
    if var_depth > 0 {
      if cu == 40 {
        var_depth = var_depth + 1
      } else if cu == 41 {
        var_depth = var_depth - 1
      }
      i = i + 1
      continue
    }
    if (cu == 43 || cu == 45) && i > 0 && i + 1 < len {
      let prev = s.unsafe_get(i - 1)
      let next = s.unsafe_get(i + 1)
      if is_math_lhs_cu(prev) &&
        prev != 101 &&
        prev != 69 &&
        next != 45 &&
        next != 32 {
        if i > seg_start {
          out.write_view(s.clamped_view(start=seg_start, end=i))
        }
        out.write_char(' ')
        out.write_char(if cu == 43 { '+' } else { '-' })
        out.write_char(' ')
        i = i + 1
        seg_start = i
        continue
      }
    }
    i = i + 1
  }
  if seg_start == 0 {
    return s.to_owned()
  }
  if seg_start < len {
    out.write_view(s.clamped_view(start=seg_start, end=len))
  }
  out.to_string()
}

///|
fn parse_radius_px(design : DesignSystemSpec, v : StringView) -> Double {
  if v == "none" {
    return 0.0
  }
  if v == "full" {
    return 9999.0
  }
  match design.tokens.radii.get(v.to_owned()) {
    Some(r) => return r
    None => ()
  }
  match unwrap_paren_var(v) {
    Some((hint, var_name)) => {
      if hint is Some(h) && h != "length" {
        return f64_nan
      }
      return design.resolve_number(var_name).unwrap_or(f64_nan)
    }
    None => ()
  }
  match unwrap_bracket(v) {
    Some(raw) => {
      let inner = strip_hint_view(raw, "length")
      match unwrap_var_fn(inner) {
        Some(var_name) =>
          return design.resolve_number(var_name).unwrap_or(f64_nan)
        None => ()
      }
      return parse_css_length_px(inner)
    }
    None => ()
  }
  f64_nan
}

///|
fn parse_border_width_px(design : DesignSystemSpec, v : StringView) -> Double {
  match parse_bare_nonneg_int(v) {
    Some(n) => return n.to_double()
    None => ()
  }
  match unwrap_paren_var(v) {
    Some((hint, var_name)) => {
      if hint is Some(h) && h != "length" {
        return f64_nan
      }
      return design.resolve_number(var_name).unwrap_or(f64_nan)
    }
    None => ()
  }
  match unwrap_bracket(v) {
    Some(raw) => {
      let inner = strip_hint_view(raw, "length")
      match unwrap_var_fn(inner) {
        Some(var_name) =>
          return design.resolve_number(var_name).unwrap_or(f64_nan)
        None => ()
      }
      let w = parse_css_length_px(inner)
      return if !w.is_nan() && w >= 0.0 { w } else { f64_nan }
    }
    None => ()
  }
  f64_nan
}

///|
/// Parse space-separated CSS grid tracks (e.g. from `grid-cols-[200px_1fr_auto_25%]`).
fn parse_grid_track_list(raw : StringView) -> Array[GridTrackSpec]? {
  let tokens = tw_split_ws(raw.trim())
  if tokens.length() == 0 {
    return None
  }
  let tracks : Array[GridTrackSpec] = []
  for tok in tokens {
    if tok == "auto" {
      tracks.push(GridTrackSpec::Auto)
    } else {
      match tok.strip_suffix("fr") {
        Some(v) => {
          let n = parse_double_nan(v)
          if !n.is_nan() && n >= 0.0 {
            tracks.push(GridTrackSpec::Fr(n))
          } else {
            return None
          }
        }
        None =>
          match tok.strip_suffix("px") {
            Some(v) => {
              let n = parse_double_nan(v)
              if !n.is_nan() && n >= 0.0 {
                tracks.push(GridTrackSpec::Px(n))
              } else {
                return None
              }
            }
            None =>
              match tok.strip_suffix("%") {
                Some(v) => {
                  let n = parse_double_nan(v)
                  if !n.is_nan() && n >= 0.0 {
                    tracks.push(GridTrackSpec::Percent(n / 100.0))
                  } else {
                    return None
                  }
                }
                None => {
                  let n = parse_double_nan(tok)
                  if !n.is_nan() && n >= 0.0 {
                    tracks.push(GridTrackSpec::Px(n))
                  } else {
                    return None
                  }
                }
              }
          }
      }
    }
  }
  Some(tracks)
}

///|
fn parse_angle_deg(v : StringView, neg : Bool) -> Double {
  let sign = if neg { -1.0 } else { 1.0 }
  let d = parse_bare_nonneg_num(v)
  if !d.is_nan() {
    return sign * d
  }
  match unwrap_bracket(v) {
    Some(raw) => {
      let t = raw.trim()
      match t.strip_suffix("deg") {
        Some(n) => {
          let dv = parse_double_nan(n)
          return if !dv.is_nan() { sign * dv } else { f64_nan }
        }
        None => ()
      }
      match t.strip_suffix("turn") {
        Some(n) => {
          let dv = parse_double_nan(n)
          return if !dv.is_nan() { sign * dv * 360.0 } else { f64_nan }
        }
        None => ()
      }
    }
    None => ()
  }
  f64_nan
}

///|
fn parse_scale_factor(
  design : DesignSystemSpec,
  v : StringView,
  neg : Bool,
) -> Double {
  let sign = if neg { -1.0 } else { 1.0 }
  let n = parse_bare_nonneg_num(v)
  if !n.is_nan() {
    return sign * n / 100.0
  }
  match unwrap_paren_var(v) {
    Some((_, var_name)) =>
      return match design.resolve_number(var_name) {
        Some(nv) => sign * nv
        None => f64_nan
      }
    None => ()
  }
  match unwrap_bracket(v) {
    Some(raw) => {
      let s = strip_hint_view(raw, "number").trim()
      let nv = parse_double_nan(s)
      return if !nv.is_nan() { sign * nv } else { f64_nan }
    }
    None => ()
  }
  f64_nan
}
