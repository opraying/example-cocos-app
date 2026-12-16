///|
test "HostDom register_default_plugins drives canvas and gpu views together" {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  register_default_plugins(surface, session)

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 40.0, 20.0, 0.2, 0.6, 0.9, a=1.0)

  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_raw_prop(canvas, "width", Num(40.0))
  session.set_raw_prop(canvas, "height", Num(20.0))
  session.set_raw_prop(canvas, "scale", Num(1.0))
  session.set_raw_prop(canvas, "batch", Bytes(batch.to_bytes()))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)

  let gpu = session.create_node(Custom("gpu"))
  session.set_raw_prop(gpu, "width", Num(240.0))
  session.set_raw_prop(gpu, "height", Num(160.0))
  session.set_raw_prop(gpu, "scale", Num(1.0))
  session.set_node_events(gpu, true)
  session.insert_before(root, gpu)
  session.end_batch()

  assert_true(events.contains("\{canvas}:rendered:3"))
  assert_true(events.contains("\{gpu}:ready:3"))
  assert_true(events.contains("\{gpu}:resize:5"))

  match session.run_op("gpu:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("dom-webgpu"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected gpu:info")
  }
  match session.run_op("surface_info", target_id=gpu) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"pixelWidth\":240"))
      assert_true(s.contains("\"pixelHeight\":160"))
    }
    _ => fail("unexpected surface_info")
  }
  assert_eq(
    session.run_op("configure", target_id=gpu, arg=Str("rgba8unorm")),
    Ok(Str("rgba8unorm")),
  )
  assert_eq(session.run_op("clear", target_id=gpu), Ok(Bool(true)))

  session.dispose()
  surface.close()
}

///|
test "HostDom register_gpu_view fires surface lifecycle callbacks with element and handle" {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  let lifecycle : Array[String] = []
  register_gpu_view(
    surface,
    session,
    on_surface_ready=fn(ev) {
      lifecycle.push(
        "ready:\{ev.host_node_id}:\{ev.handle}:\{ev.pixel_width}x\{ev.pixel_height}",
      )
    },
    on_surface_resize=fn(ev) {
      lifecycle.push(
        "resize:\{ev.host_node_id}:\{ev.handle}:\{ev.pixel_width}x\{ev.pixel_height}",
      )
    },
    on_surface_destroy=fn(id, handle) {
      lifecycle.push("destroy:\{id}:\{handle}")
    },
  )

  session.begin_batch()
  let root = session.root_node().id
  let gpu = session.create_node(Custom("gpu"))
  session.set_raw_prop(gpu, "width", Num(120.0))
  session.set_raw_prop(gpu, "height", Num(80.0))
  session.set_raw_prop(gpu, "scale", Num(1.0))
  session.set_raw_prop(gpu, "handle", Num(7.0))
  session.insert_before(root, gpu)
  session.end_batch()

  let live_gpu = session.get_node(gpu).unwrap().node
  session.dispose()
  surface.close()

  assert_eq(lifecycle, [
    "ready:\{live_gpu}:7:120x80",
    "resize:\{live_gpu}:7:120x80",
    "destroy:\{live_gpu}:7",
  ])
}
