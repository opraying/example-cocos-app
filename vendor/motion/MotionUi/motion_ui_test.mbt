///|
test "lower_change: underdamped & critical springs without play_in emit native Spring; overdamped, play_in, and velocity emit fitted Keyframes" {
  // 1. Underdamped (zeta = 0.70 < 1), no play_in, v0 = 0 -> native CASpringAnimation
  let bouncy = @MotionCurve.Curve::bouncy()
  let a1 = @MotionUi.lower_change(
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.0),
      to=Scalar(1.0),
      curve=bouncy,
    ),
  )
  assert_true(a1 is Some(Spring(..)))

  // 2. Critically damped (zeta = 1.0), no play_in, v0 = 0 -> native CASpringAnimation
  let smooth = @MotionCurve.Curve::smooth()
  let a2 = @MotionUi.lower_change(
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.0),
      to=Scalar(1.0),
      curve=smooth,
    ),
  )
  assert_true(a2 is Some(Spring(..)))

  // 3. Overdamped (zeta = 2.0 > 1) -> fitted Keyframes (Spike 1 invariant)
  let overdamped = @MotionCurve.Curve::spring(
    @MotionCore.Spring::new(stiffness=100.0, damping=40.0, mass=1.0),
  )
  let a3 = @MotionUi.lower_change(
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.0),
      to=Scalar(1.0),
      curve=overdamped,
    ),
  )
  guard a3 is Some(Keyframes(track~, ..)) else {
    fail("expected Keyframes for overdamped spring")
  }
  assert_true(track.values.length() >= 4)

  // 4. Time-compressed soft/pop (play_in = Some(0.3)) -> fitted Keyframes
  let soft = @MotionCurve.Curve::soft(seconds=0.3)
  let a4 = @MotionUi.lower_change(
    @MotionUi.Change::new(
      Position,
      from=Point(10.0, 20.0),
      to=Point(110.0, 60.0),
      curve=soft,
      mode=Residual,
    ),
  )
  guard a4 is Some(Keyframes(track=t4, additive=true, duration=0.3, ..)) else {
    fail("expected additive Keyframes for time-compressed soft spring")
  }
  assert_eq(t4.values[0], Point(-100.0, -40.0))
  assert_eq(t4.values[t4.values.length() - 1], Point(0.0, 0.0))

  // 5. Non-zero initial velocity -> fitted Keyframes
  let with_vel = @MotionCurve.Curve::spring(
    @MotionCore.Spring::new(
      stiffness=300.0,
      damping=24.0,
      mass=1.0,
      velocity=2.5,
    ),
  )
  let a5 = @MotionUi.lower_change(
    @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.2),
      to=Scalar(1.0),
      curve=with_vel,
    ),
  )
  assert_true(a5 is Some(Keyframes(..)))
}

///|
test "centered_affine pivots scale and rotation around (w/2, h/2)" {
  let m = @MotionUi.centered_affine(100.0, 40.0, sx=0.5, sy=0.5)
  // Center (50, 20) stays fixed at (50, 20); top-left (0, 0) moves to (25, 10)
  assert_eq(m.apply(50.0, 20.0), (50.0, 20.0))
  assert_eq(m.apply(0.0, 0.0), (25.0, 10.0))
}
