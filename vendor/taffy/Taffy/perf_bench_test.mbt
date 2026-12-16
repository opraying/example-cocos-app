///|
/// Build a deterministic 1k-node nested Flex + Grid layout tree (20 rows x 50 leaves = 1,000 leaves).
fn perf_build_flex_grid_1k() -> (
  @Taffy.LayoutTree,
  @Taffy.NodeId,
  Array[@Taffy.NodeId],
) {
  let tree = @Taffy.LayoutTree::new()
  let rows : Array[@Taffy.NodeId] = []
  let leaves : Array[@Taffy.NodeId] = []
  for r in 0..<20 {
    let row_children : Array[@Taffy.NodeId] = []
    if r % 2 == 0 {
      // Flex row with 50 leaves (alternating fixed and flex_grow)
      for c in 0..<50 {
        let leaf = if c % 3 == 0 {
          tree.new_leaf(@Taffy.LayoutStyle::fixed(24.0, 28.0))
        } else {
          tree.new_leaf({
            ..@Taffy.LayoutStyle::default(),
            flex_grow: 1.0,
            height: @Taffy.Length(28.0),
          })
        }
        row_children.push(leaf)
        leaves.push(leaf)
      }
      let row = tree.new_with_children(
        {
          ..@Taffy.LayoutStyle::flex_row(),
          width: @Taffy.Length(1280.0),
          height: @Taffy.Length(36.0),
          padding: @Taffy.Edges::symmetric(horizontal=8.0, vertical=4.0),
          column_gap: 4.0,
        },
        row_children,
      )
      rows.push(row)
    } else {
      // 10-column Grid block holding 50 leaves (5 rows x 10 cols)
      for c in 0..<50 {
        let leaf = tree.new_leaf(
          @Taffy.LayoutStyle::fixed(
            40.0 + (c % 5).to_double() * 8.0,
            20.0 + (c % 3).to_double() * 4.0,
          ),
        )
        row_children.push(leaf)
        leaves.push(leaf)
      }
      let cols : Array[@Taffy.GridTrackSize] = []
      for _ in 0..<10 {
        cols.push(@Taffy.GridTrackSize::fr(1.0))
      }
      let grid_rows : Array[@Taffy.GridTrackSize] = []
      for _ in 0..<5 {
        grid_rows.push(@Taffy.GridTrackSize::length(28.0))
      }
      let grid = tree.new_with_children(
        {
          ..@Taffy.LayoutStyle::default(),
          display: @Taffy.Grid,
          width: @Taffy.Length(1280.0),
          height: @Taffy.Length(156.0),
          grid_template_columns: cols,
          grid_template_rows: grid_rows,
          column_gap: 4.0,
          row_gap: 4.0,
        },
        row_children,
      )
      rows.push(grid)
    }
  }
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(1280.0),
      height: @Taffy.Length(2000.0),
      row_gap: 4.0,
    },
    rows,
  )
  (tree, root, leaves)
}

///|
fn perf_bench_flex_grid_1k_full() -> Int64 {
  let (tree, root, leaves) = perf_build_flex_grid_1k()
  let mut acc = 0L
  for iter in 0..<10 {
    let w = 1200.0 + (iter * 16).to_double()
    tree.set_style(root, { ..tree.style(root), width: @Taffy.Length(w), })
    let _ = tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=w, height=2000.0),
      @Taffy.default_leaf_measure,
    )
    let mut sum = 0L
    for i in 0..<leaves.length() {
      let b = tree.unrounded_layout(leaves[i])
      sum = sum +
        (b.x * 10.0).round().to_int64() +
        (b.width * 10.0).round().to_int64()
    }
    acc = acc + sum
  }
  acc
}

///|
/// Build a 1k-node tree where each of 20 panels is a fixed-size relayout boundary
/// holding 50 text-measured leaves, then mutate one leaf repeatedly to exercise
/// 8-slot leaf measure caching (`measures_as_before`) and boundary relayout.
fn perf_bench_flex_1k_incremental_dirty() -> (Int64, Int32, Int32) {
  let tree = @Taffy.LayoutTree::new()
  let panels : Array[@Taffy.NodeId] = []
  let mut target_leaf = @Taffy.NodeId::from_index(0)
  for p in 0..<20 {
    let items : Array[@Taffy.NodeId] = []
    for c in 0..<50 {
      let leaf = tree.new_leaf_with_context(
        { ..@Taffy.LayoutStyle::default(), height: @Taffy.Length(16.0), },
        @Taffy.LeafContext::new(text="item-" + (p * 50 + c).to_string()),
      )
      if p == 10 && c == 25 {
        target_leaf = leaf
      }
      items.push(leaf)
    }
    let panel = tree.new_with_children(
      {
        ..@Taffy.LayoutStyle::flex_column(),
        width: @Taffy.Length(300.0),
        height: @Taffy.Length(900.0),
        flex_shrink: 0.0,
      },
      items,
    )
    tree.set_tag(panel, (100 + p).reinterpret_as_uint())
    panels.push(panel)
  }
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::flex_column(),
      width: @Taffy.Length(300.0),
      height: @Taffy.Length(18000.0),
    },
    panels,
  )
  let _ = tree.compute_layout_with_measure(
    root,
    @Taffy.SizeSpace::definite(width=300.0, height=18000.0),
    @Taffy.default_leaf_measure,
  )
  let full_computes = tree.compute_count()
  tree.reset_compute_count()

  let mut cache_hits = 0
  let mut checksum = 0L
  for iter in 0..<100 {
    // Same-length text edits hit the 8-slot leaf measure cache (`measures_as_before`,
    // 0 relayouts); length-changing edits trigger boundary-local relayout (only 1 of 20 panels).
    let txt = if iter % 4 == 0 {
      "item-525"
    } else if iter % 4 == 1 {
      "item-999"
    } else if iter % 4 == 2 {
      "longer-content-a"
    } else {
      "longer-content-b"
    }
    tree.update_context_only(
      target_leaf,
      Some(@Taffy.LeafContext::new(text=txt)),
    )
    let dirtied = tree.mark_content_dirty(
      target_leaf, @Taffy.default_leaf_measure,
    )
    if !dirtied {
      cache_hits = cache_hits + 1
    } else {
      let relaid = tree.relayout_boundaries(@Taffy.default_leaf_measure)
      checksum = checksum + relaid.length().to_int64()
    }
    let b = tree.unrounded_layout(target_leaf)
    checksum = checksum +
      b.width.round().to_int64() +
      b.height.round().to_int64()
  }
  let incr_computes = tree.compute_count()
  (checksum, cache_hits, full_computes * 100000 + incr_computes)
}

///|
/// Multi-span CSS Grid benchmark: `repeat(auto-fit, minmax(80px, 1fr))`, `RowDense`,
/// `span 2`/`span 3` items, and `fit-content(140px)` rows across 10 viewport widths.
fn perf_bench_grid_multispan_dense_autofit() -> Int64 {
  let tree = @Taffy.LayoutTree::new()
  let items : Array[@Taffy.NodeId] = []
  for i in 0..<120 {
    let cs = if i % 7 == 0 {
      @Taffy.GridLine::span(3)
    } else if i % 3 == 0 {
      @Taffy.GridLine::span(2)
    } else {
      @Taffy.GridLine::auto()
    }
    let rs = if i % 11 == 0 {
      @Taffy.GridLine::span(2)
    } else {
      @Taffy.GridLine::auto()
    }
    let leaf = tree.new_leaf({
      ..@Taffy.LayoutStyle::default(),
      width: @Taffy.Length(48.0 + (i % 5).to_double() * 14.0),
      height: @Taffy.Length(24.0 + (i % 4).to_double() * 8.0),
      grid_column_end: cs,
      grid_row_end: rs,
    })
    items.push(leaf)
  }
  let grid = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default(),
      display: @Taffy.Grid,
      width: @Taffy.Length(960.0),
      grid_template_columns: [
        @Taffy.GridTrackSize::repeat_auto_fit([
          @Taffy.GridTrackSize::minmax(@Taffy.Length(80.0), @Taffy.Fr(1.0)),
        ]),
      ],
      grid_auto_rows: [@Taffy.GridTrackSize::fit_content(140.0)],
      grid_auto_flow: @Taffy.RowDense,
      column_gap: 6.0,
      row_gap: 6.0,
    },
    items,
  )
  let mut acc = 0L
  for step in 0..<10 {
    let w = 640.0 + (step * 48).to_double()
    tree.set_style(grid, { ..tree.style(grid), width: @Taffy.Length(w), })
    let _ = tree.compute_layout_with_measure(
      grid,
      @Taffy.SizeSpace::definite(width=w, height=4000.0),
      @Taffy.default_leaf_measure,
    )
    for it in items {
      let b = tree.unrounded_layout(it)
      acc = acc +
        (b.x * 10.0).round().to_int64() +
        (b.y * 10.0).round().to_int64() +
        (b.width * 10.0).round().to_int64()
    }
  }
  acc
}

///|
/// Deep Flex-inside-Grid tree (4 levels: Grid -> Flex -> Grid -> Flex -> leaves)
/// exercising 9-slot bit-packed `LayoutCache` single-axis/dual-axis measure reuse.
fn perf_bench_flex_in_grid_deep() -> (Int64, Int32) {
  let tree = @Taffy.LayoutTree::new()
  let sections : Array[@Taffy.NodeId] = []
  let leaves : Array[@Taffy.NodeId] = []
  for s in 0..<6 {
    let cards : Array[@Taffy.NodeId] = []
    for c in 0..<4 {
      let badges : Array[@Taffy.NodeId] = []
      for b in 0..<6 {
        let leaf = tree.new_leaf_with_context(
          {
            ..@Taffy.LayoutStyle::default(),
            min_width: @Taffy.Auto,
            min_height: @Taffy.Auto,
            flex_shrink: 1.0,
            padding: @Taffy.Edges::symmetric(horizontal=4.0, vertical=2.0),
          },
          @Taffy.LeafContext::new(text="b-" + (s * 24 + c * 6 + b).to_string()),
        )
        badges.push(leaf)
        leaves.push(leaf)
      }
      let badge_row = tree.new_with_children(
        {
          ..@Taffy.LayoutStyle::flex_row(),
          flex_wrap: @Taffy.Wrap,
          column_gap: 4.0,
          row_gap: 4.0,
        },
        badges,
      )
      let card = tree.new_with_children(
        {
          ..@Taffy.LayoutStyle::default(),
          display: @Taffy.Grid,
          grid_template_columns: [
            @Taffy.GridTrackSize::minmax(@Taffy.Auto, @Taffy.Fr(1.0)),
          ],
          padding: @Taffy.Edges::all(6.0),
        },
        [badge_row],
      )
      cards.push(card)
    }
    let section = tree.new_with_children(
      { ..@Taffy.LayoutStyle::flex_column(), row_gap: 6.0, },
      cards,
    )
    sections.push(section)
  }
  let root = tree.new_with_children(
    {
      ..@Taffy.LayoutStyle::default(),
      display: @Taffy.Grid,
      width: @Taffy.Length(960.0),
      grid_template_columns: [
        @Taffy.GridTrackSize::fr(1.0),
        @Taffy.GridTrackSize::fr(2.0),
        @Taffy.GridTrackSize::minmax(@Taffy.MinContent, @Taffy.Fr(1.0)),
      ],
      column_gap: 8.0,
      row_gap: 8.0,
    },
    sections,
  )
  let mut acc = 0L
  for step in 0..<12 {
    let w = 720.0 + (step * 40).to_double()
    tree.set_style(root, { ..tree.style(root), width: @Taffy.Length(w), })
    let _ = tree.compute_layout_with_measure(
      root,
      @Taffy.SizeSpace::definite(width=w, height=3000.0),
      @Taffy.default_leaf_measure,
    )
    for l in leaves {
      let b = tree.unrounded_layout(l)
      acc = acc +
        (b.x * 10.0).round().to_int64() +
        (b.width * 10.0).round().to_int64()
    }
  }
  (acc, tree.compute_count())
}

///|
test "parity: bench scenario checksums are unchanged" {
  let c1 = perf_bench_flex_grid_1k_full()
  let (c2, hits, counts) = perf_bench_flex_1k_incremental_dirty()
  let c4 = perf_bench_grid_multispan_dense_autofit()
  let (c5, c5_computes) = perf_bench_flex_in_grid_deep()
  println("PARITY \{c1} \{c2} \{hits} \{counts} \{c4} \{c5} \{c5_computes}")
}

///|
test "bench: flex+grid 1k full relayout x10" (b : @bench.T) {
  b.bench(() => b.keep(perf_bench_flex_grid_1k_full()))
}

///|
test "bench: flex 1k incremental dirty x100" (b : @bench.T) {
  b.bench(() => b.keep(perf_bench_flex_1k_incremental_dirty()))
}

///|
test "bench: grid multispan dense autofit" (b : @bench.T) {
  b.bench(() => b.keep(perf_bench_grid_multispan_dense_autofit()))
}

///|
test "bench: flex in grid deep" (b : @bench.T) {
  b.bench(() => b.keep(perf_bench_flex_in_grid_deep()))
}
