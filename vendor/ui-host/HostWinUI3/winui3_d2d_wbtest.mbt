///|
/// Structural key of a D2D op: `D2dOp` derives nothing (non-test code never
/// compares ops), so the tests compare these keys.
fn d2d_op_key(op : D2dOp) -> String {
  match op {
    SetTransform(m) => "T(\{m.a},\{m.b},\{m.c},\{m.d},\{m.e},\{m.f})"
    PushClip(x, y, w, h, rx, ry) => "C(\{x},\{y},\{w},\{h},\{rx},\{ry})"
    PopClip => "P"
    ClearRect(x, y, w, h) => "X(\{x},\{y},\{w},\{h})"
    FillRect(x, y, w, h, r, g, b, a) =>
      "F(\{x},\{y},\{w},\{h},\{r},\{g},\{b},\{a})"
    StrokeRect(x, y, w, h, lw, r, g, b, a) =>
      "S(\{x},\{y},\{w},\{h},\{lw},\{r},\{g},\{b},\{a})"
    RoundRect(x, y, w, h, rad, lw, r, g, b, a, s) =>
      "R(\{x},\{y},\{w},\{h},\{rad},\{lw},\{r},\{g},\{b},\{a},\{s})"
    Line(x0, y0, x1, y1, lw, r, g, b, a) =>
      "L(\{x0},\{y0},\{x1},\{y1},\{lw},\{r},\{g},\{b},\{a})"
    Ellipse(cx, cy, rad, lw, r, g, b, a, s) =>
      "E(\{cx},\{cy},\{rad},\{lw},\{r},\{g},\{b},\{a},\{s})"
    Arc(cx, cy, rad, a0, sw, lw, r, g, b, a, s) =>
      "A(\{cx},\{cy},\{rad},\{a0},\{sw},\{lw},\{r},\{g},\{b},\{a},\{s})"
    Text(t, x, y, size, wt, r, g, b, a) =>
      "W(\{t},\{x},\{y},\{size},\{wt},\{r},\{g},\{b},\{a})"
    Bitmap(dx, dy, dw, dh, iw, ih, pix, pm, op) =>
      "B(\{dx},\{dy},\{dw},\{dh},\{iw},\{ih},\{pix},\{pm},\{op})"
  }
}

///|
impl Eq for D2dOp with fn equal(a, b) {
  d2d_op_key(a) == d2d_op_key(b)
}

///|
fn d2d_plan_of(b : @UiCanvas.DrawBatchBuilder) -> Array[D2dOp] {
  plan_d2d_ops(@UiCanvas.draw_batch_decode(b.to_bytes()).unwrap())
}

///|
fn d2d_translate(tx : Double, ty : Double) -> D2dAffine {
  { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: tx, f: ty, }
}

///|
test "plan_d2d_ops: save / translate / restore emits absolute transforms lazily" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.save()
  b.translate(10.0, 20.0)
  b.translate(5.0, 0.5)
  b.fill_rect(0.0, 0.0, 4.0, 4.0, 1.0, 0.0, 0.0, a=1.0)
  b.restore()
  b.fill_rect(1.0, 1.0, 2.0, 2.0, 0.0, 1.0, 0.0, a=1.0)
  b.fill_rect(2.0, 2.0, 2.0, 2.0, 0.0, 0.0, 1.0, a=1.0)
  let ops = d2d_plan_of(b)
  assert_true(
    ops ==
    [
      SetTransform(d2d_translate(15.0, 20.5)),
      FillRect(0.0, 0.0, 4.0, 4.0, 1.0, 0.0, 0.0, 1.0),
      SetTransform(D2dAffine::identity()),
      FillRect(1.0, 1.0, 2.0, 2.0, 0.0, 1.0, 0.0, 1.0),
      FillRect(2.0, 2.0, 2.0, 2.0, 0.0, 0.0, 1.0, 1.0),
    ],
  )
}

///|
test "plan_d2d_ops: scale then translate composes like Canvas 2D" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.scale(2.0, 4.0)
  b.translate(3.0, 0.5)
  b.draw_line(0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, a=1.0)
  let ops = d2d_plan_of(b)
  // translate is applied in the scaled space: e = 3 * 2, f = 0.5 * 4
  assert_true(
    ops[0] == SetTransform({ a: 2.0, b: 0.0, c: 0.0, d: 4.0, e: 6.0, f: 2.0, }),
  )
  assert_true(ops[1] == Line(0.0, 0.0, 1.0, 1.0, 1.0, 0.0, 0.0, 0.0, 1.0))
}

///|
test "plan_d2d_ops: rotate maps the x axis onto y" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.translate(100.0, 50.0)
  b.rotate(D2D_PI / 2.0)
  b.fill_circle(0.0, 0.0, 2.0, 1.0, 1.0, 1.0, a=1.0)
  let ops = d2d_plan_of(b)
  guard ops[0] is SetTransform(m) else { fail("expected SetTransform") }
  assert_true((m.a - 0.0).abs() < 1.0e-6)
  assert_true((m.b - 1.0).abs() < 1.0e-6)
  assert_true((m.c + 1.0).abs() < 1.0e-6)
  assert_true((m.d - 0.0).abs() < 1.0e-6)
  assert_eq(m.e, 100.0)
  assert_eq(m.f, 50.0)
  assert_true(ops[1] == Ellipse(0.0, 0.0, 2.0, 0.0, 1.0, 1.0, 1.0, 1.0, false))
}

///|
test "plan_d2d_ops: set_alpha multiplies colours until restore" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.save()
  b.set_alpha(0.5)
  b.fill_rect(0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, a=0.5)
  b.draw_text("Hi", 1.0, 2.0, 0.0, 1.0, 1.0, 1.0, a=1.0)
  b.restore()
  b.stroke_circle(0.0, 0.0, 3.0, 2.0, 1.0, 1.0, 1.0, a=1.0)
  let ops = d2d_plan_of(b)
  assert_true(
    ops ==
    [
      FillRect(0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.25),
      Text("Hi", 1.0, 2.0, 14.0, 400, 1.0, 1.0, 1.0, 0.5),
      Ellipse(0.0, 0.0, 3.0, 2.0, 1.0, 1.0, 1.0, 1.0, true),
    ],
  )
}

///|
test "plan_d2d_ops: clips are popped by restore and at the end" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.save()
  b.clip_rect(0.0, 0.0, 10.0, 10.0)
  b.clip_round_rect(1.0, 1.0, 8.0, 4.0, 6.0, 3.0)
  b.fill_rect(0.0, 0.0, 10.0, 10.0, 0.0, 0.0, 0.0, a=1.0)
  b.restore()
  b.clip_rect(2.0, 2.0, 2.0, 2.0)
  b.restore() // unmatched: ignored
  let ops = d2d_plan_of(b)
  assert_true(
    ops ==
    [
      PushClip(0.0, 0.0, 10.0, 10.0, 0.0, 0.0),
      // radius = min(6, 3) clamped to half the 4 px height
      PushClip(1.0, 1.0, 8.0, 4.0, 2.0, 2.0),
      FillRect(0.0, 0.0, 10.0, 10.0, 0.0, 0.0, 0.0, 1.0),
      PopClip,
      PopClip,
      PushClip(2.0, 2.0, 2.0, 2.0, 0.0, 0.0),
      PopClip,
    ],
  )
}

///|
test "plan_d2d_ops: clip after a transform syncs the transform first" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.translate(4.0, 4.0)
  b.clip_rect(0.0, 0.0, 2.0, 2.0)
  b.clear_rect(0.0, 0.0, 1.0, 1.0)
  let ops = d2d_plan_of(b)
  assert_true(
    ops ==
    [
      SetTransform(d2d_translate(4.0, 4.0)),
      PushClip(0.0, 0.0, 2.0, 2.0, 0.0, 0.0),
      ClearRect(0.0, 0.0, 1.0, 1.0),
      PopClip,
    ],
  )
}

///|
test "plan_d2d_ops: negative sizes and round-rect radii" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(10.0, 10.0, -4.0, -2.0, 1.0, 0.0, 0.0, a=1.0)
  b.fill_round_rect(0.0, 0.0, 20.0, 10.0, 4.0, 8.0, 1.0, 0.0, 0.0, a=1.0)
  b.stroke_round_rect(0.0, 0.0, 6.0, 30.0, 9.0, 9.0, 1.5, 0.0, 1.0, 0.0, a=0.5)
  b.stroke_rect(0.5, 0.5, 9.0, 9.0, 1.0, 0.0, 0.0, 1.0, a=1.0)
  let ops = d2d_plan_of(b)
  assert_true(
    ops ==
    [
      FillRect(6.0, 8.0, 4.0, 2.0, 1.0, 0.0, 0.0, 1.0),
      RoundRect(0.0, 0.0, 20.0, 10.0, 4.0, 0.0, 1.0, 0.0, 0.0, 1.0, false),
      RoundRect(0.0, 0.0, 6.0, 30.0, 3.0, 1.5, 0.0, 1.0, 0.0, 0.5, true),
      StrokeRect(0.5, 0.5, 9.0, 9.0, 1.0, 0.0, 0.0, 1.0, 1.0),
    ],
  )
}

///|
test "d2d_arc_sweep: Cairo angle normalisation" {
  let pi = D2D_PI
  assert_eq(d2d_arc_sweep(0.0, pi / 2.0, false), pi / 2.0)
  // clockwise to an earlier angle wraps forward
  assert_true((d2d_arc_sweep(0.0, -pi / 2.0, false) - pi * 1.5).abs() < 1.0e-12)
  // counter-clockwise to a later angle wraps backward
  assert_true((d2d_arc_sweep(0.0, pi / 2.0, true) + pi * 1.5).abs() < 1.0e-12)
  assert_eq(d2d_arc_sweep(pi, 0.0, true), -pi)
  // more than a full turn is clamped to one
  assert_eq(d2d_arc_sweep(0.0, pi * 5.0, false), pi * 2.0)
  assert_eq(d2d_arc_sweep(1.0, 1.0, false), 0.0)
}

///|
test "plan_d2d_ops: arcs carry the signed sweep; empty arcs are dropped" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.draw_arc(5.0, 5.0, 4.0, 0.0, 2.0, 1.0, 1.0, 0.0, 0.0, a=1.0, stroke=true)
  b.draw_arc(5.0, 5.0, 4.0, 1.0, 1.0, 1.0, 1.0, 0.0, 0.0, a=1.0)
  b.draw_arc(5.0, 5.0, 0.0, 0.0, 2.0, 1.0, 1.0, 0.0, 0.0, a=1.0)
  b.draw_arc(
    5.0,
    5.0,
    4.0,
    0.0,
    2.0,
    1.0,
    1.0,
    0.0,
    0.0,
    a=1.0,
    counterclockwise=true,
  )
  let ops = d2d_plan_of(b)
  assert_eq(ops.length(), 2)
  assert_true(
    ops[0] == Arc(5.0, 5.0, 4.0, 0.0, 2.0, 1.0, 1.0, 0.0, 0.0, 1.0, true),
  )
  guard ops[1] is Arc(_, _, _, _, sweep, _, _, _, _, _, stroke) else {
    fail("expected Arc")
  }
  assert_true((sweep - (2.0 - D2D_PI * 2.0)).abs() < 1.0e-6)
  // HDB1 arcs stroke by default
  assert_eq(stroke, true)
}

///|
test "plan_d2d_ops: text weights, sizes, empty strings and bitmaps" {
  let pix = Bytes::make(2 * 2 * 4, b'\xff')
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.draw_text("", 0.0, 0.0, 12.0, 0.0, 0.0, 0.0, a=1.0)
  b.draw_text("Bold", 3.0, 12.0, 11.0, 0.0, 0.0, 0.0, a=1.0, font_weight=700)
  b.set_alpha(0.5)
  ignore(b.draw_bitmap_rgba(1.0, 2.0, 8.0, 8.0, 2, 2, pix, alpha=0.5))
  ignore(
    b.draw_bitmap_rgba(
      1.0,
      2.0,
      0.0,
      8.0,
      2,
      2,
      pix,
      alpha=1.0,
      premultiplied=true,
    ),
  )
  let ops = d2d_plan_of(b)
  assert_true(
    ops ==
    [
      Text("Bold", 3.0, 12.0, 11.0, 700, 0.0, 0.0, 0.0, 1.0),
      Bitmap(1.0, 2.0, 8.0, 8.0, 2, 2, pix, true, 0.25),
    ],
  )
  assert_eq(d2d_font_weight(0), 400)
  assert_eq(d2d_font_weight(1200), 950)
  assert_eq(d2d_font_weight(300), 300)
}

///|
test "winui3_canvas_ops: batch, rgba stretch and invalid input" {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, a=1.0)
  b.fill_rect(1.0, 0.0, 1.0, 1.0, 1.0, 1.0, 1.0, a=1.0)
  let (ops, n) = winui3_canvas_ops(
    Some(b.to_bytes()),
    None,
    0,
    0,
    10.0,
    10.0,
    1.5,
  )
  assert_eq(n, 2)
  assert_eq(ops.length(), 2)
  let (bad, bad_n) = winui3_canvas_ops(
    Some(b"not hdb1"),
    None,
    0,
    0,
    10.0,
    10.0,
    1.0,
  )
  assert_eq((bad.length(), bad_n), (0, 0))
  // rgba without explicit size uses the pixel size (10x4 DIP at 2x = 20x8)
  let pix = Bytes::make(20 * 8 * 4, b'\x80')
  let (img, img_n) = winui3_canvas_ops(None, Some(pix), 0, 0, 10.0, 4.0, 2.0)
  assert_eq(img_n, 1)
  assert_true(img == [Bitmap(0.0, 0.0, 10.0, 4.0, 20, 8, pix, true, 1.0)])
  let (short, short_n) = winui3_canvas_ops(
    None,
    Some(Bytes::make(16, b'\x00')),
    4,
    4,
    10.0,
    4.0,
    1.0,
  )
  assert_eq((short.length(), short_n), (0, 0))
}

///|
test "gpu helpers: format codes, HRESULT hex, stats JSON" {
  assert_eq(d2d_format_code(Rgba8Unorm), 1)
  assert_eq(d2d_format_code(Rgba8UnormSrgb), 1)
  assert_eq(d2d_format_code(Bgra8Unorm), 0)
  assert_eq(d2d_format_code(Bgra8UnormSrgb), 0)
  assert_eq(d2d_hr_hex(-2147467259), "0x80004005")
  assert_eq(d2d_hr_hex(0), "0x00000000")
  assert_eq(winui3_json_escape("A\"B\\C"), "A\\\"B\\\\C")
  let json = "{\"adapter\":\"\{winui3_json_escape("GPU \"X\"")}\"}"
  let parsed = @json.parse(json) catch { _ => fail("JSON must parse") }
  guard parsed is Object(obj) else { fail("expected object") }
  assert_eq(obj.get("adapter"), Some(Json::string("GPU \"X\"")))
}

///|
test "D2D natives are inert off Windows" {
  if c_d2d_device_ok() == 1 {
    return // a real device (Windows): covered by the on-box runs
  }
  assert_eq(c_d2d_panel_new(0UL), 0UL)
  assert_eq(WinUI3D2dPanel::create() is None, true)
  let (ok, name, warp) = d2d_device_info()
  assert_eq((ok, name, warp), (false, "", false))
}
