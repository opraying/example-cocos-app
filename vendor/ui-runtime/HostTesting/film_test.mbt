///|
test "RgbaDiffSummary & count_non_uniform_rgba handle blank, changed, and resized buffers" {
  // 4x2 blank uniform RGBA frame
  let prev = Bytes::makei(4 * 2 * 4, fn(i) {
    match i % 4 {
      0 => b'\x10'
      1 => b'\x20'
      2 => b'\x30'
      _ => b'\xff'
    }
  })
  assert_eq(@HostTesting.count_non_uniform_rgba(prev, 4, 2), 0)

  let same_diff = @HostTesting.diff_rgba_frames(prev, prev, 4, 2)
  assert_eq(same_diff.changed_pixels, 0)
  assert_eq(same_diff.total_pixels, 8)
  assert_eq(same_diff.diff_min_x, -1)
  assert_eq(same_diff.max_channel_delta, 0)

  // Modify pixel (2, 1) and (3, 0)
  let curr = Bytes::makei(4 * 2 * 4, fn(i) {
    let p = i / 4
    let ch = i % 4
    if p == 1 * 4 + 2 && ch == 0 {
      b'\x90'
    } else if p == 3 && ch == 2 {
      b'\x50'
    } else {
      prev[i]
    }
  })
  assert_eq(@HostTesting.count_non_uniform_rgba(curr, 4, 2), 2)
  let diff = @HostTesting.diff_rgba_frames(prev, curr, 4, 2)
  assert_eq(diff.changed_pixels, 2)
  assert_eq(diff.total_pixels, 8)
  assert_eq(diff.changed_pct, 25.0)
  assert_eq(diff.diff_min_x, 2)
  assert_eq(diff.diff_min_y, 0)
  assert_eq(diff.diff_max_x, 3)
  assert_eq(diff.diff_max_y, 1)
  assert_eq(diff.max_channel_delta, 0x90 - 0x10)

  // Resized frame (5x3 vs 4x2) marks pixels outside prev bounds as changed
  let larger = Bytes::makei(5 * 3 * 4, fn(i) {
    match i % 4 {
      0 => b'\x10'
      1 => b'\x20'
      2 => b'\x30'
      _ => b'\xff'
    }
  })
  let rdiff = @HostTesting.diff_rgba_frames_resized(prev, 4, 2, larger, 5, 3)
  assert_eq(rdiff.total_pixels, 15)
  assert_eq(rdiff.changed_pixels, 7)
}

///|
test "FilmRecorder steps UiHostSession, runs craft audit & parity, and emits JSON report" {
  let host = @HostTesting.MockNativeHost::new(
    viewport_w=320.0,
    viewport_h=240.0,
  )
  let sess = @UiHost.UiHostSession::new(host.host_ops())
  sess.begin_batch()
  let root_col = sess.create_node(VStack)
  sess.set_class(root_col, "flex flex-col w-full h-full p-2 gap-2")
  let btn = sess.create_node(Button)
  sess.set_prop(btn, Title("Step"))
  sess.set_prop(btn, TestId("film-btn"))
  sess.insert_before(sess.root_id(), root_col)
  sess.insert_before(root_col, btn)
  sess.end_batch()

  let rec : @HostTesting.FilmRecorder[Int32] = @HostTesting.FilmRecorder::new(
    sess,
  )
  let f0 = rec.capture(
    dt_ms=0.0,
    label="initial",
    measure_relayout=true,
    changed_pixels=0,
    total_pixels=100,
    non_uniform_pixels=80,
  )
  assert_eq(f0.index, 0)
  assert_eq(f0.audit_faults, 0)
  assert_eq(f0.parity_diffs, 0)
  assert_eq(f0.width, 320.0)
  assert_eq(f0.height, 240.0)

  host.set_viewport(400.0, 300.0)
  let f1 = rec.capture(
    dt_ms=16.0,
    label="resized",
    measure_relayout=true,
    changed_pixels=40,
    total_pixels=100,
    non_uniform_pixels=95,
    png_path="/tmp/frame_001.png",
  )
  assert_eq(f1.index, 1)
  assert_eq(f1.time_ms, 16.0)
  assert_eq(f1.width, 400.0)
  assert_eq(f1.height, 300.0)
  assert_eq(f1.parity_diffs, 0)
  assert_eq(f1.changed_pct, 40.0)

  let rep = rec.report()
  assert_eq(rep.total_frames, 2)
  assert_eq(rep.total_duration_ms, 16.0)
  assert_eq(rep.max_audit_faults, 0)
  assert_eq(rep.total_parity_diffs, 0)
  let json_str = rep.to_json().stringify(indent=2)
  assert_true(json_str.contains("\"total_frames\": 2"))
  assert_true(json_str.contains("\"label\": \"resized\""))
  assert_true(json_str.contains("\"png_path\": \"/tmp/frame_001.png\""))
  sess.dispose()
}
