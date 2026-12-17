///|
test "HostTesting register_default_plugins runs canvas and gpu views together" {
  let host = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(host.host_ops())
  @HostTesting.register_default_plugins(host, session)

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  let batch = @UiCanvas.DrawBatchBuilder::new()
  batch.fill_rect(0.0, 0.0, 32.0, 32.0, 1.0, 0.0, 0.0, a=1.0)

  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_class(canvas, "w-[32px] h-[32px]")
  session.set_raw_prop(canvas, "batch", Bytes(batch.to_bytes()))
  session.set_node_events(canvas, true)
  session.insert_before(root, canvas)

  let gpu = session.create_node(Custom("gpu"))
  session.set_class(gpu, "w-[120px] h-[90px]")
  session.set_node_events(gpu, true)
  session.insert_before(root, gpu)
  session.end_batch()

  assert_true(events.contains("\{canvas}:rendered:3"))
  assert_true(events.contains("\{gpu}:ready:3"))
  assert_true(events.contains("\{gpu}:resize:5"))

  match session.run_op("gpu:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("testing-gpu"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected gpu:info")
  }
  match session.run_op("surface_info", target_id=gpu) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"pixelWidth\":120"))
      assert_true(s.contains("\"pixelHeight\":90"))
    }
    _ => fail("unexpected surface_info")
  }
  assert_eq(
    session.run_op("configure", target_id=gpu, arg=Str("rgba8unorm-srgb")),
    Ok(Str("rgba8unorm-srgb")),
  )
  assert_eq(
    session.run_op(
      "present_rgba",
      target_id=gpu,
      arg=Bytes(b"\xFF\x00\x00\xFF"),
    ),
    Ok(Bool(true)),
  )
  assert_eq(session.run_op("clear", target_id=gpu), Ok(Bool(true)))
  session.dispose()
}

///|
test "HostTesting register_gpu_view fires surface lifecycle callbacks across Native+JS" {
  let host = @HostTesting.MockNativeHost::new()
  let session = @UiHost.UiHostSession::new(host.host_ops())
  let lifecycle : Array[String] = []
  @HostTesting.register_gpu_view(
    host,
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
  session.set_class(gpu, "w-[120px] h-[90px]")
  session.set_raw_prop(gpu, "handle", Num(11.0))
  session.insert_before(root, gpu)
  session.end_batch()

  let live_gpu = session.get_node(gpu).unwrap().node
  session.begin_batch()
  session.set_class(gpu, "w-[240px] h-[180px]")
  session.end_batch()
  session.dispose()

  assert_eq(lifecycle, [
    "ready:\{live_gpu}:11:120x90",
    "resize:\{live_gpu}:11:120x90",
    "resize:\{live_gpu}:11:240x180",
    "destroy:\{live_gpu}:11",
  ])
}
