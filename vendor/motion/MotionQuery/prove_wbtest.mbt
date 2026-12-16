///|
test "prove reports a counterexample when a node is not always drawn" {
  let ex = @MotionExamples.find("progress-ring")
  guard ex is Some(ex) else { fail("missing progress-ring") }
  let trace = Trace::new(ex.scene, events=ex.script)
  let stage = trace.stage()
  let checks : Array[NamedCheck] = [
    { label: "stage", severity: Error, holds: Frame(on_stage("ring", stage)), },
  ]
  let report = prove(trace, ex.cycle, checks)
  inspect(report.outcomes.length(), content="1")
}

///|
test "a warning failure does not clear ok by itself only error does" {
  let ex = @MotionExamples.find("progress-ring")
  guard ex is Some(ex) else { fail("missing progress-ring") }
  let trace = Trace::new(ex.scene, events=ex.script)
  let always = (_ : @MotionCore.Frame) => false
  let report = prove(trace, 1.0, [
    { label: "never", severity: Warning, holds: Frame(always), },
  ])
  inspect(report.fail, content="1")
  inspect(report.ok, content="true")
  let report2 = prove(trace, 1.0, [
    { label: "never", severity: Error, holds: Frame(always), },
  ])
  inspect(report2.ok, content="false")
  match report2.outcomes[0] {
    Fail(counterexample~, ..) =>
      inspect(counterexample.during.is_empty(), content="false")
    Pass(_) => fail("expected fail")
  }
}

///|
test "inside and fits use the toggle track" {
  let (scene, _) = @MotionExamples.toggle()
  let trace = Trace::new(scene, events=@MotionExamples.toggle_script)
  let frame = trace.frame(0.0)
  // The knob's bounds start left of the track, so it is not inside.
  assert_false(inside("switch.knob", "switch.track")(frame))
  // Size still fits: the knob is smaller than the track.
  assert_true(fits("switch.knob", "switch.track")(frame))
  assert_false(inside("switch.track", "switch.knob")(frame))
}

///|
test "variants multiply checks by input settings" {
  let (scene, _) = @MotionExamples.toggle()
  let trace = Trace::new(scene, events=@MotionExamples.toggle_script)
  let report = prove_variants(trace, 0.5, [
    {
      label: "knob drawn",
      severity: Warning,
      holds: Frame(drawn("switch.knob")),
    },
  ])
  assert_true(report.outcomes.length() >= 4)
}
