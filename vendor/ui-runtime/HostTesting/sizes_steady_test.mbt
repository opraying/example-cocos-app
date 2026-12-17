///|
fn make_sizes_steady_fixture() -> (
  @HostTesting.MockNativeHost,
  @UiHost.UiHostSession[Int32],
  Int32,
  Int32,
) {
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=400.0,
    viewport_h=300.0,
  )
  let session = @UiHost.UiHostSession::new(mock.host_ops())
  session.begin_batch()
  let col = session.create_node(VStack)
  session.set_class(col, "flex flex-col w-full h-full items-start")
  let box_a = session.create_node(VStack)
  session.set_prop(box_a, TestId("box-a"))
  session.set_class(box_a, "w-[100px] h-[40px] shrink-0")
  let box_b = session.create_node(VStack)
  session.set_prop(box_b, TestId("box-b"))
  session.set_class(box_b, "w-[100px] h-[40px] shrink-0")
  session.insert_before(session.root_id(), col)
  session.insert_before(col, box_a)
  session.insert_before(col, box_b)
  session.end_batch()
  (mock, session, box_a, box_b)
}

///|
test "SizesSteadyAudit passes steady frames and catches Jump" {
  let (_mock, session, box_a, _box_b) = make_sizes_steady_fixture()
  let audit = @HostTesting.SizesSteadyAudit::new(
    jump_tol_px=20.0,
    max_vel_px_per_s=4000.0,
  )

  // Baseline + gentle 8px step over 100ms stays clean (vel = 80px/s).
  assert_eq(audit.step(session, 0.0).length(), 0)
  session.begin_batch()
  session.set_class(box_a, "w-[108px] h-[40px] shrink-0")
  session.end_batch()
  assert_eq(audit.step(session, 100.0).length(), 0)

  // Sudden 30px width jump over 200ms (vel = 150px/s) triggers Jump only.
  session.begin_batch()
  session.set_class(box_a, "w-[138px] h-[40px] shrink-0")
  session.end_batch()
  let faults = audit.step(session, 300.0)
  assert_eq(faults.length(), 1)
  assert_eq(faults[0].kind, @HostTesting.SizesFaultKind::Jump)
  assert_eq(faults[0].axis, @HostTesting.SizesAxis::Width)
  assert_eq(faults[0].node_id, box_a)
  assert_eq(faults[0].testid, "box-a")
  assert_eq(audit.faults().length(), 1)
  session.dispose()
}

///|
test "SizesSteadyAudit catches VelocitySpike without exceeding jump_tol" {
  let (_mock, session, box_a, _box_b) = make_sizes_steady_fixture()
  let audit = @HostTesting.SizesSteadyAudit::new(
    jump_tol_px=50.0,
    max_vel_px_per_s=2000.0,
  )
  assert_eq(audit.step(session, 0.0).length(), 0)

  // 20px width shift in 4ms => 5000px/s (> 2000px/s), still < 50px jump_tol.
  session.begin_batch()
  session.set_class(box_a, "w-[120px] h-[40px] shrink-0")
  session.end_batch()
  let faults = audit.step(session, 4.0)
  assert_eq(faults.length(), 1)
  assert_eq(faults[0].kind, @HostTesting.SizesFaultKind::VelocitySpike)
  assert_eq(faults[0].axis, @HostTesting.SizesAxis::Width)
  assert_eq(faults[0].node_id, box_a)
  session.dispose()
}

///|
test "SizesSteadyAudit catches sawtooth Reversal across settled frames" {
  let (_mock, session, box_a, box_b) = make_sizes_steady_fixture()
  let audit = @HostTesting.SizesSteadyAudit::new(
    jump_tol_px=40.0,
    max_vel_px_per_s=4000.0,
    min_reversal_px=2.0,
    reversal_window_ms=100.0,
  )
  assert_eq(audit.step(session, 0.0).length(), 0)

  // Grow height by +10px (moves box_b Top down +10px too)
  session.begin_batch()
  session.set_class(box_a, "w-[100px] h-[50px] shrink-0")
  session.end_batch()
  assert_eq(audit.step(session, 30.0).length(), 0)

  // Immediately snap height back -10px within 30ms -> Reversal on box_a Height & box_b Top
  session.begin_batch()
  session.set_class(box_a, "w-[100px] h-[40px] shrink-0")
  session.end_batch()
  let faults = audit.step(session, 60.0)
  assert_eq(faults.length(), 2)
  assert_eq(faults[0].kind, @HostTesting.SizesFaultKind::Reversal)
  assert_eq(faults[0].node_id, box_a)
  assert_eq(faults[0].axis, @HostTesting.SizesAxis::Height)
  assert_eq(faults[1].kind, @HostTesting.SizesFaultKind::Reversal)
  assert_eq(faults[1].node_id, box_b)
  assert_eq(faults[1].axis, @HostTesting.SizesAxis::Top)
  session.dispose()
}

///|
test "SizesSteadyAudit honors exempt nodes, input_active grace window, and reset" {
  let (_mock, session, box_a, box_b) = make_sizes_steady_fixture()
  let audit = @HostTesting.SizesSteadyAudit::new(
    jump_tol_px=20.0,
    max_vel_px_per_s=4000.0,
    input_grace_ms=40.0,
  )
  audit.exempt(box_a)
  assert_eq(audit.step(session, 0.0).length(), 0)

  // Large jump on exempt box_a is ignored, while box_b shift during active drag
  // and within input_grace_ms is suppressed.
  session.begin_batch()
  session.set_class(box_a, "w-[180px] h-[90px] shrink-0")
  session.end_batch()
  assert_eq(audit.step(session, 16.0, input_active=true).length(), 0)

  // Still inside 40ms post-input grace window (t=48 - 16 = 32ms <= 40ms).
  session.begin_batch()
  session.set_class(box_b, "w-[160px] h-[40px] shrink-0")
  session.end_batch()
  assert_eq(audit.step(session, 48.0).length(), 0)

  // After grace window expires (t=200ms), non-exempt box_b jump IS reported.
  session.begin_batch()
  session.set_class(box_b, "w-[220px] h-[40px] shrink-0")
  session.end_batch()
  let faults = audit.step(session, 200.0)
  assert_eq(faults.length(), 1)
  assert_eq(faults[0].node_id, box_b)

  audit.reset()
  assert_eq(audit.faults().length(), 0)
  session.dispose()
}
