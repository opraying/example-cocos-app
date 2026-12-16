///|
/// Real-GPU parity: the portable WebGPU HDB1 renderer (wgpu-native on Metal,
/// glyphs from `CoreTextCanvasText`) against the CoreGraphics reference
/// rasterizer on the shared parity scenes, at 2x.
test "WebGPU (Metal) renderer matches the CoreGraphics HDB1 reference" {
  let gpu = @HostWebGPU.WebGpuOffscreen::new(
    text=@HostAppleCg.CoreTextCanvasText::new(),
  ) catch {
    e => fail("WebGPU device unavailable: \{e}")
  }
  let lines = []
  for sc in @UiCanvasWebGPU.canvas_parity_scenes() {
    let (name, w, h, bytes) = sc
    guard @HostAppleCg.render_hdb1_to_rgba(w, h, bytes, scale=2.0)
      is Some((_, cg)) else {
      fail("CoreGraphics render failed: \{name}")
    }
    let wg = gpu.render_rgba(w, h, bytes, scale=2.0)
    assert_eq(wg.length(), cg.length())
    let d = @UiCanvasWebGPU.rgba_diff(cg, wg)
    lines.push("\{name}: psnr=\{d.psnr} mean=\{d.mean_abs} over32=\{d.over_32}")
    // Shapes / clips / bitmaps agree to well under one 8-bit step on
    // average; text (CTLine shaping, smoothed glyph coverage on
    // CoreGraphics' glyph grid) only in the antialiasing of coloured
    // glyphs.
    let (min_psnr, max_mean, max_over32) = if name == "text" {
      (44.0, 0.25, 0.002)
    } else {
      (40.0, 0.5, 0.005)
    }
    if d.psnr < min_psnr || d.mean_abs > max_mean || d.over_32 > max_over32 {
      fail("\{name} diverges from CoreGraphics: \{lines.join("; ")}")
    }
  }
  println("WEBGPU_PARITY: \{gpu.label()} \{lines.join("; ")}")
  gpu.destroy()
}

///|
test "CoreText rasterizer shapes and rasterizes glyphs" {
  let ct = @HostAppleCg.CoreTextCanvasText::new()
  let glyphs = @UiCanvas.CanvasTextRasterizer::shape_text(
    ct, "Ag ×", 12.0, 400,
  )
  assert_eq(glyphs.length(), 4)
  assert_eq(glyphs[0].x, 0.0)
  assert_true(glyphs[1].x > 0.0 && glyphs[3].x > glyphs[1].x)
  guard @UiCanvas.CanvasTextRasterizer::rasterize_glyph(
      ct,
      glyphs[0].id,
      12.0,
      400,
      2.0,
      0.0,
    )
    is Some(m) else {
    fail("no mask for 'A'")
  }
  assert_true(m.width > 10 && m.height > 14 && m.top > 14)
  assert_eq(m.coverage.length(), m.width * m.height)
  let mut ink = 0
  for i in 0..<m.coverage.length() {
    ink += m.coverage[i].to_int()
  }
  assert_true(ink > 255 * 20)
}

///|
test "CoreText glyph grid follows CoreGraphics' size-dependent subpixel steps" {
  let steps = [6.0, 9.0, 12.0, 16.0, 17.0, 34.0].map(fn(sz) {
    @HostAppleCg.coretext_glyph_grid(sz, 2.0).step_px
  })
  assert_eq(steps, [1.0 / 3.0, 0.5, 0.5, 0.5, 1.0, 1.0])
  // 1x: fifths for tiny text, quarters from 8.34 px, whole from 33.34 px.
  assert_eq(@HostAppleCg.coretext_glyph_grid(6.0, 1.0).step_px, 0.2)
  assert_eq(@HostAppleCg.coretext_glyph_grid(10.0, 1.0).step_px, 0.25)
  assert_eq(@HostAppleCg.coretext_glyph_grid(33.4, 1.0).step_px, 1.0)
  assert_false(@HostAppleCg.coretext_glyph_grid(12.0, 2.0).round)
}
