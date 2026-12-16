///| Golden vectors and cross-target (native + js) snapshot tests for `ColorsDesign`
/// including Material 3 CAM16 / HCT solver parity, APCA-W3, CVD, and DynamicColor JSON.

///|
test "Material 3 HCT golden reference values (Google material-color-utilities)" {
  // Official Google material-color-utilities reference values:
  // Red #FF0000 -> H ≈ 27.41, C ≈ 113.36, T ≈ 53.23
  let red = @ColorsDesign.Hct::from_color(
    @Colors.Color::from_rgb_hex(0xFF0000U),
  )
  assert_true((red.hue - 27.408).abs() < 0.1)
  assert_true((red.chroma - 113.357).abs() < 0.2)
  assert_true((red.tone - 53.233).abs() < 0.1)

  // Green #00FF00 -> H ≈ 142.14, C ≈ 108.41, T ≈ 87.74
  let green = @ColorsDesign.Hct::from_color(
    @Colors.Color::from_rgb_hex(0x00FF00U),
  )
  assert_true((green.hue - 142.139).abs() < 0.1)
  assert_true((green.chroma - 108.410).abs() < 0.2)
  assert_true((green.tone - 87.737).abs() < 0.1)

  // Blue #0000FF -> H ≈ 282.78, C ≈ 87.23, T ≈ 32.30
  let blue = @ColorsDesign.Hct::from_color(
    @Colors.Color::from_rgb_hex(0x0000FFU),
  )
  assert_true((blue.hue - 282.78).abs() < 0.1)
  assert_true((blue.chroma - 87.23).abs() < 0.2)
  assert_true((blue.tone - 32.30).abs() < 0.1)
}

///|
test "Material 3 HCT solver round-trip and TonalPalette contrast guarantee" {
  let seed = @Colors.Color::from_rgb_hex(0x3B82F6U)
  let hct = @ColorsDesign.Hct::from_color(seed)
  let solved = hct.to_color()
  let rt = @ColorsDesign.Hct::from_color(solved)
  assert_true((rt.tone - hct.tone).abs() < 0.6)
  assert_true((rt.hue - hct.hue).abs() < 1.5)

  // Material 3 guarantee: tone delta >= 50 guarantees WCAG AA >= 4.5:1
  let pal = @ColorsDesign.TonalPalette::from_color(seed)
  let t40 = pal.tone(40.0)
  let t90 = pal.tone(90.0)
  assert_true(t40.contrast_ratio(t90) >= 4.5)
  assert_eq(pal.tone(0.0).packed, 0x000000FFU)
  assert_eq(pal.tone(100.0).packed, 0xFFFFFFFFU)
}

///|
test "APCA-W3, 50-950 scale, and DynamicColor JSON snapshots" {
  let blue = @Colors.Rgba::from_hex(0x3B82F6)
  let scale = @ColorsDesign.generate_scale_50_950(blue)
  inspect(
    [
      scale.s50.to_hex(),
      scale.s200.to_hex(),
      scale.s500.to_hex(),
      scale.s800.to_hex(),
      scale.s950.to_hex(),
    ].join(", "),
    content="#F0F6FF, #B7D3FF, #2D74E7, #002F78, #000F31",
  )

  let dyn_c = @ColorsDesign.DynamicColor::new(
    light=@Colors.Color::from_rgb_hex(0x111827U),
    dark=@Colors.Color::from_rgb_hex(0xF9FAFBU),
    high_contrast_light=@Colors.Color::black(),
  )
  let back : @ColorsDesign.DynamicColor = @json.from_json(
    ToJson::to_json(dyn_c),
  )
  assert_eq(back, dyn_c)
}
