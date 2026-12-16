///|
test "background paint: Apple HIG canvas parses into four radial layers with premultiplied-safe fades" {
  let design = @TailwindTokens.cupertino_glass_design_system()
  let paint = @FabricStyle.parse_background_paint("var(--canvas-image)", design).unwrap()
  assert_eq(paint.layers.length(), 4)
  assert_eq(paint.tile_size(), None)
  assert_eq(paint.blend, "normal")
  assert_false(paint.fixed)
  let top = paint.layers[0]
  assert_true(top.kind is Radial(false, 0.14, 0.16, Fraction(0.42, 0.36)))
  assert_eq(top.stops.length(), 2)
  let primary = @TailwindTokens.RgbaColor::from_u32(
    design.resolve_color("primary").unwrap(),
  )
  // color-mix(in oklab, primary 46%, transparent) keeps the hue at 46% alpha...
  assert_eq(
    (top.stops[0].color.r(), top.stops[0].color.g(), top.stops[0].color.b()),
    (primary.r(), primary.g(), primary.b()),
  )
  assert_eq(top.stops[0].color.a(), 117)
  // ...and the transparent end stop borrows its RGB instead of fading through grey.
  assert_eq(top.stops[1].color.a(), 0)
  assert_eq(top.stops[1].color.b(), primary.b())
  assert_eq(top.stops[1].pos, 1.0)
  let (cx, cy, rx, ry) = top.radial_geometry(1000.0, 500.0)
  assert_eq((cx, cy, rx, ry), (140.0, 80.0, 420.0, 180.0))
  // Rasterized at 1/10 scale: strongest at the first centre, clear far away.
  let px = paint.rasterize(100, 50, scale=0.1)
  assert_eq(px.length(), 100 * 50 * 4)
  let alpha_at = fn(x : Int32, y : Int32) { px[(y * 100 + x) * 4 + 3].to_int() }
  assert_true(alpha_at(14, 8) > 100)
  assert_true(alpha_at(50, 25) < alpha_at(14, 8))
  assert_eq(@FabricStyle.parse_background_paint("none", design), None)
  assert_eq(
    @FabricStyle.parse_background_paint(
      "var(--canvas-image)",
      @TailwindTokens.material_tonal_design_system(),
    ),
    None,
  )
}

///|
test "background paint: WinUI linear canvas, halftone and scanline tiles" {
  let mica = @TailwindTokens.fluent_mica_design_system()
  let canvas = @FabricStyle.parse_background_paint("var(--canvas-image)", mica).unwrap()
  assert_eq(canvas.layers.length(), 2)
  assert_true(canvas.layers[0].kind is Linear(120.0))
  let stops = canvas.layers[0].unit_stops(800.0, 600.0)
  assert_eq(stops.length(), 2)
  assert_eq((stops[0].1, stops[1].1), (0.0, 0.46))
  assert_eq(stops[0].0.a(), 33)
  // Halftone: a 14px tile with one dot in the middle.
  let design = @TailwindTokens.default_design_system()
  let dots = @FabricStyle.parse_background_paint(
    "radial-gradient(circle at center, #000000 1px, transparent 1.6px)",
    design,
    size="14px 14px",
  ).unwrap()
  assert_eq(dots.tile_size(), Some((14.0, 14.0)))
  assert_true(dots.layers[0].kind is Radial(true, 0.5, 0.5, FarthestCorner))
  let tile = dots.rasterize(28, 28, scale=2.0)
  let a = fn(x : Int32, y : Int32) { tile[(y * 28 + x) * 4 + 3].to_int() }
  assert_eq(a(14, 14), 255)
  assert_eq(a(0, 0), 0)
  assert_eq(a(14, 9), 0)
  // Scanlines: the period of the repeating gradient is the tile.
  let lines = @FabricStyle.parse_background_paint(
    "repeating-linear-gradient(0deg, rgba(0, 0, 0, 0.9) 0px, rgba(0, 0, 0, 0.9) 1px, transparent 1px, transparent 3px)",
    design,
    blend="multiply",
  ).unwrap()
  assert_eq(lines.tile_size(), Some((3.0, 3.0)))
  assert_eq(lines.blend, "multiply")
  let t = lines.rasterize(3, 6, scale=1.0)
  let rows : Array[Int32] = []
  for y in 0..<6 {
    rows.push(t[y * 3 * 4 + 3].to_int())
  }
  // 0deg runs bottom-to-top: the bottom row of every 3px period is inked.
  assert_eq(rows, [0, 0, 230, 0, 0, 230])
}

///|
test "background paint: arbitrary properties reach ViewVisuals through the engine" {
  let tokyo = @TailwindTokens.vaporwave_pixel_design_system()
  let engine = @FabricStyle.StyleEngine::new(design=tokyo)
  let out = engine.resolve(
    class_str="pointer-events-none absolute [background-image:var(--texture-image)] [background-size:var(--texture-size)] [opacity:var(--texture-opacity)] [mix-blend-mode:var(--texture-blend)]",
  )
  let paint = out.visuals.view.background_paint.unwrap()
  assert_eq(paint.layers.length(), 1)
  assert_true(paint.layers[0].repeating)
  assert_eq(paint.blend, "multiply")
  assert_eq(paint.tile_size(), Some((3.0, 3.0)))
  assert_true(out.visuals.view.opacity > 0.0 && out.visuals.view.opacity < 1.0)
  assert_true(out.visuals.view.pointer_events is Some(_))
  // Plain styles resolve to no paint and no opacity (texture-opacity: 0).
  let plain = @FabricStyle.StyleEngine::new(
    design=@TailwindTokens.material_tonal_design_system(),
  ).resolve(
    class_str="[background-image:var(--texture-image)] [opacity:var(--texture-opacity)]",
  )
  assert_eq(plain.visuals.view.background_paint, None)
  assert_eq(plain.visuals.view.opacity, 0.0)
  assert_eq(engine.resolve(class_str="p-2").visuals.view.background_paint, None)
  // background-attachment: fixed marks a viewport-anchored canvas.
  let glass = @FabricStyle.StyleEngine::new(
    design=@TailwindTokens.cupertino_glass_design_system(),
  ).resolve(
    class_str="[background-image:var(--canvas-image)] [background-attachment:fixed]",
  )
  assert_true(glass.visuals.view.background_paint.unwrap().fixed)
}
