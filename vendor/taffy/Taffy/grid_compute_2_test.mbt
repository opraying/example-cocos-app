///|
test "compute_grid Auto + Length mix and gap" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=25.0, height=12.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=8.0),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_padding(@Taffy.Edges::symmetric(horizontal=2.0, vertical=1.0))
      .with_grid_template_columns([
        @Taffy.Dimension::auto(),
        @Taffy.Dimension::length(20.0),
      ])
      .with_grid_template_rows([@Taffy.Dimension::auto()]),
      gap: 5.0,
    },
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
  // Auto 25 + Length 20 + gap 5 + pad_w 4 = 54; row max(12,8)=12 + pad_h 2 = 14
  assert_eq(out.width, 54.0)
  assert_eq(out.height, 14.0)
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  assert_eq(la.x, 2.0)
  assert_eq(la.y, 1.0)
  assert_eq(la.width, 25.0)
  assert_eq(la.height, 12.0)
  assert_eq(lb.x, 32.0) // 2 + 25 + gap 5
  assert_eq(lb.y, 1.0)
  // Stretch + definite size → keep inherent; Length col is 20, Auto row is 12.
  assert_eq(lb.width, 10.0)
  assert_eq(lb.height, 8.0)
}

///|
test "compute_grid Auto + Fr fills remaining in definite container" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=30.0, height=20.0),
  )
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=100.0, height=40.0)
    .with_grid_template_columns([
      @Taffy.Dimension::auto(),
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
  assert_eq(la.width, 30.0)
  // Stretch + definite height → keep 20; row track is Length 40.
  assert_eq(la.height, 20.0)
  assert_eq(lb.x, 30.0)
  assert_eq(lb.width, 70.0) // remaining after Auto 30
  assert_eq(lb.height, 40.0) // Auto-sized item Stretch-fills Fr/Length cell
}

///|
test "compute_grid Auto track measures leaf without style size" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="abcd"),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_grid_template_columns([@Taffy.Dimension::auto()])
    .with_grid_template_rows([@Taffy.Dimension::auto()]),
    [a],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  // default_leaf_measure: text len 4 × 8 = 32, height 16
  assert_eq(out.width, 32.0)
  assert_eq(out.height, 16.0)
  let la = tree.unrounded_layout(a)
  assert_eq(la.width, 32.0)
  assert_eq(la.height, 16.0)
}

///|
test "compute_grid empty Auto tracks stay zero under MaxContent" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_grid_template_columns([
      @Taffy.Dimension::auto(),
      @Taffy.Dimension::length(10.0),
    ])
    .with_grid_template_rows([@Taffy.Dimension::auto()]),
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
  )
  // Auto empty → 0; Length 10; Auto row empty → 0
  assert_eq(out.width, 10.0)
  assert_eq(out.height, 0.0)
}

///|
test "grid_align_tracks Center FlexEnd SpaceBetween Stretch" {
  // content 100, two tracks 20+20, gap 0 → free 60
  let sizes_c = [20.0, 20.0]
  let off_c = @Taffy.grid_align_tracks(
    sizes_c,
    0.0,
    100.0,
    0.0,
    @Taffy.AlignContent::Center,
  )
  assert_eq(off_c[0], 30.0)
  assert_eq(off_c[1], 50.0)
  assert_eq(sizes_c[0], 20.0)

  let sizes_e = [20.0, 20.0]
  let off_e = @Taffy.grid_align_tracks(
    sizes_e,
    0.0,
    100.0,
    0.0,
    @Taffy.AlignContent::FlexEnd,
  )
  assert_eq(off_e[0], 60.0)
  assert_eq(off_e[1], 80.0)

  let sizes_b = [20.0, 20.0]
  let off_b = @Taffy.grid_align_tracks(
    sizes_b,
    0.0,
    100.0,
    0.0,
    @Taffy.AlignContent::SpaceBetween,
  )
  assert_eq(off_b[0], 0.0)
  assert_eq(off_b[1], 80.0)

  let (off_s, sizes_s) = @Taffy.grid_align_tracks_with_sizes(
    [20.0, 20.0],
    0.0,
    100.0,
    0.0,
    @Taffy.AlignContent::Stretch,
  )
  assert_eq(sizes_s[0], 50.0)
  assert_eq(sizes_s[1], 50.0)
  assert_eq(off_s[0], 0.0)
  assert_eq(off_s[1], 50.0)
}

///|
/// align-content and justify-content Center distribute free space on both axes.
test "compute_grid align_content Center places tracks in free space" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_align_content(@Taffy.AlignContent::Center)
      .with_align_items(@Taffy.FlexStart)
      .with_size(width=100.0, height=80.0)
      .with_grid_template_columns([
        @Taffy.Dimension::length(20.0),
        @Taffy.Dimension::length(20.0),
      ])
      .with_grid_template_rows([@Taffy.Dimension::length(10.0)]),
      justify_content: @Taffy.AlignContent::Center,
    },
    [a, b],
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
  let lb = tree.unrounded_layout(b)
  // cols free 60 → +30; rows free 70 → +35
  assert_eq(la.x, 30.0)
  assert_eq(la.y, 35.0)
  assert_eq(lb.x, 50.0)
  assert_eq(lb.y, 35.0)
}

///|
test "compute_grid justify_content SpaceBetween spreads columns" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=20.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=20.0),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_align_content(@Taffy.AlignContent::SpaceBetween)
      .with_align_items(@Taffy.FlexStart)
      .with_size(width=100.0, height=20.0)
      .with_grid_template_columns([
        @Taffy.Dimension::length(20.0),
        @Taffy.Dimension::length(20.0),
      ])
      .with_grid_template_rows([@Taffy.Dimension::length(20.0)]),
      justify_content: @Taffy.AlignContent::SpaceBetween,
    },
    [a, b],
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
  let lb = tree.unrounded_layout(b)
  assert_eq(la.x, 0.0)
  assert_eq(lb.x, 80.0) // free 60 between the two 20px tracks
  assert_eq(la.y, 0.0)
  assert_eq(lb.y, 0.0)
}

///|
test "compute_grid align_content Stretch grows Auto tracks only (CSS Grid §11.8)" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_align_content(@Taffy.AlignContent::Stretch)
      .with_size(width=100.0, height=40.0)
      .with_grid_template_columns([
        @Taffy.Dimension::auto(),
        @Taffy.Dimension::auto(),
      ])
      .with_grid_template_rows([@Taffy.Dimension::auto()]),
      justify_content: @Taffy.AlignContent::Stretch,
    },
    [a, b],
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
  let lb = tree.unrounded_layout(b)
  // Two auto cols share 100px → 50px each; one auto row stretches to 40px
  assert_eq(la.x, 0.0)
  assert_eq(la.width, 50.0)
  assert_eq(la.height, 40.0)
  assert_eq(lb.x, 50.0)
  assert_eq(lb.width, 50.0)
  assert_eq(lb.height, 40.0)
}

///|
test "compute_grid justify_content SpaceEvenly with gap" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=10.0),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default()
      .with_display(@Taffy.Grid)
      .with_align_content(@Taffy.AlignContent::SpaceEvenly)
      .with_align_items(@Taffy.FlexStart)
      .with_size(width=100.0, height=10.0)
      .with_grid_template_columns([
        @Taffy.Dimension::length(10.0),
        @Taffy.Dimension::length(10.0),
      ])
      .with_grid_template_rows([@Taffy.Dimension::length(10.0)]),
      justify_content: @Taffy.AlignContent::SpaceEvenly,
      gap: 10.0,
    },
    [a, b],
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
  let lb = tree.unrounded_layout(b)
  // used = 10+10+gap10 = 30; free = 70; SpaceEvenly first = 70/3
  // second spacing = gap + 70/3 → x = 70/3 + 10 + 10 + 70/3
  let slot = 70.0 / 3.0
  assert_eq(la.x, slot)
  assert_eq(lb.x, slot + 10.0 + 10.0 + slot)
}

///|
test "grid_minmax Length+Length maximizes to growth limit before fr (§11.6)" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=200.0, height=40.0)
    .with_grid_tracks_columns([
      @Taffy.GridTrackSize::minmax(
        @Taffy.Dimension::length(80.0),
        @Taffy.Dimension::length(150.0),
      ),
      @Taffy.GridTrackSize::fr(1.0),
    ])
    .with_grid_tracks_rows([@Taffy.GridTrackSize::length(40.0)]),
    [a, b],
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
  let lb = tree.unrounded_layout(b)
  // CSS Grid §11.6 maximizes minmax(80,150) to 150px; §11.7 gives remaining 50px to 1fr
  assert_eq(la.x, 0.0)
  assert_eq(la.width, 150.0)
  assert_eq(lb.x, 150.0)
  assert_eq(lb.width, 50.0)
}

///|
test "grid_minmax Length+Length ceil clamps Stretch growth" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=200.0, height=40.0)
    .with_align_content(@Taffy.Stretch)
    .with_grid_tracks_columns([
      @Taffy.GridTrackSize::minmax(
        @Taffy.Dimension::length(50.0),
        @Taffy.Dimension::length(100.0),
      ),
    ])
    .with_grid_tracks_rows([@Taffy.GridTrackSize::length(40.0)]),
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
  // Stretch would grow 50 → 200; ceil clamps to max 100
  assert_eq(la.width, 100.0)
}

///|
test "grid_minmax max floored by min when max < min" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=200.0, height=40.0)
    .with_align_content(@Taffy.FlexStart)
    .with_grid_tracks_columns([
      @Taffy.GridTrackSize::minmax(
        @Taffy.Dimension::length(80.0),
        @Taffy.Dimension::length(40.0),
      ),
    ])
    .with_grid_tracks_rows([@Taffy.GridTrackSize::length(40.0)]),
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
  // CSS: max floored by min → minmax(80, 80); FlexStart keeps base 80
  assert_eq(la.width, 80.0)
}

///|
test "grid_minmax Length+Fr floors then shares free space" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=200.0, height=40.0)
    .with_grid_tracks_columns([
      @Taffy.GridTrackSize::minmax(
        @Taffy.Dimension::length(40.0),
        @Taffy.Dimension::fr(1.0),
      ),
      @Taffy.GridTrackSize::length(60.0),
    ])
    .with_grid_tracks_rows([@Taffy.GridTrackSize::length(40.0)]),
    [a, b],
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
  let lb = tree.unrounded_layout(b)
  // fixed 60 + minmax floor 40 = 100; free 100 → fr grows minmax to 140
  assert_eq(la.width, 140.0)
  assert_eq(lb.x, 140.0)
  assert_eq(lb.width, 60.0)
}

///|
test "grid_minmax Length+Percent resolves max against content box" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.Grid)
    .with_size(width=200.0, height=40.0)
    .with_align_content(@Taffy.Stretch)
    .with_grid_tracks_columns([
      @Taffy.GridTrackSize::minmax(
        @Taffy.Dimension::length(50.0),
        @Taffy.Dimension::percent(0.4),
      ),
    ])
    .with_grid_tracks_rows([@Taffy.GridTrackSize::length(40.0)]),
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
  // max = 40% of 200 = 80; Stretch clamps to 80
  assert_eq(la.width, 80.0)
}

///|
test "grid_clamp_track_sizes enforces minmax floor and ceil" {
  let tracks = [
    @Taffy.GridTrackSize::minmax(
      @Taffy.Dimension::length(30.0),
      @Taffy.Dimension::length(70.0),
    ),
  ]
  let clamped_lo = @Taffy.grid_clamp_track_sizes(tracks, [10.0], Some(200.0))
  assert_eq(clamped_lo[0], 30.0)
  let clamped_hi = @Taffy.grid_clamp_track_sizes(tracks, [90.0], Some(200.0))
  assert_eq(clamped_hi[0], 70.0)
}

///|
test "grid track sizing resolves percent and calc padding_dim, border_dim, and margin_dim" {
  let tree = @Taffy.LayoutTree::new()
  // calc(1) = 10% + 5px, calc(2) = 5% + 2px
  tree.set_calc_resolver(
    Some(fn(id, basis) {
      if id == 1 {
        0.1 * basis + 5.0
      } else if id == 2 {
        0.05 * basis + 2.0
      } else {
        0.0
      }
    }),
  )
  // Item in 200px column, auto row:
  // content-box height=20 + padding_dim top/bottom=10% (20+20) + border_dim top/bottom=calc(2) (12+12) = 84px box
  // margin_dim top/bottom=calc(1) (25+25=50) -> auto row track must be 134px!
  let item = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    box_sizing: @Taffy.ContentBox,
    width: @Taffy.Dimension::length(60.0),
    height: @Taffy.Dimension::length(20.0),
    padding_dim: Some({
      top: @Taffy.Dimension::percent(0.1),
      right: @Taffy.Dimension::length(0.0),
      bottom: @Taffy.Dimension::percent(0.1),
      left: @Taffy.Dimension::length(0.0),
    }),
    border_dim: Some({
      top: @Taffy.Dimension::calc(2),
      right: @Taffy.Dimension::length(0.0),
      bottom: @Taffy.Dimension::calc(2),
      left: @Taffy.Dimension::length(0.0),
    }),
    margin_dim: Some({
      top: @Taffy.Dimension::calc(1),
      right: @Taffy.Dimension::length(0.0),
      bottom: @Taffy.Dimension::calc(1),
      left: @Taffy.Dimension::length(0.0),
    }),
  })
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Grid,
      width: @Taffy.Dimension::length(200.0),
      grid_template_columns: [@Taffy.GridTrackSize::length(200.0)],
      grid_template_rows: [@Taffy.GridTrackSize::auto()],
    },
    [item],
  )
  let out = @Taffy.compute_grid_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    ),
  )
  let li = tree.unrounded_layout(item)
  assert_eq(li.height, 84.0)
  assert_eq(li.y, 25.0)
  assert_eq(out.height, 134.0)
}

///|
test "grid baseline shimming and OOF static position resolve percent and calc margin_dim" {
  let tree = @Taffy.LayoutTree::new()
  // calc(1) = 10% + 10px
  tree.set_calc_resolver(Some(fn(_id, basis) { 0.1 * basis + 10.0 }))
  // Two baseline items in a 200px grid (two 100px columns):
  // item A: height=20, margin-top=calc(1) against inner_w=200 -> 30px -> baseline+mt = 50px
  // item B: height=20, margin-top=0 -> shim = 30px, row height = 50px
  let a = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    height: @Taffy.Dimension::length(20.0),
    align_self: Some(@Taffy.Baseline),
    margin_dim: Some({
      top: @Taffy.Dimension::calc(1),
      right: @Taffy.Dimension::length(0.0),
      bottom: @Taffy.Dimension::length(0.0),
      left: @Taffy.Dimension::length(0.0),
    }),
  })
  let b = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    height: @Taffy.Dimension::length(20.0),
    align_self: Some(@Taffy.Baseline),
  })
  // OOF child with margin-left = 10% (20px) and margin-top = calc(1) (30px)
  let oof = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    position: @Taffy.Absolute,
    width: @Taffy.Dimension::length(10.0),
    height: @Taffy.Dimension::length(10.0),
    margin_dim: Some({
      top: @Taffy.Dimension::calc(1),
      right: @Taffy.Dimension::length(0.0),
      bottom: @Taffy.Dimension::length(0.0),
      left: @Taffy.Dimension::percent(0.1),
    }),
  })
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Grid,
      position: @Taffy.Relative,
      width: @Taffy.Dimension::length(200.0),
      grid_template_columns: [
        @Taffy.GridTrackSize::length(100.0),
        @Taffy.GridTrackSize::length(100.0),
      ],
      grid_template_rows: [@Taffy.GridTrackSize::auto()],
    },
    [a, b, oof],
  )
  let out = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=800.0, height=600.0),
    @Taffy.default_leaf_measure,
  )
  let lb = tree.unrounded_layout(b)
  let lo = tree.unrounded_layout(oof)
  assert_eq(lb.y, 30.0)
  assert_eq(out.height, 50.0)
  assert_eq(lo.x, 20.0)
  assert_eq(lo.y, 30.0)
}

///|
test "grid minmax(auto, calc(...)) clamps intrinsic track growth limit" {
  let tree = @Taffy.LayoutTree::new()
  // calc(1) = 50% - 10px
  tree.set_calc_resolver(Some(fn(_id, basis) { 0.5 * basis - 10.0 }))
  // Indefinite-width grid under MaxContent pass-2: item has min-content=120px, min_width=0.
  // Pass 1 resolves container inner_w = 120px; pass 2 evaluates minmax(auto, calc(50%-10px)) = 50px!
  let item = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    min_width: @Taffy.Dimension::length(0.0),
    height: @Taffy.Dimension::length(20.0),
  })
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      display: @Taffy.Grid,
      grid_template_columns: [
        @Taffy.GridTrackSize::minmax(
          @Taffy.Dimension::auto(),
          @Taffy.Dimension::calc(1),
        ),
      ],
      grid_template_rows: [@Taffy.GridTrackSize::length(20.0)],
    },
    [item],
  )
  ignore(
    @Taffy.compute_grid_layout_with_measure(
      tree,
      root,
      @Taffy.LayoutInput::perform_layout({
        width: @Taffy.AvailableSpace::MaxContent,
        height: @Taffy.AvailableSpace::Definite(200.0),
      }),
      fn(_inp, _id, _ctx, _st) {
        @Taffy.LayoutOutput::new(width=120.0, height=20.0)
      },
    ),
  )
  let li = tree.unrounded_layout(item)
  assert_eq(li.width, 50.0)
}

///|
test "layout_style_is_unstyled matches all writing directions and modes without mutating defaults" {
  let base = @Taffy.LayoutStyle::unstyled_layout()
  assert_true(@Taffy.layout_style_is_unstyled(base))
  assert_true(
    @Taffy.layout_style_is_unstyled({ ..base, writing_direction: @Taffy.Rtl, }),
  )
  assert_true(
    @Taffy.layout_style_is_unstyled({
      ..base,
      writing_direction: @Taffy.Rtl,
      writing_mode: @Taffy.VerticalRl,
    }),
  )
  assert_true(
    @Taffy.layout_style_is_unstyled({ ..base, writing_mode: @Taffy.VerticalLr, }),
  )
  assert_false(
    @Taffy.layout_style_is_unstyled(@Taffy.LayoutStyle::css_default()),
  )
  assert_false(
    @Taffy.layout_style_is_unstyled(base.with_size(width=10.0, height=10.0)),
  )
}
