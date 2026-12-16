///|
/// Show keeps chrome; Collapse+Hide does not suppress (collapse ignores empty-cells).
test "table_empty_cells_show_and_collapse_no_suppress" {
  let border = @Taffy.Edges::all(5.0)
  let tree = @Taffy.LayoutTree::new()
  let empty_show = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row_s = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [empty_show],
  )
  let table_s = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Separate)
    .with_empty_cells(@Taffy.Show),
    [row_s],
  )
  let _ = @Taffy.compute_table_layout(
    tree,
    table_s,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  match @Taffy.table_cell_paint_info(tree, empty_show) {
    Some(info) => assert_eq(info.suppress_chrome, false)
    None => fail("expected paint info for Show")
  }

  let empty_c = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row_c = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [empty_c],
  )
  let table_c = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Collapse)
    .with_empty_cells(@Taffy.Hide),
    [row_c],
  )
  let _ = @Taffy.compute_table_layout(
    tree,
    table_c,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  match @Taffy.table_cell_paint_info(tree, empty_c) {
    Some(info) => assert_eq(info.suppress_chrome, false)
    None => fail("expected paint info for Collapse")
  }
}

///|
/// visibility:collapse on a row frees height but ghost cells still widen columns.
test "table_visibility_collapse_row_frees_height_keeps_col" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0],
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=80.0, height=10.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableRow)
    .with_visibility(@Taffy.Collapse),
    [c1],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [row0, row1],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Ghost col from collapsed row's 80-wide cell; used height only row0.
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 10.0)
  assert_eq(tree.unrounded_layout(row1).height, 0.0)
  assert_eq(tree.unrounded_layout(c1).height, 0.0)
  match @Taffy.table_cell_paint_info(tree, c1) {
    Some(info) => assert_eq(info.suppress_chrome, true)
    None => fail("collapsed cell should stamp paint")
  }
}

///|
/// visibility:hidden on a row still consumes height (unlike collapse).
test "table_visibility_hidden_row_keeps_height" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0],
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=80.0, height=10.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableRow)
    .with_visibility(@Taffy.Hidden),
    [c1],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [row0, row1],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 20.0)
  assert_eq(tree.unrounded_layout(row1).height, 10.0)
}

///|
/// Border conflict: wider wins; equal width → higher style rank (Double > Solid).
test "table_border_conflict_width_and_style" {
  let wide = @Taffy.TableBorderPaint::from_style(
    5.0,
    @Taffy.Solid,
    @Taffy.DEFAULT_BORDER_COLOR,
  )
  let narrow = @Taffy.TableBorderPaint::from_style(
    3.0,
    @Taffy.Double,
    @Taffy.DEFAULT_BORDER_COLOR,
  )
  let w = @Taffy.table_border_conflict(wide, narrow)
  assert_eq(w.width, 5.0)
  assert_eq(w.style, @Taffy.Solid)

  let a = @Taffy.TableBorderPaint::from_style(
    4.0,
    @Taffy.Solid,
    @Taffy.DEFAULT_BORDER_COLOR,
  )
  let b = @Taffy.TableBorderPaint::from_style(
    4.0,
    @Taffy.Double,
    @Taffy.DEFAULT_BORDER_COLOR,
  )
  let s = @Taffy.table_border_conflict(a, b)
  assert_eq(s.style, @Taffy.Double)
  assert_eq(s.width, 4.0)

  let hid = @Taffy.TableBorderPaint::from_style(
    0.0,
    @Taffy.BorderHidden,
    @Taffy.DEFAULT_BORDER_COLOR,
  )
  let big = @Taffy.TableBorderPaint::from_style(
    10.0,
    @Taffy.Solid,
    @Taffy.DEFAULT_BORDER_COLOR,
  )
  assert_eq(@Taffy.table_border_conflict(hid, big).style, @Taffy.BorderHidden)
}

///|
/// Collapse paint stamps resolved winning edge onto the cell (wider neighbor).
test "table_collapse_paint_resolved_edge_wider_wins" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf({
    ..@Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(@Taffy.Edges::all(5.0)),
    border_style: @Taffy.Solid,
    border_color: @Taffy.DEFAULT_BORDER_COLOR,
  })
  let c1 = tree.new_leaf({
    ..@Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(@Taffy.Edges::all(3.0)),
    border_style: @Taffy.Solid,
    border_color: 0xFFFFFFFFU,
  })
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Collapse),
    [row],
  )
  let _ = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  match @Taffy.table_cell_paint_info(tree, c1) {
    Some(info) => {
      // c1's left conflicts with c0's right (5) → winner width 5.
      assert_eq(info.border_left.width, 5.0)
      assert_eq(info.suppress_chrome, false)
    }
    None => fail("expected collapse paint info")
  }
}

///|
test "table_visibility_enum_roundtrip" {
  let s = @Taffy.LayoutStyle::default().with_visibility(@Taffy.Collapse)
  assert_eq(s.visibility, @Taffy.Collapse)
  let s2 = s.with_visibility(@Taffy.Hidden)
  assert_eq(s2.visibility, @Taffy.Hidden)
  let s3 = s2.with_visibility(@Taffy.Visible)
  assert_eq(s3.visibility, @Taffy.Visible)
}
