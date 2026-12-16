///|
/// Unit tests (`native+js`) for `ViewPropsPatch` Visual-Only zero-layout classification
/// and `FrameProfiler` / `FrameSample` / `FrameProfileSummary` stage telemetry.

///|
test "ViewPropsPatch classifies pure visual props vs layout-affecting props and bridges StyleEngine diffs" {
  let empty = @Fabric.ViewPropsPatch::empty()
  assert_true(empty.is_empty())
  assert_false(empty.affects_layout())
  assert_true(empty.is_visual_only())

  let blue : @Fabric.ColorRGBA = { r: 0.2, g: 0.5, b: 1.0, a: 1.0, }
  let visual_only : @Fabric.ViewPropsPatch = {
    ..empty,
    background: Some(blue),
    border_color: Some(blue),
    border_colors: Some((blue, blue, blue, blue)),
    border_style: Some(1),
    corner_radius: Some(8.0),
    corner_radii: Some((8.0, 8.0, 8.0, 8.0)),
    corner_continuous: Some(true),
    shadow: Some((0.0, 4.0, 12.0, 0.0, blue, false)),
    ring: Some((2.0, 1.0, blue, blue, false)),
    gradient: Some((1, 256, blue, None, 0.5, blue)),
    backdrop_blur: Some(12.0),
    cursor: Some(1),
    text_color: Some(blue),
    text_decoration: Some(1),
    placeholder_color: Some(blue),
    pointer_events: Some(None_),
    user_select: Some(None_),
    touch_action: Some(@Fabric.TouchActionSpec::manipulation()),
    focused_visual: Some(true),
    appearance_dark: Some(true),
    native_value: Some(0.5),
    native_tint: Some(blue),
  }
  assert_false(visual_only.is_empty())
  assert_false(visual_only.affects_layout())
  assert_true(visual_only.is_visual_only())

  // Layout-affecting triggers: text, font_size, font_weight, border_width, clips, native_widget
  let layout_patches : Array[@Fabric.ViewPropsPatch] = [
    { ..visual_only, text: Some("updated"), },
    { ..visual_only, font_size: Some(18.0), },
    { ..visual_only, font_weight: Some(700), },
    { ..visual_only, line_height: Some(24.0), },
    { ..visual_only, max_lines: Some(2), },
    { ..visual_only, font_family: Some("Menlo"), },
    { ..visual_only, italic: Some(true), },
    { ..visual_only, letter_spacing: Some(1.5), },
    { ..visual_only, border_width: Some(2.0), },
    { ..visual_only, border_widths: Some((1.0, 2.0, 1.0, 2.0)), },
    { ..visual_only, clips: Some(true), },
    { ..visual_only, hidden: Some(true), },
    { ..visual_only, image_uri: Some("https://example.com/a.png"), },
    { ..visual_only, svg_uri: Some("icon.svg"), },
    { ..visual_only, input_value: Some("hello"), },
    { ..visual_only, input_multiline: Some(true), },
    { ..visual_only, native_kind: Some(2), },
    { ..visual_only, native_bezel: Some(1), },
    { ..visual_only, native_control_size: Some(1), },
    { ..visual_only, native_options: Some(["A", "B"]), },
    { ..visual_only, native_date_mode: Some(1), },
  ]
  for p in layout_patches {
    assert_false(p.is_empty())
    assert_true(p.affects_layout())
    assert_false(p.is_visual_only())
  }

  // End-to-end StyleEngine -> visual_patch_to_view_props -> diff_from -> is_visual_only
  let engine = @FabricStyle.StyleEngine::new()
  let r1 = engine.resolve(
    class_str="p-3 border-2 border-gray-300 bg-white shadow-sm",
  )
  let (vp1, _) = @FabricStyle.diff_visuals(None, r1.visuals)
  let (props1, _) = @Fabric.visual_patch_to_view_props(None, r1.visuals, vp1)

  let r2 = engine.resolve(
    class_str="p-3 border-2 border-blue-500 border-dashed bg-blue-50 shadow-lg cursor-pointer",
  )
  let (vp2, _) = @FabricStyle.diff_visuals(Some(r1.visuals), r2.visuals)
  let (raw2, changed2) = @Fabric.visual_patch_to_view_props(
    Some(r1.visuals),
    r2.visuals,
    vp2,
  )
  assert_true(changed2)
  let (delta2, delta_changed) = raw2.diff_from(props1)
  assert_true(delta_changed)
  assert_false(delta2.is_empty())
  assert_true(delta2.is_visual_only())
  assert_false(delta2.affects_layout())
}

///|
test "FrameProfiler computes exact p50/p95/p99, layout_skip_rate, and 60Hz/120Hz budget rates" {
  let prof = @Fabric.FrameProfiler::new()
  assert_eq(prof.capacity(), @Fabric.DEFAULT_FRAME_PROFILE_CAPACITY)
  assert_eq(prof.len(), 0)
  assert_eq(prof.latest(), None)
  let empty = prof.summary()
  assert_eq(empty, @Fabric.FrameProfileSummary::empty())

  // Record 100 frames with total_us = 100, 200, ..., 10000 in scrambled order
  // (verifies sorting + exact nearest-rank percentiles + exact 4000us/8000us boundaries).
  // Coprime step 37 mod 100 visits every value 1..=100 exactly once.
  let mut k = 0
  for i in 0..<100 {
    k = (k + 37) % 100
    let val = (k + 1).to_int64() * 100L
    let skipped = i % 4 != 0
    prof.record(
      input_us=20L,
      reconcile_us=30L,
      style_us=40L,
      layout_us=if skipped { 0L } else { 50L },
      commit_us=10L,
      total_us=val,
      layout_skipped=skipped,
      nodes_patched=3,
      nodes_created=1,
      nodes_recycled=2,
    )
  }
  assert_eq(prof.len(), 100)
  assert_eq(prof.total_frames(), 100L)

  let s = prof.summary()
  assert_eq(s.sample_count, 100)
  assert_eq(s.total_frames, 100L)
  assert_eq(s.p50_us, 5000L)
  assert_eq(s.p95_us, 9500L)
  assert_eq(s.p99_us, 9900L)
  assert_eq(s.max_us, 10000L)
  assert_eq(s.layout_skipped_frames, 75)
  assert_eq(s.layout_skip_rate, 0.75)
  assert_eq(s.budget_120hz_rate, 0.4)
  assert_eq(s.budget_60hz_rate, 0.8)
  assert_eq(s.total_nodes_patched, 300L)
  assert_eq(s.total_nodes_created, 100L)
  assert_eq(s.total_nodes_recycled, 200L)
  // Idempotency: calling summary() twice produces identical output.
  assert_eq(prof.summary(), s)
}

///|
test "FrameProfiler ring wraparound, stage sum default, negative clamping, and reset" {
  let prof = @Fabric.FrameProfiler::new(capacity=4)
  assert_eq(prof.capacity(), 4)

  // Negative values clamp to 0; omitted total_us sums the 5 stages.
  let clamped = @Fabric.FrameSample::new(
    input_us=-50L,
    reconcile_us=100L,
    style_us=200L,
    layout_us=300L,
    commit_us=400L,
    nodes_patched=-3,
    nodes_created=2,
    nodes_recycled=5,
  )
  assert_eq(clamped.input_us, 0L)
  assert_eq(clamped.total_us, 1000L)
  assert_eq(clamped.nodes_patched, 0)
  prof.record_sample(clamped)

  // Record 5 more frames (total 6 -> ring keeps last 4: 4000, 4001, 8000, 8001).
  prof.record(total_us=99999L, layout_skipped=false)
  prof.record(total_us=4000L, layout_skipped=true)
  prof.record(total_us=4001L, layout_skipped=true)
  prof.record(total_us=8000L, layout_skipped=false)
  prof.record(total_us=8001L, layout_skipped=false)

  assert_eq(prof.len(), 4)
  assert_eq(prof.total_frames(), 6L)
  assert_eq(prof.sample_at(0).map(fn(x) { x.total_us }), Some(4000L))
  assert_eq(prof.sample_at(3).map(fn(x) { x.total_us }), Some(8001L))
  assert_eq(prof.latest().map(fn(x) { x.total_us }), Some(8001L))
  assert_eq(prof.sample_at(4), None)

  let sum = prof.summary()
  assert_eq(sum.sample_count, 4)
  assert_eq(sum.total_frames, 6L)
  assert_eq(sum.budget_120hz_rate, 0.25)
  assert_eq(sum.budget_60hz_rate, 0.75)
  assert_eq(sum.layout_skip_rate, 0.5)
  assert_eq(sum.p50_us, 4001L)
  assert_eq(sum.p95_us, 8001L)
  assert_eq(sum.p99_us, 8001L)

  prof.reset()
  assert_eq(prof.len(), 0)
  assert_eq(prof.total_frames(), 0L)
  assert_eq(prof.summary(), @Fabric.FrameProfileSummary::empty())
}
