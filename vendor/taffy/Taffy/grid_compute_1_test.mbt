///|
test "grid_resolve_dimension percent" {
  assert_eq(
    @Taffy.grid_resolve_dimension(@Taffy.Dimension::length(10.0), None),
    Some(10.0),
  )
  assert_eq(
    @Taffy.grid_resolve_dimension(@Taffy.Dimension::percent(0.5), Some(200.0)),
    Some(100.0),
  )
  assert_eq(
    @Taffy.grid_resolve_dimension(@Taffy.Dimension::auto(), Some(100.0)),
    None,
  )
}

///|
test "grid_outer_node_size clamps to padding" {
  let (w, h) = @Taffy.grid_outer_node_size(
    Some(4.0),
    Some(2.0),
    None,
    None,
    10.0,
    8.0,
  )
  assert_eq(w, Some(10.0))
  assert_eq(h, Some(8.0))
}

///|
test "compute_grid empty with definite style" {
  let tree = @Taffy.LayoutTree::new()
  let style = @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=120.0, height=40.0)
  let root = tree.new_leaf(style)
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  assert_eq(out.width, 120.0)
  assert_eq(out.height, 40.0)
  assert_eq(out.content_width, 120.0)
  assert_eq(out.content_height, 40.0)
}

///|
test "compute_grid ComputeSize short-circuit" {
  let tree = @Taffy.LayoutTree::new()
  let style = @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=50.0, height=25.0)
  let root = tree.new_leaf(style)
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::compute_size(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
  )
  assert_eq(out, @Taffy.LayoutOutput::new(width=50.0, height=25.0))
}

///|
test "compute_grid with children uses style size not hard-zero" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=80.0, height=60.0),
    [child],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  assert_eq(out.width, 80.0)
  assert_eq(out.height, 60.0)
}

///|
test "compute_grid Length tracks size container as sum plus padding" {
  let tree = @Taffy.LayoutTree::new()
  let style = @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_padding(@Taffy.Edges::symmetric(horizontal=5.0, vertical=3.0))
    .with_grid_template_columns([
      @Taffy.Dimension::length(40.0),
      @Taffy.Dimension::length(60.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::length(30.0)])
  let root = tree.new_leaf(style)
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  // 40+60 + pad_w(10) = 110; 30 + pad_h(6) = 36
  assert_eq(out.width, 110.0)
  assert_eq(out.height, 36.0)
}

///|
test "compute_grid Length tracks place two children side by side" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_padding(@Taffy.Edges::{
      top: 2.0,
      right: 0.0,
      bottom: 0.0,
      left: 4.0,
    })
    .with_grid_template_columns([
      @Taffy.Dimension::length(40.0),
      @Taffy.Dimension::length(60.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::length(30.0)]),
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  assert_eq(out.width, 104.0) // 40+60+4
  assert_eq(out.height, 32.0) // 30+2
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  assert_eq(la.x, 4.0)
  assert_eq(la.y, 2.0)
  assert_eq(la.width, 40.0)
  assert_eq(la.height, 30.0)
  assert_eq(lb.x, 44.0)
  assert_eq(lb.y, 2.0)
  assert_eq(lb.width, 60.0)
  assert_eq(lb.height, 30.0)
}

///|
test "compute_grid Length tracks ComputeSize short-circuit still wins" {
  let tree = @Taffy.LayoutTree::new()
  let style = @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=50.0, height=25.0)
    .with_grid_template_columns([
      @Taffy.Dimension::length(100.0),
      @Taffy.Dimension::length(100.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::length(80.0)])
  let root = tree.new_leaf(style)
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::compute_size(
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
    ),
  )
  // Style size is definite on both axes → short-circuit ignores track sums.
  assert_eq(out, @Taffy.LayoutOutput::new(width=50.0, height=25.0))
}

///|
test "compute_grid Percent tracks place children against content box" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let c = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    // Pin FlexStart: rows leave free space; default Stretch would grow tracks.
    .with_align_content(@Taffy.AlignContent::FlexStart)
    .with_size(width=220.0, height=110.0)
    .with_padding(@Taffy.Edges::{
      top: 5.0,
      right: 10.0,
      bottom: 5.0,
      left: 10.0,
    })
    .with_grid_template_columns([
      @Taffy.Dimension::percent(0.5),
      @Taffy.Dimension::percent(0.5),
    ])
    .with_grid_template_rows([
      @Taffy.Dimension::percent(0.4),
      @Taffy.Dimension::length(30.0),
    ]),
    [a, b, c],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  // Outer from style; content box = 220-20 × 110-10 = 200 × 100
  assert_eq(out.width, 220.0)
  assert_eq(out.height, 110.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  let lc = tree.unrounded_layout(c)
  // cols: 50%→100, 50%→100; rows: 40%→40, Length 30
  assert_eq(la.x, 10.0)
  assert_eq(la.y, 5.0)
  assert_eq(la.width, 100.0)
  assert_eq(la.height, 40.0)
  assert_eq(lb.x, 110.0)
  assert_eq(lb.y, 5.0)
  assert_eq(lb.width, 100.0)
  assert_eq(lb.height, 40.0)
  assert_eq(lc.x, 10.0)
  assert_eq(lc.y, 45.0)
  assert_eq(lc.width, 100.0)
  assert_eq(lc.height, 30.0)
}

///|
test "compute_grid 1fr + Length fills remaining in definite container" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=100.0, height=40.0)
    .with_grid_template_columns([
      @Taffy.Dimension::length(40.0),
      @Taffy.Dimension::fr(1.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::length(40.0)]),
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 40.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  assert_eq(la.x, 0.0)
  assert_eq(la.width, 40.0)
  assert_eq(la.height, 40.0)
  assert_eq(lb.x, 40.0)
  assert_eq(lb.width, 60.0)
  assert_eq(lb.height, 40.0)
}

///|
test "compute_grid 1fr 2fr splits remaining proportionally" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=300.0, height=50.0)
    .with_grid_template_columns([
      @Taffy.Dimension::fr(1.0),
      @Taffy.Dimension::fr(2.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::fr(1.0)]),
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  assert_eq(out.width, 300.0)
  assert_eq(out.height, 50.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  // remaining 300 → 1/3 and 2/3
  assert_eq(la.x, 0.0)
  assert_eq(la.width, 100.0)
  assert_eq(la.height, 50.0)
  assert_eq(lb.x, 100.0)
  assert_eq(lb.width, 200.0)
  assert_eq(lb.height, 50.0)
}

///|
test "compute_grid Percent + Fr together against content box" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=220.0, height=60.0)
    .with_padding(@Taffy.Edges::{
      top: 0.0,
      right: 10.0,
      bottom: 0.0,
      left: 10.0,
    })
    .with_grid_template_columns([
      @Taffy.Dimension::percent(0.5),
      @Taffy.Dimension::fr(1.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::length(60.0)]),
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  // Outer from style; content box = 220-20 = 200
  assert_eq(out.width, 220.0)
  assert_eq(out.height, 60.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  // 50% of 200 → 100; remaining 100 → 1fr
  assert_eq(la.x, 10.0)
  assert_eq(la.width, 100.0)
  assert_eq(la.height, 60.0)
  assert_eq(lb.x, 110.0)
  assert_eq(lb.width, 100.0)
  assert_eq(lb.height, 60.0)
}

///|
test "grid_resolve_dimension Fr is None" {
  assert_eq(
    @Taffy.grid_resolve_dimension(@Taffy.Dimension::fr(1.0), Some(100.0)),
    None,
  )
}

///|
test "compute_grid Length tracks gap sizes container and places cells" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let c = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_padding(@Taffy.Edges::{
        top: 2.0,
        right: 0.0,
        bottom: 0.0,
        left: 4.0,
      })
      .with_grid_template_columns([
        @Taffy.Dimension::length(40.0),
        @Taffy.Dimension::length(60.0),
      ])
      .with_grid_template_rows([
        @Taffy.Dimension::length(20.0),
        @Taffy.Dimension::length(30.0),
      ]),
      gap: 10.0,
    },
    [a, b, c],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  // cols 40+60 + gap 10 + pad_w 4 = 114; rows 20+30 + gap 10 + pad_h 2 = 62
  assert_eq(out.width, 114.0)
  assert_eq(out.height, 62.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  let lc = tree.unrounded_layout(c)
  assert_eq(la.x, 4.0)
  assert_eq(la.y, 2.0)
  assert_eq(la.width, 40.0)
  assert_eq(la.height, 20.0)
  assert_eq(lb.x, 54.0) // 4 + 40 + gap 10
  assert_eq(lb.y, 2.0)
  assert_eq(lb.width, 60.0)
  assert_eq(lb.height, 20.0)
  assert_eq(lc.x, 4.0)
  assert_eq(lc.y, 32.0) // 2 + 20 + gap 10
  assert_eq(lc.width, 40.0)
  assert_eq(lc.height, 30.0)
}

///|
test "compute_grid Fr tracks gap reduces free space" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_size(width=100.0, height=40.0)
      .with_grid_template_columns([
        @Taffy.Dimension::length(40.0),
        @Taffy.Dimension::fr(1.0),
      ])
      .with_grid_template_rows([@Taffy.Dimension::length(40.0)]),
      gap: 10.0,
    },
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  assert_eq(out.width, 100.0)
  assert_eq(out.height, 40.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  // content 100; fixed 40 + gap 10 → remaining 50 for 1fr
  assert_eq(la.x, 0.0)
  assert_eq(la.width, 40.0)
  assert_eq(lb.x, 50.0) // 40 + gap 10
  assert_eq(lb.width, 50.0)
  assert_eq(lb.height, 40.0)
}

///|
test "compute_grid Percent tracks gap offsets without shrinking % tracks" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_size(width=200.0, height=50.0)
      .with_grid_template_columns([
        @Taffy.Dimension::percent(0.5),
        @Taffy.Dimension::percent(0.5),
      ])
      .with_grid_template_rows([@Taffy.Dimension::length(50.0)]),
      gap: 20.0,
    },
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  assert_eq(out.width, 200.0)
  assert_eq(out.height, 50.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  // % of content 200 → 100 each; gap sits between (may overflow content)
  assert_eq(la.x, 0.0)
  assert_eq(la.width, 100.0)
  assert_eq(lb.x, 120.0) // 100 + gap 20
  assert_eq(lb.width, 100.0)
}

///|
test "grid_align_item_within_area start center end" {
  // area [10, 10+100), size 20, no margins
  assert_eq(
    @Taffy.grid_align_item_within_area(
      10.0,
      100.0,
      @Taffy.Stretch,
      20.0,
      0.0,
      0.0,
    ),
    10.0,
  )
  assert_eq(
    @Taffy.grid_align_item_within_area(
      10.0,
      100.0,
      @Taffy.Center,
      20.0,
      0.0,
      0.0,
    ),
    50.0,
  )
  assert_eq(
    @Taffy.grid_align_item_within_area(
      10.0,
      100.0,
      @Taffy.FlexEnd,
      20.0,
      0.0,
      0.0,
    ),
    90.0,
  )
  // margins eat into free space before centering
  assert_eq(
    @Taffy.grid_align_item_within_area(
      0.0,
      100.0,
      @Taffy.Center,
      20.0,
      10.0,
      10.0,
    ),
    40.0,
  )
}

///|
test "compute_grid Stretch default fills Auto child into cell" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=80.0, height=60.0)
    .with_grid_template_columns([@Taffy.Dimension::length(80.0)])
    .with_grid_template_rows([@Taffy.Dimension::length(60.0)]),
    [a],
  )
  ignore(
    @Taffy.compute_grid_layout(
      tree,
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=800.0, height=600.0),
      ),
    ),
  )
  let la = tree.unrounded_layout(a)
  assert_eq(la.x, 0.0)
  assert_eq(la.y, 0.0)
  assert_eq(la.width, 80.0)
  assert_eq(la.height, 60.0)
}

///|
test "compute_grid align_items and justify_items Center places definite child in cell" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_align_items(@Taffy.Center)
    .with_justify_items(@Taffy.Center)
    .with_size(width=100.0, height=80.0)
    .with_grid_template_columns([@Taffy.Dimension::length(100.0)])
    .with_grid_template_rows([@Taffy.Dimension::length(80.0)]),
    [a],
  )
  ignore(
    @Taffy.compute_grid_layout(
      tree,
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=800.0, height=600.0),
      ),
    ),
  )
  let la = tree.unrounded_layout(a)
  assert_eq(la.width, 20.0)
  assert_eq(la.height, 10.0)
  assert_eq(la.x, 40.0)
  assert_eq(la.y, 35.0)
}

///|
test "compute_grid align_self and justify_self FlexEnd overrides container Stretch" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=30.0, height=20.0)
    .with_align_self(Some(@Taffy.FlexEnd))
    .with_justify_self(Some(@Taffy.FlexEnd)),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_align_items(@Taffy.Stretch)
    .with_size(width=90.0, height=70.0)
    .with_grid_template_columns([@Taffy.Dimension::length(90.0)])
    .with_grid_template_rows([@Taffy.Dimension::length(70.0)]),
    [a],
  )
  ignore(
    @Taffy.compute_grid_layout(
      tree,
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=800.0, height=600.0),
      ),
    ),
  )
  let la = tree.unrounded_layout(a)
  assert_eq(la.width, 30.0)
  assert_eq(la.height, 20.0)
  assert_eq(la.x, 60.0)
  assert_eq(la.y, 50.0)
}

///|
test "compute_grid Stretch with definite size keeps size at start" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=25.0, height=15.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_align_items(@Taffy.Stretch)
    .with_padding(@Taffy.Edges::{
      top: 5.0,
      right: 0.0,
      bottom: 0.0,
      left: 4.0,
    })
    .with_size(width=84.0, height=65.0)
    .with_grid_template_columns([@Taffy.Dimension::length(80.0)])
    .with_grid_template_rows([@Taffy.Dimension::length(60.0)]),
    [a],
  )
  ignore(
    @Taffy.compute_grid_layout(
      tree,
      root,
      @Taffy.LayoutInput::perform_layout(
        @Taffy.SizeSpace::definite(width=800.0, height=600.0),
      ),
    ),
  )
  let la = tree.unrounded_layout(a)
  // Stretch + definite size → start within cell (pad origin)
  assert_eq(la.x, 4.0)
  assert_eq(la.y, 5.0)
  assert_eq(la.width, 25.0)
  assert_eq(la.height, 15.0)
}

///|
test "compute_grid Auto tracks size from item preferred Length" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=30.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=15.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_grid_template_columns([
      @Taffy.Dimension::auto(),
      @Taffy.Dimension::auto(),
    ])
    .with_grid_template_rows([@Taffy.Dimension::auto()]),
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  // col0=30, col1=40; row0=max(10,15)=15
  assert_eq(out.width, 70.0)
  assert_eq(out.height, 15.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  assert_eq(la.x, 0.0)
  assert_eq(la.y, 0.0)
  assert_eq(la.width, 30.0)
  // Stretch + definite size → keep inherent (slice6 ALIGN); row is still 15.
  assert_eq(la.height, 10.0)
  assert_eq(lb.x, 30.0)
  assert_eq(lb.y, 0.0)
  assert_eq(lb.width, 40.0)
  assert_eq(lb.height, 15.0)
}

///|
test "compute_grid Auto column takes max preferred across rows" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=20.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=30.0, height=40.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_grid_template_columns([@Taffy.Dimension::auto()])
    .with_grid_template_rows([
      @Taffy.Dimension::auto(),
      @Taffy.Dimension::auto(),
    ]),
    [a, b],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  // col0=max(10,30)=30; row0=20; row1=40
  assert_eq(out.width, 30.0)
  assert_eq(out.height, 60.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  // Stretch + definite width → keep 10; col track is still max=30.
  assert_eq(la.width, 10.0)
  assert_eq(la.height, 20.0)
  assert_eq(lb.y, 20.0)
  assert_eq(lb.width, 30.0)
  assert_eq(lb.height, 40.0)
}
