///|
test "PHASE10-CURSOR: CustomProp cursor/drag_cursor, resetCursorRects across resize, drag transition, and recycle cleanup" {
  let win = make_vibrant_window(
    title="Phase10 Cursor Test",
    width=480.0,
    height=320.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)

  session.begin_batch()
  let root = session.create_node(HStack)
  session.set_class(root, "w-full h-full")

  let divider = session.create_node(VStack)
  session.set_prop(divider, TestId("split-divider"))
  session.set_prop(divider, PanEnabled(true))
  session.set_raw_prop(divider, "cursor", Str("colResize"))
  session.set_class(divider, "w-[8px] h-full")

  let orbit = session.create_node(Custom("orbit"))
  session.set_prop(orbit, TestId("orbit-canvas"))
  session.set_prop(orbit, PanEnabled(true))
  session.set_raw_prop(orbit, "cursor", Str("openHand"))
  session.set_class(orbit, "w-[220px] h-[220px]")

  let handle = session.create_node(RowButton)
  session.set_prop(handle, TestId("drag-handle"))
  session.set_raw_prop(handle, "cursor", Str("pointer"))
  session.set_raw_prop(handle, "drag_cursor", Str("closedHand"))
  session.set_class(handle, "w-[80px] h-[40px]")

  session.insert_before(session.root_node().id, root)
  session.insert_before(root, divider)
  session.insert_before(root, orbit)
  session.insert_before(root, handle)
  session.end_batch()

  let div_v = surface
    .view_of(surface.node_by_testid("split-divider").unwrap())
    .unwrap()
  let orb_v = surface
    .view_of(surface.node_by_testid("orbit-canvas").unwrap())
    .unwrap()
  let hdl_v = surface
    .view_of(surface.node_by_testid("drag-handle").unwrap())
    .unwrap()

  win.reset_cursor_rects()
  assert_true(div_v.cursor() == Some(@AppKit.NSCursor::resize_left_right()))
  assert_true(orb_v.cursor() == Some(@AppKit.NSCursor::open_hand()))
  assert_true(hdl_v.cursor() == Some(@AppKit.NSCursor::pointing_hand()))

  // Auto-upgrade Grab(openHand) -> Grabbing(closedHand) during pan drag, plus explicit drag_cursor override.
  let orb_key = orb_v.as_object().raw_ptr().addr()
  let hdl_key = hdl_v.as_object().raw_ptr().addr()
  assert_true(
    view_drag_cursors.get(orb_key) == Some(@AppKit.NSCursor::closed_hand()),
  )
  assert_true(
    view_drag_cursors.get(hdl_key) == Some(@AppKit.NSCursor::closed_hand()),
  )

  // Resize divider & orbit and run reset_cursor_rects: cursor stays intact.
  session.begin_batch()
  session.set_class(divider, "w-[12px] h-full")
  session.set_class(orbit, "w-[260px] h-[240px]")
  session.end_batch()
  win.reset_cursor_rects()
  assert_true(div_v.cursor() == Some(@AppKit.NSCursor::resize_left_right()))
  assert_true(orb_v.cursor() == Some(@AppKit.NSCursor::open_hand()))

  // Simulate pan drag on orbit view and verify clean release back to openHand.
  let p0 = view_point_in_window(orb_v, 20.0, 20.0)
  let p1 = view_point_in_window(orb_v, 44.0, 24.0)
  orb_v
  .as_nsresponder()
  .mouse_down(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_down(), p0, 1.0, win),
  )
  assert_true(
    @AppKit.NSCursor::current_cursor() == @AppKit.NSCursor::closed_hand(),
  )
  orb_v
  .as_nsresponder()
  .mouse_dragged(
    make_test_mouse_event(
      @AppKit.NSEventType::left_mouse_dragged(),
      p1,
      1.016,
      win,
    ),
  )
  assert_true(
    @AppKit.NSCursor::current_cursor() == @AppKit.NSCursor::closed_hand(),
  )
  orb_v
  .as_nsresponder()
  .mouse_up(
    make_test_mouse_event(@AppKit.NSEventType::left_mouse_up(), p1, 1.032, win),
  )
  assert_true(
    @AppKit.NSCursor::current_cursor() == @AppKit.NSCursor::open_hand(),
  )

  // Destroy / recycle cleans up cursor tables completely.
  let div_key = div_v.as_object().raw_ptr().addr()
  session.dispose()
  assert_false(view_cursors.contains(div_key))
  assert_false(view_cursors.contains(orb_key))
  assert_false(view_drag_cursors.contains(orb_key))
  assert_false(view_drag_cursors.contains(hdl_key))
  surface.close()
}

///|
test "PHASE10-ZOOM: zoom_enabled CustomProp, zoom_testid dispatch, disabled guard, and cleanup" {
  let surface = AppKitSurface::new_headless(width=640.0, height=480.0)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let zoom_log : Array[@UiHostCore.ZoomGesture] = []

  session.begin_batch()
  let root = session.create_node(VStack)
  session.set_class(root, "w-full h-full")

  let stage = session.create_node(VStack)
  session.set_prop(stage, TestId("preview-stage"))
  session.set_raw_prop(stage, "zoom_enabled", Bool(true))
  session.set_class(stage, "w-[400px] h-[300px]")
  session.set_event_listener(
    stage,
    Some(fn(ev) {
      match ev.as_zoom() {
        Some(g) => zoom_log.push(g)
        None => ()
      }
    }),
  )

  let plain = session.create_node(VStack)
  session.set_prop(plain, TestId("plain-pane"))
  session.set_class(plain, "w-[200px] h-[100px]")

  session.insert_before(session.root_node().id, root)
  session.insert_before(root, stage)
  session.insert_before(root, plain)
  session.end_batch()

  let stage_id = surface.node_by_testid("preview-stage").unwrap()
  let stage_v = surface.view_of(stage_id).unwrap()
  let stage_key = stage_v.as_object().raw_ptr().addr()
  assert_true(view_zoom_handlers.contains(stage_key))

  // Pinch + Cmd+wheel ZoomGesture payloads round-trip cleanly; non-zoom node returns false.
  let g_pinch = @UiHostCore.ZoomGesture::make(
    phase=Start,
    source=Pinch,
    delta=0.15,
    x=180.0,
    y=120.0,
  )
  let g_wheel = @UiHostCore.ZoomGesture::make(
    phase=Move,
    source=Wheel,
    delta=-0.08,
    x=210.0,
    y=140.0,
  )
  assert_true(surface.zoom_testid("preview-stage", g_pinch))
  assert_true(surface.zoom_testid("preview-stage", g_wheel))
  assert_false(surface.zoom_testid("plain-pane", g_pinch))
  assert_eq(zoom_log, [g_pinch, g_wheel])

  // Disabled node drops zoom_testid dispatch cleanly.
  session.begin_batch()
  session.set_prop(stage, Disabled(true))
  session.end_batch()
  assert_false(surface.zoom_testid("preview-stage", g_pinch))

  // Disabling zoom_enabled or disposing session removes view_zoom_handlers entry.
  session.begin_batch()
  session.set_raw_prop(stage, "zoom_enabled", Bool(false))
  session.end_batch()
  assert_false(view_zoom_handlers.contains(stage_key))

  session.dispose()
  surface.close()
}

///|
test "PHASE10-IOSURFACE: AppKitIOSurfacePublisher window & RGBA publish, lookup, CALayer/CAMetalLayer/MTLTexture import, and dispose" {
  let win = make_vibrant_window(
    title="Phase10 IOSurface Test",
    width=320.0,
    height=200.0,
    fit_screen=false,
  )
  let (surface, session) = mount_session(win)
  let gpu_reg = register_gpu_view(surface, session)

  session.begin_batch()
  let root = session.create_node(VStack)
  session.set_class(root, "w-full h-full bg-blue-500 p-4")
  let gpu = session.create_node(Custom("gpu"))
  session.set_prop(gpu, TestId("mirror-gpu"))
  session.set_class(gpu, "w-[160px] h-[100px]")
  session.insert_before(session.root_node().id, root)
  session.insert_before(root, gpu)
  session.end_batch()

  // 1. Standalone RGBA8 global IOSurface publish + lookup + layer import.
  let pub_ = AppKitIOSurfacePublisher::new()
  let pixels = Bytes::make(16 * 8 * 4, b'\xFF')
  guard pub_.publish_rgba8(16, 8, pixels) is Some(sid1) else {
    fail("expected valid IOSurfaceID from publish_rgba8")
  }
  assert_true(sid1 != 0U)
  assert_eq(pub_.surface_id(), sid1)
  assert_eq(pub_.dimensions(), (16, 8))
  guard lookup_iosurface(sid1) is Some(looked1) else {
    fail("expected lookup_iosurface to succeed")
  }
  assert_eq(looked1.raw().width(), 16UL)
  assert_eq(looked1.raw().height(), 8UL)
  looked1.release()

  let stand_layer = @QuartzCore.CALayer::layer()
  assert_true(present_iosurface_id_on_layer(stand_layer, sid1))
  assert_true(stand_layer.contents() is Some(_))
  assert_false(present_iosurface_id_on_layer(stand_layer, 0U))
  assert_true(lookup_iosurface(0U) is None)

  // 2. Publish live AppKit window content into global IOSurface & mirror into CAMetalLayer node.
  guard surface.publish_window_iosurface(pub_) is Some(win_frame) else {
    fail("expected publish_window_iosurface frame")
  }
  assert_true(win_frame.surface_id != 0U)
  assert_true(win_frame.pixel_width > 0 && win_frame.pixel_height > 0)
  assert_true(win_frame.scale >= 1.0)

  session.begin_batch()
  session.set_raw_prop(gpu, "contents_gravity", Str("resize"))
  session.set_raw_prop(
    gpu,
    "iosurface_id",
    Num(win_frame.surface_id.to_double()),
  )
  session.end_batch()

  let gpu_host = surface.node_by_testid("mirror-gpu").unwrap()
  let ml = gpu_reg.metal_layer_of(gpu_host).unwrap()
  assert_true(ml.as_calayer().contents() is Some(_))
  assert_eq(gpu_reg.iosurface_id_of(gpu_host), win_frame.surface_id)

  // Also test imperative registry & run_op import.
  assert_eq(
    session.run_op(
      "present_iosurface",
      target_id=gpu,
      arg=Num(win_frame.surface_id.to_double()),
    ),
    Ok(Bool(true)),
  )
  assert_true(gpu_reg.present_iosurface_id(gpu_host, win_frame.surface_id))

  // Verify Metal texture import when a default Metal device exists.
  match @Metal.mtl_create_system_default_device() {
    Some(dev) =>
      assert_true(
        import_iosurface_as_mtl_texture(dev, win_frame.surface_id) is Some(_),
      )
    None => ()
  }

  pub_.dispose()
  assert_eq(pub_.surface_id(), 0U)
  assert_eq(pub_.dimensions(), (0, 0))
  assert_true(pub_.iosurface() is None)

  session.dispose()
  surface.close()
}

///|
test "AppKitSurface::capture_frame_rgba and capture_frame_png return valid pixel & PNG frames" {
  let surface = AppKitSurface::new_headless(width=120.0, height=80.0)
  match surface.capture_frame_rgba() {
    Ok((w, h, scale, rgba)) => {
      assert_true(w > 0 && h > 0)
      assert_true(scale >= 1.0)
      assert_eq(rgba.length(), w * h * 4)
    }
    Err(e) => fail("capture_frame_rgba failed: \{e}")
  }
  match surface.capture_frame_png() {
    Ok((w, h, scale, png)) => {
      assert_true(w > 0 && h > 0)
      assert_true(scale >= 1.0)
      assert_true(png.length() > 8)
      assert_eq(png[0], b'\x89')
      assert_eq(png[1], b'P')
      assert_eq(png[2], b'N')
      assert_eq(png[3], b'G')
    }
    Err(e) => fail("capture_frame_png failed: \{e}")
  }
  surface.close()
}
