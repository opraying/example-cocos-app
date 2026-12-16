///|
test "text-shadow: em offsets scale with font size, var(--color-*) resolves against the design" {
  let design = @TailwindTokens.default_design_system()
  let layers = @FabricStyle.parse_text_shadows(
    "0.05em 0.1em 0 #ff0000, -2px -2px 4px rgba(0, 0, 255, 0.5)",
    design,
    font_size=40.0,
  )
  assert_eq(layers.length(), 2)
  assert_eq(layers[0].dx, 2.0)
  assert_eq(layers[0].dy, 4.0)
  assert_eq(layers[0].blur, 0.0)
  assert_eq(layers[0].color.r(), 255)
  assert_eq(layers[1].dx, -2.0)
  assert_eq(layers[1].blur, 4.0)
  assert_eq(layers[1].color.b(), 255)
  assert_eq(@FabricStyle.parse_text_shadows("none", design).length(), 0)
  // Through the engine: an arbitrary property lands in TextVisuals.
  let engine = @FabricStyle.StyleEngine::new(design~)
  let out = engine.resolve(
    class_str="text-[20px] [text-shadow:0_0.1em_0_#00ff00]",
  )
  assert_eq(out.visuals.text.text_shadows.length(), 1)
  assert_eq(out.visuals.text.text_shadows[0].dy, 2.0)
  assert_eq(out.visuals.text.text_shadows[0].color.g(), 255)
  assert_eq(engine.resolve(class_str="text-[20px]").visuals.text.text_shadows, [])
}
