///|
test "emit report covers CA, Web, SVG, Lottie" {
  let ex = @MotionExamples.find("progress-ring")
  guard ex is Some(ex) else { fail("missing progress-ring") }
  let reports = @MotionLower.target_reports(ex.scene, ex.cycle)
  inspect(reports.length(), content="4")
  inspect(reports[0].target, content="ca")
  inspect(reports[1].target, content="web-canvas2d")
  inspect(reports[2].target, content="svg")
  inspect(reports[3].target, content="lottie")
}
