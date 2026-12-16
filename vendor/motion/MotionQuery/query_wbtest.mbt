///|
fn near(a : Double, b : Double, tol : Double) -> Bool {
  (a - b).abs() <= tol
}

///|
fn show_box(b : Box?) -> String {
  match b {
    Some(b) => "[\{b.left}, \{b.top}] .. [\{b.right}, \{b.bottom}]"
    None => "none"
  }
}

///|
fn show_spans(spans : Array[Interval]) -> String {
  spans.map(i => "[\{i.from}, \{i.to}]").join(" ")
}

///|
test "box maths" {
  let a : Box = { left: 0.0, top: 0.0, right: 10.0, bottom: 10.0, }
  let b : Box = { left: 13.0, top: 14.0, right: 20.0, bottom: 20.0, }
  let c : Box = { left: 5.0, top: 5.0, right: 8.0, bottom: 8.0, }
  assert_true(a.contains(c))
  assert_false(a.contains(b))
  assert_true(a.overlaps(c))
  assert_false(a.overlaps(b))
  assert_true(near(a.gap(b), 5.0, 0.000000000001))
  assert_eq(a.gap(c), 0.0)
  assert_eq(a.union(b), { left: 0.0, top: 0.0, right: 20.0, bottom: 20.0, })
}

///|
test "toggle: knob bounds at rest, off and on" {
  let (scene, _) = @MotionExamples.toggle()
  let trace = Trace::new(scene, events=@MotionExamples.toggle_script)
  // Track 104x60 at (100, 62): x 48..152, y 32..92.
  let track = trace.bounds("switch.track", 0.0)
  assert_eq(show_box(track), "[48, 32] .. [152, 92]")
  // Knob 52x52 at (72, 62) when off.
  assert_eq(show_box(trace.bounds("switch.knob", 0.0)), "[46, 36] .. [98, 88]")
  // The click at 0.75 interrupts it on the way right; the click at 1.6
  // (held 0.35) turns it on, and it settles on the right by t = 3.
  let on = trace.bounds("switch.knob", 3.0).unwrap()
  assert_true(near(on.center().0, 128.0, 0.5), msg=show_box(Some(on)))
  assert_eq(trace.stage(), { left: 0.0, top: 0.0, right: 200.0, bottom: 150.0, })
}

///|
test "toggle: knob stays on stage and overlaps the track through interruptions" {
  let (scene, _) = @MotionExamples.toggle()
  let trace = Trace::new(scene, events=@MotionExamples.toggle_script)
  let (ok, bad) = check(trace, 3.2, on_stage("switch.knob", trace.stage()))
  assert_true(ok, msg="off stage: " + show_spans(bad))
  let spans = intervals(trace, 3.2, overlaps("switch.knob", "switch.track"))
  assert_eq(show_spans(spans), "[0, 3.2]")
  assert_eq(total(spans), 3.2)
}

///|
test "toggle: changes lists the scripted events" {
  let (scene, _) = @MotionExamples.toggle()
  let trace = Trace::new(scene, events=@MotionExamples.toggle_script)
  let changes = trace.changes(3.2)
  for ev in @MotionExamples.toggle_script {
    if ev.at <= 3.2 {
      assert_true(changes.contains(ev.at), msg="missing \{ev.at}")
    }
  }
  // Queries work in any order, backwards included.
  ignore(trace.frame(2.0))
  ignore(trace.frame(0.1))
}

///|
test "shimmer: the clipped beam never leaves its bar" {
  let scene = @MotionExamples.shimmer()
  let trace = Trace::new(scene)
  let (ok, bad) = check(trace, 3.2, frame => {
    match (bounds(frame, "row0.beam"), bounds(frame, "row0")) {
      (Some(beam), Some(bar)) => bar.contains(beam)
      _ => false
    }
  })
  assert_true(ok, msg="beam outside bar: " + show_spans(bad))
  // Without the clip the beam starts past the bar's left edge.
  let bar = trace.bounds("row0", 0.0).unwrap()
  let beam = trace.bounds("row0.beam", 0.0).unwrap()
  assert_true(near(beam.left, bar.left, 0.001), msg=show_box(Some(beam)))
  // The beam sweeps: later its visible part reaches further right.
  let later = trace.bounds("row0.beam", 0.8).unwrap()
  assert_true(later.right > beam.right + 10.0, msg=show_box(Some(later)))
}

///|
test "intervals: edges are bisected to precision" {
  let scene = @MotionExamples.shimmer()
  let trace = Trace::new(scene)
  let spans = intervals(trace, 2.0, f => f.time >= 0.5 && f.time < 1.25)
  assert_eq(spans.length(), 1)
  assert_true(near(spans[0].from, 0.5, 0.00001), msg=show_spans(spans))
  assert_true(near(spans[0].to, 1.25, 0.00001), msg=show_spans(spans))
  let (ok, bad) = check(trace, 2.0, f => f.time < 1.25)
  assert_false(ok)
  assert_eq(bad.length(), 1)
  assert_true(near(bad[0].from, 1.25, 0.00001))
  assert_true(near(bad[0].to, 2.0, 0.000000001))
}
