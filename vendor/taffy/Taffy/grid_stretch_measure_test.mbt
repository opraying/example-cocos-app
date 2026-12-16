///|
test "grid_row_height_measures_stretched_item_with_aspect_square_and_flex_wrap" {
  let tree = @Taffy.LayoutTree::new()
  // Case 1: 2-column grid (200px total -> 100px per col) with a flex-col item
  // containing a w-full aspect-square child + a 20px label.
  let sq = tree.new_leaf({
    ..@Taffy.LayoutStyle::default(),
    width: @Taffy.Percent(1.0),
    aspect_ratio: Some(1.0),
  })
  let lbl = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=20.0),
  )
  let col_item = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Column),
    [sq, lbl],
  )
  let grid1 = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default(),
      display: @Taffy.Grid,
      width: @Taffy.Length(200.0),
    }.with_grid_tracks_columns([
      @Taffy.GridTrackSize::fr(1.0),
      @Taffy.GridTrackSize::fr(1.0),
    ]),
    [col_item],
  )
  let out1 = @Taffy.compute_grid_layout(
    tree,
    grid1,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=400.0),
    ),
  )
  assert_true(out1.height >= 120.0)
  assert_true(tree.unrounded_layout(col_item).height >= 120.0)

  // Case 2: 2-column grid (200px -> 100px col) with a flex-col item
  // containing a flex-row flex-wrap container of 3 x (60x30) chips -> wraps to 3 lines (90px).
  let chips : Array[@Taffy.NodeId] = []
  for _ in 0..<3 {
    chips.push(
      tree.new_leaf(
        @Taffy.LayoutStyle::default().with_size(width=60.0, height=30.0),
      ),
    )
  }
  let wrap_row = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default(),
      display: @Taffy.Flex,
      flex_direction: @Taffy.Row,
      flex_wrap: @Taffy.Wrap,
    },
    chips,
  )
  let col_wrap = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Column),
    [wrap_row],
  )
  let grid2 = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default(),
      display: @Taffy.Grid,
      width: @Taffy.Length(200.0),
    }.with_grid_tracks_columns([
      @Taffy.GridTrackSize::fr(1.0),
      @Taffy.GridTrackSize::fr(1.0),
    ]),
    [col_wrap],
  )
  let out2 = @Taffy.compute_grid_layout(
    tree,
    grid2,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=400.0),
    ),
  )
  assert_true(out2.height >= 90.0)
  assert_true(tree.unrounded_layout(col_wrap).height >= 90.0)
}
