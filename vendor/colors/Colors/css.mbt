///| Pure-MoonBit CSS Color 4 parser:
/// `#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`, `rgb(...)`, `rgba(...)`,
/// `hsl(...)`, `hsla(...)`, `oklch(...)`, `oklab(...)`, `lab(...)`,
/// `lch(...)`, `hwb(...)`, `color-mix(...)`, and all 148 standard CSS named colors.

///|
#inline
fn hex_nibble_i(code : Int32) -> Int32 {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 87
  } else if code >= 65 && code <= 70 {
    code - 55
  } else {
    -1
  }
}

///|
#inline(never)
fn parse_num_slow_v(t : StringView) -> Double {
  @string.parse_double(t) catch {
    _ => 0.0 / 0.0
  }
}

///|
/// Fast zero-alloc parser for common CSS decimal numbers (`[+-]?[0-9]+(.[0-9]+)?`, <=15 digits),
/// returning `NaN` on invalid input (safe sentinel because valid CSS numbers never produce `NaN`).
#inline
fn parse_num_v(t : StringView) -> Double {
  let len = t.length()
  if len == 0 {
    return 0.0 / 0.0
  }
  let mut i = 0
  let mut neg = false
  let c0 = t[0]
  if c0 == 45 {
    neg = true
    i = 1
  } else if c0 == 43 {
    i = 1
  }
  if i >= len {
    return 0.0 / 0.0
  }
  let mut mantissa = 0.0
  let mut digits = 0
  let mut frac_digits = 0
  let mut seen_dot = false
  while i < len {
    let ch = t[i]
    if ch >= 48 && ch <= 57 {
      digits = digits + 1
      if digits > 15 {
        return parse_num_slow_v(t)
      }
      mantissa = mantissa * 10.0 + (ch - 48).to_int().to_double()
      if seen_dot {
        frac_digits = frac_digits + 1
      }
    } else if ch == 46 && !seen_dot {
      seen_dot = true
    } else if ch == 101 || ch == 69 {
      return parse_num_slow_v(t)
    } else {
      return 0.0 / 0.0
    }
    i = i + 1
  }
  if digits == 0 {
    return 0.0 / 0.0
  }
  let scale = match frac_digits {
    0 => 1.0
    1 => 10.0
    2 => 100.0
    3 => 1000.0
    4 => 10000.0
    5 => 100000.0
    6 => 1000000.0
    _ => @math.pow(10.0, frac_digits.to_double())
  }
  let val = mantissa / scale
  if neg {
    -val
  } else {
    val
  }
}

///|
fn parse_double_trimmed_v(t : StringView) -> Double? {
  let v = parse_num_v(t)
  if v.is_nan() {
    None
  } else {
    Some(v)
  }
}

///|
#inline
fn parse_num_opt_v(s : StringView) -> Double {
  parse_num_v(s.trim())
}

///|
fn parse_double_opt_v(s : StringView) -> Double? {
  parse_double_trimmed_v(s.trim())
}

///|
fn parse_double_opt_c(s : String) -> Double? {
  parse_double_opt_v(s)
}

///|
#inline
fn is_color_sep(code : UInt16) -> Bool {
  code == 44 || code == 47 || code == 32 || code == 9
}

///|
/// Zero-allocation scanner extracting 3 or 4 separator-delimited `StringView` tokens.
fn scan_color_args_3_or_4(
  inner : StringView,
) -> (StringView, StringView, StringView, StringView?)? {
  let len = inner.length()
  let mut i = 0
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s0 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let p0 = inner[s0:i]
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s1 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let p1 = inner[s1:i]
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s2 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let p2 = inner[s2:i]
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return Some((p0, p1, p2, None))
  }
  let s3 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let p3 = inner[s3:i]
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i < len {
    return None
  }
  Some((p0, p1, p2, Some(p3)))
}

///|
fn parse_alpha_channel_v(tok : StringView) -> Int32? {
  let len = tok.length()
  if len > 0 && tok[len - 1] == 37 {
    let v = parse_num_v(tok[0:len - 1])
    if v.is_nan() {
      None
    } else {
      Some((clamp_d(v, 0.0, 100.0) / 100.0 * 255.0 + 0.5).to_int())
    }
  } else {
    let v = parse_num_v(tok)
    if v.is_nan() {
      None
    } else {
      Some((clamp01(v) * 255.0 + 0.5).to_int())
    }
  }
}

///|
fn parse_rgb_channel_v(tok : StringView) -> Int32? {
  let len = tok.length()
  if len > 0 && tok[len - 1] == 37 {
    let v = parse_num_v(tok[0:len - 1])
    if v.is_nan() {
      None
    } else {
      Some((clamp_d(v, 0.0, 100.0) / 100.0 * 255.0 + 0.5).to_int())
    }
  } else {
    let v = parse_num_v(tok)
    if v.is_nan() {
      None
    } else {
      Some((clamp_d(v, 0.0, 255.0) + 0.5).to_int())
    }
  }
}

///|
/// Direct cursor-based `rgb(...)`/`rgba(...)` parser (zero intermediate tuples or closures).
fn parse_rgb_fn_span(s : StringView, start : Int32, end : Int32) -> UInt32? {
  let mut i = start
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s0 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let r = match parse_rgb_channel_v(s[s0:i]) {
    Some(v) => v
    None => return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s1 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let g = match parse_rgb_channel_v(s[s1:i]) {
    Some(v) => v
    None => return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s2 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let b = match parse_rgb_channel_v(s[s2:i]) {
    Some(v) => v
    None => return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return Some(
      (r.reinterpret_as_uint() << 24) |
      (g.reinterpret_as_uint() << 16) |
      (b.reinterpret_as_uint() << 8) |
      0xFFU,
    )
  }
  let s3 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let a = match parse_alpha_channel_v(s[s3:i]) {
    Some(v) => v
    None => return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i < end {
    return None
  }
  Some(
    (r.reinterpret_as_uint() << 24) |
    (g.reinterpret_as_uint() << 16) |
    (b.reinterpret_as_uint() << 8) |
    a.reinterpret_as_uint(),
  )
}

///|
fn hue_to_rgb(p : Double, q : Double, t_in : Double) -> Double {
  let mut t = t_in
  if t < 0.0 {
    t = t + 1.0
  }
  if t > 1.0 {
    t = t - 1.0
  }
  if t < 1.0 / 6.0 {
    p + (q - p) * 6.0 * t
  } else if t < 0.5 {
    q
  } else if t < 2.0 / 3.0 {
    p + (q - p) * (2.0 / 3.0 - t) * 6.0
  } else {
    p
  }
}

///|
fn parse_hsl_fn(lower : StringView) -> UInt32? {
  let inner = match lower.strip_prefix("hsla(") {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(i) => i
        None => return None
      }
    None =>
      match lower.strip_prefix("hsl(") {
        Some(r) =>
          match r.strip_suffix(")") {
            Some(i) => i
            None => return None
          }
        None => return None
      }
  }
  // Same 3-or-4 token split as `split_color_args` (separators `, / space tab`),
  // over views of the input instead of allocated strings.
  let (a0, a1, a2, a3) = match scan_color_args_3_or_4(inner) {
    Some(t) => t
    None => return None
  }
  let h_str = match a0.strip_suffix("deg") {
    Some(x) => x
    None => a0
  }
  let s_str = match a1.strip_suffix("%") {
    Some(x) => x
    None => a1
  }
  let l_str = match a2.strip_suffix("%") {
    Some(x) => x
    None => a2
  }
  let h_deg = parse_num_opt_v(h_str)
  let s_pct = parse_num_opt_v(s_str)
  let l_pct = parse_num_opt_v(l_str)
  if h_deg.is_nan() || s_pct.is_nan() || l_pct.is_nan() {
    return None
  }
  let mut h = h_deg % 360.0 / 360.0
  if h < 0.0 {
    h = h + 1.0
  }
  let s = (s_pct / 100.0).clamp(min=0.0, max=1.0)
  let l = (l_pct / 100.0).clamp(min=0.0, max=1.0)
  let (rf, gf, bf) = if s == 0.0 {
    (l, l, l)
  } else {
    let q = if l < 0.5 { l * (1.0 + s) } else { l + s - l * s }
    let p = 2.0 * l - q
    (
      hue_to_rgb(p, q, h + 1.0 / 3.0),
      hue_to_rgb(p, q, h),
      hue_to_rgb(p, q, h - 1.0 / 3.0),
    )
  }
  let r = (rf * 255.0).round().to_int().clamp(min=0, max=255)
  let g = (gf * 255.0).round().to_int().clamp(min=0, max=255)
  let b = (bf * 255.0).round().to_int().clamp(min=0, max=255)
  match a3 {
    Some(p3) =>
      match parse_alpha_channel_v(p3.trim()) {
        Some(a) => Some(rgba_u32(r, g, b, a~))
        None => None
      }
    None => Some(rgba_u32(r, g, b))
  }
}

///|
#inline
fn parse_angle_rad_n(t : StringView) -> Double {
  let len = t.length()
  if len == 0 {
    return 0.0 / 0.0
  }
  let last = t[len - 1]
  if last >= 48 && last <= 57 {
    return parse_num_v(t) * 0.017453292519943295
  }
  if t == "none" {
    return 0.0
  }
  if last == 103 && len > 3 && t[len - 2] == 101 && t[len - 3] == 100 {
    return parse_num_v(t[0:len - 3]) * 0.017453292519943295
  }
  if last == 100 && len > 3 && t[len - 2] == 97 && t[len - 3] == 114 {
    if len > 4 && t[len - 4] == 103 {
      return parse_num_v(t[0:len - 4]) * 0.015707963267948967
    }
    return parse_num_v(t[0:len - 3])
  }
  if last == 110 &&
    len > 4 &&
    t[len - 2] == 114 &&
    t[len - 3] == 117 &&
    t[len - 4] == 116 {
    return parse_num_v(t[0:len - 4]) * 6.283185307179586
  }
  parse_num_v(t) * 0.017453292519943295
}

///|
#warnings("-unused_value")
fn parse_angle_rad_v(t : StringView) -> Double? {
  let v = parse_angle_rad_n(t)
  if v.is_nan() {
    None
  } else {
    Some(v)
  }
}

///|
#inline
fn parse_unit_or_pct_n(t : StringView, pct_scale : Double) -> Double {
  let len = t.length()
  if len == 0 {
    return 0.0 / 0.0
  }
  let last = t[len - 1]
  if last == 37 {
    return parse_num_v(t[0:len - 1]) * 0.01 * pct_scale
  }
  if last >= 48 && last <= 57 {
    return parse_num_v(t)
  }
  if t == "none" {
    return 0.0
  }
  parse_num_v(t)
}

///|
#warnings("-unused_value")
fn parse_unit_or_pct_v(t : StringView, pct_scale : Double) -> Double? {
  let v = parse_unit_or_pct_n(t, pct_scale)
  if v.is_nan() {
    None
  } else {
    Some(v)
  }
}

///|
fn parse_color_fn_parts_v(
  s : StringView,
  prefix : StringView,
) -> (StringView, StringView, StringView, Int32)? {
  let inner = match s.strip_prefix(prefix) {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(x) => x
        None => return None
      }
    None => return None
  }
  let (p0, p1, p2, p3_opt) = match scan_color_args_3_or_4(inner) {
    Some(t) => t
    None => return None
  }
  let alpha = match p3_opt {
    Some(p3) =>
      match parse_alpha_channel_v(p3) {
        Some(v) => v
        None => return None
      }
    None => 255
  }
  Some((p0, p1, p2, alpha))
}

///|
/// Direct cursor-based `oklch(...)` parser (zero intermediate tuples or closures).
fn parse_oklch_fn_span(s : StringView, start : Int32, end : Int32) -> UInt32? {
  let mut i = start
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s0 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let l = parse_unit_or_pct_n(s[s0:i], 1.0)
  if l.is_nan() {
    return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s1 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let c = parse_unit_or_pct_n(s[s1:i], 0.4)
  if c.is_nan() {
    return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s2 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let h_rad = parse_angle_rad_n(s[s2:i])
  if h_rad.is_nan() {
    return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  let alpha = if i >= end {
    255
  } else {
    let s3 = i
    while i < end && !is_color_sep(s[i]) {
      i = i + 1
    }
    let a = match parse_alpha_channel_v(s[s3:i]) {
      Some(v) => v
      None => return None
    }
    while i < end && is_color_sep(s[i]) {
      i = i + 1
    }
    if i < end {
      return None
    }
    a
  }
  Some(oklab_to_u32(l, c * @math.cos(h_rad), c * @math.sin(h_rad), alpha))
}

///|
/// Direct cursor-based `oklab(...)` parser (zero intermediate tuples or closures).
fn parse_oklab_fn_span(s : StringView, start : Int32, end : Int32) -> UInt32? {
  let mut i = start
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s0 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let l = parse_unit_or_pct_n(s[s0:i], 1.0)
  if l.is_nan() {
    return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s1 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let a = parse_unit_or_pct_n(s[s1:i], 0.4)
  if a.is_nan() {
    return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  if i >= end {
    return None
  }
  let s2 = i
  while i < end && !is_color_sep(s[i]) {
    i = i + 1
  }
  let b = parse_unit_or_pct_n(s[s2:i], 0.4)
  if b.is_nan() {
    return None
  }
  while i < end && is_color_sep(s[i]) {
    i = i + 1
  }
  let alpha = if i >= end {
    255
  } else {
    let s3 = i
    while i < end && !is_color_sep(s[i]) {
      i = i + 1
    }
    let al = match parse_alpha_channel_v(s[s3:i]) {
      Some(v) => v
      None => return None
    }
    while i < end && is_color_sep(s[i]) {
      i = i + 1
    }
    if i < end {
      return None
    }
    al
  }
  Some(oklab_to_u32(l, a, b, alpha))
}

///|
fn oklab_to_u32(l : Double, a : Double, b : Double, alpha : Int32) -> UInt32 {
  let rgba = oklab_to_rgba({ l, a, b, alpha: alpha.to_double() / 255.0, })
  let r = (clamp01(rgba.r) * 255.0).round().to_int()
  let g = (clamp01(rgba.g) * 255.0).round().to_int()
  let bl = (clamp01(rgba.b) * 255.0).round().to_int()
  rgba_u32(r, g, bl, a=alpha)
}

///|
fn cielab_to_wide(
  l : Double,
  a : Double,
  b : Double,
  alpha : Double,
) -> WideColor {
  let fy = (l + 16.0) / 116.0
  let fx = a / 500.0 + fy
  let fz = fy - b / 200.0
  let eps = 216.0 / 24389.0
  let kappa = 24389.0 / 27.0
  let xr = if fx * fx * fx > eps {
    fx * fx * fx
  } else {
    (116.0 * fx - 16.0) / kappa
  }
  let yr = if l > kappa * eps {
    let t = (l + 16.0) / 116.0
    t * t * t
  } else {
    l / kappa
  }
  let zr = if fz * fz * fz > eps {
    fz * fz * fz
  } else {
    (116.0 * fz - 16.0) / kappa
  }
  let x50 = xr * 0.96422
  let y50 = yr * 1.0
  let z50 = zr * 0.82521
  let d65 = xyz_d50_to_d65_v(x50, y50, z50)
  WideColor::new(XyzD65, d65.x, d65.y, d65.z, alpha~).to_space(ExtendedSrgb)
}

///|
fn lin_to_u8(lin : Double) -> Int32 {
  if lin.is_nan() {
    return -1
  }
  if lin <= 0.0 {
    return 0
  }
  if lin >= 1.0 {
    return 255
  }
  let v = clamp01(linear_to_srgb_ext(lin)) * 255.0
  let f = v - v.floor()
  if (f - 0.5).abs() < 1.0e-6 {
    return -1
  }
  v.round().to_int()
}

///|
fn cielab_to_u32_slow(
  l : Double,
  a : Double,
  b : Double,
  alpha : Int32,
) -> UInt32 {
  cielab_to_wide(l, a, b, alpha.to_double() / 255.0).to_color_clipped().packed
}

///|
fn cielab_to_u32(l : Double, a : Double, b : Double, alpha : Int32) -> UInt32 {
  let fy = (l + 16.0) / 116.0
  let fx = a / 500.0 + fy
  let fz = fy - b / 200.0
  let eps = 216.0 / 24389.0
  let kappa = 24389.0 / 27.0
  let xr = if fx * fx * fx > eps {
    fx * fx * fx
  } else {
    (116.0 * fx - 16.0) / kappa
  }
  let yr = if l > kappa * eps {
    let t = (l + 16.0) / 116.0
    t * t * t
  } else {
    l / kappa
  }
  let zr = if fz * fz * fz > eps {
    fz * fz * fz
  } else {
    (116.0 * fz - 16.0) / kappa
  }
  let x50 = xr * 0.96422
  let y50 = yr * 1.0
  let z50 = zr * 0.82521
  let d65 = xyz_d50_to_d65_v(x50, y50, z50)
  let lin = xyz_d65_to_lin_srgb_v(d65.x, d65.y, d65.z)
  let r = lin_to_u8(lin.x)
  let g = lin_to_u8(lin.y)
  let bl = lin_to_u8(lin.z)
  if r < 0 || g < 0 || bl < 0 {
    return cielab_to_u32_slow(l, a, b, alpha)
  }
  let a_byte = (clamp01(alpha.to_double() / 255.0) * 255.0).round().to_int()
  rgba_u32(r, g, bl, a=a_byte)
}

///|
fn parse_oklch_wide(s : StringView) -> WideColor? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "oklch(") {
    Some(t) => t
    None => return None
  }
  let l = parse_unit_or_pct_n(p0, 1.0)
  let c = parse_unit_or_pct_n(p1, 0.4)
  let h_rad = parse_angle_rad_n(p2)
  if l.is_nan() || c.is_nan() || h_rad.is_nan() {
    return None
  }
  Some(
    WideColor::from_oklab(
      {
        l,
        a: c * @math.cos(h_rad),
        b: c * @math.sin(h_rad),
        alpha: alpha.to_double() / 255.0,
      },
      target=ExtendedSrgb,
    ),
  )
}

///|
fn parse_oklab_wide(s : StringView) -> WideColor? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "oklab(") {
    Some(t) => t
    None => return None
  }
  let l = parse_unit_or_pct_n(p0, 1.0)
  let a = parse_unit_or_pct_n(p1, 0.4)
  let b = parse_unit_or_pct_n(p2, 0.4)
  if l.is_nan() || a.is_nan() || b.is_nan() {
    return None
  }
  Some(
    WideColor::from_oklab(
      { l, a, b, alpha: alpha.to_double() / 255.0, },
      target=ExtendedSrgb,
    ),
  )
}

///|
fn parse_lab_wide(s : StringView) -> WideColor? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "lab(") {
    Some(t) => t
    None => return None
  }
  let l = parse_unit_or_pct_n(p0, 100.0)
  let a = parse_unit_or_pct_n(p1, 125.0)
  let b = parse_unit_or_pct_n(p2, 125.0)
  if l.is_nan() || a.is_nan() || b.is_nan() {
    return None
  }
  Some(cielab_to_wide(l, a, b, alpha.to_double() / 255.0))
}

///|
fn parse_lch_wide(s : StringView) -> WideColor? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "lch(") {
    Some(t) => t
    None => return None
  }
  let l = parse_unit_or_pct_n(p0, 100.0)
  let c = parse_unit_or_pct_n(p1, 150.0)
  let h_rad = parse_angle_rad_n(p2)
  if l.is_nan() || c.is_nan() || h_rad.is_nan() {
    return None
  }
  Some(
    cielab_to_wide(
      l,
      c * @math.cos(h_rad),
      c * @math.sin(h_rad),
      alpha.to_double() / 255.0,
    ),
  )
}

///|
fn parse_lab_fn(s : StringView) -> UInt32? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "lab(") {
    Some(t) => t
    None => return None
  }
  let l = parse_unit_or_pct_n(p0, 100.0)
  let a = parse_unit_or_pct_n(p1, 125.0)
  let b = parse_unit_or_pct_n(p2, 125.0)
  if l.is_nan() || a.is_nan() || b.is_nan() {
    return None
  }
  Some(cielab_to_u32(l, a, b, alpha))
}

///|
fn parse_lch_fn(s : StringView) -> UInt32? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "lch(") {
    Some(t) => t
    None => return None
  }
  let l = parse_unit_or_pct_n(p0, 100.0)
  let c = parse_unit_or_pct_n(p1, 150.0)
  let h_rad = parse_angle_rad_n(p2)
  if l.is_nan() || c.is_nan() || h_rad.is_nan() {
    return None
  }
  Some(cielab_to_u32(l, c * @math.cos(h_rad), c * @math.sin(h_rad), alpha))
}

///|
fn parse_hwb_fn(s : StringView) -> UInt32? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, "hwb(") {
    Some(t) => t
    None => return None
  }
  let h_rad = parse_angle_rad_n(p0)
  if h_rad.is_nan() {
    return None
  }
  let h_deg = (h_rad * 180.0 / 3.141592653589793 % 360.0 + 360.0) % 360.0
  let w_raw = parse_unit_or_pct_n(p1, 1.0)
  let bl_raw = parse_unit_or_pct_n(p2, 1.0)
  if w_raw.is_nan() || bl_raw.is_nan() {
    return None
  }
  let w = clamp01(w_raw)
  let bl = clamp01(bl_raw)
  if w + bl >= 1.0 {
    let gray = (w / (w + bl) * 255.0).round().to_int()
    return Some(rgba_u32(gray, gray, gray, a=alpha))
  }
  let h = h_deg / 360.0
  let r0 = hue_to_rgb(0.0, 1.0, h + 1.0 / 3.0)
  let g0 = hue_to_rgb(0.0, 1.0, h)
  let b0 = hue_to_rgb(0.0, 1.0, h - 1.0 / 3.0)
  let scale = 1.0 - w - bl
  let r = ((r0 * scale + w) * 255.0).round().to_int()
  let g = ((g0 * scale + w) * 255.0).round().to_int()
  let b = ((b0 * scale + w) * 255.0).round().to_int()
  Some(rgba_u32(r, g, b, a=alpha))
}

///|
fn split_top_level_commas(s : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  let mut depth = 0
  for ch in s {
    if ch == '(' {
      depth = depth + 1
      buf.write_char(ch)
    } else if ch == ')' {
      if depth > 0 {
        depth = depth - 1
      }
      buf.write_char(ch)
    } else if ch == ',' && depth == 0 {
      out.push(buf.to_string().trim().to_owned())
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  let last = buf.to_string().trim().to_owned()
  if last.length() > 0 {
    out.push(last)
  }
  out
}

///|
fn parse_mix_item(s : String) -> (UInt32, Double?)? {
  let t = s.trim().to_owned()
  let mut depth = 0
  let mut last_ws = -1
  let chars = t.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    let ch = chars[i]
    if ch == '(' {
      depth = depth + 1
    } else if ch == ')' && depth > 0 {
      depth = depth - 1
    } else if (ch == ' ' || ch == '\t') && depth == 0 {
      last_ws = i
    }
  }
  if last_ws > 0 {
    let left = t.clamped_view(end=last_ws).to_owned().trim().to_owned()
    let right = t.clamped_view(start=last_ws + 1).to_owned().trim().to_owned()
    match right.strip_suffix("%") {
      Some(p) =>
        match (parse_css_color(left), parse_double_opt_c(p.to_owned())) {
          (Some(c), Some(pct)) => return Some((c, Some(clamp01(pct / 100.0))))
          _ => ()
        }
      None => ()
    }
  }
  parse_css_color(t).map(fn(c) { (c, None) })
}

///|
fn mix_hue_deg(
  h1_in : Double,
  h2_in : Double,
  w2 : Double,
  spec : String,
) -> Double {
  let mut h1 = wrap_deg(h1_in)
  let mut h2 = wrap_deg(h2_in)
  let diff = h2 - h1
  if spec.contains("longer") {
    if diff > 0.0 && diff < 180.0 {
      h1 = h1 + 360.0
    } else if diff > -180.0 && diff <= 0.0 {
      h2 = h2 + 360.0
    }
  } else if spec.contains("increasing") {
    if h2 < h1 {
      h2 = h2 + 360.0
    }
  } else if spec.contains("decreasing") {
    if h1 < h2 {
      h1 = h1 + 360.0
    }
  } else if diff > 180.0 {
    h1 = h1 + 360.0
  } else if diff < -180.0 {
    h2 = h2 + 360.0
  }
  wrap_deg(h1 + (h2 - h1) * w2)
}

///|
fn parse_color_mix_wide(s : String) -> WideColor? {
  let inner = match s.strip_prefix("color-mix(") {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(x) => x.to_owned()
        None => return None
      }
    None => return None
  }
  let args = split_top_level_commas(inner)
  if args.length() != 3 || !args[0].has_prefix("in ") {
    return None
  }
  let (c1, p1_opt) = match parse_mix_item(args[1]) {
    Some(v) => v
    None => return None
  }
  let (c2, p2_opt) = match parse_mix_item(args[2]) {
    Some(v) => v
    None => return None
  }
  let (w1, w2, alpha_mult) = match (p1_opt, p2_opt) {
    (None, None) => (0.5, 0.5, 1.0)
    (Some(p1), None) => (p1, 1.0 - p1, 1.0)
    (None, Some(p2)) => (1.0 - p2, p2, 1.0)
    (Some(p1), Some(p2)) => {
      let sum = p1 + p2
      if sum <= 0.0 {
        return None
      } else if sum < 1.0 {
        (p1 / sum, p2 / sum, sum)
      } else {
        (p1 / sum, p2 / sum, 1.0)
      }
    }
  }
  let spec = args[0]
  let r1 = Rgba::from_packed(c1)
  let r2 = Rgba::from_packed(c2)
  let al = r1.a * w1 + r2.a * w2
  if al <= 0.0001 {
    return Some(WideColor::new(Srgb, 0.0, 0.0, 0.0, alpha=0.0))
  }
  let out_a = clamp01(al * alpha_mult)
  let p1 = r1.a * w1 / al
  let p2 = r2.a * w2 / al
  if spec.contains("oklch") {
    let o1 = r1.to_oklch()
    let o2 = r2.to_oklch()
    let h = if o1.c < COLOR_ACHROMATIC {
      o2.h
    } else if o2.c < COLOR_ACHROMATIC {
      o1.h
    } else {
      mix_hue_deg(o1.h, o2.h, w2, spec)
    }
    return Some(
      WideColor::from_oklch(
        { l: o1.l * p1 + o2.l * p2, c: o1.c * p1 + o2.c * p2, h, a: out_a, },
        target=ExtendedSrgb,
      ),
    )
  }
  if spec.contains("oklab") {
    let o1 = r1.to_oklab()
    let o2 = r2.to_oklab()
    return Some(
      WideColor::from_oklab(
        {
          l: o1.l * p1 + o2.l * p2,
          a: o1.a * p1 + o2.a * p2,
          b: o1.b * p1 + o2.b * p2,
          alpha: out_a,
        },
        target=ExtendedSrgb,
      ),
    )
  }
  if spec.contains("hsl") {
    let h1 = r1.to_hsl()
    let h2 = r2.to_hsl()
    let h = if h1.s < COLOR_EPS {
      h2.h
    } else if h2.s < COLOR_EPS {
      h1.h
    } else {
      mix_hue_deg(h1.h, h2.h, w2, spec)
    }
    return Some(
      WideColor::from_rgba(
        hsl_to_rgba({
          h,
          s: h1.s * p1 + h2.s * p2,
          l: h1.l * p1 + h2.l * p2,
          a: out_a,
        }),
      ),
    )
  }
  if spec.contains("lch") {
    let l1 = r1.to_lch()
    let l2 = r2.to_lch()
    let h = if l1.c < 1.0e-3 {
      l2.h
    } else if l2.c < 1.0e-3 {
      l1.h
    } else {
      mix_hue_deg(l1.h, l2.h, w2, spec)
    }
    let rad = wrap_deg(h) * @math.PI / 180.0
    let c = l1.c * p1 + l2.c * p2
    return Some(
      cielab_to_wide(
        l1.l * p1 + l2.l * p2,
        c * @math.cos(rad),
        c * @math.sin(rad),
        out_a,
      ),
    )
  }
  if spec.contains("lab") {
    let l1 = r1.to_lab()
    let l2 = r2.to_lab()
    return Some(
      cielab_to_wide(
        l1.l * p1 + l2.l * p2,
        l1.a * p1 + l2.a * p2,
        l1.b * p1 + l2.b * p2,
        out_a,
      ),
    )
  }
  if spec.contains("srgb-linear") {
    let r = linear_to_srgb(
      srgb_to_linear(r1.r) * p1 + srgb_to_linear(r2.r) * p2,
    )
    let g = linear_to_srgb(
      srgb_to_linear(r1.g) * p1 + srgb_to_linear(r2.g) * p2,
    )
    let b = linear_to_srgb(
      srgb_to_linear(r1.b) * p1 + srgb_to_linear(r2.b) * p2,
    )
    return Some(WideColor::new(Srgb, r, g, b, alpha=out_a))
  }
  Some(
    WideColor::new(
      Srgb,
      r1.r * p1 + r2.r * p2,
      r1.g * p1 + r2.g * p2,
      r1.b * p1 + r2.b * p2,
      alpha=out_a,
    ),
  )
}

///|
fn parse_color_mix_fn(s : String) -> UInt32? {
  parse_color_mix_wide(s).map(fn(w) { w.to_color_clipped().packed })
}

///|
let named_css_colors : ReadOnlyArray[(String, UInt32)] = [
  ("aliceblue", 0xF0F8FFFFU),
  ("antiquewhite", 0xFAEBD7FFU),
  ("aqua", 0x00FFFFFFU),
  ("aquamarine", 0x7FFFD4FFU),
  ("azure", 0xF0FFFFFFU),
  ("beige", 0xF5F5DCFFU),
  ("bisque", 0xFFE4C4FFU),
  ("black", 0x000000FFU),
  ("blanchedalmond", 0xFFEBCDFFU),
  ("blue", 0x0000FFFFU),
  ("blueviolet", 0x8A2BE2FFU),
  ("brown", 0xA52A2AFFU),
  ("burlywood", 0xDEB887FFU),
  ("cadetblue", 0x5F9EA0FFU),
  ("chartreuse", 0x7FFF00FFU),
  ("chocolate", 0xD2691EFFU),
  ("coral", 0xFF7F50FFU),
  ("cornflowerblue", 0x6495EDFFU),
  ("cornsilk", 0xFFF8DCFFU),
  ("crimson", 0xDC143CFFU),
  ("cyan", 0x00FFFFFFU),
  ("darkblue", 0x00008BFFU),
  ("darkcyan", 0x008B8BFFU),
  ("darkgoldenrod", 0xB8860BFFU),
  ("darkgray", 0xA9A9A9FFU),
  ("darkgreen", 0x006400FFU),
  ("darkgrey", 0xA9A9A9FFU),
  ("darkkhaki", 0xBDB76BFFU),
  ("darkmagenta", 0x8B008BFFU),
  ("darkolivegreen", 0x556B2FFFU),
  ("darkorange", 0xFF8C00FFU),
  ("darkorchid", 0x9932CCFFU),
  ("darkred", 0x8B0000FFU),
  ("darksalmon", 0xE9967AFFU),
  ("darkseagreen", 0x8FBC8FFFU),
  ("darkslateblue", 0x483D8BFFU),
  ("darkslategray", 0x2F4F4FFFU),
  ("darkslategrey", 0x2F4F4FFFU),
  ("darkturquoise", 0x00CED1FFU),
  ("darkviolet", 0x9400D3FFU),
  ("deeppink", 0xFF1493FFU),
  ("deepskyblue", 0x00BFFFFFU),
  ("dimgray", 0x696969FFU),
  ("dimgrey", 0x696969FFU),
  ("dodgerblue", 0x1E90FFFFU),
  ("firebrick", 0xB22222FFU),
  ("floralwhite", 0xFFFAF0FFU),
  ("forestgreen", 0x228B22FFU),
  ("fuchsia", 0xFF00FFFFU),
  ("gainsboro", 0xDCDCDCFFU),
  ("ghostwhite", 0xF8F8FFFFU),
  ("gold", 0xFFD700FFU),
  ("goldenrod", 0xDAA520FFU),
  ("gray", 0x808080FFU),
  ("green", 0x008000FFU),
  ("greenyellow", 0xADFF2FFFU),
  ("grey", 0x808080FFU),
  ("honeydew", 0xF0FFF0FFU),
  ("hotpink", 0xFF69B4FFU),
  ("indianred", 0xCD5C5CFFU),
  ("indigo", 0x4B0082FFU),
  ("ivory", 0xFFFFF0FFU),
  ("khaki", 0xF0E68CFFU),
  ("lavender", 0xE6E6FAFFU),
  ("lavenderblush", 0xFFF0F5FFU),
  ("lawngreen", 0x7CFC00FFU),
  ("lemonchiffon", 0xFFFACDFFU),
  ("lightblue", 0xADD8E6FFU),
  ("lightcoral", 0xF08080FFU),
  ("lightcyan", 0xE0FFFFFFU),
  ("lightgoldenrodyellow", 0xFAFAD2FFU),
  ("lightgray", 0xD3D3D3FFU),
  ("lightgreen", 0x90EE90FFU),
  ("lightgrey", 0xD3D3D3FFU),
  ("lightpink", 0xFFB6C1FFU),
  ("lightsalmon", 0xFFA07AFFU),
  ("lightseagreen", 0x20B2AAFFU),
  ("lightskyblue", 0x87CEFAFFU),
  ("lightslategray", 0x778899FFU),
  ("lightslategrey", 0x778899FFU),
  ("lightsteelblue", 0xB0C4DEFFU),
  ("lightyellow", 0xFFFFE0FFU),
  ("lime", 0x00FF00FFU),
  ("limegreen", 0x32CD32FFU),
  ("linen", 0xFAF0E6FFU),
  ("magenta", 0xFF00FFFFU),
  ("maroon", 0x800000FFU),
  ("mediumaquamarine", 0x66CDAAFFU),
  ("mediumblue", 0x0000CDFFU),
  ("mediumorchid", 0xBA55D3FFU),
  ("mediumpurple", 0x9370DBFFU),
  ("mediumseagreen", 0x3CB371FFU),
  ("mediumslateblue", 0x7B68EEFFU),
  ("mediumspringgreen", 0x00FA9AFFU),
  ("mediumturquoise", 0x48D1CCFFU),
  ("mediumvioletred", 0xC71585FFU),
  ("midnightblue", 0x191970FFU),
  ("mintcream", 0xF5FFFAFFU),
  ("mistyrose", 0xFFE4E1FFU),
  ("moccasin", 0xFFE4B5FFU),
  ("navajowhite", 0xFFDEADFFU),
  ("navy", 0x000080FFU),
  ("oldlace", 0xFDF5E6FFU),
  ("olive", 0x808000FFU),
  ("olivedrab", 0x6B8E23FFU),
  ("orange", 0xFFA500FFU),
  ("orangered", 0xFF4500FFU),
  ("orchid", 0xDA70D6FFU),
  ("palegoldenrod", 0xEEE8AAFFU),
  ("palegreen", 0x98FB98FFU),
  ("paleturquoise", 0xAFEEEEFFU),
  ("palevioletred", 0xDB7093FFU),
  ("papayawhip", 0xFFEFD5FFU),
  ("peachpuff", 0xFFDAB9FFU),
  ("peru", 0xCD853FFFU),
  ("pink", 0xFFC0CBFFU),
  ("plum", 0xDDA0DDFFU),
  ("powderblue", 0xB0E0E6FFU),
  ("purple", 0x800080FFU),
  ("rebeccapurple", 0x663399FFU),
  ("red", 0xFF0000FFU),
  ("rosybrown", 0xBC8F8FFFU),
  ("royalblue", 0x4169E1FFU),
  ("saddlebrown", 0x8B4513FFU),
  ("salmon", 0xFA8072FFU),
  ("sandybrown", 0xF4A460FFU),
  ("seagreen", 0x2E8B57FFU),
  ("seashell", 0xFFF5EEFFU),
  ("sienna", 0xA0522DFFU),
  ("silver", 0xC0C0C0FFU),
  ("skyblue", 0x87CEEBFFU),
  ("slateblue", 0x6A5ACDFFU),
  ("slategray", 0x708090FFU),
  ("slategrey", 0x708090FFU),
  ("snow", 0xFFFAFAFFU),
  ("springgreen", 0x00FF7FFFU),
  ("steelblue", 0x4682B4FFU),
  ("tan", 0xD2B48CFFU),
  ("teal", 0x008080FFU),
  ("thistle", 0xD8BFD8FFU),
  ("tomato", 0xFF6347FFU),
  ("transparent", 0x00000000U),
  ("turquoise", 0x40E0D0FFU),
  ("violet", 0xEE82EEFFU),
  ("wheat", 0xF5DEB3FFU),
  ("white", 0xFFFFFFFFU),
  ("whitesmoke", 0xF5F5F5FFU),
  ("yellow", 0xFFFF00FFU),
  ("yellowgreen", 0x9ACD32FFU),
]

///|
fn ascii_lower_u16(c : UInt16) -> UInt16 {
  if c >= 65 && c <= 90 {
    c + 32
  } else {
    c
  }
}

///|
fn str_cmp_lex_ci(a : StringView, b : String) -> Int32 {
  let la = a.length()
  let lb = b.length()
  let n = if la < lb { la } else { lb }
  for i in 0..<n {
    let ca = ascii_lower_u16(a[i])
    let cb = b.unsafe_get(i)
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if la < lb {
    -1
  } else if la > lb {
    1
  } else {
    0
  }
}

///|
/// First-letter index table (`'a'..'z'`) narrowing binary search over `named_css_colors`
/// from 148 entries (~7.2 probes) to ~5 entries (~2.3 probes).
let named_bucket_bounds : FixedArray[(Int32, Int32)] = FixedArray::makei(26, fn(
  letter_idx,
) {
  let target = (97 + letter_idx).to_uint16()
  let mut start = -1
  let mut end = -1
  for i in 0..<named_css_colors.length() {
    if named_css_colors[i].0.unsafe_get(0) == target {
      if start < 0 {
        start = i
      }
      end = i
    }
  }
  (start, end)
})

///|
fn parse_named_css_color_v(s : StringView) -> UInt32? {
  if s.length() == 0 {
    return None
  }
  let c0 = ascii_lower_u16(s[0])
  if c0 < 97 || c0 > 122 {
    return None
  }
  let (lo0, hi0) = named_bucket_bounds[(c0 - 97).to_int()]
  let mut lo = lo0
  let mut hi = hi0
  if lo < 0 {
    return None
  }
  while lo <= hi {
    let mid = lo + (hi - lo) / 2
    let entry = named_css_colors[mid]
    let c = str_cmp_lex_ci(s, entry.0)
    if c == 0 {
      return Some(entry.1)
    } else if c < 0 {
      hi = mid - 1
    } else {
      lo = mid + 1
    }
  }
  None
}

///|
fn view_has_upper(v : StringView) -> Bool {
  for i in 0..<v.length() {
    let c = v[i]
    if c >= 65 && c <= 90 {
      return true
    }
  }
  false
}

///|
fn view_find_lparen(v : StringView) -> Int32 {
  for i in 0..<v.length() {
    if v[i] == 40 {
      return i
    }
  }
  -1
}

///|
fn view_has_from_after_lparen(v : StringView, lparen : Int32) -> Bool {
  let len = v.length()
  let mut i = lparen + 1
  while i < len && (v[i] == 32 || v[i] == 9) {
    i = i + 1
  }
  if i + 4 < len &&
    v[i] == 102 &&
    v[i + 1] == 114 &&
    v[i + 2] == 111 &&
    v[i + 3] == 109 &&
    (v[i + 4] == 32 || v[i + 4] == 9) {
    return true
  }
  false
}

///|
fn needs_lower(v : StringView) -> Bool {
  for i in 0..<v.length() {
    let c = v[i]
    if (c >= 65 && c <= 90) || c >= 128 {
      return true
    }
  }
  false
}

///|
/// Split CSS color-function arguments on `, / space tab` (empty tokens
/// skipped) into views of `inner`.
#warnings("-unused_value")
fn color_arg_tokens(inner : StringView) -> Array[StringView] {
  let out : Array[StringView] = []
  let len = inner.length()
  let mut i = 0
  while i < len {
    while i < len && is_color_sep(inner[i]) {
      i = i + 1
    }
    if i >= len {
      break
    }
    let start = i
    while i < len && !is_color_sep(inner[i]) {
      i = i + 1
    }
    out.push(inner[start:i])
  }
  out
}

///|
fn parse_color_space_fn(s : StringView) -> WideColor? {
  let inner = match s.strip_prefix("color(") {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(x) => x
        None => return None
      }
    None => return None
  }
  let len = inner.length()
  let mut i = 0
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s0 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let space : ColorSpace = match inner[s0:i] {
    "srgb" => Srgb
    "srgb-linear" => LinearSrgb
    "display-p3" => DisplayP3
    "display-p3-linear" => LinearDisplayP3
    "a98-rgb" => A98Rgb
    "prophoto-rgb" => ProPhotoRgb
    "rec2020" => Rec2020
    "xyz" | "xyz-d65" => XyzD65
    "xyz-d50" => XyzD50
    _ => return None
  }
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s1 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let c0 = parse_unit_or_pct_n(inner[s1:i], 1.0)
  if c0.is_nan() {
    return None
  }
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s2 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let c1 = parse_unit_or_pct_n(inner[s2:i], 1.0)
  if c1.is_nan() {
    return None
  }
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  if i >= len {
    return None
  }
  let s3 = i
  while i < len && !is_color_sep(inner[i]) {
    i = i + 1
  }
  let c2 = parse_unit_or_pct_n(inner[s3:i], 1.0)
  if c2.is_nan() {
    return None
  }
  while i < len && is_color_sep(inner[i]) {
    i = i + 1
  }
  let alpha = if i >= len {
    1.0
  } else {
    let s4 = i
    while i < len && !is_color_sep(inner[i]) {
      i = i + 1
    }
    let a = match parse_alpha_channel_v(inner[s4:i]) {
      Some(v) => v.to_double() / 255.0
      None => return None
    }
    while i < len && is_color_sep(inner[i]) {
      i = i + 1
    }
    if i < len {
      return None
    }
    a
  }
  Some(WideColor::new(space, c0, c1, c2, alpha~))
}

///|
/// Parse any CSS Color 4/5 string into a `WideColor`, preserving wide-gamut coordinates
/// for `color(...)`, `oklch(...)`, `oklab(...)`, `lab(...)`, `lch(...)`, `color-mix(...)`,
/// and CSS Color 5 Relative Color Syntax (`from <color>`).
pub fn WideColor::parse(s : StringView) -> WideColor? {
  let tv = s.trim()
  if tv.length() == 0 {
    return None
  }
  let lv : StringView = if needs_lower(tv) {
    tv.to_owned().to_lower()
  } else {
    tv
  }
  if lv.contains("(from ") || lv.contains("(from\t") {
    match parse_relative_color(lv.to_owned()) {
      Some(w) => return Some(w)
      None => ()
    }
  }
  if lv.has_prefix("color(") {
    return parse_color_space_fn(lv)
  }
  if lv.has_prefix("oklch(") {
    return parse_oklch_wide(lv)
  }
  if lv.has_prefix("oklab(") {
    return parse_oklab_wide(lv)
  }
  if lv.has_prefix("lab(") {
    return parse_lab_wide(lv)
  }
  if lv.has_prefix("lch(") {
    return parse_lch_wide(lv)
  }
  if lv.has_prefix("color-mix(") {
    return parse_color_mix_wide(lv.to_owned())
  }
  parse_css_color(s).map(fn(u) { WideColor::from_color(Color::from_packed(u)) })
}

///|
/// Zero-allocation, zero-Option-tuple `#rgb`/`#rgba`/`#rrggbb`/`#rrggbbaa` parser.
fn parse_hex_view(raw : StringView) -> UInt32? {
  let raw_len = raw.length()
  let off = if raw_len > 0 && raw[0] == 35 { 1 } else { 0 }
  let len = raw_len - off
  if len == 6 {
    let r0 = hex_nibble_i(raw[off].to_int())
    let r1 = hex_nibble_i(raw[off + 1].to_int())
    let g0 = hex_nibble_i(raw[off + 2].to_int())
    let g1 = hex_nibble_i(raw[off + 3].to_int())
    let b0 = hex_nibble_i(raw[off + 4].to_int())
    let b1 = hex_nibble_i(raw[off + 5].to_int())
    if (r0 | r1 | g0 | g1 | b0 | b1) < 0 {
      return None
    }
    return Some(
      (((r0 << 4) | r1).reinterpret_as_uint() << 24) |
      (((g0 << 4) | g1).reinterpret_as_uint() << 16) |
      (((b0 << 4) | b1).reinterpret_as_uint() << 8) |
      0xFFU,
    )
  }
  if len == 8 {
    let r0 = hex_nibble_i(raw[off].to_int())
    let r1 = hex_nibble_i(raw[off + 1].to_int())
    let g0 = hex_nibble_i(raw[off + 2].to_int())
    let g1 = hex_nibble_i(raw[off + 3].to_int())
    let b0 = hex_nibble_i(raw[off + 4].to_int())
    let b1 = hex_nibble_i(raw[off + 5].to_int())
    let a0 = hex_nibble_i(raw[off + 6].to_int())
    let a1 = hex_nibble_i(raw[off + 7].to_int())
    if (r0 | r1 | g0 | g1 | b0 | b1 | a0 | a1) < 0 {
      return None
    }
    return Some(
      (((r0 << 4) | r1).reinterpret_as_uint() << 24) |
      (((g0 << 4) | g1).reinterpret_as_uint() << 16) |
      (((b0 << 4) | b1).reinterpret_as_uint() << 8) |
      ((a0 << 4) | a1).reinterpret_as_uint(),
    )
  }
  if len == 3 {
    let r = hex_nibble_i(raw[off].to_int())
    let g = hex_nibble_i(raw[off + 1].to_int())
    let b = hex_nibble_i(raw[off + 2].to_int())
    if (r | g | b) < 0 {
      return None
    }
    return Some(
      (((r << 4) | r).reinterpret_as_uint() << 24) |
      (((g << 4) | g).reinterpret_as_uint() << 16) |
      (((b << 4) | b).reinterpret_as_uint() << 8) |
      0xFFU,
    )
  }
  if len == 4 {
    let r = hex_nibble_i(raw[off].to_int())
    let g = hex_nibble_i(raw[off + 1].to_int())
    let b = hex_nibble_i(raw[off + 2].to_int())
    let a = hex_nibble_i(raw[off + 3].to_int())
    if (r | g | b | a) < 0 {
      return None
    }
    return Some(
      (((r << 4) | r).reinterpret_as_uint() << 24) |
      (((g << 4) | g).reinterpret_as_uint() << 16) |
      (((b << 4) | b).reinterpret_as_uint() << 8) |
      ((a << 4) | a).reinterpret_as_uint(),
    )
  }
  None
}

///|
/// Parse a CSS Color 4/5 string (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`,
/// `rgb(...)`, `rgba(...)`, `hsl(...)`, `hsla(...)`, `oklch(...)`, `oklab(...)`,
/// `lab(...)`, `lch(...)`, `hwb(...)`, `color(...)`, `color-mix(...)`,
/// Relative Color Syntax `from <color>`, and CSS named colors) into packed `0xRRGGBBAA`.
pub fn parse_css_color(s : StringView) -> UInt32? {
  let tv = s.trim()
  let len = tv.length()
  if len == 0 {
    return None
  }
  // Zero-allocation fast path for `#...` hex colors.
  if tv[0] == '#' {
    return parse_hex_view(tv)
  }
  // Single scan to find '(' (separates named/hex from functional notation).
  let lparen = view_find_lparen(tv)
  if lparen < 0 {
    match parse_named_css_color_v(tv) {
      Some(c) => return Some(c)
      None => ()
    }
    if len == 3 || len == 4 || len == 6 || len == 8 {
      return parse_hex_view(tv)
    }
    return None
  }
  // Zero-allocation fast path when already lowercase ASCII (common case).
  let lv : StringView = if view_has_upper(tv) {
    tv.to_owned().to_lower()
  } else {
    tv
  }
  if view_has_from_after_lparen(lv, lparen) {
    match parse_relative_color(lv.to_owned()) {
      Some(w) => return Some(w.to_color_clipped().packed)
      None => return None
    }
  }
  // O(1) dispatch on function name length + first character (zero prefix/suffix slices).
  if lv[len - 1] != 41 {
    return None
  }
  let c0 = lv[0]
  if c0 == 114 {
    if (lparen == 3 && lv[1] == 103 && lv[2] == 98) ||
      (lparen == 4 && lv[1] == 103 && lv[2] == 98 && lv[3] == 97) {
      return parse_rgb_fn_span(lv, lparen + 1, len - 1)
    }
    return None
  }
  if c0 == 111 {
    if lparen == 5 && lv[1] == 107 && lv[2] == 108 {
      if lv[3] == 99 && lv[4] == 104 {
        return parse_oklch_fn_span(lv, 6, len - 1)
      }
      if lv[3] == 97 && lv[4] == 98 {
        return parse_oklab_fn_span(lv, 6, len - 1)
      }
    }
    return None
  }
  if c0 == 104 {
    if lv.has_prefix("hsla(") || lv.has_prefix("hsl(") {
      return parse_hsl_fn(lv)
    }
    if lv.has_prefix("hwb(") {
      return parse_hwb_fn(lv)
    }
    return None
  }
  if c0 == 108 {
    if lv.has_prefix("lab(") {
      return parse_lab_fn(lv)
    }
    if lv.has_prefix("lch(") {
      return parse_lch_fn(lv)
    }
    return None
  }
  if c0 == 99 {
    if lv.has_prefix("color(") {
      return match parse_color_space_fn(lv) {
        Some(w) => Some(w.to_color_clipped().packed)
        None => None
      }
    }
    if lv.has_prefix("color-mix(") {
      return parse_color_mix_fn(lv.to_owned())
    }
  }
  None
}
