///|
test "shimmer beams advance on the autoplay loop" {
  let scene = @MotionExamples.shimmer()
  let p = @MotionCore.Player::new(scene)
  fn x(key : String, t : Double) -> Double {
    match p.frame(t).find(key) {
      Some(n) => n.position.0
      None => abort("missing \{key}")
    }
  }
  let x0 = x("row0.beam", 0.0)
  let x1 = x("row0.beam", 0.8)
  let x2 = x("row0.beam", 1.6)
  assert_true(x1 > x0)
  // One full cycle returns near the start (forever loop).
  assert_true((x2 - x0).abs() < 1.0)
  // Same duration from t=0: every row has advanced by mid-sweep.
  assert_true(x("row1.beam", 0.4) > x("row1.beam", 0.0))
  assert_true(x("row2.beam", 0.4) > x("row2.beam", 0.0))
  assert_true(x("think.bar.beam", 0.4) > x("think.bar.beam", 0.0))
}
