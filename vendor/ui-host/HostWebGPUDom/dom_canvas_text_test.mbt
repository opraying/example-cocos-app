///|
test "DomCanvasText shapes whole runs (one atlas entry per string)" {
  let text = @HostWebGPUDom.DomCanvasText::new(max_runs=16)
  let g = @UiCanvas.CanvasTextRasterizer::shape_text(text, "AV To", 14.0, 400)
  assert_eq(g.length(), 1)
  assert_eq((g[0].x, g[0].y), (0.0, 0.0))
  assert_eq(
    @UiCanvas.CanvasTextRasterizer::shape_text(text, "AV To", 9.0, 700)[0].id,
    g[0].id,
  )
  assert_eq(@UiCanvas.CanvasTextRasterizer::shape_text(text, " ", 14.0, 400), [])
  assert_eq(text.run_count(), 1)
  assert_eq(@UiCanvas.CanvasTextRasterizer::text_backend_name(text), "Canvas2D")
  assert_eq(@UiCanvas.CanvasTextRasterizer::begin_text_frame(text), 0)
}
