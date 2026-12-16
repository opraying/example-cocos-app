///|
test "table_empty_definite_style" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_size(width=100.0, height=40.0),
  )
  let out = @Taffy.compute_table_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out, @Taffy.LayoutOutput::new(width=100.0, height=40.0))
}

///|
test "table_ComputeSize_short_circuit" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_size(width=50.0, height=25.0),
  )
  let out = @Taffy.compute_table_layout(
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
test "table_auto_col_width_row_height_max" {
  let tree = @Taffy.LayoutTree::new()
  let c00 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=10.0),
  )
  let c01 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=50.0, height=20.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c00, c01],
  )
  let c10 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=15.0),
  )
  let c11 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=25.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c10, c11],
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
  // col0 max(30,40)=40; col1 max(50,20)=50 → width 90
  // row0 max(10,20)=20; row1 max(15,25)=25 → height 45
  assert_eq(out.width, 90.0)
  assert_eq(out.height, 45.0)
  let lay00 = tree.unrounded_layout(c00)
  let lay01 = tree.unrounded_layout(c01)
  let lay10 = tree.unrounded_layout(c10)
  let lay11 = tree.unrounded_layout(c11)
  assert_eq(lay00.width, 40.0)
  // Shorter cell keeps preferred height (vertical-align Baseline≈Top).
  assert_eq(lay00.height, 10.0)
  assert_eq(lay00.x, 0.0)
  assert_eq(lay00.y, 0.0)
  assert_eq(lay01.width, 50.0)
  assert_eq(lay01.height, 20.0)
  assert_eq(lay01.x, 40.0)
  assert_eq(lay01.y, 0.0)
  assert_eq(lay10.width, 40.0)
  assert_eq(lay10.height, 15.0)
  assert_eq(lay10.y, 20.0)
  assert_eq(lay11.width, 50.0)
  assert_eq(lay11.height, 25.0)
  assert_eq(lay11.x, 40.0)
  assert_eq(lay11.y, 20.0)
  let r0 = tree.unrounded_layout(row0)
  assert_eq(r0.width, 90.0)
  assert_eq(r0.height, 20.0)
}

///|
test "table_definite_width_grows_columns" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0),
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_size(width=100.0, height=10.0),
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
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 10.0)
  let l0 = tree.unrounded_layout(c0)
  let l1 = tree.unrounded_layout(c1)
  assert_eq(l0.width, 50.0)
  assert_eq(l1.width, 50.0)
  assert_eq(l1.x, 50.0)
}

///|
test "table_row_standalone_places_cells" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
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
  assert_eq(out.width, 40.0)
  assert_eq(out.height, 12.0)
  assert_eq(tree.unrounded_layout(c0).height, 8.0)
  assert_eq(tree.unrounded_layout(c0).y, 0.0)
  assert_eq(tree.unrounded_layout(c1).height, 12.0)
  assert_eq(tree.unrounded_layout(c1).x, 15.0)
}

///|
test "table_via_compute_child_layout_dispatch" {
  let tree = @Taffy.LayoutTree::new()
  let cell = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [cell],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [row],
  )
  let out = tree.compute_child_layout(
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 10.0)
  assert_eq(out.height, 10.0)
}

///|
test "table_caption_above_rows" {
  let tree = @Taffy.LayoutTree::new()
  let cap = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCaption)
    .with_size(width=10.0, height=12.0),
  )
  let cell = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=20.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [cell],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [cap, row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // caption width stretches to content_w=40; height 12+20
  assert_eq(out.width, 40.0)
  assert_eq(out.height, 32.0)
  let clap = tree.unrounded_layout(cap)
  assert_eq(clap.y, 0.0)
  assert_eq(clap.height, 12.0)
  assert_eq(clap.width, 40.0)
  let clay = tree.unrounded_layout(cell)
  assert_eq(clay.y, 12.0)
  assert_eq(clay.height, 20.0)
}

///|
/// Default caption-side Top keeps caption above body (explicit with_caption_side).
test "table_caption_side_top_above_rows" {
  let tree = @Taffy.LayoutTree::new()
  let cap = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCaption)
    .with_size(width=10.0, height=12.0),
  )
  let cell = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=20.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [cell],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_caption_side(@Taffy.Top),
    [cap, row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out.width, 40.0)
  assert_eq(out.height, 32.0)
  assert_eq(tree.unrounded_layout(cap).y, 0.0)
  assert_eq(tree.unrounded_layout(cell).y, 12.0)
}

///|
/// caption-side:Bottom places caption after body; size same as Top.
test "table_caption_side_bottom_below_rows" {
  let tree = @Taffy.LayoutTree::new()
  let cap = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCaption)
    .with_size(width=10.0, height=12.0),
  )
  let cell = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=20.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [cell],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_caption_side(@Taffy.Bottom),
    [cap, row],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // size unchanged vs Top: caption 12 + body 20
  assert_eq(out.width, 40.0)
  assert_eq(out.height, 32.0)
  let clay = tree.unrounded_layout(cell)
  assert_eq(clay.y, 0.0)
  assert_eq(clay.height, 20.0)
  let clap = tree.unrounded_layout(cap)
  assert_eq(clap.y, 20.0) // after body
  assert_eq(clap.height, 12.0)
  assert_eq(clap.width, 40.0)
}

///|
test "table_row_groups_flatten_and_box" {
  let tree = @Taffy.LayoutTree::new()
  let hcell = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=10.0),
  )
  let hrow = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [hcell],
  )
  let thead = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableHeaderGroup),
    [hrow],
  )
  let bcell = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=50.0, height=18.0),
  )
  let brow = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [bcell],
  )
  let tbody = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRowGroup),
    [brow],
  )
  let table = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.Table),
    [thead, tbody],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // col max(30,50)=50; rows 10+18=28
  assert_eq(out.width, 50.0)
  assert_eq(out.height, 28.0)
  let head_box = tree.unrounded_layout(thead)
  assert_eq(head_box.y, 0.0)
  assert_eq(head_box.height, 10.0)
  assert_eq(head_box.width, 50.0)
  let body_box = tree.unrounded_layout(tbody)
  assert_eq(body_box.y, 10.0)
  assert_eq(body_box.height, 18.0)
  assert_eq(tree.unrounded_layout(bcell).width, 50.0)
}

///|
test "table_border_collapse_no_double_count" {
  let tree = @Taffy.LayoutTree::new()
  let border = @Taffy.Edges::all(4.0)
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1],
  )
  let collapsed = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Collapse)
    .with_border(@Taffy.Edges::all(2.0)),
    [row],
  )
  let out_c = @Taffy.compute_table_layout(
    tree,
    collapsed,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // cols 20+20=40; h borders: tableL2 + shared max(4,4)=4 + outer max(4,2)=4 → 10 → width 50
  // (first cell left 4 vs table 2 → +2 already in collapsed helper)
  // v: tableT2 + first top excess + shared + bottom → height > 10
  let tree2 = @Taffy.LayoutTree::new()
  let s0 = tree2.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let s1 = tree2.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0)
    .with_border(border),
  )
  let srow = tree2.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [s0, s1],
  )
  let separate = tree2.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Table)
    .with_border_collapse(@Taffy.Separate)
    .with_border(@Taffy.Edges::all(2.0)),
    [srow],
  )
  let out_s = @Taffy.compute_table_layout(
    tree2,
    separate,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Separate double-counts cell borders → wider than collapse
  assert_true(out_s.width > out_c.width)
  assert_true(out_c.width >= 40.0)
}

///|
test "table_border_collapse_enum_roundtrip" {
  let s = @Taffy.LayoutStyle::default().with_border_collapse(@Taffy.Collapse)
  assert_eq(s.border_collapse, @Taffy.Collapse)
  let s2 = s.with_border_collapse(@Taffy.Separate)
  assert_eq(s2.border_collapse, @Taffy.Separate)
}

///|
test "table_border_spacing_gap_separate_size_place" {
  let tree = @Taffy.LayoutTree::new()
  let c00 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0),
  )
  let c01 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c00, c01],
  )
  let c10 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=15.0),
  )
  let c11 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=15.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c10, c11],
  )
  let table = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Table)
      .with_border_collapse(@Taffy.Separate),
      gap: 8.0,
    },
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
  // cols 20+30 + gap 8 = 58; rows 10+15 + gap 8 = 33
  assert_eq(out.width, 58.0)
  assert_eq(out.height, 33.0)
  let l00 = tree.unrounded_layout(c00)
  let l01 = tree.unrounded_layout(c01)
  let l10 = tree.unrounded_layout(c10)
  let l11 = tree.unrounded_layout(c11)
  assert_eq(l00.x, 0.0)
  assert_eq(l00.y, 0.0)
  assert_eq(l01.x, 28.0) // 20 + gap 8
  assert_eq(l01.y, 0.0)
  assert_eq(l10.x, 0.0)
  assert_eq(l10.y, 18.0) // 10 + gap 8
  assert_eq(l11.x, 28.0)
  assert_eq(l11.y, 18.0)
  let r0 = tree.unrounded_layout(row0)
  assert_eq(r0.width, 58.0)
  assert_eq(r0.height, 10.0)
}

///|
test "table_border_spacing_gap_ignored_when_collapse" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=20.0, height=10.0),
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=30.0, height=10.0),
  )
  let row = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0, c1],
  )
  let table = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Table)
      .with_border_collapse(@Taffy.Collapse),
      gap: 12.0,
    },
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
  // Collapse ignores gap → width 50, height 10
  assert_eq(out.width, 50.0)
  assert_eq(out.height, 10.0)
  assert_eq(tree.unrounded_layout(c1).x, 20.0)
}

///|
test "table_border_spacing_caption_unaffected_by_row_gap" {
  let tree = @Taffy.LayoutTree::new()
  let cap = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCaption)
    .with_size(width=10.0, height=12.0),
  )
  let c0 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=10.0),
  )
  let row0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c0],
  )
  let c1 = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=40.0, height=10.0),
  )
  let row1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [c1],
  )
  let table = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Table)
      .with_border_collapse(@Taffy.Separate),
      gap: 6.0,
    },
    [cap, row0, row1],
  )
  let out = @Taffy.compute_table_layout(
    tree,
    table,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // caption 12 + rows 10+10 + one row-gap 6 = 38; no gap between caption and body
  assert_eq(out.width, 40.0)
  assert_eq(out.height, 38.0)
  let clap = tree.unrounded_layout(cap)
  assert_eq(clap.y, 0.0)
  assert_eq(clap.height, 12.0)
  let l0 = tree.unrounded_layout(c0)
  let l1 = tree.unrounded_layout(c1)
  assert_eq(l0.y, 12.0) // immediately under caption
  assert_eq(l1.y, 28.0) // 12 + 10 + gap 6
}

///|
test "table_colspan_widens_columns" {
  // Row0: [A colspan=2 w=40]; Row1: [B w=15][C w=15]
  // Pass2: A distributes 20+20; B/C bump cols to max(20,15)=20 → width 40
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_colspan(2)
    .with_size(width=40.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=15.0, height=10.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=15.0, height=10.0),
  )
  let r0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [a],
  )
  let r1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [b, c],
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
  assert_eq(out.width, 40.0)
  assert_eq(out.height, 20.0)
  let la = tree.unrounded_layout(a)
  assert_eq(la.width, 40.0)
  assert_eq(la.height, 10.0)
  assert_eq(la.x, 0.0)
  assert_eq(la.y, 0.0)
  let lb = tree.unrounded_layout(b)
  let lc = tree.unrounded_layout(c)
  assert_eq(lb.width, 20.0)
  assert_eq(lc.width, 20.0)
  assert_eq(lb.y, 10.0)
  assert_eq(lc.y, 10.0)
  assert_eq(lc.x, 20.0)
}

///|
test "table_rowspan_widens_rows" {
  // Row0: [A rowspan=2 h=30][B h=10]; Row1: [C h=10] under B column
  // Pass1: B→row0=10, C→row1=10; Pass2: A distributes +5 each → 15+15
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_rowspan(2)
    .with_size(width=10.0, height=30.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.TableCell)
    .with_size(width=10.0, height=10.0),
  )
  let r0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_display(@Taffy.TableRow),
    [a, b],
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
  assert_eq(out.width, 20.0)
  assert_eq(out.height, 30.0)
  let la = tree.unrounded_layout(a)
  assert_eq(la.width, 10.0)
  assert_eq(la.height, 30.0)
  assert_eq(la.x, 0.0)
  assert_eq(la.y, 0.0)
  let lb = tree.unrounded_layout(b)
  assert_eq(lb.x, 10.0)
  assert_eq(lb.y, 0.0)
  assert_eq(lb.height, 10.0)
  let lc = tree.unrounded_layout(c)
  assert_eq(lc.x, 10.0)
  assert_eq(lc.y, 15.0)
  assert_eq(lc.height, 10.0)
}
