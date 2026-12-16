///|
test "CanvasGlyphGrid snaps pen positions to subpixel phases" {
  let q = @UiCanvas.CanvasGlyphGrid::quarter_pixel()
  assert_eq(q.snap(10.0), (10.0, 0.0))
  assert_eq(q.snap(10.3), (10.0, 0.25))
  assert_eq(q.snap(10.9), (11.0, 0.0))
  let floor_half : @UiCanvas.CanvasGlyphGrid = { step_px: 0.5, round: false, }
  assert_eq(floor_half.snap(80.628), (80.0, 0.5))
  assert_eq(floor_half.snap(80.49), (80.0, 0.0))
  let thirds : @UiCanvas.CanvasGlyphGrid = { step_px: 1.0 / 3.0, round: false, }
  let (w, p) = thirds.snap(5.7)
  assert_eq(w, 5.0)
  assert_true((p - 2.0 / 3.0).abs() < 1.0e-9)
  // 2/3 + 1/3 lands exactly on the next pixel, not a hair below it.
  assert_eq(thirds.snap(6.0), (6.0, 0.0))
  let whole : @UiCanvas.CanvasGlyphGrid = { step_px: 1.0, round: false, }
  assert_eq(whole.snap(-0.25), (-1.0, 0.0))
  // Default grid of a backend: quarter pixels, nearest.
  assert_eq(
    @UiCanvas.CanvasTextRasterizer::glyph_grid(
      @UiCanvas.BoxCanvasText::new(),
      14.0,
      400,
      2.0,
    ),
    q,
  )
}

///|
test "CanvasRunTable interns runs and drops them at a frame start past max_runs" {
  let t = @UiCanvas.CanvasRunTable::new(max_runs=16)
  assert_eq(t.begin_frame(), 0)
  let a = t.shape("Hello")
  assert_eq(a.length(), 1)
  assert_eq((a[0].x, a[0].y), (0.0, 0.0))
  assert_eq(t.shape("Hello")[0].id, a[0].id)
  assert_true(t.shape("World")[0].id != a[0].id)
  assert_eq(t.shape(" \t "), [])
  assert_eq(t.get(a[0].id), Some("Hello"))
  // Under the cap nothing is dropped.
  assert_eq(t.begin_frame(), 0)
  for i in 0..<20 {
    ignore(t.shape("v\{i}"))
  }
  assert_eq(t.length(), 22)
  // Mid-frame the table keeps growing; the next frame start drops it.
  assert_eq(t.begin_frame(), 1)
  assert_eq(t.length(), 0)
  assert_eq(t.get(a[0].id), None)
}
