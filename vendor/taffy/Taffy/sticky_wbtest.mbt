///|
test "sticky_compute_range length inset" {
  let r = sticky_compute_range({
    cell: 7,
    horizontal: false,
    viewport_main: 100.0,
    lead: StickyLength(8.0),
    trail: StickyAuto,
    at: 40.0,
    size_main: 20.0,
    bound: 200.0,
    anim_offset: None,
  })
  match r {
    None => fail("expected range")
    Some(r) => {
      assert_eq(r.cell, 7)
      assert_eq(r.start, 32.0)
      // travel = max(200-40-20,0)=140 → end=32+140=172
      assert_eq(r.end, 172.0)
    }
  }
}

///|
test "sticky_compute_range auto without anim is None" {
  let r = sticky_compute_range({
    cell: 1,
    horizontal: false,
    viewport_main: 100.0,
    lead: StickyAuto,
    trail: StickyLength(4.0),
    at: 10.0,
    size_main: 10.0,
    bound: 50.0,
    anim_offset: None,
  })
  assert_eq(r, None)
}

///|
test "sticky_offset_in sums origins" {
  assert_eq(sticky_offset_in([10.0, 5.0, 2.0]), Some(17.0))
  assert_eq(sticky_offset_in([1.0, @double.not_a_number]), None)
}

///|
test "StickyBook set and take_changed" {
  let b = StickyBook::new()
  assert_eq(b.take_changed(false), false)
  b.set_sticky(3, true)
  assert_eq(b.nodes.contains(3), true)
  assert_eq(b.take_changed(false), true)
  assert_eq(b.take_changed(false), false)
  b.set_sticky(3, false)
  assert_eq(b.nodes.contains(3), false)
}

///|
test "sticky_apply_scroll_pad insets viewport and at" {
  let (vp, at, bound) = sticky_apply_scroll_pad(
    100.0, 40.0, 200.0, 10.0, 5.0, 2.0, 3.0,
  )
  assert_eq(vp, 85.0)
  assert_eq(at, 32.0) // 40 - 10 + 2
  assert_eq(bound, 187.0) // 200 - 10 - 3
}

///|
test "sticky_compute_range with scroll-pad adjusted inputs" {
  let (vp, at, bound) = sticky_apply_scroll_pad(
    100.0, 50.0, 180.0, 20.0, 0.0, 0.0, 0.0,
  )
  let r = sticky_compute_range({
    cell: 1,
    horizontal: false,
    viewport_main: vp,
    lead: StickyLength(0.0),
    trail: StickyAuto,
    at,
    size_main: 10.0,
    bound,
    anim_offset: None,
  })
  match r {
    None => fail("expected range")
    Some(rr) => {
      // start = at - inset = 30 - 0
      assert_eq(rr.start, 30.0)
      // travel = bound - at - size = 160 - 30 - 10 = 120
      assert_eq(rr.end, 150.0)
    }
  }
}

///|
test "sticky_groups emits grouped sticky ranges from layout tree" {
  let tree = LayoutTree::new()
  let sticky = tree.new_leaf(
    LayoutStyle::default()
    .with_display(Block)
    .with_position(Sticky)
    .with_size(width=40.0, height=20.0)
    .with_inset({ top: Length(10.0), right: Auto, bottom: Auto, left: Auto, }),
  )
  let body = tree.new_leaf(
    LayoutStyle::default()
    .with_display(Block)
    .with_size(width=10.0, height=30.0),
  )
  let root = tree.new_with_children(
    LayoutStyle::default()
    .with_display(Block)
    .with_size(width=100.0, height=200.0),
    [sticky, body],
  )
  tree.set_scrollport(root, false)
  // Host ids (smoke-style tags).
  tree.set_tag(root, 70U)
  tree.set_tag(sticky, 72U)
  let _ = tree.compute_child_layout(
    root,
    LayoutInput::perform_layout(SizeSpace::definite(width=100.0, height=200.0)),
    default_leaf_measure,
  )
  let groups = tree.sticky_groups()
  assert_eq(groups.length(), 1)
  assert_eq(groups[0].scroller, 70)
  assert_eq(groups[0].cells.length(), 1)
  assert_eq(groups[0].cells[0].cell, 72)
  match tree.sticky_range(sticky) {
    None => fail("expected sticky_range")
    Some(range) => {
      assert_eq(groups[0].cells[0].start, range.start)
      assert_eq(groups[0].cells[0].end, range.end)
      assert_eq(groups[0].cells[0].offset, None)
    }
  }
}
