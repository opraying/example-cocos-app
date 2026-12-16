///|
test "SamplerBackend parity: underdamped, critical, overdamped (zeta=2.0), and play_in match Curve::progress within < 1e-6" {
  let curves : Array[@MotionCurve.Curve] = [
    @MotionCurve.Curve::bouncy(),
    @MotionCurve.Curve::smooth(),
    @MotionCurve.Curve::spring(
      @MotionCore.Spring::new(stiffness=100.0, damping=40.0, mass=1.0),
    ),
    @MotionCurve.Curve::soft(seconds=0.3),
    @MotionCurve.Curve::pop(seconds=0.3),
  ]
  for i, curve in curves {
    let backend = @MotionUi.SamplerBackend::new()
    let id = (i + 1).to_int()
    backend.apply(id, [
      @MotionUi.Change::new(Opacity, from=Scalar(0.0), to=Scalar(1.0), curve~),
    ])
    assert_true(backend.has_active())
    let total = curve.total()
    let dt = total / 10.0
    let mut elapsed = 0.0
    for _ in 0..<9 {
      let updates = backend.step(dt)
      elapsed += dt
      assert_eq(updates.length(), 1)
      let got = match updates[0].value {
        Scalar(v) => v
        _ => -1.0
      }
      let want = curve.progress(elapsed)
      assert_true(
        (got - want).abs() < 1.0e-6,
        msg="curve \{i} at t=\{elapsed}: got=\{got} want=\{want}",
      )
    }
    // Final step reaches total -> emits landing value 1.0 and settles
    let last = backend.step(dt + 0.01)
    assert_eq(last.length(), 1)
    assert_eq(last[0].value, Scalar(1.0))
    assert_false(backend.has_active())
  }
}

///|
test "SamplerBackend Residual stacking and >2 folding matches Spike 2 invariant" {
  let backend = @MotionUi.SamplerBackend::new()
  let lin = @MotionCurve.Curve::timing(1.0, ease=Linear)

  // Impulse 1: (0, 20) -> (100, 20)
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(0.0, 20.0),
      to=Point(100.0, 20.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  assert_eq(backend.active_residual_count(1, Position), 1)

  // Impulse 2: (100, 20) -> (200, 20)
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(100.0, 20.0),
      to=Point(200.0, 20.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  assert_eq(backend.active_residual_count(1, Position), 2)

  // At t=0.5, both residuals contribute -50 each -> 200 - 50 - 50 = 100 (single merged update)
  let mid_updates = backend.step(0.5)
  assert_eq(mid_updates.length(), 1)
  match mid_updates[0].value {
    Point(x, y) => {
      assert_true((x - 100.0).abs() < 1.0e-6)
      assert_true((y - 20.0).abs() < 1.0e-6)
    }
    _ => fail("expected Point")
  }

  // Impulse 3 while 2 residuals are active -> folds into 1 FromPresentation from (100, 20) -> (300, 20)
  backend.apply(1, [
    @MotionUi.Change::new(
      Position,
      from=Point(200.0, 20.0),
      to=Point(300.0, 20.0),
      curve=lin,
      mode=Residual,
    ),
  ])
  assert_eq(backend.active_residual_count(1, Position), 0)
  // Step 0.5 along folded (100 -> 300) => x = 200
  let folded_mid = backend.step(0.5)
  assert_eq(folded_mid.length(), 1)
  match folded_mid[0].value {
    Point(x, y) => {
      assert_true((x - 200.0).abs() < 1.0e-6)
      assert_true((y - 20.0).abs() < 1.0e-6)
    }
    _ => fail("expected Point")
  }
}

///|
test "SamplerBackend mid-flight interruption continues smoothly without jumping back" {
  let backend = @MotionUi.SamplerBackend::new()
  let lin = @MotionCurve.Curve::timing(1.0, ease=Linear)
  backend.apply(10, [
    @MotionUi.Change::new(Opacity, from=Scalar(0.0), to=Scalar(1.0), curve=lin),
  ])
  let u1 = backend.step(0.4)
  assert_eq(u1.length(), 1)
  match u1[0].value {
    Scalar(v) => assert_true((v - 0.4).abs() < 1.0e-6)
    _ => fail("expected Scalar")
  }

  // Interrupt mid-flight towards 0.0; even though `from` says 1.0, FromPresentation starts from live 0.4
  backend.apply(10, [
    @MotionUi.Change::new(Opacity, from=Scalar(1.0), to=Scalar(0.0), curve=lin),
  ])
  let u2 = backend.step(0.5)
  assert_eq(u2.length(), 1)
  match u2[0].value {
    Scalar(v) => assert_true((v - 0.2).abs() < 1.0e-6, msg="got=\{v}")
    _ => fail("expected Scalar")
  }
}

///|
test "SamplerBackend presentation_rect returns live interpolated geometry in flight" {
  let backend = @MotionUi.SamplerBackend::new()
  let lin = @MotionCurve.Curve::timing(1.0, ease=Linear)
  assert_eq(backend.presentation_rect(5), None)
  backend.apply(5, [
    @MotionUi.Change::new(
      Position,
      from=Point(0.0, 0.0),
      to=Point(100.0, 50.0),
      curve=lin,
    ),
    @MotionUi.Change::new(
      Bounds,
      from=Point(40.0, 20.0),
      to=Point(120.0, 60.0),
      curve=lin,
    ),
  ])
  ignore(backend.step(0.25))
  let (x, y, w, h) = backend.presentation_rect(5).unwrap()
  assert_true((x - 25.0).abs() < 1.0e-6)
  assert_true((y - 12.5).abs() < 1.0e-6)
  assert_true((w - 60.0).abs() < 1.0e-6)
  assert_true((h - 30.0).abs() < 1.0e-6)
}

///|
test "SamplerBackend retire lifecycle invokes finalize idempotently after all exit tracks settle" {
  let backend = @MotionUi.SamplerBackend::new()
  let calls : Ref[Int32] = { val: 0, }

  // Instant retire fires synchronously once and returns false
  let accepted_instant = backend.retire(
    1,
    [
      @MotionUi.Change::new(
        Opacity,
        from=Scalar(1.0),
        to=Scalar(0.0),
        curve=Instant,
      ),
    ],
    fn() { calls.val = calls.val + 1 },
  )
  assert_false(accepted_instant)
  assert_eq(calls.val, 1)

  // Animated retire with two different durations settles only after the longest finishes
  let retire_calls : Ref[Int32] = { val: 0, }
  let accepted = backend.retire(
    2,
    [
      @MotionUi.Change::new(
        Opacity,
        from=Scalar(1.0),
        to=Scalar(0.0),
        curve=@MotionCurve.Curve::timing(0.1, ease=Linear),
      ),
      @MotionUi.Change::new(
        Position,
        from=Point(0.0, 0.0),
        to=Point(0.0, -20.0),
        curve=@MotionCurve.Curve::timing(0.2, ease=Linear),
      ),
    ],
    fn() { retire_calls.val = retire_calls.val + 1 },
  )
  assert_true(accepted)
  assert_true(backend.has_active())
  assert_eq(backend.active_count(), 2)

  // At t=0.12: opacity settled, position still running -> finalize must NOT fire yet
  ignore(backend.step(0.12))
  assert_eq(retire_calls.val, 0)
  assert_true(backend.has_active())
  assert_eq(backend.active_count(), 1)

  // At t=0.24: position settled -> finalize fires exactly once, has_active() == false
  ignore(backend.step(0.12))
  assert_eq(retire_calls.val, 1)
  assert_false(backend.has_active())
  assert_eq(backend.active_count(), 0)

  // Additional steps do not re-fire finalize
  ignore(backend.step(0.1))
  assert_eq(retire_calls.val, 1)
}
