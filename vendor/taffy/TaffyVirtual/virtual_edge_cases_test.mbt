///|
test "Fenwick 10k variable-height prefix, find, and point updates" {
  let n = 10000
  let sizes : Array[Double] = Array::make(n, 0.0)
  let mut expected_total = 0.0
  for i in 0..<n {
    let h = 24.0 + (i % 7).to_double() * 8.0
    sizes[i] = h
    expected_total = expected_total + h
  }
  let fw = @TaffyVirtual.Fenwick::from_sizes(sizes)
  assert_eq(fw.length(), n)
  assert_true((fw.total() - expected_total).abs() < 1.0e-6)
  // Spot-check prefix & find roundtrip across the range
  for idx in [0, 1, 17, 511, 512, 4095, 9999] {
    let off = fw.prefix(idx)
    assert_eq(fw.find(off), idx)
    assert_eq(fw.find(off + sizes[idx] * 0.5), idx)
  }
  // Point update propagates in O(log N)
  fw.add(500, 100.0)
  assert_true((fw.total() - (expected_total + 100.0)).abs() < 1.0e-6)
  assert_true(
    (fw.prefix(501) - fw.prefix(500) - (sizes[500] + 100.0)).abs() < 1.0e-6,
  )
}

///|
test "ListState windowing, overscan, anchor preservation, and overlay flip/shift" {
  let st = @TaffyVirtual.ListState::new()
  st.set_count(500U)
  st.set_estimated(40.0)
  st.viewport = 200.0
  st.offset = 400.0
  let u1 = st.update_window()
  assert_true(u1.binds.length() > 0)
  assert_false(u1.edges.end)
  // Measuring an item above the viewport preserves visual anchor via delta
  let before_at = st.item_at(10U)
  let delta = st.measured(5U, 80.0)
  assert_eq(delta, 40.0)
  assert_eq(st.item_at(10U), before_at + 40.0)

  // Overlay placement flips from Bottom to Top when anchor is near viewport bottom
  let vp = @Taffy.Rect::new(x=0.0, y=0.0, w=400.0, h=300.0)
  let anchor = @Taffy.Rect::new(x=350.0, y=260.0, w=40.0, h=30.0)
  let cfg : @TaffyVirtual.OverlayConfig = {
    ..@TaffyVirtual.OverlayConfig::default(),
    placement: @TaffyVirtual.OverlayBottom,
    offset: 8.0,
  }
  let placed = @TaffyVirtual.overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    vp,
    cfg,
    rtl=false,
  )
  assert_eq(placed.placement, @TaffyVirtual.OverlayTop)
  // Clamped horizontally into [0, 400 - 120] = [0, 280]
  assert_eq(placed.origin_x, 280.0)
  // Placed above anchor: 260 - 8 - 60 = 192
  assert_eq(placed.origin_y, 192.0)
}

///|
test "ListState::set_count(0) -> update_window -> set_count(N) re-binds without suppression" {
  let st = @TaffyVirtual.ListState::new()
  st.set_estimated(50.0)
  st.viewport = 200.0
  st.set_count(10U)
  st.set_kept([0U, 8U])
  let u1 = st.update_window()
  assert_true(u1.binds.length() >= 4)
  for b in u1.binds {
    let (slot, idx) = b
    st.add_slot_cell(@TaffyVirtual.ListCellSlotItem(slot), slot + 100U)
    st.rendered(slot + 100U, idx)
  }
  // Shrink to 0: must unbind all slots, clear requested/rendered, and clear kept.
  st.set_count(0U)
  assert_eq(st.kept.length(), 0)
  for s in st.slots {
    assert_eq(s.index, None)
    assert_eq(s.requested, None)
    assert_eq(s.rendered, None)
  }
  let u_empty = st.update_window()
  assert_eq(u_empty.binds.length(), 0)
  // Repopulate to N: visible slots must re-emit binds instead of suppressing them.
  st.set_count(10U)
  let u2 = st.update_window()
  assert_eq(u2.binds.length(), u1.binds.length())
  assert_eq(u2.binds[0].1, 0U)
  // Partial shrink unbinds out-of-range slots, prunes kept, and clears >= count requested/rendered.
  st.set_kept([1U, 7U])
  st.set_count(3U)
  assert_eq(st.kept, [1U])
  for s in st.slots {
    match s.index {
      Some(i) => assert_true(i < 3U)
      None => ()
    }
    match s.requested {
      Some(r) => assert_true(r < 3U)
      None => ()
    }
    match s.rendered {
      Some(r) => assert_true(r < 3U)
      None => ()
    }
  }
  st.set_count(6U)
  let u3 = st.update_window()
  let mut saw_3 = false
  for b in u3.binds {
    if b.1 == 3U {
      saw_3 = true
    }
  }
  assert_true(saw_3)
}

///|
test "TaffyVirtual strictly distinguishes measured 0.0 height from unmeasured" {
  let st = @TaffyVirtual.ListState::new()
  st.set_count(5U)
  st.set_estimated(50.0)

  // Unmeasured items report is_measured=false, measured_size=None, effective_size=estimated
  for i in 0U..<5U {
    assert_false(st.is_measured(i))
    assert_eq(st.measured_size(i), None)
    assert_eq(st.effective_size(i), 50.0)
  }
  assert_eq(st.content_len(), 250.0)

  // Explicitly measure item 1 as 0.0 height (e.g. collapsed / hidden row)
  ignore(st.measured(1U, 0.0))
  assert_true(st.is_measured(1U))
  assert_eq(st.measured_size(1U), Some(0.0))
  assert_eq(st.effective_size(1U), 0.0)
  assert_eq(st.content_len(), 200.0)
  assert_eq(st.item_at(1U), 50.0)
  assert_eq(st.item_at(2U), 50.0)

  // Changing estimated height must NEVER overwrite measured 0.0 height
  st.set_estimated(80.0)
  assert_true(st.is_measured(1U))
  assert_eq(st.measured_size(1U), Some(0.0))
  assert_eq(st.effective_size(1U), 0.0)
  assert_eq(st.effective_size(0U), 80.0)
  assert_eq(st.content_len(), 320.0)
  assert_eq(st.item_at(1U), 80.0)
  assert_eq(st.item_at(2U), 80.0)

  // Non-finite inputs (NaN / Inf) are ignored and do not un-measure item 1
  ignore(st.measured(1U, @double.not_a_number))
  ignore(st.measured(1U, @double.infinity))
  assert_true(st.is_measured(1U))
  assert_eq(st.measured_size(1U), Some(0.0))

  // Negative measurement clamps to 0.0 and still counts as measured
  ignore(st.measured(3U, -12.0))
  assert_true(st.is_measured(3U))
  assert_eq(st.measured_size(3U), Some(0.0))
  assert_eq(st.effective_size(3U), 0.0)
  assert_eq(st.content_len(), 240.0)
}
