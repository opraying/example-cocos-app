///|
/// Whitebox parity tests for the allocation-free CSS function parsers and the
/// exact 8-bit fast path of `srgb_to_linear`: each is compared against a
/// verbatim copy of the previous implementation (`ref_*`).

///|
fn parity_css_corpus() -> Array[String] {
  let out : Array[String] = []
  let nums = [
    "0", "1", "50", "100", "120.5", "-20", "360", "1e2", ".5", "33.333333", "none",
    "45deg", "1.2rad", "0.25turn", "100grad", "50%", "150%", "-10%", "0.5", "abc",
    "", "50%%", "+3", "7deg%", "1.5E1", "0.0001", "1234567890123456789",
  ]
  let seps = [" ", ", ", ",", "  ", "\t", " / ", "/", " \n ", "\r"]
  let fns = [
    "rgb", "rgba", "hsl", "hsla", "hwb", "lab", "lch", "oklab", "oklch", "color",
    "HSL", "Lab", "LCH", "Hwb", "hsl ", "lab ", "color ",
  ]
  let spaces = [
    "srgb", "srgb-linear", "display-p3", "display-p3-linear", "a98-rgb", "prophoto-rgb",
    "rec2020", "xyz", "xyz-d65", "xyz-d50", "bogus", "SRGB",
  ]
  let mut seed = 0xC0FFEEU
  let next = fn(n : Int32) -> Int32 {
    seed = seed * 1103515245U + 12345U
    ((seed >> 8) % n.reinterpret_as_uint()).reinterpret_as_int()
  }
  for _ in 0..<30000 {
    let f = fns[next(fns.length())]
    let buf = StringBuilder()
    if next(10) == 0 {
      buf.write_string("  ")
    }
    buf.write_string(f)
    buf.write_char('(')
    if f.has_prefix("color") {
      buf.write_string(spaces[next(spaces.length())])
      buf.write_string(seps[next(seps.length())])
    }
    let n = 1 + next(6)
    for k in 0..<n {
      if k > 0 {
        buf.write_string(seps[next(seps.length())])
      }
      buf.write_string(nums[next(nums.length())])
    }
    if next(12) != 0 {
      buf.write_char(')')
    }
    if next(10) == 0 {
      buf.write_string(" ")
    }
    out.push(buf.to_string())
  }
  for
    s in [
      "", " ", "#fff", "#FFFFFF80", "#12345", "red", "RebeccaPurple", "transparent",
      "fff", "color-mix(in oklab, red 40%, blue)", "color-mix(in srgb, #fff, #000 30%)",
      "rgb(from red r g b)", "hsl(from #3b82f6 h s 20%)", "hsl(120 50% 50%)", "hsl(120deg,50%,50%,0.3)",
      "hsla(120 50% 50% / 30%)", "hsl(120 50 50)", "hsl(120 50% 50% / 0.5 / 1)",
      "hsl()", "hsl(", "hsla()", "hsl(1 2)", "hsl(1\n2 3)", "hwb(200 10% 20%)", "hwb(200 60% 60%)",
      "lab(50% 40 -20)", "lch(60% 50 120deg / .5)", "color(display-p3 0.2 0.5 0.9)",
      "color(srgb 1 0 0 / 50%)", "color(xyz 0.2 0.3 0.4 0.5 0.6)", "color(srgb 1 0)",
      "color()", "hsl(120 50% 50% / \n0.5\n)",
    ] {
    out.push(s)
  }
  out
}

///|
/// Parse a CSS Color 4/5 string (`#rgb`, `#rgba`, `#rrggbb`, `#rrggbbaa`,
/// `rgb(...)`, `rgba(...)`, `hsl(...)`, `hsla(...)`, `oklch(...)`, `oklab(...)`,
/// `lab(...)`, `lch(...)`, `hwb(...)`, `color(...)`, `color-mix(...)`,
/// Relative Color Syntax `from <color>`, and CSS named colors) into packed `0xRRGGBBAA`.
fn ref_parse_css_color(s : StringView) -> UInt32? {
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
  let lower = lv.to_owned()
  if c0 == 104 {
    if lower.has_prefix("hsla(") || lower.has_prefix("hsl(") {
      return ref_parse_hsl_fn(lower)
    }
    if lower.has_prefix("hwb(") {
      return ref_parse_hwb_fn(lower)
    }
    return None
  }
  if c0 == 108 {
    if lower.has_prefix("lab(") {
      return ref_parse_lab_fn(lower)
    }
    if lower.has_prefix("lch(") {
      return ref_parse_lch_fn(lower)
    }
    return None
  }
  if c0 == 99 {
    if lower.has_prefix("color(") {
      return ref_parse_color_space_fn(lower).map(fn(w) {
        w.to_color_clipped().packed
      })
    }
    if lower.has_prefix("color-mix(") {
      return parse_color_mix_fn(lower)
    }
  }
  None
}

///|
fn ref_parse_hsl_fn(lower : String) -> UInt32? {
  let inner = match lower.strip_prefix("hsla(") {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(i) => i.to_owned()
        None => return None
      }
    None =>
      match lower.strip_prefix("hsl(") {
        Some(r) =>
          match r.strip_suffix(")") {
            Some(i) => i.to_owned()
            None => return None
          }
        None => return None
      }
  }
  let args = ref_split_color_args(inner)
  if args.length() != 3 && args.length() != 4 {
    return None
  }
  let h_str = match args[0].strip_suffix("deg") {
    Some(x) => x.to_owned()
    None => args[0]
  }
  let s_str = match args[1].strip_suffix("%") {
    Some(x) => x.to_owned()
    None => args[1]
  }
  let l_str = match args[2].strip_suffix("%") {
    Some(x) => x.to_owned()
    None => args[2]
  }
  match
    (
      parse_double_opt_c(h_str),
      parse_double_opt_c(s_str),
      parse_double_opt_c(l_str),
    ) {
    (Some(h_deg), Some(s_pct), Some(l_pct)) => {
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
      if args.length() == 4 {
        ref_parse_alpha_channel(args[3]).map(fn(a) { rgba_u32(r, g, b, a~) })
      } else {
        Some(rgba_u32(r, g, b))
      }
    }
    _ => None
  }
}

///|
fn ref_parse_hwb_fn(s : String) -> UInt32? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "hwb(") {
    Some(t) => t
    None => return None
  }
  let h_rad = match ref_parse_angle_rad(p0) {
    Some(v) => v
    None => return None
  }
  let h_deg = (h_rad * 180.0 / 3.141592653589793 % 360.0 + 360.0) % 360.0
  let w = match ref_parse_unit_or_pct(p1, 1.0) {
    Some(v) => clamp01(v)
    None => return None
  }
  let bl = match ref_parse_unit_or_pct(p2, 1.0) {
    Some(v) => clamp01(v)
    None => return None
  }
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
fn ref_parse_lab_fn(s : String) -> UInt32? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "lab(") {
    Some(t) => t
    None => return None
  }
  let l = match ref_parse_unit_or_pct(p0, 100.0) {
    Some(v) => v
    None => return None
  }
  let a = match ref_parse_unit_or_pct(p1, 125.0) {
    Some(v) => v
    None => return None
  }
  let b = match ref_parse_unit_or_pct(p2, 125.0) {
    Some(v) => v
    None => return None
  }
  Some(cielab_to_u32(l, a, b, alpha))
}

///|
fn ref_parse_lch_fn(s : String) -> UInt32? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "lch(") {
    Some(t) => t
    None => return None
  }
  let l = match ref_parse_unit_or_pct(p0, 100.0) {
    Some(v) => v
    None => return None
  }
  let c = match ref_parse_unit_or_pct(p1, 150.0) {
    Some(v) => v
    None => return None
  }
  let h_rad = match ref_parse_angle_rad(p2) {
    Some(v) => v
    None => return None
  }
  Some(cielab_to_u32(l, c * @math.cos(h_rad), c * @math.sin(h_rad), alpha))
}

///|
fn ref_parse_color_fn_parts(
  s : String,
  prefix : String,
) -> (String, String, String, Int32)? {
  let (p0, p1, p2, alpha) = match parse_color_fn_parts_v(s, prefix) {
    Some(t) => t
    None => return None
  }
  Some((p0.to_owned(), p1.to_owned(), p2.to_owned(), alpha))
}

///|
fn ref_parse_unit_or_pct(s : String, pct_scale : Double) -> Double? {
  parse_unit_or_pct_v(s, pct_scale)
}

///|
fn ref_parse_angle_rad(s : String) -> Double? {
  parse_angle_rad_v(s)
}

///|
fn ref_split_color_args(inner : String) -> Array[String] {
  let out : Array[String] = []
  let cur = StringBuilder()
  for c in inner {
    if c == ',' || c == '/' || c == ' ' || c == '\t' {
      let part = cur.to_string()
      if part.length() > 0 {
        out.push(part)
        cur.reset()
      }
    } else {
      cur.write_char(c)
    }
  }
  let tail = cur.to_string()
  if tail.length() > 0 {
    out.push(tail)
  }
  out
}

///|
fn ref_parse_alpha_channel(tok : String) -> Int32? {
  parse_alpha_channel_v(tok.trim())
}

///|
fn ref_parse_color_space_fn(s : String) -> WideColor? {
  let inner = match s.strip_prefix("color(") {
    Some(r) =>
      match r.strip_suffix(")") {
        Some(x) => x.to_owned()
        None => return None
      }
    None => return None
  }
  let parts = ref_split_color_args(inner)
  if parts.length() != 4 && parts.length() != 5 {
    return None
  }
  let space : ColorSpace = match parts[0] {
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
  let c0 = match ref_parse_unit_or_pct(parts[1], 1.0) {
    Some(v) => v
    None => return None
  }
  let c1 = match ref_parse_unit_or_pct(parts[2], 1.0) {
    Some(v) => v
    None => return None
  }
  let c2 = match ref_parse_unit_or_pct(parts[3], 1.0) {
    Some(v) => v
    None => return None
  }
  let alpha = if parts.length() == 5 {
    match ref_parse_alpha_channel(parts[4]) {
      Some(v) => v.to_double() / 255.0
      None => return None
    }
  } else {
    1.0
  }
  Some(WideColor::new(space, c0, c1, c2, alpha~))
}

///|
fn ref_parse_oklch_wide(s : String) -> WideColor? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "oklch(") {
    Some(t) => t
    None => return None
  }
  let l = match ref_parse_unit_or_pct(p0, 1.0) {
    Some(v) => v
    None => return None
  }
  let c = match ref_parse_unit_or_pct(p1, 0.4) {
    Some(v) => v
    None => return None
  }
  let h_rad = match ref_parse_angle_rad(p2) {
    Some(v) => v
    None => return None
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
fn ref_parse_oklab_wide(s : String) -> WideColor? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "oklab(") {
    Some(t) => t
    None => return None
  }
  let l = match ref_parse_unit_or_pct(p0, 1.0) {
    Some(v) => v
    None => return None
  }
  let a = match ref_parse_unit_or_pct(p1, 0.4) {
    Some(v) => v
    None => return None
  }
  let b = match ref_parse_unit_or_pct(p2, 0.4) {
    Some(v) => v
    None => return None
  }
  Some(
    WideColor::from_oklab(
      { l, a, b, alpha: alpha.to_double() / 255.0, },
      target=ExtendedSrgb,
    ),
  )
}

///|
fn ref_parse_lab_wide(s : String) -> WideColor? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "lab(") {
    Some(t) => t
    None => return None
  }
  let l = match ref_parse_unit_or_pct(p0, 100.0) {
    Some(v) => v
    None => return None
  }
  let a = match ref_parse_unit_or_pct(p1, 125.0) {
    Some(v) => v
    None => return None
  }
  let b = match ref_parse_unit_or_pct(p2, 125.0) {
    Some(v) => v
    None => return None
  }
  Some(cielab_to_wide(l, a, b, alpha.to_double() / 255.0))
}

///|
fn ref_parse_lch_wide(s : String) -> WideColor? {
  let (p0, p1, p2, alpha) = match ref_parse_color_fn_parts(s, "lch(") {
    Some(t) => t
    None => return None
  }
  let l = match ref_parse_unit_or_pct(p0, 100.0) {
    Some(v) => v
    None => return None
  }
  let c = match ref_parse_unit_or_pct(p1, 150.0) {
    Some(v) => v
    None => return None
  }
  let h_rad = match ref_parse_angle_rad(p2) {
    Some(v) => v
    None => return None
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
test "parity: parse_css_color equals the previous parser" {
  for s in parity_css_corpus() {
    assert_eq(parse_css_color(s), ref_parse_css_color(s))
    let lower = s.to_lower()
    assert_eq(parse_css_color(lower), ref_parse_css_color(lower))
  }
}

///|
test "parity: view-based function parsers equal the String-based ones" {
  for s in parity_css_corpus() {
    let t = s.trim().to_owned().to_lower()
    if t.has_prefix("hsl") {
      assert_eq(parse_hsl_fn(t), ref_parse_hsl_fn(t))
    }
    assert_eq(parse_hwb_fn(t), ref_parse_hwb_fn(t))
    assert_eq(parse_lab_fn(t), ref_parse_lab_fn(t))
    assert_eq(parse_lch_fn(t), ref_parse_lch_fn(t))
    assert_eq(
      @debug.to_string(parse_color_space_fn(t)),
      @debug.to_string(ref_parse_color_space_fn(t)),
    )
    assert_eq(
      @debug.to_string(parse_oklch_wide(t)),
      @debug.to_string(ref_parse_oklch_wide(t)),
    )
    assert_eq(
      @debug.to_string(parse_oklab_wide(t)),
      @debug.to_string(ref_parse_oklab_wide(t)),
    )
    assert_eq(
      @debug.to_string(parse_lab_wide(t)),
      @debug.to_string(ref_parse_lab_wide(t)),
    )
    assert_eq(
      @debug.to_string(parse_lch_wide(t)),
      @debug.to_string(ref_parse_lch_wide(t)),
    )
    // Token split: views vs allocated strings.
    let inner = t[:]
    let got = color_arg_tokens(inner).map(v => v.to_owned())
    assert_eq(got, ref_split_color_args(t))
  }
}

///|
fn same_bits(a : Double, b : Double) -> Bool {
  a.reinterpret_as_uint64() == b.reinterpret_as_uint64() ||
  (a.is_nan() && b.is_nan())
}

///|
test "parity: srgb_to_linear 8-bit fast path is bit-identical to the formula" {
  for k in 0..<256 {
    let v = k.to_double() / 255.0
    assert_true(same_bits(srgb_to_linear(v), srgb_to_linear_formula(v)))
    // Neighbours one ulp away miss the table and still match.
    let bits = v.reinterpret_as_uint64()
    for d in [bits + 1UL, bits - 1UL] {
      let w = d.reinterpret_as_double()
      assert_true(same_bits(srgb_to_linear(w), srgb_to_linear_formula(w)))
    }
  }
  for i in 0..<200000 {
    let x = (i.to_double() - 40000.0) / 100000.0
    assert_true(same_bits(srgb_to_linear(x), srgb_to_linear_formula(x)))
  }
  for
    x in [
      0.0,
      -0.0,
      1.0,
      -1.0,
      1.0e-300,
      5.0e-324,
      0.04045,
      255.0,
      1.0 / 0.0,
      -1.0 / 0.0,
      0.0 / 0.0,
    ] {
    assert_true(same_bits(srgb_to_linear(x), srgb_to_linear_formula(x)))
  }
  // Colors converted from 8-bit channels hit the table.
  let c = Color::rgb(r=17, g=128, b=254).to_rgba()
  assert_true(same_bits(srgb_to_linear(c.g), srgb_u8_to_linear_lut[128]))
}
