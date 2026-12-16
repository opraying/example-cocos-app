///|
test "HostAppKit CAMetalLayer GPU plugin creates CAMetalLayer, tracks drawable size, and handles surface ops" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=400.0,
    height=300.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let registry = @HostAppKit.register_gpu_view(surface, session)

  let events : Array[String] = []
  let _ = session.add_global_event_sink(fn(id, ev) {
    match ev {
      Custom(name, args) => events.push("\{id}:\{name}:\{args.length()}")
      _ => ()
    }
  })

  session.begin_batch()
  let root = session.root_node().id
  let gpu = session.create_node(Custom("gpu"))
  session.set_class(gpu, "w-[240px] h-[160px]")
  session.set_node_events(gpu, true)
  session.insert_before(root, gpu)
  session.end_batch()

  assert_eq(events, ["\{gpu}:ready:3", "\{gpu}:resize:5"])
  assert_eq(registry.node_count(), 1)

  let live_gpu = session.get_node(gpu).unwrap()
  match registry.metal_layer_of(live_gpu.node) {
    Some(ml) => {
      let sz = ml.drawable_size()
      assert_eq(sz.width, 240.0)
      assert_eq(sz.height, 160.0)
      assert_true(ml.device() is Some(_))
    }
    None => fail("expected CAMetalLayer registered for gpu node")
  }
  assert_eq(registry.drawable_size_of(live_gpu.node), Some((240.0, 160.0)))

  match session.run_op("gpu:info") {
    Ok(Str(s)) => {
      assert_true(s.contains("appkit-metal"))
      assert_true(s.contains("\"nodes\":1"))
    }
    _ => fail("unexpected gpu:info")
  }
  match session.run_op("surface_info", target_id=gpu) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"pixelWidth\":240"))
      assert_true(s.contains("\"pixelHeight\":160"))
      assert_true(s.contains("\"format\":\"bgra8unorm\""))
    }
    _ => fail("unexpected surface_info")
  }
  assert_eq(
    session.run_op("configure", target_id=gpu, arg=Str("rgba8unorm")),
    Ok(Str("rgba8unorm")),
  )
  let px = Bytes::make(240 * 160 * 4, b'\x80')
  assert_eq(
    session.run_op("present_rgba", target_id=gpu, arg=Bytes(px)),
    Ok(Bool(true)),
  )
  assert_eq(session.run_op("clear", target_id=gpu), Ok(Bool(true)))

  session.dispose()
  surface.close()
}

///|
test "HostAppKit register_gpu_view fires surface lifecycle callbacks with CAMetalLayer and handle" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=400.0,
    height=300.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let lifecycle : Array[String] = []
  let _ = @HostAppKit.register_gpu_view(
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
  session.set_class(gpu, "w-[200px] h-[100px]")
  session.set_raw_prop(gpu, "handle", Num(42.0))
  session.insert_before(root, gpu)
  session.end_batch()

  let live_gpu = session.get_node(gpu).unwrap().node
  session.begin_batch()
  session.set_class(gpu, "w-[300px] h-[150px]")
  session.end_batch()
  session.dispose()
  surface.close()

  assert_eq(lifecycle, [
    "ready:\{live_gpu}:42:200x100",
    "resize:\{live_gpu}:42:200x100",
    "resize:\{live_gpu}:42:300x150",
    "destroy:\{live_gpu}:42",
  ])
}
