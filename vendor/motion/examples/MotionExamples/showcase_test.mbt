///|
fn showcase_player(
  scene : @MotionCore.Scene,
  events : Array[@MotionCore.Event],
) -> @MotionCore.Player {
  let p = @MotionCore.Player::new(scene)
  for e in events {
    p.send(e)
  }
  p
}

///|
/// The largest change of `f` between samples `dt` apart on [t0, t1].
fn largest_step(
  f : (Double) -> Double,
  t0 : Double,
  t1 : Double,
  dt~ : Double = 0.001,
) -> Double {
  let n = ((t1 - t0) / dt).to_int()
  let mut worst = 0.0
  let mut prev = f(t0)
  for k in 1..<=n {
    let v = f(t0 + k.to_double() * dt)
    worst = @cmp.maximum(worst, (v - prev).abs())
    prev = v
  }
  worst
}

///|
fn close(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
/// Whether two outlines are the same shape within `tol` points.
fn same_outline(
  a : @MotionCore.Path,
  b : @MotionCore.Path,
  tol : Double,
) -> Bool {
  let pa = a.flatten(steps=8)
  let pb = b.flatten(steps=8)
  if pa.length() != pb.length() {
    return false
  }
  for i, c in pa {
    if c.length() != pb[i].length() {
      return false
    }
    for j, q in c {
      let r = pb[i][j]
      if !close(q.0, r.0, tol) || !close(q.1, r.1, tol) {
        return false
      }
    }
  }
  true
}

///|
test "weather: each tap moves the forecast on, and the glyph is one object" {
  let (scene, w) = @MotionExamples.weather()
  let p = showcase_player(scene, @MotionExamples.weather_script)
  let f0 = p.frame(0.0)
  assert_eq(f0.states[0], ("weather.sky", "start"))
  assert_eq(f0.node(w.temp.id).content, "21°")
  assert_eq(f0.node(w.rain.id).opacity, 0.0)
  assert_eq(f0.find("weather.ray#3").unwrap().opacity, 1.0)
  // Cloudy: rays gone, no rain, 17°.
  let f1 = p.frame(2.1)
  assert_eq(f1.states[0].1, "cloudy")
  assert_eq(f1.node(w.temp.id).content, "17°")
  assert_true(close(f1.find("weather.ray#3").unwrap().opacity, 0.0, 1.0e-3))
  assert_true(close(f1.node(w.rain.id).opacity, 0.0, 1.0e-3))
  // The disc became the cloud: same outline as later in the state, not the
  // sun's.
  let cloud = p.frame(3.0).node(w.body.id).path
  assert_true(same_outline(f1.node(w.body.id).path, cloud, 0.05))
  assert_true(!same_outline(f0.node(w.body.id).path, cloud, 1.0))
  // Rain: drops fall on a loop, out of step with each other.
  let f2 = p.frame(4.0)
  assert_eq(f2.states[0].1, "rain")
  assert_eq(f2.node(w.temp.id).content, "14°")
  assert_true(close(f2.node(w.rain.id).opacity, 1.0, 1.0e-3))
  let y = (f : @MotionCore.Frame, i : Int32) => {
    f.find("weather.drop#\{i}").unwrap().position.1
  }
  assert_true((y(f2, 0) - y(f2, 1)).abs() > 1.0)
  assert_true((y(f2, 0) - y(p.frame(4.3), 0)).abs() > 1.0)
  // Back to clear.
  let f3 = p.frame(6.0)
  assert_eq(f3.states[0].1, "clear")
  assert_eq(f3.node(w.temp.id).content, "21°")
  assert_true(
    same_outline(f3.node(w.body.id).path, f0.node(w.body.id).path, 0.05),
  )
}

///|
test "weather: rays retract one after another, and nothing jumps" {
  let (scene, w) = @MotionExamples.weather()
  let p = showcase_player(scene, @MotionExamples.weather_script)
  // The replicator delays each ray: at 0.85 the first is further in than
  // the last.
  let f = p.frame(0.85)
  let r0 = f.find("weather.ray#0").unwrap().scale.0
  let r7 = f.find("weather.ray#7").unwrap().scale.0
  assert_true(r0 < r7, msg="\{r0} vs \{r7}")
  let ray = (t : Double) => p.frame(t).find("weather.ray#4").unwrap().scale.0
  assert_true(largest_step(ray, 0.0, 6.0, dt=0.002) < 0.05)
  let rain = (t : Double) => p.frame(t).node(w.rain.id).opacity
  assert_true(largest_step(rain, 0.0, 6.0, dt=0.002) < 0.05)
  // The temperature changes only while faded out.
  let temp = (t : Double) => p.frame(t).node(w.temp.id).opacity
  assert_true(largest_step(temp, 0.0, 6.0, dt=0.002) < 0.05)
  for k in 0..<3000 {
    let t = k.to_double() * 0.002
    let a = p.frame(t).node(w.temp.id)
    let b = p.frame(t + 0.002).node(w.temp.id)
    if a.content != b.content {
      assert_true(
        a.opacity < 0.05 && b.opacity < 0.05,
        msg="visible swap at \{t}",
      )
    }
  }
}

///|
fn pin_xy(
  p : @MotionCore.Player,
  d : @MotionExamples.PinDrop,
  t : Double,
) -> (Double, Double) {
  p.frame(t).node(d.pin.id).position
}

///|
test "pin-drop: the pin flies to the picked place, lifts, lands and ripples" {
  let (scene, d) = @MotionExamples.pin_map()
  let p = showcase_player(scene, @MotionExamples.pin_script)
  assert_eq(pin_xy(p, d, 0.0), @MotionExamples.pin_places[0].1)
  let studio = @MotionExamples.pin_places[1].1
  let at = pin_xy(p, d, 2.1)
  assert_true(close(at.0, studio.0, 0.05) && close(at.1, studio.1, 0.05))
  // In the air on the way, on the ground at the end.
  let mut high = 0.0
  let mut squash = 1.0
  let mut ring = 0.0
  for k in 0..<140 {
    let f = p.frame(0.7 + k.to_double() * 0.01)
    high = @cmp.minimum(high, f.node(d.lift.id).position.1)
    squash = @cmp.minimum(squash, f.node(d.lift.id).scale.1)
    ring = @cmp.maximum(ring, f.find("pin.ring#0").unwrap().opacity)
  }
  assert_true(high < -12.0, msg="lift \{high}")
  assert_true(squash < 0.9, msg="squash \{squash}")
  assert_true(ring > 0.5, msg="ripple \{ring}")
  let rest = p.frame(2.1)
  assert_true(close(rest.node(d.lift.id).position.1, 0.0, 1.0e-3))
  assert_true(close(rest.node(d.lift.id).scale.1, 1.0, 1.0e-3))
  // Ends on the park after the change of mind.
  let park = @MotionExamples.pin_places[2].1
  let end = pin_xy(p, d, 6.0)
  assert_true(close(end.0, park.0, 0.05) && close(end.1, park.1, 0.05))
}

///|
test "pin-drop: changing your mind mid-flight bends the path without a seam" {
  let (scene, d) = @MotionExamples.pin_map()
  let p = showcase_player(scene, @MotionExamples.pin_script)
  let x = (t : Double) => pin_xy(p, d, t).0
  let y = (t : Double) => pin_xy(p, d, t).1
  let lift = (t : Double) => p.frame(t).node(d.lift.id).position.1
  // Under 1 pt per ms everywhere, including the retarget at 4.0.
  assert_true(largest_step(x, 0.0, 6.0) < 1.0)
  assert_true(largest_step(y, 0.0, 6.0) < 1.0)
  assert_true(largest_step(lift, 0.0, 6.0) < 1.0)
  // Velocity carries through the retarget: heading left before and just
  // after, not reset to zero.
  let h = 1.0e-4
  let before = (x(4.0) - x(4.0 - h)) / h
  let after = (x(4.0 + h) - x(4.0)) / h
  assert_true(before < -50.0, msg="before \{before}")
  assert_true(
    (after - before).abs() < 0.2 * before.abs(),
    msg="\{before} vs \{after}",
  )
}

///|
test "hold-to-delete: letting go early drains the fill from where it was" {
  let (scene, h) = @MotionExamples.hold()
  let p = showcase_player(scene, @MotionExamples.hold_script)
  let fx = (t : Double) => p.frame(t).node(h.fill.id).position.0
  assert_eq(fx(0.0), -100.0)
  // Linear while held (0.6 to 1.15 of 1.1 s): half way.
  assert_true(close(fx(1.15), -100.0 + 200.0 * 0.55 / 1.1, 1.0))
  assert_eq(p.frame(1.14).states[0].1, "arming")
  assert_eq(p.frame(1.2).states[0].1, "idle")
  // The drain starts at the fill's own speed: no kink at release.
  let before = (fx(1.15) - fx(1.15 - 1.0e-4)) / 1.0e-4
  let after = (fx(1.15 + 1.0e-4) - fx(1.15)) / 1.0e-4
  assert_true(
    (after - before).abs() < 0.05 * before.abs(),
    msg="\{before} vs \{after}",
  )
  assert_true(close(fx(2.0), -100.0, 0.5))
  // The white copy moves against the fill, so it stays put on the pill.
  for k in 0..<700 {
    let f = p.frame(k.to_double() * 0.01)
    let sum = f.node(h.fill.id).position.0 + f.node(h.inverse.id).position.0
    assert_true(close(sum, 200.0, 1.0e-6), msg="at \{k}: \{sum}")
  }
}

///|
test "hold-to-delete: holding through deletes, then the button resets" {
  let (scene, h) = @MotionExamples.hold()
  let p = showcase_player(scene, @MotionExamples.hold_script)
  let f = p.frame(3.15)
  assert_eq(f.states[0].1, "done")
  let g = p.frame(3.6)
  assert_eq(g.node(h.label.id).content, "Deleted")
  assert_true(close(g.node(h.label.id).opacity, 1.0, 1.0e-3))
  assert_eq(g.node(h.fill.id).position.0, 100.0)
  assert_true(g.node(h.icon.id).path != p.frame(0.0).node(h.icon.id).path)
  // The label is hidden while the icon slides, so they never overlap.
  for k in 0..<60 {
    let t = 3.1 + k.to_double() * 0.005
    let n = p.frame(t)
    let moving = (n.node(h.icon.id).position.0 -
      p.frame(t + 0.01).node(h.icon.id).position.0).abs() >
      0.5
    if moving && n.node(h.label.id).content == "Hold to delete" {
      assert_true(n.node(h.label.id).opacity < 0.05, msg="overlap at \{t}")
    }
  }
  let end = p.frame(6.8)
  assert_eq(end.states[0].1, "idle")
  assert_eq(end.node(h.label.id).content, "Hold to delete")
  assert_eq(end.node(h.fill.id).position.0, -100.0)
  let fx = (t : Double) => p.frame(t).node(h.fill.id).position.0
  assert_true(largest_step(fx, 0.0, 6.8) < 1.0)
}

///|
test "record-button: the disc becomes a stop square, the timer ticks" {
  let (scene, r) = @MotionExamples.record()
  let p = showcase_player(scene, @MotionExamples.record_script)
  let f0 = p.frame(0.0)
  assert_eq(f0.node(r.core.id).size, (54.0, 54.0))
  assert_eq(f0.node(r.timer.id).content, "0:00")
  assert_eq(f0.node(r.wave.id).scale.1, 0.08)
  let f1 = p.frame(1.6)
  assert_eq(f1.states[0].1, "recording")
  assert_true(close(f1.node(r.core.id).size.0, 26.0, 0.05))
  assert_true(close(f1.node(r.core.id).radius, 6.0, 0.05))
  assert_true(close(f1.node(r.wave.id).scale.1, 1.0, 1.0e-3))
  // Recording starts on the click at 0.7.
  assert_eq(p.frame(1.65).node(r.timer.id).content, "0:00")
  assert_eq(p.frame(1.75).node(r.timer.id).content, "0:01")
  assert_eq(p.frame(3.75).node(r.timer.id).content, "0:03")
  // Stopped at 4.4: back to a disc and a flat line.
  let f2 = p.frame(5.6)
  assert_eq(f2.states[0].1, "idle")
  assert_true(close(f2.node(r.core.id).size.0, 54.0, 0.05))
  assert_eq(f2.node(r.timer.id).content, "0:00")
  let size = (t : Double) => p.frame(t).node(r.core.id).size.0
  assert_true(largest_step(size, 0.0, 5.8) < 0.5)
}

///|
test "record-button: the waveform fills in from the right and scrolls" {
  let (scene, _) = @MotionExamples.record()
  let p = showcase_player(scene, @MotionExamples.record_script)
  let bar = (t : Double, i : Int32) => {
    p.frame(t).find("record.bar#\{i}").unwrap().scale.1
  }
  // 0.5 s into recording: the newest bars have heard something, the old
  // ones are still the flat line.
  assert_true(bar(1.2, 0) > 0.2)
  assert_eq(bar(1.2, 20), 0.1)
  // Bar i shows what bar 0 showed i samples ago.
  assert_true(close(bar(3.0, 3), bar(3.0 - 3.0 * 0.11, 0), 1.0e-9))
  let b5 = (t : Double) => bar(t, 5)
  assert_true(largest_step(b5, 0.0, 5.8) < 0.05)
  // Older bars are fainter.
  let f = p.frame(3.0)
  assert_true(
    f.find("record.bar#20").unwrap().tint.a <
    f.find("record.bar#0").unwrap().tint.a,
  )
}
