///|
test "flex-row measure feeds MountBatch frames" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row()
      .with_size(width=300.0, height=40.0)
      .with_gap(10.0)
      .with_padding(@Taffy.Edges::all(0.0)),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row().with_size(width=40.0, height=40.0),
        text="A",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row().with_grow(1.0).with_height(40.0),
        text="grow",
      ),
      @Taffy.FlexNode::leaf(
        id=4,
        style=@Taffy.FlexStyle::row().with_size(width=60.0, height=40.0),
        text="OK",
      ),
    ],
  )

  @Taffy.measure(root, @Taffy.Available::new(width=300.0, height=40.0))

  // 40 + 10 + grow + 10 + 60 = 300 ⇒ grow = 180
  assert_eq(root.frame.w, 300.0)
  assert_eq(root.children[0].frame.x, 0.0)
  assert_eq(root.children[0].frame.w, 40.0)
  assert_eq(root.children[1].frame.x, 50.0)
  assert_eq(root.children[1].frame.w, 180.0)
  assert_eq(root.children[2].frame.x, 240.0)
  assert_eq(root.children[2].frame.w, 60.0)
}

///|
test "flex-column padding and gap" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::column()
      .with_size(width=100.0, height=100.0)
      .with_gap(8.0)
      .with_padding(@Taffy.Edges::all(10.0)),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::column().with_height(20.0),
        text="top",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::column().with_grow(1.0),
        text="fill",
      ),
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=100.0, height=100.0))

  // content h = 80; first 20 + gap 8 ⇒ free 52 for grow child
  assert_eq(root.children[0].frame.x, 10.0)
  assert_eq(root.children[0].frame.y, 10.0)
  assert_eq(root.children[0].frame.w, 100.0 - 20.0)
  assert_eq(root.children[0].frame.h, 20.0)
  assert_eq(root.children[1].frame.y, 10.0 + 20.0 + 8.0)
  assert_eq(root.children[1].frame.h, 52.0)
}

///|
/// L4: overflow with flex_shrink>0 shares deficit by shrink*base.
test "flex-row shrink on overflow" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row().with_size(width=100.0, height=20.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row()
          .with_size(width=80.0, height=20.0)
          .with_shrink(1.0),
        text="a",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row()
          .with_size(width=80.0, height=20.0)
          .with_shrink(1.0),
        text="b",
      ),
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=100.0, height=20.0))
  // base 160 into 100 ⇒ deficit 60; equal shrink ⇒ 50 each
  assert_eq(root.children[0].frame.w, 50.0)
  assert_eq(root.children[1].frame.w, 50.0)
  assert_eq(root.children[1].frame.x, 50.0)
}

///|
/// host-layout default flex_shrink=0: overflow keeps definite sizes (no shrink pass).
test "flex-row default shrink 0 keeps overflow sizes" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row().with_size(width=100.0, height=20.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row().with_size(width=80.0, height=20.0),
        text="a",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row().with_size(width=80.0, height=20.0),
        text="b",
      ),
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=100.0, height=20.0))
  assert_eq(root.children[0].frame.w, 80.0)
  assert_eq(root.children[1].frame.w, 80.0)
  assert_eq(root.children[1].frame.x, 80.0)
}

///|
/// L5: LeafMeasurer supplies intrinsic main size when width unset and grow=0.
test "leaf measurer feeds intrinsic main size" {
  fn stub_measure(
    node : @Taffy.FlexNode,
    max_width : Double,
    max_height : Double,
  ) -> (Double, Double) {
    let _ = max_width
    let _ = max_height
    let w = node.text.length().to_double() * 10.0
    (w, 16.0)
  }
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row()
      .with_size(width=200.0, height=20.0)
      .with_gap(4.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row().with_height(20.0),
        text="Hi",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row().with_height(20.0),
        text="World",
      ),
    ],
  )
  @Taffy.measure_with(
    root,
    @Taffy.Available::new(width=200.0, height=20.0),
    Some(stub_measure),
  )
  // "Hi"=20, gap=4, "World"=50
  assert_eq(root.children[0].frame.w, 20.0)
  assert_eq(root.children[1].frame.x, 24.0)
  assert_eq(root.children[1].frame.w, 50.0)
}

///|
/// L6: nested flex depth ≥2 (column inside row) measures recursively.
test "nested flex column inside row" {
  let inner = @Taffy.FlexNode::branch(
    id=10,
    style=@Taffy.FlexStyle::column()
      .with_size(width=100.0, height=60.0)
      .with_gap(4.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=11,
        style=@Taffy.FlexStyle::column().with_height(20.0),
        text="a",
      ),
      @Taffy.FlexNode::leaf(
        id=12,
        style=@Taffy.FlexStyle::column().with_grow(1.0),
        text="b",
      ),
    ],
  )
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row()
      .with_size(width=200.0, height=60.0)
      .with_gap(10.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row().with_size(width=40.0, height=60.0),
        text="L",
      ),
      inner,
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=200.0, height=60.0))
  assert_eq(root.children[0].frame.w, 40.0)
  assert_eq(root.children[1].frame.x, 50.0)
  assert_eq(root.children[1].frame.w, 100.0)
  // inner column: 20 + gap 4 + grow 36 = 60
  assert_eq(inner.children[0].frame.h, 20.0)
  assert_eq(inner.children[1].frame.y, inner.frame.y + 24.0)
  assert_eq(inner.children[1].frame.h, 36.0)
}

///|
/// L14: child margins sit outside border-box frames on the main axis.
test "flex-row margin offsets frames" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row().with_size(width=200.0, height=40.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row()
          .with_size(width=40.0, height=20.0)
          .with_margin(@Taffy.Edges::symmetric(horizontal=10.0, vertical=5.0)),
        text="a",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row().with_size(width=40.0, height=20.0),
        text="b",
      ),
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=200.0, height=40.0))
  // margin-left 10 → frame.x=10; width 40; margin-right 10 → next at 60
  assert_eq(root.children[0].frame.x, 10.0)
  assert_eq(root.children[0].frame.y, 5.0)
  assert_eq(root.children[0].frame.w, 40.0)
  assert_eq(root.children[1].frame.x, 60.0)
}

///|
/// L15: max_width caps a grow child; min_width floors a shrink child.
test "max_width caps grow child" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row().with_size(width=200.0, height=20.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row()
          .with_grow(1.0)
          .with_height(20.0)
          .with_max_width(50.0),
        text="g",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row().with_size(width=40.0, height=20.0),
        text="x",
      ),
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=200.0, height=20.0))
  // free would be 160, but max_width 50 caps the grow child
  assert_eq(root.children[0].frame.w, 50.0)
  assert_eq(root.children[1].frame.x, 50.0)
}

///|
test "min_width floors shrink child" {
  let root = @Taffy.FlexNode::branch(
    id=1,
    style=@Taffy.FlexStyle::row().with_size(width=100.0, height=20.0),
    children=[
      @Taffy.FlexNode::leaf(
        id=2,
        style=@Taffy.FlexStyle::row()
          .with_size(width=80.0, height=20.0)
          .with_shrink(1.0)
          .with_min_width(60.0),
        text="a",
      ),
      @Taffy.FlexNode::leaf(
        id=3,
        style=@Taffy.FlexStyle::row()
          .with_size(width=80.0, height=20.0)
          .with_shrink(1.0),
        text="b",
      ),
    ],
  )
  @Taffy.measure(root, @Taffy.Available::new(width=100.0, height=20.0))
  // without min: 50/50; with min_width 60 on first → 60 / 40
  assert_eq(root.children[0].frame.w, 60.0)
  assert_eq(root.children[1].frame.w, 40.0)
}
