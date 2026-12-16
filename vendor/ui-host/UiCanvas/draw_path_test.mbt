///|
test "FillPath / StrokePath / aligned DrawText round-trip through HDB1" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  let path : Array[@UiCanvas.PathVerb] = [
    MoveTo(0.0, 0.0),
    LineTo(10.0, 0.0),
    QuadTo(12.0, 4.0, 10.0, 8.0),
    CubicTo(8.0, 10.0, 2.0, 10.0, 0.0, 8.0),
    Close,
  ]
  let grad = @UiCanvas.CanvasPaint::LinearGradient(0.0, 0.0, 0.0, 10.0, [
    { offset: 0.0, r: 1.0, g: 0.0, b: 0.0, a: 0.5, },
    { offset: 1.0, r: 1.0, g: 0.0, b: 0.0, a: 0.0, },
  ])
  b.fill_path(path, grad, rule=EvenOdd)
  let stroke = @UiCanvas.StrokeStyle::new(
    1.5,
    cap=Round,
    join=Round,
    dash=[2.0, 4.0],
    dash_offset=1.0,
  )
  b.stroke_path(path, stroke, @UiCanvas.CanvasPaint::rgb(0x336699U))
  b.draw_text(
    "12ms",
    40.0,
    20.0,
    11.0,
    0.2,
    0.2,
    0.2,
    font_weight=600,
    align=Right,
  )
  let cmds = @UiCanvas.draw_batch_decode(b.to_bytes()).unwrap()
  assert_eq(cmds.length(), 3)
  assert_eq(cmds[0], FillPath(path, EvenOdd, grad))
  match cmds[1] {
    StrokePath(p, s, Solid(r, _, _, a)) => {
      assert_eq(p, path)
      assert_eq(s.cap, Round)
      assert_eq(s.join, Round)
      assert_eq(s.dash, [2.0, 4.0])
      assert_eq(s.width, 1.5)
      assert_true((r - 0.2).abs() < 1.0e-6)
      assert_eq(a, 1.0)
    }
    _ => fail("expected StrokePath")
  }
  match cmds[2] {
    DrawText(t, _, _, _, w, align, _, _, _, _) => {
      assert_eq(t, "12ms")
      assert_eq(w, 600)
      assert_eq(align, Right)
    }
    _ => fail("expected DrawText")
  }
  // push_cmd re-encodes byte-identically.
  let b2 = @UiCanvas.DrawBatchBuilder::new()
  for c in cmds {
    b2.push_cmd(c)
  }
  assert_eq(b2.to_bytes(), b.to_bytes())
}

///|
test "lowered fill covers the polygon area and samples the gradient per row" {
  let out : Array[@UiCanvas.DrawBatchCmd] = []
  let tri : Array[@UiCanvas.PathVerb] = [
    MoveTo(0.0, 0.0),
    LineTo(20.0, 0.0),
    LineTo(20.0, 20.0),
    Close,
  ]
  let grad = @UiCanvas.CanvasPaint::LinearGradient(0.0, 0.0, 0.0, 20.0, [
    { offset: 0.0, r: 0.0, g: 0.0, b: 1.0, a: 1.0, },
    { offset: 1.0, r: 0.0, g: 0.0, b: 1.0, a: 0.0, },
  ])
  @UiCanvas.lower_fill_path(tri, NonZero, grad, out)
  let mut area = 0.0
  let mut top_a = 0.0
  let mut bottom_a = 1.0
  for c in out {
    match c {
      FillRect(_, y, w, h, _, _, _, a) => {
        area += w * h
        if y < 1.0 {
          top_a = a
        }
        if y >= 19.0 {
          bottom_a = a
        }
      }
      _ => fail("only rect spans")
    }
  }
  assert_true((area - 200.0).abs() < 2.0)
  assert_true(top_a > 0.9)
  assert_true(bottom_a < 0.1)
  // Solid rectangles merge into one block.
  let rect_out : Array[@UiCanvas.DrawBatchCmd] = []
  @UiCanvas.lower_fill_path(
    [MoveTo(2.0, 2.0), LineTo(12.0, 2.0), LineTo(12.0, 8.0), LineTo(2.0, 8.0)],
    NonZero,
    Solid(1.0, 0.0, 0.0, 1.0),
    rect_out,
  )
  assert_eq(rect_out, [FillRect(2.0, 2.0, 10.0, 6.0, 1.0, 0.0, 0.0, 1.0)])
}

///|
test "lowered dashed stroke alternates on and off" {
  let out : Array[@UiCanvas.DrawBatchCmd] = []
  @UiCanvas.lower_stroke_path(
    [MoveTo(0.0, 0.0), LineTo(30.0, 0.0)],
    @UiCanvas.StrokeStyle::new(1.0, dash=[2.0, 4.0]),
    Solid(0.0, 0.0, 0.0, 1.0),
    out,
  )
  // 30 units of a 6-unit pattern: five 2-unit dashes.
  assert_eq(out.length(), 5)
  match out[1] {
    DrawLine(x1, _, x2, _, _, _, _, _, _) => {
      assert_true((x1 - 6.0).abs() < 1.0e-9)
      assert_true((x2 - 8.0).abs() < 1.0e-9)
    }
    _ => fail("expected a line")
  }
  assert_eq(@UiCanvas.lower_draw_batch([Save]), [Save])
}

///|
test "monotone curve never overshoots its samples" {
  let xs = [0.0, 10.0, 20.0, 30.0, 40.0]
  let ys = [0.0, 0.0, 10.0, 10.0, 0.0]
  let path = @UiCanvas.path_monotone(xs, ys)
  assert_eq(path.length(), 5)
  for poly in @UiCanvas.flatten_path(path) {
    let (pts, _) = poly
    let mut i = 1
    while i < pts.length() {
      assert_true(pts[i] >= -1.0e-9 && pts[i] <= 10.0 + 1.0e-9)
      i += 2
    }
  }
  // NaN breaks the curve into two runs.
  let broken = @UiCanvas.path_polyline([0.0, 1.0, 0.0 / 0.0, 3.0, 4.0], [
    0.0, 1.0, 2.0, 3.0, 4.0,
  ])
  assert_eq(broken, [
    MoveTo(0.0, 0.0),
    LineTo(1.0, 1.0),
    MoveTo(3.0, 3.0),
    LineTo(4.0, 4.0),
  ])
}

///|
test "FillBand round-trips through HDB1 and lowers to its band_path fill" {
  let nan = 0.0 / 0.0
  let tops = [1.0, 2.0, nan, 4.0, 5.0, 6.0]
  let bots = [3.0, 4.0, 5.0, 8.0, 9.0, 10.0]
  let paint = @UiCanvas.CanvasPaint::Solid(0.25, 0.5, 0.75, 0.5)
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_band(10.0, 2.0, tops, bots, paint)
  // Fewer than two samples or a non-positive step draws nothing.
  b.fill_band(0.0, 1.0, [1.0], [2.0], paint)
  b.fill_band(0.0, 0.0, tops, bots, paint)
  let cmds = @UiCanvas.draw_batch_decode(b.to_bytes()).unwrap()
  assert_eq(cmds.length(), 1)
  match cmds[0] {
    FillBand(x0, dx, t, bt, p) => {
      assert_eq((x0, dx), (10.0, 2.0))
      assert_true(t[2].is_nan())
      assert_eq(t[3], 4.0)
      assert_eq(bt, bots)
      assert_eq(p, paint)
    }
    _ => fail("expected FillBand")
  }
  let b2 = @UiCanvas.DrawBatchBuilder::new()
  b2.push_cmd(cmds[0])
  assert_eq(b2.to_bytes(), b.to_bytes())
  // The NaN top drops sample 2: runs [0, 1] and [3, 5].
  assert_eq(@UiCanvas.band_path(10.0, 2.0, tops, bots), [
    MoveTo(10.0, 1.0),
    LineTo(12.0, 2.0),
    LineTo(12.0, 4.0),
    LineTo(10.0, 3.0),
    Close,
    MoveTo(16.0, 4.0),
    LineTo(18.0, 5.0),
    LineTo(20.0, 6.0),
    LineTo(20.0, 10.0),
    LineTo(18.0, 9.0),
    LineTo(16.0, 8.0),
    Close,
  ])
  let lowered = @UiCanvas.lower_draw_batch(cmds)
  assert_true(lowered.length() > 0)
  assert_true(
    lowered.iter().all(fn(c) { c is FillRect(_, _, _, _, _, _, _, _) }),
  )
}
