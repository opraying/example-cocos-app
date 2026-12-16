/// - **Overlay**: c-procedural — Distilled C++ Yoga (`YGDirtyMarkingTest`, `YGRelayoutTest`, `YGTreeMutationTest`, `YGMeasureCacheTest`), Rust Taffy (`adversarial_styles`, `relayout`, `caching`), and WPT Ahem text/baseline golden invariants baked into `moon test` (`native + js`).

///|
fn assert_near_inv(
  actual : Double,
  expected : Double,
  eps~ : Double = 0.05,
) -> Unit raise {
  let diff = if actual >= expected {
    actual - expected
  } else {
    expected - actual
  }
  if diff > eps {
    fail("expected \{expected}, got \{actual} (diff=\{diff})")
  }
}

///|
fn ahem_test_measure(
  input : @Taffy.LayoutInput,
  _node : @Taffy.NodeId,
  ctx : @Taffy.LeafContext?,
  style : @Taffy.LayoutStyle,
) -> @Taffy.LayoutOutput {
  let pad = @Taffy.resolve_style_padding(style, input.parent_width, None)
  let brd = @Taffy.resolve_style_border(style, input.parent_width, None)
  let pb_w = pad.horizontal() + brd.horizontal()
  let pb_h = pad.vertical() + brd.vertical()
  let (sw, sh) = @Taffy.style_sized_axes(
    style,
    input.parent_width,
    input.parent_height,
  )
  let text = match ctx {
    Some(c) => c.text
    None => ""
  }
  if text.length() == 0 {
    let w = match input.known_width {
      Some(v) => v
      None =>
        match sw {
          Some(v) => v
          None => pb_w
        }
    }
    let h = match input.known_height {
      Some(v) => v
      None =>
        match sh {
          Some(v) => v
          None => pb_h
        }
    }
    return @Taffy.LayoutOutput::new(
      width=if w < pb_w { pb_w } else { w },
      height=if h < pb_h { pb_h } else { h },
    )
  }
  let words : Array[Int32] = []
  let mut cur = 0
  for c in text {
    if c == '\u{200B}' {
      words.push(cur)
      cur = 0
    } else {
      cur += 1
    }
  }
  words.push(cur)
  let mut min_w = 0
  let mut max_w = 0
  for w in words {
    if w > min_w {
      min_w = w
    }
    max_w += w
  }
  let min_px = min_w.to_double() * 10.0
  let max_px = max_w.to_double() * 10.0
  let avail_inner_w = match input.known_width {
    Some(kw) => kw - pb_w
    None =>
      match sw {
        Some(v) => v - pb_w
        None =>
          match input.available.width {
            @Taffy.MinContent => min_px
            @Taffy.MaxContent => max_px
            @Taffy.Definite(a) => {
              let inner = a - pb_w
              if inner < max_px {
                inner
              } else {
                max_px
              }
            }
          }
      }
  }
  let used_inner_w = if avail_inner_w > min_px { avail_inner_w } else { min_px }
  let cap = (used_inner_w / 10.0).floor().to_int()
  let mut lines = 1
  let mut run = 0
  for w in words {
    if run + w > cap {
      if run > 0 {
        lines += 1
      }
      run = w
    } else {
      run += w
    }
  }
  let meas_h = lines.to_double() * 10.0
  let w = match input.known_width {
    Some(v) => v
    None =>
      match sw {
        Some(v) => v
        None => used_inner_w + pb_w
      }
  }
  let h = match input.known_height {
    Some(v) => v
    None =>
      match sh {
        Some(v) => v
        None => meas_h + pb_h
      }
  }
  {
    ..@Taffy.LayoutOutput::new(
      width=if w < pb_w { pb_w } else { w },
      height=if h < pb_h { pb_h } else { h },
    ),
    first_baseline: Some(pad.top + brd.top + 8.0),
  }
}

///|
test "Yoga YGDirtyMarkingTest: dirty propagation and no-op style set idempotence" {
  let tree = @Taffy.LayoutTree::new()
  let c0 = tree.new_leaf(@Taffy.LayoutStyle::fixed(50.0, 20.0))
  let c1 = tree.new_leaf(@Taffy.LayoutStyle::fixed(50.0, 20.0))
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      align_items: @Taffy.FlexStart,
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(100.0),
    },
    [c0, c1],
  )
  let avail = @Taffy.SizeSpace::definite(width=100.0, height=100.0)
  ignore(
    tree.compute_layout_with_measure(root, avail, @Taffy.default_leaf_measure),
  )
  assert_false(tree.dirty(root))
  assert_false(tree.dirty(c0))
  assert_false(tree.dirty(c1))

  // Setting identical style must NOT dirty node or parent
  tree.set_style(c0, @Taffy.LayoutStyle::fixed(50.0, 20.0))
  assert_false(tree.dirty(c0))
  assert_false(tree.dirty(c1))
  assert_false(tree.dirty(root))

  // Mutating c0 width dirties c0 and propagates up to root, leaving sibling c1 clean
  tree.set_style(c0, @Taffy.LayoutStyle::fixed(20.0, 20.0))
  assert_true(tree.dirty(c0))
  assert_false(tree.dirty(c1))
  assert_true(tree.dirty(root))

  ignore(
    tree.compute_layout_with_measure(root, avail, @Taffy.default_leaf_measure),
  )
  assert_false(tree.dirty(root))
  assert_false(tree.dirty(c0))
  assert_false(tree.dirty(c1))
  assert_eq(tree.unrounded_layout(c0).width, 20.0)
  assert_eq(tree.unrounded_layout(c1).x, 20.0)
}

///|
test "Yoga YGTreeMutationTest: set_children add, empty, replace, and reorder owners" {
  let tree = @Taffy.LayoutTree::new()
  let root = tree.new_leaf(@Taffy.LayoutStyle::css_default())
  let c0 = tree.new_leaf(@Taffy.LayoutStyle::fixed(10.0, 10.0))
  let c1 = tree.new_leaf(@Taffy.LayoutStyle::fixed(20.0, 10.0))
  let c2 = tree.new_leaf(@Taffy.LayoutStyle::fixed(30.0, 10.0))
  let c3 = tree.new_leaf(@Taffy.LayoutStyle::fixed(40.0, 10.0))

  // Add [c0, c1]
  tree.set_children(root, [c0, c1])
  assert_eq(tree.children(root), [c0, c1])
  assert_eq(tree.parent(c0), Some(root))
  assert_eq(tree.parent(c1), Some(root))

  // Clear to empty detaches owners
  tree.set_children(root, [])
  assert_eq(tree.children(root), [])
  assert_eq(tree.parent(c0), None)
  assert_eq(tree.parent(c1), None)

  // Replace [c0, c1, c2] -> [c2, c1, c3] preserves common owners and detaches c0
  tree.set_children(root, [c0, c1, c2])
  tree.set_children(root, [c2, c1, c3])
  assert_eq(tree.children(root), [c2, c1, c3])
  assert_eq(tree.parent(c0), None)
  assert_eq(tree.parent(c1), Some(root))
  assert_eq(tree.parent(c2), Some(root))
  assert_eq(tree.parent(c3), Some(root))

  // Layout reflects new order [30, 20, 40]
  ignore(
    tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=200.0, height=50.0),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_eq(tree.unrounded_layout(c2).x, 0.0)
  assert_eq(tree.unrounded_layout(c1).x, 30.0)
  assert_eq(tree.unrounded_layout(c3).x, 50.0)
}

///|
test "Yoga YGRelayoutTest: flex-basis percentage invalidation and DPR rounding stability" {
  // 1. dont_cache_computed_flex_basis_between_layouts:
  //    Available height changes from MaxContent -> Definite(100) must resolve 100% flex-basis.
  let t1 = @Taffy.LayoutTree::new()
  let child = t1.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    flex_basis: @Taffy.Percent(1.0),
  })
  let root = t1.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      flex_direction: @Taffy.Column,
      width: @Taffy.Percent(1.0),
      height: @Taffy.Percent(1.0),
    },
    [child],
  )
  ignore(
    t1.compute_layout_with_measure(
      root,
      { width: @Taffy.Definite(100.0), height: @Taffy.MaxContent, },
      @Taffy.default_leaf_measure,
    ),
  )
  ignore(
    t1.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=100.0, height=100.0),
      @Taffy.default_leaf_measure,
    ),
  )
  assert_near_inv(t1.unrounded_layout(child).height, 100.0)

  // 2. relayout_of_unchanged_tree keeps identical rounded boxes at 1x, 2x, 3x DPR
  for dpr in [1.0, 2.0, 3.0] {
    let t2 = @Taffy.LayoutTree::new()
    let leaf = t2.new_leaf_with_context(
      {
        ..@Taffy.LayoutStyle::css_default(),
        margin: { top: 0.0, right: 0.0, bottom: 0.0, left: 1024.7, },
        width: @Taffy.Length(1024.3),
        height: @Taffy.Length(20.0),
      },
      @Taffy.LeafContext::new(text="hi"),
    )
    let r2 = t2.new_with_children(@Taffy.LayoutStyle::css_default(), [leaf])
    let sp : @Taffy.SizeSpace = {
      width: @Taffy.MaxContent,
      height: @Taffy.MaxContent,
    }
    ignore(t2.compute_layout_with_measure(r2, sp, ahem_test_measure))
    let r_first = t2.round_tree_cumulative(r2, dpr).get(leaf).unwrap()
    ignore(t2.compute_layout_with_measure(r2, sp, ahem_test_measure))
    let r_second = t2.round_tree_cumulative(r2, dpr).get(leaf).unwrap()
    assert_eq(r_first, r_second)
  }
}

///|
test "Yoga YGMeasureCacheTest: unchanged relayout performs zero redundant measure calls" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf_with_context(
    { ..@Taffy.LayoutStyle::css_default(), flex_shrink: 1.0, },
    @Taffy.LeafContext::new(text="HH\u{200B}HH\u{200B}HH\u{200B}HH"),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(60.0),
      height: @Taffy.Length(80.0),
    },
    [leaf],
  )
  let calls : Ref[Int32] = Ref(0)
  let counting_measure = fn(
    input : @Taffy.LayoutInput,
    node : @Taffy.NodeId,
    ctx : @Taffy.LeafContext?,
    style : @Taffy.LayoutStyle,
  ) {
    calls.val += 1
    ahem_test_measure(input, node, ctx, style)
  }
  let avail = @Taffy.SizeSpace::definite(width=60.0, height=80.0)
  ignore(tree.compute_layout_with_measure(root, avail, counting_measure))
  let first_calls = calls.val
  assert_true(first_calls > 0)
  // Expect Ahem wrap into 2 lines inside 60px (each "HH" = 20px, 3*20=60 fits 3 words -> 2 lines = 20px tall)
  assert_near_inv(tree.unrounded_layout(leaf).width, 60.0)

  // Repeat layout on unchanged tree: must hit cache and invoke measure 0 more times
  ignore(tree.compute_layout_with_measure(root, avail, counting_measure))
  assert_eq(calls.val, first_calls)
}

///|
test "Taffy hand_written/relayout: toggle_root_display_none and toggle_child_display_none" {
  let tree = @Taffy.LayoutTree::new()
  let hidden = {
    ..@Taffy.LayoutStyle::css_default(),
    display: @Taffy.DisplayNone,
    width: @Taffy.Length(100.0),
    height: @Taffy.Length(100.0),
  }
  let shown = {
    ..@Taffy.LayoutStyle::css_default(),
    display: @Taffy.Flex,
    width: @Taffy.Length(100.0),
    height: @Taffy.Length(100.0),
  }
  let root = tree.new_leaf(hidden)
  let sp : @Taffy.SizeSpace = {
    width: @Taffy.MaxContent,
    height: @Taffy.MaxContent,
  }
  ignore(
    tree.compute_layout_with_measure(root, sp, @Taffy.default_leaf_measure),
  )
  assert_eq(tree.unrounded_layout(root).width, 0.0)
  assert_eq(tree.unrounded_layout(root).height, 0.0)

  tree.set_style(root, shown)
  ignore(
    tree.compute_layout_with_measure(root, sp, @Taffy.default_leaf_measure),
  )
  assert_eq(tree.unrounded_layout(root).width, 100.0)
  assert_eq(tree.unrounded_layout(root).height, 100.0)

  tree.set_style(root, hidden)
  ignore(
    tree.compute_layout_with_measure(root, sp, @Taffy.default_leaf_measure),
  )
  assert_eq(tree.unrounded_layout(root).width, 0.0)
  assert_eq(tree.unrounded_layout(root).height, 0.0)
}

///|
test "Taffy hand_written/adversarial_styles: non-finite fr/sizes, 0-span, huge lines, negative space terminate" {
  let nan = 0.0 / 0.0
  let inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0

  // 1. Non-finite flex factors in CSS Grid must terminate without infinite loop
  for fr_val in [nan, inf, neg_inf, 0.0, -2.0] {
    let tree = @Taffy.LayoutTree::new()
    let child = tree.new_leaf(@Taffy.LayoutStyle::fixed(10.0, 10.0))
    let root = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::css_default(),
        display: @Taffy.Grid,
        grid_template_columns: [
          @Taffy.GridTrackSize::minmax(@Taffy.Auto, @Taffy.Fr(fr_val)),
        ],
      },
      [child],
    )
    ignore(
      tree.compute_layout_with_measure(
        root,
        @Taffy.SizeSpace::definite(width=100.0, height=100.0),
        @Taffy.default_leaf_measure,
      ),
    )
    let b = tree.unrounded_layout(child)
    assert_false(b.width.is_nan() || b.height.is_nan())
  }

  // 2. Non-finite grid container width terminates
  for w in [nan, inf, -50.0] {
    let tree = @Taffy.LayoutTree::new()
    let child = tree.new_leaf(@Taffy.LayoutStyle::css_default())
    let root = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::css_default(),
        display: @Taffy.Grid,
        width: @Taffy.Length(w),
        height: @Taffy.Length(100.0),
        grid_template_columns: [
          @Taffy.GridTrackSize::repeat_count(2, [@Taffy.GridTrackSize::fr(1.0)]),
        ],
      },
      [child],
    )
    ignore(
      tree.compute_layout_with_measure(
        root,
        @Taffy.SizeSpace::definite(width=100.0, height=100.0),
        @Taffy.default_leaf_measure,
      ),
    )
  }

  // 3. Unresolvable named line + span 0 + extreme line numbers terminate in LTR & RTL
  for dir in [@Taffy.Ltr, @Taffy.Rtl] {
    let tree = @Taffy.LayoutTree::new()
    let child = tree.new_leaf({
      ..@Taffy.LayoutStyle::css_default(),
      grid_column_start: @Taffy.GridLine::named("does-not-exist"),
      grid_column_end: @Taffy.GridLine::span(0),
      grid_row_start: @Taffy.GridLine::line(-30000),
      grid_row_end: @Taffy.GridLine::line(15000),
    })
    let root = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::css_default(),
        display: @Taffy.Grid,
        writing_direction: dir,
      },
      [child],
    )
    ignore(
      tree.compute_layout_with_measure(
        root,
        @Taffy.SizeSpace::definite(width=100.0, height=100.0),
        @Taffy.default_leaf_measure,
      ),
    )
  }

  // 4. Negative available space across Flex, Grid, Block
  for disp in [@Taffy.Flex, @Taffy.Grid, @Taffy.Block] {
    let tree = @Taffy.LayoutTree::new()
    let child = tree.new_leaf({
      ..@Taffy.LayoutStyle::css_default(),
      flex_grow: 1.0,
      flex_shrink: 1.0,
      padding: @Taffy.Edges::all(8.0),
    })
    let root = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::css_default(),
        display: disp,
        padding: @Taffy.Edges::all(20.0),
      },
      [child],
    )
    ignore(
      tree.compute_layout_with_measure(
        root,
        @Taffy.SizeSpace::definite(width=-10.0, height=-10.0),
        @Taffy.default_leaf_measure,
      ),
    )
    let b = tree.unrounded_layout(child)
    assert_false(b.width.is_nan() || b.height.is_nan())
  }
}

///|
test "WPT Ahem text wrapping and cross-item baseline alignment" {
  let tree = @Taffy.LayoutTree::new()
  // Item A: top padding 12px + 1-line Ahem text => baseline = 12 + 8 = 20px
  let a = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::css_default(),
      padding: { top: 12.0, right: 0.0, bottom: 0.0, left: 0.0, },
    },
    @Taffy.LeafContext::new(text="HHH"),
  )
  // Item B: top padding 2px + 1-line Ahem text => baseline = 2 + 8 = 10px -> shifted down by 10px
  let b = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::css_default(),
      padding: { top: 2.0, right: 0.0, bottom: 0.0, left: 0.0, },
    },
    @Taffy.LeafContext::new(text="HHHH"),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::css_default(),
      align_items: @Taffy.Baseline,
      width: @Taffy.Length(200.0),
    },
    [a, b],
  )
  ignore(
    tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=200.0, height=200.0),
      ahem_test_measure,
    ),
  )
  let la = tree.unrounded_layout(a)
  let lb = tree.unrounded_layout(b)
  assert_near_inv(la.y, 0.0)
  assert_near_inv(lb.y, 10.0)
  assert_near_inv(la.width, 30.0)
  assert_near_inv(lb.width, 40.0)
}

///|
test "FV-M5: fixed descendant mutating inside a relayout boundary must dirty outer fixed CB" {
  let tree = @Taffy.LayoutTree::new()
  // Fixed child inside a fixed-size non-shrinking flex item (relayout boundary,
  // NOT a fixed containing block since transform/filter/contain are unset).
  let fixed_child = tree.new_leaf({
    ..@Taffy.LayoutStyle::css_default(),
    position: @Taffy.Fixed,
    width: @Taffy.Length(50.0),
    height: @Taffy.Length(30.0),
    inset: {
      top: @Taffy.Length(10.0),
      left: @Taffy.Length(20.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
    },
  })
  let boundary = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      position: @Taffy.Relative,
      width: @Taffy.Length(100.0),
      height: @Taffy.Length(100.0),
      flex_shrink: 0.0,
    },
    [fixed_child],
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      width: @Taffy.Length(400.0),
      height: @Taffy.Length(300.0),
    },
    [boundary],
  )
  let vp = @Taffy.SizeSpace::definite(width=400.0, height=300.0)
  ignore(
    tree.compute_layout_with_measure(root, vp, @Taffy.default_leaf_measure),
  )
  assert_near_inv(tree.unrounded_layout(fixed_child).width, 50.0)
  assert_near_inv(tree.unrounded_layout(fixed_child).x, 20.0)
  // Mutate the fixed descendant's width and left inset — boundary itself still
  // measures 100x100, so boundary relayout MUST NOT swallow the escaping Fixed OOF!
  tree.set_style(fixed_child, {
    ..tree.style(fixed_child),
    width: @Taffy.Length(180.0),
    inset: {
      top: @Taffy.Length(10.0),
      left: @Taffy.Length(60.0),
      right: @Taffy.Auto,
      bottom: @Taffy.Auto,
    },
  })
  ignore(
    tree.compute_layout_with_measure(root, vp, @Taffy.default_leaf_measure),
  )
  assert_near_inv(tree.unrounded_layout(fixed_child).width, 180.0)
  assert_near_inv(tree.unrounded_layout(fixed_child).x, 60.0)
}

///|
test "FV-M5b: overflow:clip relayout boundary changing inner baseline must dirty baseline-aligned ancestor" {
  let tree = @Taffy.LayoutTree::new()
  // Child inside an overflow:clip boundary (Clip is NOT a scroll container so
  // its first_baseline comes from its inner child, not its bottom edge).
  let inner = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(60.0),
      height: @Taffy.Length(20.0),
      margin: { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, },
    },
    @Taffy.LeafContext::new(text="HH"),
  )
  let clip_boundary = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      position: @Taffy.Relative,
      width: @Taffy.Length(80.0),
      height: @Taffy.Length(80.0),
      flex_shrink: 0.0,
      overflow_x: @Taffy.Clip,
      overflow_y: @Taffy.Clip,
    },
    [inner],
  )
  // Wrap clip_boundary in a non-baseline column so clip_boundary qualifies as a
  // relayout boundary, then place that column inside an outer baseline-aligned row!
  let mid_col = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(80.0),
      height: @Taffy.Length(80.0),
    },
    [clip_boundary],
  )
  let sibling = tree.new_leaf_with_context(
    {
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(40.0),
      height: @Taffy.Length(40.0),
    },
    @Taffy.LeafContext::new(text="HH"),
  )
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_row(),
      align_items: @Taffy.Baseline,
      width: @Taffy.Length(200.0),
      height: @Taffy.Length(200.0),
    },
    [mid_col, sibling],
  )
  let vp = @Taffy.SizeSpace::definite(width=200.0, height=200.0)
  let measure = fn(
    _input : @Taffy.LayoutInput,
    node : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _style : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    if node == sibling {
      @Taffy.LayoutOutput::with_baseline(width=40.0, height=40.0, Some(30.0))
    } else {
      @Taffy.LayoutOutput::with_baseline(width=60.0, height=20.0, Some(10.0))
    }
  }
  ignore(tree.compute_layout_with_measure(root, vp, measure))
  // Initially: mid_col baseline = 10, sibling baseline = 30 -> mid_col.y = 20, sibling.y = 0.
  assert_near_inv(tree.unrounded_layout(mid_col).y, 20.0)
  assert_near_inv(tree.unrounded_layout(sibling).y, 0.0)
  // Push inner down by margin-top: 35px -> clip_boundary's first_baseline becomes 45 (> 30)!
  // clip_boundary's outer size (80x80) is unchanged, and overflow is Clip on both axes.
  tree.set_style(inner, {
    ..tree.style(inner),
    margin: { top: 35.0, right: 0.0, bottom: 0.0, left: 0.0, },
  })
  ignore(tree.compute_layout_with_measure(root, vp, measure))
  // Now: mid_col baseline = 45, sibling baseline = 30 -> mid_col.y = 0, sibling.y = 15!
  assert_near_inv(tree.unrounded_layout(mid_col).y, 0.0)
  assert_near_inv(tree.unrounded_layout(sibling).y, 15.0)
}

///|
test "FV-M6: flex item that can grow / percent-clamp / aspect-transfer is not a relayout boundary" {
  // A relayout boundary must have its size fixed by its own style alone
  // (mirroring `placed_by_insets` for Absolute boxes). Three variants
  // break that: flex_grow > 0 (used main size depends on container free
  // space), min-width: % (used size depends on container inline size),
  // and aspect-ratio (one axis can transfer through the other when a
  // clamp applies). A descendant mutation must therefore dirty the
  // flex-container root instead of stopping at the item.
  for variant in 0..<3 {
    let tree = @Taffy.LayoutTree::new()
    let inner = tree.new_leaf({
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(10.0),
      height: @Taffy.Length(10.0),
    })
    let boundary = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::flex_column(),
        position: @Taffy.Relative,
        width: @Taffy.Length(100.0),
        height: @Taffy.Length(100.0),
        flex_shrink: 0.0,
        flex_grow: if variant == 0 {
          1.0
        } else {
          0.0
        },
        min_width: if variant == 1 {
          @Taffy.Percent(0.5)
        } else {
          @Taffy.Auto
        },
        aspect_ratio: if variant == 2 {
          Some(1.0)
        } else {
          None
        },
      },
      [inner],
    )
    let root = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::flex_row(),
        width: @Taffy.Length(400.0),
        height: @Taffy.Length(300.0),
      },
      [boundary],
    )
    let vp = @Taffy.SizeSpace::definite(width=400.0, height=300.0)
    ignore(
      tree.compute_layout_with_measure(root, vp, @Taffy.default_leaf_measure),
    )
    assert_false(tree.dirty(root))
    tree.set_style(inner, { ..tree.style(inner), width: @Taffy.Length(20.0), })
    assert_true(tree.dirty(boundary))
    assert_true(tree.dirty(root))
  }
}

///|
test "baseline probe under ComputeSize does not clobber cached PerformLayout child positions" {
  fn build_baseline_tree() -> (
    @Taffy.LayoutTree,
    @Taffy.NodeId,
    @Taffy.NodeId,
    @Taffy.NodeId,
    @Taffy.NodeId,
  ) {
    let tree = @Taffy.LayoutTree::new()
    let leaf1 = tree.new_leaf({
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(40.0),
      height: @Taffy.Length(20.0),
    })
    let inner_leaf = tree.new_leaf({
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(60.0),
      height: @Taffy.Length(24.0),
    })
    let nested = tree.new_with_children(
      { ..@Taffy.LayoutStyle::flex_row(), padding: @Taffy.Edges::all(4.0), },
      [inner_leaf],
    )
    let leaf2 = tree.new_leaf({
      ..@Taffy.LayoutStyle::css_default(),
      width: @Taffy.Length(30.0),
      height: @Taffy.Length(18.0),
    })
    // Fixed-width align-items:baseline row acts as an outside-resize cache hit
    // when its outer column changes width, while the outer column still probes
    // it under ComputeSize during flex cross/main resolution.
    let row = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::flex_row(),
        width: @Taffy.Length(260.0),
        align_items: @Taffy.AlignItems::Baseline,
        column_gap: 10.0,
      },
      [leaf1, nested, leaf2],
    )
    let root = tree.new_with_children(
      { ..@Taffy.LayoutStyle::flex_column(), width: @Taffy.Percent(1.0), },
      [row],
    )
    (tree, root, leaf1, nested, leaf2)
  }

  let (inc, inc_root, inc_l1, inc_nested, inc_l2) = build_baseline_tree()
  ignore(
    inc.compute_layout_with_measure(
      inc_root,
      @Taffy.SizeSpace::definite(width=1280.0, height=800.0),
      @Taffy.default_leaf_measure,
    ),
  )
  // Resize outer viewport: outer column probes row with ComputeSize, then PerformLayout
  // hits row's cached PerformLayout slot. None of leaf1/nested/leaf2 may collapse to (0,0).
  ignore(
    inc.compute_layout_with_measure(
      inc_root,
      @Taffy.SizeSpace::definite(width=960.0, height=700.0),
      @Taffy.default_leaf_measure,
    ),
  )

  let (fresh, f_root, f_l1, f_nested, f_l2) = build_baseline_tree()
  ignore(
    fresh.compute_layout_with_measure(
      f_root,
      @Taffy.SizeSpace::definite(width=960.0, height=700.0),
      @Taffy.default_leaf_measure,
    ),
  )

  assert_eq(inc.unrounded_layout(inc_l1).x, fresh.unrounded_layout(f_l1).x)
  assert_eq(inc.unrounded_layout(inc_l1).y, fresh.unrounded_layout(f_l1).y)
  assert_eq(
    inc.unrounded_layout(inc_nested).x,
    fresh.unrounded_layout(f_nested).x,
  )
  assert_eq(
    inc.unrounded_layout(inc_nested).y,
    fresh.unrounded_layout(f_nested).y,
  )
  assert_eq(inc.unrounded_layout(inc_l2).x, fresh.unrounded_layout(f_l2).x)
  assert_eq(inc.unrounded_layout(inc_l2).y, fresh.unrounded_layout(f_l2).y)
  assert_true(inc.unrounded_layout(inc_nested).x > 40.0)
  assert_true(inc.unrounded_layout(inc_l2).x > 100.0)
}
