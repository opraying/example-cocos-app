///|
fn x_of(p : @Motion.Player, n : @Motion.Node, t : Double) -> Double {
  p.value(n.id, Position, t).vec().0
}

///|
/// Largest change between samples `dt` apart over `[t0, t1]`.
fn biggest_step(
  f : (Double) -> Double,
  t0 : Double,
  t1 : Double,
  dt : Double,
) -> Double {
  let mut worst = 0.0
  let mut t = t0
  while t < t1 {
    let d = (f(t + dt) - f(t)).abs()
    if d > worst {
      worst = d
    }
    t = t + dt
  }
  worst
}

///|
fn slider(
  ease : @Motion.Ease,
) -> (@Motion.Scene, @Motion.Node, @Motion.BoolInput) {
  let s = @Motion.scene(width=200, height=100)
  let dot = s.circle(radius=10, at=(0, 50), fill=@Motion.solid(0xff0000))
  let go = s.bool("go")
  let l = s.layer("l")
  let a = l.state("a", set=[dot.position.set((0, 50))])
  let b = l.state("b", set=[dot.position.set((100, 50))])
  l.transition(a, b, when=[go.is_true()], dur=1.0, ease~)
  l.transition(b, a, when=[go.is_false()], dur=1.0, ease~)
  (s.build(), dot, go)
}

///|
test "tween transitions land exactly and interruptions do not jump" {
  let (scene, dot, go) = slider(InOut)
  let p = @Motion.Player::new(scene)
  p.send(@Motion.at(1.0, go.set(true)))
  p.send(@Motion.at(1.4, go.set(false)))
  p.send(@Motion.at(1.7, go.set(true)))
  assert_eq(x_of(p, dot, 0.9), 0.0)
  assert_eq(x_of(p, dot, 1.0), 0.0)
  assert_eq(x_of(p, dot, 2.7), 100.0)
  assert_eq(x_of(p, dot, 5.0), 100.0)
  let shown = x_of(p, dot, 1.4 - 1.0e-9)
  assert_true((x_of(p, dot, 1.4) - shown).abs() < 1.0e-6)
  assert_true(biggest_step(t => x_of(p, dot, t), 0.0, 3.0, 0.001) < 0.4)
}

///|
test "spring transitions keep position and velocity through interruptions" {
  let (scene, dot, go) = slider(@Motion.spring(duration=0.5, bounce=0.3))
  let p = @Motion.Player::new(scene)
  p.send(@Motion.at(0.5, go.set(true)))
  p.send(@Motion.at(0.62, go.set(false)))
  let f = (t : Double) => x_of(p, dot, t)
  let t = 0.62
  let dt = 1.0e-5
  let before = (f(t) - f(t - dt)) / dt
  let after = (f(t + dt) - f(t)) / dt
  assert_true(before > 100.0)
  assert_true(
    (before - after).abs() < 0.01 * before.abs(),
    msg="\{before} vs \{after}",
  )
  assert_true((f(t) - f(t - 1.0e-9)).abs() < 1.0e-5)
  // Momentum carries it further right before it turns back.
  assert_true(f(0.7) > f(0.62))
  assert_true(f(3.0).abs() < 0.01)
}

///|
test "exit time moves on by itself, at the exact time" {
  let s = @Motion.scene(width=100, height=100)
  let box = s.rect(size=(10, 10), at=(50, 50))
  let poke = s.trigger("poke")
  let l = s.layer("l")
  let idle = l.state("idle")
  let pop = l.state("pop", set=[box.scale.set(2)])
  l.transition(idle, pop, when=[poke.fired()], dur=0)
  l.transition(pop, idle, after=0.25, dur=0)
  let p = @Motion.Player::new(s.build())
  p.send(@Motion.at(1.0, poke.fire()))
  assert_eq(p.frame(1.1).states[0].1, "pop")
  assert_eq(p.frame(1.2499).states[0].1, "pop")
  assert_eq(p.frame(1.25).states[0].1, "idle")
  assert_eq(p.value(box.id, ScaleY, 1.2).num(), 2.0)
  assert_eq(p.value(box.id, ScaleY, 1.3).num(), 1.0)
}

///|
test "a trigger restarts a state and one-shots continue from in-flight values" {
  let s = @Motion.scene(width=100, height=100)
  let box = s.rect(size=(10, 10), at=(50, 50))
  let ping = s.trigger("ping")
  s.on_fire(
    ping,
    box.rotation.to(90, dur=1.0, ease=Linear).then(box.rotation.to(0, dur=0)),
  )
  let p = @Motion.Player::new(s.build())
  p.send(@Motion.at(1.0, ping.fire()))
  p.send(@Motion.at(1.5, ping.fire()))
  let r = (t : Double) => p.value(box.id, Rotation, t).num()
  assert_eq(r(1.25), 22.5)
  assert_eq(r(1.5), 45.0)
  assert_eq(r(2.0), 67.5)
  assert_eq(r(2.6), 0.0)
}

///|
test "number inputs drive, smooth, scrub and label" {
  let s = @Motion.scene(width=100, height=100)
  let bar = s.rect(size=(10, 10), at=(0, 0))
  let line = s.path(
    @Motion.Path::polygon([(0, 0), (50, 0)], closed=false),
    stroke=@Motion.hex(0),
  )
  let caption = s.text("0%")
  let level = s.number(
    "level",
    max=100,
    smooth=@Motion.spring(duration=0.3, bounce=0.4),
  )
  let progress = s.number("progress")
  s.drive(level, bar.scale_y, 0.0, 2.0)
  s.drive(progress, line.trim_end, 0.0, 1.0)
  s.scrub(progress, bar.rotation.to(180, from=0, dur=2.0, ease=Linear))
  s.label(caption, level, x => "\{x.round().to_int()}%")
  let p = @Motion.Player::new(s.build())
  p.send(@Motion.at(1.0, progress.set(0.25)))
  p.send(@Motion.at(1.0, level.set(50)))
  p.send(@Motion.at(2.0, progress.set(7)))
  assert_eq(p.value(line.id, TrimEnd, 1.5).num(), 0.25)
  assert_eq(p.value(bar.id, Rotation, 1.5).num(), 45.0)
  assert_eq(p.value(line.id, TrimEnd, 2.5).num(), 1.0)
  let sy = (t : Double) => p.value(bar.id, ScaleY, t).num()
  assert_eq(sy(1.0), 0.0)
  let mut top = 0.0
  for k in 0..<100 {
    top = @cmp.maximum(top, sy(1.0 + k.to_double() / 100.0))
  }
  assert_true(top > 1.05, msg="spring smoothing overshoots: \{top}")
  assert_true((sy(4.0) - 1.0).abs() < 1.0e-3)
  assert_eq(p.value(caption.id, Content, 4.0).text(), "50%")
}

///|
test "choices select states; hiding waits for the blend" {
  let s = @Motion.scene(width=100, height=100)
  let spinner = s.circle(radius=10, at=(50, 50), fill=@Motion.solid(0x0000ff))
  let mode = s.choice("mode", ["idle", "busy"])
  let l = s.layer("l")
  let idle = l.state("idle", set=[
    spinner.visible.set(false),
    spinner.opacity.set(0),
  ])
  let busy = l.state(
    "busy",
    play=spinner.rotation.to(360, from=0, dur=1, ease=Linear).repeat(),
  )
  l.from_any(busy, when=[mode.equals("busy")], dur=0.2)
  l.from_any(idle, when=[mode.equals("idle")], dur=0.2)
  let p = @Motion.Player::new(s.build())
  assert_eq(p.frame(0.0).nodes[1].visible, false)
  p.send(@Motion.at(1.0, mode.set("busy")))
  p.send(@Motion.at(2.5, mode.set("idle")))
  let f = p.frame(1.25)
  assert_eq(f.nodes[1].visible, true)
  assert_eq(f.nodes[1].rotation, 90.0)
  assert_eq(p.frame(2.6).nodes[1].visible, true)
  assert_true(p.frame(2.6).nodes[1].opacity < 1.0)
  assert_eq(p.frame(2.71).nodes[1].visible, false)
  assert_eq(f.inputs[0].1, "busy")
}

///|
test "listeners hit shapes, not boxes" {
  let s = @Motion.scene(width=200, height=200)
  let disc = s.circle(radius=50, at=(100, 100), fill=@Motion.solid(0))
  let hot = s.bool("hot")
  let n = s.number("clicks", max=10)
  ignore(n)
  s.listen(disc, Enter, [hot.set(true)])
  s.listen(disc, Leave, [hot.set(false)])
  let clicked = s.bool("clicked")
  s.listen(disc, Click, [clicked.toggle()])
  let scene = s.build()
  let events = [
    @Motion.hover(0.1, 140, 140),
    @Motion.hover(0.2, 120, 120),
    ..@Motion.click(0.3, 55, 55),
    ..@Motion.click(0.5, 100, 140),
    @Motion.press(0.7, 100, 100),
    @Motion.release(0.8, 10, 10),
  ]
  let at = (t : Double) => @Motion.frame(scene, events, t).inputs
  assert_eq(at(0.15)[0].1, "false")
  assert_eq(at(0.25)[0].1, "true")
  assert_eq(at(0.45)[2].1, "false")
  assert_eq(at(0.65)[2].1, "true")
  assert_eq(at(0.9)[2].1, "true")
  assert_eq(at(0.9)[0].1, "false")
}

///|
test "frames are a pure function of the events up to t" {
  let (scene, dot, go) = slider(@Motion.spring(bounce=0.2))
  let events = [
    @Motion.at(0.2, go.set(true)),
    @Motion.at(0.5, go.set(false)),
    @Motion.at(0.55, go.set(true)),
  ]
  let live = @Motion.Player::new(scene)
  for e in events {
    live.send(e)
  }
  for k in 0..<40 {
    let t = k.to_double() * 0.03
    let a = @Motion.frame(scene, events, t).node(dot.id).position
    let b = @Motion.frame(scene, events.filter(e => e.at <= t), t).node(dot.id).position
    let c = live.frame(t).node(dot.id).position
    assert_eq(a, b)
    assert_eq(a, c)
  }
}

///|
test "replicators shift time, transform and tint each copy" {
  let s = @Motion.scene(width=200, height=200)
  let bar = s.rect(size=(4, 12), at=(0, -30), fill=Solid(@Motion.hex(0xffffff)))
  let spin = s.replicator(
    count=12,
    at=(100, 100),
    step_rotation=30,
    delay=0.1,
    color_step=(0, 0, 0, -0.05),
    children=[bar],
  )
  s.play(bar.opacity.to(0, from=1, dur=1.2, ease=Linear).repeat())
  let f = @Motion.Player::new(s.build()).frame(0.6)
  assert_eq(f.nodes.length(), 14)
  let third = f.find("rect1#3").unwrap()
  assert_true((third.opacity - 0.75).abs() < 1.0e-9)
  assert_true((third.tint.a - 0.85).abs() < 1.0e-9)
  let (x, y) = third.world.apply(2, 6)
  assert_true((x - 130.0).abs() < 1.0e-9 && (y - 100.0).abs() < 1.0e-9)
  ignore(spin)
}

///|
test "masks and clips appear in the frame" {
  let s = @Motion.scene(width=100, height=100)
  let card = s.rect(size=(80, 80), radius=12, at=(50, 50), clip=true)
  let shine = s.rect(size=(20, 120), at=(0, 40), rotation=20, parent=card)
  let window = s.circle(radius=30, at=(40, 40))
  s.mask(card, window)
  let f = @Motion.Player::new(s.build()).frame(0)
  assert_eq(f.nodes.length(), 4)
  assert_eq(f.nodes[1].clip, true)
  assert_eq(f.nodes[2].mask_of, Some(1))
  assert_eq(f.nodes[3].node, shine.id)
}
