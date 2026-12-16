///|
/// Bubble column clamping: `min(cap, fraction * row_w)` floored at `min` via
/// pure `LayoutStyle` (`flex_grow: 1`, `max_width: Percent(0.7)`, `min_width: Length(160)`).
fn bubble_inner_width(row_w : Double) -> Double {
  let tree = @Taffy.LayoutTree::new()
  let inner = tree.new_leaf({
    ..@Taffy.LayoutStyle::default(),
    width: @Taffy.Percent(1.0),
    height: @Taffy.Length(16.0),
    max_width: @Taffy.Length(280.0),
  })
  let outer = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      flex_grow: 1.0,
      flex_shrink: 1.0,
      flex_basis: @Taffy.Length(0.0),
      align_items: @Taffy.FlexEnd,
      max_width: @Taffy.Percent(0.7),
      min_width: @Taffy.Length(160.0),
    },
    [inner],
  )
  let row = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      justify_content: @Taffy.FlexEnd,
      width: @Taffy.Length(row_w),
      height: @Taffy.Length(40.0),
    },
    [outer],
  )
  ignore(
    tree.compute_layout_with_measure(
      row,
      @Taffy.SizeSpace::definite(width=row_w, height=40.0),
      @Taffy.default_leaf_measure,
    ),
  )
  tree.unrounded_layout(inner).width
}

///|
test "bubble column clamps max-width, percentage, and min-width" {
  // cap wins: 0.7 * 1000 = 700 > 280
  assert_eq(bubble_inner_width(1000.0), 280.0)
  // fraction wins: 0.7 * 300 = 210
  assert_eq(bubble_inner_width(300.0), 210.0)
  // floor wins: 0.7 * 200 = 140 < 160
  assert_eq(bubble_inner_width(200.0), 160.0)
}

///|
test "max width caps a non-stretching column item" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=400.0, height=20.0),
  )
  let inner = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Column),
      max_width: @Taffy.Dimension::length(280.0),
    },
    [leaf],
  )
  let outer = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Column)
    .with_align_items(@Taffy.FlexEnd)
    .with_size(width=637.0, height=80.0),
    [inner],
  )
  ignore(
    tree.compute_layout_with_measure(
      outer,
      @Taffy.SizeSpace::definite(width=637.0, height=80.0),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_eq(tree.unrounded_layout(inner).width, 280.0)
}
