///|
fn rgba_pixel_at(
  rgba : Bytes,
  width : Int32,
  x : Int32,
  y : Int32,
) -> (Int32, Int32, Int32, Int32) {
  let off = (y * width + x) * 4
  (
    rgba[off].to_int(),
    rgba[off + 1].to_int(),
    rgba[off + 2].to_int(),
    rgba[off + 3].to_int(),
  )
}

///|
test "HostAppKit 2D Canvas plugin renders HDB1 onto CALayer and supports readback_rgba" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=320.0,
    height=240.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  @HostAppKit.register_canvas_view(surface, session)

  let rendered_events : Array[String] = []
  let _ = session.add_global_event_sink(fn(node_id, ev) {
    match ev {
      Custom(name, args) =>
        rendered_events.push("\{node_id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 160.0, 120.0, 0.08, 0.2, 0.85, a=1.0)
  batch.fill_circle(80.0, 60.0, 30.0, 1.0, 0.05, 0.05, a=1.0)
  batch.draw_line(0.0, 0.0, 160.0, 120.0, 2.0, 1.0, 1.0, 1.0, a=1.0)
  batch.draw_text("Hi", 12.0, 24.0, 14.0, 1.0, 1.0, 1.0, a=1.0, font_weight=700)

  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_class(canvas, "w-[160px] h-[120px]")
  session.set_raw_prop(canvas, "batch", Bytes(batch.to_bytes()))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)
  session.end_batch()

  assert_eq(rendered_events, ["\{canvas}:rendered:3"])

  let info = match session.run_op("canvas:info") {
    Ok(Str(s)) => s
    _ => fail("unexpected canvas:info")
  }
  assert_true(info.contains("appkit-cg"))
  assert_true(info.contains("\"nodes\":1"))

  let stats = match session.run_op("stats", target_id=canvas) {
    Ok(Str(s)) => s
    _ => fail("unexpected stats")
  }
  assert_true(stats.contains("appkit-cg"))
  assert_true(stats.contains("\"renders\":1"))
  // One `backend` key (the host canvas); the selected renderer backend is
  // `gpu_backend`.
  assert_eq(stats.split("\"backend\":").count(), 2)
  assert_true(stats.contains("\"gpu_backend\":\"native\""))

  let rgba = match session.run_op("readback_rgba", target_id=canvas) {
    Ok(Bytes(bs)) => bs
    _ => fail("unexpected readback_rgba")
  }
  assert_eq(rgba.length(), 160 * 120 * 4)

  // `(80, 48)` is inside the red circle off the diagonal line; `(80, 60)` is white from `draw_line`.
  let (cr, cg, cb, ca) = rgba_pixel_at(rgba, 160, 80, 48)
  assert_true(cr > 200 && cg < 50 && cb < 50 && ca > 240)
  let (lr, lg, lb, la) = rgba_pixel_at(rgba, 160, 80, 60)
  assert_true(lr > 200 && lg > 200 && lb > 200 && la > 240)
  let (br, bg, bb, ba) = rgba_pixel_at(rgba, 160, 4, 10)
  assert_true(bb > br + 100 && br < 40 && bg < 80 && ba > 240)

  // Incremental update via typed node command `set_batch`
  let green = @UiCanvas.DrawBatchBuilder::new()
  green.fill_rect(0.0, 0.0, 160.0, 120.0, 0.05, 0.9, 0.1, a=1.0)
  let ops2 = match
    session.run_op("set_batch", target_id=canvas, arg=Bytes(green.to_bytes())) {
    Ok(Num(n)) => n
    _ => fail("unexpected set_batch")
  }
  assert_true(ops2 >= 1.0)
  let rgba2 = match session.run_op("readback_rgba", target_id=canvas) {
    Ok(Bytes(bs)) => bs
    _ => fail("unexpected second readback_rgba")
  }
  let (gr, gg, gb, ga) = rgba_pixel_at(rgba2, 160, 80, 60)
  assert_true(gg > 200 && gr < 40 && gb < 60 && ga > 240)

  assert_eq(session.run_op("clear", target_id=canvas), Ok(Bool(true)))
  session.dispose()
  surface.close()
}

///|
test "HostAppKit canvas emits Custom resize on frame size change only" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=360.0,
    height=300.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  @HostAppKit.register_canvas_view(surface, session)

  let resize_events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom("resize", [Num(w), Num(h)]) =>
        resize_events.push("\{id}:\{w}x\{h}")
      _ => ()
    }
  })

  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_class(canvas, "w-[200px] h-[160px]")
  session.set_raw_prop(canvas, "resize_enabled", Bool(true))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)
  session.end_batch()

  assert_eq(resize_events, ["\{canvas}:200x160"])

  // Second flush with unchanged size emits nothing
  session.flush()
  assert_eq(resize_events, ["\{canvas}:200x160"])

  // Canvas resize emits new dimensions
  session.begin_batch()
  session.set_class(canvas, "w-[320px] h-[240px]")
  session.end_batch()
  assert_eq(resize_events, ["\{canvas}:200x160", "\{canvas}:320x240"])

  session.dispose()
  surface.close()
}
