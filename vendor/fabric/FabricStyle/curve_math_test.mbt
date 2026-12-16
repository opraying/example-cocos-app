///|
test "spring_progress: three damping regimes start at 0 and settle at 1" {
  for c in [10.0, 2.0 * 300.0.sqrt(), 120.0] {
    assert_true(@FabricStyle.spring_progress(300.0, c, 1.0, 0.0) == 0.0)
    let settle = @FabricStyle.spring_settle_sec(300.0, c, 1.0)
    let p = @FabricStyle.spring_progress(300.0, c, 1.0, settle)
    assert_true((1.0 - p).abs() < 2.0e-3)
  }
}

///|
test "spring_progress: over-damped is slower than critical, not clamped to it" {
  // mass 3, stiffness 1000, damping 500: zeta ~ 4.56, slow root ~ -2.03/s.
  let over = @FabricStyle.spring_progress(1000.0, 500.0, 3.0, 0.5)
  let crit = @FabricStyle.spring_progress(1000.0, 2.0 * 3000.0.sqrt(), 3.0, 0.5)
  assert_true(crit > 0.99)
  assert_true(over > 0.60 && over < 0.66)
}

///|
test "spring_progress: under-damped overshoots, initial velocity is honoured" {
  let mut peak = 0.0
  for i in 0..<200 {
    let p = @FabricStyle.spring_progress(
      260.0,
      16.0,
      1.0,
      i.to_double() * 0.005,
    )
    if p > peak {
      peak = p
    }
  }
  assert_true(peak > 1.05)
  let dt = 1.0e-4
  for c in [24.0, 2.0 * 300.0.sqrt(), 120.0] {
    let slope = @FabricStyle.spring_progress(300.0, c, 1.0, dt, velocity=3.0) /
      dt
    assert_true((slope - 3.0).abs() < 0.1)
  }
}

///|
test "TimingFn::parse: ease-* strings from Tailwind" {
  assert_eq(@FabricStyle.TimingFn::parse(None), Default)
  assert_eq(@FabricStyle.TimingFn::parse(Some("linear")), Linear)
  assert_eq(@FabricStyle.TimingFn::parse(Some("ease-linear")), Linear)
  assert_eq(
    @FabricStyle.TimingFn::parse(Some("ease-in")),
    Bezier(0.42, 0.0, 1.0, 1.0),
  )
  assert_eq(
    @FabricStyle.TimingFn::parse(Some("ease-out")),
    Bezier(0.0, 0.0, 0.58, 1.0),
  )
  assert_eq(
    @FabricStyle.TimingFn::parse(Some("ease-in-out")),
    Bezier(0.42, 0.0, 0.58, 1.0),
  )
  assert_eq(
    @FabricStyle.TimingFn::parse(Some("cubic-bezier(0.4, 0, 0.2, 1)")),
    Bezier(0.4, 0.0, 0.2, 1.0),
  )
  assert_eq(
    @FabricStyle.TimingFn::parse(Some("cubic-bezier(.22,1,.36,1)")),
    Bezier(0.22, 1.0, 0.36, 1.0),
  )
  assert_eq(@FabricStyle.TimingFn::parse(Some("initial")), Default)
  assert_eq(@FabricStyle.TimingFn::parse(Some("steps(4)")), Default)
}

///|
test "TimingFn::eval: endpoints, linear and ease-in differ from the default" {
  let ease_in = @FabricStyle.TimingFn::parse(Some("cubic-bezier(0.4, 0, 1, 1)"))
  assert_true(ease_in.eval(0.0) == 0.0 && ease_in.eval(1.0) == 1.0)
  assert_true(@FabricStyle.TimingFn::Linear.eval(0.25) == 0.25)
  // Default is cubic ease-out (fast start); ease-in starts slow.
  assert_true(@FabricStyle.TimingFn::Default.eval(0.25) > 0.5)
  assert_true(ease_in.eval(0.25) < 0.15)
  // Symmetric bezier passes through the midpoint.
  let io = @FabricStyle.TimingFn::Bezier(0.42, 0.0, 0.58, 1.0)
  assert_true((io.eval(0.5) - 0.5).abs() < 1.0e-6)
}
