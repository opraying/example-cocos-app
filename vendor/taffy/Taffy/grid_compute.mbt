/// - **Overlay**: c-procedural — Full CSS Grid container layout (`compute_grid_layout`, `compute_grid_layout_with_measure`), 2-pass track sizing, OOF collection, and scrollable overflow.

///|
/// Convert an OriginZero line to a track-vector index for absolutely
/// positioned items (upstream `try_into_track_vec_index`): lines outside the
/// final implicit grid are treated as `auto` (`None`).
fn grid_abs_line_to_vec_index(oz : Int32, counts : GridTrackCounts) -> Int32? {
  if oz < -counts.negative_implicit ||
    oz > counts.explicit + counts.positive_implicit {
    None
  } else {
    Some(2 * (oz + counts.negative_implicit))
  }
}

///|
/// Resolve an `OzAxisPair` for an absolutely positioned item (upstream
/// `resolve_absolutely_positioned_grid_tracks`): definite lines resolve
/// (equal lines become span 1, swapped lines sort), spans resolve against a
/// definite other edge, `auto` stays unresolved (`None`).
fn grid_abs_resolve_axis(
  pair : OzAxisPair,
  counts : GridTrackCounts,
) -> (Int32?, Int32?) {
  let (s_oz, e_oz) = pair.resolve_abs_bounds()
  let s_vec = match s_oz {
    Some(v) => grid_abs_line_to_vec_index(v, counts)
    None => None
  }
  let e_vec = match e_oz {
    Some(v) => grid_abs_line_to_vec_index(v, counts)
    None => None
  }
  (s_vec, e_vec)
}

///|
/// Collapsed run `[start_vec, end_vec)` (odd vector indices, step 2) containing
/// `vec_idx`, if that track is collapsed (upstream `absolute_track_edge`
/// gutter-overlap rule). Relies on interleaved `[Gutter, Track, ..., Gutter]`
/// invariant where track `k` sits at `2 * k + 1`.
fn grid_collapsed_vec_run(
  tracks : Array[GridTrack],
  vec_idx : Int32,
) -> (Int32, Int32)? {
  if vec_idx < 1 ||
    vec_idx >= tracks.length() ||
    vec_idx % 2 != 1 ||
    !tracks[vec_idx].is_collapsed {
    return None
  }
  let mut rs = vec_idx
  while rs >= 3 && tracks[rs - 2].is_collapsed {
    rs = rs - 2
  }
  let mut re = vec_idx + 2
  while re < tracks.length() && tracks[re].is_collapsed {
    re = re + 2
  }
  Some((rs, re))
}

///|
/// Physical offset of a grid line used as a start edge (upstream
/// `line_as_start_edge`): the start of the track that follows the line.
/// A line inside a collapsed auto-fit run resolves to the start of the
/// first non-collapsed track after the run (collapsed gutters overlap,
/// so the shared gutter is excluded).
fn grid_line_as_start_edge(tracks : Array[GridTrack], index : Int32) -> Double {
  let vec_idx = index + 1
  if vec_idx < tracks.length() && tracks[vec_idx].kind is Track {
    match grid_collapsed_vec_run(tracks, vec_idx) {
      Some((_, re_vec)) =>
        if re_vec < tracks.length() {
          return tracks[re_vec].offset
        }
      None => ()
    }
  }
  if index + 1 < tracks.length() {
    tracks[index + 1].offset
  } else {
    tracks[index].offset
  }
}

///|
/// Physical offset of a grid line used as an end edge (upstream
/// `line_as_end_edge`): the end of the track that precedes the line.
fn grid_line_as_end_edge(tracks : Array[GridTrack], index : Int32) -> Double {
  if index > 0 && index - 1 < tracks.length() && tracks[index - 1].kind is Track {
    match grid_collapsed_vec_run(tracks, index - 1) {
      Some((rs_vec, _)) =>
        if rs_vec >= 3 {
          let e = rs_vec - 2
          return tracks[e].offset + tracks[e].base_size
        }
      None => ()
    }
  }
  if index == 0 {
    if tracks.length() > 1 {
      tracks[1].offset
    } else {
      tracks[0].offset
    }
  } else {
    tracks[index].offset
  }
}

///|
/// RTL inline-start edge: physical right edge of the track that follows the
/// line (upstream `rtl_line_as_start_edge`).
fn grid_rtl_line_as_start_edge(
  tracks : Array[GridTrack],
  index : Int32,
) -> Double {
  let vec_idx = index + 1
  if vec_idx < tracks.length() && tracks[vec_idx].kind is Track {
    match grid_collapsed_vec_run(tracks, vec_idx) {
      Some((_, re_vec)) =>
        if re_vec < tracks.length() && re_vec > 0 {
          return tracks[re_vec - 1].offset
        }
      None => ()
    }
  }
  if tracks.length() > index + 1 {
    tracks[index].offset
  } else if index == 0 {
    tracks[0].offset
  } else {
    tracks[index - 1].offset
  }
}

///|
/// RTL inline-end edge: physical left edge of the track that precedes the
/// line (upstream `rtl_line_as_end_edge`).
fn grid_rtl_line_as_end_edge(
  tracks : Array[GridTrack],
  index : Int32,
) -> Double {
  if index > 0 && index - 1 < tracks.length() && tracks[index - 1].kind is Track {
    match grid_collapsed_vec_run(tracks, index - 1) {
      Some((rs_vec, _)) => if rs_vec >= 3 { return tracks[rs_vec - 2].offset }
      None => ()
    }
  }
  if index == 0 {
    tracks[0].offset
  } else {
    tracks[index - 1].offset
  }
}

///|
/// Re-resolve the static-position area of a hoisted absolutely positioned
/// descendant (one whose containing block is this grid container but which
/// is not a direct child) from its own `grid-column`/`grid-row` placement
/// (upstream `resolve_static_position_grid_area` applied to bubbled
/// candidates). Candidates without any definite grid line, and candidates
/// whose containing block is not this grid, pass through unchanged.
fn grid_adjust_hoisted_oof(
  tree : LayoutTree,
  container_style : LayoutStyle,
  cand : OofCandidate,
  columns : Array[GridTrack],
  rows : Array[GridTrack],
  final_col_counts : GridTrackCounts,
  final_row_counts : GridTrackCounts,
  explicit_cols : Int32,
  explicit_rows : Int32,
  is_rtl : Bool,
  width : Double,
  height : Double,
  bdr : Edges,
  gx : Double,
  gy : Double,
) -> OofCandidate {
  if !(cand.position == Absolute && container_style.position != Static) {
    return cand
  }
  let cs = tree.style(cand.node)
  let col_pair = grid_resolve_child_oz_axis(
    cs, container_style, explicit_cols, true,
  )
  let row_pair = grid_resolve_child_oz_axis(
    cs, container_style, explicit_rows, false,
  )
  let (cs_vec, ce_vec) = grid_abs_resolve_axis(col_pair, final_col_counts)
  let (rs_vec, re_vec) = grid_abs_resolve_axis(row_pair, final_row_counts)
  if cs_vec is None && ce_vec is None && rs_vec is None && re_vec is None {
    return cand
  }
  let area_left = if is_rtl {
    match ce_vec {
      Some(i) => grid_rtl_line_as_end_edge(columns, i)
      None => bdr.left + gx
    }
  } else {
    match cs_vec {
      Some(i) => grid_line_as_start_edge(columns, i)
      None => bdr.left
    }
  }
  let area_right = if is_rtl {
    match cs_vec {
      Some(i) => grid_rtl_line_as_start_edge(columns, i)
      None => width - bdr.right
    }
  } else {
    match ce_vec {
      Some(i) => grid_line_as_end_edge(columns, i)
      None => width - bdr.right - gx
    }
  }
  let area_top = match rs_vec {
    Some(i) => grid_line_as_start_edge(rows, i)
    None => bdr.top
  }
  let area_bottom = match re_vec {
    Some(i) => grid_line_as_end_edge(rows, i)
    None => height - bdr.bottom - gy
  }
  {
    ..cand,
    static_x_pos: {
      ..cand.static_x_pos,
      area_start: area_left,
      area_end: area_right,
    },
    static_y_pos: {
      ..cand.static_y_pos,
      area_start: area_top,
      area_end: area_bottom,
    },
  }
}

///|
#valtype
priv struct GridSizingResult {
  width : Double
  height : Double
  inner_min_w_opt : OptF64
  inner_max_w_opt : OptF64
  inner_min_h_opt : OptF64
  inner_max_h_opt : OptF64
  inner_w_opt : OptF64
  avail_grid_w : CompactAvail
  avail_grid_h : CompactAvail
  explicit_cols : Int32
  explicit_rows : Int32
  has_baseline_item : Bool
}

///|
fn grid_run_sizing_phase(
  tree : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
  is_perform_layout : Bool,
  axis : RequestedAxis,
  pb_w : Double,
  pb_h : Double,
  cbi_l : Double,
  cbi_r : Double,
  cbi_t : Double,
  cbi_b : Double,
  min_w : OptF64,
  max_w : OptF64,
  min_h : OptF64,
  max_h : OptF64,
  outer_w : OptF64,
  outer_h : OptF64,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  scratch : GridScratch,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> GridSizingResult {
  let cbi_w = cbi_l + cbi_r
  let cbi_h = cbi_t + cbi_b
  let inner_min_w_opt = min_w.sub_floor0(cbi_w)
  let inner_min_h_opt = min_h.sub_floor0(cbi_h)
  let inner_max_w_opt = max_w.sub_floor0(cbi_w)
  let inner_max_h_opt = max_h.sub_floor0(cbi_h)
  let mut inner_w_opt = outer_w.sub_floor0(cbi_w)
  let inner_h_opt = outer_h.sub_floor0(cbi_h)
  let col_gap = resolve_style_column_gap_opt(
    style,
    inner_w_opt,
    tree.calc_resolver,
  )
  let row_gap = resolve_style_row_gap_opt(
    style,
    inner_h_opt,
    tree.calc_resolver,
  )
  let avail_grid_w : CompactAvail = if outer_w.is_some() {
    CompactAvail::definite(
      if outer_w.0 > cbi_w {
        outer_w.0 - cbi_w
      } else {
        0.0
      },
    )
  } else if avail_w.is_definite() {
    let c = flex_clamp_f64_opt(avail_w.val, min_w, max_w)
    let f = if c < pb_w { pb_w } else { c }
    CompactAvail::definite(if f > cbi_w { f - cbi_w } else { 0.0 })
  } else {
    avail_w
  }
  let avail_grid_h : CompactAvail = if outer_h.is_some() {
    CompactAvail::definite(
      if outer_h.0 > cbi_h {
        outer_h.0 - cbi_h
      } else {
        0.0
      },
    )
  } else if avail_h.is_definite() {
    let c = flex_clamp_f64_opt(avail_h.val, min_h, max_h)
    let f = if c < pb_h { pb_h } else { c }
    CompactAvail::definite(if f > cbi_h { f - cbi_h } else { 0.0 })
  } else {
    avail_h
  }
  let af_w_outer = outer_w.or_else(max_w.or_else(min_w))
  let af_h_outer = outer_h.or_else(max_h.or_else(min_h))
  let af_w = flex_clamp_opt(af_w_outer, min_w, max_w)
    .max_floor(pb_w)
    .sub_floor0(cbi_w)
  let af_h = flex_clamp_opt(af_h_outer, min_h, max_h)
    .max_floor(pb_h)
    .sub_floor0(cbi_h)
  let col_exp = grid_compute_explicit_size(
    style.grid_template_columns,
    af_w,
    outer_w.is_some() || max_w.is_some(),
    col_gap,
  )
  let row_exp = grid_compute_explicit_size(
    style.grid_template_rows,
    af_h,
    outer_h.is_some() || max_h.is_some(),
    row_gap,
  )
  let mut explicit_cols = col_exp.total
  let mut explicit_rows = row_exp.total
  for a in style.grid_template_areas {
    if a.column_end > explicit_cols {
      explicit_cols = a.column_end
    }
    if a.row_end > explicit_rows {
      explicit_rows = a.row_end
    }
  }
  if explicit_cols > MAX_GRID_TRACKS {
    explicit_cols = MAX_GRID_TRACKS
  }
  if explicit_rows > MAX_GRID_TRACKS {
    explicit_rows = MAX_GRID_TRACKS
  }
  let child_n = tree.child_count(node)
  let items = scratch.items
  let oz_col = scratch.oz_col
  let oz_row = scratch.oz_row
  let mut order_i : UInt32 = 0U
  for ci in 0..<child_n {
    let child = tree.get_child_id(node, ci)
    let cs = tree.style(child)
    if cs.display == DisplayNone {
      if is_perform_layout {
        let _ = compute_hidden_layout(tree, child, measure)
      }
      continue
    }
    if grid_child_skips_auto_place(cs) {
      continue
    }
    oz_col.push(grid_resolve_child_oz_axis(cs, style, explicit_cols, true))
    oz_row.push(grid_resolve_child_oz_axis(cs, style, explicit_rows, false))
    scratch.push_item(
      child,
      order_i,
      match cs.align_self {
        Some(a) => a
        None => style.align_items
      },
      match cs.justify_self {
        Some(j) => j
        None => style.justify_items
      },
    )
    order_i = order_i + 1U
  }
  grid_place_items_oz_into(
    explicit_cols,
    explicit_rows,
    style.grid_auto_flow,
    scratch,
  )
  for i in 0..<items.length() {
    let r = scratch.placed_rects[i]
    let it = items[i]
    it.col_start = r.col_s
    it.col_end = r.col_e
    it.row_start = r.row_s
    it.row_end = r.row_e
  }
  let columns = scratch.columns
  let rows = scratch.rows
  grid_initialize_tracks_into(
    scratch.final_col_counts,
    style.grid_template_columns,
    style.grid_auto_columns,
    match style.column_gap_dim {
      Some(d) => d
      None => Length(col_gap)
    },
    col_exp.auto_reps,
    scratch.occ_mat,
    true,
    scratch.col_pool,
    columns,
  )
  grid_initialize_tracks_into(
    scratch.final_row_counts,
    style.grid_template_rows,
    style.grid_auto_rows,
    match style.row_gap_dim {
      Some(d) => d
      None => Length(row_gap)
    },
    row_exp.auto_reps,
    scratch.occ_mat,
    false,
    scratch.row_pool,
    rows,
  )
  grid_resolve_item_indexes(
    items,
    scratch.final_col_counts,
    scratch.final_row_counts,
    columns,
    rows,
  )
  let mut has_baseline_item = false
  for item in items {
    if item.participates_in_baseline(tree.style(item.node)) {
      has_baseline_item = true
      break
    }
  }
  let justify_content = style.justify_content
  let align_content = style.align_content
  grid_track_sizing_algorithm(
    tree, true, inner_min_w_opt, inner_max_w_opt, justify_content, avail_grid_w,
    inner_w_opt, inner_h_opt, columns, rows, items, false, has_baseline_item, scratch,
    measure,
  )
  let mut col_sum = 0.0
  for trk in columns {
    col_sum = col_sum + trk.base_size
  }
  if inner_w_opt.is_none() {
    inner_w_opt = OptF64::some(col_sum)
  }
  if !is_perform_layout && axis == Horizontal {
    let w = flex_clamp_f64_opt(col_sum + cbi_w, min_w, max_w)
    return {
      width: if w < pb_w {
        pb_w
      } else {
        w
      },
      height: 0.0,
      inner_min_w_opt,
      inner_max_w_opt,
      inner_min_h_opt,
      inner_max_h_opt,
      inner_w_opt,
      avail_grid_w,
      avail_grid_h,
      explicit_cols,
      explicit_rows,
      has_baseline_item,
    }
  }
  grid_track_sizing_algorithm(
    tree, false, inner_min_h_opt, inner_max_h_opt, align_content, avail_grid_h, inner_w_opt,
    inner_h_opt, rows, columns, items, true, false, scratch, measure,
  )
  let mut row_sum = 0.0
  for trk in rows {
    row_sum = row_sum + trk.base_size
  }
  let width = if outer_w.is_some() {
    outer_w.0
  } else {
    let c = flex_clamp_f64_opt(col_sum + cbi_w, min_w, max_w)
    if c < pb_w {
      pb_w
    } else {
      c
    }
  }
  let height = if outer_h.is_some() {
    outer_h.0
  } else {
    let c = flex_clamp_f64_opt(row_sum + cbi_h, min_h, max_h)
    if c < pb_h {
      pb_h
    } else {
      c
    }
  }
  {
    width,
    height,
    inner_min_w_opt,
    inner_max_w_opt,
    inner_min_h_opt,
    inner_max_h_opt,
    inner_w_opt,
    avail_grid_w,
    avail_grid_h,
    explicit_cols,
    explicit_rows,
    has_baseline_item,
  }
}

///|
/// Zero-alloc `ComputeSize` CSS Grid measurement taking bare scalars (`OptF64`,
/// `CompactAvail`) and pooled `GridScratch`.
fn compute_grid_size_fast(
  tree : LayoutTree,
  node : NodeId,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_w_in : OptF64,
  known_h_in : OptF64,
  parent_w_in : OptF64,
  parent_h_in : OptF64,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> MeasureSize {
  let style = tree.style(node)
  let parent_w_opt = parent_w_in.or_else(avail_w.definite_opt())
  let parent_h_opt = parent_h_in.or_else(avail_h.definite_opt())
  let pb = resolve_padding_border_axes_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let cbi = resolve_content_box_inset_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let adj = resolve_box_sizing_adjustment_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let adj_w = adj.a
  let adj_h = adj.b
  let min_ar = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(style.min_width, parent_w_opt),
    flex_resolve_dim_opt(style.min_height, parent_h_opt),
    style.aspect_ratio,
  )
  let max_ar = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(style.max_width, parent_w_opt),
    flex_resolve_dim_opt(style.max_height, parent_h_opt),
    style.aspect_ratio,
  )
  let min_w = min_ar.a.add(adj_w)
  let min_h = min_ar.b.add(adj_h)
  let max_w = max_ar.a.add(adj_w)
  let max_h = max_ar.b.add(adj_h)
  let pref : OptF64Pair = if sizing_mode == InherentSize {
    let p0 = size_apply_aspect_ratio_opt(
      flex_resolve_dim_opt(style.width, parent_w_opt),
      flex_resolve_dim_opt(style.height, parent_h_opt),
      style.aspect_ratio,
    )
    { a: p0.a.add(adj_w), b: p0.b.add(adj_h), }
  } else {
    { a: OptF64::none(), b: OptF64::none(), }
  }
  let outer_w = flex_clamp_opt(known_w_in.or_else(pref.a), min_w, max_w).max_floor(
    pb_w,
  )
  let outer_h = flex_clamp_opt(known_h_in.or_else(pref.b), min_h, max_h).max_floor(
    pb_h,
  )
  if outer_w.is_some() && outer_h.is_some() {
    return { width: outer_w.0, height: outer_h.0, baseline: 0.0 / 0.0, }
  }
  if outer_w.is_some() && axis == Horizontal {
    return { width: outer_w.0, height: 0.0, baseline: 0.0 / 0.0, }
  }
  let pool_depth = grid_pool_depth.val
  grid_pool_depth.val = pool_depth + 1
  let scratch = acquire_grid_scratch(pool_depth)
  let res = grid_run_sizing_phase(
    tree,
    node,
    style,
    false,
    axis,
    pb_w,
    pb_h,
    cbi.l,
    cbi.r,
    cbi.t,
    cbi.b,
    min_w,
    max_w,
    min_h,
    max_h,
    outer_w,
    outer_h,
    avail_w,
    avail_h,
    scratch,
    measure,
  )
  release_grid_scratch(pool_depth)
  grid_pool_depth.val = pool_depth
  { width: res.width, height: res.height, baseline: 0.0 / 0.0, }
}

///|
/// Core CSS Grid layout engine with pooled `GridScratch` and zero `Double?`/closure heap allocs.
fn compute_grid_layout_core(
  tree : LayoutTree,
  node : NodeId,
  run_mode : RunMode,
  sizing_mode : SizingMode,
  axis : RequestedAxis,
  known_w_in : OptF64,
  known_h_in : OptF64,
  parent_w_in : OptF64,
  parent_h_in : OptF64,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if run_mode == ComputeSize {
    let m = compute_grid_size_fast(
      tree, node, sizing_mode, axis, known_w_in, known_h_in, parent_w_in, parent_h_in,
      avail_w, avail_h, measure,
    )
    return LayoutOutput::new(width=m.width, height=m.height)
  }
  let style = tree.style(node)
  let is_rtl = style.writing_direction.is_rtl()
  let parent_w_opt = parent_w_in.or_else(avail_w.definite_opt())
  let parent_h_opt = parent_h_in.or_else(avail_h.definite_opt())
  let pb = resolve_padding_border_axes_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let cbi = resolve_content_box_inset_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let cbi_l = cbi.l
  let cbi_r = cbi.r
  let cbi_t = cbi.t
  let cbi_b = cbi.b
  let cbi_w = cbi_l + cbi_r
  let cbi_h = cbi_t + cbi_b
  let adj = resolve_box_sizing_adjustment_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let adj_w = adj.a
  let adj_h = adj.b
  let min_ar = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(style.min_width, parent_w_opt),
    flex_resolve_dim_opt(style.min_height, parent_h_opt),
    style.aspect_ratio,
  )
  let max_ar = size_apply_aspect_ratio_opt(
    flex_resolve_dim_opt(style.max_width, parent_w_opt),
    flex_resolve_dim_opt(style.max_height, parent_h_opt),
    style.aspect_ratio,
  )
  let min_w = min_ar.a.add(adj_w)
  let min_h = min_ar.b.add(adj_h)
  let max_w = max_ar.a.add(adj_w)
  let max_h = max_ar.b.add(adj_h)
  let pref : OptF64Pair = if sizing_mode == InherentSize {
    let p0 = size_apply_aspect_ratio_opt(
      flex_resolve_dim_opt(style.width, parent_w_opt),
      flex_resolve_dim_opt(style.height, parent_h_opt),
      style.aspect_ratio,
    )
    { a: p0.a.add(adj_w), b: p0.b.add(adj_h), }
  } else {
    { a: OptF64::none(), b: OptF64::none(), }
  }
  let outer_w = flex_clamp_opt(known_w_in.or_else(pref.a), min_w, max_w).max_floor(
    pb_w,
  )
  let outer_h = flex_clamp_opt(known_h_in.or_else(pref.b), min_h, max_h).max_floor(
    pb_h,
  )
  let pool_depth = grid_pool_depth.val
  grid_pool_depth.val = pool_depth + 1
  let scratch = acquire_grid_scratch(pool_depth)
  let res = grid_run_sizing_phase(
    tree, node, style, true, axis, pb_w, pb_h, cbi_l, cbi_r, cbi_t, cbi_b, min_w,
    max_w, min_h, max_h, outer_w, outer_h, avail_w, avail_h, scratch, measure,
  )
  let columns = scratch.columns
  let rows = scratch.rows
  let items = scratch.items
  let final_col_counts = scratch.final_col_counts
  let final_row_counts = scratch.final_row_counts
  let child_n = tree.child_count(node)
  let justify_content = style.justify_content
  let align_content = style.align_content
  let explicit_cols = res.explicit_cols
  let explicit_rows = res.explicit_rows
  let avail_grid_w = res.avail_grid_w
  let avail_grid_h = res.avail_grid_h
  let has_baseline_item = res.has_baseline_item
  let mut width = res.width
  let mut height = res.height
  let mut content_w = if width > cbi_w { width - cbi_w } else { 0.0 }
  let mut content_h = if height > cbi_h { height - cbi_h } else { 0.0 }
  let inner_w = res.inner_w_opt
  let inner_h_box = OptF64::some(content_h)
  let mut has_pct_col = false
  for t in columns {
    if t.uses_percentage() {
      has_pct_col = true
      break
    }
  }
  let mut has_pct_row = false
  for t in rows {
    if t.uses_percentage() {
      has_pct_row = true
      break
    }
  }
  let mut has_flex_col = false
  for t in columns {
    if t.kind is Track && t.is_flexible() {
      has_flex_col = true
      break
    }
  }
  let mut has_flex_row = false
  for t in rows {
    if t.kind is Track && t.is_flexible() {
      has_flex_row = true
      break
    }
  }
  let flex_col_rerun = outer_w.is_none() &&
    has_flex_col &&
    !avail_grid_w.is_min_content()
  let flex_row_rerun = outer_h.is_none() &&
    has_flex_row &&
    !avail_grid_h.is_min_content()
  let flex_basis_w_opt : OptF64 = if outer_w.is_none() &&
    style.flex_grow > 0.0 &&
    !avail_grid_w.is_min_content() {
    match tree.parent(node) {
      Some(par) => {
        let ps = tree.style(par)
        if ps.display == Flex &&
          ps.flex_direction.is_row() &&
          parent_w_opt.is_some() {
          let pw = parent_w_opt.0
          let m = resolve_style_margin_opt(
            style,
            parent_w_opt,
            tree.calc_resolver,
          )
          let mv = (if style.margin_auto.left { 0.0 } else { m.left }) +
            (if style.margin_auto.right { 0.0 } else { m.right })
          let v = pw - mv - cbi_w
          OptF64::some(if v > 0.0 { v } else { 0.0 })
        } else {
          OptF64::none()
        }
      }
      None => OptF64::none()
    }
  } else {
    OptF64::none()
  }
  let flex_basis_h_opt : OptF64 = if outer_h.is_none() &&
    style.flex_grow > 0.0 &&
    !avail_grid_h.is_min_content() {
    match tree.parent(node) {
      Some(par) => {
        let ps = tree.style(par)
        if ps.display == Flex &&
          !ps.flex_direction.is_row() &&
          parent_h_opt.is_some() {
          let ph = parent_h_opt.0
          let m = resolve_style_margin_opt(
            style,
            parent_w_opt,
            tree.calc_resolver,
          )
          let mv = (if style.margin_auto.top { 0.0 } else { m.top }) +
            (if style.margin_auto.bottom { 0.0 } else { m.bottom })
          let v = ph - mv - cbi_h
          OptF64::some(if v > 0.0 { v } else { 0.0 })
        } else {
          OptF64::none()
        }
      }
      None => OptF64::none()
    }
  } else {
    OptF64::none()
  }
  let rerun_avail_w : CompactAvail = if flex_basis_w_opt.is_some() {
    CompactAvail::definite(flex_basis_w_opt.0)
  } else if flex_col_rerun {
    CompactAvail::definite(content_w)
  } else {
    avail_grid_w
  }
  let rerun_avail_h : CompactAvail = if flex_basis_h_opt.is_some() {
    CompactAvail::definite(flex_basis_h_opt.0)
  } else if flex_row_rerun {
    CompactAvail::definite(content_h)
  } else {
    avail_grid_h
  }
  let rerun_inner_w = if flex_basis_w_opt.is_some() {
    flex_basis_w_opt
  } else {
    inner_w
  }
  let rerun_inner_h = if flex_basis_h_opt.is_some() {
    flex_basis_h_opt
  } else {
    inner_h_box
  }
  let mut rerun_col = outer_w.is_none() && (has_pct_col || flex_col_rerun)
  let mut intrinsic_col_changed = false
  if !rerun_col {
    for it in items {
      if !it.crosses_intrinsic_col {
        continue
      }
      let old_w = it.min_content_w
      it.min_content_w = OptF64::none()
      let new_w = grid_item_min_content_contrib(
        tree, it, true, rows, inner_w, inner_h_box, true, measure,
      )
      if old_w.is_some() && new_w != old_w.get() {
        intrinsic_col_changed = true
      }
      it.max_content_w = OptF64::none()
      it.minimum_w = OptF64::none()
    }
    rerun_col = intrinsic_col_changed
  } else {
    for it in items {
      it.min_content_w = OptF64::none()
      it.max_content_w = OptF64::none()
      it.minimum_w = OptF64::none()
    }
  }
  let mut rerun_row = outer_h.is_none() && (has_pct_row || flex_row_rerun)
  if rerun_row {
    for it in items {
      it.min_content_h = OptF64::none()
      it.max_content_h = OptF64::none()
      it.minimum_h = OptF64::none()
    }
  }
  if rerun_col {
    grid_track_sizing_algorithm(
      tree,
      true,
      res.inner_min_w_opt,
      res.inner_max_w_opt,
      justify_content,
      rerun_avail_w,
      rerun_inner_w,
      rerun_inner_h,
      columns,
      rows,
      items,
      true,
      has_baseline_item,
      scratch,
      measure,
    )
  }
  let mut intrinsic_row_changed = false
  if rerun_col && !rerun_row {
    for it in items {
      if !it.crosses_intrinsic_row {
        continue
      }
      let old_h = it.min_content_h
      it.min_content_h = OptF64::none()
      let new_h = grid_item_min_content_contrib(
        tree, it, false, columns, inner_w, inner_h_box, true, measure,
      )
      if old_h.is_some() && new_h != old_h.get() {
        intrinsic_row_changed = true
      }
      it.max_content_h = OptF64::none()
      it.minimum_h = OptF64::none()
    }
    rerun_row = intrinsic_row_changed
  }
  if rerun_row {
    grid_track_sizing_algorithm(
      tree,
      false,
      res.inner_min_h_opt,
      res.inner_max_h_opt,
      align_content,
      rerun_avail_h,
      rerun_inner_w,
      rerun_inner_h,
      rows,
      columns,
      items,
      true,
      false,
      scratch,
      measure,
    )
  }
  if intrinsic_col_changed && !has_pct_col {
    let mut final_col_sum = 0.0
    for trk in columns {
      final_col_sum = final_col_sum + trk.base_size
    }
    width = if outer_w.is_some() {
      outer_w.0
    } else {
      let c = flex_clamp_f64_opt(final_col_sum + cbi_w, min_w, max_w)
      if c < pb_w {
        pb_w
      } else {
        c
      }
    }
  }
  if intrinsic_row_changed && !has_pct_row {
    let mut final_row_sum = 0.0
    for trk in rows {
      final_row_sum = final_row_sum + trk.base_size
    }
    height = if outer_h.is_some() {
      outer_h.0
    } else {
      let c = flex_clamp_f64_opt(final_row_sum + cbi_h, min_h, max_h)
      if c < pb_h {
        pb_h
      } else {
        c
      }
    }
  }
  content_w = if width > cbi_w { width - cbi_w } else { 0.0 }
  content_h = if height > cbi_h { height - cbi_h } else { 0.0 }
  // 7. Align tracks inside container content box. The inline scrollbar
  // gutter used for the alignment origin is clamped to the inline size
  // without scrollbar (upstream `inline_scrollbar_gutter_for_alignment`).
  let (gx0, _) = style_scrollbar_gutter(style)
  let gx_align = if is_rtl {
    let inline_without_sb = if width > pb_w { width - pb_w } else { 0.0 }
    if gx0 < inline_without_sb {
      gx0
    } else {
      inline_without_sb
    }
  } else {
    0.0
  }
  let origin_l = cbi_l - (if is_rtl { gx0 } else { 0.0 }) + gx_align
  grid_align_interleaved_tracks(
    content_w, origin_l, columns, justify_content, is_rtl,
  )
  grid_align_interleaved_tracks(content_h, cbi_t, rows, align_content, false)
  // 8. Position & lay out items + accumulate scrollable overflow.
  let (gx, gy) = style_scrollbar_gutter(style)
  let is_sc = style.overflow_x.is_scroll_container() ||
    style.overflow_y.is_scroll_container()
  let bdr = resolve_style_border_opt(style, parent_w_opt, tree.calc_resolver)
  let pad = resolve_style_padding_opt(style, parent_w_opt, tree.calc_resolver)
  let pb_inset_l = bdr.left + (if is_rtl { gx } else { 0.0 })
  let pb_inset_t = bdr.top
  let client_w = if width - bdr.horizontal() - gx > 0.0 {
    width - bdr.horizontal() - gx
  } else {
    0.0
  }
  let client_h = if height - bdr.vertical() - gy > 0.0 {
    height - bdr.vertical() - gy
  } else {
    0.0
  }
  let ov_container : OvContainerFast = {
    parent_is_scroll_container: is_sc,
    parent_width: client_w,
    parent_height: client_h,
    reversed_x: is_rtl,
    reversed_y: false,
    pad_l: pad.left,
    pad_r: pad.right,
    pad_t: pad.top,
    pad_b: pad.bottom,
  }
  let mut ov_rect = OverflowRect::zero()
  let mut oof_list : Array[OofCandidate] = empty_oof_candidates
  let no_direct_oof = items.length() == child_n
  for item in items {
    let cs_idx = item.col_idx_start
    let ce_idx = item.col_idx_end
    let rs_idx = item.row_idx_start
    let re_idx = item.row_idx_end
    let area_left = if is_rtl {
      if ce_idx > 0 {
        columns[ce_idx - 1].offset
      } else {
        columns[0].offset
      }
    } else if cs_idx + 1 < columns.length() {
      columns[cs_idx + 1].offset
    } else {
      columns[cs_idx].offset
    }
    let area_right = if is_rtl {
      if cs_idx + 1 < columns.length() {
        columns[cs_idx + 1].offset + columns[cs_idx + 1].base_size
      } else {
        columns[cs_idx].offset + columns[cs_idx].base_size
      }
    } else if ce_idx > 0 {
      columns[ce_idx - 1].offset + columns[ce_idx - 1].base_size
    } else {
      columns[0].offset
    }
    let area_top = if rs_idx + 1 < rows.length() {
      rows[rs_idx + 1].offset
    } else {
      rows[rs_idx].offset
    }
    let area_bottom = if re_idx > 0 {
      rows[re_idx - 1].offset + rows[re_idx - 1].base_size
    } else {
      rows[0].offset
    }
    let aw = if area_right > area_left { area_right - area_left } else { 0.0 }
    let ah = if area_bottom > area_top { area_bottom - area_top } else { 0.0 }
    let contrib = grid_align_and_position_item_full(
      tree, item, area_left, area_top, aw, ah, is_rtl, pb_inset_l, pb_inset_t, ov_container,
      measure,
    )
    ov_rect = ov_rect.union(contrib)
    if no_direct_oof && !item.oof_candidates.is_empty() {
      if oof_list.is_empty() {
        oof_list = []
      }
      for c in item.oof_candidates {
        oof_list.push(
          grid_adjust_hoisted_oof(
            tree, style, c, columns, rows, final_col_counts, final_row_counts, explicit_cols,
            explicit_rows, is_rtl, width, height, bdr, gx, gy,
          ),
        )
      }
    }
  }
  // Collect OOF candidates (direct OOF children + bubbled from items).
  if !no_direct_oof {
    let mut item_cursor = 0
    for ci in 0..<child_n {
      let child = tree.get_child_id(node, ci)
      let cs = tree.style(child)
      if cs.display == DisplayNone {
        continue
      }
      if cs.position.is_out_of_flow() {
        // Upstream `AxisStaticPosition::from_alignment`: resolve
        // self-start/self-end against the item's own direction (inline axis
        // only), then map the keyword to a physical edge: Center stays,
        // End/FlexEnd flip in RTL, everything else is logical-start.
        let justify_raw = match cs.justify_self {
          Some(j) => j
          None => style.justify_items
        }
        let align_raw = match cs.align_self {
          Some(a) => a
          None => style.align_items
        }
        let item_rtl = cs.writing_direction.is_rtl()
        let justify_kw = match justify_raw.keyword() {
          SelfStart =>
            if item_rtl != is_rtl {
              AlignItems::End
            } else {
              AlignItems::Start
            }
          SelfEnd =>
            if item_rtl != is_rtl {
              AlignItems::Start
            } else {
              AlignItems::End
            }
          other => other
        }
        let sp_x_edge : AxisStaticEdge = match justify_kw {
          Center => Center
          End | FlexEnd => if is_rtl { Start } else { End }
          _ => if is_rtl { End } else { Start }
        }
        let align_kw = match align_raw.keyword() {
          SelfStart => AlignItems::Start
          SelfEnd => AlignItems::End
          other => other
        }
        let sp_y_edge : AxisStaticEdge = match align_kw {
          Center => Center
          End | FlexEnd => End
          _ => Start
        }
        if oof_list.is_empty() {
          oof_list = []
        }
        let cs_margin = resolve_style_margin(
          cs,
          Some(content_w),
          tree.calc_resolver,
        )
        // Static-position rectangle (upstream
        // `resolve_static_position_grid_area`): when this grid is the child's
        // containing block (positioned container, absolute child), the area
        // is the child's grid area bounded by the padding box on `auto`
        // sides; otherwise it is the grid's content box.
        let (area_l, area_r, area_t, area_b) = if cs.position == Absolute &&
          style.position != Static {
          let col_pair = grid_resolve_child_oz_axis(
            cs, style, explicit_cols, true,
          )
          let row_pair = grid_resolve_child_oz_axis(
            cs, style, explicit_rows, false,
          )
          let (cs_vec, ce_vec) = grid_abs_resolve_axis(
            col_pair, final_col_counts,
          )
          let (rs_vec, re_vec) = grid_abs_resolve_axis(
            row_pair, final_row_counts,
          )
          let area_left = if is_rtl {
            match ce_vec {
              Some(i) => grid_rtl_line_as_end_edge(columns, i)
              None => bdr.left + gx
            }
          } else {
            match cs_vec {
              Some(i) => grid_line_as_start_edge(columns, i)
              None => bdr.left
            }
          }
          let area_right = if is_rtl {
            match cs_vec {
              Some(i) => grid_rtl_line_as_start_edge(columns, i)
              None => width - bdr.right
            }
          } else {
            match ce_vec {
              Some(i) => grid_line_as_end_edge(columns, i)
              None => width - bdr.right - gx
            }
          }
          let area_top = match rs_vec {
            Some(i) => grid_line_as_start_edge(rows, i)
            None => bdr.top
          }
          let area_bottom = match re_vec {
            Some(i) => grid_line_as_end_edge(rows, i)
            None => height - bdr.bottom - gy
          }
          (area_left, area_right, area_top, area_bottom)
        } else {
          (cbi_l, width - cbi_r, cbi_t, height - cbi_b)
        }
        oof_list.push({
          node: child,
          position: cs.position,
          static_x: cbi_l +
          (if cs.margin_auto.left { 0.0 } else { cs_margin.left }),
          static_y: cbi_t +
          (if cs.margin_auto.top { 0.0 } else { cs_margin.top }),
          static_x_pos: AxisStaticPosition::new(
            area_start=area_l,
            area_end=area_r,
            edge=sp_x_edge,
            safe=justify_raw.is_safe(),
          ),
          static_y_pos: AxisStaticPosition::new(
            area_start=area_t,
            area_end=area_b,
            edge=sp_y_edge,
            safe=align_raw.is_safe(),
          ),
          avoid_left: None,
          avoid_right: None,
        })
      } else if item_cursor < items.length() && items[item_cursor].node == child {
        let item_oofs = items[item_cursor].oof_candidates
        if !item_oofs.is_empty() {
          if oof_list.is_empty() {
            oof_list = []
          }
          for c in item_oofs {
            oof_list.push(
              grid_adjust_hoisted_oof(
                tree, style, c, columns, rows, final_col_counts, final_row_counts,
                explicit_cols, explicit_rows, is_rtl, width, height, bdr, gx, gy,
              ),
            )
          }
        }
        item_cursor = item_cursor + 1
      }
    }
  }
  let (final_ov, scroll_cw, scroll_ch) = finalize_scrollable_overflow(
    ov_rect, client_w, client_h, is_rtl, false, is_sc,
  )
  let gclip : ClipRect? = if layout_style_clips(style) {
    Some({ x: 0.0, y: 0.0, w: width, h: height, })
  } else {
    None
  }
  tree.set_detailed(
    node,
    DetailedGrid({
      columns: detailed_tracks_from_grid_tracks(
        final_col_counts,
        columns,
        style.grid_template_column_names,
      ),
      rows: detailed_tracks_from_grid_tracks(
        final_row_counts,
        rows,
        style.grid_template_row_names,
      ),
      areas: style.grid_template_areas,
    }),
  )
  tree.set_unrounded_layout(node, {
    order: 0U,
    z_index: style.z_index,
    x: 0.0,
    y: 0.0,
    width,
    height,
    content_width: scroll_cw,
    content_height: scroll_ch,
    clip: gclip,
  })
  // Grid container first baseline (CSS Grid §10.6): first row baseline participant, else first item.
  let mut grid_baseline = OptF64::none()
  if items.length() > 0 {
    let mut min_row = items[0].row_start
    for it in items {
      if it.row_start < min_row {
        min_row = it.row_start
      }
    }
    for it in items {
      if it.row_start == min_row &&
        it.participates_in_baseline(tree.style(it.node)) {
        if it.baseline.is_some() {
          grid_baseline = OptF64::some(it.y_position + it.baseline.get())
          break
        }
      }
    }
    if grid_baseline.is_none() {
      for it in items {
        if it.row_start == min_row {
          if it.baseline.is_some() {
            grid_baseline = OptF64::some(it.y_position + it.baseline.get())
            break
          }
        }
      }
    }
  }
  let out = layout_output_box(
    width,
    height,
    grid_baseline.to_opt(),
    final_ov.left,
    final_ov.top,
    final_ov.right,
    final_ov.bottom,
    scroll_cw,
    scroll_ch,
    oof_list,
  )
  release_grid_scratch(pool_depth)
  grid_pool_depth.val = pool_depth
  out
}

///|
/// Full CSS Grid Level 1 layout engine with custom leaf `measure` callback
/// (Taffy 0.16.0 `compute/grid/mod.rs` parity).
pub fn compute_grid_layout_with_measure(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let prev_calc = active_calc_resolver.val
  let swap_calc = !physical_equal(prev_calc, tree.calc_resolver)
  if swap_calc {
    active_calc_resolver.val = tree.calc_resolver
  }
  let out = compute_grid_layout_core(
    tree,
    node,
    inputs.run_mode,
    inputs.sizing_mode,
    inputs.axis,
    OptF64::from_opt(inputs.known_width),
    OptF64::from_opt(inputs.known_height),
    OptF64::from_opt(inputs.parent_width),
    OptF64::from_opt(inputs.parent_height),
    avail_to_compact(inputs.available.width),
    avail_to_compact(inputs.available.height),
    measure,
  )
  if swap_calc {
    active_calc_resolver.val = prev_calc
  }
  out
}

///|
/// CSS Grid layout entry point using [`default_leaf_measure`].
pub fn compute_grid_layout(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
) -> LayoutOutput {
  compute_grid_layout_with_measure(tree, node, inputs, default_leaf_measure)
}
