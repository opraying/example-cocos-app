///|
test "HostMotionCommon curve_of_transition covers Immediate, Timing, and Spring" {
  assert_true(@HostMotionCommon.curve_of_transition(Immediate).is_instant())
  let c = @HostMotionCommon.curve_of_transition(
    @UiHostCore.anim_timing(duration_ms=250.0, easing=EaseOut, delay_ms=50.0),
  )
  assert_false(c.is_instant())
  assert_true((c.duration() - 0.25).abs() < 1.0e-6)
  assert_true((c.delay() - 0.05).abs() < 1.0e-6)
  let sp = @HostMotionCommon.curve_of_transition(
    @UiHostCore.anim_spring(stiffness=300.0, damping=28.0, mass=1.0),
  )
  assert_false(sp.is_instant())
}

///|
test "HostMotionCommon build_frame_changes handles top-left, centered_anchor, and DOM epsilon" {
  let curve = @MotionCurve.Curve::timing(0.2, ease=Linear)
  let r0 = @Taffy.Rect::new(x=10.0, y=20.0, w=100.0, h=40.0)
  let r1 = @Taffy.Rect::new(x=10.0, y=20.0, w=100.0, h=96.0)
  // Top-left anchor: only Bounds changed
  let tl = @HostMotionCommon.build_frame_changes(r0, r1, curve)
  assert_eq(tl.length(), 1)
  assert_true(tl[0].channel is Bounds)
  assert_true(tl[0].mode is Residual)
  // Centered anchor (UIKit): height growth shifts center Y from 40 -> 68, so both Position & Bounds emit
  let centered = @HostMotionCommon.build_frame_changes(
    r0,
    r1,
    curve,
    centered_anchor=true,
  )
  assert_eq(centered.length(), 2)
  assert_true(centered[0].channel is Position)
  assert_eq(centered[0].from, @MotionLower.Sample::Point(60.0, 40.0))
  assert_eq(centered[0].to, @MotionLower.Sample::Point(60.0, 68.0))
  assert_true(centered[1].channel is Bounds)
  // DOM sub-pixel epsilon suppresses < 0.5px jitter and uses FromPresentation for Bounds
  let r_jitter = @Taffy.Rect::new(x=10.2, y=20.3, w=100.0, h=96.0)
  let dom_ch = @HostMotionCommon.build_frame_changes(
    r0,
    r_jitter,
    curve,
    bounds_mode=FromPresentation,
    epsilon=0.5,
  )
  assert_eq(dom_ch.length(), 1)
  assert_true(dom_ch[0].channel is Bounds)
  assert_true(dom_ch[0].mode is FromPresentation)
}

///|
test "HostMotionCommon build_presence_changes covers Fade, Grow, Pop, Slide" {
  let curve = @MotionCurve.Curve::timing(0.2, ease=Linear)
  assert_eq(
    @HostMotionCommon.build_presence_changes(80.0, 40.0, None, curve, true).length(),
    0,
  )
  assert_eq(
    @HostMotionCommon.build_presence_changes(80.0, 40.0, Fade, curve, true).length(),
    1,
  )
  assert_eq(
    @HostMotionCommon.build_presence_changes(
      80.0,
      40.0,
      Grow(scale=0.9),
      curve,
      false,
    ).length(),
    2,
  )
  let slide_in = @HostMotionCommon.build_presence_changes(
    80.0,
    40.0,
    Slide(dx=0.0, dy=12.0),
    curve,
    true,
  )
  assert_eq(slide_in.length(), 2)
  assert_true(slide_in[1].channel is Position)
  assert_true(slide_in[1].mode is Residual)
  let slide_out = @HostMotionCommon.build_presence_changes(
    80.0,
    40.0,
    Slide(dx=0.0, dy=12.0),
    curve,
    false,
  )
  assert_eq(slide_out.length(), 2)
  assert_true(slide_out[1].channel is AffineTransform)
}

///|
test "HostMotionCommon parse_tailwind_keyframe and gesture velocity handoff" {
  assert_eq(@HostMotionCommon.parse_tailwind_keyframe(None), None)
  assert_eq(@HostMotionCommon.parse_tailwind_keyframe(Some("none")), None)
  assert_eq(
    @HostMotionCommon.parse_tailwind_keyframe(Some("spin 1s linear infinite")),
    Some(Spin),
  )
  assert_eq(
    @HostMotionCommon.parse_tailwind_keyframe(
      Some("pulse 2s cubic-bezier(0.4, 0, 0.6, 1) infinite"),
    ),
    Some(Pulse),
  )
  assert_eq(
    @HostMotionCommon.parse_tailwind_keyframe(Some("bounce 1s infinite")),
    Some(Bounce),
  )
  assert_eq(
    @HostMotionCommon.parse_tailwind_keyframe(
      Some("ping 1s cubic-bezier(0, 0, 0.2, 1) infinite"),
    ),
    Some(Ping),
  )

  let tr = @UiHostCore.anim_spring_with_velocity(
    stiffness=280.0,
    damping=24.0,
    velocity_pts=600.0,
    delta_pts=100.0,
  )
  let c = @HostMotionCommon.curve_of_transition(tr)
  assert_false(c.is_instant())
  // Positive initial velocity pushes early progress faster than zero velocity.
  let c0 = @HostMotionCommon.curve_of_transition(
    @UiHostCore.anim_spring(stiffness=280.0, damping=24.0, velocity=0.0),
  )
  assert_true(c.progress(0.02) > c0.progress(0.02))
}
