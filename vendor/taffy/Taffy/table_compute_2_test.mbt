///|
test "FV-M6 table_span_overlap_places_at_free_origin" {
  // Row0: [X][A rowspan=2]; Row1: [C colspan=2]
  // Chrome places C at its free origin (col0) spanning cols 0..2 even
  // though slot (1,1) is already covered by A's rowspan (verified against
  // headless Chrome: C x=0, width = both columns). Skipping C entirely
  // (the old stub) loses the cell and its layout.
  let tree = @Taffy.LayoutTree::new()
  let x = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_rowspan(2)
    .with_size(width=10.0, height=20.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_colspan(2)
    .with_size(width=40.0, height=10.0),
  )
  let r0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [x, a],
  )
  let r1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [r0, r1],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // C spans both columns (40px preferred distributed 20+10 / 10+10);
  // its origin slot (row1, col0) was free, so C is placed, not skipped.
  assert_eq(out.width, 40.0)
  let lc = tree.unrounded_layout(c)
  assert_eq(lc.x, 0.0)
  assert_eq(lc.y, 10.0)
  assert_eq(lc.width, 40.0)
  assert_eq(lc.height, 10.0)
}

///|
test "FV-M6 table occupancy key does not alias past column 4096" {
  // A colspan=4100 cell in row 0 covers slot (0, 4096). With the old
  // Int32 key `ri * 4096 + ci`, slot (1, 0) aliases to the same key and
  // row 1's cell is spuriously pushed past column 4096.
  let tree = @Taffy.LayoutTree::new()
  let wide = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_colspan(4100)
    .with_size(width=4100.0, height=10.0),
  )
  let d = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=5.0, height=10.0),
  )
  let r0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [wide],
  )
  let r1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [d],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [r0, r1],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=8000.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_true(out.width > 4000.0)
  let ld = tree.unrounded_layout(d)
  assert_eq(ld.x, 0.0)
  assert_true(ld.width > 0.0)
}

///|
test "table_cell_vertical_align_top_middle_bottom" {
  // Row height = max(10, 30) = 30. Short cell A preferred=10 inside area=30.
  // Top → y=0; Middle → y=10; Bottom → y=20. Tall cell B fills the row.
  fn build(
    align : @Taffy.VerticalAlign,
  ) -> (@Taffy.LayoutTree, @Taffy.NodeId, @Taffy.NodeId) {
    let tree = @Taffy.LayoutTree::new()
    let a = tree.new_leaf(
      @Taffy.LayoutStyle::default()
      .with_display(@Taffy.TableCell)
      .with_vertical_align(align)
      .with_size(width=10.0, height=10.0),
    )
    let b = tree.new_leaf(
      @Taffy.LayoutStyle::default()
      .with_display(@Taffy.TableCell)
      .with_size(width=10.0, height=30.0),
    )
    let row = tree.new_with_children(
      @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
      [a, b],
    )
    let table = tree.new_with_children(
      @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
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
    (tree, a, b)
  }
  let (t_top, a_top, b_top) = build(@Taffy.VerticalAlign::Top)
  let la_top = t_top.unrounded_layout(a_top)
  assert_eq(la_top.height, 10.0)
  assert_eq(la_top.y, 0.0)
  assert_eq(t_top.unrounded_layout(b_top).height, 30.0)
  assert_eq(t_top.unrounded_layout(b_top).y, 0.0)

  let (t_mid, a_mid, _) = build(@Taffy.VerticalAlign::Middle)
  let la_mid = t_mid.unrounded_layout(a_mid)
  assert_eq(la_mid.height, 10.0)
  assert_eq(la_mid.y, 10.0)

  let (t_bot, a_bot, _) = build(@Taffy.VerticalAlign::Bottom)
  let la_bot = t_bot.unrounded_layout(a_bot)
  assert_eq(la_bot.height, 10.0)
  assert_eq(la_bot.y, 20.0)
}

///|
test "table_cell_vertical_align_baseline_matches_top" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_vertical_align(@Taffy.VerticalAlign::Baseline)
    .with_size(width=10.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=30.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [a, b],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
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
  let la = tree.unrounded_layout(a)
  assert_eq(la.height, 10.0)
  assert_eq(la.y, 0.0)
}

///|
test "table_row_standalone_vertical_align_middle" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_vertical_align(@Taffy.VerticalAlign::Middle)
    .with_size(width=15.0, height=8.0),
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=25.0, height=12.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1],
  )
  let out = @Taffy.compute_table_row_layout(
    tree,
    row,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.height, 12.0)
  let l0 = tree.unrounded_layout(c0)
  assert_eq(l0.height, 8.0)
  assert_eq(l0.y, 2.0)
}

///|
test "table_layout_enum_roundtrip" {
  let s = @Taffy.LayoutStyle::default().with_table_layout(@Taffy.TableFixed)
  assert_eq(s.table_layout, @Taffy.TableFixed)
  let s2 = s.with_table_layout(@Taffy.TableAuto)
  assert_eq(s2.table_layout, @Taffy.TableAuto)
}

///|
/// Fixed ignores later-row wider cells for column width (first row only).
test "table_layout_fixed_first_row_cols" {
  // Row0: 10+10; Row1: 40+40. Auto → 80; Fixed → 20.
  let tree = @Taffy.LayoutTree::new()
  let c00 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let c01 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c00, c01],
  )
  let c10 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=10.0),
  )
  let c11 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=10.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c10, c11],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_table_layout(@Taffy.TableFixed),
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
  assert_eq(out.width, 20.0)
  assert_eq(out.height, 20.0)
  let lay00 = tree.unrounded_layout(c00)
  let lay10 = tree.unrounded_layout(c10)
  assert_eq(lay00.width, 10.0)
  assert_eq(lay10.width, 10.0)
}

///|
/// Fixed + definite table width scales first-row columns to fill.
test "table_layout_fixed_scales_to_definite_width" {
  // First row 10+10; table width 100 → cols 50+50.
  let tree = @Taffy.LayoutTree::new()
  let c00 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let c01 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c00, c01],
  )
  let c10 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=80.0, height=10.0),
  )
  let c11 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=80.0, height=10.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c10, c11],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_table_layout(@Taffy.TableFixed)
    .with_size(width=100.0, height=20.0),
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
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 20.0)
  let lay00 = tree.unrounded_layout(c00)
  let lay01 = tree.unrounded_layout(c01)
  let lay10 = tree.unrounded_layout(c10)
  assert_eq(lay00.width, 50.0)
  assert_eq(lay01.width, 50.0)
  assert_eq(lay01.x, 50.0)
  // Later wide preferred does not win under Fixed.
  assert_eq(lay10.width, 50.0)
}

///|
/// Separate + empty-cells:Show keeps empty-cell borders in sizing.
test "table_empty_cells_show_separate_counts_borders" {
  let border = @Taffy.Edges::all(5.0)
  let tree = @Taffy.LayoutTree::new()
  // new_leaf → no children → empty cell (lite).
  let empty = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [empty],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Separate)
    .with_empty_cells(@Taffy.Show),
    [row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // content 20 + L5+R5; height 10 + T5+B5
  assert_eq(out.width, 30.0)
  assert_eq(out.height, 20.0)
  let lay = tree.unrounded_layout(empty)
  assert_eq(lay.x, 5.0) // separate place pads left border
  assert_eq(lay.y, 5.0)
}

///|
/// Separate + empty-cells:Hide → empty cell borders contribute 0.
test "table_empty_cells_hide_separate_zeros_borders" {
  let border = @Taffy.Edges::all(5.0)
  let tree = @Taffy.LayoutTree::new()
  let empty = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [empty],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Separate)
    .with_empty_cells(@Taffy.Hide),
    [row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // empty borders ignored → just preferred size
  assert_eq(out.width, 20.0)
  assert_eq(out.height, 10.0)
  let lay = tree.unrounded_layout(empty)
  assert_eq(lay.x, 0.0)
  assert_eq(lay.y, 0.0)
}

///|
/// Non-empty cell still contributes borders under Separate+Hide.
test "table_empty_cells_hide_separate_keeps_nonempty_borders" {
  let border = @Taffy.Edges::all(4.0)
  let tree = @Taffy.LayoutTree::new()
  let inner = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=10.0),
  )
  let filled = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
    [inner],
  )
  let empty = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [filled, empty],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Separate)
    .with_empty_cells(@Taffy.Hide),
    [row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // cols 20+20; h borders: filled L4+R4 only (empty 0) → width 48
  // v: filled T4+B4 (empty 0 for max) → height 18
  assert_eq(out.width, 48.0)
  assert_eq(out.height, 18.0)
  assert_eq(tree.unrounded_layout(filled).x, 4.0)
  assert_eq(tree.unrounded_layout(empty).x, 20.0) // col0 track; no empty left pad
}

///|
/// Collapse ignores empty-cells — Hide == Show for border sizing.
test "table_empty_cells_collapse_ignores_hide" {
  let border = @Taffy.Edges::all(5.0)
  fn build(hide : Bool) -> Double {
    let tree = @Taffy.LayoutTree::new()
    let empty = tree.new_leaf(
      @Taffy.LayoutStyle::default()
      .with_display(@Taffy.TableCell)
      .with_size(width=20.0, height=10.0)
      .with_border(border),
    )
    let row = tree.new_with_children(
      @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
      [empty],
    )
    let ec = if hide { @Taffy.Hide } else { @Taffy.Show }
    let table = tree.new_with_children(
      @Taffy.LayoutStyle::default()
      .with_display(@Taffy.Table)
      .with_border_collapse(@Taffy.Collapse)
      .with_empty_cells(ec)
      .with_border(@Taffy.Edges::all(2.0)),
      [row],
    )
    let out = @Taffy.compute_table_layout(
      tree,
      table,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=800.0, height=600.0),
      ),
      @Taffy.default_leaf_measure,
    )
    out.width
  }
  let w_show = build(false)
  let w_hide = build(true)
  assert_eq(w_show, w_hide)
  // Collapse still counts empty cell borders (> content-only 20).
  assert_true(w_show > 20.0)
}

///|
test "table_empty_cells_enum_roundtrip" {
  let s = @Taffy.LayoutStyle::default().with_empty_cells(@Taffy.Hide)
  assert_eq(s.empty_cells, @Taffy.Hide)
  let s2 = s.with_empty_cells(@Taffy.Show)
  assert_eq(s2.empty_cells, @Taffy.Show)
}

///|
test "table_column_display_enum_smoke" {
  let s = @Taffy.LayoutStyle::default().with_display(@Taffy.TableColumn)
  assert_eq(s.display, @Taffy.TableColumn)
  let g = s.with_display(@Taffy.TableColumnGroup)
  assert_eq(g.display, @Taffy.TableColumnGroup)
}

///|
/// Col width seeds the track when cells are narrower (Auto).
test "table_column_width_seeds_track" {
  let tree = @Taffy.LayoutTree::new()
  let col0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableColumn)
    .with_size(width=30.0, height=0.0),
  )
  let col1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableColumn)
    .with_size(width=40.0, height=0.0),
  )
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [col0, col1, row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 70.0)
  assert_eq(out.height, 10.0)
  let lay0 = tree.unrounded_layout(c0)
  let lay1 = tree.unrounded_layout(c1)
  assert_eq(lay0.width, 30.0)
  assert_eq(lay1.width, 40.0)
  assert_eq(lay1.x, 30.0)
}

///|
/// Under Auto, a wider cell still grows past the col seed.
test "table_column_auto_cell_can_widen" {
  let tree = @Taffy.LayoutTree::new()
  let col0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableColumn)
    .with_size(width=20.0, height=0.0),
  )
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=50.0, height=10.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [col0, row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 50.0)
  let lay0 = tree.unrounded_layout(c0)
  assert_eq(lay0.width, 50.0)
}

///|
/// Col under colgroup seeds; Fixed + definite table width scales from seeds.
test "table_column_fixed_colgroup_scales_to_definite_width" {
  // Seeds 10+10 via colgroup; table width 100 → 50+50. Later row 80 ignored.
  let tree = @Taffy.LayoutTree::new()
  let col0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableColumn)
    .with_size(width=10.0, height=0.0),
  )
  let col1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableColumn)
    .with_size(width=10.0, height=0.0),
  )
  let group = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableColumnGroup),
    [col0, col1],
  )
  let c00 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=5.0, height=10.0),
  )
  let c01 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=5.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c00, c01],
  )
  let c10 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=80.0, height=10.0),
  )
  let c11 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=80.0, height=10.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c10, c11],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_table_layout(@Taffy.TableFixed)
    .with_size(width=100.0, height=20.0),
    [group, row0, row1],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 20.0)
  let lay00 = tree.unrounded_layout(c00)
  let lay01 = tree.unrounded_layout(c01)
  let lay10 = tree.unrounded_layout(c10)
  assert_eq(lay00.width, 50.0)
  assert_eq(lay01.width, 50.0)
  assert_eq(lay01.x, 50.0)
  assert_eq(lay10.width, 50.0)
}

///|
/// Fixed % quirks: length locks; % of assignable; auto gets leftover (not uniform scale).
test "table_fixed_percent_length_auto_mix" {
  // 100px + 50% + auto on table content width 600 → 100, 300, 200.
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf({
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.TableCell),
    width: @Taffy.Length(100.0),
    height: @Taffy.Length(10.0),
  })
  let c1 = tree.new_leaf({
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.TableCell),
    width: @Taffy.Percent(0.5),
    height: @Taffy.Length(10.0),
  })
  let c2 = tree.new_leaf({
    ..@Taffy.LayoutStyle::default().with_display(@Taffy.TableCell),
    width: @Taffy.Auto,
    height: @Taffy.Length(10.0),
  })
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1, c2],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_table_layout(@Taffy.TableFixed)
    .with_size(width=600.0, height=10.0),
    [row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 600.0)
  let l0 = tree.unrounded_layout(c0)
  let l1 = tree.unrounded_layout(c1)
  let l2 = tree.unrounded_layout(c2)
  assert_eq(l0.width, 100.0)
  assert_eq(l1.width, 300.0)
  assert_eq(l2.width, 200.0)
  assert_eq(l1.x, 100.0)
  assert_eq(l2.x, 400.0)
}

///|
/// Fixed % quirks: three 50% columns renormalize to equal thirds of assignable.
test "table_fixed_percent_over_100_renormalize" {
  let tree = @Taffy.LayoutTree::new()
  fn pct_cell(p : Double) -> @Taffy.NodeId {
    tree.new_leaf({
      ..@Taffy.LayoutStyle::default().with_display(@Taffy.TableCell),
      width: @Taffy.Percent(p),
      height: @Taffy.Length(10.0),
    })
  }
  let c0 = pct_cell(0.5)
  let c1 = pct_cell(0.5)
  let c2 = pct_cell(0.5)
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1, c2],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_table_layout(@Taffy.TableFixed)
    .with_size(width=600.0, height=10.0),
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
  assert_eq(tree.unrounded_layout(c0).width, 200.0)
  assert_eq(tree.unrounded_layout(c1).width, 200.0)
  assert_eq(tree.unrounded_layout(c2).width, 200.0)
}

///|
/// Separate+Hide empty cell stamps suppress_chrome paint hint; Show does not.
test "table_empty_cells_hide_sets_suppress_chrome" {
  let border = @Taffy.Edges::all(5.0)
  let tree = @Taffy.LayoutTree::new()
  let empty = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [empty],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Separate)
    .with_empty_cells(@Taffy.Hide),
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
  match @Taffy.table_cell_paint_info(tree, empty) {
    Some(info) => {
      assert_eq(info.suppress_chrome, true)
      assert_eq(info.border_top.width, 0.0)
    }
    None => fail("expected TableCellPaint")
  }
}
