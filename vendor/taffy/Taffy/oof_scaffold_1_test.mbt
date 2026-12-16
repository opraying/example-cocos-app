///|
test "position_is_out_of_flow" {
  assert_eq(@Taffy.Relative.is_out_of_flow(), false)
  assert_eq(@Taffy.Sticky.is_out_of_flow(), false)
  assert_eq(@Taffy.Sticky.is_sticky(), true)
  assert_eq(@Taffy.Absolute.is_out_of_flow(), true)
  assert_eq(@Taffy.Fixed.is_out_of_flow(), true)
}

///|
test "containing_block_claims_absolute_scaffold" {
  let style = @Taffy.LayoutStyle::default()
  let claims = @Taffy.layout_style_containing_block_claims(style, false)
  assert_eq(claims.absolute, true)
  assert_eq(claims.fixed, false)
  assert_eq(
    @Taffy.containing_block_claims_accepts(claims, @Taffy.Absolute),
    true,
  )
  assert_eq(@Taffy.containing_block_claims_accepts(claims, @Taffy.Fixed), false)
}

///|
test "containing_block_claims_fixed_at_root" {
  let style = @Taffy.LayoutStyle::default()
  let claims = @Taffy.layout_style_containing_block_claims(style, true)
  assert_eq(claims.absolute, true)
  assert_eq(claims.fixed, true)
  assert_eq(@Taffy.containing_block_claims_accepts(claims, @Taffy.Fixed), true)
}

///|
test "oof_scaffold_place_pins_length_insets" {
  let area : @Taffy.OofPositioningArea = {
    width: 100.0,
    height: 80.0,
    offset_x: 0.0,
    offset_y: 0.0,
  }
  let cand = @Taffy.OofCandidate::new(
    @Taffy.NodeId::from_index(0),
    @Taffy.Absolute,
    static_x=3.0,
    static_y=4.0,
  )
  let inset : @Taffy.InsetEdges = {
    top: @Taffy.Length(10.0),
    right: @Taffy.Length(5.0),
    bottom: @Taffy.Length(10.0),
    left: @Taffy.Length(15.0),
  }
  let (x, y, w, h) = @Taffy.oof_scaffold_place(
    area,
    cand,
    inset,
    @Taffy.Edges::zero(),
    None,
    None,
  )
  assert_eq(x, 15.0)
  assert_eq(y, 10.0)
  assert_eq(w, 80.0)
  assert_eq(h, 60.0)
}

///|
test "oof_scaffold_place_resolves_percent_insets" {
  let area : @Taffy.OofPositioningArea = {
    width: 200.0,
    height: 100.0,
    offset_x: 0.0,
    offset_y: 0.0,
  }
  let cand = @Taffy.OofCandidate::new(
    @Taffy.NodeId::from_index(0),
    @Taffy.Absolute,
  )
  // left 10%, right 15%, top 20%, bottom 10% → x=20, y=20, w=150, h=70
  let inset : @Taffy.InsetEdges = {
    top: @Taffy.Percent(0.2),
    right: @Taffy.Percent(0.15),
    bottom: @Taffy.Percent(0.1),
    left: @Taffy.Percent(0.1),
  }
  let (x, y, w, h) = @Taffy.oof_scaffold_place(
    area,
    cand,
    inset,
    @Taffy.Edges::zero(),
    None,
    None,
  )
  assert_eq(x, 20.0)
  assert_eq(y, 20.0)
  assert_eq(w, 150.0)
  assert_eq(h, 70.0)
}

///|
test "block_absolute_child_skipped_and_claimed" {
  let tree = @Taffy.LayoutTree::new()
  let abs = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Absolute)
    .with_size(width=20.0, height=30.0)
    .with_inset({
      top: @Taffy.Length(8.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Length(12.0),
    }),
  )
  let body = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=100.0),
    [abs, body],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(body).y, 0.0)
  let lay = tree.unrounded_layout(abs)
  assert_eq(lay.x, 12.0)
  assert_eq(lay.y, 8.0)
  assert_eq(lay.width, 20.0)
  assert_eq(lay.height, 30.0)
  assert_eq(tree.hoisted(root), [abs])
}

///|
test "block_fixed_child_claimed_at_root_with_percent_insets" {
  let tree = @Taffy.LayoutTree::new()
  let fixed = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Fixed)
    .with_size(width=40.0, height=20.0)
    .with_inset({
      top: @Taffy.Percent(0.1),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Percent(0.25),
    }),
  )
  let body = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [fixed, body],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Fixed claimed at root: left 25% of 200 = 50, top 10% of 100 = 10
  let lay = tree.unrounded_layout(fixed)
  assert_eq(lay.x, 50.0)
  assert_eq(lay.y, 10.0)
  assert_eq(lay.width, 40.0)
  assert_eq(lay.height, 20.0)
  assert_eq(tree.hoisted(root), [fixed])
}

///|
test "fixed_bubbles_past_non_root_absolute_cb" {
  let tree = @Taffy.LayoutTree::new()
  let fixed = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Fixed)
    .with_size(width=10.0, height=10.0)
    .with_inset({
      top: @Taffy.Length(1.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Length(2.0),
    }),
  )
  let mid = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=80.0, height=80.0),
    [fixed],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [mid],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // mid must not hoist Fixed; root claims it
  assert_eq(tree.hoisted(mid), [])
  assert_eq(tree.hoisted(root), [fixed])
  let lay = tree.unrounded_layout(fixed)
  assert_eq(lay.x, 2.0)
  assert_eq(lay.y, 1.0)
}

///|
test "oof_sticky_range_vertical_length_inset" {
  let inset : @Taffy.InsetEdges = {
    top: @Taffy.Length(8.0),
    right: @Taffy.Auto,
    bottom: @Taffy.Auto,
    left: @Taffy.Auto,
  }
  // at=20, size=30, bound=100, viewport=100, inset top=8 → start=12, travel=50, end=62
  let r = @Taffy.oof_sticky_range(3, false, 100.0, inset, 20.0, 30.0, 100.0)
  match r {
    None => fail("expected sticky range")
    Some(range) => {
      assert_eq(range.cell, 3)
      assert_eq(range.start, 12.0)
      assert_eq(range.end, 62.0)
      assert_eq(range.offset, None)
    }
  }
}

///|
test "block_sticky_child_stays_in_flow_and_records_range" {
  let tree = @Taffy.LayoutTree::new()
  let sticky = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Sticky)
    .with_size(width=40.0, height=20.0)
    .with_inset({
      top: @Taffy.Length(10.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Auto,
    }),
  )
  let body = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=30.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=200.0),
    [sticky, body],
  )
  // Real scrollport: root is the vertical scroller.
  tree.set_scrollport(root, false)
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=200.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Sticky in flow: first child at y=0, body below at y=20
  assert_eq(tree.unrounded_layout(sticky).y, 0.0)
  assert_eq(tree.unrounded_layout(body).y, 20.0)
  assert_eq(tree.hoisted(root), [])
  match tree.sticky_scroller(sticky) {
    None => fail("expected scroller")
    Some((view, horiz)) => {
      assert_eq(view, root)
      assert_eq(horiz, false)
    }
  }
  match tree.sticky_range(sticky) {
    None => fail("expected sticky range on sticky child")
    Some(range) => {
      // at=0 in scrollport, size=20, parent bound=200, inset=10 → start=-10, end=170
      assert_eq(range.start, -10.0)
      assert_eq(range.end, 170.0)
    }
  }
}

///|
test "sticky_scroller_walk_skips_non_scroll_ancestors" {
  let tree = @Taffy.LayoutTree::new()
  let sticky = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Sticky)
    .with_size(width=10.0, height=10.0)
    .with_inset({
      top: @Taffy.Length(4.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Auto,
    }),
  )
  let mid = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=80.0, height=80.0),
    [sticky],
  )
  let scroller = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=50.0),
    [mid],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=200.0),
    [scroller],
  )
  tree.set_scrollport(scroller, false)
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=200.0),
    ),
    @Taffy.default_leaf_measure,
  )
  match tree.sticky_scroller(sticky) {
    None => fail("expected scroller")
    Some((view, horiz)) => {
      assert_eq(view, scroller)
      assert_eq(horiz, false)
    }
  }
  // offset_in: sticky.y + mid.y relative to scroller
  let at = tree.sticky_offset_in_tree(sticky, scroller, false)
  match at {
    None => fail("expected offset")
    Some(v) =>
      assert_eq(
        v,
        tree.unrounded_layout(sticky).y + tree.unrounded_layout(mid).y,
      )
  }
  match tree.sticky_range(sticky) {
    None => fail("expected range vs scroller viewport height 50")
    Some(range) => {
      // viewport=50 (scroller h), at = mid.y+sticky.y, bound = mid offset + mid.h
      let expected_at = tree.unrounded_layout(mid).y +
        tree.unrounded_layout(sticky).y
      assert_eq(range.start, expected_at - 4.0)
    }
  }
}

///|
test "sticky_without_scrollport_clears_range" {
  let tree = @Taffy.LayoutTree::new()
  let sticky = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Sticky)
    .with_size(width=10.0, height=10.0)
    .with_inset({
      top: @Taffy.Length(2.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Auto,
    }),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=100.0),
    [sticky],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.sticky_scroller(sticky), None)
  assert_eq(tree.sticky_range(sticky), None)
}

///|
test "sticky_scroller_autodetects_viewkind_scroll" {
  let tree = @Taffy.LayoutTree::new()
  let sticky = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Sticky)
    .with_size(width=20.0, height=10.0)
    .with_inset({
      top: @Taffy.Length(5.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Auto,
    }),
  )
  let scroller = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=80.0),
    [sticky],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=200.0),
    [scroller],
  )
  // Auto-detect: kind Scroll only (no set_scrollport).
  tree.set_flags(scroller, @Taffy.NodeFlags::scrollport())
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=200.0),
    ),
    @Taffy.default_leaf_measure,
  )
  match tree.sticky_scroller(sticky) {
    None => fail("expected Kind::Scroll auto-detect")
    Some((view, horiz)) => {
      assert_eq(view, scroller)
      assert_eq(horiz, false)
    }
  }
  match tree.sticky_range(sticky) {
    None => fail("expected range via Scroll kind")
    Some(range) => assert_eq(range.start, tree.unrounded_layout(sticky).y - 5.0)
  }
}

///|
test "oof_float_avoid_x_clears_left_and_right_bands" {
  assert_eq(@Taffy.oof_float_avoid_x(0.0, 20.0, Some(40.0), None), 40.0)
  assert_eq(@Taffy.oof_float_avoid_x(50.0, 20.0, None, Some(60.0)), 40.0)
  assert_eq(@Taffy.oof_float_avoid_x(10.0, 20.0, None, None), 10.0)
}

///|
/// Absolute after a left float: claim place shifts x past the float (float-avoid).
test "absolute_avoids_left_float_on_claim_place" {
  let tree = @Taffy.LayoutTree::new()
  let floater = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=40.0, height=30.0)
    .with_float(@Taffy.FloatLeft),
  )
  let abs = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Absolute)
    .with_size(width=50.0, height=20.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [floater, abs],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let fl = tree.unrounded_layout(floater)
  let al = tree.unrounded_layout(abs)
  // Float occupies [0,40); absolute static would be x=0 — avoid must push ≥ 40.
  assert_true(fl.x + fl.width <= al.x + 0.001)
  assert_eq(al.width, 50.0)
}

///|
test "oof_relative_offset_left_top_length" {
  let inset : @Taffy.InsetEdges = {
    top: @Taffy.Length(4.0),
    right: @Taffy.Auto,
    bottom: @Taffy.Auto,
    left: @Taffy.Length(6.0),
  }
  let (dx, dy) = @Taffy.oof_relative_offset(inset, Some(100.0), Some(100.0))
  assert_eq(dx, 6.0)
  assert_eq(dy, 4.0)
}

///|
test "oof_relative_offset_right_bottom_when_left_top_auto" {
  let inset : @Taffy.InsetEdges = {
    top: @Taffy.Auto,
    right: @Taffy.Length(3.0),
    bottom: @Taffy.Length(5.0),
    left: @Taffy.Auto,
  }
  let (dx, dy) = @Taffy.oof_relative_offset(inset, Some(100.0), Some(100.0))
  assert_eq(dx, -3.0)
  assert_eq(dy, -5.0)
}

///|
test "stack_sort_siblings_by_z_then_tree_order" {
  let a = @Taffy.NodeId::from_index(0)
  let b = @Taffy.NodeId::from_index(1)
  let c = @Taffy.NodeId::from_index(2)
  // tree order a,b,c with z 5,0,9 → paint order b(0), a(5), c(9)
  let sorted = @Taffy.stack_sort_siblings([a, b, c], fn(id) {
    if id == a {
      5
    } else if id == b {
      0
    } else {
      9
    }
  })
  assert_eq(sorted, [b, a, c])
}

///|
test "relative_inset_offsets_used_box_not_flow" {
  let tree = @Taffy.LayoutTree::new()
  let rel = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Relative)
    .with_size(width=40.0, height=20.0)
    .with_inset({
      top: @Taffy.Length(10.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Length(8.0),
    }),
  )
  let below = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=15.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [rel, below],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let rl = tree.unrounded_layout(rel)
  let bl = tree.unrounded_layout(below)
  assert_eq(rl.x, 8.0)
  assert_eq(rl.y, 10.0)
  // sibling still flows from static bottom of rel (y=20), not offset box
  assert_eq(bl.y, 20.0)
  assert_eq(rl.z_index, 0)
}

///|
test "layout_box_records_style_z_index" {
  let tree = @Taffy.LayoutTree::new()
  let hi = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_z_index(7),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=50.0),
    [hi],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(hi).z_index, 7)
}

///|
test "establishes_stacking_context_opacity_transform_z" {
  let base = @Taffy.LayoutStyle::default()
  assert_eq(@Taffy.establishes_stacking_context(base), false)
  assert_eq(@Taffy.establishes_stacking_context(base.with_opacity(0.5)), true)
  assert_eq(
    @Taffy.establishes_stacking_context(base.with_has_transform(true)),
    true,
  )
  assert_eq(@Taffy.establishes_stacking_context(base.with_z_index(1)), true)
  assert_eq(@Taffy.establishes_stacking_context(base.with_z_index(-2)), true)
}

///|
test "stack_paint_order_walk_layers_neg_inflow_oof_pos" {
  let tree = @Taffy.LayoutTree::new()
  let neg = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_z_index(-1),
  )
  let inflow = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0),
  )
  let abs = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Absolute)
    .with_size(width=10.0, height=10.0),
  )
  let pos = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_z_index(3),
  )
  // tree order: pos, abs, inflow, neg — paint should reorder
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [pos, abs, inflow, neg],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let order = tree.paint_order(root)
  assert_eq(order, [neg, inflow, abs, pos])
}

///|
test "stack_paint_order_opacity_sc_before_positive_z" {
  let tree = @Taffy.LayoutTree::new()
  let faded = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_opacity(0.4),
  )
  let hi = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_z_index(2),
  )
  let _root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=50.0),
    [hi, faded],
  )
  let walk = @Taffy.stack_paint_order_walk([hi, faded], fn(id) {
    tree.style(id)
  })
  // faded is layer 3 (opacity SC z0); hi layer 4 → faded then hi
  assert_eq(walk, [faded, hi])
}

///|
test "fixed_claimed_by_transform_ancestor_not_root" {
  let tree = @Taffy.LayoutTree::new()
  let fixed = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_position(@Taffy.Fixed)
    .with_size(width=10.0, height=10.0)
    .with_inset({
      top: @Taffy.Length(3.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Length(4.0),
    }),
  )
  let mid = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=80.0, height=80.0)
    .with_has_transform(true),
    [fixed],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [mid],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.hoisted(mid), [fixed])
  assert_eq(tree.hoisted(root), [])
  let lay = tree.unrounded_layout(fixed)
  assert_eq(lay.x, 4.0)
  assert_eq(lay.y, 3.0)
}
