///|
test "measurement leaf after compute_layout_with_measure" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="abcd"),
  )
  let m = tree.compute_layout_then_measure(
    leaf,
    leaf,
    @Taffy.SizeSpace::definite(width=100.0, height=40.0),
    @Taffy.default_leaf_measure,
  )
  match m {
    None => abort("expected Measurement after leaf measure")
    Some(got) => {
      assert_eq(got.frame.w, 32.0)
      assert_eq(got.frame.h, 16.0)
      assert_eq(got.frame.x, 0.0)
      assert_eq(got.frame.y, 0.0)
      assert_eq(got.page.x, 0.0)
      assert_eq(got.page.y, 0.0)
    }
  }
}

///|
test "measurement page sums parent-relative origins" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=20.0, height=10.0),
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=100.0, height=80.0),
    [child],
  )
  tree.set_unrounded_layout(root, {
    ..@Taffy.LayoutBox::new(),
    x: 5.0,
    y: 7.0,
    width: 100.0,
    height: 80.0,
  })
  tree.set_unrounded_layout(child, {
    ..@Taffy.LayoutBox::new(),
    x: 3.0,
    y: 4.0,
    width: 20.0,
    height: 10.0,
  })
  match tree.measure(child, root~) {
    None => abort("expected Measurement")
    Some(got) => {
      assert_eq(got.frame.x, 3.0)
      assert_eq(got.frame.y, 4.0)
      assert_eq(got.frame.w, 20.0)
      assert_eq(got.frame.h, 10.0)
      // page = child origin + root origin
      assert_eq(got.page.x, 8.0)
      assert_eq(got.page.y, 11.0)
    }
  }
  assert_eq(tree.in_tree(child, root), true)
  let other = tree.new_leaf(@Taffy.LayoutStyle::default())
  assert_eq(tree.in_tree(other, root), false)
  assert_eq(tree.measure(other, root~), None)
}

///|
test "update_overflow when child sticks out" {
  let tree = @Taffy.LayoutTree::new()
  let child = tree.new_leaf(
    @Taffy.LayoutStyle::default().with_size(width=50.0, height=50.0),
  )
  let parent = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=100.0, height=100.0),
    [child],
  )
  let root = tree.new_with_children(
    @Taffy.LayoutStyle::default().with_size(width=200.0, height=200.0),
    [parent],
  )
  tree.set_unrounded_layout(parent, {
    ..@Taffy.LayoutBox::new(),
    width: 100.0,
    height: 100.0,
  })
  tree.set_unrounded_layout(child, {
    ..@Taffy.LayoutBox::new(),
    x: -10.0,
    y: -10.0,
    width: 50.0,
    height: 50.0,
  })
  let changed = tree.update_overflow(parent, root~, clips=false)
  assert_eq(changed, true)
  match tree.overflow(parent) {
    None => abort("expected overflow extent")
    Some(e) => {
      assert_eq(e.x, -10.0)
      assert_eq(e.y, -10.0)
      assert_eq(e.w, 110.0)
      assert_eq(e.h, 110.0)
    }
  }
  // clips clears overflow
  let cleared = tree.update_overflow(parent, root~, clips=true)
  assert_eq(cleared, true)
  assert_eq(tree.overflow(parent), None)
}
