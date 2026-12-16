///|
test "HostMotionCommon Handoff preserves velocity within_ms and resets past window" {
  let handoff = @HostMotionCommon.Handoff::new(within_ms=180.0)
  let r_a = @Taffy.Rect::new(x=10.0, y=10.0, w=80.0, h=32.0)
  let r_b = @Taffy.Rect::new(x=140.0, y=10.0, w=110.0, h=32.0)
  let r_c = @Taffy.Rect::new(x=280.0, y=24.0, w=96.0, h=40.0)

  let p_a = handoff.enter("a", r_a, 0.0)
  assert_eq(p_a.rect, r_a)
  assert_eq(handoff.sample_rect(0.0), Some(r_a))

  // Switch a -> b immediately while a is active
  ignore(handoff.enter("b", r_b, 20.0))
  let (mid_rect, mid_vel) = handoff.sample(60.0).unwrap()
  assert_true(mid_rect.x > r_a.x && mid_rect.x < r_b.x)
  assert_true(mid_vel.0 > 0.0)

  // Mid-flight handoff b -> c at t=60ms preserves instantaneous position & velocity
  let p_c = handoff.enter("c", r_c, 60.0)
  assert_true((p_c.vx - mid_vel.0).abs() < 1.0e-9)
  assert_true((p_c.vy - mid_vel.1).abs() < 1.0e-9)
  assert_true((p_c.vw - mid_vel.2).abs() < 1.0e-9)
  let (at_handoff, vel_handoff) = handoff.sample(60.0).unwrap()
  assert_true((at_handoff.x - mid_rect.x).abs() < 1.0e-9)
  assert_true((vel_handoff.0 - mid_vel.0).abs() < 1.0e-9)
  assert_true(handoff.to_motion_changes(60.0).length() >= 1)

  // Settle at c, then leave c and re-enter a within within_ms (180ms) -> smooth flight
  assert_true(handoff.is_settled(2000.0))
  handoff.leave("c", 2000.0)
  ignore(handoff.enter("a", r_a, 2080.0))
  let (re_rect, _) = handoff.sample(2095.0).unwrap()
  assert_true(re_rect.x > r_a.x && re_rect.x < r_c.x)

  // Leave a and wait longer than within_ms (180ms) -> snaps directly without flight
  handoff.leave("a", 3000.0)
  let p_expired = handoff.enter("b", r_b, 3250.0)
  assert_eq(p_expired.velocity(), (0.0, 0.0, 0.0, 0.0))
  assert_eq(handoff.sample_rect(3250.0), Some(r_b))
}

///|
test "HostMotionCommon HeroThumb::fly_to computes cut, box, corners, and aspect-preserving picture" {
  let thumb = @HostMotionCommon.HeroThumb::make(
    rect=@Taffy.Rect::new(x=20.0, y=40.0, w=100.0, h=100.0),
    media_w=1600.0,
    media_h=900.0,
    corners=@HostMotionCommon.CornerRadii4::make(
      tl=12.0,
      tr=12.0,
      br=8.0,
      bl=8.0,
    ),
    fit=Cover,
    clip=@Taffy.Rect::new(x=20.0, y=48.0, w=100.0, h=92.0),
  )
  let stage = @Taffy.Rect::new(x=0.0, y=0.0, w=400.0, h=400.0)
  let stage_corners = @HostMotionCommon.CornerRadii4::zero()

  let f0 = thumb.fly_to(stage, 0.0, stage_corners~, stage_fit=Contain)
  assert_eq(f0.box, thumb.rect)
  assert_eq(f0.cut, thumb.clip.unwrap())
  assert_eq(f0.corners, thumb.corners)
  // Cover 16:9 inside 100x100 -> height=100, width=177.777...
  assert_true((f0.picture.h - 100.0).abs() < 1.0e-6)
  assert_true((f0.picture.w / f0.picture.h - 16.0 / 9.0).abs() < 1.0e-9)

  let f_mid = thumb.fly_to(stage, 0.5, stage_corners~, stage_fit=Contain)
  assert_eq(f_mid.box, @Taffy.Rect::new(x=10.0, y=20.0, w=250.0, h=250.0))
  assert_eq(f_mid.cut, @Taffy.Rect::new(x=10.0, y=24.0, w=250.0, h=246.0))
  assert_eq(
    f_mid.corners,
    @HostMotionCommon.CornerRadii4::make(tl=6.0, tr=6.0, br=4.0, bl=4.0),
  )
  // Aspect ratio 16:9 is preserved at every point along the flight!
  assert_true((f_mid.picture.w / f_mid.picture.h - 16.0 / 9.0).abs() < 1.0e-9)
  assert_true(
    (f_mid.picture_local.x - (f_mid.picture.x - f_mid.box.x)).abs() < 1.0e-9,
  )

  let f1 = thumb.fly_to(stage, 1.0, stage_corners~, stage_fit=Contain)
  assert_eq(f1.box, stage)
  assert_eq(f1.cut, stage)
  assert_eq(f1.corners, stage_corners)
  // Letterbox 16:9 inside 400x400 -> width=400, height=225, y=87.5
  assert_eq(f1.picture, @Taffy.Rect::new(x=0.0, y=87.5, w=400.0, h=225.0))
}
