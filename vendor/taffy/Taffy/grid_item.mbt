/// - **Overlay**: c-procedural — CSS Grid item state (`GridItemState`), track-index resolution, and intrinsic size contribution measurement.

///|
priv struct OptF64(Double)

///|
#inline
fn OptF64::none() -> OptF64 {
  OptF64(0.0 / 0.0)
}

///|
#inline
fn OptF64::some(v : Double) -> OptF64 {
  OptF64(v)
}

///|
#inline
fn OptF64::is_some(self : OptF64) -> Bool {
  !self.0.is_nan()
}

///|
#inline
fn OptF64::get(self : OptF64) -> Double {
  self.0
}

///|
#inline
fn OptF64::unwrap_or(self : OptF64, default : Double) -> Double {
  if self.0.is_nan() {
    default
  } else {
    self.0
  }
}

///|
/// Per-item state for one CSS Grid layout pass (mirroring Taffy 0.16.0 `GridItem`).
#unsafe_cycle_free
priv struct GridItemState {
  mut node : NodeId
  mut source_order : UInt32
  mut col_start : Int32
  mut col_end : Int32
  mut row_start : Int32
  mut row_end : Int32
  mut col_idx_start : Int32
  mut col_idx_end : Int32
  mut row_idx_start : Int32
  mut row_idx_end : Int32
  mut crosses_flex_col : Bool
  mut crosses_intrinsic_col : Bool
  mut crosses_flex_row : Bool
  mut crosses_intrinsic_row : Bool
  mut align_self : AlignItems
  mut justify_self : AlignItems
  mut baseline : OptF64
  mut baseline_shim : Double
  mut min_content_w : OptF64
  mut min_content_h : OptF64
  mut max_content_w : OptF64
  mut max_content_h : OptF64
  mut minimum_w : OptF64
  mut minimum_h : OptF64
  mut y_position : Double
  mut oof_candidates : Array[OofCandidate]
}

///|
fn GridItemState::blank() -> GridItemState {
  {
    node: NodeId::from_index(0),
    source_order: 0U,
    col_start: 0,
    col_end: 1,
    row_start: 0,
    row_end: 1,
    col_idx_start: 0,
    col_idx_end: 0,
    row_idx_start: 0,
    row_idx_end: 0,
    crosses_flex_col: false,
    crosses_intrinsic_col: false,
    crosses_flex_row: false,
    crosses_intrinsic_row: false,
    align_self: Stretch,
    justify_self: Stretch,
    baseline: OptF64::none(),
    baseline_shim: 0.0,
    min_content_w: OptF64::none(),
    min_content_h: OptF64::none(),
    max_content_w: OptF64::none(),
    max_content_h: OptF64::none(),
    minimum_w: OptF64::none(),
    minimum_h: OptF64::none(),
    y_position: 0.0,
    oof_candidates: empty_oof_candidates,
  }
}

///|
#inline
fn GridItemState::reset(
  self : GridItemState,
  node : NodeId,
  source_order : UInt32,
  align_self : AlignItems,
  justify_self : AlignItems,
) -> Unit {
  self.node = node
  self.source_order = source_order
  self.col_start = 0
  self.col_end = 1
  self.row_start = 0
  self.row_end = 1
  self.col_idx_start = 0
  self.col_idx_end = 0
  self.row_idx_start = 0
  self.row_idx_end = 0
  self.crosses_flex_col = false
  self.crosses_intrinsic_col = false
  self.crosses_flex_row = false
  self.crosses_intrinsic_row = false
  self.align_self = align_self
  self.justify_self = justify_self
  self.baseline = OptF64::none()
  self.baseline_shim = 0.0
  self.min_content_w = OptF64::none()
  self.min_content_h = OptF64::none()
  self.max_content_w = OptF64::none()
  self.max_content_h = OptF64::none()
  self.minimum_w = OptF64::none()
  self.minimum_h = OptF64::none()
  self.y_position = 0.0
  self.oof_candidates = empty_oof_candidates
}

///|
fn GridItemState::span(self : GridItemState, is_inline : Bool) -> Int32 {
  if is_inline {
    self.col_end - self.col_start
  } else {
    self.row_end - self.row_start
  }
}

///|
#inline
fn GridItemState::idx_start(self : GridItemState, is_inline : Bool) -> Int32 {
  if is_inline {
    self.col_idx_start + 1
  } else {
    self.row_idx_start + 1
  }
}

///|
#inline
fn GridItemState::idx_end(self : GridItemState, is_inline : Bool) -> Int32 {
  if is_inline {
    self.col_idx_end
  } else {
    self.row_idx_end
  }
}

///|
fn GridItemState::crosses_flex(self : GridItemState, is_inline : Bool) -> Bool {
  if is_inline {
    self.crosses_flex_col
  } else {
    self.crosses_flex_row
  }
}

///|
fn GridItemState::crosses_intrinsic(
  self : GridItemState,
  is_inline : Bool,
) -> Bool {
  if is_inline {
    self.crosses_intrinsic_col
  } else {
    self.crosses_intrinsic_row
  }
}

///|
fn GridItemState::participates_in_baseline(
  self : GridItemState,
  style : LayoutStyle,
) -> Bool {
  let has_auto_block_margin = style.margin_auto.top || style.margin_auto.bottom
  let cyclic_block = grid_dim_uses_percentage(style.height) &&
    (self.crosses_intrinsic_row || self.crosses_flex_row)
  self.align_self == Baseline && !has_auto_block_margin && !cyclic_block
}

///|
fn grid_resolve_item_indexes(
  items : Array[GridItemState],
  col_counts : GridTrackCounts,
  row_counts : GridTrackCounts,
  columns : Array[GridTrack],
  rows : Array[GridTrack],
) -> Unit {
  for item in items {
    item.col_idx_start = col_counts.oz_line_to_vec_index(item.col_start)
    item.col_idx_end = col_counts.oz_line_to_vec_index(item.col_end)
    item.row_idx_start = row_counts.oz_line_to_vec_index(item.row_start)
    item.row_idx_end = row_counts.oz_line_to_vec_index(item.row_end)
    let mut fc = false
    let mut ic = false
    let mut i = item.col_idx_start + 1
    while i < item.col_idx_end && i < columns.length() {
      if columns[i].is_flexible() {
        fc = true
      }
      if columns[i].has_intrinsic_sizing() {
        ic = true
      }
      i = i + 1
    }
    item.crosses_flex_col = fc
    item.crosses_intrinsic_col = ic
    let mut fr = false
    let mut ir = false
    let mut j = item.row_idx_start + 1
    while j < item.row_idx_end && j < rows.length() {
      if rows[j].is_flexible() {
        fr = true
      }
      if rows[j].has_intrinsic_sizing() {
        ir = true
      }
      j = j + 1
    }
    item.crosses_flex_row = fr
    item.crosses_intrinsic_row = ir
  }
}

///|
/// Estimate an item's grid area size `(width, height)` as unboxed `OptF64Pair`
/// from the other axis's tracks.
#inline
fn grid_item_area_estimate(
  item : GridItemState,
  is_inline : Bool,
  other_tracks : Array[GridTrack],
  inner_w : OptF64,
  inner_h : OptF64,
  use_base_size : Bool,
) -> OptF64Pair {
  let other_parent = if is_inline { inner_h } else { inner_w }
  let os = item.idx_start(!is_inline)
  let oe = item.idx_end(!is_inline)
  let mut sum = 0.0
  let mut all_known = true
  let mut i = os
  while i < oe && i < other_tracks.length() {
    let trk = other_tracks[i]
    let est = if use_base_size {
      OptF64::some(trk.base_size)
    } else {
      grid_dim_definite_opt(trk.max_fn, other_parent)
    }
    if est.is_some() {
      sum = sum + est.0 + trk.content_alignment_adjustment
    } else {
      all_known = false
      break
    }
    i = i + 1
  }
  let other_size = if all_known { OptF64::some(sum) } else { OptF64::none() }
  if is_inline {
    { a: OptF64::none(), b: other_size, }
  } else {
    { a: other_size, b: OptF64::none(), }
  }
}

///|
fn grid_item_margins_sum(
  style : LayoutStyle,
  cb_width : OptF64,
  calc : ((Int32, Double) -> Double)?,
  baseline_shim : Double,
  is_inline : Bool,
) -> Double {
  let m = resolve_style_margin_opt(style, cb_width, calc)
  if is_inline {
    let ml = if style.margin_auto.left { 0.0 } else { m.left }
    let mr = if style.margin_auto.right { 0.0 } else { m.right }
    ml + mr
  } else {
    let mt = if style.margin_auto.top { 0.0 } else { m.top }
    let mb = if style.margin_auto.bottom { 0.0 } else { m.bottom }
    mt + mb + baseline_shim
  }
}

///|
/// Measure an item's intrinsic contribution along `is_inline` under `avail_axis`
/// (`MinContent` or `MaxContent`), returning border-box + margins.
fn grid_item_measure_contribution(
  tree : LayoutTree,
  item : GridItemState,
  is_inline : Bool,
  avail_axis : CompactAvail,
  other_tracks : Array[GridTrack],
  inner_w : OptF64,
  inner_h : OptF64,
  use_base_size : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double {
  let style = tree.style(item.node)
  let area = grid_item_area_estimate(
    item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
  )
  let area_w = area.a
  let area_h = area.b
  let pb = resolve_padding_border_axes_opt(style, area_w, tree.calc_resolver)
  let pb_w = pb.a
  let pb_h = pb.b
  let adj = resolve_box_sizing_adjustment_opt(style, area_w, tree.calc_resolver)
  let adj_w = adj.a
  let adj_h = adj.b
  let sw0 = flex_resolve_dim_opt(style.width, area_w)
  let sh0 = flex_resolve_dim_opt(style.height, area_h)
  let ar = size_apply_aspect_ratio_opt(
    if sw0.is_some() {
      sw0
    } else {
      OptF64::from_opt(style.intrinsic_width)
    },
    if sh0.is_some() {
      sh0
    } else {
      OptF64::from_opt(style.intrinsic_height)
    },
    style.aspect_ratio,
  )
  let sw = if sw0.is_some() || (style.intrinsic_width is None && ar.a.is_some()) {
    ar.a.add(adj_w)
  } else {
    ar.a
  }
  let sh = if sh0.is_some() ||
    (style.intrinsic_height is None && ar.b.is_some()) {
    ar.b.add(adj_h)
  } else {
    ar.b
  }
  let min_w = flex_resolve_dim_opt(style.min_width, area_w).add(adj_w)
  let min_h = flex_resolve_dim_opt(style.min_height, area_h).add(adj_h)
  let max_w = flex_resolve_dim_opt(style.max_width, area_w).add(adj_w)
  let max_h = flex_resolve_dim_opt(style.max_height, area_h).add(adj_h)
  let mut known_w = flex_clamp_opt(sw, min_w, max_w)
  let known_h = flex_clamp_opt(sh, min_h, max_h)
  let other_margin_sum = grid_item_margins_sum(
    style,
    area_w,
    tree.calc_resolver,
    item.baseline_shim,
    !is_inline,
  )
  let is_replaced = style.item_is_replaced ||
    style.intrinsic_width is Some(_) ||
    style.intrinsic_height is Some(_)
  let justify_stretch = match item.justify_self {
    Stretch => true
    Normal => !style.width.is_sizing_keyword() && !is_replaced
    _ => false
  }
  if known_w.is_none() &&
    !is_inline &&
    justify_stretch &&
    !style.margin_auto.left &&
    !style.margin_auto.right &&
    style.aspect_ratio is None &&
    area_w.is_some() {
    let rem = area_w.0 - other_margin_sum
    let raw = if rem > 0.0 { rem } else { 0.0 }
    let clamped = flex_clamp_f64_opt(raw, min_w, max_w)
    known_w = OptF64::some(if clamped < pb_w { pb_w } else { clamped })
  }
  let other_area = if is_inline { area_h } else { area_w }
  let avail_other = if other_area.is_some() {
    let rem = other_area.0 - other_margin_sum
    CompactAvail::definite(if rem > 0.0 { rem } else { 0.0 })
  } else {
    CompactAvail::max_content()
  }
  // Check sizing keyword on the queried axis (min-content / max-content / fit-content).
  let queried_dim = if is_inline { style.width } else { style.height }
  let eff_avail_axis = match queried_dim {
    MinContent => CompactAvail::min_content()
    MaxContent => CompactAvail::max_content()
    FitContent(px) => CompactAvail::definite(px)
    FitContentPercent(p) => {
      let b_opt = if is_inline { inner_w } else { inner_h }
      if b_opt.is_some() {
        CompactAvail::definite(b_opt.0 * p)
      } else {
        avail_axis
      }
    }
    _ => avail_axis
  }
  let known_axis = if is_inline { known_w } else { known_h }
  let pb_axis = if is_inline { pb_w } else { pb_h }
  let min_axis = if is_inline { min_w } else { min_h }
  let max_axis = if is_inline { max_w } else { max_h }
  let border_box = if known_axis.is_some() {
    if known_axis.0 < pb_axis {
      pb_axis
    } else {
      known_axis.0
    }
  } else {
    let aw_fast = if is_inline { eff_avail_axis } else { avail_other }
    let ah_fast = if is_inline { avail_other } else { eff_avail_axis }
    let req_axis : RequestedAxis = if is_inline { Horizontal } else { Vertical }
    let out = tree.measure_child_size_fast(
      item.node,
      InherentSize,
      req_axis,
      known_w,
      known_h,
      area_w,
      area_h,
      aw_fast,
      ah_fast,
      false,
      false,
      measure,
    )
    let raw = if is_inline { out.width } else { out.height }
    let clamped = flex_clamp_f64_opt(raw, min_axis, max_axis)
    if clamped < pb_axis {
      pb_axis
    } else {
      clamped
    }
  }
  border_box +
  grid_item_margins_sum(
    style,
    area_w,
    tree.calc_resolver,
    item.baseline_shim,
    is_inline,
  )
}

///|
fn grid_item_min_content_contrib(
  tree : LayoutTree,
  item : GridItemState,
  is_inline : Bool,
  other_tracks : Array[GridTrack],
  inner_w : OptF64,
  inner_h : OptF64,
  use_base_size : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double {
  let cached = if is_inline { item.min_content_w } else { item.min_content_h }
  if cached.is_some() {
    return cached.get()
  }
  let v = grid_item_measure_contribution(
    tree,
    item,
    is_inline,
    CompactAvail::min_content(),
    other_tracks,
    inner_w,
    inner_h,
    use_base_size,
    measure,
  )
  if is_inline {
    item.min_content_w = OptF64::some(v)
  } else {
    item.min_content_h = OptF64::some(v)
  }
  v
}

///|
fn grid_item_max_content_contrib(
  tree : LayoutTree,
  item : GridItemState,
  is_inline : Bool,
  other_tracks : Array[GridTrack],
  inner_w : OptF64,
  inner_h : OptF64,
  use_base_size : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double {
  let cached = if is_inline { item.max_content_w } else { item.max_content_h }
  if cached.is_some() {
    return cached.get()
  }
  let v = grid_item_measure_contribution(
    tree,
    item,
    is_inline,
    CompactAvail::max_content(),
    other_tracks,
    inner_w,
    inner_h,
    use_base_size,
    measure,
  )
  if is_inline {
    item.max_content_w = OptF64::some(v)
  } else {
    item.max_content_h = OptF64::some(v)
  }
  v
}

///|
/// Whether the automatic minimum size is content-based (upstream
/// `use_content_based_minimum`): the item spans an auto-min track and either
/// spans a single track or no flexible track.
fn grid_item_use_content_based_minimum(
  item : GridItemState,
  is_inline : Bool,
  axis_tracks : Array[GridTrack],
  axis_parent : OptF64,
) -> Bool {
  let s_idx = item.idx_start(is_inline)
  let e_idx = item.idx_end(is_inline)
  let mut spanned_count = 0
  let mut spans_auto_min = false
  let mut spans_flex = false
  let mut i = s_idx
  while i < e_idx && i < axis_tracks.length() {
    let trk = axis_tracks[i]
    if trk.kind is Track {
      spanned_count = spanned_count + 1
      if grid_dim_behaves_as_auto_opt(trk.min_fn, axis_parent) {
        spans_auto_min = true
      }
      if trk.is_flexible() {
        spans_flex = true
      }
    }
    i = i + 1
  }
  spans_auto_min && (spanned_count == 1 || !spans_flex)
}

///|
/// CSS Grid §6.6 Automatic Minimum Size & minimum contribution of a grid item.
fn grid_item_minimum_contrib(
  tree : LayoutTree,
  item : GridItemState,
  is_inline : Bool,
  axis_tracks : Array[GridTrack],
  other_tracks : Array[GridTrack],
  inner_w : OptF64,
  inner_h : OptF64,
  use_base_size : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double {
  let cached = if is_inline { item.minimum_w } else { item.minimum_h }
  if cached.is_some() {
    return cached.get()
  }
  let style = tree.style(item.node)
  let area = grid_item_area_estimate(
    item, is_inline, other_tracks, inner_w, inner_h, use_base_size,
  )
  let area_w = area.a
  let area_h = area.b
  let pb = resolve_padding_border_axes_opt(style, area_w, tree.calc_resolver)
  let pb_w = pb.a
  let pb_h = pb.b
  let adj = resolve_box_sizing_adjustment_opt(style, area_w, tree.calc_resolver)
  let adj_w = adj.a
  let adj_h = adj.b
  let pb_axis = if is_inline { pb_w } else { pb_h }
  let adj_axis = if is_inline { adj_w } else { adj_h }
  let area_axis = if is_inline { area_w } else { area_h }
  let min_dim = if is_inline { style.min_width } else { style.min_height }
  let size_dim = if is_inline { style.width } else { style.height }
  let max_dim = if is_inline { style.max_width } else { style.max_height }
  let ov_axis = if is_inline { style.overflow_x } else { style.overflow_y }
  let margin_sum = grid_item_margins_sum(
    style,
    area_w,
    tree.calc_resolver,
    item.baseline_shim,
    is_inline,
  )
  // Queried-axis grid-area estimate (upstream `grid_area_size`): spanned axis
  // tracks (and internal gutters) estimated by definite max sizing function
  // in pass 1, or by base size on re-runs. A percentage minimum size against
  // an indefinite grid area resolves against zero (cyclic percentage).
  let axis_parent_opt = if is_inline { inner_w } else { inner_h }
  let axis_estimate : OptF64 = {
    let s_idx = item.idx_start(is_inline)
    let e_idx = item.idx_end(is_inline)
    let mut sum = 0.0
    let mut all_known = e_idx > s_idx
    let mut i = s_idx
    while i < e_idx && i < axis_tracks.length() {
      let trk = axis_tracks[i]
      let est = if use_base_size {
        OptF64::some(trk.base_size)
      } else {
        grid_dim_definite_opt(trk.max_fn, axis_parent_opt)
      }
      if est.is_some() {
        sum = sum + est.0
      } else {
        all_known = false
        break
      }
      i = i + 1
    }
    if all_known {
      OptF64::some(sum)
    } else {
      OptF64::none()
    }
  }
  let area_axis_eff = area_axis.or_else(axis_estimate)
  // Explicit definite min-size wins directly (plus box-sizing adjustment, floored by pb).
  let resolved_min0 = flex_resolve_dim_opt(min_dim, area_axis_eff)
  let resolved_min = if resolved_min0.is_some() {
    resolved_min0.add(adj_axis)
  } else {
    match min_dim {
      Percent(_) | Calc(_) => OptF64::some(adj_axis)
      _ => OptF64::none()
    }
  }
  let resolved_size = flex_resolve_dim_opt(size_dim, area_axis_eff).add(
    adj_axis,
  )
  let resolved_max = flex_resolve_dim_opt(max_dim, area_axis_eff).add(adj_axis)
  let size_is_definite = match size_dim {
    Length(_) => true
    Percent(_) | Calc(_) => area_axis_eff.is_some()
    _ => false
  }
  // A sizing-keyword preferred size (other than `stretch`) does not behave
  // as auto: its minimum contribution is its min-content contribution,
  // without the fixed-track clamp below (upstream `minimum_contribution`).
  let is_sizing_kw = match size_dim {
    MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword => true
    _ => false
  }
  let contrib = if size_is_definite {
    let base = if resolved_size.is_some() { resolved_size.0 } else { 0.0 }
    let clamped = flex_clamp_f64_opt(base, resolved_min, resolved_max)
    (if clamped < pb_axis { pb_axis } else { clamped }) + margin_sum
  } else if is_sizing_kw {
    grid_item_min_content_contrib(
      tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
    )
  } else if resolved_min.is_some() {
    let mn = resolved_min.0
    (if mn < pb_axis { pb_axis } else { mn }) + margin_sum
  } else if ov_axis.is_scroll_container() {
    // Auto minimum size: scroll containers have automatic minimum size 0 (floored by pb).
    pb_axis + margin_sum
  } else if !grid_item_use_content_based_minimum(
      item, is_inline, axis_tracks, axis_parent_opt,
    ) {
    // Automatic minimum is zero unless the item spans an auto-min
    // track and (spans a single track or no flexible track).
    pb_axis + margin_sum
  } else {
    // Non-scroll container: min-content contribution clamped by spanned fixed max & item max-size.
    let mc = grid_item_min_content_contrib(
      tree, item, is_inline, other_tracks, inner_w, inner_h, use_base_size, measure,
    )
    let mut out = mc
    if resolved_max.is_some() {
      let hi_m = resolved_max.0 + margin_sum
      if out > hi_m {
        out = hi_m
      }
    }
    // Content-based minimum is clamped by the sum of fixed max track
    // sizing functions spanned (upstream `spanned_fixed_track_limit`):
    // `min(mc, max(limit, padding_border))` on the inner size, i.e.
    // `max(limit, pb + margins)` once margins/shim are added back.
    let floor_v = pb_axis + margin_sum
    let limit = grid_spanned_fixed_track_limit(
      item, is_inline, axis_tracks, axis_parent_opt,
    )
    if limit.is_some() {
      let clamped_limit = if limit.0 < floor_v { floor_v } else { limit.0 }
      if out > clamped_limit {
        out = clamped_limit
      }
    }
    if out < floor_v {
      out = floor_v
    }
    out
  }
  if is_inline {
    item.minimum_w = OptF64::some(contrib)
  } else {
    item.minimum_h = OptF64::some(contrib)
  }
  contrib
}

///|
/// Strict definite value (`Length`/`Percent`/`Calc` only, upstream
/// `definite_value`): `fit-content` does not clamp the content-based minimum.
fn grid_dim_strict_definite(dim : Dimension, basis : OptF64) -> OptF64 {
  match dim {
    Length(v) => OptF64::some(if v < 0.0 { 0.0 } else { v })
    Percent(p) =>
      if basis.is_some() {
        let v = p * basis.0
        OptF64::some(if v < 0.0 { 0.0 } else { v })
      } else {
        OptF64::none()
      }
    Calc(id) =>
      if basis.is_some() {
        match active_calc_resolver.val {
          Some(f) => {
            let v = f(id, basis.0)
            OptF64::some(if v < 0.0 { 0.0 } else { v })
          }
          None => OptF64::some(0.0)
        }
      } else {
        OptF64::none()
      }
    _ => OptF64::none()
  }
}

///|
/// Sum of strict-definite max track sizing functions across an item's spanned
/// range (if ALL spanned tracks have one), for the minimum-contribution clamp.
fn grid_spanned_fixed_track_limit(
  item : GridItemState,
  is_inline : Bool,
  axis_tracks : Array[GridTrack],
  axis_inner : OptF64,
) -> OptF64 {
  let s = item.idx_start(is_inline)
  let e = item.idx_end(is_inline)
  let mut sum = 0.0
  let mut i = s
  while i < e && i < axis_tracks.length() {
    let lim = grid_dim_strict_definite(axis_tracks[i].max_fn, axis_inner)
    if lim.is_none() {
      return OptF64::none()
    }
    sum = sum + lim.0
    i = i + 1
  }
  OptF64::some(sum)
}

///|
/// Sum of fixed max track sizing functions across an item's spanned range (if ALL spanned tracks have one).
fn grid_spanned_track_limit(
  item : GridItemState,
  is_inline : Bool,
  axis_tracks : Array[GridTrack],
  axis_inner : OptF64,
) -> OptF64 {
  let s = item.idx_start(is_inline)
  let e = item.idx_end(is_inline)
  let mut sum = 0.0
  let mut i = s
  while i < e && i < axis_tracks.length() {
    let lim = grid_dim_definite_limit_opt(axis_tracks[i].max_fn, axis_inner)
    if lim.is_none() {
      return OptF64::none()
    }
    sum = sum + lim.0
    i = i + 1
  }
  OptF64::some(sum)
}
