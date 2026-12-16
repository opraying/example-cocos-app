///|
test "AsyncTextPrewarmQueue: learned_widths FIFO max 3, viewport windowing, and generation token" {
  let q = @Fabric.AsyncTextPrewarmQueue::new()
  assert_eq(q.generation(), 1UL)
  assert_true(q.is_generation_current(1UL))

  // Learn 4 distinct widths + near-duplicate + invalid -> FIFO keeps last 3.
  q.learn_width("msg_body", 0.0)
  q.learn_width("msg_body", -10.0)
  q.learn_width("msg_body", 200.0)
  q.learn_width("msg_body", 200.3) // near-dup within 0.5px ignored
  q.learn_width("msg_body", 320.0)
  q.learn_width("msg_body", 480.0)
  q.learn_width("msg_body", 600.0)
  assert_eq(q.learned_widths_for("msg_body"), [320.0, 480.0, 600.0])

  // Viewport ahead-4 / behind-3 windowing.
  let (s_down, e_down) = @Fabric.prewarm_viewport_window(
    1000.0,
    200.0,
    scrolling_down=true,
    total_height=5000.0,
  )
  assert_eq(s_down, 400.0) // 1000 - 3*200
  assert_eq(e_down, 2000.0) // 1000 + 200 + 4*200

  let (s_up, e_up) = @Fabric.prewarm_viewport_window(
    1000.0,
    200.0,
    scrolling_down=false,
    total_height=5000.0,
  )
  assert_eq(s_up, 200.0) // 1000 - 4*200
  assert_eq(e_up, 1800.0) // 1000 + 200 + 3*200

  // Generation invalidation advances generation & epoch, optionally clearing learned widths.
  let g2 = q.bump_generation(clear_learned=false)
  assert_eq(g2, 2UL)
  assert_false(q.is_generation_current(1UL))
  assert_true(q.is_generation_current(2UL))
  assert_eq(q.learned_widths_for("msg_body"), [320.0, 480.0, 600.0])

  ignore(q.bump_generation(clear_learned=true))
  assert_eq(q.learned_widths_for("msg_body"), [])
}

///|
test "nav_overlay: Porter-Duff underlay dim alpha and ModalOutsidePressGuard" {
  // Constant optical dimming invariant: 1 - (1 - a_under) * (1 - a_over * p) == target.
  let target = 0.4
  let overlay_alpha = 0.4
  for step in 0..<=10 {
    let p = step.to_double() / 10.0
    let a_under = @Fabric.compute_underlay_dim_alpha(target, overlay_alpha, p)
    let combined = 1.0 - (1.0 - a_under) * (1.0 - overlay_alpha * p)
    assert_true((combined - target).abs() < 1.0e-9)
  }
  // Safe divide guard when overlay_alpha * progress == 1.0.
  assert_eq(@Fabric.compute_underlay_dim_alpha(0.5, 1.0, 1.0), 0.0)

  // ModalOutsidePressGuard double-check semantics.
  let guard_state = @Fabric.ModalOutsidePressGuard::new()
  // Outside down + outside up (window stationary) -> dismiss.
  guard_state.on_pointer_down(false, window_x=100.0, window_y=200.0)
  assert_true(guard_state.is_armed())
  assert_true(guard_state.on_pointer_up(false, window_x=100.0, window_y=200.0))
  assert_false(guard_state.is_armed())

  // Inside down + outside up (drag-out) -> do NOT dismiss.
  guard_state.on_pointer_down(true, window_x=100.0, window_y=200.0)
  assert_false(guard_state.on_pointer_up(false, window_x=100.0, window_y=200.0))

  // Outside Ctrl+click -> do NOT dismiss.
  guard_state.on_pointer_down(false, ctrl_click=true)
  assert_false(guard_state.on_pointer_up(false))

  // Outside down + window dragged + outside up -> do NOT dismiss.
  guard_state.on_pointer_down(false, window_x=100.0, window_y=200.0)
  assert_false(guard_state.on_pointer_up(false, window_x=120.0, window_y=200.0))
}

///|
test "FrameProfiler: main_instructions recorded and summarized with 0UL default" {
  let prof = @Fabric.FrameProfiler::new(capacity=8)
  prof.record(input_us=100L, total_us=500L) // default main_instructions = 0UL
  prof.record(input_us=200L, total_us=800L, main_instructions=120000UL)
  prof.record_sample(
    @Fabric.FrameSample::new(total_us=900L, main_instructions=180000UL),
  )
  assert_eq(prof.sample_at(0).unwrap().main_instructions, 0UL)
  assert_eq(prof.sample_at(1).unwrap().main_instructions, 120000UL)
  assert_eq(prof.latest().unwrap().main_instructions, 180000UL)
  let sum = prof.summary()
  assert_eq(sum.total_main_instructions, 300000UL)
  assert_true((sum.avg_main_instructions - 100000.0).abs() < 1.0e-9)
}

///|
test "SelectionShape: single rect, multi-line midline snap + collinear prune, and disconnected runs" {
  // 1. Single line rect -> 4 corners with radius = min(20*0.25, edge/2) = 5.0.
  let single = @Fabric.build_selection_polygons([
    @Fabric.Rect::new(x=10.0, y=20.0, w=100.0, h=20.0),
  ])
  assert_eq(single.length(), 1)
  assert_eq(single[0].corners.length(), 4)
  for c in single[0].corners {
    assert_true((c.radius - 5.0).abs() < 1.0e-9)
  }

  // 2. Two identical-width lines with small 2px gap -> snapped to midline and pruned to 4 corners!
  let same_w = @Fabric.build_selection_polygons([
    @Fabric.Rect::new(x=0.0, y=22.0, w=80.0, h=20.0), // intentionally unsorted
    @Fabric.Rect::new(x=0.0, y=0.0, w=80.0, h=20.0),
  ])
  assert_eq(same_w.length(), 1)
  assert_eq(same_w[0].corners.length(), 4)

  // 3. Stair-step two lines (line 1 indented, line 2 wider left, shorter right) -> 8 corners with adaptive radii.
  let stair = @Fabric.build_selection_polygons([
    @Fabric.Rect::new(x=20.0, y=0.0, w=100.0, h=20.0),
    @Fabric.Rect::new(x=0.0, y=22.0, w=90.0, h=20.0),
  ])
  assert_eq(stair.length(), 1)
  assert_eq(stair[0].corners.length(), 8)
  // Midline snap at y=21 expands each line height from 20 to 21, so base_r = 21 * 0.25 = 5.25.
  for c in stair[0].corners {
    assert_true(c.radius > 0.0 && c.radius <= 5.25 + 1.0e-9)
  }

  // 4. Disconnected lines (gap > 0.5 * min_h) -> 2 separate polygons.
  let split = @Fabric.build_selection_polygons([
    @Fabric.Rect::new(x=0.0, y=0.0, w=100.0, h=20.0),
    @Fabric.Rect::new(x=0.0, y=40.0, w=100.0, h=20.0),
  ])
  assert_eq(split.length(), 2)
}
