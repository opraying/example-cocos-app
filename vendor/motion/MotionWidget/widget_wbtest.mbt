///|
fn near(a : Double, b : Double, eps~ : Double = 1.0e-9) -> Bool {
  (a - b).abs() <= eps
}

///|
test "fit: contain letterboxes and centres" {
  let p = placement(
    Contain,
    Center,
    content=(200.0, 150.0),
    bounds=(400.0, 400.0),
  )
  assert_eq(p, { x: 0.0, y: 50.0, scale_x: 2.0, scale_y: 2.0, clip: false, })
}

///|
test "fit: cover fills the box and clips the overflow" {
  let p = placement(
    Cover,
    Center,
    content=(200.0, 100.0),
    bounds=(400.0, 400.0),
  )
  assert_true(near(p.scale_x, 4.0) && near(p.scale_y, 4.0))
  assert_true(near(p.x, -200.0) && near(p.y, 0.0))
  assert_true(p.clip)
}

///|
test "fit: fill stretches each axis" {
  let p = placement(Fill, Top, content=(200.0, 100.0), bounds=(400.0, 300.0))
  assert_eq(p, { x: 0.0, y: 0.0, scale_x: 2.0, scale_y: 3.0, clip: false, })
}

///|
test "fit: none keeps the size and aligns" {
  let p = placement(
    Natural,
    BottomRight,
    content=(200.0, 100.0),
    bounds=(300.0, 250.0),
  )
  assert_eq(p, { x: 100.0, y: 150.0, scale_x: 1.0, scale_y: 1.0, clip: false, })
  let big = placement(
    Natural,
    TopLeft,
    content=(200.0, 100.0),
    bounds=(100.0, 250.0),
  )
  assert_true(big.clip)
}

///|
test "fit: view and scene coordinates round trip; empty boxes place nothing" {
  let p = placement(
    Contain,
    BottomLeft,
    content=(200.0, 150.0),
    bounds=(500.0, 300.0),
  )
  let (vx, vy) = p.to_view(30.0, 40.0)
  guard p.to_scene(vx, vy) is Some((sx, sy)) else { fail("invertible") }
  assert_true(near(sx, 30.0, eps=1.0e-9) && near(sy, 40.0, eps=1.0e-9))
  let none = placement(
    Contain,
    Center,
    content=(200.0, 150.0),
    bounds=(0.0, 300.0),
  )
  assert_eq(none.scale_x, 0.0)
  assert_eq(none.to_scene(1.0, 1.0), None)
}

///|
test "fit and alignment names parse back" {
  for f in [Contain, Cover, Fill, Natural] {
    assert_eq(Fit::parse(f.name()), Some(f))
  }
  for
    a in [
      TopLeft,
      Top,
      TopRight,
      Left,
      Center,
      Right,
      BottomLeft,
      Bottom,
      BottomRight,
    ] {
    assert_eq(Alignment::parse(a.name()), Some(a))
  }
  for m in [Authored, Once, Forever] {
    assert_eq(LoopMode::parse(m.name()), Some(m))
  }
}

///|
fn disc_scale(c : Controller, key : String) -> Double raise {
  match c.frame().find(key) {
    Some(n) => n.scale.0
    None => fail("no node \{key}")
  }
}

///|
test "policy: pass length and settle time of the examples" {
  let (scene, badge) = @MotionExamples.checkmark()
  assert_true(loops_forever(scene.autoplay))
  assert_true(near(pass_end(scene.autoplay), badge.period))
  let (toggle, _) = @MotionExamples.toggle()
  assert_false(loops_forever(toggle.autoplay))
  assert_eq(pass_end(toggle.autoplay), 0.0)
  assert_true(settle_time(toggle) >= 0.45)
}

///|
test "loop override: authored loops repeat, once holds, forever wraps" {
  let (scene, badge) = @MotionExamples.checkmark()
  let sample = (mode : LoopMode, t : Double) => {
    let c = Controller::new(scene)
    c.configure(Props::new(loop_=mode))
    c.seek(t)
    c.frame().find("disc").map(n => n.opacity).unwrap_or(-1.0) +
    c.frame().find("disc").map(n => n.scale.0).unwrap_or(-1.0)
  }
  let p = badge.period
  assert_true(
    near(sample(Authored, 0.3), sample(Authored, 0.3 + p), eps=1.0e-9),
  )
  assert_true(
    near(sample(Forever, 0.3), sample(Forever, 0.3 + 3.0 * p), eps=1.0e-9),
  )
  assert_true(near(sample(Once, p + 5.0), sample(Once, p), eps=1.0e-9))
  assert_true(!near(sample(Once, 0.3), sample(Once, p + 5.0)))
}

///|
test "playback: pause, visibility and rate gate the clock" {
  let (scene, _) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.advance(0.5)
  assert_eq(c.time(), 0.5)
  c.configure(Props::new(rate=2.0))
  c.advance(0.25)
  assert_eq(c.time(), 1.0)
  c.set_visible(false)
  c.advance(1.0)
  assert_eq(c.time(), 1.0)
  c.set_visible(true)
  c.configure(Props::new(rate=2.0, paused=true))
  c.advance(1.0)
  assert_eq(c.time(), 1.0)
  c.configure(Props::new(rate=2.0))
  c.pause()
  c.advance(1.0)
  assert_eq(c.time(), 1.0)
  c.play()
  c.advance(1.0)
  assert_eq(c.time(), 3.0)
  c.configure(Props::new(rate=0.0))
  assert_false(c.is_running())
}

///|
test "autoplay off waits for play; restart starts from now" {
  let (scene, badge) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.configure(Props::new(autoplay=false, loop_=Once))
  let rest = disc_scale(c, "disc")
  c.advance(0.3)
  assert_eq(disc_scale(c, "disc"), rest)
  c.play()
  c.advance(0.2)
  assert_true(disc_scale(c, "disc") != rest)
  c.restart()
  assert_eq(disc_scale(c, "disc"), rest)
  c.advance(badge.period + 1.0)
  assert_eq(disc_scale(c, "disc"), rest)
}

///|
test "restart before the view configures keeps the timeline started" {
  let (scene, _) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.restart()
  c.configure(Props::new(autoplay=false, loop_=Once))
  c.advance(0.3)
  assert_true(disc_scale(c, "disc") > 0.0)
}

///|
test "on_complete fires once per pass of a once-timeline" {
  let (scene, badge) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.configure(Props::new(loop_=Once))
  let done = Ref(0)
  c.on_complete(() => done.val += 1)
  c.advance(badge.period - 0.1)
  assert_eq(done.val, 0)
  c.advance(0.2)
  assert_eq(done.val, 1)
  c.advance(5.0)
  assert_eq(done.val, 1)
  c.restart()
  c.advance(badge.period + 0.1)
  assert_eq(done.val, 2)
}

///|
test "authored forever loops never complete" {
  let (scene, badge) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  let done = Ref(0)
  c.on_complete(() => done.val += 1)
  c.advance(badge.period * 3.0)
  assert_eq(done.val, 0)
}

///|
fn knob_x(c : Controller) -> Double raise {
  match c.frame().find("switch.knob") {
    Some(n) => n.position.0
    None => fail("no knob")
  }
}

///|
test "inputs: typed and by name, state changes reported, binding is idempotent" {
  let (scene, sw) = @MotionExamples.toggle()
  let c = Controller::new(scene)
  let changes : Array[(String, String, String)] = []
  c.on_state_change((layer, from, to) => changes.push((layer, from, to)))
  assert_eq(knob_x(c), 72.0)
  c.send(sw.on.set(true))
  c.advance(0.01)
  assert_eq(changes, [("switch.flip", "off", "on")])
  assert_true(knob_x(c) > 72.0 && knob_x(c) < 128.0)
  c.advance(2.0)
  assert_true(near(knob_x(c), 128.0, eps=0.05))
  c.bind_bool("switch.on", true)
  c.advance(0.1)
  assert_eq(changes.length(), 1)
  c.bind_bool("switch.on", false)
  c.advance(0.01)
  assert_eq(changes.length(), 2)
  c.toggle("switch.on")
  assert_true(c.bool_value("switch.on"))
}

///|
test "reduce motion: an input shows its result at once" {
  let (scene, _) = @MotionExamples.toggle()
  let c = Controller::new(scene)
  c.set_motion(Reduced)
  c.set_bool("switch.on", true)
  assert_true(near(knob_x(c), 128.0, eps=0.05))
  c.set_bool("switch.on", false)
  assert_true(near(knob_x(c), 72.0, eps=0.05))
  assert_eq(c.preference(), Reduced)
}

///|
test "reduce motion: loops are skipped and the rest pose is held" {
  let (scene, badge) = @MotionExamples.checkmark()
  let trim = (c : Controller) => {
    c.frame().find("check").map(n => n.trim.1).unwrap_or(-1.0)
  }
  let full = Controller::new(scene)
  full.configure(Props::new(autoplay=false, loop_=Once))
  full.restart()
  assert_eq(trim(full), 0.0)
  let reduced = Controller::new(scene)
  reduced.configure(Props::new(autoplay=false, rest_at=1.0))
  let done = Ref(0)
  reduced.on_complete(() => done.val += 1)
  reduced.set_motion(Reduced)
  reduced.restart()
  assert_eq(done.val, 1)
  assert_eq(trim(reduced), 1.0)
  reduced.advance(badge.period * 2.0)
  assert_eq(trim(reduced), 1.0)
  assert_false(reduced.needs_frame() && reduced.time() < 0.0)
  // An essential loop keeps playing.
  let spinner = Controller::new(scene)
  spinner.configure(Props::new(essential=true))
  spinner.set_motion(Reduced)
  spinner.advance(0.3)
  assert_true(spinner.needs_frame())
  assert_true(disc_scale(spinner, "disc") != 0.0)
}

///|
test "seek rewinds the clock and drops later inputs" {
  let (scene, _) = @MotionExamples.toggle()
  let c = Controller::new(scene)
  c.advance(1.0)
  c.set_bool("switch.on", true)
  c.advance(2.0)
  assert_true(near(knob_x(c), 128.0, eps=0.05))
  c.seek(0.5)
  assert_eq(c.time(), 0.5)
  assert_eq(knob_x(c), 72.0)
  assert_false(c.bool_value("switch.on"))
  c.seek(10.0)
  assert_false(c.bool_value("switch.on"))
}

///|
test "bind_fire and bind_restart treat the first value as a baseline" {
  let (scene, _) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.configure(Props::new(loop_=Once))
  let fired = Ref(0)
  c.on_state_change((_, _, _) => fired.val += 1)
  c.bind_fire("pop", 3.0)
  c.bind_fire("pop", 3.0)
  c.advance(0.01)
  c.bind_restart(5.0)
  c.advance(1.0)
  c.bind_restart(5.0)
  assert_eq(c.time(), 1.01)
  c.bind_restart(6.0)
  assert_eq(c.time(), 1.01)
  c.advance(0.1)
  assert_true(c.needs_frame())
}

///|
test "pointer: click toggles the switch like Preview" {
  let (scene, _) = @MotionExamples.toggle()
  let c = Controller::new(scene)
  assert_false(c.bool_value("switch.on"))
  // Scene coords: switch at (100, 62) in a 200×150 canvas (see MotionExamples.toggle).
  c.pointer(Press, 100.0, 62.0)
  c.pointer(Release, 100.0, 62.0)
  assert_true(c.bool_value("switch.on"))
  c.pointer(Press, 100.0, 62.0)
  c.pointer(Release, 100.0, 62.0)
  assert_false(c.bool_value("switch.on"))
  // Leaving the hit target clears hover without a click.
  c.pointer(Press, 100.0, 62.0)
  c.pointer(Move, 20.0, 20.0)
  c.pointer(Release, 20.0, 20.0)
  assert_false(c.bool_value("switch.on"))
}

///|
test "loops_indefinitely: forever cycles, once does not" {
  let (scene, _) = @MotionExamples.checkmark()
  let forever = Controller::new(scene)
  forever.configure(Props::new(loop_=Forever))
  assert_true(forever.loops_indefinitely())
  let once = Controller::new(scene)
  once.configure(Props::new(loop_=Once))
  assert_false(once.loops_indefinitely())
}

///|
test "inactive pause: hiding freezes a forever loop; showing resumes the same phase" {
  let (scene, _) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.configure(Props::new(loop_=Forever))
  c.advance(0.37)
  let t = c.time()
  assert_true(c.loops_indefinitely())
  c.set_visible(false)
  c.advance(1.0)
  assert_eq(c.time(), t)
  c.set_visible(true)
  c.advance(0.1)
  assert_true(near(c.time(), t + 0.1, eps=1.0e-9))
}

///|
test "restart sequence: bind_restart bumps re-arm a completed once timeline" {
  let (scene, _) = @MotionExamples.checkmark()
  let c = Controller::new(scene)
  c.configure(Props::new(loop_=Once))
  let done = Ref(0)
  c.on_complete(() => done.val += 1)
  c.advance(5.0)
  assert_eq(done.val, 1)
  c.bind_restart(1.0) // baseline
  c.bind_restart(2.0) // bump → restart
  c.advance(0.01)
  assert_eq(done.val, 1) // not complete yet
  c.advance(5.0)
  assert_eq(done.val, 2)
}
