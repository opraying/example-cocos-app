///|
test "rgba_diff metric" {
  let a = Bytes::make(16, b'\x00')
  let same = @UiCanvasWebGPU.rgba_diff(a, a)
  assert_eq(same.psnr, 100.0)
  assert_eq(same.max_abs, 0)
  let b = Bytes::makei(16, fn(i) { if i < 4 { b'\x40' } else { b'\x00' } })
  let d = @UiCanvasWebGPU.rgba_diff(a, b)
  assert_eq(d.pixels, 4)
  assert_eq(d.max_abs, 64)
  assert_eq(d.over_32, 0.25)
  assert_eq(d.mean_abs, 16.0)
}

///|
test "parity scenes plan without skipped commands" {
  let shapes = @UiCanvasWebGPU.CanvasShapeCache::new()
  let atlas = @UiCanvasWebGPU.GlyphAtlas::new(size=512)
  let names = []
  for sc in @UiCanvasWebGPU.canvas_parity_scenes() {
    let (name, w, h, bytes) = sc
    guard @UiCanvas.draw_batch_decode(bytes) is Some(cmds) else {
      fail("scene \{name} does not decode")
    }
    let plan = @UiCanvasWebGPU.CanvasFramePlan::new()
    @UiCanvasWebGPU.plan_canvas_frame(
      plan,
      cmds,
      w * 2,
      h * 2,
      2.0,
      @UiCanvas.BoxCanvasText::new(),
      atlas,
      shapes,
    )
    assert_eq(plan.skipped, 0)
    assert_true(plan.instance_count > 0)
    names.push(name)
  }
  assert_eq(names, ["shapes", "transforms-clips", "text", "bitmap"])
}
