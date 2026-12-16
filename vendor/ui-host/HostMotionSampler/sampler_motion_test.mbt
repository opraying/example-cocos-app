///|
test "HostMotionSampler interpolates layout frames through UiHostSession" {
  let sampler = @HostMotionSampler.SamplerMotion::new()
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=300.0,
    viewport_h=200.0,
  )
  mock.set_motion_ops(Some(sampler.motion_ops()))
  let ops = mock.host_ops()
  let session = @UiHost.UiHostSession::new(ops)
  session.begin_batch()
  let box = session.create_node(VStack)
  session.set_prop(box, Width(80.0))
  session.set_prop(box, Height(40.0))
  session.set_prop(
    box,
    CustomProp(
      "__motion_transition",
      Str(@UiHostCore.anim_timing(duration_ms=100.0, easing=Linear).encode()),
    ),
  )
  session.set_prop(box, CustomProp("__motion_layout", Bool(true)))
  session.insert_before(session.root_node().id, box)
  session.end_batch()

  session.begin_batch()
  session.set_prop(box, Height(120.0))
  session.end_batch()

  ignore(sampler.step(0.05))
  match session.host_node_of(box) {
    Some(nid) => {
      let mid = sampler.motion_ops().presentation_frame
      match mid(nid) {
        Some(r) => assert_true(r.h > 45.0 && r.h < 115.0)
        None => fail("expected in-flight presentation frame")
      }
    }
    None => fail("missing box node")
  }
  ignore(sampler.step(0.06))
  session.dispose()
}

///|
test "HostMotionSampler handles mid-flight interruption, slow-mo playback_rate, advance_to, on_retire_start, and keyframes" {
  let retired_nodes : Array[Int32] = []
  let sampler = @HostMotionSampler.SamplerMotion::new(on_retire_start=fn(nid) {
    retired_nodes.push(nid)
  })
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  mock.set_motion_ops(Some(sampler.motion_ops()))
  let session = @UiHost.UiHostSession::new(mock.host_ops())

  session.begin_batch()
  let box = session.create_node(VStack)
  session.set_prop(box, Width(100.0))
  session.set_prop(box, Height(40.0))
  session.set_prop(box, ClassName("animate-pulse"))
  session.set_prop(
    box,
    CustomProp(
      "__motion_transition",
      Str(@UiHostCore.anim_timing(duration_ms=200.0, easing=Linear).encode()),
    ),
  )
  session.set_prop(box, CustomProp("__motion_layout", Bool(true)))
  session.set_prop(box, CustomProp("__presence_exit", Str("fade")))
  session.insert_before(session.root_node().id, box)
  session.end_batch()
  session.flush()

  let box_host = session.host_node_of(box).unwrap()
  assert_eq(
    sampler.active_keyframe_animation(box_host),
    Some("pulse 2s cubic-bezier(0.4, 0, 0.6, 1) infinite"),
  )

  // Start A(40) -> B(160) over 200ms.
  session.begin_batch()
  session.set_prop(box, Height(160.0))
  session.end_batch()
  session.flush()

  // Slow-mo 0.5x: stepping 0.16s advances animation clock by 0.08s (40% progress -> h = 88).
  sampler.set_playback_rate(0.5)
  assert_eq(sampler.playback_rate(), 0.5)
  ignore(sampler.step(0.16))
  assert_true((sampler.clock() - 0.08).abs() < 1.0e-9)
  let h_before_retarget = (sampler.motion_ops().presentation_frame)(box_host).unwrap().h
  assert_true(h_before_retarget > 80.0 && h_before_retarget < 100.0)

  // Interrupt mid-flight and retarget to C(60): presentation height must remain continuous.
  sampler.set_playback_rate(1.0)
  session.begin_batch()
  session.set_prop(box, Height(60.0))
  session.end_batch()
  session.flush()
  let h_immediately_after = (sampler.motion_ops().presentation_frame)(box_host).unwrap().h
  assert_true((h_immediately_after - h_before_retarget).abs() < 2.0)

  ignore(sampler.advance_to(0.40))
  assert_true((sampler.clock() - 0.40).abs() < 1.0e-9)
  let h_settled = (sampler.motion_ops().presentation_frame)(box_host).unwrap().h
  assert_true((h_settled - 60.0).abs() < 0.5)

  // Retire triggers on_retire_start and clears on advance_to finish.
  session.begin_batch()
  session.destroy_node(box)
  session.end_batch()
  assert_eq(retired_nodes, [box_host])
  ignore(sampler.advance_to(1.0))
  session.dispose()
}
