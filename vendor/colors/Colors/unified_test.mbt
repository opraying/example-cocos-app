///| Unified tests for packed `Color`, normalized `Rgba`, `Hsv`/`Hsl`/`Oklab`/`Oklch`,
/// `ColorModel`, CSS Color 4 parsing, blending/lerp, and WCAG contrast.

///|
test "packed Color pack unpack and hex helpers" {
  let c = @Colors.Color::rgba(r=16, g=32, b=48, a=255)
  assert_eq(c.r(), 16)
  assert_eq(c.g(), 32)
  assert_eq(c.b(), 48)
  assert_eq(c.a(), 255)
  assert_eq(c.is_transparent(), false)
  assert_eq(c.is_opaque(), true)
  assert_eq(@Colors.Color::transparent().is_transparent(), true)
  assert_eq(
    @Colors.Color::from_rgb_hex(0x102030U).packed,
    @Colors.Color::rgb(r=16, g=32, b=48).packed,
  )
  assert_eq(c.with_alpha(0.5).a(), 128)
  assert_eq(c.to_hex(), "#102030")
  assert_eq(c.to_hex_lower(), "#102030")
  assert_eq(c.set_alpha(0x80).to_hex(), "#10203080")
  assert_eq(c.to_css(), "rgb(16, 32, 48)")
}

///|
test "Color trait interop with RGBColor / LinearRGBColor / XYZColor / LUVColor" {
  let c = @Colors.Color::from_rgb_hex(0xFF0000U)
  let rgb = c.to_rgb()
  assert_eq(rgb.r, 255)
  assert_eq(rgb.g, 0)
  assert_eq(rgb.b, 0)
  let lin = c.to_linear_rgb()
  assert_true((lin.lr - 1.0).abs() < 1.0e-6)
  assert_true(lin.lg.abs() < 1.0e-6)
  let back = @Colors.Color::from_rgb_color(lin.to_rgb())
  assert_eq(back.packed, c.packed)
}

///|
test "Rgba conversions, HSV, HSL, OKLab, OKLCH round-trip" {
  let r = @Colors.Rgba::from_hex(0x3B82F6)
  assert_eq(r.to_hex_rgb(), "#3b82f6")
  assert_eq(r.to_color().to_hex(), "#3B82F6")

  let hsv = r.to_hsv()
  let r_from_hsv = hsv.to_rgba()
  assert_true((r.r - r_from_hsv.r).abs() < 1.0e-4)
  assert_true((r.g - r_from_hsv.g).abs() < 1.0e-4)
  assert_true((r.b - r_from_hsv.b).abs() < 1.0e-4)

  let hsl = r.to_hsl()
  let r_from_hsl = hsl.to_rgba()
  assert_true((r.r - r_from_hsl.r).abs() < 1.0e-4)
  assert_true((r.g - r_from_hsl.g).abs() < 1.0e-4)
  assert_true((r.b - r_from_hsl.b).abs() < 1.0e-4)

  let ok = r.to_oklch()
  let r_from_ok = ok.to_rgba()
  assert_true((r.r - r_from_ok.r).abs() < 1.0e-3)
  assert_true((r.g - r_from_ok.g).abs() < 1.0e-3)
  assert_true((r.b - r_from_ok.b).abs() < 1.0e-3)
}

///|
test "ColorModel preserves hue across achromatic gray transitions" {
  let m0 = @Colors.ColorModel::from_u24(0xFF0000U)
  let m1 = m0.with_hsv({ h: 210.0, s: 80.0, v: 90.0, a: 1.0, })
  let m2 = m1.follow_rgba(@Colors.Rgba::black())
  assert_true((m2.hsv.h - 210.0).abs() < 1.0e-4)
  assert_true((m2.hsv.s - 80.0).abs() < 1.0e-4)
}

///|
test "CSS Color 4 parser supports hex, rgb, hsl, oklch, oklab, lab, lch, hwb, color-mix, named" {
  assert_eq(@Colors.Color::parse("#f0a").unwrap().packed, 0xFF00AAFFU)
  assert_eq(@Colors.Color::parse("#f0a8").unwrap().packed, 0xFF00AA88U)
  assert_eq(@Colors.Color::parse("rebeccapurple").unwrap().packed, 0x663399FFU)
  assert_eq(@Colors.Color::parse("transparent").unwrap().packed, 0x00000000U)
  assert_eq(
    @Colors.Color::parse("rgb(255 128 0 / 50%)").unwrap().packed,
    0xFF800080U,
  )
  assert_eq(
    @Colors.Color::parse("hsl(120deg 100% 50%)").unwrap().packed,
    0x00FF00FFU,
  )
  let ok = @Colors.Color::parse("oklch(0.7 0.15 180)").unwrap()
  assert_eq(ok.a(), 255)
  let mix = @Colors.Color::parse("color-mix(in oklab, red 50%, blue)").unwrap()
  assert_eq(mix.a(), 255)
  assert_true(@Colors.Color::parse("oklab(0.5 0.1 -0.1)") is Some(_))
  assert_true(@Colors.Color::parse("lab(50% 40 59.5)") is Some(_))
  assert_true(@Colors.Color::parse("lch(52.2% 72.2 50deg)") is Some(_))
  assert_true(@Colors.Color::parse("hwb(120 0% 0%)") is Some(_))
  assert_true(@Colors.Color::parse("not-a-color") is None)
}

///|
test "Color lerp, lerp_oklab, and WCAG contrast ratio" {
  let black = @Colors.Color::black()
  let white = @Colors.Color::white()
  assert_true((black.contrast_ratio(white) - 21.0).abs() < 1.0e-6)
  assert_true((white.contrast_ratio(white) - 1.0).abs() < 1.0e-6)
  let mid_srgb = black.lerp(white, 0.5)
  assert_eq(mid_srgb.r(), 128)
  let mid_ok = black.lerp_oklab(white, 0.5)
  assert_true(mid_ok.r() > 90 && mid_ok.r() < 120)
}

///|
test "WideColor Display P3, Extended sRGB, Rec2020, HWB, CMYK, Lab, LCH, and CSS color()" {
  let p3 = @Colors.WideColor::parse("color(display-p3 1 0.5 0)").unwrap()
  assert_eq(p3.space, @Colors.DisplayP3)
  assert_eq(p3.in_gamut(), true)
  let srgb = p3.to_space(@Colors.Srgb)
  assert_true(srgb.c0 > 1.0) // out of sRGB gamut
  assert_eq(srgb.in_gamut(), false)
  let back_p3 = srgb.to_space(@Colors.DisplayP3)
  assert_true((back_p3.c0 - 1.0).abs() < 1.0e-4)
  assert_true((back_p3.c1 - 0.5).abs() < 1.0e-4)

  let c = @Colors.Rgba::from_hex(0x3B82F6)
  let hwb_rt = c.to_hwb().to_rgba()
  assert_true(
    (c.r - hwb_rt.r).abs() < 1.0e-4 && (c.g - hwb_rt.g).abs() < 1.0e-4,
  )
  let cmyk_rt = c.to_cmyk().to_rgba()
  assert_true(
    (c.r - cmyk_rt.r).abs() < 1.0e-4 && (c.b - cmyk_rt.b).abs() < 1.0e-4,
  )
  let lab_rt = c.to_lab().to_rgba()
  assert_true(
    (c.r - lab_rt.r).abs() < 1.0e-3 && (c.g - lab_rt.g).abs() < 1.0e-3,
  )
  let lch_rt = c.to_lch().to_rgba()
  assert_true(
    (c.r - lch_rt.r).abs() < 1.0e-3 && (c.b - lch_rt.b).abs() < 1.0e-3,
  )
}
