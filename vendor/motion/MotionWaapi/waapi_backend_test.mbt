///|
test "WAAPI Basic lowering: linear and cubic-bezier timing, delay, and fill modes" {
  let ch_lin = @MotionUi.Change::new(
    Opacity,
    from=Scalar(0.0),
    to=Scalar(1.0),
    curve=@MotionCurve.Curve::timing(0.25, ease=Linear),
  )
  let plans_lin = @MotionWaapi.lower_to_waapi_plans(ch_lin)
  assert_eq(plans_lin.length(), 1)
  let p = plans_lin[0]
  assert_eq(p.property, "opacity")
  assert_eq(p.duration_ms, 250.0)
  assert_eq(p.delay_ms, 0.0)
  assert_eq(p.composite, "replace")
  assert_eq(p.fill, "none")
  assert_eq(p.keyframes.length(), 2)
  assert_eq(p.keyframes[0], { offset: 0.0, value: "0", easing: Some("linear"), })
  assert_eq(p.keyframes[1], { offset: 1.0, value: "1", easing: None, })

  let ch_cubic = @MotionUi.Change::new(
    CornerRadius,
    from=Scalar(4.0),
    to=Scalar(16.0),
    curve=@MotionCurve.Curve::timing(0.3, ease=OutCubic, delay=0.1),
  )
  let plans_cubic = @MotionWaapi.lower_to_waapi_plans(
    ch_cubic,
    hold_forwards=true,
  )
  assert_eq(plans_cubic.length(), 1)
  let pc = plans_cubic[0]
  assert_eq(pc.property, "borderRadius")
  assert_true((pc.duration_ms - 300.0).abs() < 1.0e-6)
  assert_true((pc.delay_ms - 100.0).abs() < 1.0e-6)
  assert_eq(pc.fill, "both")
  assert_eq(pc.keyframes[0].value, "4px")
  assert_eq(pc.keyframes[1].value, "16px")
  assert_eq(pc.keyframes[0].easing, Some("cubic-bezier(0.33, 1, 0.68, 1)"))
}

///|
test "WAAPI Spring lowering: underdamped, critical, overdamped, and play_in emit Hermite keyframes" {
  let curves : Array[@MotionCurve.Curve] = [
    @MotionCurve.Curve::bouncy(),
    @MotionCurve.Curve::smooth(),
    @MotionCurve.Curve::spring(
      @MotionCore.Spring::new(stiffness=100.0, damping=40.0, mass=1.0),
    ),
    @MotionCurve.Curve::soft(seconds=0.3),
    @MotionCurve.Curve::pop(seconds=0.3),
  ]
  for curve in curves {
    let ch = @MotionUi.Change::new(
      Opacity,
      from=Scalar(0.0),
      to=Scalar(1.0),
      curve~,
    )
    let plans = @MotionWaapi.lower_to_waapi_plans(ch)
    assert_eq(plans.length(), 1)
    let plan = plans[0]
    assert_eq(plan.property, "opacity")
    assert_true(plan.duration_ms > 0.0)
    assert_true(plan.keyframes.length() >= 3)
    assert_eq(plan.keyframes[0].offset, 0.0)
    assert_eq(plan.keyframes[0].value, "0")
    let last = plan.keyframes[plan.keyframes.length() - 1]
    assert_eq(last.offset, 1.0)
    assert_eq(last.value, "1")
    // Offsets must be strictly increasing in [0, 1]
    for i in 1..<plan.keyframes.length() {
      assert_true(plan.keyframes[i].offset > plan.keyframes[i - 1].offset)
    }
  }
}

///|
test "WAAPI Residual mode emits composite=add and residual translate endpoints" {
  let ch = @MotionUi.Change::new(
    Position,
    from=Point(20.0, 40.0),
    to=Point(120.0, 90.0),
    curve=@MotionCurve.Curve::timing(0.2, ease=Linear),
    mode=Residual,
  )
  let plans = @MotionWaapi.lower_to_waapi_plans(ch)
  assert_eq(plans.length(), 1)
  let plan = plans[0]
  assert_eq(plan.property, "transform")
  assert_eq(plan.composite, "add")
  assert_eq(plan.keyframes[0].value, "translate(-100px, -50px)")
  assert_eq(plan.keyframes[1].value, "translate(0px, 0px)")
}

///|
test "WAAPI channel formatters cover all 8 UI CSS channels" {
  assert_eq(@MotionWaapi.format_channel_value(Opacity, Scalar(0.5)), [
    ("opacity", "0.5"),
  ])
  assert_eq(
    @MotionWaapi.format_channel_value(
      BackgroundColor,
      Rgba(1.0, 0.0, 0.5, 0.75),
    ),
    [("backgroundColor", "rgba(255, 0, 128, 0.75)")],
  )
  assert_eq(
    @MotionWaapi.format_channel_value(BorderColor, Rgba(0.0, 1.0, 0.0, 1.0)),
    [("borderColor", "rgba(0, 255, 0, 1)")],
  )
  assert_eq(@MotionWaapi.format_channel_value(CornerRadius, Scalar(12.0)), [
    ("borderRadius", "12px"),
  ])
  assert_eq(@MotionWaapi.format_channel_value(BorderWidth, Scalar(2.0)), [
    ("borderWidth", "2px"),
  ])
  assert_eq(@MotionWaapi.format_channel_value(Position, Point(10.0, 20.0)), [
    ("transform", "translate(10px, 20px)"),
  ])
  assert_eq(@MotionWaapi.format_channel_value(Bounds, Point(200.0, 80.0)), [
    ("width", "200px"),
    ("height", "80px"),
  ])
  let m = @MotionUi.centered_affine(100.0, 50.0, sx=0.5, sy=0.5)
  assert_eq(@MotionWaapi.format_channel_value(AffineTransform, Affine(m)), [
    ("transform", "matrix(0.5, 0, 0, 0.5, 25, 12.5)"),
  ])

  // Bounds change lowers into two independent WAAPI plans (width + height)
  let bounds_ch = @MotionUi.Change::new(
    Bounds,
    from=Point(100.0, 40.0),
    to=Point(200.0, 80.0),
    curve=@MotionCurve.Curve::timing(0.2, ease=Linear),
  )
  let bounds_plans = @MotionWaapi.lower_to_waapi_plans(bounds_ch)
  assert_eq(bounds_plans.length(), 2)
  assert_eq(bounds_plans[0].property, "width")
  assert_eq(bounds_plans[1].property, "height")
}

///|
test "WaapiBackend headless retire idempotence, presentation_rect, and cancel" {
  let rect_map : Map[Int32, (Double, Double, Double, Double)] = Map([
    (7, (10.0, 20.0, 160.0, 48.0)),
  ])
  let backend = @MotionWaapi.WaapiBackend::new(fn(_id, _ch) { None }, resolve_rect=fn(
    id,
  ) {
    rect_map.get(id)
  })
  assert_eq(backend.presentation_rect(7), Some((10.0, 20.0, 160.0, 48.0)))
  assert_eq(backend.presentation_rect(99), None)

  // Instant / headless retire invokes finalize synchronously exactly once and returns false
  let calls : Ref[Int32] = { val: 0, }
  let ch = @MotionUi.Change::new(
    Opacity,
    from=Scalar(1.0),
    to=Scalar(0.0),
    curve=@MotionCurve.Curve::timing(0.15, ease=Linear),
  )
  let accepted = backend.retire(7, [ch], fn() { calls.val = calls.val + 1 })
  assert_false(accepted)
  assert_eq(calls.val, 1)

  // apply, set_playback_rate & cancel in headless Node/Bun are safe no-ops
  assert_eq(backend.playback_rate(), 1.0)
  backend.set_playback_rate(0.35)
  assert_eq(backend.playback_rate(), 0.35)
  backend.set_playback_rate(-1.0)
  assert_eq(backend.playback_rate(), 1.0)
  backend.apply(7, [ch])
  backend.cancel(7)
  assert_eq(calls.val, 1)
}

///|
test "WAAPI AffineTransform spring with large pixel translation stays compact" {
  let from_m = @MotionUi.centered_affine(
    0.0,
    0.0,
    tx=-240.0,
    ty=0.0,
    sx=0.85,
    sy=1.0,
  )
  let to_m = @MotionUi.centered_affine(0.0, 0.0)
  let ch = @MotionUi.Change::new(
    AffineTransform,
    from=Affine(from_m),
    to=Affine(to_m),
    curve=@MotionCurve.Curve::spring(
      @MotionCore.Spring::new(stiffness=420.0, damping=32.0, mass=1.0),
    ),
  )
  let plans = @MotionWaapi.lower_to_waapi_plans(ch)
  assert_eq(plans.length(), 1)
  let plan = plans[0]
  assert_eq(plan.property, "transform")
  // Must stay compact (~9-25 Hermite cubic-bezier keyframes), never explode to thousands.
  assert_true(plan.keyframes.length() >= 3 && plan.keyframes.length() <= 40)
  assert_eq(plan.keyframes[0].offset, 0.0)
  assert_eq(plan.keyframes[plan.keyframes.length() - 1].offset, 1.0)
}
