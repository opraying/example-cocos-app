///|
test "lab: a one-shot that ends away from its start keeps its end" {
  let (scene, lab) = @MotionExamples.lab()
  let p = @MotionCore.Player::new(scene)
  for e in @MotionExamples.lab_script() {
    p.send(e)
  }
  // Fired at 0.98 (click release), the quarter turn ends at 1.48 and
  // stays; the second click (2.68) starts from there.
  assert_true(p.value(lab.blob.id, Rotation, 1.1).num() > 10.0)
  assert_eq(p.value(lab.blob.id, Rotation, 2.0).num(), 90.0)
  assert_eq(p.value(lab.blob.id, Rotation, 3.9).num(), 90.0)
  let step = (t : Double) => {
    (p.value(lab.blob.id, Rotation, t + 1.0e-4).num() -
    p.value(lab.blob.id, Rotation, t).num()).abs()
  }
  assert_true(step(1.48) < 1.0)
}

///|
test "lab: parts describe a blend on its target" {
  let (scene, lab) = @MotionExamples.lab()
  let p = @MotionCore.Player::new(scene)
  p.send(@Motion.hover(0.3, 80, 60))
  let (base, decays) = p.parts(lab.card.id, Position, 0.4)
  assert_eq(base, Still(Vec(80.0, 52.0)))
  assert_eq(decays.length(), 1)
  assert_eq(decays[0].at, 0.3)
  assert_eq(decays[0].delta, [0.0, 8.0])
  // value = base + offset
  let want = p.value(lab.card.id, Position, 0.4).vec().1
  assert_true((52.0 + decays[0].offset(0.1)[1] - want).abs() < 1.0e-9)
}

///|
test "lab: busy finishes by exit time" {
  let (scene, lab) = @MotionExamples.lab()
  let p = @MotionCore.Player::new(scene)
  p.send(@Motion.at(1.1, lab.mode.set("busy")))
  assert_eq(p.next_pass(5.0), Some(2.2))
  p.advance_to(2.2)
  assert_eq(p.states(2.21)[1], ("mode", "done"))
  assert_eq(p.next_pass(5.0), None)
}
