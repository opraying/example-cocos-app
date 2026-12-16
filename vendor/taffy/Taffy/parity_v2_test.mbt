/// - **Overlay**: c-procedural — Distilled Rust Taffy 0.16.0 & W3C CSS parity regression tests baked into `moon test` (`native + js`).

///|
fn css_style() -> @Taffy.LayoutStyle {
  {
    ..@Taffy.LayoutStyle::default(),
    flex_direction: @Taffy.Row,
    flex_shrink: 1.0,
    min_width: @Taffy.Auto,
    min_height: @Taffy.Auto,
  }
}

///|
fn css_leaf_measurer(
  input : @Taffy.LayoutInput,
  _node : @Taffy.NodeId,
  _ctx : @Taffy.LeafContext?,
  style : @Taffy.LayoutStyle,
) -> @Taffy.LayoutOutput {
  let (pb_w, pb_h) = @Taffy.style_padding_border_axes(style)
  if input.sizing_mode == @Taffy.ContentSize {
    let w = match input.known_width {
      Some(v) => if v < pb_w { pb_w } else { v }
      None => pb_w
    }
    let h = match input.known_height {
      Some(v) => if v < pb_h { pb_h } else { v }
      None => pb_h
    }
    return @Taffy.LayoutOutput::new(width=w, height=h)
  }
  let pw = match input.parent_width {
    Some(_) => input.parent_width
    None =>
      match input.available.width {
        @Taffy.Definite(v) => Some(v)
        _ => None
      }
  }
  let ph = match input.parent_height {
    Some(_) => input.parent_height
    None =>
      match input.available.height {
        @Taffy.Definite(v) => Some(v)
        _ => None
      }
  }
  let (sw, sh) = @Taffy.style_sized_axes(style, pw, ph)
  let w0 = match input.known_width {
    Some(v) => v
    None =>
      match sw {
        Some(v) => v
        None => pb_w
      }
  }
  let h0 = match input.known_height {
    Some(v) => v
    None =>
      match sh {
        Some(v) => v
        None => pb_h
      }
  }
  @Taffy.LayoutOutput::new(
    width=if w0 < pb_w { pb_w } else { w0 },
    height=if h0 < pb_h { pb_h } else { h0 },
  )
}

///|
test "parity_v2_grid_span2_intrinsic_and_dense_backfill" {
  // Multi-span intrinsic distribution across auto tracks with gap.
  let t1 = @Taffy.LayoutTree::new()
  let a = t1.new_leaf({
    ..css_style(),
    width: @Taffy.Length(30.0),
    height: @Taffy.Length(20.0),
  })
  let b = t1.new_leaf({
    ..css_style(),
    width: @Taffy.Length(30.0),
    height: @Taffy.Length(20.0),
  })
  let sp = t1.new_leaf({
    ..css_style(),
    width: @Taffy.Length(140.0),
    height: @Taffy.Length(25.0),
    grid_column_start: @Taffy.GridLine::line(1),
    grid_column_end: @Taffy.GridLine::line(3),
  })
  let g1 = t1.new_with_children(
    {
      ..css_style(),
      display: @Taffy.Grid,
      column_gap: 20.0,
      grid_template_columns: [
        @Taffy.GridTrackSize::auto(),
        @Taffy.GridTrackSize::auto(),
      ],
      grid_template_rows: [
        @Taffy.GridTrackSize::auto(),
        @Taffy.GridTrackSize::auto(),
      ],
      align_items: @Taffy.AlignItems::Normal,
      justify_items: @Taffy.AlignItems::Normal,
    },
    [a, b, sp],
  )
  let _ = t1.compute_layout_with_measure(
    g1,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  // 140px span minus 20px gap = 120px distributed evenly -> 60px + 60px tracks
  assert_eq(t1.unrounded_layout(g1).width, 140.0)
  assert_eq(t1.unrounded_layout(a).x, 0.0)
  assert_eq(t1.unrounded_layout(b).x, 80.0)
  assert_eq(t1.unrounded_layout(sp).y, 20.0)
  assert_eq(t1.unrounded_layout(sp).width, 140.0)

  // RowDense backfill: two span-2 items leave a 1-col hole in row 0 that item #3 fills.
  let t2 = @Taffy.LayoutTree::new()
  let d0 = t2.new_leaf({
    ..css_style(),
    grid_column_end: @Taffy.GridLine::span(2),
  })
  let d1 = t2.new_leaf({
    ..css_style(),
    grid_column_end: @Taffy.GridLine::span(2),
  })
  let d2 = t2.new_leaf(css_style())
  let d3 = t2.new_leaf(css_style())
  let g2 = t2.new_with_children(
    {
      ..css_style(),
      display: @Taffy.Grid,
      width: @Taffy.Length(300.0),
      grid_auto_flow: @Taffy.RowDense,
      grid_template_columns: [
        @Taffy.GridTrackSize::length(100.0),
        @Taffy.GridTrackSize::length(100.0),
        @Taffy.GridTrackSize::length(100.0),
      ],
      grid_auto_rows: [@Taffy.GridTrackSize::length(30.0)],
      align_items: @Taffy.AlignItems::Normal,
      justify_items: @Taffy.AlignItems::Normal,
    },
    [d0, d1, d2, d3],
  )
  let _ = t2.compute_layout_with_measure(
    g2,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t2.unrounded_layout(d0).x, 0.0)
  assert_eq(t2.unrounded_layout(d0).y, 0.0)
  assert_eq(t2.unrounded_layout(d0).width, 200.0)
  assert_eq(t2.unrounded_layout(d1).x, 0.0)
  assert_eq(t2.unrounded_layout(d1).y, 30.0)
  // d2 backfills (col 2, row 0)!
  assert_eq(t2.unrounded_layout(d2).x, 200.0)
  assert_eq(t2.unrounded_layout(d2).y, 0.0)
  assert_eq(t2.unrounded_layout(d3).x, 200.0)
  assert_eq(t2.unrounded_layout(d3).y, 30.0)
}

///|
test "parity_v2_grid_auto_fit_collapse_negative_lines_and_rtl" {
  // repeat(auto-fit, minmax(80px, 1fr)) collapses 2 empty tracks -> 2 items split 350px!
  let t1 = @Taffy.LayoutTree::new()
  let c0 = t1.new_leaf(css_style())
  let c1 = t1.new_leaf(css_style())
  let g1 = t1.new_with_children(
    {
      ..css_style(),
      display: @Taffy.Grid,
      width: @Taffy.Length(350.0),
      height: @Taffy.Length(80.0),
      column_gap: 10.0,
      grid_template_columns: [
        @Taffy.GridTrackSize::repeat_auto_fit([
          @Taffy.GridTrackSize::minmax(@Taffy.Length(80.0), @Taffy.Fr(1.0)),
        ]),
      ],
      grid_template_rows: [@Taffy.GridTrackSize::length(40.0)],
      align_items: @Taffy.AlignItems::Normal,
      justify_items: @Taffy.AlignItems::Normal,
    },
    [c0, c1],
  )
  let _ = t1.compute_layout_with_measure(
    g1,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t1.unrounded_layout(c0).x, 0.0)
  assert_eq(t1.unrounded_layout(c0).width, 170.0)
  assert_eq(t1.unrounded_layout(c1).x, 180.0)
  assert_eq(t1.unrounded_layout(c1).width, 170.0)

  // RTL Grid columns align to the RIGHT edge when tracks < container width.
  let t2 = @Taffy.LayoutTree::new()
  let r0 = t2.new_leaf(css_style())
  let r1 = t2.new_leaf(css_style())
  let r2 = t2.new_leaf(css_style())
  let g2 = t2.new_with_children(
    {
      ..css_style(),
      display: @Taffy.Grid,
      width: @Taffy.Length(300.0),
      height: @Taffy.Length(80.0),
      writing_direction: @Taffy.Rtl,
      column_gap: 10.0,
      grid_template_columns: [
        @Taffy.GridTrackSize::length(60.0),
        @Taffy.GridTrackSize::length(100.0),
        @Taffy.GridTrackSize::length(80.0),
      ],
      grid_template_rows: [@Taffy.GridTrackSize::length(40.0)],
      align_items: @Taffy.AlignItems::Normal,
      justify_items: @Taffy.AlignItems::Normal,
    },
    [r0, r1, r2],
  )
  let _ = t2.compute_layout_with_measure(
    g2,
    @Taffy.SizeSpace::definite(width=300.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t2.unrounded_layout(r0).x, 240.0)
  assert_eq(t2.unrounded_layout(r1).x, 130.0)
  assert_eq(t2.unrounded_layout(r2).x, 40.0)
}

///|
test "parity_v2_flexbox_balanced_taffy_696_937_1151_and_fit_content" {
  // FlexWrap::Balanced splits 4 x 60px items in 220px container into 2+2 (not 3+1).
  let t1 = @Taffy.LayoutTree::new()
  let items : Array[@Taffy.NodeId] = []
  for _ in 0..<4 {
    items.push(
      t1.new_leaf({
        ..css_style(),
        width: @Taffy.Length(60.0),
        height: @Taffy.Length(20.0),
      }),
    )
  }
  let root1 = t1.new_with_children(
    {
      ..css_style(),
      width: @Taffy.Length(220.0),
      height: @Taffy.Length(120.0),
      flex_wrap: @Taffy.Balanced,
      column_gap: 10.0,
      row_gap: 8.0,
      align_content: @Taffy.FlexStart,
    },
    items,
  )
  let _ = t1.compute_layout_with_measure(
    root1,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t1.unrounded_layout(items[0]).y, 0.0)
  assert_eq(t1.unrounded_layout(items[1]).y, 0.0)
  assert_eq(t1.unrounded_layout(items[2]).y, 28.0)
  assert_eq(t1.unrounded_layout(items[3]).y, 28.0)

  // Taffy #696 / #937 / #1151: overflow preserves gap and unsafe Center/FlexEnd offsets.
  let t2 = @Taffy.LayoutTree::new()
  let o0 = t2.new_leaf({
    ..css_style(),
    width: @Taffy.Length(70.0),
    height: @Taffy.Length(20.0),
    flex_shrink: 0.0,
  })
  let o1 = t2.new_leaf({
    ..css_style(),
    width: @Taffy.Length(70.0),
    height: @Taffy.Length(20.0),
    flex_shrink: 0.0,
  })
  let root2 = t2.new_with_children(
    {
      ..css_style(),
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(60.0),
      column_gap: 10.0,
      justify_content: @Taffy.AlignContent::Center,
    },
    [o0, o1],
  )
  let _ = t2.compute_layout_with_measure(
    root2,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  // Total = 70 + 10 + 70 = 150, free = -50 -> center offset = -25!
  assert_eq(t2.unrounded_layout(o0).x, -25.0)
  assert_eq(t2.unrounded_layout(o1).x, 55.0)

  // fit-content(80px) on wrapping flex row [50, 50] resolves to 80px (Taffy determine_container_main_size).
  let t3 = @Taffy.LayoutTree::new()
  let k0 = t3.new_leaf({
    ..css_style(),
    width: @Taffy.Length(50.0),
    height: @Taffy.Length(20.0),
  })
  let k1 = t3.new_leaf({
    ..css_style(),
    width: @Taffy.Length(50.0),
    height: @Taffy.Length(20.0),
  })
  let inner = t3.new_with_children(
    { ..css_style(), width: @Taffy.FitContent(80.0), flex_wrap: @Taffy.Wrap, },
    [k0, k1],
  )
  let outer = t3.new_with_children(
    {
      ..css_style(),
      width: @Taffy.Length(300.0),
      height: @Taffy.Length(100.0),
      align_items: @Taffy.AlignItems::FlexStart,
    },
    [inner],
  )
  let _ = t3.compute_layout_with_measure(
    outer,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t3.unrounded_layout(inner).width, 80.0)
  assert_eq(t3.unrounded_layout(inner).height, 40.0)
}

///|
test "parity_v2_block_empty_collapse_multi_float_and_oof_static_align" {
  // Empty nested self-collapsing block propagates max(10, 30, 20, 25, 15, 5) = 30px margin!
  let t1 = @Taffy.LayoutTree::new()
  let b0 = t1.new_leaf({
    ..css_style(),
    display: @Taffy.Block,
    height: @Taffy.Length(20.0),
    margin: { top: 0.0, right: 0.0, bottom: 10.0, left: 0.0, },
  })
  let empty_leaf = t1.new_leaf({
    ..css_style(),
    display: @Taffy.Block,
    height: @Taffy.Length(0.0),
    margin: { top: 20.0, right: 0.0, bottom: 25.0, left: 0.0, },
  })
  let empty_wrap = t1.new_with_children(
    {
      ..css_style(),
      display: @Taffy.Block,
      margin: { top: 30.0, right: 0.0, bottom: 15.0, left: 0.0, },
    },
    [empty_leaf],
  )
  let b1 = t1.new_leaf({
    ..css_style(),
    display: @Taffy.Block,
    height: @Taffy.Length(20.0),
    margin: { top: 5.0, right: 0.0, bottom: 0.0, left: 0.0, },
  })
  let root1 = t1.new_with_children(
    { ..css_style(), display: @Taffy.Block, width: @Taffy.Length(200.0), },
    [b0, empty_wrap, b1],
  )
  let _ = t1.compute_layout_with_measure(
    root1,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t1.unrounded_layout(b0).y, 0.0)
  assert_eq(t1.unrounded_layout(b1).y, 50.0)
  assert_eq(t1.unrounded_layout(root1).height, 70.0)

  // Multi-float horizontal fit + wrap + clear.
  let t2 = @Taffy.LayoutTree::new()
  let f0 = t2.new_leaf({
    ..css_style(),
    display: @Taffy.Block,
    width: @Taffy.Length(70.0),
    height: @Taffy.Length(30.0),
    css_float: @Taffy.FloatLeft,
  })
  let f1 = t2.new_leaf({
    ..css_style(),
    display: @Taffy.Block,
    width: @Taffy.Length(80.0),
    height: @Taffy.Length(40.0),
    css_float: @Taffy.FloatLeft,
  })
  let f2 = t2.new_leaf({
    ..css_style(),
    display: @Taffy.Block,
    width: @Taffy.Length(70.0),
    height: @Taffy.Length(25.0),
    css_float: @Taffy.FloatLeft,
  })
  let root2 = t2.new_with_children(
    { ..css_style(), display: @Taffy.Block, width: @Taffy.Length(200.0), },
    [f0, f1, f2],
  )
  let _ = t2.compute_layout_with_measure(
    root2,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  // f0(0..70, 0..30), f1(70..150, 0..40), f2(70w) cannot fit beside f1 (only 50px left)
  // nor to the left of earlier left-float f1 (CSS2 §9.5.1 rule 2), so drops to y=40!
  assert_eq(t2.unrounded_layout(f0).x, 0.0)
  assert_eq(t2.unrounded_layout(f1).x, 70.0)
  assert_eq(t2.unrounded_layout(f2).y, 40.0)
  assert_eq(t2.unrounded_layout(root2).height, 65.0)

  // OOF static-position alignment in centered Flex + inset+margin:auto centering + scrollable overflow.
  let t3 = @Taffy.LayoutTree::new()
  let oof_static = t3.new_leaf({
    ..css_style(),
    position: @Taffy.Absolute,
    width: @Taffy.Length(50.0),
    height: @Taffy.Length(30.0),
  })
  let oof_auto = t3.new_leaf({
    ..css_style(),
    position: @Taffy.Absolute,
    width: @Taffy.Length(60.0),
    height: @Taffy.Length(40.0),
    inset: {
      top: @Taffy.Length(10.0),
      right: @Taffy.Length(10.0),
      bottom: @Taffy.Length(10.0),
      left: @Taffy.Length(10.0),
    },
    margin_auto: { top: true, right: true, bottom: true, left: true, },
  })
  let root3 = t3.new_with_children(
    {
      ..css_style(),
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(120.0),
      justify_content: @Taffy.AlignContent::Center,
      align_items: @Taffy.AlignItems::Center,
      overflow_x: @Taffy.Scroll,
      overflow_y: @Taffy.Scroll,
    },
    [oof_static, oof_auto],
  )
  let _ = t3.compute_layout_with_measure(
    root3,
    @Taffy.SizeSpace::definite(width=400.0, height=300.0),
    css_leaf_measurer,
  )
  assert_eq(t3.unrounded_layout(oof_static).x, 75.0)
  assert_eq(t3.unrounded_layout(oof_static).y, 45.0)
  assert_eq(t3.unrounded_layout(oof_auto).x, 70.0)
  assert_eq(t3.unrounded_layout(oof_auto).y, 40.0)
  assert_eq(t3.unrounded_layout(root3).content_width, 200.0)
  assert_eq(t3.unrounded_layout(root3).content_height, 120.0)
}
