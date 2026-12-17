///|
/// `OrbitControls` behavior: spherical construction from an existing
/// camera position, three.js-direction pan drags, wheel dolly
/// clamping, polar clamping, and release-fling damping convergence.
/// Expected values are computed from the documented spherical
/// convention (`position = target + r·(sinφ·sinθ, cosφ, sinφ·cosθ)`)
/// with hardcoded azimuth/polar/radius expectations.
#cfg(target="native")
fn assert_close(actual : Double, expected : Double, eps : Double) -> Unit raise {
  if (actual - expected).abs() > eps {
    fail("expected \{expected} ±\{eps}, got \{actual}")
  }
}

///|
#cfg(target="native")
fn assert_pos_close(
  actual : (Double, Double, Double),
  expected : (Double, Double, Double),
  eps : Double,
) -> Unit raise {
  let (ax, ay, az) = actual
  let (ex, ey, ez) = expected
  assert_close(ax, ex, eps)
  assert_close(ay, ey, eps)
  assert_close(az, ez, eps)
}

///|
#cfg(target="native")
test "orbit: spherical_from_position round-trips position and target" {
  let controls = OrbitControls::spherical_from_position(
    (13.0, 2.0, 3.0),
    (1.0, 2.0, 3.0),
  )
  assert_close(controls.radius(), 12.0, 0.000000001)
  assert_close(controls.azimuth(), @libm.atan2(12.0, 0.0), 0.000000001)
  assert_close(controls.polar(), @libm.PI / 2.0, 0.000000001)
  assert_pos_close(controls.target(), (1.0, 2.0, 3.0), 0.000000001)
  assert_pos_close(controls.position(), (13.0, 2.0, 3.0), 0.000000001)
  // Coincident position falls back to a sane default orbit.
  let fallback = OrbitControls::spherical_from_position(
    (5.0, 5.0, 5.0),
    (5.0, 5.0, 5.0),
  )
  assert_close(fallback.radius(), 10.0, 0.000000001)
  assert_pos_close(fallback.position(), (5.0, 5.0, 15.0), 0.000000001)
}

///|
#cfg(target="native")
test "orbit: pan drag rotates azimuth/polar by rotate_speed per pixel" {
  let controls = OrbitControls::new(radius=12.0)
  controls.on_pan_begin(100.0, 100.0)
  // dx=+80, dy=+40 at the default 0.005 rad/px: azimuth -0.4,
  // polar PI/2 - 0.2 (drag right/down, three.js direction).
  controls.on_pan_move(180.0, 140.0)
  assert_close(controls.azimuth(), -0.4, 0.000000001)
  assert_close(controls.polar(), @libm.PI / 2.0 - 0.2, 0.000000001)
  let sin_polar = @libm.sin(@libm.PI / 2.0 - 0.2)
  assert_pos_close(
    controls.position(),
    (
      12.0 * sin_polar * @libm.sin(-0.4),
      12.0 * @libm.cos(@libm.PI / 2.0 - 0.2),
      12.0 * sin_polar * @libm.cos(-0.4),
    ),
    0.000000001,
  )
  // A move with no preceding begin only anchors; it must not rotate.
  let stray = OrbitControls::new(radius=12.0)
  stray.on_pan_move(500.0, 500.0)
  assert_close(stray.azimuth(), 0.0, 0.000000001)
  assert_close(stray.polar(), @libm.PI / 2.0, 0.000000001)
}

///|
#cfg(target="native")
test "orbit: pan gesture phases map to begin/move/end/cancel" {
  let controls = OrbitControls::new(radius=12.0)
  controls.on_pan_gesture(@UiHostCore.PanPhase::Start, 0.0, 0.0)
  controls.on_pan_gesture(@UiHostCore.PanPhase::Move, 40.0, 0.0)
  assert_close(controls.azimuth(), -0.2, 0.000000001)
  controls.on_pan_gesture(@UiHostCore.PanPhase::End, 40.0, 0.0)
  // Cancel after a fresh drag: no fling, azimuth frozen at release.
  controls.on_pan_gesture(@UiHostCore.PanPhase::Start, 0.0, 0.0)
  controls.on_pan_gesture(@UiHostCore.PanPhase::Move, 40.0, 0.0)
  assert_close(controls.azimuth(), -0.4, 0.000000001)
  controls.on_pan_gesture(@UiHostCore.PanPhase::Cancel, 40.0, 0.0)
  ignore(controls.update(1.0 / 60.0))
  assert_close(controls.azimuth(), -0.4, 0.000000001)
}

///|
#cfg(target="native")
test "orbit: wheel dollies radius exponentially and clamps to limits" {
  let controls = OrbitControls::new(radius=10.0)
  controls.on_wheel(100.0)
  assert_close(controls.radius(), 10.0 * @libm.exp(-0.1), 0.000000001)
  controls.on_wheel(-100000.0)
  assert_close(controls.radius(), 1000.0, 0.000000001)
  controls.on_wheel(100000.0)
  assert_close(controls.radius(), 1.0, 0.000000001)
}

///|
#cfg(target="native")
test "orbit: polar clamps at both poles" {
  let controls = OrbitControls::new(radius=10.0)
  controls.on_pan_begin(0.0, 0.0)
  // Drag far up: polar would exceed PI, clamps at PI - 0.05.
  controls.on_pan_move(0.0, -100000.0)
  assert_close(controls.polar(), @libm.PI - 0.05, 0.000000001)
  // Drag far down: polar would go below 0, clamps at 0.05.
  controls.on_pan_move(0.0, 100000.0)
  assert_close(controls.polar(), 0.05, 0.000000001)
}

///|
#cfg(target="native")
test "orbit: release fling decays and converges under update" {
  let controls = OrbitControls::new(radius=12.0)
  controls.on_pan_begin(0.0, 0.0)
  controls.on_pan_move(20.0, 0.0)
  // Last delta: azimuth velocity -0.1 rad/event.
  assert_close(controls.azimuth(), -0.1, 0.000000001)
  // While dragging, update must not double-apply velocity.
  assert_pos_close(
    controls.update(1.0 / 60.0),
    controls.position(),
    0.000000000001,
  )
  controls.on_pan_end()
  let released = controls.azimuth()
  let dt = 1.0 / 60.0
  for _ in 0..<600 {
    ignore(controls.update(dt))
  }
  let settled = controls.azimuth()
  // Flung past the release point, then stopped: total throw is the
  // geometric sum 0.1 / (1 - exp(-5/60)) ~= 1.25 rad, well under 2.
  assert_true(settled < released - 0.5)
  assert_true((released - settled).abs() < 2.0)
  // Converged: further updates move nothing.
  ignore(controls.update(dt))
  assert_close(controls.azimuth(), settled, 0.000000000001)
  // Damping disabled: release kills velocity immediately.
  let stiff = OrbitControls::new(radius=12.0, enable_damping=false)
  stiff.on_pan_begin(0.0, 0.0)
  stiff.on_pan_move(20.0, 0.0)
  stiff.on_pan_end()
  ignore(stiff.update(dt))
  assert_close(stiff.azimuth(), -0.1, 0.000000001)
}

///|
#cfg(target="native")
struct OrbitTestCamera {
  pos : Ref[(Double, Double, Double)]
}

///|
#cfg(target="native")
impl OrbitCamera for OrbitTestCamera with fn orbit_position(self) -> (
  Double,
  Double,
  Double,
) {
  self.pos.val
}

///|
#cfg(target="native")
impl OrbitCamera for OrbitTestCamera with fn set_orbit_position(
  self,
  pos : (Double, Double, Double),
) -> Unit {
  self.pos.val = pos
}

///|
#cfg(target="native")
test "orbit: auto-rotate advances azimuth when idle, pauses while dragging" {
  // Default off: update changes nothing without a fling.
  let still = OrbitControls::new(radius=12.0)
  assert_close(still.auto_rotate_speed(), 0.0, 0.000000001)
  ignore(still.update(1.0))
  assert_close(still.azimuth(), 0.0, 0.000000001)
  // 0.5 rad/s for 2s advances azimuth by 1.0 rad (idle).
  let spin = OrbitControls::new(radius=12.0, auto_rotate_speed=0.5)
  assert_close(spin.auto_rotate_speed(), 0.5, 0.000000001)
  ignore(spin.update(2.0))
  assert_close(spin.azimuth(), 1.0, 0.000000001)
  // While dragging, update is a pure read: no auto-advance.
  spin.on_pan_begin(0.0, 0.0)
  ignore(spin.update(2.0))
  assert_close(spin.azimuth(), 1.0, 0.000000001)
  spin.on_pan_end()
  // spherical_from_position carries the speed through.
  let adopted = OrbitControls::spherical_from_position(
    (0.0, 0.0, 12.0),
    (0.0, 0.0, 0.0),
    auto_rotate_speed=0.25,
  )
  assert_close(adopted.auto_rotate_speed(), 0.25, 0.000000001)
  ignore(adopted.update(2.0))
  assert_close(adopted.azimuth(), 0.5, 0.000000001)
}

///|
#cfg(target="native")
test "orbit: reset_to_initial restores construction spherical; set_auto_rotate_speed toggles spin" {
  let controls = OrbitControls::new(
    target=(1.0, 0.0, 0.0),
    radius=12.0,
    azimuth=0.3,
    polar=1.2,
    auto_rotate_speed=0.0,
  )
  controls.on_wheel(-1000.0)
  controls.on_pan_begin(0.0, 0.0)
  controls.on_pan_move(100.0, 100.0)
  controls.on_pan_end()
  controls.reset_to_initial()
  assert_close(controls.radius(), 12.0, 0.000000001)
  assert_close(controls.azimuth(), 0.3, 0.000000001)
  assert_close(controls.polar(), 1.2, 0.000000001)
  assert_pos_close(controls.target(), (1.0, 0.0, 0.0), 0.000000001)
  // No fling survives the reset.
  ignore(controls.update(1.0))
  assert_close(controls.azimuth(), 0.3, 0.000000001)
  // Runtime toggle: spin on, advance, spin off, frozen.
  controls.set_auto_rotate_speed(0.5)
  assert_close(controls.auto_rotate_speed(), 0.5, 0.000000001)
  ignore(controls.update(2.0))
  assert_close(controls.azimuth(), 1.3, 0.000000001)
  controls.set_auto_rotate_speed(0.0)
  ignore(controls.update(2.0))
  assert_close(controls.azimuth(), 1.3, 0.000000001)
}

///|
#cfg(target="native")
test "orbit: apply_to writes position() into an OrbitCamera" {
  let camera = OrbitTestCamera::{ pos: { val: (0.0, 0.0, 0.0), }, }
  let controls = OrbitControls::spherical_from_position(
    (0.0, 3.0, 4.0),
    (0.0, 0.0, 0.0),
  )
  controls.apply_to(camera)
  assert_pos_close(
    OrbitCamera::orbit_position(camera),
    (0.0, 3.0, 4.0),
    0.000000001,
  )
  // set_target shifts the desired position by the same offset.
  controls.set_target((10.0, 0.0, 0.0))
  controls.apply_to(camera)
  assert_pos_close(
    OrbitCamera::orbit_position(camera),
    (10.0, 3.0, 4.0),
    0.000000001,
  )
}
