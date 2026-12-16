///|
fn sample_batch() -> Bytes {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 200.0, 100.0, 0.1, 0.2, 0.3, a=1.0)
  b.stroke_rect(10.5, 10.5, 50.0, 30.0, 1.0, 1.0, 0.0, 0.0, a=1.0)
  b.draw_line(0.0, 0.0, 100.0, 50.0, 2.0, 0.0, 1.0, 0.0, a=0.5)
  b.fill_circle(150.0, 50.0, 20.0, 0.0, 0.0, 1.0)
  b.save()
  b.clip_round_rect(20.0, 20.0, 80.0, 40.0, 8.0, 8.0)
  b.fill_round_rect(0.0, 0.0, 120.0, 80.0, 6.0, 6.0, 1.0, 1.0, 1.0, a=0.75)
  b.draw_text("Hi 1", 30.0, 50.0, 10.0, 1.0, 1.0, 1.0)
  b.restore()
  b.save()
  b.clip_rect(0.0, 0.0, 100.0, 50.0)
  b.draw_arc(50.0, 50.0, 30.0, 0.0, 1.5, 3.0, 1.0, 0.5, 0.0, stroke=true)
  b.restore()
  b.clear_rect(180.0, 0.0, 20.0, 20.0)
  ignore(
    b.draw_bitmap_rgba(
      0.0,
      60.0,
      4.0,
      4.0,
      2,
      2,
      Bytes::make(16, b'\xff'),
      premultiplied=true,
    ),
  )
  b.to_bytes()
}

///|
test "plan folds state into instances, clips and segments" {
  let cmds = @UiCanvas.draw_batch_decode(sample_batch()).unwrap()
  let plan = CanvasFramePlan::new()
  let atlas = GlyphAtlas::new(size=256)
  let shapes = CanvasShapeCache::new()
  plan_canvas_frame(
    plan,
    cmds,
    400,
    200,
    2.0,
    @UiCanvas.BoxCanvasText::new(),
    atlas,
    shapes,
  )
  // 4 shapes + round rect + 3 glyphs ("Hi 1" minus the space) + arc +
  // clear + bitmap.
  assert_eq(plan.instance_count, 11)
  assert_eq(plan.glyphs, 3)
  assert_eq(plan.text_runs, 1)
  // The round clip needs the analytic clip table; the integer rect clip
  // (0,0,100,50 at 2x) is pixel aligned and becomes a scissor only.
  assert_eq(plan.clip_count, 2)
  assert_eq(plan.images.length(), 1)
  assert_eq(atlas.glyph_count(), 3)
  let f = @gpu.bytes_to_f32_array(plan.instances.bytes_view())
  assert_eq(f.length(), 11 * INSTANCE_FLOATS)
  // First instance: full-size rect under the 2x base transform.
  assert_eq(f[0], 2.0) // a
  assert_eq(f[3], 2.0) // d
  assert_eq(f[6], 0.0) // kind = rect
  assert_eq(f[10], 200.0) // x1
  assert_eq(f[23], 1.0) // alpha
  // Segments: main run, round-clipped run (scissor), arc (rect-clip
  // scissor), clear pipeline, bitmap image.
  let kinds = plan.segments.map(fn(s) { (s.pipe, s.image, s.count) })
  assert_eq(kinds, [
    (Draw, -1, 4),
    (Draw, -1, 4),
    (Draw, -1, 1),
    (Clear, -1, 1),
    (Draw, 0, 1),
  ])
  let clipped = plan.segments[1]
  assert_eq(
    (clipped.scissor_x, clipped.scissor_y, clipped.scissor_w, clipped.scissor_h),
    (40, 40, 160, 80),
  )
}

///|
test "glyph atlas packs once and reports dirty rows" {
  let atlas = GlyphAtlas::new(size=64)
  let t = @UiCanvas.BoxCanvasText::new()
  let a = atlas.lookup(t, 65U, 10.0, 400, 2.0, 0).unwrap()
  let b = atlas.lookup(t, 65U, 10.0, 400, 2.0, 0).unwrap()
  assert_eq(a, b)
  assert_eq(atlas.rasterized, 1)
  assert_eq((a.width, a.height, a.top), (10, 14, 14))
  assert_eq(atlas.texel(a.x, a.y), 255)
  let (y0, h, rows) = atlas.take_dirty_rows().unwrap()
  assert_eq((y0, h, rows.length()), (1, 14, 14 * 64))
  assert_eq(atlas.take_dirty_rows(), None)
  // Fill the atlas until it overflows.
  for i in 0..<64 {
    ignore(atlas.lookup(t, (100 + i).reinterpret_as_uint(), 20.0, 400, 2.0, 0))
  }
  assert_true(atlas.overflowed)
  atlas.reset()
  assert_eq(atlas.glyph_count(), 0)
  assert_false(atlas.overflowed)
}

///|
test "renderer command stream on FakeExecutor: few draws, reused buffers" {
  let fake = @gpu.FakeExecutor::new()
  let device = @gpu.GpuDevice::new(fake)
  let r = CanvasWebGpuRenderer::new(
    device,
    text=@UiCanvas.BoxCanvasText::new(),
    atlas_size=256,
  )
  let tex = device.create_texture(
    width=400U,
    height=200U,
    format=BGRA8Unorm,
    usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
  )
  let view = tex.create_view()
  let st = r.render(view, BGRA8Unorm, 400, 200, 2.0, sample_batch())
  assert_eq(st.instances, 11)
  assert_eq(st.draw_calls, 5)
  assert_eq(st.glyphs_rasterized, 3)
  // One WGSL module, draw + clear pipelines for the target format.
  assert_eq(fake.shaders.length(), 1)
  assert_eq(fake.render_pipelines.length(), 2)
  assert_true(
    fake.commands.contains(
      Draw(
        vertex_count=6U,
        instance_count=4U,
        first_vertex=0U,
        first_instance=0U,
      ),
    ),
  )
  assert_true(
    fake.commands.contains(SetScissorRect(x=40U, y=40U, width=160U, height=80U)),
  )
  let buffers_after_first = fake.buffers.length()
  let textures_after_first = fake.textures.length()
  // Second frame: same resources, glyphs come from the atlas.
  let st2 = r.render(view, BGRA8Unorm, 400, 200, 2.0, sample_batch())
  assert_eq(st2.glyphs_rasterized, 0)
  assert_eq(fake.buffers.length(), buffers_after_first)
  assert_eq(fake.textures.length(), textures_after_first)
  assert_eq(fake.render_pipelines.length(), 2)
  assert_eq(fake.submits.length(), 2)
  assert_eq(r.frames, 2)
}

///|
test "instance buffer grows by powers of two for large batches" {
  let fake = @gpu.FakeExecutor::new()
  let device = @gpu.GpuDevice::new(fake)
  let r = CanvasWebGpuRenderer::new(device)
  let b = @UiCanvas.DrawBatchBuilder::new()
  for i in 0..<5000 {
    let x = (i % 100).to_double() * 4.0
    let y = (i / 100).to_double() * 4.0
    b.draw_line(x, y, x + 3.0, y + 3.0, 1.0, 1.0, 1.0, 1.0)
  }
  let tex = device.create_texture(
    width=400U,
    height=200U,
    format=RGBA8Unorm,
    usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
  )
  let st = r.render(tex.create_view(), RGBA8Unorm, 400, 200, 1.0, b.to_bytes())
  assert_eq(st.instances, 5000)
  // All 5000 lines in one draw call.
  assert_eq(st.draw_calls, 1)
  assert_true(
    fake.commands.contains(
      Draw(
        vertex_count=6U,
        instance_count=5000U,
        first_vertex=0U,
        first_instance=0U,
      ),
    ),
  )
}

///|
test "arc sweep follows the Cairo normalisation" {
  assert_eq(canvas_arc_sweep(0.0, 1.0, false), 1.0)
  assert_true(
    (canvas_arc_sweep(1.0, 0.0, false) - (6.283185307179586 - 1.0)).abs() <
    1.0e-9,
  )
  assert_eq(canvas_arc_sweep(1.0, 0.0, true), -1.0)
}

///|
test "glyph atlas grows in place, keeping every glyph's slot" {
  let atlas = GlyphAtlas::new(size=64)
  let t = @UiCanvas.BoxCanvasText::new()
  let first = atlas.lookup(t, 65U, 10.0, 400, 2.0, 0).unwrap()
  ignore(atlas.take_dirty_rows())
  for i in 0..<64 {
    ignore(atlas.lookup(t, (100 + i).reinterpret_as_uint(), 20.0, 400, 2.0, 0))
  }
  assert_true(atlas.overflowed)
  let count = atlas.glyph_count()
  assert_true(atlas.grow(max_size=128))
  assert_eq(atlas.size, 128)
  assert_false(atlas.overflowed)
  assert_eq(atlas.glyph_count(), count)
  // Old texels moved with the rows; the slot is unchanged.
  assert_eq(atlas.lookup(t, 65U, 10.0, 400, 2.0, 0), Some(first))
  assert_eq(atlas.texel(first.x, first.y), 255)
  // The whole (new) texture is dirty.
  let (y0, h, rows) = atlas.take_dirty_rows().unwrap()
  assert_eq((y0, h, rows.length()), (0, 128, 128 * 128))
  // Room for more glyphs now; at the maximum it refuses to grow.
  ignore(atlas.lookup(t, 300U, 20.0, 400, 2.0, 0))
  assert_true(atlas.glyph_count() > count)
  assert_false(atlas.grow(max_size=128))
}

///|
test "subpixel phases are separate atlas entries" {
  let atlas = GlyphAtlas::new(size=256)
  let t = @UiCanvas.BoxCanvasText::new()
  let a = atlas.lookup(t, 65U, 10.0, 400, 2.0, 0).unwrap()
  let b = atlas.lookup(t, 65U, 10.0, 400, 2.0, GLYPH_PHASES / 2).unwrap()
  assert_true(a != b)
  assert_eq(atlas.glyph_count(), 2)
}

///|
test "renderer grows the atlas texture, then evicts at the maximum" {
  let fake = @gpu.FakeExecutor::new()
  let device = @gpu.GpuDevice::new(fake)
  let r = CanvasWebGpuRenderer::new(
    device,
    text=@UiCanvas.BoxCanvasText::new(),
    atlas_size=64,
    atlas_max_size=128,
  )
  let tex = device.create_texture(
    width=400U,
    height=200U,
    format=RGBA8Unorm,
    usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
  )
  let view = tex.create_view()
  // 40 distinct 20px glyphs need more than 64x64 texels: one frame grows
  // to 128 and still draws every glyph.
  let text = StringBuilder()
  for i in 0..<40 {
    text.write_char((0x21 + i).unsafe_to_char())
  }
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.draw_text(text.to_string(), 0.0, 30.0, 10.0, 1.0, 1.0, 1.0)
  let st = r.render(view, RGBA8Unorm, 400, 200, 2.0, b.to_bytes())
  assert_eq(st.glyphs, 40)
  assert_eq(r.atlas().size, 128)
  assert_eq(r.atlas_evictions, 0)
  // A frame with more glyphs than the maximum holds evicts instead.
  let big = @UiCanvas.DrawBatchBuilder::new()
  for row in 0..<8 {
    let s = StringBuilder()
    for i in 0..<40 {
      s.write_char((0x100 + row * 40 + i).unsafe_to_char())
    }
    big.draw_text(
      s.to_string(),
      0.0,
      30.0 + row.to_double() * 20.0,
      10.0,
      1.0,
      1.0,
      1.0,
    )
  }
  ignore(r.render(view, RGBA8Unorm, 400, 200, 2.0, big.to_bytes()))
  assert_eq(r.atlas().size, 128)
  assert_eq(r.atlas_evictions, 1)
}
