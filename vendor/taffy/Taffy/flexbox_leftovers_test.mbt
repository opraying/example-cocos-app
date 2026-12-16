///|
/// Leftover flexbox edge cases: indefinite % CB, content-based auto min,
/// wrap MinContent / column no-wrap, baseline lite, wrap-reverse place.

///|
/// Percent width on flex item with indefinite main CB must not resolve against
/// parent available alone — falls back to intrinsic/content size.
test "leftover_percent_indefinite_main_falls_back" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default(),
      width: @Taffy.Percent(0.5),
      height: @Taffy.Length(16.0),
    },
    @Taffy.LeafContext::new(text="abcdefgh"),
  )
  // Root width Auto → known main indefinite; available MaxContent (and a
  // Definite sibling case would still not be a % CB when known is indefinite).
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_flex_direction(@Taffy.Row),
    [child],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MaxContent,
      height: @Taffy.Definite(100.0),
    }),
    @Taffy.default_leaf_measure,
  )
  // "abcdefgh" → 8*8=64 intrinsic; 50% of nothing → content, not 50% of a parent.
  assert_eq(out.width, 64.0)
  assert_eq(tree.unrounded_layout(child).width, 64.0)
}

///|
/// min-width:Auto → content-based minimum prevents shrink below content.
test "leftover_min_width_auto_content_based_minimum" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=40.0, height=10.0)
    .with_shrink(1.0)
    .with_min_width(@Taffy.Dimension::auto()),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=40.0, height=10.0)
    .with_shrink(1.0)
    .with_min_width(@Taffy.Dimension::auto()),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=50.0, height=10.0),
    [a, b],
  )
  let _ = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=50.0, height=10.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Without auto-min, equal shrink → 25 each; with content min 40, stay ≥40.
  assert_eq(tree.unrounded_layout(a).width, 40.0)
  assert_eq(tree.unrounded_layout(b).width, 40.0)
}

///|
test "leftover_wrap_min_content_one_per_line" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let c = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  // Auto main + MinContent available → wrap_limit MinContent → 1 item/line.
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_wrap(@Taffy.Wrap),
    [a, b, c],
  )
  let _ = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout({
      width: @Taffy.MinContent,
      height: @Taffy.Definite(60.0),
    }),
    @Taffy.default_leaf_measure,
  )
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  let lc = tree.unrounded_layout(c)
  // One item per line → stacked on cross axis.
  assert_eq(la.y, 0.0)
  assert_eq(lb.y, 10.0)
  assert_eq(lc.y, 20.0)
  assert_eq(la.x, 0.0)
  assert_eq(lb.x, 0.0)
  assert_eq(lc.x, 0.0)
}

///|
/// Column wrap + definite available height + Auto main → does NOT wrap.
test "leftover_column_wrap_auto_main_no_wrap_on_available" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=30.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=30.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Column)
    .with_wrap(@Taffy.Wrap),
    [a, b],
  )
  let out = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=100.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Single line (no wrap): height = 60, both on same main axis.
  assert_eq(out.height, 60.0)
  assert_eq(tree.unrounded_layout(a).y, 0.0)
  assert_eq(tree.unrounded_layout(b).y, 30.0)
  assert_eq(tree.unrounded_layout(a).x, 0.0)
  assert_eq(tree.unrounded_layout(b).x, 0.0)
}

///|
/// align-items:Baseline with different heights → different y (height-as-baseline
/// aligns bottoms); FlexStart keeps same y.
test "leftover_baseline_offsets_differ_from_flexstart" {
  let tree_b = @Taffy.LayoutTree::new()
  let short_b = tree_b.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let tall_b = tree_b.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=30.0),
  )
  let root_b = tree_b.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_align_items(@Taffy.Baseline)
    .with_size(width=80.0, height=40.0),
    [short_b, tall_b],
  )
  let _ = @Taffy.compute_flexbox_layout(
    tree_b,
    root_b,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  let ys = tree_b.unrounded_layout(short_b).y
  let yt = tree_b.unrounded_layout(tall_b).y
  assert_eq(yt, 0.0)
  assert_eq(ys, 20.0) // max_baseline(30) - baseline(10)

  let tree_s = @Taffy.LayoutTree::new()
  let short_s = tree_s.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let tall_s = tree_s.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=30.0),
  )
  let root_s = tree_s.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_align_items(@Taffy.FlexStart)
    .with_size(width=80.0, height=40.0),
    [short_s, tall_s],
  )
  let _ = @Taffy.compute_flexbox_layout(
    tree_s,
    root_s,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree_s.unrounded_layout(short_s).y, 0.0)
  assert_eq(tree_s.unrounded_layout(tall_s).y, 0.0)
}

///|
/// WrapReverse: second collected line visually above the first (smaller y).
test "leftover_wrap_reverse_places_second_line_above" {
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
    .with_wrap(@Taffy.WrapReverse)
    .with_align_content(@Taffy.AlignContent::FlexStart)
    .with_size(width=80.0, height=40.0),
    [a, b, c],
  )
  let _ = @Taffy.compute_flexbox_layout(
    tree,
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=80.0, height=40.0),
    ),
    @Taffy.default_leaf_measure,
  )
  // Lines: [a,b] then [c]. WrapReverse places [c] first visually → smaller y.
  let ya = tree.unrounded_layout(a).y
  let yc = tree.unrounded_layout(c).y
  assert_eq(yc < ya, true)
}
