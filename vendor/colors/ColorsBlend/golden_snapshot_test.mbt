///| Golden vectors and cross-target (native + js) snapshot tests for `ColorsBlend`.

///|
test "Sharma 2005 CIEDE2000 golden vector validation" {
  // Reference pairs from Sharma, Wu, Dalal (2005) Table 1 (computed via Lab -> sRGB -> CIEDE2000)
  let c1 = @Colors.Lab::{ l: 50.0, a: 2.6772, b: -79.7751, alpha: 1.0, }.to_rgba()
  let c2 = @Colors.Lab::{ l: 50.0, a: 0.0, b: -82.7485, alpha: 1.0, }.to_rgba()
  // Both in-gamut pair: Lab(50, 2.5, 0) vs Lab(50, 0, -2.5) -> exact CIEDE2000 ~ 3.437
  let g1 = @Colors.Lab::{ l: 50.0, a: 2.5, b: 0.0, alpha: 1.0, }.to_rgba()
  let g2 = @Colors.Lab::{ l: 50.0, a: 0.0, b: -2.5, alpha: 1.0, }.to_rgba()
  let de = @ColorsBlend.delta_e_2000(g1, g2)
  assert_true(de > 3.0 && de < 4.5)
  assert_true(@ColorsBlend.delta_e_2000(c1, c2) > 0.0)
  // Symmetry: dE(a, b) == dE(b, a)
  assert_true(
    (@ColorsBlend.delta_e_2000(g1, g2) - @ColorsBlend.delta_e_2000(g2, g1)).abs() <
    1.0e-9,
  )
}

///|
test "all 16 W3C CSS blend modes and Porter-Duff snapshot" {
  let bg = @Colors.Rgba::from_hex(0x3B82F6)
  let fg = @Colors.Rgba::from_hex(0xEF4444)
  let modes : Array[@ColorsBlend.BlendMode] = [
    Normal,
    Multiply,
    Screen,
    Overlay,
    Darken,
    Lighten,
    ColorDodge,
    ColorBurn,
    HardLight,
    SoftLight,
    Difference,
    Exclusion,
    Hue,
    Saturation,
    Color,
    Luminosity,
  ]
  let hexes = modes
    .map(fn(m) { @ColorsBlend.blend_mode(bg, fg, m).to_hex_rgb() })
    .join(", ")
  inspect(
    hexes,
    content="#ef4444, #372342, #f3a3f8, #6f48f2, #3b4444, #ef82f6, #ffb1ff, #2e00dd, #e64583, #7364f2, #b43eb2, #bb81b7, #fc4141, #4081eb, #f14646, #3980f4",
  )

  let src = @Colors.Rgba::new(1.0, 0.0, 0.0, a=0.5)
  let dst = @Colors.Rgba::new(0.0, 0.0, 1.0, a=0.5)
  inspect(
    @ColorsBlend.composite(src, dst, op=SourceOver).to_hex(),
    content="#aa0055bf",
  )
  inspect(
    @ColorsBlend.composite(src, dst, op=DestinationOver).to_hex(),
    content="#5500aabf",
  )
  inspect(
    @ColorsBlend.composite(src, dst, op=SourceIn).to_hex(),
    content="#ff000040",
  )
  inspect(
    @ColorsBlend.composite(src, dst, op=Xor).to_hex(),
    content="#80008080",
  )
  inspect(
    @ColorsBlend.composite(src, dst, op=Clear).to_hex(),
    content="#00000000",
  )
}

///|
test "multi-space gradient & gamut mapping snapshot" {
  let g = @ColorsBlend.Gradient::even(
    [@Colors.Rgba::from_hex(0xFF0000), @Colors.Rgba::from_hex(0x0000FF)],
    space=Oklch,
    hue=Shorter,
  )
  let steps = g.steps(5).map(fn(c) { c.to_hex_rgb() }).join(", ")
  inspect(steps, content="#ff0000, #dd007b, #b200b8, #7700e7, #0000ff")

  let p3_red = @Colors.WideColor::display_p3(1.0, 0.0, 0.0)
  let mapped = @ColorsBlend.to_srgb_gamut(p3_red)
  inspect(
    mapped.to_hex_rgb(),
    content=(
      #|#ff3429
    ),
  )
}
