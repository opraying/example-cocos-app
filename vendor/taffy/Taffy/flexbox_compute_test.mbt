///|
test "flex_resolve_normal_alignment" {
  assert_eq(@Taffy.flex_resolve_normal_alignment(@Taffy.Normal), @Taffy.Stretch)
  assert_eq(@Taffy.flex_resolve_normal_alignment(@Taffy.Center), @Taffy.Center)
}

///|
test "flex_sum_axis_gaps" {
  assert_eq(@Taffy.flex_sum_axis_gaps(8.0, 0), 0.0)
  assert_eq(@Taffy.flex_sum_axis_gaps(8.0, 1), 0.0)
  assert_eq(@Taffy.flex_sum_axis_gaps(8.0, 3), 16.0)
}

///|
test "flex_resolve_dimension percent" {
  assert_eq(
    @Taffy.flex_resolve_dimension(@Taffy.Dimension::length(10.0), None),
    Some(10.0),
  )
  assert_eq(
    @Taffy.flex_resolve_dimension(@Taffy.Dimension::percent(0.5), Some(200.0)),
    Some(100.0),
  )
  assert_eq(
    @Taffy.flex_resolve_dimension(@Taffy.Dimension::auto(), Some(100.0)),
    None,
  )
}

///|
test "compute_flexbox empty with definite style" {
  let tree = @Taffy.LayoutTree::new()
  let style = @Taffy.LayoutStyle::default().with_size(width=120.0, height=40.0)
  let root = tree.new_leaf(style)
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(
    out,
    @Taffy.LayoutOutput::new(width=120.0, height=40.0).with_overflow_rect(
      0.0, 0.0, 0.0, 0.0, 120.0, 40.0,
    ),
  )
}

///|
test "compute_flexbox ComputeSize short-circuit" {
  let tree = @Taffy.LayoutTree::new()
  let style = @Taffy.LayoutStyle::default().with_size(width=50.0, height=25.0)
  let root = tree.new_leaf(style)
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::compute_size(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out, @Taffy.LayoutOutput::new(width=50.0, height=25.0))
}

///|
test "compute_flexbox non-empty sizes from children" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=60.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Row),
    [a, b],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 10.0)
}

///|
test "flex_determine_available_space subtracts inset" {
  let space = @Taffy.flex_determine_available_space(
    Some(100.0),
    None,
    @Taffy.SizeSpace::definite(width=200.0, height=50.0),
    10.0,
    4.0,
  )
  assert_eq(space.width, @Taffy.Definite(90.0))
  assert_eq(space.height, @Taffy.Definite(46.0))
}

///|
test "flex_collect_lines wraps on definite main" {
  let items : Array[@Taffy.FlexItem] = []
  let orders : Array[UInt32] = [0U, 1U, 2U]
  for i = 0; i < 3; i = i + 1 {
    let it = @Taffy.FlexItem::new(@Taffy.NodeId::from_index(i), order=orders[i])
    it.hypothetical_outer_main = 40.0
    it.target_main = 40.0
    items.push(it)
  }
  let lines = @Taffy.flex_collect_lines(
    items,
    true,
    true,
    @Taffy.Definite(90.0),
    0.0,
  )
  assert_eq(lines.length(), 2)
  assert_eq(lines[0].count, 2)
  assert_eq(lines[1].count, 1)
}

///|
test "flex_resolve_flexible_lengths grows" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let root_style = @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=100.0, height=10.0)
  let root = tree.new_with_children(root_style, [a, b])
  let constants = @Taffy.flex_algo_constants(
    root_style,
    Some(100.0),
    Some(10.0),
  )
  let items = @Taffy.flex_generate_anonymous_items(tree, root, constants)
  @Taffy.flex_apply_base_sizes(
    tree,
    items,
    constants,
    @Taffy.SizeSpace::definite(width=100.0, height=10.0),
    @Taffy.default_leaf_measure,
  )
  items[0].flex_grow = 1.0
  items[1].flex_grow = 1.0
  let lines = @Taffy.flex_collect_lines(
    items,
    false,
    true,
    @Taffy.Definite(100.0),
    0.0,
  )
  @Taffy.flex_resolve_flexible_lengths(items, lines[0], Some(100.0), 0.0)
  assert_eq(items[0].target_main, 50.0)
  assert_eq(items[1].target_main, 50.0)
}

///|
test "compute_flexbox grows children to fill" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=20.0, height=10.0)
    .with_grow(1.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=20.0, height=10.0)
    .with_grow(1.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=100.0, height=10.0),
    [a, b],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=10.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 10.0)
}

///|
test "flex_algo_constants reads wrap" {
  let style = @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_wrap(@Taffy.Wrap)
    .with_size(width=100.0, height=40.0)
  let c = @Taffy.flex_algo_constants(style, Some(100.0), Some(40.0))
  assert_eq(c.is_wrap, true)
  let nowrap = @Taffy.LayoutStyle::default().with_wrap(@Taffy.NoWrap)
  let c2 = @Taffy.flex_algo_constants(nowrap, Some(100.0), Some(40.0))
  assert_eq(c2.is_wrap, false)
}

///|
test "content measure drives flex base" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="abcd"),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Row),
    [leaf],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 32.0)
  assert_eq(out.height, 16.0)
}

///|
test "cross stretch fills line height" {
  let tree = @Taffy.LayoutTree::new()
  let tall = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=50.0),
  )
  let stretchy = tree.new_leaf(@Taffy.LayoutStyle::default())
  tree.set_style(stretchy, {
    ..@Taffy.LayoutStyle::default(),
    width: @Taffy.Length(40.0),
    height: @Taffy.Auto,
  })
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_align_items(@Taffy.Stretch)
    .with_size(width=80.0, height=50.0),
    [tall, stretchy],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 50.0)
  let laid = tree.unrounded_layout(stretchy)
  assert_eq(laid.height, 50.0)
}

///|
/// Two wrap lines + AlignContent::SpaceBetween → second line pushed to bottom.
test "align_content_space_between_two_lines" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_wrap(@Taffy.Wrap)
    .with_align_content(@Taffy.AlignContent::SpaceBetween)
    .with_size(width=80.0, height=40.0),
    [a, b, c],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 40.0)
  // 2 lines × 10; free=20 → SpaceBetween puts line1 at y=30
  let la = tree.unrounded_layout(a)
  let lc = tree.unrounded_layout(c)
  assert_eq(la.y, 0.0)
  assert_eq(lc.y, 30.0)
}

///|
/// AlignContent::Center centers the packed lines in free cross space.
test "align_content_center_two_lines" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_wrap(@Taffy.Wrap)
    .with_align_content(@Taffy.AlignContent::Center)
    .with_size(width=80.0, height=40.0),
    [a, b, c],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 40.0)
  // free=20 → first offset 10; line1 at 20
  let la = tree.unrounded_layout(a)
  let lc = tree.unrounded_layout(c)
  assert_eq(la.y, 10.0)
  assert_eq(lc.y, 20.0)
}

///|
/// Nested flex under PerformLayout: outer places inner with known size so
/// grandchildren get final unrounded boxes (taffy calculate_flex_item).
test "nested_flex_perform_layout_places_grandchildren" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=10.0),
  )
  let inner = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Column)
    .with_size(width=40.0, height=40.0),
    [a, b],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=80.0, height=40.0),
    [inner],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 40.0)
  let li = tree.unrounded_layout(inner)
  assert_eq(li.x, 0.0)
  assert_eq(li.y, 0.0)
  assert_eq(li.width, 40.0)
  assert_eq(li.height, 40.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  assert_eq(la.y, 0.0)
  assert_eq(lb.y, 10.0)
  assert_eq(la.height, 10.0)
  assert_eq(lb.height, 10.0)
}

///|
test "flex_main_margin_auto_centers_row_item" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Flex)
    .with_size(width=20.0, height=10.0)
    .with_margin_auto({ left: true, right: true, top: false, bottom: false, }),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Flex)
    .with_flex_direction(@Taffy.Row)
    .with_size(width=100.0, height=20.0),
    [child],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=20.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let lay = tree.unrounded_layout(child)
  assert_eq(lay.width, 20.0)
  assert_eq(lay.x, 40.0)
}

///|
test "flex_row_rtl_mirrors_main_axis" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=30.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_writing_direction(@Taffy.Rtl)
    .with_size(width=100.0, height=20.0),
    [a, b],
  )
  let _ = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=20.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // LTR would place a@0 b@20; RTL mirrors → a at 80, b at 50
  assert_eq(tree.unrounded_layout(a).x, 80.0)
  assert_eq(tree.unrounded_layout(b).x, 50.0)
}

///|
test "flex_scroll_column_does_not_crush_children" {
  let tree = @Taffy.LayoutTree::new()
  let children : Array[@Taffy.NodeId] = []
  for _ in 0..<20 {
    children.push(
      tree.new_leaf({
        ..@Taffy.LayoutStyle::default().with_size(width=300.0, height=60.0),
        flex_shrink: 1.0,
      }),
    )
  }
  let root_style = {
    ..@Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Column)
    .with_size(width=300.0, height=200.0),
    overflow_x: @Taffy.LayoutOverflow::Hidden,
    overflow_y: @Taffy.LayoutOverflow::Scroll,
  }
  let root = tree.new_with_children(root_style, children)
  let out = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=300.0, height=200.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 300.0)
  assert_eq(out.height, 200.0)
  let mut max_bottom = 0.0
  for i in 0..<children.length() {
    let lay = tree.unrounded_layout(children[i])
    assert_eq(lay.height, 60.0)
    assert_eq(lay.y, i.to_double() * 60.0)
    let bottom = lay.y + lay.height
    if bottom > max_bottom {
      max_bottom = bottom
    }
  }
  assert_eq(max_bottom, 1200.0)
}

///|
test "flex_row_gap_vs_column_gap_independent" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=45.0, height=15.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=45.0, height=15.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=45.0, height=15.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_wrap(@Taffy.Wrap)
    .with_align_content(@Taffy.AlignContent::FlexStart)
    .with_column_gap(10.0)
    .with_row_gap(20.0)
    .with_size(width=100.0, height=100.0),
    [a, b, c],
  )
  ignore(
    tree.compute_child_layout(
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=100.0, height=100.0),
      ),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_eq(tree.unrounded_layout(a).x, 0.0)
  assert_eq(tree.unrounded_layout(b).x, 55.0)
  assert_eq(tree.unrounded_layout(c).x, 0.0)
  assert_eq(tree.unrounded_layout(c).y, 35.0)

  // Column wrap swaps axes: row_gap=20 on main (Y), column_gap=10 on cross (X)
  let tree2 = @Taffy.LayoutTree::new()
  let d = tree2.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=15.0, height=45.0),
  )
  let e = tree2.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=15.0, height=45.0),
  )
  let f = tree2.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=15.0, height=45.0),
  )
  let col_root = tree2.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Column)
    .with_wrap(@Taffy.Wrap)
    .with_align_content(@Taffy.AlignContent::FlexStart)
    .with_column_gap(10.0)
    .with_row_gap(20.0)
    .with_size(width=100.0, height=110.0),
    [d, e, f],
  )
  ignore(
    tree2.compute_child_layout(
      col_root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=100.0, height=110.0),
      ),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_eq(tree2.unrounded_layout(d).y, 0.0)
  assert_eq(tree2.unrounded_layout(e).y, 65.0)
  assert_eq(tree2.unrounded_layout(f).x, 25.0)
  assert_eq(tree2.unrounded_layout(f).y, 0.0)
}

///|
test "flex_baseline_alignment_uses_first_baseline" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=30.0),
    @Taffy.LeafContext::new(text="a"),
  )
  let b = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=30.0),
    @Taffy.LeafContext::new(text="b"),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_flex_direction(@Taffy.Row)
      .with_align_items(@Taffy.Baseline),
      width: @Taffy.Dimension::length(200.0),
    },
    [a, b],
  )
  let measure = fn(
    _inp : @Taffy.LayoutInput,
    _nid : @Taffy.NodeId,
    ctx : @Taffy.LeafContext?,
    _st : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    match ctx {
      Some(c) if c.text == "a" =>
        @Taffy.LayoutOutput::with_baseline(width=40.0, height=30.0, Some(10.0))
      _ =>
        @Taffy.LayoutOutput::with_baseline(width=40.0, height=30.0, Some(24.0))
    }
  }
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    ),
    measure,
  )
  assert_eq(tree.unrounded_layout(b).y, 0.0)
  assert_eq(tree.unrounded_layout(a).y, 14.0)
  assert_eq(out.height, 44.0)
}

///|
test "flex_scroll_intrinsic_contribution_clamped_by_flex_basis" {
  let tree = @Taffy.LayoutTree::new()
  let wide = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=300.0, height=20.0),
  )
  let scroller = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_flex_direction(@Taffy.Row)
      .with_margin({ top: 0.0, right: 5.0, bottom: 0.0, left: 5.0, }),
      flex_basis: @Taffy.Length(60.0),
      overflow_x: @Taffy.LayoutOverflow::Scroll,
    },
    [wide],
  )
  let outer = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Row),
    [scroller],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    outer,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
    @Taffy.default_leaf_measure,
  )
  // Scroll item contributes flex_basis (60) + margins (10) = 70, NOT child 300!
  assert_eq(out.width, 70.0)
}

///|
test "flex_clip_overflow_does_not_enable_scrollport" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Row),
      overflow_x: @Taffy.LayoutOverflow::Clip,
    },
    @Taffy.LeafContext::new(text="hello"),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=10.0, height=40.0),
    [leaf],
  )
  ignore(
    @Taffy.compute_flexbox_layout(
      tree,
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=10.0, height=40.0),
      ),
      @Taffy.default_leaf_measure,
    ),
  )
  // Clip preserves min-content floor (default_leaf_measure gives 40px for 5 chars)
  assert_eq(tree.unrounded_layout(leaf).width, 40.0)
}

///|
test "flex_wrap_ignores_ieee754_ulp_loss_across_padding_roundtrip" {
  let tree = @Taffy.LayoutTree::new()
  // 57.2 + 8 + 88.4 + 8 + 88.4 == 250.00000000000003; (250.00000000000003 + 32) - 32 == 250.0
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=57.2, height=23.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=88.4, height=23.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=88.4, height=23.0),
  )
  let wrap_row = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_wrap(@Taffy.Wrap)
    .with_column_gap(8.0)
    .with_row_gap(8.0),
    [a, b, c],
  )
  let card = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Column),
      padding: @Taffy.Edges::all(16.0),
      align_items: @Taffy.AlignItems::Start,
    },
    [wrap_row],
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Column),
      align_items: @Taffy.AlignItems::Start,
      width: @Taffy.Dimension::Length(448.0),
      height: @Taffy.Dimension::Length(400.0),
    },
    [card],
  )
  ignore(
    tree.compute_child_layout(
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=448.0, height=400.0),
      ),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_eq(tree.unrounded_layout(c).y, 0.0)
  assert_eq(tree.unrounded_layout(wrap_row).height, 23.0)
}

///|
test "B-P1-01a: single baseline-aligned row child exports true first_baseline" {
  let tree = @Taffy.LayoutTree::new()
  let leaf_a = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default(),
      width: @Taffy.Length(60.0),
      height: @Taffy.Length(30.0),
      align_self: Some(@Taffy.AlignItems::Baseline),
    },
    @Taffy.LeafContext::new(text="base-a"),
  )
  let row_a = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(50.0),
    },
    [leaf_a],
  )
  let leaf_b = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default(),
      width: @Taffy.Length(60.0),
      height: @Taffy.Length(30.0),
      margin: { top: 12.0, right: 0.0, bottom: 0.0, left: 0.0, },
      align_self: Some(@Taffy.AlignItems::Baseline),
    },
    @Taffy.LeafContext::new(text="base-b"),
  )
  let row_b = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(50.0),
    },
    [leaf_b],
  )
  let measure = fn(
    _input : @Taffy.LayoutInput,
    _node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    @Taffy.LayoutOutput::with_baseline(width=60.0, height=30.0, Some(24.0))
  }
  let vp = @Taffy.SizeSpace::definite(width=200.0, height=50.0)
  let out_a = tree.compute_layout_with_measure(row_a, vp, measure)
  let out_b = tree.compute_layout_with_measure(row_b, vp, measure)
  assert_eq(out_a.first_baseline, Some(24.0))
  assert_eq(out_b.first_baseline, Some(36.0))
  assert_eq(tree.unrounded_layout(leaf_b).y, 12.0)
}

///|
test "B-P1-01b: flex_calculate_children_base_lines passes known_width target_main" {
  let tree = @Taffy.LayoutTree::new()
  let item1 = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), flex_grow: 1.0, },
    @Taffy.LeafContext::new(text="flex-grow-text"),
  )
  let item2 = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default(),
      width: @Taffy.Length(50.0),
      height: @Taffy.Length(30.0),
      flex_shrink: 0.0,
    },
    @Taffy.LeafContext::new(text="fixed-sibling"),
  )
  let row = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(200.0),
      align_items: @Taffy.AlignItems::Baseline,
    },
    [item1, item2],
  )
  let mut known_none_with_def150 = 0
  let mut known_some150 = 0
  let measure = fn(
    input : @Taffy.LayoutInput,
    node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    if node == item1 {
      match (input.known_width, input.available.width) {
        (None, @Taffy.Definite(w)) if w == 150.0 => known_none_with_def150 += 1
        (Some(w), _) if w == 150.0 => known_some150 += 1
        _ => ()
      }
      match input.known_width {
        Some(w) =>
          @Taffy.LayoutOutput::with_baseline(width=w, height=20.0, Some(16.0))
        None =>
          @Taffy.LayoutOutput::with_baseline(
            width=80.0,
            height=40.0,
            Some(32.0),
          )
      }
    } else {
      @Taffy.LayoutOutput::with_baseline(width=50.0, height=30.0, Some(24.0))
    }
  }
  let out = tree.compute_layout_with_measure(
    row,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    measure,
  )
  assert_eq(known_none_with_def150, 0)
  assert_true(known_some150 >= 1)
  assert_eq(out.first_baseline, Some(24.0))
  assert_eq(tree.unrounded_layout(item1).y, 8.0)
  assert_eq(tree.unrounded_layout(item2).y, 0.0)
}

///|
test "B-P1-01c: column flex baseline uses placed y, column-reverse, relative offset, and fallback synthesis" {
  let tree = @Taffy.LayoutTree::new()
  // 1. justify-content: flex-end
  let c_end = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), width: @Taffy.Length(100.0), },
    @Taffy.LeafContext::new(text="c-end"),
  )
  let col_end = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(200.0),
      justify_content: @Taffy.AlignContent::FlexEnd,
    },
    [c_end],
  )
  // 2. column-reverse
  let c0 = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), width: @Taffy.Length(100.0), },
    @Taffy.LeafContext::new(text="c0"),
  )
  let c1 = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), width: @Taffy.Length(100.0), },
    @Taffy.LeafContext::new(text="c1"),
  )
  let col_rev = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      flex_direction: @Taffy.FlexDirection::ColumnReverse,
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(200.0),
    },
    [c0, c1],
  )
  // 3. relative top offset
  let c_rel = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default(),
      width: @Taffy.Length(100.0),
      position: @Taffy.Relative,
      inset: { ..@Taffy.InsetEdges::auto(), top: @Taffy.Length(15.0), },
    },
    @Taffy.LeafContext::new(text="c-rel"),
  )
  let col_rel = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(200.0),
    },
    [c_rel],
  )
  // 4. fixed-size leaf with baseline
  let c_fixed_bl = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::fixed(100.0, 40.0),
    @Taffy.LeafContext::new(text="c-fixed-bl"),
  )
  let col_fixed_bl = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(200.0),
    },
    [c_fixed_bl],
  )
  // 5. fixed-size leaf with no baseline -> bottom-edge fallback (40.0)
  let c_fixed_none = tree.new_leaf(@Taffy.LayoutStyle::fixed(100.0, 40.0))
  let col_fixed_none = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(200.0),
      justify_content: @Taffy.AlignContent::FlexEnd,
    },
    [c_fixed_none],
  )
  let measure = fn(
    _input : @Taffy.LayoutInput,
    node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    if node == c1 {
      @Taffy.LayoutOutput::with_baseline(width=100.0, height=50.0, Some(40.0))
    } else if node == c_fixed_none {
      @Taffy.LayoutOutput::new(width=100.0, height=40.0)
    } else {
      @Taffy.LayoutOutput::with_baseline(width=100.0, height=40.0, Some(30.0))
    }
  }
  let vp = @Taffy.SizeSpace::definite(width=100.0, height=200.0)
  let out_end = tree.compute_layout_with_measure(col_end, vp, measure)
  assert_eq(tree.unrounded_layout(c_end).y, 160.0)
  assert_eq(out_end.first_baseline, Some(190.0))

  let out_rev = tree.compute_layout_with_measure(col_rev, vp, measure)
  assert_eq(tree.unrounded_layout(c0).y, 160.0)
  // Per CSS Flexbox §8.5, column-reverse's first baseline comes from the
  // visually startmost item (c1 at y=110 with baseline 40 -> 150.0).
  assert_eq(out_rev.first_baseline, Some(150.0))

  let out_rel = tree.compute_layout_with_measure(col_rel, vp, measure)
  assert_eq(tree.unrounded_layout(c_rel).y, 15.0)
  assert_eq(out_rel.first_baseline, Some(45.0))

  let out_fixed_bl = tree.compute_layout_with_measure(col_fixed_bl, vp, measure)
  assert_eq(out_fixed_bl.first_baseline, Some(30.0))

  let out_fixed_none = tree.compute_layout_with_measure(
    col_fixed_none, vp, measure,
  )
  assert_eq(tree.unrounded_layout(c_fixed_none).y, 160.0)
  assert_eq(out_fixed_none.first_baseline, Some(200.0))

  // 6. ComputeSize path: nested column flex (justify-end) inside an outer baseline-aligned row.
  let inner_leaf = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), width: @Taffy.Length(80.0), },
    @Taffy.LeafContext::new(text="inner"),
  )
  let nested_col = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(80.0),
      min_height: @Taffy.Length(100.0),
      justify_content: @Taffy.AlignContent::FlexEnd,
    },
    [inner_leaf],
  )
  let peer_leaf = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), width: @Taffy.Length(60.0), },
    @Taffy.LeafContext::new(text="peer"),
  )
  let outer_row = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(200.0),
      align_items: @Taffy.AlignItems::Baseline,
    },
    [nested_col, peer_leaf],
  )
  let outer_out = tree.compute_layout_with_measure(
    outer_row,
    @Taffy.SizeSpace::definite(width=200.0, height=200.0),
    measure,
  )
  // inner_leaf (h=40, bl=30) at y=60 in 100px col -> col baseline = 90.0.
  // peer_leaf (h=40, bl=30) aligns to 90.0 -> peer y = 60.0.
  assert_eq(outer_out.first_baseline, Some(90.0))
  assert_eq(tree.unrounded_layout(peer_leaf).y, 60.0)
}
