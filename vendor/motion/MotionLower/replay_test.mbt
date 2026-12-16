///|
/// Replays tracks with Core Animation's timing model (nested levels, key
/// times, per-segment timing functions) and checks them against the core
/// evaluator, so the lowering is exact before any native code runs.
fn replay(track : @MotionLower.Track, t : Double) -> @MotionLower.Sample {
  let mut now = if t > 0.0 { t } else { 0.0 }
  for level in track.levels {
    now = level.read(now)
  }
  let p = now / track.levels[track.levels.length() - 1].duration()
  let lerp = (a : @MotionLower.Sample, b : @MotionLower.Sample, u : Double) => {
    a.ca_lerp(b, u)
  }
  let times = track.times
  if track.discrete {
    let mut i = 0
    while i + 1 < track.values.length() && times[i + 1] <= p {
      i += 1
    }
    return track.values[i]
  }
  if p <= times[0] {
    return track.values[0]
  }
  let mut i = 0
  while i + 2 < times.length() && times[i + 1] <= p {
    i += 1
  }
  let span = times[i + 1] - times[i]
  let s = if span <= 0.0 { 1.0 } else { (p - times[i]) / span }
  let s = if s > 1.0 { 1.0 } else { s }
  let u = match track.timings[i] {
    Linear => s
    Cubic(x1, y1, x2, y2) => @MotionCore.Ease::Bezier(x1, y1, x2, y2).at(s)
  }
  lerp(track.values[i], track.values[i + 1], u)
}

///|
/// Whether the track's outermost level has switched it on at `t`.
fn active(track : @MotionLower.Track, t : Double, hold : Bool) -> Bool {
  match track.levels[0] {
    From(b) => t >= b
    Span(b, d) if !hold => t >= b && t < b + d
    _ => true
  }
}

///|
fn distance(a : @MotionLower.Sample, b : @MotionLower.Sample) -> Double {
  let d = (x : Double, y : Double) => (x - y).abs()
  let most = (xs : Array[Double]) => {
    xs.fold(init=0.0, (m, x) => if x > m { x } else { m })
  }
  match (a, b) {
    (Scalar(x), Scalar(y)) => d(x, y)
    (Point(x0, y0), Point(x1, y1)) => most([d(x0, x1), d(y0, y1)])
    (Rgba(r0, g0, b0, a0), Rgba(r1, g1, b1, a1)) =>
      most([d(r0, r1), d(g0, g1), d(b0, b1), d(a0, a1)])
    (Shape(g), Shape(h)) =>
      match
        (
          @MotionCore.Value::Path(g.path()).components(),
          @MotionCore.Value::Path(h.path()).components(),
        ) {
        (Some(x), Some(y)) if x.length() == y.length() =>
          most(Array::makei(x.length(), i => d(x[i], y[i])))
        _ => @double.infinity
      }
    (Paint(_), Paint(_)) | (List(_), List(_)) => {
      let (x, y) = (a.components(), b.components())
      if x.length() == y.length() {
        most(Array::makei(x.length(), i => d(x[i], y[i])))
      } else {
        @double.infinity
      }
    }
    _ => if a == b { 0.0 } else { @double.infinity }
  }
}

///|
test "lowered tracks replay to the core evaluator" {
  let scenes = @MotionExamples.all().map(e => (e.name, e.scene))
  let failures = []
  for entry in scenes {
    let (name, scene) = entry
    let plan = @MotionLower.plan(scene)
    let player = @MotionCore.Player::new(scene)
    let mut worst = 0.0
    for k in 0..<=500 {
      let t = 6.0 * k.to_double() / 500.0 + 1.0e-4
      let frame = player.frame(t)
      for track in plan.tracks {
        if !active(track, t, true) {
          continue
        }
        let node = frame.node(track.node)
        let want = @MotionLower.expected(node)
        guard want.search_by(c => c.0 == track.channel) is Some(i) else {
          failures.push(
            "\{name} \{track.node}: no expected \{track.channel.key_path(node.kind)}",
          )
          continue
        }
        let want = if track.channel is Gradient {
          @MotionLower.sample_of(Gradient, Paint(node.fill))
        } else {
          want[i].1
        }
        let err = distance(replay(track, t), want)
        if err > worst {
          worst = err
        }
        if err > 2.0 * @MotionLower.tolerance(track.channel) &&
          failures.length() < 20 {
          failures.push(
            "\{name} t=\{t} \{node.key} \{track.channel.key_path(node.kind)}: error \{err}",
          )
        }
      }
    }
    println(
      "\{name}: \{plan.tracks.length()} tracks, \{plan.sampled.length()} sampled, replay max error \{worst}",
    )
  }
  if !failures.is_empty() {
    fail(failures.join("\n"))
  }
}

///|
test "gallery lowers every channel natively" {
  let plan = @MotionLower.plan(@MotionExamples.gallery())
  assert_eq(plan.sampled, [])
  let channels = plan.tracks.map(t => t.channel)
  for
    c in [
      @MotionLower.Channel::Position,
      Rotation,
      Opacity,
      Hidden,
      Bounds,
      Outline,
      Fill,
      Stroke,
      LineWidth,
      StrokeEnd,
      ShadowOpacity,
      ShadowOffset,
      ShadowRadius,
      Words,
    ] {
    assert_true(channels.contains(c), msg="missing \{c.key_path(Rect)}")
  }
}

///|
test "machine-driven and spring properties go to the sampler" {
  let plan = @MotionLower.plan(@MotionExamples.toggle().0)
  assert_eq(plan.tracks.length(), 0)
  assert_true(plan.sampled.contains("switch.knob.position: state machine"))
  let (scene, c) = @MotionExamples.checkmark()
  let check = @MotionLower.plan(scene)
  assert_true(check.sampled.iter().any(s => s.has_prefix("badge.scale_x")))
  assert_true(check.tracks.iter().any(t => t.channel is StrokeEnd))
  // The burst becomes a CAReplicatorLayer; its dot animates natively.
  let native = @MotionLower.Native::new(scene)
  assert_eq(native.replicators, [c.burst.id])
  assert_true(check.tracks.iter().any(t => t.node == c.dot.id))
  assert_eq(native.plan.sampled, [])
}

///|
test "sub_ease keeps the curve" {
  let curve = @MotionCore.Ease::Bezier(0.42, 0.0, 0.58, 1.0)
  guard @MotionLower.sub_ease(0.42, 0.0, 0.58, 1.0, 0.25, 0.75)
    is Some(Cubic(a, b, c, d)) else {
    fail("no sub curve")
  }
  let e0 = curve.at(0.25)
  let e1 = curve.at(0.75)
  for i in 0..<=10 {
    let s = i.to_double() / 10.0
    let want = (curve.at(0.25 + 0.5 * s) - e0) / (e1 - e0)
    let got = @MotionCore.Ease::Bezier(a, b, c, d).at(s)
    assert_true((want - got).abs() < 1.0e-9, msg="s=\{s}: \{got} vs \{want}")
  }
}

///|
fn add(a : @MotionLower.Sample, b : @MotionLower.Sample) -> @MotionLower.Sample {
  let (x, y) = (a.components(), b.components())
  a.with_components(Array::makei(x.length(), i => x[i] + y[i]))
}

///|
/// What Core Animation shows for a channel after `op` at time `t`: the
/// model value, then each animation in order (additive ones add).
fn shown(op : @MotionLower.Op, t : Double) -> @MotionLower.Sample {
  let mut v = op.model.unwrap()
  for a in op.anims {
    let got = match a.paused {
      Some(frozen) => Some(replay(a.track, frozen))
      None =>
        if active(a.track, t, a.hold) {
          Some(replay(a.track, t))
        } else {
          None
        }
    }
    if got is Some(s) {
      v = if a.additive { add(v, s) } else { s }
    }
  }
  v
}

///|
/// Plays each example's script through `Native::react`, replays the
/// lowered channels as Core Animation would and compares them with the
/// core frame at many times, including just after every event.
test "live channels replay to the core evaluator through every event" {
  let lines = []
  let failures = []
  for example in @MotionExamples.all() {
    let scene = example.scene
    let native = @MotionLower.Native::new(scene)
    let player = @MotionCore.Player::new(scene)
    let ops : Map[(Int32, @MotionLower.Channel), @MotionLower.Op] = Map([])
    let apply = (list : Array[@MotionLower.Op]) => {
      for op in list {
        ops[(op.node, op.channel)] = op
      }
    }
    apply(native.react(player, 0.0))
    let events = example.script
    let times = []
    for k in 0..<800 {
      times.push((example.cycle + 0.5) * k.to_double() / 800.0 + 3.0e-4)
    }
    for e in events {
      for d in [1.0e-4, 0.003, 0.02, 0.07] {
        times.push(e.at + d)
      }
    }
    times.sort()
    let mut next = 0
    let mut worst = 0.0
    let mut count = 0
    for t in times {
      while true {
        let at = if next < events.length() { events[next].at } else { 1.0e9 }
        let limit = if at <= t { at } else { t }
        if player.next_pass(limit) is Some(x) {
          player.advance_to(x)
          apply(native.react(player, x))
          continue
        }
        if at <= t {
          player.send(events[next])
          next += 1
          apply(native.react(player, at))
          continue
        }
        break
      }
      let frame = player.frame(t)
      for entry in native.live {
        let (id, channel) = entry
        guard ops.get(entry) is Some(op) else { continue }
        let n = frame.node(id)
        guard @MotionLower.expected(n).search_by(c => c.0 == channel) is Some(i) else {
          continue
        }
        let want = if channel is Gradient {
          @MotionLower.sample_of(Gradient, Paint(n.fill))
        } else {
          @MotionLower.expected(n)[i].1
        }
        let err = distance(shown(op, t), want)
        count += 1
        if err > worst {
          worst = err
        }
        if err > 2.0 * @MotionLower.tolerance(channel) && failures.length() < 30 {
          failures.push(
            "\{example.name} t=\{t} \{n.key} \{channel.key_path(n.kind)}: error \{err}",
          )
        }
      }
    }
    lines.push(
      "\{example.name}: \{native.live.length()} live channels, \{count} checks, max error \{worst}",
    )
  }
  println(lines.join("\n"))
  if !failures.is_empty() {
    fail(failures.join("\n"))
  }
}

///|
test "lab: everything interactive is live, a scrub is a paused animation" {
  let (scene, lab) = @MotionExamples.lab()
  let native = @MotionLower.Native::new(scene)
  assert_eq(native.plan.sampled, [])
  for
    entry in [
      (lab.card.id, @MotionLower.Channel::Position),
      (lab.card.id, Gradient),
      (lab.ring.id, Rotation),
      (lab.ring.id, Stroke),
      (lab.blob.id, ScaleX),
      (lab.knob.id, Position),
      (lab.meter.id, StrokeEnd),
      (lab.badge.id, Hidden),
    ] {
    assert_true(native.live.contains(entry))
  }
  assert_eq(native.replicators.length(), 1)
  let player = @MotionCore.Player::new(scene)
  ignore(native.react(player, 0.0))
  player.send(@Motion.at(1.0, lab.progress.set(0.5)))
  let ops = native.react(player, 1.0)
  assert_eq(ops.length(), 1)
  guard ops[0].anims is [{ paused: Some(at), .. }] else { fail("not paused") }
  assert_eq(at, 0.5)
  // Hovering adds the card's spring offsets as additive animations.
  player.send(@Motion.hover(1.2, 80, 60))
  let ops = native.react(player, 1.2)
  guard ops.search_by(op => op.node == lab.card.id && op.channel is Position)
    is Some(i) else {
    fail("no position op")
  }
  assert_eq(ops[i].model, Some(Point(80.0, 52.0)))
  assert_true(
    ops[i].anims.length() > 0 && ops[i].anims.iter().all(a => a.additive),
  )
}

///|
test "a smoothed label lowers to discrete string keyframes at every change" {
  let (scene, r) = @MotionExamples.ring()
  let native = @MotionLower.Native::new(scene)
  assert_eq(native.plan.sampled, [])
  assert_true(native.live.contains((r.percent.id, @MotionLower.Channel::Words)))
  let player = @MotionCore.Player::new(scene)
  ignore(native.react(player, 0.0))
  let check = (at : Double) => {
    let ops = native.react(player, at)
    guard ops.search_by(op => op.node == r.percent.id && op.channel is Words)
      is Some(i) else {
      fail("no string op at \{at}")
    }
    guard ops[i].anims is [{ track, additive: false, hold: false, .. }] else {
      fail("not one discrete window")
    }
    assert_true(track.discrete)
    assert_eq(track.times.length(), track.values.length() + 1)
    guard track.levels is [Span(begin, length)] else { fail("not a span") }
    assert_eq(begin, at)
    let text = (t : Double) => {
      @MotionLower.expected(player.frame(t).node(r.percent.id))
    }
    let words = (t : Double) => {
      let all = text(t)
      all[all.search_by(c => c.0 == @MotionLower.Channel::Words).unwrap()].1
    }
    assert_eq(track.values[0], words(at + 1.0e-7))
    // Each key is a change instant of the core's string, to 1e-9 s.
    for k in 1..<track.values.length() {
      let c = begin + track.times[k] * length
      assert_eq(words(c - 2.0e-8), track.values[k - 1])
      assert_eq(words(c + 2.0e-8), track.values[k])
    }
    // After the window the model holds the final string.
    assert_eq(ops[i].model, Some(words(begin + length + 0.5)))
    track.values.length()
  }
  player.send(@Motion.at(0.3, r.progress.set(0.35)))
  let first = check(0.3)
  // 0% to 35% with spring overshoot: every percent is a key.
  assert_true(first >= 36, msg="only \{first} strings")
  // Interrupted mid-blend: the new window starts from the shown string.
  player.send(@Motion.at(0.45, r.progress.set(0.9)))
  assert_true(check(0.45) > 20)
}

///|
/// Catch up a fresh player + Native through events with `at <= t`.
fn catch_up_to(
  scene : @MotionCore.Scene,
  events : Array[@MotionCore.Event],
  t : Double,
) -> (
  @MotionCore.Player,
  @MotionLower.Native,
  Map[(Int32, @MotionLower.Channel), @MotionLower.Op],
) {
  let native = @MotionLower.Native::new(scene)
  let player = @MotionCore.Player::new(scene)
  let ops : Map[(Int32, @MotionLower.Channel), @MotionLower.Op] = Map([])
  let apply = (list : Array[@MotionLower.Op]) => {
    for op in list {
      ops[(op.node, op.channel)] = op
    }
  }
  apply(native.react(player, 0.0))
  let mut next = 0
  while true {
    let at = if next < events.length() { events[next].at } else { 1.0e9 }
    let limit = if at <= t { at } else { t }
    if player.next_pass(limit) is Some(x) {
      player.advance_to(x)
      apply(native.react(player, x))
      continue
    }
    if at <= t {
      player.send(events[next])
      next += 1
      apply(native.react(player, at))
      continue
    }
    break
  }
  (player, native, ops)
}

///|
test "ring reverse scrub: rebuilt live ops keep decreasing percentages" {
  let (scene, r) = @MotionExamples.ring()
  let events = @MotionExamples.ring_script(r)
  // Acceptance mid-scrub: after progress has advanced, never stuck at 0%.
  let (p243, _, ops243) = catch_up_to(scene, events, 2.43)
  let want243 = p243.frame(2.43).node(r.percent.id).content
  assert_true(want243 != "0%", msg="core at 2.43 still 0%: \{want243}")
  guard ops243.get((r.percent.id, Words)) is Some(op243) else {
    fail("no Words op at 2.43")
  }
  assert_eq(
    shown(op243, 2.43),
    Text(want243),
    msg="CA replay at 2.43 want \{want243}",
  )

  let times = [2.0, 1.85, 1.6, 1.3, 1.05, 0.85, 0.55]
  let mut prev_content = ""
  for t in times {
    let (player, _, ops) = catch_up_to(scene, events, t)
    let want = player.frame(t).node(r.percent.id).content
    guard ops.get((r.percent.id, Words)) is Some(op) else {
      fail("no Words op at t=\{t}")
    }
    assert_eq(shown(op, t), Text(want), msg="t=\{t} want \{want}")
    assert_true(want != "0%", msg="t=\{t} stuck at 0%")
    prev_content = want
  }
  ignore(prev_content)
}

///|
test "ring reverse scrub: stale late ops would wrongly show settled model" {
  let (scene, r) = @MotionExamples.ring()
  let events = @MotionExamples.ring_script(r)
  // Catch up to after the 1.9 → 0.82 set, then sample an earlier time
  // without rebuilding — the discrete window no longer covers it.
  let (player, _, ops) = catch_up_to(scene, events, 2.0)
  guard ops.get((r.percent.id, @MotionLower.Channel::Words)) is Some(op) else {
    fail("no Words op")
  }
  let early = 0.5
  let stale = shown(op, early)
  let want = player.frame(early).node(r.percent.id).content
  // Stale sampling must NOT match the core frame at the earlier time
  // (this is the Preview bug: seeking back without re-lowering).
  assert_true(
    stale != Text(want) || want == "0%",
    msg="stale unexpectedly matched \{want}",
  )
  // Rebuilding at the earlier time restores the match.
  let (p2, _, ops2) = catch_up_to(scene, events, early)
  guard ops2.get((r.percent.id, @MotionLower.Channel::Words)) is Some(op2) else {
    fail("no rebuilt Words op")
  }
  assert_eq(shown(op2, early), Text(p2.frame(early).node(r.percent.id).content))
}
