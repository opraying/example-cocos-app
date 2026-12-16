///|
test "srgb preferred surface formats are configured as their UNORM twin" {
  assert_eq(hub_surface_format(BGRA8UnormSrgb), BGRA8Unorm)
  assert_eq(hub_surface_format(RGBA8UnormSrgb), RGBA8Unorm)
  assert_eq(hub_surface_format(BGRA8Unorm), BGRA8Unorm)
  assert_eq(hub_surface_format(RGBA16Float), RGBA16Float)
}

///|
test "a Readback view gets its WebGPU frame through the UiGpu readback sink" {
  let hub = WebGpuCanvasHub::new()
  if !hub.has_device() {
    // No adapter on this machine (no GPU, no software Vulkan).
    return
  }
  let got : Array[(Int32, Int32, Bytes)] = []
  @UiGpu.set_gpu_readback_sink(7, Some(fn(w, h, px) { got.push((w, h, px)) }))
  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 8.0, 4.0, 1.0, 0.0, 0.0, a=1.0)
  let frame = hub.present(7, Readback, 8, 4, 1.0, batch.to_bytes())
  @UiGpu.set_gpu_readback_sink(7, None)
  guard frame is Ok(f) else { fail("present failed: \{hub.last_error}") }
  assert_eq(f.ops, 1)
  assert_eq(got.length(), 1)
  let (w, h, px) = got[0]
  assert_eq((w, h, px.length()), (8, 4, 128))
  assert_eq(px[0:4].to_owned(), b"\xff\x00\x00\xff")
  hub.release(7)
  hub.destroy()
}
