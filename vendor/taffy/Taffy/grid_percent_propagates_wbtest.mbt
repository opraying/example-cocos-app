///|
test "grid percent height propagates through nested grid container" {
  let tree = LayoutTree::new()
  let grandchild = tree.new_leaf({
    ..LayoutStyle::css_default(),
    display: Block,
    height: Percent(1.0),
  })
  let item = tree.new_with_children(
    { ..LayoutStyle::css_default(), display: Block, },
    [grandchild],
  )
  let grid = tree.new_with_children(
    {
      ..LayoutStyle::css_default(),
      display: Grid,
      flex_grow: 1.0,
      grid_template_columns: [GridTrackSize::simple(Fr(1.0))],
      grid_template_rows: [GridTrackSize::simple(Fr(1.0))],
    },
    [item],
  )
  let root = tree.new_with_children(
    {
      ..LayoutStyle::css_default(),
      display: Flex,
      flex_direction: Column,
      width: Length(200.0),
      min_height: Length(200.0),
    },
    [grid],
  )
  let _out = tree.compute_layout_with_measure(
    root,
    { width: MaxContent, height: MaxContent, },
    default_leaf_measure,
  )
  let lg = tree.unrounded_layout(grid)
  let li = tree.unrounded_layout(item)
  let lc = tree.unrounded_layout(grandchild)
  assert_eq(li.height, 200.0)
  assert_eq(lg.height, 200.0)
  assert_eq(lc.height, 200.0)
}

///|
test "grid percent items nested moderate" {
  let tree = LayoutTree::new()
  let inner = tree.new_leaf({
    ..LayoutStyle::css_default(),
    display: Block,
    width: Percent(0.45),
    padding: { top: 3.0, right: 3.0, bottom: 3.0, left: 3.0, },
    margin_dim: Some({
      top: Percent(0.05),
      right: Percent(0.05),
      bottom: Percent(0.05),
      left: Percent(0.05),
    }),
  })
  let mid = tree.new_with_children(
    {
      ..LayoutStyle::css_default(),
      display: Grid,
      width: Percent(0.5),
      margin: { top: 5.0, right: 5.0, bottom: 5.0, left: 5.0, },
      padding_dim: Some({
        top: Percent(0.03),
        right: Percent(0.03),
        bottom: Percent(0.03),
        left: Percent(0.03),
      }),
    },
    [inner],
  )
  let root = tree.new_with_children(
    {
      ..LayoutStyle::css_default(),
      display: Grid,
      width: Length(200.0),
      padding: { top: 3.0, right: 3.0, bottom: 3.0, left: 3.0, },
    },
    [mid],
  )
  let _out = tree.compute_layout_with_measure(
    root,
    { width: MaxContent, height: MaxContent, },
    default_leaf_measure,
  )
  let lm = tree.unrounded_layout(mid)
  let li = tree.unrounded_layout(inner)
  assert_eq(lm.width, 97.0)
  assert_true(
    (li.x - 10.078125).abs() < 0.05 && (li.width - 38.40625).abs() < 0.05,
  )
}
