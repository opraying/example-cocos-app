///| Tests for `ColorsDesign`: WCAG 2.1, APCA, ensure_contrast, CVD, palettes, DynamicColor.

///|
test "WCAG 2.1 and APCA contrast" {
  let black = @Colors.Rgba::black()
  let white = @Colors.Rgba::white()
  assert_eq(@ColorsDesign.wcag_level(black, white), @ColorsDesign.Aaa)
  assert_eq(@ColorsDesign.meets_wcag_aa(black, white), true)
  assert_eq(@ColorsDesign.meets_wcag_aaa(black, white), true)
  assert_eq(@ColorsDesign.meets_wcag_aa(white, white), false)

  let apca_dark_on_light = @ColorsDesign.contrast_apca(text=black, bg=white)
  let apca_light_on_dark = @ColorsDesign.contrast_apca(text=white, bg=black)
  assert_true(apca_dark_on_light > 100.0)
  assert_true(apca_light_on_dark < -100.0)
}

///|
test "ensure_contrast remediates low-contrast foregrounds" {
  let light_gray = @Colors.Rgba::from_hex(0xCCCCCC)
  let white = @Colors.Rgba::white()
  assert_eq(@ColorsDesign.meets_wcag_aa(light_gray, white), false)
  let fixed = @ColorsDesign.ensure_contrast(light_gray, white, min_ratio=4.5)
  assert_true(@ColorsDesign.wcag_contrast(fixed, white) >= 4.5)
}

///|
test "CVD simulation" {
  let red = @Colors.Rgba::from_hex(0xFF0000)
  let achr = @ColorsDesign.simulate_cvd(red, Achromatopsia)
  assert_true(
    (achr.r - achr.g).abs() < 1.0e-4 && (achr.g - achr.b).abs() < 1.0e-4,
  )
  let prot = @ColorsDesign.simulate_cvd(red, Protanopia)
  assert_true(prot.r < 0.7)
}

///|
test "OKLCH 50-950 scale, harmonies, and DynamicColor" {
  let blue = @Colors.Rgba::from_hex(0x3B82F6)
  let scale = @ColorsDesign.generate_scale_50_950(blue)
  assert_true(scale.s50.relative_luminance() > scale.s500.relative_luminance())
  assert_true(scale.s500.relative_luminance() > scale.s950.relative_luminance())

  assert_eq(@ColorsDesign.harmony(blue, Triadic).length(), 3)
  assert_eq(@ColorsDesign.harmony(blue, Monochromatic).length(), 5)

  let dyn_c = @ColorsDesign.DynamicColor::new(
    light=@Colors.Color::black(),
    dark=@Colors.Color::white(),
    high_contrast_dark=@Colors.Color::from_rgb_hex(0xFFFF00U),
  )
  assert_eq(dyn_c.resolve(is_dark=false).packed, 0x000000FFU)
  assert_eq(dyn_c.resolve(is_dark=true).packed, 0xFFFFFFFFU)
  assert_eq(dyn_c.resolve(is_dark=true, high_contrast=true).packed, 0xFFFF00FFU)
}
