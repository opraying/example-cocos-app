///|
/// Tolerances for native-vs-core agreement. Core Animation keeps key times,
/// timing-function control points and opacity in single precision and
/// solves timing curves numerically, so values land within ~1e-5 of the
/// exact answer; these bounds stay far below what can be seen (a Retina
/// pixel is 0.5 pt, an 8-bit colour step is 0.0039).
let tolerances : Map[String, Double] = {
  "position": 0.01,
  "transform": 1.0e-4,
  "opacity": 1.0e-4,
  "size": 0.01,
  "outline": 0.01,
  "color": 1.0e-4,
  "lineWidth": 0.001,
  "trim": 1.0e-4,
  "shadow": 0.01,
  "uniform": 1.0e-6,
}

///|
fn verify_times(example : @MotionExamples.Example) -> Array[Double] {
  let times = []
  let end = example.cycle + 1.0
  for k in 0..<300 {
    times.push(end * k.to_double() / 300.0 + 0.0013)
  }
  // Just after and before whole seconds, where many keys sit. Exact key
  // instants are skipped: there a discrete value depends on float rounding.
  for d in [0.0001, 0.001, 0.003, 0.007] {
    for k in 0..<=end.ceil().to_int() {
      times.push(k.to_double() + d)
      times.push(k.to_double() - d)
    }
  }
  let times = times.filter(t => t > 0.0)
  times.sort()
  times
}

///|
/// Discrete windows the lowering emits while replaying the script (pure,
/// no stage): each `(begin, end, change instants)`, e.g. a smoothed
/// label's string at every rounding step. An interrupted window's later
/// instants are never shown; checking near them is harmless.
fn discrete_windows(
  example : @MotionExamples.Example,
) -> Array[(Double, Double, Array[Double])] {
  let native = @MotionLower.Native::new(example.scene)
  let player = @MotionCore.Player::new(example.scene)
  let out = []
  let take = (ops : Array[@MotionLower.Op]) => {
    for op in ops {
      for a in op.anims {
        guard a.track.discrete && !a.hold && a.track.levels is [Span(b, l)] else {
          continue
        }
        let instants = []
        for k in 1..<a.track.values.length() {
          if a.track.values[k] != a.track.values[k - 1] {
            instants.push(b + a.track.times[k] * l)
          }
        }
        if !instants.is_empty() {
          out.push((b, b + l, instants))
        }
      }
    }
  }
  take(native.react(player, 0.0))
  let script = example.script
  let mut next = 0
  while true {
    let at = if next < script.length() { script[next].at } else { 1.0e9 }
    if player.next_pass(at) is Some(x) && x < 1.0e8 {
      player.advance_to(x)
      take(native.react(player, x))
      continue
    }
    if next < script.length() {
      player.send(script[next])
      next += 1
      take(native.react(player, at))
      continue
    }
    break
  }
  out
}

///|
fn fmt(x : Double) -> String {
  if x == 0.0 {
    "0"
  } else {
    let e = @math.log10(x.abs()).floor()
    let m = x / @math.pow(10.0, e)
    let digits = (m * 100.0).round() / 100.0
    "\{digits}e\{e.to_int()}"
  }
}

///|
/// Feeds `player` every exit-time pass and scripted event up to `t` and
/// hands each change to the stage as it happens.
fn catch_up(
  player : @MotionCore.Player,
  native : @MotionLower.Native,
  stage : @MotionCa.Stage,
  script : Array[@MotionCore.Event],
  next : Ref[Int32],
  t : Double,
) -> Unit {
  while true {
    let at = if next.val < script.length() {
      script[next.val].at
    } else {
      1.0e9
    }
    let limit = if at <= t { at } else { t }
    if player.next_pass(limit) is Some(x) {
      player.advance_to(x)
      stage.apply(native.react(player, x))
      continue
    }
    if at <= t {
      player.send(script[next.val])
      next.val += 1
      stage.apply(native.react(player, at))
      continue
    }
    break
  }
}

///|
/// Plays each example's script through the native stage (the state machine,
/// triggers and drives lowered at every event), the clock frozen at many
/// times (just after each event too, mid-blend and mid-interruption), the
/// sampler applied as in the demo, and compares every presentation layer
/// with the core frame. Native channels are measured separately. Returns
/// the exit code.
fn verify(examples : Array[@MotionExamples.Example]) -> Int32 {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(
      @AppKit.NSApplicationActivationPolicy::accessory(),
    ),
  )
  // Presentation layers exist only for layers committed to a window.
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(-4000.0, -4000.0, 200.0, 200.0),
    @AppKit.NSWindowStyleMask::borderless(),
  )
  let host_view = match window.content_view() {
    Some(v) => v
    None => abort("contentView")
  }
  host_view.set_wants_layer(true)
  let host = match host_view.layer() {
    Some(layer) => layer
    None => abort("layer-backed view")
  }
  window.set_alpha_value(0.0)
  window.order_back()
  let mut failed = false
  for example in examples {
    let scene = example.scene
    let native = @MotionLower.Native::new(scene)
    let stage = @MotionCa.Stage::new(scene, native~)
    host.add_sublayer(stage.container)
    let player = @MotionCore.Player::new(scene)
    stage.start(player)
    let native_errors = @MotionCa.Errors::new()
    let all = @MotionCa.Errors::new()
    let times = verify_times(example)
    for e in example.script {
      for d in [0.0005, 0.004, 0.015, 0.04, 0.09, 0.17] {
        times.push(e.at + d)
      }
    }
    // Around every instant a discrete window (a smoothed label) changes
    // its value, and between consecutive ones. The instant itself may
    // round either way (Core Animation keeps key times in single
    // precision), so times within 1e-4 s of one are skipped.
    let windows = discrete_windows(example)
    let instants = []
    for w in windows {
      let cs = w.2
      for k, c in cs {
        instants.push(c)
        for d in [2.0e-4, 1.0e-3, 4.0e-3] {
          times.push(c - d)
          times.push(c + d)
        }
        if k + 1 < cs.length() {
          times.push((c + cs[k + 1]) / 2.0)
        }
      }
    }
    instants.sort()
    let near = (t : Double, eps : Double) => {
      instants.iter().any(c => (t - c).abs() < eps)
    }
    let before = times.length()
    let times = times.filter(t => !near(t, 1.0e-4))
    let skipped = before - times.length()
    times.sort()
    let words = scene.nodes
      .mapi((id, _) => id)
      .filter(id => native.owns(id, Words))
    let mut text_checks = 0
    let mut text_mid = 0
    let mut text_near = 0
    let mut copy_checks = 0
    let next = Ref(0)
    for t in times {
      catch_up(player, native, stage, example.script, next, t)
      let frame = player.frame(t)
      stage.seek(t)
      @QuartzCore.CATransaction::begin()
      @QuartzCore.CATransaction::set_disable_actions(true)
      stage.show(frame)
      @QuartzCore.CATransaction::commit()
      @QuartzCore.CATransaction::flush()
      stage.measure(frame, native_errors, native_only=true)
      stage.measure(frame, all)
      copy_checks += stage.measure_copies(frame, native_errors, player~)
      text_checks += words.length()
      if windows.iter().any(w => t > w.0 && t < w.1) {
        text_mid += words.length()
      }
      if near(t, 5.0e-3) {
        text_near += words.length()
      }
    }
    stage.measure_replicators(native_errors)
    stage.container.remove_from_superlayer()
    let mut ok = native_errors.flags == 0 && all.flags == 0
    let report = (errors : @MotionCa.Errors) => {
      let parts = []
      for kind in @MotionCa.kinds {
        let worst = errors.worst_of(kind)
        if worst > tolerances[kind] {
          ok = false
        }
        parts.push("\{kind} \{fmt(worst)}")
      }
      parts.join(", ")
    }
    let native_line = report(native_errors)
    let all_line = report(all)
    let sampled = native.plan.sampled
    println(
      "\{if ok { "ok  " } else { "FAIL" }} \{example.name}: \{native.plan.tracks.length()} autoplay tracks, \{native.live.length()} live channels, \{native.replicators.length()} replicators, \{sampled.length()} sampled properties, \{times.length()} times, \{example.script.length()} events",
    )
    println("    native:   \{native_line}")
    println(
      "    rendered: \{all_line}; discrete mismatches \{native_errors.flags + all.flags}",
    )
    if !instants.is_empty() || !words.is_empty() {
      println(
        "    text:     \{text_checks} native string checks (\{text_mid} inside discrete windows, \{text_near} within 5 ms of one of \{instants.length()} change instants; \{skipped} times within 1e-4 s of one skipped)",
      )
    }
    if copy_checks > 0 {
      println(
        "    copies:   \{copy_checks} delayed replicator copies measured at their own clock",
      )
    }
    for reason in sampled {
      println("    sampled:  \{reason}")
    }
    if !ok {
      failed = true
      for errors in [native_errors, all] {
        for kind in @MotionCa.kinds {
          if errors.worst_of(kind) > tolerances[kind] {
            println("    worst \{kind} at \{errors.where_of(kind)}")
          }
        }
        for detail in errors.details {
          println("    \{detail}")
        }
      }
    }
  }
  if failed {
    1
  } else {
    0
  }
}
