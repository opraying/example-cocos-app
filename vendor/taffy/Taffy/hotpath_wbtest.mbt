///|
/// Pre-optimization `style_sized_axes` (verbatim) used as a parity oracle.
fn ref_style_sized_axes(
  style : LayoutStyle,
  parent_w : Double?,
  parent_h : Double?,
) -> (Double?, Double?) {
  let (adj_w, adj_h) = resolve_box_sizing_adjustment(
    style,
    parent_w,
    active_calc_resolver.val,
  )
  fn add_opt(v : Double?, delta : Double) -> Double? {
    match v {
      Some(x) => Some(x + delta)
      None => None
    }
  }
  let w0 = flex_resolve_dimension(style.width, parent_w)
  let h0 = flex_resolve_dimension(style.height, parent_h)
  let w = match w0 {
    Some(v) => Some(v)
    None => style.intrinsic_width
  }
  let h = match h0 {
    Some(v) => Some(v)
    None => style.intrinsic_height
  }
  let (w2, h2) = size_apply_aspect_ratio(w, h, style.aspect_ratio)
  let w2b = if w0 is Some(_) || (w is None && w2 is Some(_)) {
    add_opt(w2, adj_w)
  } else {
    w2
  }
  let h2b = if h0 is Some(_) || (h is None && h2 is Some(_)) {
    add_opt(h2, adj_h)
  } else {
    h2
  }
  let (min_w_ar, min_h_ar) = size_apply_aspect_ratio(
    flex_resolve_dimension(style.min_width, parent_w),
    flex_resolve_dimension(style.min_height, parent_h),
    style.aspect_ratio,
  )
  let (max_w_ar, max_h_ar) = size_apply_aspect_ratio(
    flex_resolve_dimension(style.max_width, parent_w),
    flex_resolve_dimension(style.max_height, parent_h),
    style.aspect_ratio,
  )
  let min_w = add_opt(min_w_ar, adj_w)
  let min_h = add_opt(min_h_ar, adj_h)
  let max_w = add_opt(max_w_ar, adj_w)
  let max_h = add_opt(max_h_ar, adj_h)
  let w3 = ref_clamp(w2b, min_w, max_w)
  let h3 = ref_clamp(h2b, min_h, max_h)
  (w3, h3)
}

///|
fn ref_clamp(size : Double?, min : Double?, max : Double?) -> Double? {
  match size {
    None => None
    Some(v) => {
      let mut out = v
      match max {
        Some(hi) => if out > hi { out = hi }
        None => ()
      }
      match min {
        Some(lo) => if out < lo { out = lo }
        None => ()
      }
      Some(out)
    }
  }
}

///|
fn opt_bits(v : Double?) -> String {
  match v {
    None => "none"
    Some(x) => x.reinterpret_as_uint64().to_string()
  }
}

///|
test "hot path: style_sized_axes matches the reference over aspect/min/max/box-sizing/sign cases" {
  let dims : Array[Dimension] = [
    Auto,
    Length(0.0),
    Length(-0.0),
    Length(120.0),
    Percent(0.5),
    Length(-5.0),
    MinContent,
  ]
  let ratios : Array[Double?] = [None, Some(2.0), Some(0.0), Some(-1.0)]
  let intrinsics : Array[Double?] = [None, Some(40.0)]
  let parents : Array[Double?] = [None, Some(300.0)]
  let mut cases = 0
  for w in dims {
    for h in [Dimension::Auto, Length(50.0), Percent(0.25)] {
      for mn in [Dimension::Auto, Length(80.0), Length(0.0)] {
        for mx in [Dimension::Auto, Length(100.0), Percent(1.0)] {
          for r in ratios {
            for iw in intrinsics {
              for bs in [BoxSizing::BorderBox, BoxSizing::ContentBox] {
                for pw in parents {
                  let style : LayoutStyle = {
                    ..LayoutStyle::default(),
                    width: w,
                    height: h,
                    min_width: mn,
                    max_height: mx,
                    max_width: mx,
                    min_height: mn,
                    aspect_ratio: r,
                    intrinsic_width: iw,
                    box_sizing: bs,
                    padding: Edges::all(3.0),
                    border: Edges::all(1.0),
                  }
                  let (aw, ah) = style_sized_axes(style, pw, pw)
                  let (ew, eh) = ref_style_sized_axes(style, pw, pw)
                  assert_eq(opt_bits(aw), opt_bits(ew))
                  assert_eq(opt_bits(ah), opt_bits(eh))
                  cases += 1
                }
              }
            }
          }
        }
      }
    }
  }
  assert_true(cases > 3000)
}

///|
test "hot path: flex_clamp_size keeps values and reuses the unclamped box" {
  let v : Double? = Some(10.0)
  assert_true(physical_equal(flex_clamp_size(v, None, None), v))
  assert_true(physical_equal(flex_clamp_size(v, Some(5.0), Some(20.0)), v))
  assert_eq(flex_clamp_size(v, Some(15.0), None), Some(15.0))
  assert_eq(flex_clamp_size(v, None, Some(4.0)), Some(4.0))
  // min > max: min wins.
  assert_eq(flex_clamp_size(v, Some(30.0), Some(4.0)), Some(30.0))
  assert_eq(flex_clamp_size(None, Some(1.0), Some(2.0)), None)
  let nan : Double? = Some(0.0 / 0.0)
  assert_true(physical_equal(flex_clamp_size(nan, Some(1.0), Some(2.0)), nan))
}

///|
test "hot path: split cache keys equal cache_key_bits for every axis/space mix" {
  let spaces : Array[AvailableSpace] = [
    Definite(0.0),
    Definite(123.5),
    MinContent,
    MaxContent,
  ]
  let opts : Array[Double?] = [None, Some(0.0), Some(77.25), Some(-3.0)]
  for axis in [RequestedAxis::Horizontal, Vertical, Both] {
    for sw in spaces {
      for sh in spaces {
        for kw in opts {
          for ph in opts {
            let input : LayoutInput = {
              ..LayoutInput::perform_layout({ width: sw, height: sh, }),
              axis,
              known_width: kw,
              parent_height: ph,
            }
            let (kd, par) = cache_key_bits(input)
            assert_eq(cache_kd_key(input), kd)
            assert_eq(cache_parent_key(input), par)
          }
        }
      }
    }
  }
}

///|
test "hot path: layout_output_box equals the builder chain; empty oof is shared" {
  let chain = LayoutOutput::new(width=10.0, height=20.0)
    .with_first_baseline(Some(7.0))
    .with_overflow_rect(1.0, 2.0, 3.0, 4.0, 5.0, 6.0)
    .with_oof(empty_oof_candidates[:])
  let direct = layout_output_box(
    10.0,
    20.0,
    Some(7.0),
    1.0,
    2.0,
    3.0,
    4.0,
    5.0,
    6.0,
    empty_oof_candidates[:],
  )
  assert_eq(direct, chain)
  assert_true(physical_equal(direct.oof_candidates, empty_oof_candidates))
  assert_true(physical_equal(chain.oof_candidates, empty_oof_candidates))
}

///|
test "hot path: cache-hit relayout keeps last (input, output) without reallocating" {
  let tree = LayoutTree::new()
  let a = tree.new_leaf(LayoutStyle::fixed(10.0, 10.0))
  let b = tree.new_leaf({ ..LayoutStyle::default(), flex_grow: 1.0, })
  let root = tree.new_with_children(
    { ..LayoutStyle::flex_row(), width: Length(100.0), height: Length(20.0), },
    [a, b],
  )
  let space = SizeSpace::definite(width=100.0, height=20.0)
  let _ = tree.compute_layout_with_measure(root, space, default_leaf_measure)
  let first = tree.get_last(b)
  let _ = tree.compute_layout_with_measure(root, space, default_leaf_measure)
  let second = tree.get_last(b)
  match (first, second) {
    (Some((i1, o1)), Some((i2, o2))) => {
      assert_true(layout_input_eq_nan_safe(i1, i2))
      assert_eq(o1, o2)
    }
    _ => fail("expected recorded last layouts")
  }
  assert_eq(tree.unrounded_layout(b).width, 90.0)
  match (first, second) {
    (Some((_, o1)), Some((_, o2))) =>
      // Cache hit: the very same output object is kept.
      assert_true(physical_equal(o1, o2))
    _ => ()
  }
}

///|
test "hot path: zero-alloc cache bit-key helpers match record clones" {
  let avail = SizeSpace::definite(width=200.0, height=100.0)
  for axis in [Horizontal, Vertical, Both] {
    for pw in [None, Some(300.0)] {
      for ph in [None, Some(400.0)] {
        let input = LayoutInput::compute_size_axis(
          avail,
          axis,
          parent_width=pw,
          parent_height=ph,
        )
        let cloned_drop = { ..input, parent_width: None, parent_height: None, }
        assert_eq(
          cache_parent_key_dropped(input),
          cache_parent_key(cloned_drop),
        )
        let cloned_both = input.with_axis(Both)
        assert_eq(
          cache_parent_key_with_both(cache_parent_key(input)),
          cache_parent_key(cloned_both),
        )
      }
    }
  }
}

///|
test "Wave4E: cache_store(PerformLayout) invalidates NODE_FLAG_LAST_SYNCED and updates n.last on fast hit" {
  let tree = LayoutTree::new()
  let a = tree.new_leaf(LayoutStyle::fixed(10.0, 10.0))
  let b = tree.new_leaf({ ..LayoutStyle::default(), flex_grow: 1.0, })
  let root = tree.new_with_children(
    { ..LayoutStyle::flex_row(), width: Length(100.0), height: Length(20.0), },
    [a, b],
  )
  let space = SizeSpace::definite(width=100.0, height=20.0)
  let _ = tree.compute_layout_with_measure(root, space, default_leaf_measure)
  let node_b = tree.require(b)
  assert_true((node_b.cache.measure_modes & NODE_FLAG_LAST_SYNCED) != 0U)
  let orig_in = match tree.get_last(b) {
    Some((li, _)) => li
    None => fail("expected recorded last layout on child b")
  }
  let override_out = LayoutOutput::new(width=90.0, height=20.0).with_first_baseline(
    Some(13.0),
  )
  tree.cache_store(b, orig_in, override_out)
  assert_true((node_b.cache.measure_modes & NODE_FLAG_LAST_SYNCED) == 0U)
  let hit = tree.compute_child_layout_fast(
    b,
    orig_in.run_mode,
    orig_in.sizing_mode,
    orig_in.axis,
    OptF64::from_opt(orig_in.known_width),
    OptF64::from_opt(orig_in.known_height),
    OptF64::from_opt(orig_in.parent_width),
    OptF64::from_opt(orig_in.parent_height),
    avail_to_compact(orig_in.available.width),
    avail_to_compact(orig_in.available.height),
    orig_in.collapsible_top,
    orig_in.collapsible_bottom,
    default_leaf_measure,
  )
  assert_eq(hit, override_out)
  assert_true((node_b.cache.measure_modes & NODE_FLAG_LAST_SYNCED) != 0U)
  match tree.get_last(b) {
    Some((_, lo)) => assert_eq(lo, override_out)
    None => fail("expected refreshed n.last on cache hit")
  }
}

///|
test "Wave5A: measure_child_size_fast hits leaf measured cache zero-alloc and stores measure slot" {
  let tree = LayoutTree::new()
  let calls = Ref(0)
  let ctx = LeafContext::new(text="hello world")
  let leaf = tree.new_leaf_with_context(LayoutStyle::default(), ctx)
  let measure = fn(
    input : LayoutInput,
    _nid : NodeId,
    _ctx : LeafContext?,
    _style : LayoutStyle,
  ) -> LayoutOutput {
    calls.val += 1
    let w = match input.available.width {
      Definite(v) => if v < 100.0 { v } else { 100.0 }
      _ => 100.0
    }
    let h = if w < 100.0 { 40.0 } else { 20.0 }
    LayoutOutput::new(width=w, height=h).with_first_baseline(Some(14.0))
  }
  let _ = tree.compute_child_layout(
    leaf,
    LayoutInput::compute_size({ width: MaxContent, height: Definite(60.0), }),
    measure,
  )
  let before_calls = calls.val
  assert_eq(before_calls, 1)
  tree.cache_clear_final_only(leaf)
  let node_leaf = tree.require(leaf)
  node_leaf.cache.measure_valid_mask = 0U
  // Ask at (Definite(110.0), MaxContent): monotonic width + vertical relax
  // must satisfy from n.measured without calling `measure` and store slot 0.
  let res = tree.measure_child_size_fast(
    leaf,
    ContentSize,
    Both,
    OptF64::none(),
    OptF64::none(),
    OptF64::none(),
    OptF64::none(),
    CompactAvail::definite(110.0),
    CompactAvail::max_content(),
    false,
    false,
    measure,
  )
  assert_eq(calls.val, before_calls)
  assert_eq(res.width, 100.0)
  assert_eq(res.height, 20.0)
  assert_eq(res.baseline, 14.0)
  assert_true(node_leaf.cache.measure_valid_mask != 0U)
}

///|
test "Wave5A: TrackIntervals::paint in-place merge and pooled CellOccupancyMatrix expand_to_fit" {
  let ti = TrackIntervals::new()
  ti.paint(10, 20)
  ti.paint(30, 40)
  ti.paint(0, 5)
  assert_eq(ti.intervals.length(), 3)
  assert_eq(ti.intervals[0].start, 0)
  assert_eq(ti.intervals[0].end, 5)
  assert_eq(ti.intervals[1].start, 10)
  assert_eq(ti.intervals[1].end, 20)
  assert_eq(ti.intervals[2].start, 30)
  assert_eq(ti.intervals[2].end, 40)
  ti.paint(5, 31)
  assert_eq(ti.intervals.length(), 1)
  assert_eq(ti.intervals[0].start, 0)
  assert_eq(ti.intervals[0].end, 40)

  let mat = CellOccupancyMatrix::blank()
  let row_pool : Array[TrackIntervals] = []
  let col_pool : Array[TrackIntervals] = []
  let counts : GridTrackCounts = {
    negative_implicit: 0,
    explicit: 1,
    positive_implicit: 0,
  }
  mat.reset_sparse(counts, counts, row_pool, col_pool)
  mat.mark_area(-2, 3, -1, 2, false, false, row_pool, col_pool)
  assert_eq(mat.cols.negative_implicit, 2)
  assert_eq(mat.cols.positive_implicit, 2)
  assert_eq(mat.rows.negative_implicit, 1)
  assert_eq(mat.rows.positive_implicit, 1)
  assert_true(col_pool.length() >= 5)
  assert_true(row_pool.length() >= 3)
  assert_true(mat.column_is_occupied(0))
  assert_true(mat.column_is_occupied(4))
  assert_true(mat.row_is_occupied(0))
  assert_true(mat.row_is_occupied(2))
}

///|
test "Wave5C [P1-2]: opt_f64_matches_opt and layout_input_matches_fast distinguish Some(NaN) from None" {
  let nan = 0.0 / 0.0
  assert_false(opt_f64_matches_opt(Some(nan), OptF64::none()))
  assert_true(opt_f64_matches_opt(None, OptF64::none()))
  assert_true(opt_f64_matches_opt(Some(42.0), OptF64::some(42.0)))

  let li : LayoutInput = {
    ..LayoutInput::compute_size({
      width: AvailableSpace::Definite(100.0),
      height: AvailableSpace::MaxContent,
    }),
    known_width: Some(nan),
  }
  assert_false(
    layout_input_matches_fast(
      li,
      ComputeSize,
      InherentSize,
      Both,
      OptF64::none(),
      OptF64::none(),
      OptF64::none(),
      OptF64::none(),
      CompactAvail::definite(100.0),
      CompactAvail::max_content(),
      false,
      false,
    ),
  )
}
