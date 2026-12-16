///|
test "block_compute_size_short_circuit_both_known" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=80.0, height=40.0),
  )
  let out = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::compute_size(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out, @Taffy.LayoutOutput::new(width=80.0, height=40.0))
}

///|
test "block_empty_perform_layout_uses_style_size" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=60.0, height=30.0),
  )
  let out = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(
    out,
    @Taffy.LayoutOutput::new(width=60.0, height=30.0).with_overflow_rect(
      0.0, 0.0, 0.0, 0.0, 60.0, 30.0,
    ),
  )
  let lay = tree.unrounded_layout(root)
  assert_eq(lay.width, 60.0)
  assert_eq(lay.height, 30.0)
}

///|
/// Slice 2: two in-flow block children stack vertically; stretch width to content.
test "block_inner_stacks_children_vertically" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=20.0),
  )
  // Force Auto width for stretch: clone size height only via with_size then... with_size sets both.
  // Use Length height + Auto width by set_style after.
  tree.set_style(a, {
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.Block),
    height: @Taffy.Length(20.0),
    width: @Taffy.Auto,
  })
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=30.0),
  )
  tree.set_style(b, {
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.Block),
    height: @Taffy.Length(30.0),
    width: @Taffy.Auto,
  })
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=100.0)
    .with_padding(@Taffy.Edges::all(5.0)),
    [a, b],
  )
  // Auto container height: clear height after create
  tree.set_style(root, { ..tree.style(root), height: @Taffy.Auto, })
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout_known(
      @Taffy.SizeSpace::definite(width=100.0, height=200.0),
      Some(100.0),
      None,
    ),
    @Taffy.default_leaf_measure,
  )
  let ra = tree.unrounded_layout(a)
  let rb = tree.unrounded_layout(b)
  assert_eq(ra.y, 5.0)
  assert_eq(rb.y, 5.0 + 20.0)
  // Stretch: content width 100-10=90 (padding 5*2)
  assert_eq(ra.width, 90.0)
  assert_eq(rb.width, 90.0)
  let root_lay = tree.unrounded_layout(root)
  assert_eq(root_lay.height, 5.0 + 20.0 + 30.0 + 5.0)
}

///|
test "block_inner_respects_child_margins" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_margin(@Taffy.Edges::{ top: 4.0, right: 0.0, bottom: 6.0, left: 0.0, }),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=50.0, height=100.0),
    [a, b],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=50.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(a).y, 4.0)
  assert_eq(tree.unrounded_layout(b).y, 4.0 + 10.0 + 6.0)
}

///|
/// Adjacent sibling vertical margins collapse to max (not sum).
test "block_adjacent_vertical_margins_collapse" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_margin(@Taffy.Edges::{ top: 4.0, right: 0.0, bottom: 8.0, left: 0.0, }),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_margin(@Taffy.Edges::{
      top: 12.0,
      right: 0.0,
      bottom: 0.0,
      left: 0.0,
    }),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=50.0, height=100.0),
    [a, b],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=50.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(a).y, 4.0)
  // 8 and 12 collapse → 12, not 20
  assert_eq(tree.unrounded_layout(b).y, 4.0 + 10.0 + 12.0)
}

///|
/// Zero-height in-flow: top+bottom collapse through into next sibling strut.
test "block_zero_height_margins_collapse_through" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=0.0)
    .with_margin(@Taffy.Edges::{ top: 5.0, right: 0.0, bottom: 7.0, left: 0.0, }),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_margin(@Taffy.Edges::{ top: 3.0, right: 0.0, bottom: 0.0, left: 0.0, }),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=50.0, height=100.0),
    [a, b],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=50.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // strut max(5,7,3)=7 before b border box
  assert_eq(tree.unrounded_layout(a).y, 5.0)
  assert_eq(tree.unrounded_layout(b).y, 7.0)
}

///|
/// CSS2 §9.4.1 BFC predicate: plain Block does not establish a new BFC, while
/// FlowRoot / overflow != Visible / float / OOF do.
test "block_establishes_new_bfc_entry_is_root" {
  let plain = @Taffy.LayoutStyle::default().with_display(@Taffy.Block)
  assert_eq(@Taffy.block_establishes_new_bfc(plain), false)
  let flow_root = @Taffy.LayoutStyle::default().with_display(@Taffy.FlowRoot)
  assert_eq(@Taffy.block_establishes_new_bfc(flow_root), true)
  let hidden = { ..plain, overflow_x: @Taffy.Hidden, }
  assert_eq(@Taffy.block_establishes_new_bfc(hidden), true)
}

///|
/// Float left: out of normal flow; next in-flow starts at top (same y band).
test "block_float_left_places_out_of_flow" {
  let tree = @Taffy.LayoutTree::new()
  let fl = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=20.0, height=30.0)
    .with_float(@Taffy.FloatLeft),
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
    [fl, body],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let rfl = tree.unrounded_layout(fl)
  let rb = tree.unrounded_layout(body)
  assert_eq(rfl.x, 0.0)
  assert_eq(rfl.y, 0.0)
  assert_eq(rfl.width, 20.0)
  // In-flow not pushed by float height (lite: overlay / same start).
  assert_eq(rb.y, 0.0)
  // Container still encloses float.
  assert_eq(tree.unrounded_layout(root).height, 100.0)
}

///|
/// Float right packs to the content end.
test "block_float_right_packs_end" {
  let tree = @Taffy.LayoutTree::new()
  let fr = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=25.0, height=10.0)
    .with_float(@Taffy.FloatRight),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=50.0),
    [fr],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(fr).x, 75.0)
  assert_eq(tree.unrounded_layout(fr).y, 0.0)
}

///|
/// clear:left pushes in-flow below prior left float bottom.
test "block_clear_left_below_float" {
  let tree = @Taffy.LayoutTree::new()
  let fl = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=20.0, height=40.0)
    .with_float(@Taffy.FloatLeft),
  )
  let cleared = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=10.0)
    .with_clear(@Taffy.ClearLeft),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=100.0),
    [fl, cleared],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(cleared).y, 40.0)
}

///|
/// Auto-height root grows to enclose a tall float when inflow is shorter.
test "block_auto_height_encloses_float" {
  let tree = @Taffy.LayoutTree::new()
  let fl = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=55.0)
    .with_float(@Taffy.FloatLeft),
  )
  let body = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=10.0, height=5.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=80.0, height=10.0),
    [fl, body],
  )
  tree.set_style(root, { ..tree.style(root), height: @Taffy.Auto, })
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout_known(
      @Taffy.SizeSpace::definite(width=80.0, height=200.0),
      Some(80.0),
      None,
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(root).height, 55.0)
}

///|
test "block_margin_auto_centers_horizontally" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=40.0, height=10.0)
    .with_margin_auto({ left: true, right: true, top: false, bottom: false, }),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=50.0),
    [child],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let lay = tree.unrounded_layout(child)
  assert_eq(lay.width, 40.0)
  assert_eq(lay.x, 30.0)
}

///|
test "block_margin_auto_left_only_pushes_right" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=40.0, height=10.0)
    .with_margin_auto({ left: true, right: false, top: false, bottom: false, }),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=50.0),
    [child],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let lay = tree.unrounded_layout(child)
  assert_eq(lay.x, 60.0)
}

///|
test "block_rtl_flips_inline_start" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=40.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_writing_direction(@Taffy.Rtl)
    .with_size(width=100.0, height=50.0)
    .with_padding({ top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, }),
    [child],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // content_w=100, placed=40 → x = 100-40 = 60
  assert_eq(tree.unrounded_layout(child).x, 60.0)
}

///|
test "inline_start_x_helper_ltr_rtl" {
  assert_eq(@Taffy.inline_start_x(100.0, 0.0, 40.0, 5.0, 7.0, false), 5.0)
  assert_eq(@Taffy.inline_start_x(100.0, 0.0, 40.0, 5.0, 7.0, true), 53.0)
}

///|
/// L12: Percent width against definite CB content box (not treated as Auto stretch).
test "block_child_percent_width_against_content" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Block),
  )
  tree.set_style(child, {
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.Block),
    width: @Taffy.Percent(0.5),
    height: @Taffy.Length(20.0),
  })
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=100.0)
    .with_padding(@Taffy.Edges::all(10.0)),
    [child],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=200.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let lay = tree.unrounded_layout(child)
  // content_w = 100 - 20 = 80 → 50% = 40
  assert_eq(lay.width, 40.0)
  assert_eq(lay.height, 20.0)
}

///|
/// L12: Percent height against definite CB content height.
test "block_child_percent_height_against_content" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Block),
  )
  tree.set_style(child, {
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.Block),
    width: @Taffy.Length(30.0),
    height: @Taffy.Percent(0.25),
  })
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=100.0, height=200.0)
    .with_padding(@Taffy.Edges::all(0.0)),
    [child],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=200.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let lay = tree.unrounded_layout(child)
  assert_eq(lay.width, 30.0)
  assert_eq(lay.height, 50.0)
}

///|
/// L12: Percent width + aspect-ratio fills missing height.
test "block_child_percent_width_aspect_fills_height" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Block),
  )
  tree.set_style(child, {
    ..@Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_aspect_ratio(Some(2.0)),
    width: @Taffy.Percent(0.5),
    height: @Taffy.Auto,
  })
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Block)
    .with_size(width=200.0, height=100.0),
    [child],
  )
  let _ = @Taffy.compute_block_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let lay = tree.unrounded_layout(child)
  // 50% of 200 = 100; aspect 2 → height 50
  assert_eq(lay.width, 100.0)
  assert_eq(lay.height, 50.0)
}
