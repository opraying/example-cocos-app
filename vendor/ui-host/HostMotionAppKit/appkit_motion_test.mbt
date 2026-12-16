///|
fn subview_count(
  surface : @HostAppKit.AppKitSurface,
  host_node : Int32,
) -> Int32 {
  match surface.view_of(host_node) {
    Some(v) => v.subviews().len()
    None => -1
  }
}

///|
fn pump_main_run_loop(seconds : Double) -> Unit {
  @Foundation.NSRunLoop::main_run_loop().run_until_date(
    @Foundation.NSDate::date_with_time_interval_since_now(seconds),
  )
}

///|
fn retiring_card_session(
  surface : @HostAppKit.AppKitSurface,
) -> (@UiHost.UiHostSession[Int32], Int32, Int32) {
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    window_key=surface.window_key(),
  )
  session.begin_batch()
  let container = session.create_node(VStack)
  session.set_prop(container, Width(200.0))
  session.set_prop(container, Height(100.0))
  let card = session.create_node(VStack)
  session.set_prop(card, Width(120.0))
  session.set_prop(card, Height(40.0))
  session.set_prop(card, TestId("leaving-card"))
  session.set_prop(card, CustomProp("__presence_exit", Str("fade")))
  session.set_prop(
    card,
    CustomProp(
      "__presence_transition",
      Str(@UiHostCore.anim_timing(duration_ms=120.0, easing=EaseOut).encode()),
    ),
  )
  session.insert_before(session.root_id(), container)
  session.insert_before(container, card)
  session.end_batch()
  session.flush()
  (session, container, card)
}

///|
test "AppKitMotion presence exit keeps the view through the fade, then detaches it" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=320.0,
    height=200.0,
  )
  let motion = @HostMotionAppKit.AppKitMotion::attach(surface)
  let (session, container, card) = retiring_card_session(surface)
  let container_host = session.host_node_of(container).unwrap()
  assert_eq(subview_count(surface, container_host), 1)
  session.begin_batch()
  session.destroy_node(card)
  session.end_batch()
  session.flush()
  assert_eq(motion.stats().retire_anims, 1)
  // The leaving card is no longer addressable, but still fading out.
  assert_true(surface.node_by_testid("leaving-card") is None)
  assert_eq(subview_count(surface, container_host), 1)
  // No further animation runs; the completion block or the deadline timer
  // finalizes it.
  pump_main_run_loop(0.6)
  assert_eq(subview_count(surface, container_host), 0)
  session.dispose()
}

///|
test "AppKitMotion destroying the parent mid-exit tears the leaving card down" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=320.0,
    height=200.0,
  )
  ignore(@HostMotionAppKit.AppKitMotion::attach(surface))
  let (session, container, card) = retiring_card_session(surface)
  session.begin_batch()
  session.destroy_node(card)
  session.end_batch()
  session.begin_batch()
  session.destroy_node(container)
  session.end_batch()
  session.flush()
  // A late deadline for the cancelled retire is a no-op.
  pump_main_run_loop(0.4)
  assert_eq(session.children_of(session.root_id()), [])
  session.dispose()
}

///|
test "Wave5C [P1-3]: direct motion.backend.apply stays tracked by presentation_frame and cancel_node" {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=320.0,
    height=200.0,
  )
  let motion = @HostMotionAppKit.AppKitMotion::attach(surface)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    window_key=surface.window_key(),
  )
  session.begin_batch()
  let box = session.create_node(VStack)
  session.set_prop(box, Width(100.0))
  session.set_prop(box, Height(40.0))
  session.insert_before(session.root_id(), box)
  session.end_batch()
  session.flush()

  let node_id = session.host_node_of(box).unwrap()
  motion.backend.apply(node_id, [
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(1.0),
      to=Scalar(0.25),
      curve=@MotionCurve.Curve::timing(0.5, ease=Linear),
    ),
  ])
  let ops = motion.motion_ops()
  assert_true((ops.presentation_frame)(node_id) is Some(_))
  let layer = surface.view_of(node_id).unwrap().ensure_layer().unwrap()
  assert_true(layer.animation_keys() is Some(_))
  (ops.cancel_node)(node_id)
  assert_true(layer.animation_keys() is None)
  session.dispose()
}
