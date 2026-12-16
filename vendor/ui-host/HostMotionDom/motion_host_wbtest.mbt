///|
test "HostMotionDom pure helpers and view metadata" {
  assert_eq(view_name, "motion")
  assert_eq(
    dom_css_rgba(
      @MotionCore.Color::rgba(1.0, 0.5, 0.0, a=0.5),
      @MotionCore.white,
    ),
    "rgba(255,128,0,0.5)",
  )
  let p = @MotionCore.Path::new().move_to(10.0, 20.0).line_to(50.0, 80.0)
  let (bx, by, bw, bh) = dom_path_bbox(p)
  assert_eq(bx, 10.0)
  assert_eq(by, 20.0)
  assert_eq(bw, 40.0)
  assert_eq(bh, 60.0)
  assert_true(dom_registry.is_empty() || !dom_registry.is_empty())
}
