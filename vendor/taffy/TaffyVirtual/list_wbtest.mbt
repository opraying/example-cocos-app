///|
fn run_update_window(
  l : ListState,
  binds : Array[(UInt32, UInt32)],
) -> ListEdges {
  let res = l.update_window()
  for b in res.binds {
    binds.push(b)
  }
  res.edges
}

///|
fn run_take_paced(
  l : ListState,
  max : Int32,
  binds : Array[(UInt32, UInt32)],
) -> Int32 {
  let got = l.take_paced(max)
  for b in got {
    binds.push(b)
  }
  got.length()
}

///|
/// Unit tests for `Fenwick`, `ListState` windowing, overscan, anchoring, and sticky pins.

///|
fn list_fixture(
  count : UInt32,
  estimated : Double,
  viewport : Double,
) -> ListState {
  let l = ListState::new()
  l.set_estimated(estimated)
  l.set_count(count)
  l.viewport = viewport
  l
}

///|
fn list_bound_indices(l : ListState) -> Array[UInt32] {
  let bound : Array[UInt32] = []
  for s in l.slots {
    match s.index {
      None => ()
      Some(i) => bound.push(i)
    }
  }
  bound.sort()
  bound
}

///|
fn list_has_index(l : ListState, i : UInt32) -> Bool {
  for s in l.slots {
    match s.index {
      Some(j) => if j == i { return true }
      None => ()
    }
  }
  false
}

///|
test "list fenwick prefix find add" {
  let f = Fenwick::from_sizes([50.0, 50.0, 50.0, 50.0])
  assert_eq(f.prefix(0), 0.0)
  assert_eq(f.prefix(2), 100.0)
  assert_eq(f.total(), 200.0)
  assert_eq(f.find(0.0), 0)
  assert_eq(f.find(49.0), 0)
  assert_eq(f.find(50.0), 1)
  assert_eq(f.find(200.0), 4)
  f.add(1, 10.0)
  assert_eq(f.prefix(2), 110.0)
  assert_eq(f.total(), 210.0)
}

///|
test "list window covers viewport plus overscan" {
  let l = list_fixture(1000U, 50.0, 400.0)
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  assert_eq(binds.length(), 17)
  assert_eq(binds[0], (0U, 0U))
  l.offset = 2000.0
  binds.clear()
  ignore(run_update_window(l, binds))
  let indices : Array[UInt32] = []
  for b in binds {
    let (_, i) = b
    indices.push(i)
  }
  assert_eq(indices[0], 32U)
  assert_eq(indices[indices.length() - 1], 56U)
  assert_true(l.slots.length() <= 25 + 17)
}

///|
test "list measurements shift offsets and anchor above viewport" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.offset = 1000.0
  assert_eq(l.measured(0U, 80.0), 30.0)
  assert_eq(l.item_at(1U), 80.0)
  assert_eq(l.blocks().total, 100.0 * 50.0 + 30.0)
  assert_eq(l.measured(30U, 10.0), 0.0)
}

///|
test "list load more fires once per count" {
  let l = list_fixture(10U, 50.0, 400.0)
  let binds : Array[(UInt32, UInt32)] = []
  assert_true(run_update_window(l, binds).end)
  assert_false(run_update_window(l, binds).end)
  l.set_count(20U)
  l.offset = 600.0
  assert_true(run_update_window(l, binds).end)
}

///|
test "list load more at start after scroll" {
  let l = list_fixture(100U, 50.0, 400.0)
  let binds : Array[(UInt32, UInt32)] = []
  assert_false(run_update_window(l, binds).start)
  l.reported(2000.0, 0U)
  assert_false(run_update_window(l, binds).start)
  l.reported(300.0, 0U)
  assert_true(run_update_window(l, binds).start)
  l.reported(100.0, 0U)
  assert_false(run_update_window(l, binds).start)
  l.splice(0U, 0U, 2U)
  assert_eq(l.offset, 200.0)
  assert_true(run_update_window(l, binds).start)
  assert_false(run_update_window(l, binds).start)
  l.reported(1500.0, 0U)
  assert_false(run_update_window(l, binds).start)
  l.reported(0.0, 0U)
  assert_true(run_update_window(l, binds).start)
  let t = list_fixture(100U, 50.0, 400.0)
  t.start_threshold = 0.25
  t.reported(150.0, 0U)
  assert_false(run_update_window(t, binds).start)
  t.reported(100.0, 0U)
  assert_true(run_update_window(t, binds).start)
}

///|
test "list shrinking count unbinds" {
  let l = list_fixture(100U, 50.0, 400.0)
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  l.set_count(3U)
  binds.clear()
  ignore(run_update_window(l, binds))
  let mut n = 0
  for s in l.slots {
    match s.index {
      Some(_) => n = n + 1
      None => ()
    }
  }
  assert_eq(n, 3)
}

///|
test "list columns share rows" {
  let l = list_fixture(10U, 50.0, 1000.0)
  l.set_columns(3U)
  assert_eq(l.blocks().total, 200.0)
  assert_eq(l.item_at(4U), 50.0)
  assert_eq(l.column_of(4U), 1U)
  ignore(l.measured(4U, 80.0))
  assert_eq(l.item_at(6U), 130.0)
  assert_eq(l.column(320.0, 2U), (320.0 * 2.0 / 3.0, 320.0 / 3.0))
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  assert_eq(binds.length(), 10)
}

///|
test "list mirrored horizontal padding" {
  let l = list_fixture(3U, 50.0, 1000.0)
  l.set_horizontal(true)
  l.set_content({
    padding: ListEdgeInsets::px(left=16.0),
    row_gap: 0.0,
    column_gap: 0.0,
  })
  assert_eq(l.blocks().body, 16.0)
  l.set_mirrored(true)
  assert_eq(l.blocks().body, 0.0)
  assert_eq(l.blocks().total, 3.0 * 50.0 + 16.0)
}

///|
test "list padding gaps and extras" {
  let l = list_fixture(3U, 50.0, 1000.0)
  l.set_content({
    padding: ListEdgeInsets::px(top=10.0, right=16.0, bottom=20.0, left=16.0),
    row_gap: 8.0,
    column_gap: 0.0,
  })
  l.add_slot_cell(ListCellSlotHeader, 7U)
  ignore(l.measured_extra(ListExtraKindHeader, 30.0))
  l.add_slot_cell(ListCellSlotFooter, 8U)
  ignore(l.measured_extra(ListExtraKindFooter, 40.0))
  let b = l.blocks()
  assert_eq(b.header, 10.0)
  assert_eq(b.body, 10.0 + 30.0 + 8.0)
  assert_eq(b.footer, b.body + 3.0 * 50.0 + 2.0 * 8.0 + 8.0)
  assert_eq(b.total, b.footer + 40.0 + 20.0)
  assert_eq(l.full_width(400.0), (16.0, 368.0))
  l.set_count(0U)
  l.add_slot_cell(ListCellSlotEmpty, 9U)
  ignore(l.measured_extra(ListExtraKindEmpty, 100.0))
  let b2 = l.blocks()
  assert_eq(b2.footer, b2.body + 100.0 + 8.0)
}

///|
test "list follow end within threshold" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.set_follow_end(Some(10.0))
  assert_eq(l.anchor_end(), 0.0)
  l.offset = 5000.0 - 400.0
  ignore(l.measured(99U, 80.0))
  assert_eq(l.anchor_end(), 30.0)
  assert_eq(l.offset, 5030.0 - 400.0)
  l.offset = 1000.0
  ignore(l.measured(99U, 120.0))
  assert_eq(l.anchor_end(), 0.0)
  assert_eq(l.offset, 1000.0)
  let m = list_fixture(100U, 50.0, 400.0)
  ignore(m.anchor_end())
  m.offset = 5000.0 - 400.0
  ignore(m.measured(99U, 80.0))
  assert_eq(m.anchor_end(), 0.0)
}

///|
test "list inverted starts at end" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.set_inverted(true)
  assert_eq(l.anchor_end(), 5000.0 - 400.0)
  assert_eq(l.to_content(l.item_at(0U), 50.0), 4950.0)
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  assert_eq(binds[0].1, 0U)
  for b in binds {
    assert_true(b.1 <= 16U)
  }
  l.set_count(120U)
  assert_eq(l.anchor_end(), 1000.0)
  assert_eq(l.offset, 5600.0)
  assert_eq(l.to_content(l.item_at(0U), 50.0), 5950.0)
  let s = list_fixture(2U, 50.0, 400.0)
  s.set_inverted(true)
  ignore(s.anchor_end())
  assert_eq(s.offset, 0.0)
  assert_eq(s.to_content(s.item_at(0U), 50.0), 350.0)
}

///|
test "list sticky ranges and active" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.set_sticky([0U, 30U])
  l.set_sticky_offset(20.0)
  assert_eq(l.sticky_range(0U, 1U, 50.0), {
    cell: 1U,
    start: -20.0,
    end: 1430.0,
    offset: None,
  })
  assert_eq(l.sticky_range(30U, 2U, 50.0).start, 1480.0)
  l.offset = 1470.0
  assert_eq(l.active_sticky(), Some(0U))
  l.offset = 1480.0
  assert_eq(l.active_sticky(), Some(30U))
  l.set_sticky_offset(0.0)
  assert_eq(l.sticky_range(0U, 1U, 50.0).start, 0.0)
  assert_eq(l.active_sticky(), Some(0U))
  l.set_sticky_offset(-10.0)
  assert_eq(l.sticky_range(30U, 2U, 50.0).start, 1510.0)
}

///|
test "list viewability thresholds" {
  let l = list_fixture(100U, 100.0, 400.0)
  l.offset = 50.0
  assert_eq(l.viewable_items(), Some((0U, 4U)))
  l.viewability = {
    view_area_coverage_threshold: None,
    item_visible_threshold: Some(0.6),
  }
  assert_eq(l.viewable_items(), Some((1U, 3U)))
  l.viewability = {
    view_area_coverage_threshold: None,
    item_visible_threshold: Some(0.5),
  }
  assert_eq(l.viewable_items(), Some((0U, 4U)))
}

///|
test "list stale offset reports keep pending scrolls" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.offset = 500.0
  l.issue_scroll_by(30.0)
  l.reported(500.0, 0U)
  assert_eq(l.offset, 530.0)
  l.issue_scroll_to(1000.0)
  l.reported(531.0, 1U)
  assert_eq(l.offset, 1000.0)
  l.reported(1002.0, 2U)
  assert_eq(l.offset, 1002.0)
  assert_true(l.pending.is_empty())
}

///|
test "list splices keep visible content" {
  let l = list_fixture(100U, 50.0, 400.0)
  let binds : Array[(UInt32, UInt32)] = []
  l.offset = 1000.0
  ignore(run_update_window(l, binds))
  for b in binds {
    let (slot, index) = b
    l.add_slot_cell(ListCellSlotItem(slot), 100U + slot)
    l.rendered(100U + slot, index)
  }
  binds.clear()
  ignore(l.measured(25U, 80.0))
  let before = l.item_at(20U) - l.offset
  l.splice(0U, 0U, 3U)
  assert_eq(l.count, 103U)
  assert_eq(l.item_at(23U) - l.offset, before)
  assert_eq(l.take_splice_anchor(), 150.0)
  assert_eq(l.row_extent(28U), 80.0)
  ignore(run_update_window(l, binds))
  let mut saw = false
  for b in binds {
    if b.1 == 28U {
      saw = true
    }
  }
  assert_true(saw)
  let mut ready = false
  for s in l.slots {
    match s.ready() {
      Some(28U) => ready = true
      _ => ()
    }
  }
  assert_true(ready)
  let offset = l.offset
  l.splice(90U, 2U, 0U)
  assert_eq(l.offset, offset)
  assert_eq(l.count, 101U)
}

///|
test "list paced binds viewport then overscan ahead" {
  let l = list_fixture(1000U, 50.0, 400.0)
  l.paced = true
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  let now : Array[UInt32] = []
  for b in binds {
    now.push(b.1)
  }
  assert_eq(now, [0U, 1U, 2U, 3U, 4U, 5U, 6U, 7U])
  assert_true(l.has_paced())
  binds.clear()
  assert_eq(run_take_paced(l, 3, binds), 3)
  assert_eq(binds[0].1, 8U)
  assert_eq(binds[1].1, 9U)
  assert_eq(binds[2].1, 10U)
  while run_take_paced(l, 100, binds) > 0 {

  }
  assert_false(l.has_paced())
  // Scroll up then jump (nsh paced_lists_bind_the_viewport_now_and_the_overscan_ahead_first).
  l.reported(2000.0, 0U)
  ignore(run_update_window(l, binds))
  while run_take_paced(l, 100, binds) > 0 {

  }
  l.reported(1900.0, 0U)
  binds.clear()
  ignore(run_update_window(l, binds))
  assert_eq(binds.length(), 0)
  l.reported(5000.0, 0U)
  ignore(run_update_window(l, binds))
  let jump : Array[UInt32] = []
  for b in binds {
    jump.push(b.1)
  }
  assert_eq(jump, [100U, 101U, 102U, 103U, 104U, 105U, 106U, 107U])
  l.reported(4900.0, 0U)
  binds.clear()
  ignore(run_update_window(l, binds))
  let step : Array[UInt32] = []
  for b in binds {
    step.push(b.1)
  }
  assert_eq(step, [94U, 95U, 96U, 97U, 98U, 99U])
  binds.clear()
  assert_eq(run_take_paced(l, 3, binds), 3)
  assert_eq(binds[0].1, 93U)
  assert_eq(binds[1].1, 92U)
  assert_eq(binds[2].1, 91U)
}

///|
test "list pins follow until landed or scrolled away" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.pin(Some(ListPinTargetEnd), 4600.0, true)
  l.issue_scroll_to(4600.0)
  ignore(l.measured(99U, 90.0))
  assert_eq(l.follow_pin(0.0), ListFollowTo(4640.0))
  l.issue_scroll_to(4640.0)
  l.reported(3000.0, 2U)
  assert_true(l.pinned())
  l.reported(4640.0, 2U)
  ignore(l.measured(98U, 60.0))
  assert_eq(l.follow_pin(0.0), ListFollowBy(10.0))
  assert_eq(l.offset, 4650.0)
  assert_true(l.pinned())
  l.reported(4000.0, 2U)
  assert_false(l.pinned())
  l.pin(Some(ListPinTargetEnd), 4650.0, false)
  l.splice(0U, 1U, 0U)
  assert_false(l.pinned())
}

///|
test "list parent page window and clamp" {
  fn in_page(start : Double, offset : Double, max : Double) -> ListState {
    let l = list_fixture(100U, 50.0, 0.0)
    l.set_parent(true)
    ignore(l.set_outer(start, offset, 400.0, max, true))
    l
  }
  let l = in_page(100.0, 0.0, 4700.0)
  assert_eq(l.offset, -100.0)
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  assert_eq(list_bound_indices(l), [
    0U, 1U, 2U, 3U, 4U, 5U, 6U, 7U, 8U, 9U, 10U, 11U, 12U, 13U, 14U,
  ])
  let below = in_page(1000.0, 0.0, 4700.0)
  binds.clear()
  ignore(run_update_window(below, binds))
  assert_true(list_bound_indices(below).is_empty())
  assert_eq(l.offset_for_index(10U, 0.0, 0.0), 500.0)
  assert_eq(l.offset_for_index(99U, 0.0, 0.0), 4600.0)
  assert_eq(l.offset_for_index(0U, 1.0, 0.0), -100.0)
  assert_eq(l.end_offset(), 4600.0)
  assert_eq(l.clamped(-500.0), -100.0)
}

///|
test "list parent sets aside inverted and restores" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.set_inverted(true)
  l.set_sticky([0U])
  l.set_parent(true)
  assert_false(l.inverted)
  assert_true(l.sticky_enabled())
  assert_eq(l.ignored, LIST_IGNORED_INVERTED)
  l.set_follow_end(Some(10.0))
  assert_eq(l.follow_end, None)
  assert_true((l.ignored & LIST_IGNORED_FOLLOW_END) != 0U)
  let r = list_fixture(100U, 50.0, 400.0)
  r.set_inverted(true)
  r.set_follow_end(Some(10.0))
  r.set_parent(true)
  r.set_parent(false)
  assert_true(r.inverted)
  assert_eq(r.follow_end, Some(10.0))
}

///|
test "list scroll to index" {
  let l = list_fixture(100U, 50.0, 400.0)
  assert_eq(l.offset_for_index(10U, 0.0, 0.0), 500.0)
  assert_eq(l.offset_for_index(10U, 0.5, 0.0), 500.0 - 175.0)
  assert_eq(l.offset_for_index(99U, 0.0, 0.0), 5000.0 - 400.0)
  l.set_inverted(true)
  assert_eq(l.offset_for_index(0U, 0.0, 0.0), 4600.0)
}

///|
test "list kept items stay rendered" {
  let l = list_fixture(100U, 50.0, 400.0)
  l.set_kept([2U])
  l.offset = 3000.0
  let binds : Array[(UInt32, UInt32)] = []
  ignore(run_update_window(l, binds))
  assert_true(list_has_index(l, 2U))
  assert_false(list_has_index(l, 3U))
  l.splice(0U, 0U, 1U)
  binds.clear()
  ignore(run_update_window(l, binds))
  assert_true(list_has_index(l, 3U))
  assert_false(list_has_index(l, 2U))
  l.set_kept([])
  binds.clear()
  ignore(run_update_window(l, binds))
  assert_false(list_has_index(l, 3U))
}

///|
test "B-P0-02: load_more_at resets when !near_end and requires last item reached" {
  let st = list_fixture(100U, 50.0, 500.0)
  st.end_threshold = 0.5
  st.start_threshold = 0.5
  st.moved_by_scroll = true

  // 1. Scroll to bottom (total=5000, viewport=500, threshold=250 -> near_end at 4500, last=99).
  st.offset = 4500.0
  let u1 = st.update_window()
  assert_true(u1.edges.end)
  assert_eq(st.load_more_at, Some(100U))

  // Staying near end with unchanged count does not re-fire.
  let u1_dup = st.update_window()
  assert_false(u1_dup.edges.end)

  // 2. Scroll away (!near_end) -> load_more_at must reset to None so retry works after failed fetch.
  st.offset = 0.0
  let u2 = st.update_window()
  assert_false(u2.edges.end)
  assert_eq(st.load_more_at, None)

  // 3. Scroll back to bottom with same count -> must fire edges.end again!
  st.offset = 4500.0
  let u3 = st.update_window()
  assert_true(u3.edges.end)
  assert_eq(st.load_more_at, Some(100U))

  // 4. Last-item guard: large end_threshold where near_end is true before last item enters window.
  let st2 = list_fixture(100U, 50.0, 500.0)
  st2.end_threshold = 3.0 // 1500px before end -> near_end at offset >= 3000
  // At offset=3100: viewport+overscan ends at 4100 -> last item in window is 82 < 99.
  st2.offset = 3100.0
  let u_early = st2.update_window()
  assert_false(u_early.edges.end)
  assert_eq(st2.load_more_at, None)
  // Once scrolled far enough for last item (99) to enter render window -> fires edges.end.
  st2.offset = 4200.0
  let u_reached = st2.update_window()
  assert_true(u_reached.edges.end)
  assert_eq(st2.load_more_at, Some(100U))
}
