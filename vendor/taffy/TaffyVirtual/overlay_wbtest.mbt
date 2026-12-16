///|
fn area400x800() -> @Taffy.Rect {
  @Taffy.Rect::new(x=0.0, y=0.0, w=400.0, h=800.0)
}

///|
fn cfg(placement : OverlaySide, align : OverlayAlign) -> OverlayConfig {
  { ..OverlayConfig::default(), placement, align, offset: 4.0, }
}

///|
test "overlay_place goes on the side asked for" {
  let anchor = @Taffy.Rect::new(x=100.0, y=100.0, w=80.0, h=40.0)
  let placed = overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignStart),
    rtl=false,
  )
  assert_eq(placed.placement, OverlayBottom)
  assert_eq(placed.origin_x, 100.0)
  assert_eq(placed.origin_y, 144.0)
  assert_eq(placed.available_w, 400.0)
  assert_eq(placed.available_h, 656.0)
  let centered = overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayTop, OverlayAlignCenter),
    rtl=false,
  )
  assert_eq(centered.origin_x, 80.0)
  assert_eq(centered.origin_y, 36.0)
  let end = overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayRight, OverlayAlignEnd),
    rtl=false,
  )
  assert_eq(end.origin_x, 184.0)
  assert_eq(end.origin_y, 80.0)
}

///|
test "overlay_place flips when only the other side has room" {
  let anchor = @Taffy.Rect::new(x=100.0, y=740.0, w=80.0, h=40.0)
  let placed = overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignStart),
    rtl=false,
  )
  assert_eq(placed.placement, OverlayTop)
  assert_eq(placed.origin_x, 100.0)
  assert_eq(placed.origin_y, 676.0)
  let tall = overlay_place(
    @Taffy.Rect::new(x=0.0, y=300.0, w=50.0, h=50.0),
    extent_w=100.0,
    extent_h=600.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignStart),
    rtl=false,
  )
  assert_eq(tall.placement, OverlayBottom)
  assert_eq(tall.origin_y, 200.0)
}

///|
test "overlay_place stays inside the area" {
  let anchor = @Taffy.Rect::new(x=360.0, y=100.0, w=30.0, h=30.0)
  let placed = overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignStart),
    rtl=false,
  )
  assert_eq(placed.origin_x, 280.0)
  let wide = overlay_place(
    anchor,
    extent_w=500.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignCenter),
    rtl=false,
  )
  assert_eq(wide.origin_x, 0.0)
}

///|
test "overlay_place start and end follow direction" {
  let anchor = @Taffy.Rect::new(x=100.0, y=100.0, w=80.0, h=40.0)
  let placed = overlay_place(
    anchor,
    extent_w=120.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignStart),
    rtl=true,
  )
  assert_eq(placed.origin_x, 60.0)
  let side = overlay_place(
    anchor,
    extent_w=50.0,
    extent_h=60.0,
    area400x800(),
    cfg(OverlayLeft, OverlayAlignStart),
    rtl=true,
  )
  assert_eq(side.origin_x, 46.0)
  assert_eq(side.origin_y, 100.0)
}

///|
test "overlay_inset shrinks bounds" {
  let r = overlay_inset(
    @Taffy.Rect::new(x=0.0, y=0.0, w=100.0, h=80.0),
    top=10.0,
    right=5.0,
    bottom=10.0,
    left=5.0,
  )
  assert_eq(r, @Taffy.Rect::new(x=5.0, y=10.0, w=90.0, h=60.0))
}

///|
test "overlay_cover_origin lines cover middle on anchor" {
  // trigger 80×30 at (40,100); cover at (4,24) size h=20; overlay 100×68
  let (x, y) = overlay_cover_origin(
    @Taffy.Rect::new(x=40.0, y=100.0, w=80.0, h=30.0),
    overlay_w=100.0,
    overlay_h=68.0,
    cover_x=4.0,
    cover_y=24.0,
    cover_h=20.0,
    @Taffy.Rect::new(x=0.0, y=0.0, w=320.0, h=480.0),
  )
  assert_eq(x, 40.0)
  assert_eq(y, 81.0)
}

///|
test "overlay_place_fitted chooses side at natural size and clamps to available room" {
  // Anchor near bottom: 100px below, 600px above; natural 120x300 fits above whole.
  let anchor = @Taffy.Rect::new(x=40.0, y=620.0, w=80.0, h=40.0)
  let placed = overlay_place_fitted(
    anchor,
    natural_w=120.0,
    natural_h=300.0,
    area400x800(),
    cfg(OverlayBottom, OverlayAlignStart),
    rtl=false,
  )
  assert_eq(placed.placement, OverlayTop)
  assert_eq(placed.origin_y, 316.0)
  assert_eq(placed.available_h, 616.0)

  // Anchor near middle: neither side fits natural 120x500; chooses side with more room (bottom 456 > top 296)
  // and places at height clamped to available_h (456), right below anchor+gap (344).
  let mid_anchor = @Taffy.Rect::new(x=40.0, y=300.0, w=80.0, h=40.0)
  let clamped = overlay_place_fitted(
    mid_anchor,
    natural_w=120.0,
    natural_h=500.0,
    area400x800(),
    cfg(OverlayTop, OverlayAlignStart),
    rtl=false,
  )
  assert_eq(clamped.placement, OverlayBottom)
  assert_eq(clamped.origin_y, 344.0)
  assert_eq(clamped.available_h, 456.0)
}

///|
test "OverlayBook made/released" {
  let b = OverlayBook::new()
  b.made(3)
  b.made(3)
  assert_eq(b.keys.length(), 1)
  b.released(3)
  assert_eq(b.keys.length(), 0)
}
