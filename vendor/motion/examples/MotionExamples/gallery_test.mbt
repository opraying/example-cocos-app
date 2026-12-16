///|
fn player(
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
fn near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
/// The largest change of `f` between samples `dt` apart on [t0, t1].
fn max_step(
  f : (Double) -> Double,
  t0 : Double,
  t1 : Double,
  dt : Double,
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
fn solid(f : @MotionCore.NodeFrame) -> @MotionCore.Color {
  match f.fill {
    Solid(c) => c
    _ => abort("solid fill")
  }
}

///|
test "like: press squash, pop overshoot, fill, count roll" {
  let (scene, b) = @MotionExamples.like()
  let p = player(scene, @Motion.click(0.5, 110, 92, hold=0.12))
  let heart = (t : Double) => p.frame(t).node(b.heart.id)
  assert_eq(heart(0.0).scale, (1.0, 1.0))
  assert_eq(solid(heart(0.0)).a, 0.0)
  assert_eq(p.frame(0.0).node(b.count_old.id).content, "41")
  assert_true(heart(0.58).scale.0 < 0.9, msg="squashed while pressed")
  let mut peak = 0.0
  for k in 0..<60 {
    peak = @cmp.maximum(peak, heart(0.62 + k.to_double() * 0.01).scale.0)
  }
  assert_true(peak > 1.12, msg="pop overshoot \{peak}")
  let f = p.frame(3.0)
  assert_true(near(solid(f.node(b.heart.id)).a, 1.0, 1.0e-3))
  assert_true(near(f.node(b.count_new.id).opacity, 1.0, 1.0e-3))
  assert_true(near(f.node(b.count_old.id).opacity, 0.0, 1.0e-3))
  assert_true(near(f.node(b.count_new.id).position.1, 13.0, 0.01))
  assert_true(near(heart(3.0).scale.0, 1.0, 1.0e-3))
  // The outline swelled into the plump heart.
  assert_true(heart(3.0).path != heart(0.0).path)
}

///|
test "like: burst flies out and dies, replicated and tinted" {
  let (scene, b) = @MotionExamples.like()
  let p = player(scene, @Motion.click(0.5, 110, 92, hold=0.12))
  let f = p.frame(0.8)
  assert_true(f.node(b.ring.id).opacity > 0.3)
  assert_true(f.node(b.ring.id).scale.0 > 0.8)
  let d0 = f.find("like.dot#0").unwrap()
  let d5 = f.find("like.dot#5").unwrap()
  assert_true(d0.scale.0 > 0.5)
  assert_true(d0.position.1 < -40.0)
  assert_true(d5.tint.g > d0.tint.g)
  let end = p.frame(3.0)
  assert_eq(end.find("like.dot#3").unwrap().scale, (0.0, 0.0))
  assert_eq(end.node(b.ring.id).opacity, 0.0)
}

///|
test "like: unlike reverses, and interrupting never jumps" {
  let (scene, b) = @MotionExamples.like()
  let p = player(scene, @MotionExamples.like_script)
  let end = p.frame(4.4)
  assert_true(near(solid(end.node(b.heart.id)).a, 0.0, 1.0e-3))
  assert_true(near(end.node(b.count_old.id).opacity, 1.0, 1.0e-3))
  assert_true(near(end.node(b.count_new.id).opacity, 0.0, 1.0e-3))
  assert_eq(end.states[0].1, "off")
  // Unlike at 0.85 lands while the pop is still in flight.
  let nodes = [b.heart.id, b.count_new.id]
  assert_true(
    max_step(t => p.frame(t).node(nodes[0]).scale.0, 0.4, 4.4, 0.002) < 0.06,
  )
  assert_true(
    max_step(t => p.frame(t).node(nodes[1]).position.1, 0.4, 4.4, 0.002) < 1.5,
  )
  assert_true(
    max_step(t => solid(p.frame(t).node(nodes[0])).a, 0.4, 4.4, 0.002) < 0.05,
  )
}

///|
test "loader: spinner chases its tail and loops" {
  let (scene, l) = @MotionExamples.loader_scene()
  let p = @MotionCore.Player::new(scene)
  let g = (t : Double) => p.frame(t).node(l.glyph.id)
  assert_eq(g(0.0).trim, (0.0, 0.1))
  assert_true(g(0.5).rotation > 150.0 && g(0.5).rotation < 210.0)
  assert_true(near(g(0.25).rotation, g(1.25).rotation, 1.0e-6))
  let arc = (t : Double) => g(t).trim.1 - g(t).trim.0
  assert_true(arc(0.15) < arc(0.45), msg="arc grows")
  assert_true(arc(0.45) > 0.4)
  // Trim and rotation loop with their own periods.
  assert_true(near(g(0.3).trim.1, g(0.3 + 1.6).trim.1, 1.0e-6))
  assert_eq(p.frame(0.5).node(l.label.id).content, "Uploading")
}

///|
test "loader: success morphs into a green check" {
  let (scene, l) = @MotionExamples.loader_scene()
  let p = player(scene, [@Motion.at(1.0, l.result.set("success"))])
  assert_eq(p.frame(0.99).states[0], ("loader.result", "loading"))
  let f = p.frame(3.0)
  let g = f.node(l.glyph.id)
  assert_true(near(g.trim.0, 0.0, 1.0e-6) && near(g.trim.1, 1.0, 1.0e-6))
  assert_true(g.stroke.g > 0.7 && g.stroke.r < 0.3)
  assert_eq(f.node(l.label.id).content, "Complete")
  assert_true(near(g.rotation, 360.0, 0.2), msg="rotation \{g.rotation}")
  assert_eq(f.node(l.body.id).position, (110.0, 90.0))
  // The morph overshoots then lands: the glyph pops past 1.
  let mut peak = 0.0
  for k in 0..<50 {
    peak = @cmp.maximum(
      peak,
      p.frame(1.0 + k.to_double() * 0.01).node(l.glyph.id).scale.0,
    )
  }
  assert_true(peak > 1.1)
  assert_true(
    p.frame(1.3).node(l.glyph.id).path != p.frame(0.5).node(l.glyph.id).path,
  )
}

///|
test "loader: error morphs into a red cross and shakes" {
  let (scene, l) = @MotionExamples.loader_scene()
  let p = player(scene, [@Motion.at(1.0, l.result.set("error"))])
  let f = p.frame(3.0)
  assert_true(f.node(l.glyph.id).stroke.r > 0.9)
  assert_eq(f.node(l.label.id).content, "Failed")
  let x = (t : Double) => p.frame(t).node(l.body.id).position.0
  let mut lo = 1000.0
  let mut hi = -1000.0
  for k in 0..<45 {
    let v = x(1.0 + k.to_double() * 0.01)
    lo = @cmp.minimum(lo, v)
    hi = @cmp.maximum(hi, v)
  }
  assert_true(lo < 102.0 && hi > 117.0, msg="shake range \{lo}..\{hi}")
  assert_true(near(x(3.0), 110.0, 1.0e-9))
}

///|
test "loader: interrupting error with success carries on smoothly" {
  let (scene, l) = @MotionExamples.loader_scene()
  let p = player(scene, @MotionExamples.loader_script(l))
  let g = (t : Double) => p.frame(t).node(l.glyph.id)
  assert_eq(p.frame(4.5).states[0].1, "error")
  assert_eq(p.frame(5.0).states[0].1, "success")
  assert_true(
    max_step(t => g(t).stroke.g, 4.3, 5.5, 0.001) < 0.03,
    msg="colour continuous",
  )
  assert_true(max_step(t => g(t).stroke.r, 4.3, 5.5, 0.001) < 0.03)
  assert_true(
    max_step(t => p.frame(t).node(l.body.id).position.0, 3.0, 6.0, 0.001) < 2.5,
  )
  // Reset at 6.2 goes back to the spinner.
  assert_eq(p.frame(6.9).states[0].1, "loading")
}

///|
test "tabs: the pill stretches towards the target and settles" {
  let (scene, t) = @MotionExamples.tabs()
  let p = player(scene, @Motion.click(0.5, 197, 60, hold=0.08))
  let at = (time : Double) => p.frame(time)
  assert_eq(at(0.0).node(t.lead.id).position, (49.0, 60.0))
  assert_true(near(at(0.0).node(t.icons[0].id).scale.0, 1.22, 1.0e-9))
  assert_eq(at(0.0).node(t.labels[0].id).opacity, 1.0)
  assert_eq(at(0.0).node(t.labels[2].id).opacity, 0.0)
  let mut gap = 0.0
  for k in 0..<40 {
    let f = at(0.58 + k.to_double() * 0.01)
    gap = @cmp.maximum(
      gap,
      f.node(t.lead.id).position.0 - f.node(t.trail.id).position.0,
    )
  }
  assert_true(gap > 25.0, msg="stretch \{gap}")
  let f = at(2.0)
  assert_true(near(f.node(t.lead.id).position.0, 197.0, 0.05))
  assert_true(near(f.node(t.trail.id).position.0, 197.0, 0.05))
  assert_true(near(f.node(t.icons[2].id).scale.0, 1.22, 1.0e-3))
  assert_true(near(f.node(t.icons[0].id).scale.0, 1.0, 1.0e-3))
  assert_true(near(f.node(t.labels[2].id).opacity, 1.0, 1.0e-3))
  assert_true(near(f.node(t.labels[0].id).opacity, 0.0, 1.0e-3))
  let a = at(2.0).find("tabs.icon2.0").unwrap().stroke
  assert_true(a.r > 0.9, msg="active icon is white")
  let i = at(2.0).find("tabs.icon1.0").unwrap().stroke
  assert_true(i.r < 0.6, msg="inactive icon is muted")
}

///|
test "tabs: travelling left stretches left, and interruption is continuous" {
  let (scene, t) = @MotionExamples.tabs()
  let p = player(scene, @MotionExamples.tabs_script)
  let lead = (time : Double) => p.frame(time).node(t.lead.id).position.0
  let trail = (time : Double) => p.frame(time).node(t.trail.id).position.0
  // Heading home from profile (271) the lead is left of the trail.
  assert_true(trail(2.46) - lead(2.46) > 15.0)
  assert_eq(p.frame(2.0).states.length(), 6)
  assert_true(max_step(lead, 0.0, 4.4, 0.001) < 4.0)
  assert_true(max_step(trail, 0.0, 4.4, 0.001) < 4.0)
  // Search at 2.6 interrupts the trip home: it goes to search, not home.
  assert_true(near(lead(3.3), 123.0, 0.1))
  assert_true(near(lead(4.4), 49.0, 0.1))
}

///|
test "ring: progress drives a spring-smoothed arc and percentage" {
  let (scene, r) = @MotionExamples.ring()
  let p = player(scene, @MotionExamples.ring_script(r))
  let arc = (t : Double) => p.frame(t).node(r.arc.id).trim.1
  assert_eq(arc(0.0), 0.0)
  assert_eq(p.frame(0.0).node(r.percent.id).content, "0%")
  assert_true(near(arc(1.0), 0.35, 0.02))
  assert_true(
    ["35%", "36%", "37%"].contains(p.frame(0.85).node(r.percent.id).content),
  )
  let mut peak = 0.0
  for k in 0..<70 {
    peak = @cmp.maximum(peak, arc(0.3 + k.to_double() * 0.01))
  }
  assert_true(peak > 0.36 && peak < 0.45, msg="spring overshoot \{peak}")
  assert_true(arc(0.31) < 0.05, msg="eases in")
  assert_true(near(arc(1.9), 0.66, 0.02))
  assert_eq(p.frame(1.9).states, [
    ("ring.done", "running"),
    ("ring.fx", "quiet"),
  ])
}

///|
test "ring: completion pulses, draws the check and undoes on drop" {
  let (scene, r) = @MotionExamples.ring()
  let p = player(scene, @MotionExamples.ring_script(r))
  assert_eq(p.frame(2.45).states[0].1, "complete")
  let f = p.frame(3.5)
  assert_eq(f.node(r.check.id).trim, (0.0, 1.0))
  assert_true(near(f.node(r.percent.id).opacity, 0.0, 1.0e-3))
  guard f.node(r.face.id).fill is Linear(stops~, ..) else { fail("gradient") }
  assert_true(stops[0].color.g > 0.7 && stops[0].color.r < 0.3)
  assert_true(p.frame(2.7).node(r.pulse.id).opacity > 0.3)
  assert_eq(f.node(r.pulse.id).opacity, 0.0)
  let mid = p.frame(2.75).node(r.check.id).trim.1
  assert_true(mid > 0.05 && mid < 0.95, msg="check is drawing \{mid}")
  assert_true(
    max_step(t => p.frame(t).node(r.face.id).scale.0, 2.3, 3.5, 0.001) < 0.03,
  )
  // Dropping back to 0.4 undoes it.
  assert_eq(p.frame(4.5).states[0].1, "running")
  let g = p.frame(4.85)
  assert_true(["39%", "40%", "41%"].contains(g.node(r.percent.id).content))
  assert_eq(g.node(r.check.id).trim.1, 0.0)
  assert_true(near(g.node(r.percent.id).opacity, 1.0, 1.0e-3))
}
