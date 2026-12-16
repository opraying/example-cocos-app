///| Golden vectors, CSS Color 4/5 I/O validation, NaN/Inf hardening, JSON,
/// and cross-target (native + js) snapshot tests for `Colors`.

///|
test "WideColor::parse preserves wide-gamut coordinates for oklch/oklab/lab/lch/color()" {
  let ok = @Colors.WideColor::parse("oklch(0.75 0.32 145)").unwrap()
  assert_eq(ok.space, @Colors.ExtendedSrgb)
  // Out of sRGB gamut (negative red or >1 green) preserved without clipping!
  assert_eq(ok.to_space(@Colors.Srgb).in_gamut(), false)
  let ok_rt = ok.to_oklch()
  assert_true((ok_rt.l - 75.0).abs() < 1.0e-3)
  assert_true((ok_rt.c - 0.32).abs() < 1.0e-3)
  assert_true((ok_rt.h - 145.0).abs() < 1.0e-2)

  let rec = @Colors.WideColor::parse("color(rec2020 0.8 0.2 0.1 / 75%)").unwrap()
  assert_eq(rec.space, @Colors.Rec2020)
  assert_true((rec.alpha - 0.75).abs() < 0.01)
  inspect(rec.to_css(), content="color(rec2020 0.8 0.2 0.1 / 0.749)")
}

///|
test "CSS Color 5 Relative Color Syntax and calc() expressions" {
  // Channel pass-through & alpha override
  let r1 = @Colors.Color::parse("rgb(from #ff8000 r g b / 50%)").unwrap()
  inspect(r1.to_hex(), content="#FF800080")

  // Channel swap & calc arithmetic
  let r2 = @Colors.Color::parse(
    "rgb(from rgb(100 150 200) calc(r + 50) calc(g * 0.5) b)",
  ).unwrap()
  inspect(r2.to_hex(), content="#964BC8")

  // OKLCH relative lightness & hue rotation with calc()
  let base = @Colors.Color::parse("#3b82f6").unwrap()
  let lighter = @Colors.Color::parse("oklch(from #3b82f6 calc(l + 0.15) c h)").unwrap()
  assert_true(
    lighter.to_rgba().to_oklch().l > base.to_rgba().to_oklch().l + 10.0,
  )

  let rotated = @Colors.WideColor::parse(
    "oklch(from #3b82f6 l c calc(h + 180))",
  ).unwrap()
  let dh = (
      (rotated.to_oklch().h - base.to_rgba().to_oklch().h) % 360.0 + 360.0
    ) %
    360.0
  assert_true((dh - 180.0).abs() < 0.1)

  // HSL & HWB & Lab & LCH relative
  let hsl_rel = @Colors.Color::parse("hsl(from #ff0000 calc(h + 120) s l)").unwrap()
  inspect(hsl_rel.to_hex(), content="#00FF00")
  let hwb_rel = @Colors.Color::parse("hwb(from red calc(h + 240) w b)").unwrap()
  inspect(hwb_rel.to_hex(), content="#0000FF")
  assert_true(
    @Colors.Color::parse("oklab(from #3b82f6 calc(l + 0.1) a b)") is Some(_),
  )
  assert_true(
    @Colors.Color::parse("lab(from #3b82f6 calc(l + 10) a b)") is Some(_),
  )
  assert_true(
    @Colors.Color::parse("lch(from #3b82f6 l c calc(h + 60))") is Some(_),
  )

  // Wide color(from ... display-p3 ...)
  let p3_rel = @Colors.WideColor::parse(
    "color(from color(display-p3 1 0.5 0) display-p3 r calc(g * 0.5) b)",
  ).unwrap()
  assert_eq(p3_rel.space, @Colors.DisplayP3)
  assert_true((p3_rel.c1 - 0.25).abs() < 1.0e-5)

  // light-dark()
  let ld_light = @Colors.parse_light_dark(
    "light-dark(#ffffff, #111111)",
    is_dark=false,
  ).unwrap()
  let ld_dark = @Colors.parse_light_dark(
    "light-dark(#ffffff, #111111)",
    is_dark=true,
  ).unwrap()
  inspect(ld_light.to_color_clipped().to_hex(), content="#FFFFFF")
  inspect(ld_dark.to_color_clipped().to_hex(), content="#111111")
}

///|
test "full color-mix() spaces and hue interpolation policies" {
  let m_srgb = @Colors.Color::parse("color-mix(in srgb, #ff0000, #0000ff)").unwrap()
  inspect(m_srgb.to_hex(), content="#800080")

  let m_lin = @Colors.Color::parse(
    "color-mix(in srgb-linear, #ff0000, #0000ff)",
  ).unwrap()
  inspect(m_lin.to_hex(), content="#BC00BC")

  let m_hsl_short = @Colors.Color::parse(
    "color-mix(in hsl shorter hue, hsl(350 100% 50%), hsl(10 100% 50%))",
  ).unwrap()
  inspect(m_hsl_short.to_hex(), content="#FF0000")

  let m_hsl_long = @Colors.Color::parse(
    "color-mix(in hsl longer hue, hsl(350 100% 50%), hsl(10 100% 50%))",
  ).unwrap()
  inspect(m_hsl_long.to_hex(), content="#00FFFF")

  assert_true(
    @Colors.Color::parse("color-mix(in oklch longer hue, red, blue)") is Some(_),
  )
  assert_true(
    @Colors.Color::parse("color-mix(in lab, red 30%, blue)") is Some(_),
  )
  assert_true(
    @Colors.Color::parse("color-mix(in lch, red, blue 40%)") is Some(_),
  )
}

///|
test "CSS formatters snapshot across all spaces" {
  let c = @Colors.Rgba::from_hex(0x3B82F6)
  inspect(c.to_css(), content="rgb(59, 130, 246)")
  inspect(c.to_css_hsl(), content="hsl(217.22 91.22% 59.8%)")
  inspect(c.to_css_oklch(), content="oklch(0.6231 0.188 259.81)")
  inspect(
    c.to_css_oklab(),
    content=(
      #|oklab(0.6231 -0.0332 -0.1851)
    ),
  )
  inspect(
    c.to_css_lab(),
    content=(
      #|lab(54.62 8.77 -65.78)
    ),
  )
  inspect(
    c.to_css_lch(),
    content=(
      #|lch(54.62 66.36 277.59)
    ),
  )
  inspect(c.to_css_hwb(), content="hwb(217.22 23.14% 3.53%)")
}

///|
test "NaN/Infinity hardening and invalid CSS rejection matrix" {
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let safe = @Colors.Rgba::new(nan, inf, -inf, a=nan)
  assert_eq(safe.r, 0.0)
  assert_eq(safe.g, 1.0)
  assert_eq(safe.b, 0.0)
  assert_eq(safe.a, 0.0)

  let invalid_inputs = [
    "", "   ", "#", "#12", "#12345", "#1234567", "#123456789", "#gggggg", "rgb(1, 2)",
    "rgb(1, 2, 3, 4, 5)", "rgb(1, 2, 3", "oklch(bad 0.1 120)", "color(unknown-space 1 0 0)",
    "color-mix(in srgb, red 0%, blue 0%)", "rgb(from notacolor r g b)", "oklch(from red calc(l / 0) c h)",
    "light-dark(#fff)",
  ]
  for bad in invalid_inputs {
    assert_eq(@Colors.Color::parse(bad), None)
  }
}

///|
test "ToJson and FromJson round-trips" {
  let c = @Colors.Color::from_rgba_hex(0x3B82F680U)
  let j_c = ToJson::to_json(c)
  inspect(j_c.stringify(), content="\"#3B82F680\"")
  let c_back : @Colors.Color = @json.from_json(j_c)
  assert_eq(c_back, c)

  let r = @Colors.Rgba::new(0.25, 0.5, 0.75, a=0.5)
  let r_back : @Colors.Rgba = @json.from_json(ToJson::to_json(r))
  assert_eq(r_back, r)

  let w = @Colors.WideColor::display_p3(1.0, 0.5, 0.0)
  let w_back : @Colors.WideColor = @json.from_json(ToJson::to_json(w))
  assert_eq(w_back.space, @Colors.DisplayP3)
  assert_true((w_back.c0 - 1.0).abs() < 1.0e-4)
  assert_true((w_back.c1 - 0.5).abs() < 1.0e-4)
}
