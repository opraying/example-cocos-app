///|
test "AnimValue::spring matches closed-form @MotionCore.Spring::motion across damping regimes" {
  let regimes : Array[(Double, Double, Double)] = [
    (220.0, 14.0, 1.0), // underdamped
    (220.0, 2.0 * 220.0.sqrt(), 1.0), // critically damped
    (220.0, 60.0, 1.0), // overdamped
  ]
  for pair in regimes {
    let (k, c, m) = pair
    let av = @UiHostCore.AnimValue::new(10.0)
    av.spring(110.0, stiffness=k, damping=c, mass=m, velocity=120.0)
    ignore(av.step(50.0))
    let sp = @MotionCore.Spring::new(stiffness=k, damping=c, mass=m)
    let (dx, vel) = sp.motion(10.0 - 110.0, 120.0, 0.05)
    assert_true((av.peek() - (110.0 + dx)).abs() < 1.0e-9)
    assert_true((av.velocity() - vel).abs() < 1.0e-9)
  }
}

///|
test "spring_velocity_for_delta and anim_spring_with_velocity clamp and guard zero delta" {
  assert_eq(@UiHostCore.spring_velocity_for_delta(400.0, 0.0), 0.0)
  assert_eq(@UiHostCore.spring_velocity_for_delta(400.0, 100.0), 4.0)
  assert_eq(@UiHostCore.spring_velocity_for_delta(10000.0, 1.0), 50.0)
  assert_eq(@UiHostCore.spring_velocity_for_delta(-10000.0, 1.0), -50.0)
  let tr = @UiHostCore.anim_spring_with_velocity(
    stiffness=280.0,
    damping=26.0,
    velocity_pts=300.0,
    delta_pts=150.0,
  )
  match tr {
    Spring(stiffness~, damping~, mass~, velocity~) => {
      assert_eq(stiffness, 280.0)
      assert_eq(damping, 26.0)
      assert_eq(mass, 1.0)
      assert_eq(velocity, 2.0)
    }
    _ => fail("expected Spring")
  }
}
