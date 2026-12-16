/// - **Overlay**: c-procedural — Unit tests for the Taffy 0.16.0 9-slot bit-packed `UInt64` `LayoutCache`.

///|
test "cache_v2_9_slots_perform_and_8_measure_clock_eviction" {
  let cache = @Taffy.LayoutCache::new()
  assert_eq(cache.is_empty(), true)
  // Populate PerformLayout slot.
  let pl_in = @Taffy.LayoutInput::perform_layout_known(
    @Taffy.SizeSpace::definite(width=300.0, height=200.0),
    Some(300.0),
    Some(200.0),
  )
  cache.store(pl_in, @Taffy.LayoutOutput::new(width=300.0, height=200.0))
  assert_eq(cache.is_empty(), false)
  assert_eq(
    cache.get(pl_in),
    Some(@Taffy.LayoutOutput::new(width=300.0, height=200.0)),
  )
  // PerformLayout slot also satisfies identical ComputeSize query.
  let cs_same = @Taffy.LayoutInput::compute_size_axis(
    @Taffy.SizeSpace::definite(width=300.0, height=200.0),
    @Taffy.Both,
    known_width=Some(300.0),
    known_height=Some(200.0),
  )
  assert_eq(
    cache.get(cs_same),
    Some(@Taffy.LayoutOutput::new(width=300.0, height=200.0)),
  )
  // Fill all 8 distinct ComputeSize measure slots (slot 0 inline + 7 packed overflow slots).
  for i in 0..<8 {
    let w = 100.0 + i.to_double() * 10.0
    let inp = @Taffy.LayoutInput::compute_size_axis(
      @Taffy.SizeSpace::definite(width=w, height=50.0),
      @Taffy.Both,
    )
    cache.store(
      inp,
      @Taffy.LayoutOutput::new(width=w, height=20.0 + i.to_double()),
    )
  }
  for i in 0..<8 {
    let w = 100.0 + i.to_double() * 10.0
    let inp = @Taffy.LayoutInput::compute_size_axis(
      @Taffy.SizeSpace::definite(width=w, height=50.0),
      @Taffy.Both,
    )
    let got = cache.get(inp)
    assert_eq(
      got,
      Some(@Taffy.LayoutOutput::new(width=w, height=20.0 + i.to_double())),
    )
  }
  // 9th distinct measure entry triggers second-chance clock eviction (clears RU bits then evicts slot 0).
  let inp9 = @Taffy.LayoutInput::compute_size_axis(
    @Taffy.SizeSpace::definite(width=999.0, height=50.0),
    @Taffy.Both,
  )
  cache.store(inp9, @Taffy.LayoutOutput::new(width=999.0, height=88.0))
  assert_eq(
    cache.get(inp9),
    Some(@Taffy.LayoutOutput::new(width=999.0, height=88.0)),
  )
  // PerformLayout slot must remain intact after measure-slot clock eviction.
  assert_eq(
    cache.get(pl_in),
    Some(@Taffy.LayoutOutput::new(width=300.0, height=200.0)),
  )
}

///|
test "cache_v2_requested_axis_single_vs_both_reuse" {
  let cache = @Taffy.LayoutCache::new()
  let avail = @Taffy.SizeSpace::definite(width=200.0, height=100.0)
  // Store Horizontal-only measurement.
  let h_in = @Taffy.LayoutInput::compute_size_axis(avail, @Taffy.Horizontal)
  cache.store(h_in, @Taffy.LayoutOutput::new(width=80.0, height=0.0))
  // Horizontal query hits; Vertical and Both queries must MISS.
  assert_eq(
    cache.get(h_in),
    Some(@Taffy.LayoutOutput::new(width=80.0, height=0.0)),
  )
  assert_eq(
    cache.get(@Taffy.LayoutInput::compute_size_axis(avail, @Taffy.Vertical)),
    None,
  )
  assert_eq(
    cache.get(@Taffy.LayoutInput::compute_size_axis(avail, @Taffy.Both)),
    None,
  )
  // Store Both-axes measurement -> satisfies Horizontal, Vertical, and Both!
  let avail2 = @Taffy.SizeSpace::definite(width=250.0, height=120.0)
  let b_in = @Taffy.LayoutInput::compute_size_axis(avail2, @Taffy.Both)
  cache.store(b_in, @Taffy.LayoutOutput::new(width=110.0, height=45.0))
  assert_eq(
    cache.get(@Taffy.LayoutInput::compute_size_axis(avail2, @Taffy.Horizontal)),
    Some(@Taffy.LayoutOutput::new(width=110.0, height=45.0)),
  )
  assert_eq(
    cache.get(@Taffy.LayoutInput::compute_size_axis(avail2, @Taffy.Vertical)),
    Some(@Taffy.LayoutOutput::new(width=110.0, height=45.0)),
  )
  assert_eq(
    cache.get(b_in),
    Some(@Taffy.LayoutOutput::new(width=110.0, height=45.0)),
  )
}

///|
test "cache_v2_mode_change_evicts_and_block_margins_not_cached" {
  let cache = @Taffy.LayoutCache::new()
  let avail = @Taffy.SizeSpace::definite(width=200.0, height=100.0)
  let inh_in = @Taffy.LayoutInput::compute_size_axis(
    avail,
    @Taffy.Both,
    sizing_mode=@Taffy.InherentSize,
  )
  cache.store(inh_in, @Taffy.LayoutOutput::new(width=60.0, height=30.0))
  assert_eq(
    cache.get(inh_in),
    Some(@Taffy.LayoutOutput::new(width=60.0, height=30.0)),
  )
  // Different SizingMode misses & coexists in its own slot (per-slot CacheMode avoids mode thrashing!).
  let cs_in = @Taffy.LayoutInput::compute_size_axis(
    avail,
    @Taffy.Both,
    sizing_mode=@Taffy.ContentSize,
  )
  assert_eq(cache.get(cs_in), None)
  cache.store(cs_in, @Taffy.LayoutOutput::new(width=40.0, height=20.0))
  assert_eq(
    cache.get(inh_in),
    Some(@Taffy.LayoutOutput::new(width=60.0, height=30.0)),
  )
  assert_eq(
    cache.get(cs_in),
    Some(@Taffy.LayoutOutput::new(width=40.0, height=20.0)),
  )
  // ComputeSize outputs carrying non-zero block margin-collapse metadata are not cached.
  let m_in = @Taffy.LayoutInput::compute_size_axis(
    @Taffy.SizeSpace::definite(width=180.0, height=90.0),
    @Taffy.Both,
    sizing_mode=@Taffy.ContentSize,
  )
  let m_out = {
    ..@Taffy.LayoutOutput::new(width=180.0, height=0.0),
    top_margin_pos: 15.0,
    margins_can_collapse_through: true,
  }
  cache.store(m_in, m_out)
  assert_eq(cache.get(m_in), None)
}

///|
test "cache_v2_definite_infinity_does_not_collide_with_min_or_max_content" {
  let cache = @Taffy.LayoutCache::new()
  let inf = 1.0 / 0.0
  let inf_avail = @Taffy.LayoutInput::compute_size_axis(
    { width: @Taffy.Definite(inf), height: @Taffy.Definite(100.0), },
    @Taffy.Both,
  )
  let min_avail = @Taffy.LayoutInput::compute_size_axis(
    { width: @Taffy.MinContent, height: @Taffy.Definite(100.0), },
    @Taffy.Both,
  )
  let max_avail = @Taffy.LayoutInput::compute_size_axis(
    { width: @Taffy.MaxContent, height: @Taffy.Definite(100.0), },
    @Taffy.Both,
  )
  cache.store(inf_avail, @Taffy.LayoutOutput::new(width=500.0, height=20.0))
  cache.store(min_avail, @Taffy.LayoutOutput::new(width=50.0, height=80.0))
  cache.store(max_avail, @Taffy.LayoutOutput::new(width=300.0, height=40.0))
  assert_eq(
    cache.get(inf_avail),
    Some(@Taffy.LayoutOutput::new(width=500.0, height=20.0)),
  )
  assert_eq(
    cache.get(min_avail),
    Some(@Taffy.LayoutOutput::new(width=50.0, height=80.0)),
  )
  assert_eq(
    cache.get(max_avail),
    Some(@Taffy.LayoutOutput::new(width=300.0, height=40.0)),
  )
  // Some(+Infinity) known_width / parent_width must not alias None / MaxContent.
  let kw_inf = @Taffy.LayoutInput::compute_size_axis(
    { width: @Taffy.MaxContent, height: @Taffy.Definite(50.0), },
    @Taffy.Both,
    known_width=Some(inf),
    parent_width=Some(inf),
  )
  let kw_none = @Taffy.LayoutInput::compute_size_axis(
    { width: @Taffy.MaxContent, height: @Taffy.Definite(50.0), },
    @Taffy.Both,
    known_width=None,
    parent_width=None,
  )
  cache.store(kw_inf, @Taffy.LayoutOutput::new(width=999.0, height=11.0))
  cache.store(kw_none, @Taffy.LayoutOutput::new(width=111.0, height=22.0))
  assert_eq(
    cache.get(kw_inf),
    Some(@Taffy.LayoutOutput::new(width=999.0, height=11.0)),
  )
  assert_eq(
    cache.get(kw_none),
    Some(@Taffy.LayoutOutput::new(width=111.0, height=22.0)),
  )
}

///|
test "record_measured_nan_input_does_not_thrash_history" {
  let tree = @Taffy.LayoutTree::new()
  let leaf = tree.new_leaf(@Taffy.LayoutStyle::default())
  let nan = 0.0 / 0.0
  let nan_in = @Taffy.LayoutInput::compute_size_axis(
    { width: @Taffy.Definite(nan), height: @Taffy.Definite(40.0), },
    @Taffy.Both,
  )
  let measure = fn(
    _inp : @Taffy.LayoutInput,
    _nid : @Taffy.NodeId,
    _ctx : @Taffy.LeafContext?,
    _st : @Taffy.LayoutStyle,
  ) -> @Taffy.LayoutOutput {
    @Taffy.LayoutOutput::new(width=25.0, height=40.0)
  }
  for _ in 0..<12 {
    tree.cache_clear(leaf)
    ignore(tree.compute_child_layout(leaf, nan_in, measure))
  }
  assert_true(tree.measures_as_before(leaf, measure))
}
