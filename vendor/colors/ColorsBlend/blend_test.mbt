///| Tests for `ColorsBlend`: gamut mapping, interpolation, gradients, Porter-Duff,
/// CSS blend modes, Delta E, and color adjustments.

///|
test "gamut mapping maps vibrant Display P3 green into sRGB preserving hue" {
  let p3_green = @Colors.WideColor::display_p3(0.0, 1.0, 0.0)
  assert_eq(@ColorsBlend.in_gamut(p3_green, @Colors.DisplayP3), true)
  assert_eq(@ColorsBlend.in_gamut(p3_green, @Colors.Srgb), false)
  let mapped = @ColorsBlend.to_gamut(p3_green, @Colors.Srgb)
  assert_eq(mapped.in_gamut(), true)
  let srgb = mapped.to_rgba_clipped()
  assert_true(srgb.g > 0.85)
  assert_true(srgb.r < 0.25)
}

///|
test "hue interpolation policies and multi-space gradient" {
  assert_true(
    (@ColorsBlend.interpolate_hue(350.0, 10.0, 0.5, policy=Shorter) - 0.0).abs() <
    1.0e-6,
  )
  assert_true(
    (@ColorsBlend.interpolate_hue(350.0, 10.0, 0.5, policy=Longer) - 180.0).abs() <
    1.0e-6,
  )
  let grad = @ColorsBlend.Gradient::even([
    @Colors.Rgba::from_hex(0xFF0000),
    @Colors.Rgba::from_hex(0x0000FF),
  ])
  let samples = grad.steps(5)
  assert_eq(samples.length(), 5)
  assert_eq(samples[0].to_hex_rgb(), "#ff0000")
  assert_eq(samples[4].to_hex_rgb(), "#0000ff")
}

///|
test "Porter-Duff alpha_over and CSS blend modes" {
  let red50 = @Colors.Rgba::new(1.0, 0.0, 0.0, a=0.5)
  let white = @Colors.Rgba::white()
  let over = @ColorsBlend.alpha_over(red50, white)
  assert_true((over.r - 1.0).abs() < 1.0e-6)
  assert_true((over.g - 0.5).abs() < 1.0e-6)
  assert_true((over.a - 1.0).abs() < 1.0e-6)

  let mul = @ColorsBlend.blend_mode(
    @Colors.Rgba::new(0.5, 0.5, 0.5),
    @Colors.Rgba::new(0.5, 0.5, 0.5),
    Multiply,
  )
  assert_true((mul.r - 0.25).abs() < 1.0e-6)

  let diff = @ColorsBlend.blend_mode(white, white, Difference)
  assert_true(diff.r < 1.0e-6 && diff.g < 1.0e-6 && diff.b < 1.0e-6)
}

///|
test "Delta E OK, 76, and CIEDE2000" {
  let a = @Colors.Rgba::from_hex(0x3B82F6)
  let b = @Colors.Rgba::from_hex(0x3B82F6)
  assert_true(@ColorsBlend.delta_e_ok(a, b) < 1.0e-6)
  assert_true(@ColorsBlend.delta_e_76(a, b) < 1.0e-6)
  assert_true(@ColorsBlend.delta_e_2000(a, b) < 1.0e-6)

  let black = @Colors.Rgba::black()
  let white = @Colors.Rgba::white()
  assert_true(@ColorsBlend.delta_e_2000(black, white) > 95.0)
  assert_true(@ColorsBlend.delta_e_ok(black, white) > 0.99)
}

///|
test "color adjustments" {
  let blue = @Colors.Rgba::from_hex(0x3B82F6)
  assert_true(@ColorsBlend.lighten(blue, 0.15).to_oklch().l > blue.to_oklch().l)
  assert_true(@ColorsBlend.darken(blue, 0.15).to_oklch().l < blue.to_oklch().l)
  let inv = @ColorsBlend.invert(@Colors.Rgba::black())
  assert_eq(inv.to_hex_rgb(), "#ffffff")
  let gray = @ColorsBlend.grayscale(blue)
  assert_true(
    (gray.r - gray.g).abs() < 1.0e-6 && (gray.g - gray.b).abs() < 1.0e-6,
  )
}
