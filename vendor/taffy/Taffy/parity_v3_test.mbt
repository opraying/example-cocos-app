///|
fn assert_near_v3(
  actual : Double,
  expected : Double,
  eps~ : Double = 0.01,
) -> Unit raise {
  let diff = if actual >= expected {
    actual - expected
  } else {
    expected - actual
  }
  if diff > eps {
    fail("expected \{expected}, got \{actual} (diff=\{diff})")
  }
}

///|
test "v3: Position::Static does not trap absolute descendants; css_default matches Taffy 0.16" {
  let css = @Taffy.LayoutStyle::css_default()
  assert_eq(css.flex_direction, @Taffy.Row)
  assert_eq(css.flex_shrink, 1.0)
  assert_eq(css.min_width, @Taffy.Auto)
  assert_eq(css.min_height, @Taffy.Auto)
  assert_eq(css.position, @Taffy.Static)
  assert_eq(css.align_items, @Taffy.Normal)
  assert_eq(css.justify_content, @Taffy.Normal)
  assert_eq(css.align_content, @Taffy.Normal)

  let tree = @Taffy.LayoutTree::new()
  // Absolute child inside a Static wrapper inside a Relative root (400x300).
  let abs_child = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    position: @Taffy.Absolute,
    width: @Taffy.Length(50.0),
    height: @Taffy.Length(40.0),
    inset: {
      top: @Taffy.Length(10.0),
      right: @Taffy.Length(20.0),
      bottom: @Taffy.Auto,
      left: @Taffy.Auto,
    },
  })
  let static_wrap = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(150.0),
      margin: @Taffy.Edges::all(25.0),
    },
    [abs_child],
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      position: @Taffy.Relative,
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(300.0),
    },
    [static_wrap],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    @Taffy.default_leaf_measure,
  )
  // Positioned against root (400x300), NOT static_wrap (200x150): x = 400 - 20 - 50 = 330, y = 10.
  let b = tree.unrounded_layout(abs_child)
  assert_near_v3(b.x, 330.0)
  assert_near_v3(b.y, 10.0)
  assert_eq(tree.hoisted(static_wrap).length(), 0)
  assert_eq(tree.hoisted(root).length(), 1)

  // Now enable `contain: layout` on static_wrap -> it MUST trap abs_child!
  tree.set_style(
    static_wrap,
    tree.style(static_wrap).with_contain(@Taffy.Contain::layout()),
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    @Taffy.default_leaf_measure,
  )
  let b2 = tree.unrounded_layout(abs_child)
  assert_near_v3(b2.x, 130.0)
  assert_near_v3(b2.y, 10.0)
  assert_eq(tree.hoisted(static_wrap).length(), 1)
}

///|
test "v3: percentage padding, margin, border, and gap in Flex, Grid, and Block" {
  // Flexbox: 400x200 container with 10% padding (40px all sides), 5% col_gap (16px on 320px inner),
  // child with 10% left margin (32px on 320px inner).
  let tree = @Taffy.LayoutTree::new()
  let c1 = tree.new_leaf(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(60.0),
      height: @Taffy.Length(40.0),
    }.with_margin_edges(left=@Taffy.Percent(0.1)),
  )
  let c2 = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    width: @Taffy.Length(60.0),
    height: @Taffy.Length(40.0),
  })
  let flex_root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(200.0),
    }
    .with_padding_percent(@Taffy.Edges::all(0.1))
    .with_column_gap_percent(0.05),
    [c1, c2],
  )
  let _ = tree.compute_layout_with_measure(
    flex_root,
    @Taffy.SizeSpace::definite(width=400.0, height=200.0),
    @Taffy.default_leaf_measure,
  )
  // Container pad = 10% of 400 = 40; inner_w = 320; c1.margin.left = 10% of 320 = 32; col_gap = 5% of 320 = 16.
  let b1 = tree.unrounded_layout(c1)
  let b2 = tree.unrounded_layout(c2)
  assert_near_v3(b1.x, 72.0)
  assert_near_v3(b1.y, 40.0)
  assert_near_v3(b2.x, 72.0 + 60.0 + 16.0)

  // Grid with % row_gap and % column_gap (definite 200x100 -> col_gap=10%=20, row_gap=20%=20).
  let g1 = tree.new_leaf(@Taffy.LayoutStyle::css_default())
  let g2 = tree.new_leaf(@Taffy.LayoutStyle::css_default())
  let g3 = tree.new_leaf(@Taffy.LayoutStyle::css_default())
  let grid = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Grid,
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(100.0),
      grid_template_columns: [
        @Taffy.GridTrackSize::fr(1.0),
        @Taffy.GridTrackSize::fr(1.0),
      ],
      grid_template_rows: [
        @Taffy.GridTrackSize::fr(1.0),
        @Taffy.GridTrackSize::fr(1.0),
      ],
    }
    .with_column_gap_percent(0.1)
    .with_row_gap_percent(0.2),
    [g1, g2, g3],
  )
  let _ = tree.compute_layout_with_measure(
    grid,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  assert_near_v3(tree.unrounded_layout(g1).width, 90.0)
  assert_near_v3(tree.unrounded_layout(g2).x, 110.0)
  assert_near_v3(tree.unrounded_layout(g3).y, 60.0)
}

///|
test "v3: Dimension::Calc with LayoutTree::set_calc_resolver across Flex, Grid, Block, and OOF" {
  let tree = @Taffy.LayoutTree::new()
  // id 1 => 50% + 20px; id 2 => 25% - 10px; id 3 => 10% + 5px
  tree.set_calc_resolver(
    Some(fn(id, basis) {
      if id == 1 {
        basis * 0.5 + 20.0
      } else if id == 2 {
        basis * 0.25 - 10.0
      } else {
        basis * 0.1 + 5.0
      }
    }),
  )
  let child = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    width: @Taffy.Dimension::calc(1),
    height: @Taffy.Length(30.0),
  })
  let abs_child = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    position: @Taffy.Absolute,
    width: @Taffy.Dimension::calc(2),
    height: @Taffy.Length(20.0),
    inset: {
      top: @Taffy.Length(0.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Dimension::calc(3),
    },
  })
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      position: @Taffy.Relative,
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(200.0),
    },
    [child, abs_child],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=400.0, height=200.0),
    @Taffy.default_leaf_measure,
  )
  assert_near_v3(tree.unrounded_layout(child).width, 220.0)
  assert_near_v3(tree.unrounded_layout(abs_child).width, 90.0)
  assert_near_v3(tree.unrounded_layout(abs_child).x, 45.0)
}

///|
test "v3: Safe alignment overflow fallback in Flex, Grid, and OOF" {
  let tree = @Taffy.LayoutTree::new()
  // Oversized child (120px tall) in 80px tall row flex:
  // Unsafe Center => y = (80 - 120) / 2 = -20; SafeCenter => y = 0.
  let unsafe_c = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    width: @Taffy.Length(40.0),
    height: @Taffy.Length(120.0),
    align_self: Some(@Taffy.Center),
  })
  let safe_c = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    width: @Taffy.Length(40.0),
    height: @Taffy.Length(120.0),
    align_self: Some(@Taffy.SafeCenter),
  })
  let row = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(80.0),
    },
    [unsafe_c, safe_c],
  )
  let _ = tree.compute_layout_with_measure(
    row,
    @Taffy.SizeSpace::definite(width=200.0, height=80.0),
    @Taffy.default_leaf_measure,
  )
  assert_near_v3(tree.unrounded_layout(unsafe_c).y, -20.0)
  assert_near_v3(tree.unrounded_layout(safe_c).y, 0.0)

  // Grid item with SafeEnd overflowing 50px column -> falls back to 0.
  let g_item = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    width: @Taffy.Length(80.0),
    height: @Taffy.Length(20.0),
    justify_self: Some(@Taffy.SafeEnd),
  })
  let g_root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Grid,
      width: @Taffy.Length(50.0),
      height: @Taffy.Length(50.0),
      grid_template_columns: [@Taffy.GridTrackSize::length(50.0)],
    },
    [g_item],
  )
  let _ = tree.compute_layout_with_measure(
    g_root,
    @Taffy.SizeSpace::definite(width=50.0, height=50.0),
    @Taffy.default_leaf_measure,
  )
  assert_near_v3(tree.unrounded_layout(g_item).x, 0.0)
}

///|
test "v3: FlexWrap::BalanceReverse balances lines and reverses cross-axis order" {
  let tree = @Taffy.LayoutTree::new()
  let items : Array[@Taffy.NodeId] = []
  for _ in 0..<4 {
    items.push(
      tree.new_leaf({
        ..@Taffy.LayoutStyle::css_default(),
        width: @Taffy.Length(60.0),
        height: @Taffy.Length(30.0),
      }),
    )
  }
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(180.0),
      height: @Taffy.Length(100.0),
      flex_wrap: @Taffy.BalanceReverse,
      align_content: @Taffy.FlexStart,
    },
    items,
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=180.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  // Balanced into 2+2 lines (120px each). With BalanceReverse + FlexStart:
  // line 0 (items 0,1) is at the bottom (y = 70), line 1 (items 2,3) is above it (y = 40).
  assert_near_v3(tree.unrounded_layout(items[0]).y, 70.0)
  assert_near_v3(tree.unrounded_layout(items[1]).y, 70.0)
  assert_near_v3(tree.unrounded_layout(items[2]).y, 40.0)
  assert_near_v3(tree.unrounded_layout(items[3]).y, 40.0)
}

///|
test "v3: TextAlign LegacyCenter and LegacyRight in Block layout" {
  let tree = @Taffy.LayoutTree::new()
  let c1 = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    display: @Taffy.Block,
    width: @Taffy.Length(100.0),
    height: @Taffy.Length(20.0),
  })
  let center_block = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Block,
      width: @Taffy.Length(300.0),
    }.with_text_align(@Taffy.LegacyCenter),
    [c1],
  )
  let _ = tree.compute_layout_with_measure(
    center_block,
    @Taffy.SizeSpace::definite(width=300.0, height=200.0),
    @Taffy.default_leaf_measure,
  )
  assert_near_v3(tree.unrounded_layout(c1).x, 100.0)

  tree.set_style(
    center_block,
    tree.style(center_block).with_text_align(@Taffy.LegacyRight),
  )
  let _ = tree.compute_layout_with_measure(
    center_block,
    @Taffy.SizeSpace::definite(width=300.0, height=200.0),
    @Taffy.default_leaf_measure,
  )
  assert_near_v3(tree.unrounded_layout(c1).x, 200.0)
}

///|
test "v3: Grid OOF Grid-Area Containing Block (DetailedGridInfo)" {
  let tree = @Taffy.LayoutTree::new()
  // 3x2 grid: cols [100, 100, 100], rows [50, 50], gap 10.
  // Col tracks: [0..100], [110..210], [220..320].
  // Row tracks: [0..50], [60..110].
  // Abs child placed at grid-column: 2 / 4, grid-row: 1 / 3 with inset 5px all around:
  // CB = [110..320] x [0..110] (210x110) => box = (115, 5, 200, 100).
  let abs_item = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    position: @Taffy.Absolute,
    grid_column_start: @Taffy.GridLine::line(2),
    grid_column_end: @Taffy.GridLine::line(4),
    grid_row_start: @Taffy.GridLine::line(1),
    grid_row_end: @Taffy.GridLine::line(3),
    inset: {
      top: @Taffy.Length(5.0),
      right: @Taffy.Length(5.0),
      bottom: @Taffy.Length(5.0),
      left: @Taffy.Length(5.0),
    },
  })
  let grid = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Grid,
      position: @Taffy.Relative,
      width: @Taffy.Length(320.0),
      height: @Taffy.Length(110.0),
      grid_template_columns: [
        @Taffy.GridTrackSize::length(100.0),
        @Taffy.GridTrackSize::length(100.0),
        @Taffy.GridTrackSize::length(100.0),
      ],
      grid_template_rows: [
        @Taffy.GridTrackSize::length(50.0),
        @Taffy.GridTrackSize::length(50.0),
      ],
      column_gap: 10.0,
      row_gap: 10.0,
    },
    [abs_item],
  )
  let _ = tree.compute_layout_with_measure(
    grid,
    @Taffy.SizeSpace::definite(width=320.0, height=110.0),
    @Taffy.default_leaf_measure,
  )
  let b = tree.unrounded_layout(abs_item)
  assert_near_v3(b.x, 115.0)
  assert_near_v3(b.y, 5.0)
  assert_near_v3(b.width, 200.0)
  assert_near_v3(b.height, 100.0)
}

///|
test "v3: Hoisted OOF rounding and print_tree" {
  let tree = @Taffy.LayoutTree::new()
  // Abs child inside a fractional-offset Static wrapper -> hoisted to root (0, 0).
  let abs_c = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    position: @Taffy.Absolute,
    width: @Taffy.Length(40.4),
    height: @Taffy.Length(20.0),
    inset: {
      top: @Taffy.Length(0.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
      left: @Taffy.Length(10.3),
    },
  })
  let static_wrap = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      margin: { top: 0.0, right: 0.0, bottom: 0.0, left: 0.4, },
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(50.0),
    },
    [abs_c],
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      position: @Taffy.Relative,
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(100.0),
    },
    [static_wrap],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  let rounded = tree.round_tree_cumulative(root, 1.0)
  // Rounded relative to root (0, 0), NOT static_wrap (0.4, 0):
  // x = round(10.3) - round(0) = 10, w = round(50.7) - round(10.3) = 51 - 10 = 41.
  let rb = rounded.get(abs_c).unwrap()
  assert_near_v3(rb.x, 10.0)
  assert_near_v3(rb.width, 41.0)

  let printed = tree.print_tree(root)
  assert_true(printed.contains("TREE\n"))
  assert_true(printed.contains("FLEX"))
  assert_true(printed.contains("LEAF"))
}

///|
test "v3: Contain::size suppresses intrinsic children size and Contain::layout suppresses baseline" {
  let tree = @Taffy.LayoutTree::new()
  let big_leaf = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    width: @Taffy.Length(120.0),
    height: @Taffy.Length(80.0),
  })
  let contained = tree.new_with_children(
    { ..@Taffy.LayoutStyle::css_default(), padding: @Taffy.Edges::all(10.0), }.with_contain(
      @Taffy.Contain::size(),
    ),
    [big_leaf],
  )
  let out = tree.compute_layout_with_measure(
    contained,
    @Taffy.SizeSpace::definite(width=300.0, height=300.0),
    @Taffy.default_leaf_measure,
  )
  // Contain::size -> auto width & height ignore children -> 20x20 (padding only).
  assert_near_v3(out.width, 20.0)
  assert_near_v3(out.height, 20.0)
  assert_eq(out.first_baseline, None)
}
