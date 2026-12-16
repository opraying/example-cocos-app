///|
fn main {
  let tree = @Taffy.LayoutTree::new()
  let sidebar = tree.new_leaf(@Taffy.LayoutStyle::fixed(200.0, 480.0))
  let content = tree.new_leaf({
    ..@Taffy.LayoutStyle::default(),
    flex_grow: 1.0,
    height: @Taffy.Length(480.0),
  })
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(800.0),
      height: @Taffy.Length(480.0),
      column_gap: 16.0,
    },
    [sidebar, content],
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=800.0, height=480.0),
    @Taffy.default_leaf_measure,
  )
  let cbox = tree.unrounded_layout(content)
  let fw = @TaffyVirtual.Fenwick::from_sizes([40.0, 56.0, 44.0, 60.0])
  let placed = @TaffyVirtual.overlay_place(
    @Taffy.Rect::new(x=100.0, y=40.0, w=80.0, h=32.0),
    extent_w=120.0,
    extent_h=80.0,
    @Taffy.Rect::new(x=0.0, y=0.0, w=800.0, h=480.0),
    @TaffyVirtual.OverlayConfig::default(),
    rtl=false,
  )
  println(
    "opraying/taffy " +
    @Taffy.version() +
    ": content_w=" +
    cbox.width.to_string() +
    " fenwick_total=" +
    fw.total().to_string() +
    " overlay_y=" +
    placed.origin_y.to_string(),
  )
}
