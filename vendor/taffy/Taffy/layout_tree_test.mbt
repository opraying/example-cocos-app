///|
test "layout_tree new_leaf and new_with_children" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(@Taffy.LayoutStyle::default())
  let b = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="hi"),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=100.0, height=40.0),
    [a, b],
  )
  assert_eq(tree.children(root).length(), 2)
  assert_eq(tree.parent(a), Some(root))
  assert_eq(tree.parent(b), Some(root))
  assert_eq(tree.dirty(root), true)
  assert_eq(tree.stale(root), true)
}

///|
test "layout_tree mark_dirty walks to root" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf(@Taffy.LayoutStyle::default())
  let mid = tree.new_with_children(@Taffy.LayoutStyle::default(), [leaf])
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=200.0),
    [mid],
  )
  // Simulate a prior layout by storing a cache entry on root/mid.
  tree.cache_store(
    root,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=200.0),
    ),
    @Taffy.LayoutOutput::new(width=200.0, height=200.0),
  )
  tree.cache_store(
    mid,
    @Taffy.LayoutInput::perform_layout(
      @Taffy.SizeSpace::definite(width=200.0, height=200.0),
    ),
    @Taffy.LayoutOutput::new(width=200.0, height=100.0),
  )
  assert_eq(tree.dirty(root), false)
  tree.mark_dirty(leaf)
  assert_eq(tree.dirty(leaf), true)
  assert_eq(tree.dirty(mid), true)
  assert_eq(tree.dirty(root), true)
  assert_eq(tree.stale(root), true)
}

///|
test "layout_tree add remove set_children" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=10.0, height=10.0),
  )
  let c0 = tree.new_leaf(@Taffy.LayoutStyle::default())
  let c1 = tree.new_leaf(@Taffy.LayoutStyle::default())
  let c2 = tree.new_leaf(@Taffy.LayoutStyle::default())
  tree.add_child(root, c0)
  tree.insert_child_at_index(root, 0, c1)
  assert_eq(tree.children(root), [c1, c0])
  tree.set_children(root, [c0, c2])
  assert_eq(tree.children(root), [c0, c2])
  assert_eq(tree.parent(c1), None)
  tree.remove_child(root, c0)
  assert_eq(tree.children(root), [c2])
  tree.remove(c2)
  assert_eq(tree.children(root).length(), 0)
}

///|
test "layout_tree holder laid_out through" {
  let tree = @Taffy.LayoutTree::new()
  let inner = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=20.0),
  )
  let holder = tree.new_with_children(@Taffy.LayoutStyle::unstyled_layout(), [
    inner,
  ])
  tree.set_holder(holder)
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=100.0, height=20.0),
    [holder],
  )
  assert_eq(tree.is_holder(holder), true)
  assert_eq(tree.laid_out(holder), inner)
  assert_eq(tree.get_child_id(root, 0), inner)
}

///|
test "layout_tree leaf compute_layout_with_measure" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="abcd"),
  )
  let out = tree.compute_layout_with_measure(
    leaf,
    @Taffy.SizeSpace::definite(width=100.0, height=40.0),
    @Taffy.default_leaf_measure,
  )
  // 4 chars × 8pt, height 16
  assert_eq(out.width, 32.0)
  assert_eq(out.height, 16.0)
  let box_ = tree.unrounded_layout(leaf)
  assert_eq(box_.width, 32.0)
  assert_eq(box_.height, 16.0)
  tree.emitted(leaf)
  assert_eq(tree.stale(leaf), false)
}

///|
test "layout_tree measures_as_before" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="x"),
  )
  let _ = tree.compute_layout_with_measure(
    leaf,
    @Taffy.SizeSpace::definite(width=50.0, height=20.0),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.measures_as_before(leaf, @Taffy.default_leaf_measure), true)
  tree.set_node_context(leaf, Some(@Taffy.LeafContext::new(text="xyz")))
  // context change dirties; measured history cleared with cache
  assert_eq(tree.dirty(leaf), true)
}

///|
/// L17/L7: fixed flex item is a boundary; dirty+relayout with same output
/// restores parent-relative x/y and does not dirty the parent.
test "relayout_boundaries_keeps_parent_when_size_stands" {
  let tree = @Taffy.LayoutTree::new()
  let left = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=40.0, height=20.0)
    .with_shrink(0.0),
  )
  tree.set_tag(left, 11U)
  let right = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=40.0, height=20.0)
    .with_shrink(0.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=100.0, height=20.0),
    [left, right],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=100.0, height=20.0),
    @Taffy.default_leaf_measure,
  )
  let before = tree.unrounded_layout(left)
  assert_eq(before.x, 0.0)
  assert_eq(before.width, 40.0)
  // Clear only the leaf cache as a content tweak that still measures the same.
  tree.mark_dirty(left)
  assert_eq(tree.dirty_boundary_count(), 1)
  let tags = tree.relayout_boundaries(@Taffy.default_leaf_measure)
  assert_eq(tags, [11U])
  assert_eq(tree.dirty(root), false)
  let after = tree.unrounded_layout(left)
  assert_eq(after.x, before.x)
  assert_eq(after.y, before.y)
  assert_eq(after.width, before.width)
  assert_eq(after.height, before.height)
}

///|
/// L7: insert a third flex sibling then remeasure — widths shrink (constraints
/// propagate). Uses LayoutTree dirty + full root compute (viewport/edit path).
test "inserted_sibling_flex_reflow_shrinks_widths" {
  let tree = @Taffy.LayoutTree::new()
  let left = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=80.0, height=10.0)
    .with_shrink(1.0),
  )
  let right = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=80.0, height=10.0)
    .with_shrink(1.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=100.0, height=20.0),
    [left, right],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=100.0, height=20.0),
    @Taffy.default_leaf_measure,
  )
  let w0 = tree.unrounded_layout(left).width
  assert_eq(w0, 50.0)
  let third = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=80.0, height=17.0)
    .with_shrink(1.0),
  )
  tree.add_child(root, third)
  tree.mark_dirty(root)
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=100.0, height=20.0),
    @Taffy.default_leaf_measure,
  )
  let w1 = tree.unrounded_layout(left).width
  // Three equal shrinkers in 100 → ~33.3 each (was 50 with two).
  assert_eq(w1 < 50.0, true)
  assert_eq(tree.unrounded_layout(third).height, 17.0)
}

///|
/// L7: viewport-style available resize reflows flex children.
test "viewport_resize_reflow_flex_row" {
  let tree = @Taffy.LayoutTree::new()
  let a = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=80.0, height=10.0)
    .with_shrink(1.0),
  )
  let b = tree.new_leaf(
    @Taffy.LayoutStyle::default()
    .with_size(width=80.0, height=10.0)
    .with_shrink(1.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=100.0, height=10.0),
    [a, b],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=100.0, height=10.0),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(a).width, 50.0)
  tree.mark_dirty(root)
  // Parent style width 100% of viewport → restyle to new definite via known avail:
  // recreate input with wider viewport; style still 100pts so children stay 50
  // unless we update style width. Mimic viewport % by setting style size.
  tree.set_style(
    root,
    @Taffy.LayoutStyle::default()
    .with_flex_direction(@Taffy.Row)
    .with_size(width=160.0, height=10.0),
  )
  tree.mark_dirty(root)
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=160.0, height=10.0),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(a).width, 80.0)
  assert_eq(tree.unrounded_layout(b).width, 80.0)
}

///|
/// L17/hidden: DisplayNone root zeros self + descendants (taffy hidden_layout_should_hide_recursively).
test "hidden_layout_zeros_descendants" {
  let tree = @Taffy.LayoutTree::new()
  let g00 = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=50.0, height=50.0),
  )
  let g01 = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=50.0, height=50.0),
  )
  let child0 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=50.0, height=50.0),
    [g00, g01],
  )
  let g02 = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=50.0, height=50.0),
  )
  let child1 = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=50.0, height=50.0),
    [g02],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default()
    .with_display(@Taffy.DisplayNone)
    .with_size(width=50.0, height=50.0),
    [child0, child1],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=50.0, height=50.0),
    @Taffy.default_leaf_measure,
  )
  let nodes = [root, child0, child1, g00, g01, g02]
  let mut i = 0
  while i < nodes.length() {
    let lay = tree.unrounded_layout(nodes[i])
    assert_eq(lay.width, 0.0)
    assert_eq(lay.height, 0.0)
    assert_eq(lay.x, 0.0)
    assert_eq(lay.y, 0.0)
    i = i + 1
  }
}

///|
/// PerformHiddenLayout run mode also zeros the subtree.
test "perform_hidden_layout_run_mode_zeros" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=20.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=40.0, height=20.0),
    [leaf],
  )
  // Seed a non-zero box then hide.
  tree.set_unrounded_layout(root, {
    ..@Taffy.LayoutBox::new(),
    x: 3.0,
    y: 4.0,
    width: 40.0,
    height: 20.0,
  })
  tree.set_unrounded_layout(leaf, {
    ..@Taffy.LayoutBox::new(),
    x: 1.0,
    y: 2.0,
    width: 40.0,
    height: 20.0,
  })
  let out = tree.compute_child_layout(
    root,
    @Taffy.LayoutInput::hidden(),
    @Taffy.default_leaf_measure,
  )
  assert_eq(out, @Taffy.LayoutOutput::hidden())
  assert_eq(tree.unrounded_layout(root).width, 0.0)
  assert_eq(tree.unrounded_layout(leaf).width, 0.0)
}

///|
test "absolute box placed by insets is a relayout boundary" {
  let tree = @Taffy.LayoutTree::new()
  let abs_child = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="hello"),
  )
  let abs_box = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default().with_size(width=80.0, height=40.0),
      position: @Taffy.Absolute,
      inset: {
        top: @Taffy.Dimension::length(10.0),
        right: @Taffy.Dimension::auto(),
        bottom: @Taffy.Dimension::auto(),
        left: @Taffy.Dimension::length(20.0),
      },
      overflow_x: @Taffy.Hidden,
      overflow_y: @Taffy.Hidden,
    },
    [abs_child],
  )
  tree.set_tag(abs_box, 77U)
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=200.0),
    [abs_box],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=200.0),
    @Taffy.default_leaf_measure,
  )
  tree.reset_compute_count()
  tree.mark_dirty(abs_child)
  assert_eq(tree.dirty_boundary_count(), 1)
  assert_eq(tree.dirty(root), false)
  let tags = tree.relayout_boundaries(@Taffy.default_leaf_measure)
  assert_eq(tags, [77U])
  assert_eq(tree.dirty(root), false)
  assert_true(tree.compute_count() <= 3)
}

///|
test "mark_content_dirty skips relayout when leaf measures as before" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="abcd"),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=100.0),
    [leaf],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  // Same 4-char width -> measures_as_before is true, root stays clean.
  tree.update_context_only(leaf, Some(@Taffy.LeafContext::new(text="wxyz")))
  assert_false(tree.mark_content_dirty(leaf, @Taffy.default_leaf_measure))
  assert_false(tree.dirty(root))
  assert_true(tree.stale(leaf))

  // Longer text -> measures differently, dirties leaf and root.
  tree.update_context_only(
    leaf,
    Some(@Taffy.LeafContext::new(text="longer text")),
  )
  assert_true(tree.mark_content_dirty(leaf, @Taffy.default_leaf_measure))
  assert_true(tree.dirty(root))
}

///|
test "set_style no-op preserves cache and ComputeSize does not clobber unrounded" {
  let tree = @Taffy.LayoutTree::new()
  let leaf_style = @Taffy.LayoutStyle::default().with_size(
    width=60.0,
    height=20.0,
  )
  let leaf = tree.new_leaf(leaf_style)
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=100.0),
    [leaf],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  tree.emitted(root)
  tree.emitted(leaf)
  // Re-setting identical style is a no-op (keeps root/leaf clean and unstale).
  tree.set_style(leaf, leaf_style)
  assert_false(tree.dirty(root))
  assert_false(tree.dirty(leaf))
  assert_false(tree.stale(root))
  assert_false(tree.stale(leaf))

  // ComputeSize probe does not overwrite placed unrounded coordinates.
  let box_before = tree.unrounded_layout(leaf)
  let _ = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size(
      @Taffy.SizeSpace::definite(width=100.0, height=50.0),
    ),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(leaf), box_before)
}

///|
test "monotonic_text_width_hit and leaf measure interval caching" {
  // Pure predicate checks
  assert_true(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.Definite(400.0),
      next_constraint=@Taffy.Definite(250.0),
    ),
  )
  assert_true(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.Definite(400.0),
      next_constraint=@Taffy.Definite(80.0),
    ),
  )
  assert_true(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.Definite(400.0),
      next_constraint=@Taffy.Definite(400.0),
    ),
  )
  assert_false(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.Definite(400.0),
      next_constraint=@Taffy.Definite(79.9),
    ),
  )
  assert_false(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.Definite(400.0),
      next_constraint=@Taffy.Definite(400.1),
    ),
  )
  assert_true(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.MaxContent,
      next_constraint=@Taffy.Definite(1200.0),
    ),
  )
  assert_false(
    @Taffy.monotonic_text_width_hit(
      measured_width=80.0,
      constraint_width=@Taffy.MaxContent,
      next_constraint=@Taffy.Definite(50.0),
    ),
  )
  assert_false(
    @Taffy.monotonic_text_width_hit(
      measured_width=0.0 / 0.0,
      constraint_width=@Taffy.MaxContent,
      next_constraint=@Taffy.Definite(100.0),
    ),
  )

  // Integration with LayoutTree::compute_child_layout on a greedy-wrap text leaf
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="0123456789"),
  )
  let calls = Ref(0)
  let greedy_measure = fn(
    input : @Taffy.LayoutInput,
    _node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    calls.val = calls.val + 1
    let nat_w = 80.0
    match input.available.width {
      @Taffy.Definite(avail_w) if avail_w < nat_w =>
        @Taffy.LayoutOutput::new(width=avail_w, height=40.0)
      _ => @Taffy.LayoutOutput::new(width=nat_w, height=20.0)
    }
  }

  let r1 = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(400.0),
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(r1.width, 80.0)
  assert_eq(r1.height, 20.0)
  assert_eq(calls.val, 1)

  // Monotonic interval hit: 80 <= 250 <= 400 (unconstrained height) -> 0 new calls
  let r2 = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(250.0),
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(r2.width, 80.0)
  assert_eq(r2.height, 20.0)
  assert_eq(calls.val, 1)

  // Lower boundary hit: 80 <= 80 <= 400 -> 0 new calls
  let r3 = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(80.0),
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(r3.width, 80.0)
  assert_eq(calls.val, 1)

  // Narrower than measured_width (50 < 80) -> miss, wraps to height 40
  let r4 = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(50.0),
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(r4.width, 50.0)
  assert_eq(r4.height, 40.0)
  assert_eq(calls.val, 2)

  // Wider than constraint_width (500 > 400) -> miss
  let r5 = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(500.0),
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(r5.width, 80.0)
  assert_eq(calls.val, 3)

  // Non-constraining definite height (100.0 >= measured 20.0) reuses the cached measurement
  let r5b = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(300.0),
      height: @Taffy.Definite(100.0),
    }),
    greedy_measure,
  )
  assert_eq(r5b.width, 80.0)
  assert_eq(r5b.height, 20.0)
  assert_eq(calls.val, 3)

  // Genuinely constraining height (10.0 < measured 20.0) MUST miss and re-measure
  let _ = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(300.0),
      height: @Taffy.Definite(10.0),
    }),
    greedy_measure,
  )
  assert_eq(calls.val, 4)

  // MaxContent measurement covers any Definite(next_w >= measured_width)
  let _ = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(calls.val, 5)
  let r6 = tree.compute_child_layout(
    leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(999.0),
      height: @Taffy.MaxContent,
    }),
    greedy_measure,
  )
  assert_eq(r6.width, 80.0)
  assert_eq(calls.val, 5)
}

///|
test "text relayout-boundary backoff skips 3 probes after a miss" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="a"),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=100.0),
    [leaf],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  assert_eq(tree.boundary_backoff(leaf), 0)

  let probe_calls = Ref(0)
  let counting_measure = fn(
    input : @Taffy.LayoutInput,
    node : @Taffy.NodeId,
    ctx : @Taffy.LeafContext?,
    style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    probe_calls.val = probe_calls.val + 1
    @Taffy.default_leaf_measure(input, node, ctx, style)
  }

  // Miss: text grew ("a" -> "ab"), arms TEXT_BOUNDARY_BACKOFF (3)
  tree.update_context_only(leaf, Some(@Taffy.LeafContext::new(text="ab")))
  assert_true(tree.mark_content_dirty(leaf, counting_measure))
  assert_true(probe_calls.val > 0)
  assert_eq(tree.boundary_backoff(leaf), @Taffy.TEXT_BOUNDARY_BACKOFF)

  // Next 3 ticks skip speculative measure probe completely while decrementing backoff
  let calls_after_miss = probe_calls.val
  for expected_left in [2, 1, 0] {
    let _ = tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=200.0, height=100.0),
      @Taffy.default_leaf_measure,
    )
    tree.update_context_only(leaf, Some(@Taffy.LeafContext::new(text="ab")))
    assert_true(tree.mark_content_dirty(leaf, counting_measure))
    assert_eq(probe_calls.val, calls_after_miss)
    assert_eq(tree.boundary_backoff(leaf), expected_left)
  }

  // Backoff exhausted: next tick probes again and succeeds without dirtying root
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    @Taffy.default_leaf_measure,
  )
  tree.update_context_only(leaf, Some(@Taffy.LeafContext::new(text="cd")))
  assert_false(tree.mark_content_dirty(leaf, counting_measure))
  assert_true(probe_calls.val > calls_after_miss)
  assert_false(tree.dirty(root))
  assert_eq(tree.boundary_backoff(leaf), 0)

  // Regression: when `leaf` itself satisfies `is_boundary(leaf)` (e.g. definite-sized
  // non-shrinking flex leaf), `mark_content_dirty` must NOT double-decrement backoff.
  let b_tree = @Taffy.LayoutTree::new()
  let b_leaf = b_tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::default().with_size(width=80.0, height=20.0),
      flex_shrink: 0.0,
    },
    @Taffy.LeafContext::new(text="a"),
  )
  let b_root = b_tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=100.0),
    [b_leaf],
  )
  let b_calls = Ref(0)
  let b_measure = fn(
    _input : @Taffy.LayoutInput,
    _node : @Taffy.NodeId,
    ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    b_calls.val = b_calls.val + 1
    let n = match ctx {
      Some(c) => c.text.length().to_double()
      None => 0.0
    }
    @Taffy.LayoutOutput::new(width=n * 8.0, height=20.0)
  }
  let _ = b_tree.compute_layout_with_measure(
    b_root,
    @Taffy.SizeSpace::definite(width=200.0, height=100.0),
    b_measure,
  )
  b_tree.update_context_only(b_leaf, Some(@Taffy.LeafContext::new(text="ab")))
  assert_true(b_tree.mark_content_dirty(b_leaf, b_measure))
  // Must stay at 3 (not double-decremented to 2 by mark_dirty)
  assert_eq(b_tree.boundary_backoff(b_leaf), @Taffy.TEXT_BOUNDARY_BACKOFF)
  let calls_after = b_calls.val
  for expected_left in [2, 1, 0] {
    assert_true(b_tree.mark_content_dirty(b_leaf, b_measure))
    assert_eq(b_calls.val, calls_after)
    assert_eq(b_tree.boundary_backoff(b_leaf), expected_left)
  }
}

///|
test "B-P0-01: compute_layout_with_measure drains dirty_boundaries automatically and keeps fast path" {
  let tree = @Taffy.LayoutTree::new()
  let c = tree.new_leaf(@Taffy.LayoutStyle::fixed(50.0, 20.0))
  let b = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(100.0),
      flex_shrink: 0.0,
      overflow_x: @Taffy.LayoutOverflow::Hidden,
      overflow_y: @Taffy.LayoutOverflow::Hidden,
    },
    [c],
  )
  tree.set_tag(b, 42U)
  let p = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(300.0),
    },
    [b],
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(400.0),
    },
    [p],
  )
  let vp = @Taffy.SizeSpace::definite(width=400.0, height=400.0)
  let _ = tree.compute_layout_with_measure(
    root, vp, @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(c).width, 50.0)
  assert_eq(tree.unrounded_layout(c).height, 20.0)

  // Mutate child C inside fixed boundary B.
  tree.reset_compute_count()
  tree.set_style(c, @Taffy.LayoutStyle::fixed(120.0, 40.0))
  assert_eq(tree.dirty_boundary_count(), 1)
  assert_false(tree.dirty(p))
  assert_false(tree.dirty(root))

  // Calling compute_layout_with_measure directly must update C and keep root/P clean.
  let _ = tree.compute_layout_with_measure(
    root, vp, @Taffy.default_leaf_measure,
  )
  assert_eq(tree.unrounded_layout(c).width, 120.0)
  assert_eq(tree.unrounded_layout(c).height, 40.0)
  assert_eq(tree.dirty_boundary_count(), 0)
  assert_false(tree.dirty(p))
  assert_false(tree.dirty(root))
  // Only B and C were recomputed (2 computes, not full 4-node root traversal).
  assert_true(tree.compute_count() <= 2)

  // Explicit relayout_boundaries afterwards is idempotent.
  assert_eq(tree.relayout_boundaries(@Taffy.default_leaf_measure), [])

  // Multi-root isolation: dirty boundary in root2 stays pending when root1 lays out.
  let c2 = tree.new_leaf(@Taffy.LayoutStyle::fixed(30.0, 10.0))
  let b2 = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(80.0),
      flex_shrink: 0.0,
      overflow_x: @Taffy.LayoutOverflow::Hidden,
      overflow_y: @Taffy.LayoutOverflow::Hidden,
    },
    [c2],
  )
  tree.set_tag(b2, 99U)
  let root2 = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(200.0),
    },
    [b2],
  )
  let vp2 = @Taffy.SizeSpace::definite(width=200.0, height=200.0)
  let _ = tree.compute_layout_with_measure(
    root2, vp2, @Taffy.default_leaf_measure,
  )
  tree.set_style(c2, @Taffy.LayoutStyle::fixed(70.0, 25.0))
  assert_eq(tree.dirty_boundary_count(), 1)
  // Layout root1 must not consume root2's dirty boundary.
  let _ = tree.compute_layout_with_measure(
    root, vp, @Taffy.default_leaf_measure,
  )
  assert_eq(tree.dirty_boundary_count(), 1)
  // Layout root2 drains b2 and updates c2.
  let _ = tree.compute_layout_with_measure(
    root2, vp2, @Taffy.default_leaf_measure,
  )
  assert_eq(tree.dirty_boundary_count(), 0)
  assert_eq(tree.unrounded_layout(c2).width, 70.0)
  assert_eq(tree.unrounded_layout(c2).height, 25.0)
}

///|
test "B-P1-03: definite-height monotonic text cache, MEASURED=8 ring eviction, Yoga exact reuse, and baseline preservation" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="Hello monotonic"),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      align_items: @Taffy.AlignItems::FlexStart,
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(600.0),
    },
    [leaf],
  )
  let mut total_calls = 0
  let mut base_calls = 0
  let measure = fn(
    input : @Taffy.LayoutInput,
    _node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    total_calls += 1
    if input.known_width is None && input.known_height is None {
      base_calls += 1
    }
    @Taffy.LayoutOutput::with_baseline(width=120.0, height=16.0, Some(12.5))
  }
  for w in [400.0, 380.0, 360.0, 340.0, 320.0, 300.0, 280.0, 260.0, 240.0] {
    tree.set_style(root, { ..tree.style(root), width: @Taffy.Length(w), })
    let out = tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=w, height=600.0),
      measure,
    )
    assert_eq(tree.unrounded_layout(leaf).width, 120.0)
    assert_eq(tree.unrounded_layout(leaf).height, 16.0)
    assert_eq(out.first_baseline, Some(12.5))
  }
  // Across 9 shrinking widths under definite height=600: only 1 single leaf measure!
  assert_eq(base_calls, 1)
  assert_eq(total_calls, 1)

  // Ring-buffer eviction past MEASURED=8 must NOT wipe n.measured to None.
  let ring_tree = @Taffy.LayoutTree::new()
  let ring_leaf = ring_tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="wrapping paragraph"),
  )
  let mut ring_calls = 0
  let wrap_measure = fn(
    input : @Taffy.LayoutInput,
    _node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    ring_calls += 1
    let nat = 200.0
    match input.available.width {
      @Taffy.Definite(aw) if aw < nat =>
        @Taffy.LayoutOutput::with_baseline(width=aw, height=40.0, Some(14.0))
      _ =>
        @Taffy.LayoutOutput::with_baseline(width=nat, height=20.0, Some(14.0))
    }
  }
  // Force 12 distinct cache misses (exceeds MEASURED=8) by widening across the wrap boundary.
  for i in 0..<12 {
    let w = 60.0 + i.to_double() * 10.0
    let _ = ring_tree.compute_child_layout(
      ring_leaf,
      @Taffy.LayoutInput::compute_size({
        width: @Taffy.Definite(w),
        height: @Taffy.Definite(300.0),
      }),
      wrap_measure,
    )
  }
  assert_eq(ring_calls, 12)
  // Now probe exact match against the most recent recorded width (170.0) in PerformLayout
  // and exact known_width/known_height reuse — must hit ring buffer with 0 new calls!
  let hit1 = ring_tree.compute_child_layout(
    ring_leaf,
    @Taffy.LayoutInput::perform_layout_known(
      @Taffy.SizeSpace::definite(width=170.0, height=40.0),
      Some(170.0),
      Some(40.0),
    ),
    wrap_measure,
  )
  assert_eq(hit1.width, 170.0)
  assert_eq(hit1.height, 40.0)
  assert_eq(hit1.first_baseline, Some(14.0))
  assert_eq(ring_calls, 12)

  // Parent-size % guard: leaf with min_width: Percent(0.5) must NOT falsely reuse when parent_width changes.
  let pct_tree = @Taffy.LayoutTree::new()
  let pct_leaf = pct_tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::default(), min_width: @Taffy.Percent(0.5), },
    @Taffy.LeafContext::new(text="hi"),
  )
  let mut pct_calls = 0
  let pct_measure = fn(
    input : @Taffy.LayoutInput,
    _node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    pct_calls += 1
    let pw = match input.parent_width {
      Some(_) => input.parent_width
      None => @Taffy.flex_available_definite(input.available.width)
    }
    let mw = @Taffy.flex_resolve_dimension(style.min_width, pw).unwrap_or(0.0)
    @Taffy.LayoutOutput::new(width=mw.max(40.0), height=16.0)
  }
  let p1 = pct_tree.compute_child_layout(
    pct_leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(400.0),
      height: @Taffy.Definite(600.0),
    }).with_parent_size(Some(400.0), Some(600.0)),
    pct_measure,
  )
  assert_eq(p1.width, 200.0)
  assert_eq(pct_calls, 1)
  let p2 = pct_tree.compute_child_layout(
    pct_leaf,
    @Taffy.LayoutInput::compute_size({
      width: @Taffy.Definite(300.0),
      height: @Taffy.Definite(600.0),
    }).with_parent_size(Some(300.0), Some(600.0)),
    pct_measure,
  )
  assert_eq(p2.width, 150.0)
  assert_eq(pct_calls, 2)
}

///|
/// Builds root(column, width `w`) > [panel(fixed 300×200, no shrink) > 5 rows,
/// sibling]; `panel_style` customises the panel.
fn fixed_panel_tree(
  panel_style : @Taffy.LayoutStyle,
) -> (@Taffy.LayoutTree, @Taffy.NodeId, @Taffy.NodeId, Array[@Taffy.NodeId]) {
  let tree = @Taffy.LayoutTree::new()
  let rows : Array[@Taffy.NodeId] = []
  for _ in 0..<5 {
    let cells : Array[@Taffy.NodeId] = []
    for _ in 0..<3 {
      cells.push(tree.new_leaf(@Taffy.LayoutStyle::fixed(40.0, 20.0)))
    }
    rows.push(tree.new_with_children(@Taffy.LayoutStyle::flex_row(), cells[:]))
  }
  let panel = tree.new_with_children(panel_style, rows[:])
  let sibling = tree.new_leaf(@Taffy.LayoutStyle::fixed(50.0, 10.0))
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::flex_column().with_size(width=800.0, height=600.0),
    [panel, sibling],
  )
  (tree, root, panel, rows)
}

///|
fn relayout_at_width(
  tree : @Taffy.LayoutTree,
  root : @Taffy.NodeId,
  w : Double,
) -> Unit {
  tree.set_style(
    root,
    @Taffy.LayoutStyle::flex_column().with_size(width=w, height=600.0),
  )
  tree.reset_compute_count()
  ignore(
    tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=w, height=600.0),
      @Taffy.default_leaf_measure,
    ),
  )
}

///|
test "outside resize does not re-lay out a fixed-size container's subtree" {
  let panel_style = @Taffy.LayoutStyle::flex_column()
    .with_size(width=300.0, height=200.0)
    .with_shrink(0.0)
  let (tree, root, panel, rows) = fixed_panel_tree(panel_style)
  relayout_at_width(tree, root, 800.0)
  let before = rows.map(fn(r) { tree.unrounded_layout(r) })
  relayout_at_width(tree, root, 801.0)
  // Only the root and the sibling leaf (whose key keeps the parent size for
  // the measure function) are laid out again: the panel's size and style do
  // not depend on the root's size, so its whole subtree is a cache hit.
  assert_eq(tree.compute_count(), 2)
  assert_eq(tree.unrounded_layout(panel).width, 300.0)
  for i, r in rows {
    assert_eq(tree.unrounded_layout(r), before[i])
  }
  // Same frames as a tree laid out from scratch at the new width.
  let (fresh, froot, fpanel, frows) = fixed_panel_tree(panel_style)
  relayout_at_width(fresh, froot, 801.0)
  assert_eq(tree.unrounded_layout(panel), fresh.unrounded_layout(fpanel))
  for i, r in rows {
    assert_eq(tree.unrounded_layout(r), fresh.unrounded_layout(frows[i]))
  }
}

///|
test "outside resize re-lays out a container with parent-relative padding" {
  let panel_style = {
    ..@Taffy.LayoutStyle::flex_column()
    .with_size(width=300.0, height=200.0)
    .with_shrink(0.0),
    padding_dim: Some({
      left: Percent(0.1),
      right: Length(0.0),
      top: Length(0.0),
      bottom: Length(0.0),
    }),
  }
  let (tree, root, _panel, rows) = fixed_panel_tree(panel_style)
  relayout_at_width(tree, root, 800.0)
  assert_eq(tree.unrounded_layout(rows[0]).x, 80.0)
  relayout_at_width(tree, root, 900.0)
  // 10% of the parent's width moved: the panel is laid out again.
  assert_eq(tree.compute_count() > 1, true)
  assert_eq(tree.unrounded_layout(rows[0]).x, 90.0)
}

///|
test "change inside a fixed-size container does not re-lay out its siblings" {
  let panel_style = @Taffy.LayoutStyle::flex_column()
    .with_size(width=300.0, height=200.0)
    .with_shrink(0.0)
  let (tree, root, panel, rows) = fixed_panel_tree(panel_style)
  relayout_at_width(tree, root, 800.0)
  let sibling = tree.children(root)[1]
  let sibling_before = tree.unrounded_layout(sibling)
  let panel_before = tree.unrounded_layout(panel)
  let cell = tree.children(rows[0])[0]
  tree.set_style(cell, @Taffy.LayoutStyle::fixed(40.0, 35.0))
  // The edit stops at the fixed-size panel (a relayout boundary).
  assert_eq(tree.dirty(root), false)
  assert_eq(tree.dirty_boundary_count(), 1)
  tree.reset_compute_count()
  ignore(
    tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=800.0, height=600.0),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_eq(tree.unrounded_layout(rows[0]).height, 35.0)
  assert_eq(tree.unrounded_layout(rows[1]).y, 35.0)
  assert_eq(tree.unrounded_layout(panel), panel_before)
  assert_eq(tree.unrounded_layout(sibling), sibling_before)
  assert_eq(tree.dirty(root), false)
}

///|
test "stretched items in a definite single-line column keep min/max and margins" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = fn() { tree.new_leaf(@Taffy.LayoutStyle::fixed(40.0, 20.0)) }
  let capped = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      max_width: @Taffy.Length(200.0),
      margin: { left: 10.0, right: 0.0, top: 0.0, bottom: 0.0, },
    },
    [leaf(), leaf()],
  )
  let floored = tree.new_with_children(
    { ..@Taffy.LayoutStyle::flex_row(), min_width: @Taffy.Length(400.0), },
    [leaf()],
  )
  let plain = tree.new_with_children(
    { ..@Taffy.LayoutStyle::flex_row(), padding: @Taffy.Edges::all(4.0), },
    [leaf()],
  )
  let col = tree.new_with_children(
    @Taffy.LayoutStyle::flex_column().with_size(width=300.0, height=500.0),
    [capped, floored, plain],
  )
  ignore(
    tree.compute_layout_with_measure(
      col,
      @Taffy.SizeSpace::definite(width=300.0, height=500.0),
      @Taffy.default_leaf_measure,
    ),
  )
  let c = tree.unrounded_layout(capped)
  assert_eq((c.x, c.width, c.height), (10.0, 200.0, 20.0))
  let f = tree.unrounded_layout(floored)
  assert_eq((f.x, f.y, f.width), (0.0, 20.0, 400.0))
  let p = tree.unrounded_layout(plain)
  assert_eq((p.y, p.width, p.height), (40.0, 300.0, 28.0))
}

///|
test "removing rows shrinks stretched column item and moves siblings up via boundary relayout" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = fn(w : Double, h : Double) {
    tree.new_leaf(@Taffy.LayoutStyle::fixed(w, h))
  }
  // Row wrapped twice (presence + motion stand-ins), like the notebook rows.
  let mk_row = fn() {
    let inner = tree.new_with_children(
      { ..@Taffy.LayoutStyle::flex_row(), padding: @Taffy.Edges::all(3.0), },
      [leaf(80.0, 20.0)],
    )
    let motion_wrap = tree.new_with_children(
      @Taffy.LayoutStyle::flex_column(),
      [inner],
    )
    tree.new_with_children(@Taffy.LayoutStyle::flex_column(), [motion_wrap])
  }
  let mk_group = fn() {
    tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::flex_column(),
        padding: { left: 0.0, right: 0.0, top: 0.0, bottom: 14.0, },
      },
      [leaf(100.0, 30.0), mk_row(), mk_row(), mk_row()],
    )
  }
  let g1 = mk_group()
  let g2 = mk_group()
  let root = tree.new_with_children(
    { ..@Taffy.LayoutStyle::flex_column(), width: @Taffy.Length(300.0), },
    [g1, g2],
  )
  ignore(
    tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=300.0, height=10000.0),
      @Taffy.default_leaf_measure,
    ),
  )
  let h1_before = tree.unrounded_layout(g1).height
  let g2_y_before = tree.unrounded_layout(g2).y
  assert_eq(h1_before, 30.0 + 26.0 * 3.0 + 14.0)
  let rows = tree.children(g1)
  ignore(tree.remove_child(g1, rows[1]))
  ignore(tree.remove_child(g1, rows[2]))
  ignore(tree.relayout_boundaries(@Taffy.default_leaf_measure))
  if tree.dirty(root) {
    ignore(
      tree.compute_layout_with_measure(
        root,
        @Taffy.SizeSpace::definite(width=300.0, height=10000.0),
        @Taffy.default_leaf_measure,
      ),
    )
  }
  let h1_after = tree.unrounded_layout(g1).height
  let g2_y_after = tree.unrounded_layout(g2).y
  assert_eq(h1_after, 30.0 + 26.0 + 14.0)
  assert_eq(g2_y_after, g2_y_before - 52.0)
}

///|
test "repro2: boundary relayout shrinks scroll content after row removal" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = fn(w : Double, h : Double) {
    tree.new_leaf(@Taffy.LayoutStyle::fixed(w, h))
  }
  let mk_row = fn() {
    let inner = tree.new_with_children(
      { ..@Taffy.LayoutStyle::flex_row(), padding: @Taffy.Edges::all(3.0), },
      [leaf(80.0, 20.0)],
    )
    let motion_wrap = tree.new_with_children(
      @Taffy.LayoutStyle::flex_column(),
      [inner],
    )
    tree.new_with_children(@Taffy.LayoutStyle::flex_column(), [motion_wrap])
  }
  let mk_group = fn() {
    tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::flex_column(),
        padding: { left: 0.0, right: 0.0, top: 0.0, bottom: 14.0, },
      },
      [leaf(100.0, 30.0), mk_row(), mk_row(), mk_row()],
    )
  }
  let g1 = mk_group()
  let content = tree.new_with_children(
    { ..@Taffy.LayoutStyle::flex_column(), row_gap: 4.0, },
    [g1],
  )
  let scroll = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(364.0),
      height: @Taffy.Length(600.0),
      overflow_y: @Taffy.LayoutOverflow::Scroll,
    },
    [content],
  )
  let root = tree.new_with_children(@Taffy.LayoutStyle::flex_row(), [scroll])
  let avail = @Taffy.SizeSpace::definite(width=1200.0, height=600.0)
  ignore(
    tree.compute_layout_with_measure(root, avail, @Taffy.default_leaf_measure),
  )
  let h_before = tree.unrounded_layout(content).height
  assert_eq(h_before, 30.0 + 26.0 * 3.0 + 14.0)
  let rows = tree.children(g1)
  ignore(tree.remove_child(g1, rows[1]))
  ignore(tree.remove_child(g1, rows[2]))
  ignore(tree.relayout_boundaries(@Taffy.default_leaf_measure))
  if tree.dirty(root) {
    ignore(
      tree.compute_layout_with_measure(root, avail, @Taffy.default_leaf_measure),
    )
  }
  let h_after = tree.unrounded_layout(content).height
  assert_eq(h_after, 30.0 + 26.0 + 14.0)
}
