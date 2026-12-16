///|
fn cmds(ctx : @c2d.Context2D) -> Array[@UiCanvas.DrawBatchCmd] {
  @UiCanvas.draw_batch_decode(ctx.to_bytes()).unwrap()
}

///|
fn near(a : Double, b : Double) -> Bool {
  (a - b).abs() < 1.0e-6
}

///|
test "path fill / stroke / dash / text record HDB1" {
  let ctx = @c2d.Context2D::new()
  assert_true(ctx.set_fill_style("rgb(200, 40, 40)"))
  assert_true(ctx.set_stroke_style("#1414c8"))
  ctx.set_line_width(2.0)
  ctx.begin_path()
  ctx.move_to(10.0, 10.0)
  ctx.line_to(90.0, 10.0)
  ctx.line_to(50.0, 80.0)
  ctx.close_path()
  ctx.fill()
  ctx.stroke()
  ctx.set_line_dash([6.0, 4.0])
  ctx.begin_path()
  ctx.move_to(10.0, 100.0)
  ctx.bezier_curve_to(40.0, 40.0, 70.0, 140.0, 110.0, 100.0)
  ctx.stroke()
  assert_eq(ctx.command_count(), 3)
  ctx.set_line_dash([])
  assert_true(ctx.set_font("bold 12px Inter, sans-serif"))
  assert_eq(ctx.font(), "bold 12px Inter, sans-serif")
  ctx.set_text_align(Center)
  ctx.set_fill_style("black") |> ignore
  let m = ctx.measure_text("hello")
  assert_true(m.width > 20.0 && m.width < 60.0)
  ctx.fill_text("hello", 100.0, 150.0)
  let all = cmds(ctx)
  let mut saw_text = false
  for c in all {
    match c {
      DrawText(t, x, y, size, weight, align, _, _, _, _) if t == "hello" => {
        saw_text = true
        assert_eq(x, 100.0)
        assert_eq(y, 150.0)
        assert_eq(size, 12.0)
        assert_eq(weight, 700)
        assert_eq(align, Center)
      }
      _ => ()
    }
  }
  assert_true(saw_text)
  // The curve stays a curve: hosts draw it natively.
  match all[2] {
    StrokePath(verbs, s, _) => {
      assert_eq(s.dash, [6.0, 4.0])
      assert_true(verbs[1] is CubicTo(_, _, _, _, _, _))
    }
    _ => fail("expected StrokePath")
  }
}

///|
test "CSS colors and fonts parse like the web; bad values are ignored" {
  let ctx = @c2d.Context2D::new()
  assert_eq(ctx.fill_style(), Some("#000000"))
  assert_true(ctx.set_fill_style("rgba(255, 0, 0, 0.5)"))
  assert_eq(ctx.fill_style(), Some("rgba(255, 0, 0, 0.5)"))
  assert_false(ctx.set_fill_style("not-a-color"))
  assert_eq(ctx.fill_style(), Some("rgba(255, 0, 0, 0.5)"))
  assert_true(ctx.set_fill_style("#0f0"))
  assert_eq(ctx.fill_style(), Some("#00ff00"))
  assert_eq(ctx.font(), "10px sans-serif")
  assert_false(ctx.set_font("bold"))
  assert_true(ctx.set_font("italic 600 12pt/1.5 serif"))
  assert_eq(
    @c2d.parse_css_font("italic 600 12pt/1.5 serif"),
    Some({ size: 16.0, weight: 600, italic: true, family: "serif", }),
  )
  assert_eq(
    @c2d.parse_css_font("1.5em monospace").map(fn(f) { f.size }),
    Some(24.0),
  )
}

///|
test "decompose rebuilds any affine transform from translate / rotate / scale" {
  let cases : Array[@c2d.Transform2D] = [
    { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 3.0, f: 4.0, },
    { a: 2.0, b: 0.5, c: -0.3, d: 1.5, e: -7.0, f: 2.0, },
    { a: 1.0, b: 0.0, c: 0.75, d: 1.0, e: 0.0, f: 0.0, },
    { a: -1.0, b: 0.0, c: 0.0, d: 1.0, e: 10.0, f: 0.0, },
  ]
  for m in cases {
    let (tx, ty, phi, sx, sy, theta) = m.decompose()
    let back = @c2d.Transform2D::translation(tx, ty)
      .multiply(@c2d.Transform2D::rotation(phi))
      .multiply(@c2d.Transform2D::scaling(sx, sy))
      .multiply(@c2d.Transform2D::rotation(theta))
    assert_true(
      near(back.a, m.a) &&
      near(back.b, m.b) &&
      near(back.c, m.c) &&
      near(back.d, m.d) &&
      near(back.e, m.e) &&
      near(back.f, m.f),
    )
  }
}

///|
test "path points take the transform current when they are added" {
  let ctx = @c2d.Context2D::new()
  ctx.translate(100.0, 0.0)
  ctx.begin_path()
  ctx.rect(0.0, 0.0, 10.0, 10.0)
  // Changing the transform after building the path does not move it.
  ctx.translate(50.0, 0.0)
  ctx.fill()
  let all = cmds(ctx)
  // translate, translate, fill: the path is in the user space at fill time.
  match all[2] {
    FillPath(verbs, _, _) => assert_eq(verbs[0], MoveTo(-50.0, 0.0))
    _ => fail("expected FillPath")
  }
}

///|
test "setTransform / resetTransform / getTransform" {
  let ctx = @c2d.Context2D::new()
  ctx.scale(2.0, 2.0)
  ctx.set_transform({ a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 5.0, f: 6.0, })
  assert_eq(ctx.get_transform(), @c2d.Transform2D::translation(5.0, 6.0))
  ctx.reset_transform()
  assert_true(ctx.get_transform().is_identity())
  ctx.save()
  ctx.rotate(1.0)
  ctx.restore()
  assert_true(ctx.get_transform().is_identity())
}

///|
test "arc / ellipse / roundRect / arcTo build cubic segments" {
  let ctx = @c2d.Context2D::new()
  ctx.begin_path()
  ctx.arc(50.0, 50.0, 20.0, 0.0, 6.283185307179586)
  ctx.fill()
  match cmds(ctx)[0] {
    FillPath(verbs, _, _) => {
      // move + 4 quarter-turn cubics
      assert_eq(verbs.length(), 5)
      match verbs[4] {
        CubicTo(_, _, _, _, x, y) => assert_true(near(x, 70.0) && near(y, 50.0))
        _ => fail("expected CubicTo")
      }
    }
    _ => fail("expected FillPath")
  }
  ctx.clear()
  ctx.begin_path()
  ctx.round_rect(0.0, 0.0, 100.0, 40.0, [8.0])
  ctx.stroke()
  match cmds(ctx)[0] {
    StrokePath(verbs, _, _) => assert_true(verbs.contains(Close))
    _ => fail("expected StrokePath")
  }
  ctx.clear()
  ctx.begin_path()
  ctx.move_to(0.0, 0.0)
  ctx.arc_to(100.0, 0.0, 100.0, 100.0, 20.0)
  ctx.stroke()
  match cmds(ctx)[0] {
    StrokePath(verbs, _, _) => {
      assert_eq(verbs[1], LineTo(80.0, 0.0))
      match verbs[verbs.length() - 1] {
        CubicTo(_, _, _, _, x, y) =>
          assert_true(near(x, 100.0) && near(y, 20.0))
        _ => fail("expected CubicTo")
      }
    }
    _ => fail("expected StrokePath")
  }
}

///|
test "gradients paint paths and rects; global alpha multiplies" {
  let ctx = @c2d.Context2D::new()
  let g = @c2d.CanvasGradient::linear(0.0, 0.0, 100.0, 0.0)
  assert_true(g.add_color_stop(1.0, "blue"))
  assert_true(g.add_color_stop(0.0, "red"))
  assert_false(g.add_color_stop(1.5, "red"))
  ctx.set_fill_gradient(g)
  ctx.set_global_alpha(0.5)
  ctx.fill_rect(0.0, 0.0, 100.0, 20.0)
  match cmds(ctx)[0] {
    FillPath(_, _, LinearGradient(_, _, x1, _, stops)) => {
      assert_eq(x1, 100.0)
      assert_eq(stops.length(), 2)
      assert_eq(stops[0].r, 1.0)
      assert_eq(stops[0].a, 0.5)
    }
    _ => fail("expected a gradient FillPath")
  }
  assert_eq(ctx.fill_style(), None)
}

///|
test "measureText uses the installed host measurer" {
  let ctx = @c2d.Context2D::new()
  ctx.set_font_px(10.0)
  @UiCanvas.install_text_measurer(
    Some(fn(t, size, _w) { t.length().to_double() * size }),
  )
  assert_eq(ctx.measure_text("abcd").width, 40.0)
  // maxWidth squeezes a wider run.
  ctx.fill_text("abcd", 0.0, 0.0, max_width=20.0)
  @UiCanvas.install_text_measurer(None)
  assert_false(@UiCanvas.has_text_measurer())
  let all = cmds(ctx)
  assert_true(all.contains(Scale(0.5, 1.0)))
}

///|
test "dashed stroke stays one dashed path that lowers to on-chunks" {
  let ctx = @c2d.Context2D::new()
  ctx.set_line_dash([8.0, 8.0])
  ctx.begin_path()
  ctx.move_to(0.0, 0.0)
  ctx.line_to(200.0, 0.0)
  ctx.stroke()
  let all = cmds(ctx)
  assert_eq(all.length(), 1)
  let lowered = @UiCanvas.lower_draw_batch(all)
  assert_true(lowered.length() >= 12 && lowered.length() <= 14)
  // An odd dash list repeats.
  ctx.set_line_dash([5.0])
  assert_eq(ctx.line_dash(), [5.0, 5.0])
}
