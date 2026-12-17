///|
fn expected_spring_motion(
  stiffness : Double,
  damping : Double,
  mass : Double,
  x0 : Double,
  v0 : Double,
  t : Double,
) -> (Double, Double) {
  let w0 = (stiffness / mass).sqrt()
  let zeta = damping / (2.0 * (stiffness * mass).sqrt())
  if (zeta - 1.0).abs() < 1.0e-9 {
    let b = v0 + w0 * x0
    let e = @math.exp(-w0 * t)
    ((x0 + b * t) * e, (b - w0 * (x0 + b * t)) * e)
  } else if zeta < 1.0 {
    let wd = w0 * (1.0 - zeta * zeta).sqrt()
    let b = (v0 + zeta * w0 * x0) / wd
    let e = @math.exp(-zeta * w0 * t)
    let (c, s) = (@math.cos(wd * t), @math.sin(wd * t))
    let x = e * (x0 * c + b * s)
    (x, -zeta * w0 * x + e * (-x0 * wd * s + b * wd * c))
  } else {
    let root = w0 * (zeta * zeta - 1.0).sqrt()
    let r1 = -zeta * w0 + root
    let r2 = -zeta * w0 - root
    let c2 = (v0 - r1 * x0) / (r2 - r1)
    let c1 = x0 - c2
    let (e1, e2) = (@math.exp(r1 * t), @math.exp(r2 * t))
    (c1 * e1 + c2 * e2, r1 * c1 * e1 + r2 * c2 * e2)
  }
}

///|
test "AnimValue::spring matches closed-form harmonic oscillator across damping regimes" {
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
    let (dx, vel) = expected_spring_motion(k, c, m, 10.0 - 110.0, 120.0, 0.05)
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
