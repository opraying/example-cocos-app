///|
test "CG replays HDB1 paths natively and right-aligns text at its anchor" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  // Vertical gradient area under a ramp, opaque at the top.
  b.fill_path(
    [
      MoveTo(0.0, 4.0),
      LineTo(20.0, 4.0),
      LineTo(20.0, 20.0),
      LineTo(0.0, 20.0),
      Close,
    ],
    LinearGradient(0.0, 4.0, 0.0, 20.0, [
      { offset: 0.0, r: 0.0, g: 0.0, b: 1.0, a: 1.0, },
      { offset: 1.0, r: 0.0, g: 0.0, b: 1.0, a: 0.0, },
    ]),
  )
  b.stroke_path(
    [MoveTo(0.0, 30.5), LineTo(40.0, 30.5)],
    @UiCanvas.StrokeStyle::new(1.0, dash=[2.0, 2.0]),
    Solid(1.0, 0.0, 0.0, 1.0),
  )
  b.draw_text("WWW", 60.0, 20.0, 12.0, 0.0, 0.0, 0.0, align=Right)
  guard @HostAppleCg.render_hdb1_to_rgba(64, 32, b.to_bytes()) is Some((_, px)) else {
    fail("render")
  }
  // Rows run top to bottom in the readback.
  let alpha = fn(x : Int32, y : Int32) { px[(y * 64 + x) * 4 + 3].to_int() }
  assert_true(alpha(10, 5) > 200)
  assert_true(alpha(10, 19) < 40)
  assert_true(alpha(0, 30) > 200)
  assert_eq(alpha(3, 30), 0)
  // Text ink ends at the anchor (x = 60) and starts well left of it.
  let mut ink_right = 0
  let mut ink_left = 64
  for y in 8..<21 {
    for x in 30..<64 {
      if alpha(x, y) > 60 {
        ink_right = ink_right.max(x)
        ink_left = ink_left.min(x)
      }
    }
  }
  assert_true(ink_right <= 60 && ink_right >= 56)
  assert_true(ink_left < 46)
}
