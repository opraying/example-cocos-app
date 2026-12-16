///|
fn knob_x(
  p : @MotionCore.Player,
  sw : @MotionExamples.Switch,
  t : Double,
) -> Double {
  p.value(sw.knob.id, Position, t).vec().0
}

///|
test "toggle: clicks flip the switch with a spring" {
  let (scene, sw) = @MotionExamples.toggle()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.toggle_script {
    p.send(e)
  }
  let f0 = p.frame(0.0)
  assert_eq(f0.node(sw.knob.id).position, (72.0, 62.0))
  assert_eq(f0.node(sw.label.id).content, "OFF")
  assert_eq(f0.states, [("switch.flip", "off"), ("switch.press", "up")])
  // First click on releases at 0.58; the knob overshoots past 128.
  let mut far = 0.0
  for k in 0..<30 {
    far = @cmp.maximum(far, knob_x(p, sw, 0.58 + k.to_double() / 100.0))
  }
  assert_true(far > 120.0)
  let end = p.frame(3.2)
  assert_eq(end.states[0].1, "on")
  assert_true((end.node(sw.knob.id).position.0 - 128.0).abs() < 0.05)
  assert_eq(end.node(sw.label.id).content, "ON")
  guard end.node(sw.track.id).fill is Solid(c) else { fail("solid") }
  assert_true((c.g - 0.78).abs() < 0.01)
}

///|
test "toggle: no jumps anywhere, even when interrupted" {
  let (scene, sw) = @MotionExamples.toggle()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.toggle_script {
    p.send(e)
  }
  let dt = 0.0005
  let mut worst = 0.0
  for k in 0..<6400 {
    let t = k.to_double() * dt
    worst = @cmp.maximum(
      worst,
      (knob_x(p, sw, t + dt) - knob_x(p, sw, t)).abs(),
    )
    let w = (t : Double) => p.value(sw.knob.id, Size, t).vec().0
    worst = @cmp.maximum(worst, (w(t + dt) - w(t)).abs())
  }
  assert_true(worst < 0.6, msg="largest step \{worst}")
  // Interrupted at 0.83 while flying right: velocity carries through.
  let t = 0.83
  let v0 = (knob_x(p, sw, t) - knob_x(p, sw, t - 1.0e-5)) / 1.0e-5
  let v1 = (knob_x(p, sw, t + 1.0e-5) - knob_x(p, sw, t)) / 1.0e-5
  assert_true((v0 - v1).abs() < 0.02 * v0.abs() + 1.0, msg="\{v0} vs \{v1}")
}

///|
test "toggle: the knob stretches while pressed" {
  let (scene, sw) = @MotionExamples.toggle()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.toggle_script {
    p.send(e)
  }
  assert_eq(p.frame(1.9).node(sw.knob.id).size, (64.0, 52.0))
  assert_eq(p.frame(1.9).states[1].1, "left")
  // The outer edge stays put while stretched.
  let k = p.frame(1.9).node(sw.knob.id)
  assert_true((k.world.e - (k.position.0 - 26.0)).abs() < 1.0e-9)
  assert_true((p.frame(3.0).node(sw.knob.id).size.0 - 52.0).abs() < 0.01)
}

///|
test "checkmark: pop, draw-on, loop" {
  let (scene, c) = @MotionExamples.checkmark()
  let p = @MotionCore.Player::new(scene)
  let at = (t : Double) => p.frame(t)
  assert_eq(at(0.0).node(c.disc.id).scale, (0.0, 0.0))
  assert_eq(at(0.0).find("check").unwrap().trim, (0.0, 0.0))
  assert_true(at(0.3).node(c.disc.id).scale.0 > 1.0)
  assert_eq(at(0.42).node(c.disc.id).scale, (1.0, 1.0))
  let mid = at(0.49).find("check").unwrap().trim.1
  assert_true(mid > 0.3 && mid < 0.7)
  assert_eq(at(0.7).find("check").unwrap().trim.1, 1.0)
  assert_eq(c.period, 2.32)
  for t in [0.1, 0.33, 0.6, 1.9] {
    let a = at(t).find("disc").unwrap()
    let b = at(t + c.period).find("disc").unwrap()
    assert_true((a.scale.0 - b.scale.0).abs() < 1.0e-9)
    assert_true((a.opacity - b.opacity).abs() < 1.0e-9)
  }
}

///|
test "checkmark: the burst is replicated and the click squashes" {
  let (scene, c) = @MotionExamples.checkmark()
  let f = @MotionCore.Player::new(scene).frame(0.4)
  for i in 0..<8 {
    assert_true(f.find("dot#\{i}") is Some(_))
  }
  let d0 = f.find("dot#0").unwrap()
  let d4 = f.find("dot#4").unwrap()
  assert_true(d4.opacity > d0.opacity)
  assert_true(d4.tint.g < d0.tint.g)
  let p = @MotionCore.Player::new(scene)
  for e in @Motion.click(1.3, 100, 100) {
    p.send(e)
  }
  let sx = (t : Double) => p.frame(t).node(c.badge.id).scale.0
  assert_eq(sx(1.3), 1.0)
  assert_true(sx(1.46) > 1.05)
  assert_eq(sx(2.1), 1.0)
  let miss = @MotionCore.Player::new(scene)
  for e in @Motion.click(1.3, 10, 10) {
    miss.send(e)
  }
  assert_eq(miss.frame(1.46).node(c.badge.id).scale.0, 1.0)
}

///|
test "onboarding: imports cleanly with handles for every part" {
  let (_, o) = @MotionExamples.onboarding()
  assert_eq(o.svg.warnings, [])
  for id in ["sun", "cloud-1", "leaf-1", "leaf-2", "leaf-3", "phone", "stem"] {
    assert_true(o.svg.find(id) is Some(_))
  }
  assert_true(o.svg.ids().length() > 25)
}

///|
test "onboarding: parts spring in one after another" {
  let (scene, o) = @MotionExamples.onboarding()
  let p = @MotionCore.Player::new(scene)
  let grown = (id : String, t : Double) => {
    p.value(o.svg.node(id).id, ScaleX, t).num()
  }
  assert_eq(grown("leaf-1", 0.0), 0.0)
  // leaf-1 starts at 0.9 s, leaf-3 at 1.1 s.
  assert_true(grown("leaf-1", 1.0) > 0.0)
  assert_eq(grown("leaf-3", 1.0), 0.0)
  assert_true(grown("leaf-3", 1.4) > 0.0)
  // Springs overshoot, then settle exactly.
  let mut peak = 0.0
  for k in 0..<60 {
    peak = @cmp.maximum(peak, grown("leaf-1", 0.9 + k.to_double() / 60.0))
  }
  assert_true(peak > 1.0)
  for id in ["leaf-1", "leaf-2", "leaf-3", "sun", "pot"] {
    assert_true((grown(id, 3.0) - 1.0).abs() < 1.0e-3)
  }
  let f = p.frame(3.0)
  assert_eq(f.find("stem").unwrap().trim, (0.0, 1.0))
}

///|
test "onboarding: headline fades and slides in" {
  let (scene, o) = @MotionExamples.onboarding()
  let p = @MotionCore.Player::new(scene)
  let at = (t : Double) => p.frame(t).node(o.headline.id)
  assert_eq(at(0.5).opacity, 0.0)
  assert_eq(at(0.5).position, (160.0, 416.0))
  assert_true(at(1.2).opacity > 0.0 && at(1.2).opacity < 1.0)
  assert_true(at(1.2).position.1 < 416.0)
  assert_eq(at(3.0).opacity, 1.0)
  assert_true((at(3.0).position.1 - 388.0).abs() < 1.0e-3)
}

///|
test "onboarding: scroll parallaxes the layers by depth" {
  let (scene, o) = @MotionExamples.onboarding()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.onboarding_script(o.scroll) {
    p.send(e)
  }
  let y = (id : String, t : Double) => {
    p.value(o.svg.node(id).id, Position, t).vec().1 - o.svg.home(id).1
  }
  for entry in @MotionExamples.parallax {
    assert_eq(y(entry.0, 0.0), 0.0)
  }
  // Scrolled to 1 and settled: every layer sits at its full offset.
  for entry in @MotionExamples.parallax {
    assert_true((y(entry.0, 4.3) - entry.1.1).abs() < 0.5)
  }
  assert_true(y("layer-plant", 4.3) < y("layer-hills-front", 4.3))
  assert_true(y("layer-hills-front", 4.3) < y("layer-hills-back", 4.3))
  assert_true(y("layer-hills-back", 4.3) < y("layer-sun", 4.3))
  // Back at the top by the end of the script.
  assert_true(y("layer-plant", 6.4).abs() < 0.5)
  // Clouds also drift sideways.
  let x = p.value(o.svg.node("layer-clouds").id, Position, 4.3).vec().0
  assert_true((x - (o.svg.home("layer-clouds").0 - 26.0)).abs() < 0.5)
}
