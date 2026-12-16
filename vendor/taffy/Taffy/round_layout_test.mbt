///|
/// Locks device-pixel rounding (`Double.round` -> `Int`, half-up):
/// 10.5 -> 11, -10.5 -> -10.
test "round_points_to_device scale 1 half-up" {
  assert_eq(@Taffy.round_points_to_device(10.0, 1.0), 10.0)
  assert_eq(@Taffy.round_points_to_device(10.4, 1.0), 10.0)
  assert_eq(@Taffy.round_points_to_device(10.5, 1.0), 11.0)
  assert_eq(@Taffy.round_points_to_device(10.6, 1.0), 11.0)
  assert_eq(@Taffy.round_points_to_device(-10.5, 1.0), -10.0)
}

///|
test "round_points_to_device scale 2" {
  // 10.25 pt × 2 = 20.5 px → 21 → 10.5 pt
  assert_eq(@Taffy.round_points_to_device(10.25, 2.0), 10.5)
  // 10.0 pt × 2 = 20 → 10.0
  assert_eq(@Taffy.round_points_to_device(10.0, 2.0), 10.0)
  // 0.4 pt × 2 = 0.8 → 1 px → 0.5 pt
  assert_eq(@Taffy.round_points_to_device(0.4, 2.0), 0.5)
}

///|
test "round_points_to_device scale 1.5" {
  // 10.0 × 1.5 = 15 → 10.0
  assert_eq(@Taffy.round_points_to_device(10.0, 1.5), 10.0)
  // 10.2 × 1.5 = 15.3 → 15 → 10.0
  assert_eq(@Taffy.round_points_to_device(10.2, 1.5), 10.0)
  // 10.4 × 1.5 = 15.6 → 16 → 16/1.5
  assert_eq(@Taffy.round_points_to_device(10.4, 1.5), 16.0 / 1.5)
}

///|
test "round_points_to_device non_positive scale is identity" {
  assert_eq(@Taffy.round_points_to_device(3.7, 0.0), 3.7)
  assert_eq(@Taffy.round_points_to_device(3.7, -2.0), 3.7)
}

///|
test "points_to_device_pixels mirrors geom" {
  assert_eq(@Taffy.points_to_device_pixels(10.5, 2.0), 21)
  assert_eq(@Taffy.points_to_device_pixels(10.5, 1.0), 11)
  assert_eq(@Taffy.points_to_device_pixels(1.0, 0.0), 0)
}

///|
test "round_layout_box_to_device snaps xywh keeps order z clip" {
  let clip = @Taffy.ClipRect::{ x: 1.0, y: 2.0, w: 3.0, h: 4.0, }
  let box_ : @Taffy.LayoutBox = {
    ..@Taffy.LayoutBox::new(),
    order: 7U,
    z_index: -2,
    x: 10.25,
    y: 0.4,
    width: 10.5,
    height: 3.2,
    clip: Some(clip),
  }
  let rounded = @Taffy.round_layout_box_to_device(box_, 2.0)
  assert_eq(rounded.order, 7U)
  assert_eq(rounded.z_index, -2)
  assert_eq(rounded.x, 10.5)
  assert_eq(rounded.y, 0.5)
  // 10.5 × 2 = 21 → 10.5
  assert_eq(rounded.width, 10.5)
  // 3.2 × 2 = 6.4 → 6 → 3.0
  assert_eq(rounded.height, 3.0)
  assert_eq(rounded.clip, Some(clip))
  // method form
  assert_eq(box_.round_to_device_pixels(2.0), rounded)
}

///|
test "round_layout_box_to_device scale 1 matches roundf on each edge" {
  let box_ : @Taffy.LayoutBox = {
    ..@Taffy.LayoutBox::new(),
    x: 1.4,
    y: 2.5,
    width: 3.6,
    height: 4.5,
  }
  let r = @Taffy.round_layout_box_to_device(box_, 1.0)
  assert_eq(r.x, 1.0)
  assert_eq(r.y, 3.0)
  assert_eq(r.width, 4.0)
  assert_eq(r.height, 5.0)
}

///|
test "snap_pixel 1/64 px and span eliminate seams at 2.625 fractional DPI" {
  // 28.0 * 2.625 = 73.5 -> snaps cleanly to 74 even with float noise
  assert_eq(@Taffy.snap_pixel(28.0, 2.625), 74.0)
  assert_eq(@Taffy.snap_pixel(28.0 - 1.0e-7, 2.625), 74.0)
  assert_eq(@Taffy.snap_pixel(-10.5, 1.0), -10.0)

  // Three adjacent flex boxes of width 10.3 at 2.625x:
  // sum of span widths equals span(0, 30.9, 2.625) with zero subpixel gap.
  let w = 10.3
  let r = 2.625
  let s0 = @Taffy.span(0.0, w, r)
  let s1 = @Taffy.span(w, 2.0 * w, r)
  let s2 = @Taffy.span(2.0 * w, 3.0 * w, r)
  let total = @Taffy.span(0.0, 3.0 * w, r)
  assert_true((s0 + s1 + s2 - total).abs() < 1.0e-12)
}

///|
test "same_snap detects whole-device-pixel scroll shifts" {
  // At 2.0x scale, 10.0pt and 10.5pt differ by 1 whole device pixel.
  assert_true(@Taffy.same_snap(10.0, 4.0, 10.5, 8.0, 2.0))
  // 10.0pt and 10.25pt differ by 0.5 device pixel -> different snap.
  assert_false(@Taffy.same_snap(10.0, 4.0, 10.25, 4.0, 2.0))
}

///|
test "B-P1-02: text pixel-grid ceiling prevents glyph truncation without inflating aligned text" {
  let raw : @Taffy.LayoutBox = {
    order: 0U,
    z_index: 0,
    x: 10.6,
    y: 0.4,
    width: 50.2,
    height: 16.2,
    content_width: 50.2,
    content_height: 16.2,
    clip: None,
  }
  // Scale 1.0: floor left/top, ceil fractional right/bottom -> width >= 50.2, height >= 16.2.
  let r1 = @Taffy.round_text_box_cumulative(raw, 0.0, 0.0, 1.0)
  assert_eq(r1.x, 10.0)
  assert_eq(r1.y, 0.0)
  assert_eq(r1.width, 51.0)
  assert_eq(r1.height, 17.0)
  assert_true(r1.width >= raw.width)
  assert_true(r1.height >= raw.height)
  assert_eq(
    @Taffy.round_box_cumulative_with(raw, 0.0, 0.0, 1.0, is_text=true),
    r1,
  )
  assert_eq(
    @Taffy.round_box_cumulative_with(raw, 0.0, 0.0, 1.0, is_text=false),
    @Taffy.round_box_cumulative(raw, 0.0, 0.0, 1.0),
  )

  // Scale 2.0 (Retina):
  // x: floor(10.6*2)=21, ceil(60.8*2)=122 -> (122-21)/2 = 50.5 >= 50.2.
  // y: floor(0.4*2)=0, ceil(16.6*2)=34 -> (34-0)/2 = 17.0 >= 16.2.
  let r2 = @Taffy.round_text_box_cumulative(raw, 0.0, 0.0, 2.0)
  assert_eq(r2.width, 50.5)
  assert_eq(r2.height, 17.0)
  assert_true(r2.width >= raw.width)
  assert_true(r2.height >= raw.height)
  // With aligned y=0.0 at 2x: ceil(16.2*2)=33 -> 16.5 >= 16.2.
  let r2_y0 = @Taffy.round_text_box_cumulative(
    { ..raw, y: 0.0, },
    0.0,
    0.0,
    2.0,
  )
  assert_eq(r2_y0.height, 16.5)

  // Already pixel-aligned dimensions do NOT inflate by +1px even at fractional origin.
  let aligned_1x : @Taffy.LayoutBox = {
    ..raw,
    x: 10.6,
    width: 50.0,
    height: 16.0,
    content_width: 50.0,
    content_height: 16.0,
  }
  let ra1 = @Taffy.round_text_box_cumulative(aligned_1x, 0.0, 0.0, 1.0)
  assert_eq(ra1.width, 50.0)
  assert_eq(ra1.height, 16.0)

  let aligned_2x : @Taffy.LayoutBox = {
    ..raw,
    x: 10.3,
    width: 50.5,
    height: 16.5,
    content_width: 50.5,
    content_height: 16.5,
  }
  let ra2 = @Taffy.round_text_box_cumulative(aligned_2x, 0.0, 0.0, 2.0)
  assert_eq(ra2.width, 50.5)
  assert_eq(ra2.height, 16.5)

  // End-to-end round_tree_cumulative applies text ceiling to LeafContext leaves automatically.
  let tree = @Taffy.LayoutTree::new()
  let spacer = tree.new_leaf(@Taffy.LayoutStyle::fixed(10.6, 20.0))
  let text_leaf = tree.new_leaf_with_context(
    @Taffy.LayoutStyle::default(),
    @Taffy.LeafContext::new(text="glyph-clip"),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      align_items: @Taffy.AlignItems::FlexStart,
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(40.0),
    },
    [spacer, text_leaf],
  )
  let measure = fn(
    _input : @Taffy.LayoutInput,
    node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    if node == text_leaf {
      @Taffy.LayoutOutput::new(width=50.2, height=16.2)
    } else {
      @Taffy.LayoutOutput::new(width=10.6, height=20.0)
    }
  }
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=200.0, height=40.0),
    measure,
  )
  let rounded_map = tree.round_tree_cumulative(root, 1.0)
  let text_box = rounded_map.get(text_leaf).unwrap()
  assert_true(text_box.width >= 50.2)
  assert_true(text_box.height >= 16.2)
  assert_eq(text_box.width, 51.0)
  assert_eq(text_box.height, 17.0)
  // Non-text leaf still uses standard cumulative rounding.
  let spacer_box = rounded_map.get(spacer).unwrap()
  assert_eq(spacer_box.width, 11.0)
}

///|
test "Taffy cumulative rounding matches formally proved TaffyKernel 1/64-px model" {
  // Exact dyadic ratios (1.0, 2.0, 4.0) avoid IEEE-754 decimal representation noise
  // so q / (64 * ratio) round-trips to q with zero rounding error.
  for ratio in [1.0, 2.0, 4.0] {
    for q in -160..<=160 {
      let v = q.to_double() / (64.0 * ratio)
      let got = @Taffy.snap_pixel(v, ratio)
      let proved = @TaffyKernel.snap_pixel64(q).to_double()
      assert_eq(got, proved)
    }
    for a in [-97, -33, -32, 0, 17, 31, 32, 64, 129] {
      for b in [-64, 0, 32, 85, 192] {
        let va = a.to_double() / (64.0 * ratio)
        let vb = b.to_double() / (64.0 * ratio)
        assert_eq(
          @Taffy.span(va, vb, ratio),
          @TaffyKernel.span64(a, b).to_double() / ratio,
        )
        assert_eq(
          @Taffy.same_snap(va, 0.0, vb, 0.0, ratio),
          @TaffyKernel.frac64_int(a) == @TaffyKernel.frac64_int(b),
        )
      }
    }
  }
}
