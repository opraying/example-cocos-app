///|
fn gtk_gpu_test_batch(r : Double, g : Double, b : Double) -> Bytes {
  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 40.0, 20.0, r, g, b, a=1.0)
  batch.to_bytes()
}

///|
fn gtk_gpu_px(
  rgba : Bytes,
  w : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let o = (y * w + x) * 4
  (
    rgba[o].to_int(),
    rgba[o + 1].to_int(),
    rgba[o + 2].to_int(),
    rgba[o + 3].to_int(),
  )
}

///|
test "GTK gpu view: Cairo native, WebGPU readback renderer, fallback" {
  if !@Gtk.init_check() {
    // No display (plain `moon test` off Xvfb): nothing to draw on.
    return
  }
  let win = @Gtk.Window::new()
  let (surface, session) = mount_window_session(win)
  let ready : Array[(Int32, Int32)] = []
  let reg = register_gpu_view(surface, session, on_surface_ready=fn(ev) {
    ready.push((ev.pixel_width, ev.pixel_height))
  })
  session.begin_batch()
  let root = session.root_node().id
  let gpu = session.create_node(Custom("gpu"))
  session.set_class(gpu, "w-[40px] h-[20px]")
  session.insert_before(root, gpu)
  session.end_batch()
  session.relayout()
  assert_eq(ready, [(40, 20)])
  match session.run_op("surface_info", target_id=gpu) {
    Ok(Str(s)) => {
      assert_true(s.contains("gtk-cairo"))
      assert_true(s.contains("\"renderer\":\"Cairo\""))
    }
    _ => fail("surface_info")
  }
  // native: Cairo rasterizes the batch into the frame.
  assert_eq(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(gtk_gpu_test_batch(1.0, 0.0, 0.0)),
    ),
    Ok(Num(1.0)),
  )
  let (w, h, red) = reg.readback_rgba(gpu).unwrap()
  assert_eq((w, h), (40, 20))
  assert_eq(gtk_gpu_px(red, w, 5, 5), (255, 0, 0, 255))
  assert_eq(reg.renderer_of(gpu), Some("Cairo"))
  // webgpu: an installed renderer draws offscreen and delivers the pixels
  // through the Readback sink.
  let presented : Array[(Int32, Int32, Int32)] = []
  let surfaces : Array[@UiGpu.GpuNativeSurface] = []
  @UiGpu.install_gpu_batch_renderer({
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { "WebGPU (Test)" },
    present: fn(node, surf, pw, ph, _scale, _hdb1) {
      surfaces.push(surf)
      presented.push((node, pw, ph))
      let green = Bytes::makei(pw * ph * 4, fn(i) {
        if i % 4 == 1 || i % 4 == 3 {
          b'\xff'
        } else {
          b'\x00'
        }
      })
      ignore(@UiGpu.deliver_gpu_readback(node, pw, ph, green))
      Ok({ ops: 1, draw_calls: 1, cpu_ms: 0.5, })
    },
    release: fn(_node) { () },
  })
  assert_eq(
    session.run_op("set_backend", target_id=gpu, arg=Str("webgpu")),
    Ok(Str("webgpu")),
  )
  assert_eq(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(gtk_gpu_test_batch(1.0, 0.0, 0.0)),
    ),
    Ok(Num(1.0)),
  )
  assert_eq(presented, [(gpu, 40, 20)])
  assert_eq(surfaces, [Readback])
  let (_, _, green) = reg.readback_rgba(gpu).unwrap()
  assert_eq(gtk_gpu_px(green, 40, 5, 5), (0, 255, 0, 255))
  assert_eq(reg.renderer_of(gpu), Some("WebGPU (Test)"))
  match session.run_op("stats", target_id=gpu) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"renderer\":\"WebGPU (Test)\""))
      assert_true(s.contains("\"gpu_backend\":\"webgpu\""))
      assert_true(s.contains("\"batchPresents\":2"))
    }
    _ => fail("stats")
  }
  // A failing renderer falls back to Cairo and reports why.
  @UiGpu.install_gpu_batch_renderer({
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { "WebGPU (Broken)" },
    present: fn(_n, _s, _w, _h, _sc, _b) { Err("device lost") },
    release: fn(_node) { () },
  })
  ignore(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(gtk_gpu_test_batch(0.0, 0.0, 1.0)),
    ),
  )
  let (_, _, blue) = reg.readback_rgba(gpu).unwrap()
  assert_eq(gtk_gpu_px(blue, 40, 5, 5), (0, 0, 255, 255))
  assert_eq(reg.renderer_of(gpu), Some("Cairo"))
  assert_eq(reg.renderer_error_of(gpu), "device lost")
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
  // present_rgba uploads premultiplied RGBA8 at the pixel size.
  assert_eq(
    session.run_op(
      "present_rgba",
      target_id=gpu,
      arg=Bytes(Bytes::make(40 * 20 * 4, b'\x80')),
    ),
    Ok(Bool(true)),
  )
  assert_true(
    session.run_op("present_rgba", target_id=gpu, arg=Bytes(b"\x00")) is Err(_),
  )
  session.dispose()
  win.destroy()
}

///|
test "Pango canvas text shapes whole runs and rasterizes coverage masks" {
  if !@Gtk.init_check() {
    return
  }
  let text = PangoCanvasText::new(max_runs=16)
  let glyphs = @UiCanvas.CanvasTextRasterizer::shape_text(
    text, "Hi AV", 16.0, 400,
  )
  // One atlas entry per run (Pango shapes and kerns it), at the pen origin;
  // the same string interns to the same id, blank runs draw nothing.
  assert_eq(glyphs.length(), 1)
  assert_eq((glyphs[0].x, glyphs[0].y), (0.0, 0.0))
  let again = @UiCanvas.CanvasTextRasterizer::shape_text(
    text, "Hi AV", 12.0, 700,
  )
  assert_eq(again[0].id, glyphs[0].id)
  assert_eq(@UiCanvas.CanvasTextRasterizer::shape_text(text, "  ", 16.0, 400), [])
  let mask = @UiCanvas.CanvasTextRasterizer::rasterize_glyph(
    text,
    glyphs[0].id,
    16.0,
    400,
    2.0,
    0.0,
  ).unwrap()
  assert_eq(mask.coverage.length(), mask.width * mask.height)
  assert_true(mask.top > 0 && mask.left < 0)
  // The whole run: wider than four 16px glyphs at 2x.
  assert_true(mask.width > 4 * 16)
  // A quarter-pixel phase moves ink right.
  let shifted = @UiCanvas.CanvasTextRasterizer::rasterize_glyph(
    text,
    glyphs[0].id,
    16.0,
    400,
    2.0,
    0.5,
  ).unwrap()
  assert_true(shifted.coverage != mask.coverage)
  // Dynamic text: past `max_runs` the next frame start drops the table and
  // bumps the id generation; stale ids rasterize nothing.
  let gen0 = @UiCanvas.CanvasTextRasterizer::begin_text_frame(text)
  for i in 0..<20 {
    ignore(@UiCanvas.CanvasTextRasterizer::shape_text(text, "t\{i}", 12.0, 400))
  }
  assert_eq(text.run_count(), 21)
  let gen1 = @UiCanvas.CanvasTextRasterizer::begin_text_frame(text)
  assert_true(gen1 != gen0)
  assert_eq(text.run_count(), 0)
  assert_eq(
    @UiCanvas.CanvasTextRasterizer::rasterize_glyph(
      text,
      glyphs[0].id,
      16.0,
      400,
      2.0,
      0.0,
    ),
    None,
  )
  let mut inked = 0
  for b in mask.coverage {
    if b.to_int() > 128 {
      inked += 1
    }
  }
  assert_true(inked > 20)
  assert_eq(@UiCanvas.CanvasTextRasterizer::text_backend_name(text), "Pango")
}

///|
test "GTK root clips oversized content instead of growing the window" {
  if !@Gtk.init_check() {
    return
  }
  let win = @Gtk.Window::new()
  let (surface, session) = mount_window_session(win)
  session.begin_batch()
  let root = session.root_node().id
  let big = session.create_node(VStack)
  session.set_class(big, "w-[5000px] h-[4000px]")
  session.insert_before(root, big)
  session.end_batch()
  session.relayout()
  // The layout placed a 5000x4000 child, but the root box (the window's
  // child) still asks for no more than a minimal size.
  let (min_w, _, _, _) = surface.root_box.measure(Horizontal, -1)
  let (min_h, _, _, _) = surface.root_box.measure(Vertical, -1)
  assert_true(min_w < 100 && min_h < 100)
  // click_testid delivers a button press synchronously.
  let presses : Array[Int32] = []
  session.begin_batch()
  let btn = session.create_node(Button)
  session.set_prop(btn, TestId("go"))
  session.insert_before(root, btn)
  session.end_batch()
  session.relayout()
  session.set_event_listener(
    btn,
    has_events=true,
    Some(fn(ev) { if ev is Press { presses.push(1) } }),
  )
  assert_true(surface.click_testid("go"))
  assert_eq(presses.length(), 1)
  assert_true(!surface.click_testid("missing"))
  surface.close()
}
