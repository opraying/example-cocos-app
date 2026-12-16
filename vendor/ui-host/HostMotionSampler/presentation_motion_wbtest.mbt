///|
test "paint channels sample background colour and restore model paint" {
  let paints : Array[(Double, Double, Double, Double)?] = []
  let resets : Array[Int32] = []
  let pending : Array[(Double) -> Unit] = []
  let target : PresentationTarget = {
    model_frame: fn(_id) { Some((0.0, 0.0, 40.0, 20.0)) },
    set_opacity: fn(_id, _v) { () },
    set_transform: fn(_id, _m) { () },
    set_size: fn(_id, _s) { () },
    set_paint: fn(_id, bg, _r, _bw, _bc) { paints.push(bg) },
    reset_paint: fn(id) { resets.push(id) },
    set_interactive: fn(_id, _on) { () },
    request_frame: fn(cb) { pending.push(cb) },
    reduce_motion: fn() { false },
  }
  let motion = PresentationMotion::new(target)
  motion.start(7, [
    @MotionUi.Change::new(
      BackgroundColor,
      from=Rgba(0.0, 0.0, 0.0, 0.0),
      to=Rgba(1.0, 1.0, 1.0, 1.0),
      curve=curve_of_transition(
        @UiHostCore.anim_timing(duration_ms=100.0, easing=Linear),
      ),
    ),
  ])
  assert_eq(paints[0], Some((0.0, 0.0, 0.0, 0.0)))
  ignore(motion.advance(0.05))
  match paints[paints.length() - 1] {
    Some((r, _, _, a)) => {
      assert_true(r > 0.4 && r < 0.6)
      assert_true(a > 0.4 && a < 0.6)
    }
    None => fail("expected a sampled colour")
  }
  assert_false(motion.advance(0.06))
  assert_eq(resets, [7])
  // Speed scales the sampled clock (slow motion).
  motion.set_speed(0.5)
  assert_eq(motion.speed(), 0.5)
  motion.set_speed(-1.0)
  assert_eq(motion.speed(), 1.0)
}

///|
test "PresentationMotionStats Show" {
  let shown = PresentationMotionStats::{
    frame_anims: 1,
    visual_anims: 2,
    enter_anims: 3,
    retire_anims: 4,
    frames: 5,
    samples: 6,
    active: 0,
    peak_active: 2,
  }
  assert_eq(
    "\{shown}",
    "PresentationMotionStats(frame=1, visual=2, enter=3, retire=4, frames=5, samples=6, active=0, peak_active=2)",
  )
}
