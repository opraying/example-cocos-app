///|
fn taffy_fuzz_u32(seed : Ref[UInt32]) -> UInt32 {
  let mut x = seed.val
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  seed.val = x
  x
}

///|
fn taffy_fuzz_int(seed : Ref[UInt32], bound : Int32) -> Int32 {
  if bound <= 1 {
    return 0
  }
  (taffy_fuzz_u32(seed) % bound.reinterpret_as_uint()).reinterpret_as_int()
}

///|
fn taffy_fuzz_measure(
  input : LayoutInput,
  _node : NodeId,
  ctx : LeafContext?,
  style : LayoutStyle,
) -> LayoutOutput {
  let pw = flex_available_definite(input.available.width)
  let ph = flex_available_definite(input.available.height)
  let (sw, sh) = style_sized_axes(style, pw, ph)
  let text_len = match ctx {
    Some(c) => c.text.length().to_double() * 7.0
    None => 24.0
  }
  let max_w = match (input.known_width, sw, input.available.width) {
    (Some(kw), _, _) => kw
    (None, Some(w), _) => w
    (None, None, Definite(aw)) => if aw < 16.0 { 16.0 } else { aw }
    (None, None, MinContent) => 28.0
    (None, None, MaxContent) => text_len
  }
  let used_w = if text_len < max_w { text_len } else { max_w }
  let lines = if used_w > 0.0 {
    (text_len / used_w).ceil().max(1.0)
  } else {
    1.0
  }
  let w = match (input.known_width, sw) {
    (Some(kw), _) => kw
    (None, Some(w)) => w
    _ => used_w
  }
  let h = match (input.known_height, sh) {
    (Some(kh), _) => kh
    (None, Some(h)) => h
    _ => lines * 16.0
  }
  LayoutOutput::new(
    width=if w < 0.0 { 0.0 } else { w },
    height=if h < 0.0 { 0.0 } else { h },
  )
}

///|
test "FUZZ Taffy: random flex+grid trees with boundaries, DisplayNone, aspect_ratio, and cache parity" {
  let seed : Ref[UInt32] = Ref(0xCAFEBABEU)
  for tree_idx in 0..<25 {
    let tree = LayoutTree::new()
    let all_nodes : Array[NodeId] = []
    let leaves : Array[NodeId] = []
    let boundaries : Array[NodeId] = []

    let panels : Array[NodeId] = []
    let n_panels = 2 + taffy_fuzz_int(seed, 4)
    for _p in 0..<n_panels {
      let children : Array[NodeId] = []
      let n_items = 2 + taffy_fuzz_int(seed, 6)
      for i in 0..<n_items {
        let mode = taffy_fuzz_int(seed, 5)
        let st : LayoutStyle = if mode == 0 {
          { ..LayoutStyle::default(), display: DisplayNone, }
        } else if mode == 1 {
          {
            ..LayoutStyle::default(),
            width: Length(40.0 + taffy_fuzz_int(seed, 60).to_double()),
            aspect_ratio: Some(1.5),
          }
        } else if mode == 2 {
          {
            ..LayoutStyle::default(),
            flex_grow: 1.0,
            flex_shrink: 1.0,
            min_width: Auto,
          }
        } else {
          {
            ..LayoutStyle::default(),
            flex_shrink: 1.0,
            min_width: Length(20.0),
          }
        }
        let leaf = tree.new_leaf_with_context(
          st,
          LeafContext::new(text="item-\{tree_idx}-\{i}-lorem-ipsum"),
        )
        children.push(leaf)
        leaves.push(leaf)
        all_nodes.push(leaf)
      }
      let is_grid = taffy_fuzz_int(seed, 2) == 0
      let panel_style : LayoutStyle = if is_grid {
        {
          ..LayoutStyle::default(),
          display: Grid,
          width: Length(240.0 + taffy_fuzz_int(seed, 160).to_double()),
          height: Length(180.0),
          grid_template_columns: [
            GridTrackSize::fr(1.0),
            GridTrackSize::minmax(Auto, Fr(1.0)),
            GridTrackSize::fit_content(100.0),
          ],
          column_gap: 4.0,
          row_gap: 4.0,
        }
      } else {
        {
          ..LayoutStyle::flex_row(),
          flex_wrap: if taffy_fuzz_int(seed, 2) == 0 {
            Wrap
          } else {
            NoWrap
          },
          width: Length(260.0 + taffy_fuzz_int(seed, 160).to_double()),
          height: Length(160.0),
          column_gap: 4.0,
          row_gap: 4.0,
        }
      }
      let panel = tree.new_with_children(panel_style, children)
      boundaries.push(panel)
      panels.push(panel)
      all_nodes.push(panel)
    }

    let root = tree.new_with_children(
      {
        ..LayoutStyle::flex_column(),
        width: Length(640.0),
        height: Length(800.0),
        row_gap: 8.0,
      },
      panels,
    )
    all_nodes.push(root)

    let mut avail = SizeSpace::definite(width=640.0, height=800.0)
    ignore(tree.compute_layout_with_measure(root, avail, taffy_fuzz_measure))

    for step in 0..<20 {
      let op = taffy_fuzz_int(seed, 4)
      if op == 0 && !leaves.is_empty() {
        let l = leaves[taffy_fuzz_int(seed, leaves.length())]
        let cur = tree.style(l)
        let next_disp = if cur.display == DisplayNone {
          Flex
        } else if taffy_fuzz_int(seed, 4) == 0 {
          DisplayNone
        } else {
          Flex
        }
        tree.set_style(l, {
          ..cur,
          display: next_disp,
          flex_grow: if taffy_fuzz_int(seed, 2) == 0 {
            1.0
          } else {
            0.0
          },
        })
        tree.set_node_context(
          l,
          Some(
            LeafContext::new(
              text="upd-\{step}-" + "x".repeat(1 + taffy_fuzz_int(seed, 20)),
            ),
          ),
        )
      } else if op == 1 {
        let w = 480.0 + taffy_fuzz_int(seed, 400).to_double()
        let h = 600.0 + taffy_fuzz_int(seed, 400).to_double()
        tree.set_style(root, {
          ..tree.style(root),
          width: Length(w),
          height: Length(h),
        })
        avail = SizeSpace::definite(width=w, height=h)
      } else if op == 2 && !boundaries.is_empty() {
        let b = boundaries[taffy_fuzz_int(seed, boundaries.length())]
        let cur = tree.style(b)
        tree.set_style(b, {
          ..cur,
          padding: Edges::all(taffy_fuzz_int(seed, 12).to_double()),
        })
      } else if !leaves.is_empty() {
        let l = leaves[taffy_fuzz_int(seed, leaves.length())]
        let cur = tree.style(l)
        tree.set_style(l, {
          ..cur,
          aspect_ratio: if taffy_fuzz_int(seed, 2) == 0 {
            Some(2.0)
          } else {
            None
          },
        })
      }

      ignore(tree.relayout_boundaries(taffy_fuzz_measure))
      ignore(tree.compute_layout_with_measure(root, avail, taffy_fuzz_measure))

      let inc_boxes : Array[LayoutBox] = []
      for n in all_nodes {
        let b = tree.unrounded_layout(n)
        assert_true(
          !b.x.is_nan() &&
          !b.y.is_nan() &&
          !b.width.is_nan() &&
          !b.height.is_nan() &&
          b.width >= 0.0 &&
          b.height >= 0.0,
        )
        inc_boxes.push(b)
      }

      // Compare against full uncached layout
      for n in all_nodes {
        tree.cache_clear(n)
      }
      ignore(tree.compute_layout_with_measure(root, avail, taffy_fuzz_measure))
      for i in 0..<all_nodes.length() {
        let fresh = tree.unrounded_layout(all_nodes[i])
        let inc = inc_boxes[i]
        assert_true(
          (fresh.x - inc.x).abs() <= 1.0e-6 &&
          (fresh.y - inc.y).abs() <= 1.0e-6 &&
          (fresh.width - inc.width).abs() <= 1.0e-6 &&
          (fresh.height - inc.height).abs() <= 1.0e-6,
        )
      }
    }
  }
}

///|
test "EXTREME_STRESS Taffy: 5000-node tree, 50-level deep nesting, 5000-node remove churn" {
  // 1. 5,000-node Flex+Grid tree
  let tree = LayoutTree::new()
  let rows : Array[NodeId] = []
  let mut first_leaf = NodeId::from_index(0)
  for r in 0..<100 {
    let kids : Array[NodeId] = []
    for c in 0..<49 {
      let leaf = tree.new_leaf_with_context(
        {
          ..LayoutStyle::default(),
          flex_grow: if c % 2 == 0 {
            1.0
          } else {
            0.0
          },
          min_width: Length(10.0),
        },
        LeafContext::new(text="n-\{r}-\{c}"),
      )
      if r == 0 && c == 0 {
        first_leaf = leaf
      }
      kids.push(leaf)
    }
    let row = tree.new_with_children(
      {
        ..LayoutStyle::flex_row(),
        width: Length(1200.0),
        height: Length(32.0),
        column_gap: 2.0,
      },
      kids,
    )
    rows.push(row)
  }
  let root = tree.new_with_children(
    {
      ..LayoutStyle::flex_column(),
      width: Length(1200.0),
      height: Length(3600.0),
      row_gap: 4.0,
    },
    rows,
  )
  let out = tree.compute_layout_with_measure(
    root,
    SizeSpace::definite(width=1200.0, height=3600.0),
    taffy_fuzz_measure,
  )
  assert_true(
    !out.width.is_nan() &&
    !out.height.is_nan() &&
    out.width >= 0.0 &&
    out.height >= 0.0,
  )
  let lb = tree.unrounded_layout(first_leaf)
  assert_true(!lb.width.is_nan() && lb.width > 0.0)

  // 2. 50-level deep Flex nesting
  let deep_tree = LayoutTree::new()
  let mut cur = deep_tree.new_leaf_with_context(
    LayoutStyle::default(),
    LeafContext::new(text="deep-leaf"),
  )
  let deep_leaf = cur
  for _d in 0..<50 {
    cur = deep_tree.new_with_children(
      {
        ..LayoutStyle::flex_column(),
        flex_grow: 1.0,
        padding: Edges::all(1.0),
      },
      [cur],
    )
  }
  ignore(
    deep_tree.compute_layout_with_measure(
      cur,
      SizeSpace::definite(width=600.0, height=400.0),
      taffy_fuzz_measure,
    ),
  )
  let dl = deep_tree.unrounded_layout(deep_leaf)
  assert_true(
    !dl.width.is_nan() &&
    !dl.height.is_nan() &&
    dl.width >= 0.0 &&
    dl.height >= 0.0,
  )

  // 3. 5,000-node add + remove churn (verify slot recycling via free list)
  let churn_tree = LayoutTree::new()
  let churn_root = churn_tree.new_leaf(LayoutStyle::flex_column())
  for _f in 0..<50 {
    let batch : Array[NodeId] = []
    for _i in 0..<100 {
      let l = churn_tree.new_leaf(LayoutStyle::fixed(20.0, 20.0))
      churn_tree.add_child(churn_root, l)
      batch.push(l)
    }
    for l in batch {
      churn_tree.remove(l)
    }
  }
  assert_true(churn_tree.nodes.length() <= 105)
}

///|
struct FuzzShadowNode {
  hot_id : NodeId
  mut style : LayoutStyle
  mut text : String?
  children : Array[FuzzShadowNode]
}

///|
fn fuzz_rebuild_cold(
  cold : LayoutTree,
  shadow : FuzzShadowNode,
  pairs : Array[(NodeId, NodeId)],
) -> NodeId {
  let cold_id = if shadow.children.is_empty() {
    match shadow.text {
      Some(t) =>
        cold.new_leaf_with_context(shadow.style, LeafContext::new(text=t))
      None => cold.new_leaf(shadow.style)
    }
  } else {
    let kids : Array[NodeId] = []
    for ch in shadow.children {
      kids.push(fuzz_rebuild_cold(cold, ch, pairs))
    }
    cold.new_with_children(shadow.style, kids)
  }
  pairs.push((shadow.hot_id, cold_id))
  cold_id
}

///|
fn fuzz_make_leaf_style(seed : Ref[UInt32]) -> LayoutStyle {
  let kind = taffy_fuzz_int(seed, 6)
  if kind == 0 {
    { ..LayoutStyle::css_default(), display: DisplayNone, }
  } else if kind == 1 {
    {
      ..LayoutStyle::css_default(),
      width: Length(30.0 + taffy_fuzz_int(seed, 80).to_double()),
      height: Length(16.0 + taffy_fuzz_int(seed, 36).to_double()),
    }
  } else if kind == 2 {
    {
      ..LayoutStyle::css_default(),
      flex_grow: 1.0,
      flex_shrink: 1.0,
      min_width: Length(20.0),
    }
  } else if kind == 3 {
    {
      ..LayoutStyle::css_default(),
      width: Length(48.0 + taffy_fuzz_int(seed, 48).to_double()),
      aspect_ratio: Some(1.5),
    }
  } else if kind == 4 {
    {
      ..LayoutStyle::css_default(),
      position: Absolute,
      width: Length(24.0 + taffy_fuzz_int(seed, 30).to_double()),
      height: Length(18.0 + taffy_fuzz_int(seed, 20).to_double()),
      inset: {
        top: Length(taffy_fuzz_int(seed, 12).to_double()),
        right: Auto,
        bottom: Auto,
        left: Length(taffy_fuzz_int(seed, 16).to_double()),
      },
    }
  } else {
    {
      ..LayoutStyle::css_default(),
      flex_shrink: 1.0,
      padding: Edges::all(taffy_fuzz_int(seed, 6).to_double()),
    }
  }
}

///|
fn fuzz_make_row_wrapper(
  hot : LayoutTree,
  seed : Ref[UInt32],
  tag : String,
) -> FuzzShadowNode {
  let leaf_st = fuzz_make_leaf_style(seed)
  let txt = "row-\{tag}-" + "w".repeat(2 + taffy_fuzz_int(seed, 12))
  let leaf_id = hot.new_leaf_with_context(leaf_st, LeafContext::new(text=txt))
  let leaf_node : FuzzShadowNode = {
    hot_id: leaf_id,
    style: leaf_st,
    text: Some(txt),
    children: [],
  }
  let inner_st : LayoutStyle = {
    ..LayoutStyle::flex_row(),
    padding: Edges::all(taffy_fuzz_int(seed, 5).to_double()),
    column_gap: 4.0,
  }
  let inner_id = hot.new_with_children(inner_st, [leaf_id])
  let inner_node : FuzzShadowNode = {
    hot_id: inner_id,
    style: inner_st,
    text: None,
    children: [leaf_node],
  }
  // Double-wrapped stretched auto-height column (directly exercises 0.3.14 boundary relayouts)
  let wrap_st = LayoutStyle::flex_column()
  let wrap_id = hot.new_with_children(wrap_st, [inner_id])
  { hot_id: wrap_id, style: wrap_st, text: None, children: [inner_node], }
}

///|
test "FUZZ Taffy: Cold-vs-Hot structural mutations (remove/insert/reorder/boundary/OOF) match fresh LayoutTree" {
  let seed : Ref[UInt32] = Ref(0xDEADBEEFU)
  for tree_idx in 0..<25 {
    let hot = LayoutTree::new()
    let groups : Array[FuzzShadowNode] = []
    let group_ids : Array[NodeId] = []
    let n_groups = 2 + taffy_fuzz_int(seed, 3)
    for g in 0..<n_groups {
      let g_children : Array[FuzzShadowNode] = []
      let g_child_ids : Array[NodeId] = []
      let n_rows = 2 + taffy_fuzz_int(seed, 4)
      for r in 0..<n_rows {
        let row_shadow = fuzz_make_row_wrapper(
          hot,
          seed,
          "\{tree_idx}-\{g}-\{r}",
        )
        g_children.push(row_shadow)
        g_child_ids.push(row_shadow.hot_id)
      }
      let mode = taffy_fuzz_int(seed, 3)
      let g_style : LayoutStyle = if mode == 0 {
        // Auto-height stretched flex column group
        {
          ..LayoutStyle::flex_column(),
          position: Relative,
          padding: Edges::symmetric(horizontal=6.0, vertical=8.0),
          row_gap: 4.0,
        }
      } else if mode == 1 {
        // Fixed-size relayout boundary container (Flex row)
        {
          ..LayoutStyle::flex_row(),
          position: Relative,
          flex_wrap: Wrap,
          width: Length(260.0 + taffy_fuzz_int(seed, 100).to_double()),
          height: Length(140.0),
          padding: Edges::all(4.0),
          column_gap: 4.0,
          row_gap: 4.0,
        }
      } else {
        // CSS Grid container
        {
          ..LayoutStyle::css_default(),
          display: Grid,
          position: Relative,
          width: Length(280.0 + taffy_fuzz_int(seed, 100).to_double()),
          grid_template_columns: [
            GridTrackSize::fr(1.0),
            GridTrackSize::minmax(Auto, Fr(1.0)),
          ],
          column_gap: 6.0,
          row_gap: 6.0,
        }
      }
      let g_id = hot.new_with_children(g_style, g_child_ids)
      group_ids.push(g_id)
      groups.push({
        hot_id: g_id,
        style: g_style,
        text: None,
        children: g_children,
      })
    }

    let root_style : LayoutStyle = {
      ..LayoutStyle::flex_column(),
      position: Relative,
      width: Length(420.0),
      row_gap: 6.0,
    }
    let root_id = hot.new_with_children(root_style, group_ids)
    let root_shadow : FuzzShadowNode = {
      hot_id: root_id,
      style: root_style,
      text: None,
      children: groups,
    }

    let mut avail = SizeSpace::definite(width=420.0, height=10000.0)
    ignore(hot.compute_layout_with_measure(root_id, avail, taffy_fuzz_measure))

    for step in 0..<24 {
      let op = taffy_fuzz_int(seed, 6)
      let g_idx = taffy_fuzz_int(seed, root_shadow.children.length())
      let grp = root_shadow.children[g_idx]

      if op == 0 && grp.children.length() > 1 {
        // Structural remove_child
        let r_idx = taffy_fuzz_int(seed, grp.children.length())
        let removed = grp.children.remove(r_idx)
        ignore(hot.remove_child(grp.hot_id, removed.hot_id))
      } else if op == 1 && grp.children.length() < 7 {
        // Structural insert_child_at_index
        let new_row = fuzz_make_row_wrapper(
          hot,
          seed,
          "ins-\{tree_idx}-\{step}",
        )
        let pos = taffy_fuzz_int(seed, grp.children.length() + 1)
        grp.children.insert(pos, new_row)
        hot.insert_child_at_index(grp.hot_id, pos, new_row.hot_id)
      } else if op == 2 && grp.children.length() >= 2 {
        // Structural set_children reorder (reverse or rotate)
        let last = grp.children.pop().unwrap()
        grp.children.insert(0, last)
        let next_ids : Array[NodeId] = []
        for ch in grp.children {
          next_ids.push(ch.hot_id)
        }
        hot.set_children(grp.hot_id, next_ids)
      } else if op == 3 && !grp.children.is_empty() {
        // Mutate nested leaf style + text context
        let r_idx = taffy_fuzz_int(seed, grp.children.length())
        let row_n = grp.children[r_idx]
        let inner_n = row_n.children[0]
        let leaf_n = inner_n.children[0]
        let next_st = fuzz_make_leaf_style(seed)
        let next_txt = "mut-\{step}-" + "z".repeat(1 + taffy_fuzz_int(seed, 18))
        leaf_n.style = next_st
        leaf_n.text = Some(next_txt)
        hot.set_style(leaf_n.hot_id, next_st)
        hot.set_node_context(
          leaf_n.hot_id,
          Some(LeafContext::new(text=next_txt)),
        )
      } else if op == 4 {
        // Mutate group padding / display toggle
        let next_disp = if grp.style.display == DisplayNone {
          Flex
        } else if taffy_fuzz_int(seed, 5) == 0 {
          DisplayNone
        } else {
          grp.style.display
        }
        let next_st = {
          ..grp.style,
          display: next_disp,
          padding: Edges::all(taffy_fuzz_int(seed, 14).to_double()),
        }
        grp.style = next_st
        hot.set_style(grp.hot_id, next_st)
      } else {
        // Root viewport width resize
        let new_w = 300.0 + taffy_fuzz_int(seed, 320).to_double()
        let next_root_st = { ..root_shadow.style, width: Length(new_w), }
        root_shadow.style = next_root_st
        hot.set_style(root_id, next_root_st)
        avail = SizeSpace::definite(width=new_w, height=10000.0)
      }

      // Incremental relayout on hot tree
      ignore(hot.relayout_boundaries(taffy_fuzz_measure))
      ignore(
        hot.compute_layout_with_measure(root_id, avail, taffy_fuzz_measure),
      )

      // Brand-new cold tree from scratch
      let cold = LayoutTree::new()
      let pairs : Array[(NodeId, NodeId)] = []
      let cold_root = fuzz_rebuild_cold(cold, root_shadow, pairs)
      ignore(
        cold.compute_layout_with_measure(cold_root, avail, taffy_fuzz_measure),
      )

      // Compare every surviving node: unrounded + rounded at 1x and 2x DPR
      let hot_r1 = hot.round_tree_cumulative(root_id, 1.0)
      let cold_r1 = cold.round_tree_cumulative(cold_root, 1.0)
      let hot_r2 = hot.round_tree_cumulative(root_id, 2.0)
      let cold_r2 = cold.round_tree_cumulative(cold_root, 2.0)

      for pair in pairs {
        let (hid, cid) = pair
        let hb = hot.unrounded_layout(hid)
        let cb = cold.unrounded_layout(cid)
        if (hb.x - cb.x).abs() > 1.0e-6 ||
          (hb.y - cb.y).abs() > 1.0e-6 ||
          (hb.width - cb.width).abs() > 1.0e-6 ||
          (hb.height - cb.height).abs() > 1.0e-6 ||
          (hb.content_width - cb.content_width).abs() > 1.0e-6 ||
          (hb.content_height - cb.content_height).abs() > 1.0e-6 {
          fail(
            "tree=\{tree_idx} step=\{step} op=\{op} hid=\{hid.key()} cid=\{cid.key()} hot=(\{hb.x},\{hb.y},\{hb.width},\{hb.height},cw=\{hb.content_width},ch=\{hb.content_height}) cold=(\{cb.x},\{cb.y},\{cb.width},\{cb.height},cw=\{cb.content_width},ch=\{cb.content_height}) st_pos=\{@debug.to_string(hot.style(hid).position)} st_disp=\{@debug.to_string(hot.style(hid).display)}",
          )
        }
        match (hot_r1.get(hid), cold_r1.get(cid)) {
          (Some(hr), Some(cr)) =>
            assert_true(
              hr.x == cr.x &&
              hr.y == cr.y &&
              hr.width == cr.width &&
              hr.height == cr.height,
            )
          (None, None) => ()
          _ => fail("rounded 1x map membership mismatch")
        }
        match (hot_r2.get(hid), cold_r2.get(cid)) {
          (Some(hr), Some(cr)) =>
            assert_true(
              hr.x == cr.x &&
              hr.y == cr.y &&
              hr.width == cr.width &&
              hr.height == cr.height,
            )
          (None, None) => ()
          _ => fail("rounded 2x map membership mismatch")
        }
      }
    }
  }
}
