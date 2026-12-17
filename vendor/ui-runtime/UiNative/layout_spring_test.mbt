///|
test "LayoutAnimationConfig::spring is a real spring at natural duration" {
  let cfg = @UiNative.LayoutAnimationConfig::spring()
  guard cfg.easing is Spring(stiffness~, damping~, mass~) else {
    fail("spring preset must use Easing::Spring")
  }
  assert_true(
    (cfg.duration_ms - @UiNative.spring_settle_ms(stiffness~, damping~, mass~)).abs() <
    1.0e-9,
  )
  assert_true(cfg.duration_ms > 350.0 && cfg.duration_ms < 500.0)
  assert_true(cfg.easing.eval(0.0) == 0.0)
  assert_true(cfg.easing.eval(1.0) == 1.0)
  // Damping ratio 0.85: a small overshoot, never more than 2 %.
  let mut peak = 0.0
  for i in 0..<=100 {
    let p = cfg.easing.eval(i.to_double() / 100.0)
    if p > peak {
      peak = p
    }
  }
  assert_true(peak > 1.0 && peak < 1.02)
}

///|
test "Easing::Spring: over-damped stays monotone and is not clamped to critical" {
  let over : @UiNative.Easing = Spring(
    stiffness=1000.0,
    damping=500.0,
    mass=3.0,
  )
  let mut prev = 0.0
  for i in 1..<100 {
    let p = over.eval(i.to_double() / 100.0)
    assert_true(p >= prev && p <= 1.0)
    prev = p
  }
  assert_true(prev > 0.99)
}

///|
test "LayoutAnimationConfig spring: explicit duration compresses, wire round-trips" {
  let cfg = @UiNative.LayoutAnimationConfig::spring(duration_ms=200.0)
  assert_true(cfg.duration_ms == 200.0)
  assert_eq(@UiNative.LayoutAnimationConfig::decode(cfg.encode()), Some(cfg))
  let custom = @UiNative.LayoutAnimationConfig::spring(
    stiffness=157.9,
    damping=25.13,
  )
  assert_eq(
    @UiNative.LayoutAnimationConfig::decode(custom.encode()),
    Some(custom),
  )
}
