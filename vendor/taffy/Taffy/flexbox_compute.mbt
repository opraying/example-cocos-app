/// - **Overlay**: c-procedural — CSS Flexbox container layout engine (`FlexItem`, `FlexAlgoConstants`, `compute_flexbox_layout`).

///|
/// First slice of taffy 0.15 `compute/flexbox.rs` into `LayoutTree`.
/// Source mirror: `taffy 0.15 src/compute/flexbox.rs`.
/// Full preliminary / line collect / flexible lengths still TODO.

///|
/// Intermediate flex item (subset of taffy `FlexItem`).
#unsafe_cycle_free
#derive(Debug)
pub(all) struct FlexItem {
  node : NodeId
  order : UInt32
  mut flex_grow : Double
  mut flex_shrink : Double
  mut flex_basis : Double
  mut inner_flex_basis : Double
  mut flex_basis_is_definite : Bool
  mut violation : Double
  mut frozen : Bool
  mut target_main : Double
  mut target_cross : Double
  mut outer_target_main : Double
  mut offset_main : Double
  mut offset_cross : Double
  mut hypothetical_main : Double
  mut hypothetical_cross : Double
  mut hypothetical_outer_main : Double
  mut resolved_minimum_main : Double
  mut max_main : Double?
  mut align_self : AlignItems
  mut margin_main_start : Double
  mut margin_main_end : Double
  mut margin_cross_start : Double
  mut margin_cross_end : Double
  mut margin_main_start_auto : Bool
  mut margin_main_end_auto : Bool
  mut margin_cross_start_auto : Bool
  mut margin_cross_end_auto : Bool
  mut baseline : Double
  mut first_baseline : Double?
  mut overflow_main : LayoutOverflow
  mut style_min_main : Double?
  mut style_preferred_main : Double?
  mut style_cross_size : Double?
  mut content_flex_fraction : Double
}

///|
/// `FlexItem::new` layout helper.
pub fn FlexItem::new(node : NodeId, order~ : UInt32) -> FlexItem {
  {
    node,
    order,
    flex_grow: 0.0,
    flex_shrink: 0.0,
    flex_basis: 0.0,
    inner_flex_basis: 0.0,
    flex_basis_is_definite: false,
    violation: 0.0,
    frozen: false,
    target_main: 0.0,
    target_cross: 0.0,
    outer_target_main: 0.0,
    offset_main: 0.0,
    offset_cross: 0.0,
    hypothetical_main: 0.0,
    hypothetical_cross: 0.0,
    hypothetical_outer_main: 0.0,
    resolved_minimum_main: 0.0,
    max_main: None,
    align_self: Stretch,
    margin_main_start: 0.0,
    margin_main_end: 0.0,
    margin_cross_start: 0.0,
    margin_cross_end: 0.0,
    margin_main_start_auto: false,
    margin_main_end_auto: false,
    margin_cross_start_auto: false,
    margin_cross_end_auto: false,
    baseline: 0.0,
    first_baseline: None,
    overflow_main: Visible,
    style_min_main: None,
    style_preferred_main: None,
    style_cross_size: None,
    content_flex_fraction: 0.0,
  }
}

///|
/// `FlexItem::margin_main_sum` layout helper.
pub fn FlexItem::margin_main_sum(self : FlexItem) -> Double {
  self.margin_main_start + self.margin_main_end
}

///|
/// Cached constants for one flex container pass (subset of taffy `AlgoConstants`).
#unsafe_cycle_free
#derive(Debug)
pub(all) struct FlexAlgoConstants {
  dir : FlexDirection
  is_row : Bool
  /// CSS direction:rtl (row main reverse / column cross reverse lite).
  is_rtl : Bool
  mut is_wrap : Bool
  is_wrap_reverse : Bool
  gap_main : Double
  gap_cross : Double
  justify_content : AlignContent
  align_items : AlignItems
  align_content : AlignContent
  mut container_main : Double
  mut container_cross : Double
  mut inner_main : Double
  mut inner_cross : Double
  content_box_main : Double
  content_box_cross : Double
  mut has_definite_main : Bool
  mut has_definite_cross : Bool
  /// Styled/inputs known main is definite (not parent-available fallback).
  known_main_size_is_definite : Bool
  mut min_main : Double?
  mut max_main : Double?
  mut min_cross : Double?
  mut max_cross : Double?
  line_count : Int32
  is_scroll_main : Bool
}

///|
/// Build AlgoConstants from container style + known outer size (including border + scrollbar gutters).
pub fn flex_algo_constants(
  style : LayoutStyle,
  known_width : Double?,
  known_height : Double?,
) -> FlexAlgoConstants {
  let is_row = style.flex_direction.is_row()
  let kw_opt = OptF64::from_opt(known_width)
  let kh_opt = OptF64::from_opt(known_height)
  let cbi = resolve_content_box_inset_opt(
    style,
    kw_opt,
    active_calc_resolver.val,
  )
  let inset_w = cbi.l + cbi.r
  let inset_h = cbi.t + cbi.b
  let (known_main, known_cross) = if is_row {
    (kw_opt, kh_opt)
  } else {
    (kh_opt, kw_opt)
  }
  let (inset_main, inset_cross) = if is_row {
    (inset_w, inset_h)
  } else {
    (inset_h, inset_w)
  }
  let known_main_size_is_definite = known_main.is_some()
  let (min_main, max_main) = if is_row {
    (
      flex_resolve_dim_opt(style.min_width, kw_opt).to_opt(),
      flex_resolve_dim_opt(style.max_width, kw_opt).to_opt(),
    )
  } else {
    (
      flex_resolve_dim_opt(style.min_height, kh_opt).to_opt(),
      flex_resolve_dim_opt(style.max_height, kh_opt).to_opt(),
    )
  }
  let is_scroll_main = if is_row {
    style.overflow_x == LayoutOverflow::Scroll
  } else {
    style.overflow_y == LayoutOverflow::Scroll
  }
  let inner_w_opt = kw_opt.sub_floor0(inset_w)
  let inner_h_opt = kh_opt.sub_floor0(inset_h)
  let eff_col_gap = resolve_style_column_gap_opt(
    style,
    inner_w_opt,
    active_calc_resolver.val,
  )
  let eff_row_gap = resolve_style_row_gap_opt(
    style,
    inner_h_opt,
    active_calc_resolver.val,
  )
  let gap_main = if is_row { eff_col_gap } else { eff_row_gap }
  let gap_cross = if is_row { eff_row_gap } else { eff_col_gap }
  {
    dir: style.flex_direction,
    is_row,
    is_rtl: style.writing_direction.is_rtl(),
    is_wrap: style.flex_wrap.is_wrap(),
    is_wrap_reverse: style.flex_wrap.is_reverse(),
    gap_main,
    gap_cross,
    justify_content: match style.justify_content {
      Normal => FlexStart
      other => other
    },
    align_items: flex_resolve_normal_alignment(style.align_items),
    align_content: match style.align_content {
      Normal => Stretch
      other => other
    },
    container_main: if known_main.is_some() {
      known_main.0
    } else {
      0.0
    },
    container_cross: if known_cross.is_some() {
      known_cross.0
    } else {
      0.0
    },
    inner_main: if known_main.is_some() {
      known_main.0 - inset_main
    } else {
      0.0
    },
    inner_cross: if known_cross.is_some() {
      known_cross.0 - inset_cross
    } else {
      0.0
    },
    content_box_main: inset_main,
    content_box_cross: inset_cross,
    has_definite_main: known_main_size_is_definite,
    has_definite_cross: known_cross.is_some(),
    known_main_size_is_definite,
    min_main,
    max_main,
    min_cross: if is_row {
      flex_resolve_dim_opt(style.min_height, kh_opt).to_opt()
    } else {
      flex_resolve_dim_opt(style.min_width, kw_opt).to_opt()
    },
    max_cross: if is_row {
      flex_resolve_dim_opt(style.max_height, kh_opt).to_opt()
    } else {
      flex_resolve_dim_opt(style.max_width, kw_opt).to_opt()
    },
    line_count: if style.flex_wrap.is_wrap() {
      match style.flex_line_count {
        Some(c) => if c < 1 { 1 } else { c }
        None => 1
      }
    } else {
      1
    },
    is_scroll_main,
  }
}

///|
/// Style-based known outer size for a flex container (length/% against parent
/// available; Auto → intrinsic; then aspect-ratio; then min/max clamp).
pub fn flex_styled_known_size(
  style : LayoutStyle,
  parent_w : Double?,
  parent_h : Double?,
) -> (Double?, Double?) {
  style_sized_axes(style, parent_w, parent_h)
}

///|
/// Parent available axis → optional definite px.
pub fn flex_available_definite(space : AvailableSpace) -> Double? {
  match space {
    Definite(v) => Some(v)
    MinContent | MaxContent => None
  }
}

///|
#valtype
priv struct FlexMeasured {
  width : Double
  height : Double
  item_count : Int32
  line_count : Int32
  cbi_l : Double
  cbi_r : Double
  cbi_t : Double
  cbi_b : Double
}

///|
fn flex_run_sizing_phase(
  tree : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
  item_pool : Array[FlexSlot],
  line_pool : Array[FlexLineSlot],
  constants : FlexConsts,
  collapsed_items : Array[(NodeId, UInt32, Double)],
  known_w_opt : OptF64,
  known_h_opt : OptF64,
  parent_w_opt : OptF64,
  parent_h_opt : OptF64,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  pb_w : Double,
  pb_h : Double,
  adj_w : Double,
  adj_h : Double,
  is_perform_layout : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> FlexMeasured {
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
  constants.init_from_style(
    style,
    known_w_opt,
    known_h_opt,
    cbi_w,
    cbi_h,
    parent_w_opt,
    parent_h_opt,
    adj_w,
    adj_h,
    tree.calc_resolver,
  )
  let mut item_count = flex_generate_slots_into(
    tree, node, constants, item_pool,
  )
  let mut items_view = item_pool[:item_count]
  flex_apply_base_sizes_slots(
    tree, items_view, constants, avail_w, avail_h, measure,
  )
  let main_avail = if constants.is_row { avail_w } else { avail_h }
  let wrap_limit : CompactAvail = if constants.max_main.is_some() {
    let max_size = constants.max_main.0
    let available = if main_avail.is_definite() {
      main_avail.val - constants.content_box_main
    } else {
      max_size - constants.content_box_main
    }
    let available = if constants.has_definite_main {
      constants.inner_main
    } else if available < max_size - constants.content_box_main {
      available
    } else {
      max_size - constants.content_box_main
    }
    let limited = if constants.min_main.is_some() {
      let mn_in = constants.min_main.0 - constants.content_box_main
      if available < mn_in {
        mn_in
      } else {
        available
      }
    } else {
      available
    }
    CompactAvail::definite(if limited < 0.0 { 0.0 } else { limited })
  } else if !constants.is_row && !constants.known_main_size_is_definite {
    if main_avail.is_min_content() {
      CompactAvail::min_content()
    } else {
      CompactAvail::max_content()
    }
  } else if constants.known_main_size_is_definite {
    CompactAvail::definite(constants.inner_main)
  } else if main_avail.is_definite() {
    let inner = main_avail.val - constants.content_box_main
    CompactAvail::definite(if inner > 0.0 { inner } else { 0.0 })
  } else {
    main_avail
  }
  let mut line_count = if style.flex_wrap.is_balanced() {
    flex_collect_balanced_lines_slots_into(
      items_view,
      constants.known_main_size_is_definite,
      wrap_limit,
      constants.gap_main,
      style.flex_line_count,
      line_pool,
    )
  } else {
    flex_collect_lines_slots_into(
      items_view,
      constants.is_wrap,
      constants.known_main_size_is_definite,
      wrap_limit,
      constants.gap_main,
      line_pool,
    )
  }
  let mut lines_view = line_pool[:line_count]
  let mut determined_main_inner = OptF64::none()
  let provisional_inner_main : OptF64 = if constants.has_definite_main {
    OptF64::some(constants.inner_main)
  } else {
    let cbi_main = if constants.is_row { cbi_w } else { cbi_h }
    let pb_m = if constants.is_row { pb_w } else { pb_h }
    let use_intrinsic_p = if main_avail.is_max_content() {
      true
    } else if main_avail.is_min_content() {
      !constants.is_wrap
    } else {
      false
    }
    let mut longest_line = 0.0
    if use_intrinsic_p {
      longest_line = flex_intrinsic_main_size_slots(
        tree, items_view, lines_view, constants, main_avail, measure,
      )
    } else if line_count > 1 {
      for line in lines_view {
        let end_l = line.start + line.count
        let mut lsum = flex_sum_axis_gaps(constants.gap_main, line.count)
        for i = line.start; i < end_l; i = i + 1 {
          lsum = lsum + items_view[i].hypothetical_outer_main
        }
        if lsum > longest_line {
          longest_line = lsum
        }
      }
    } else {
      longest_line = flex_sum_outer_main_intrinsic_slots(
        items_view,
        constants.gap_main,
      )
    }
    let mut raw_outer = longest_line + cbi_main
    if line_count > 1 &&
      !style.flex_wrap.is_balanced() &&
      main_avail.is_definite() {
      if main_avail.val > raw_outer {
        raw_outer = main_avail.val
      }
    }
    let clamped0 = flex_clamp_f64_opt(
      raw_outer,
      constants.min_main,
      constants.max_main,
    )
    let clamped_outer = if clamped0 < pb_m { pb_m } else { clamped0 }
    let prov_inner = if clamped_outer > cbi_main {
      clamped_outer - cbi_main
    } else {
      0.0
    }
    let new_gap_main = if constants.is_row {
      resolve_style_column_gap_opt(
        style,
        OptF64::some(prov_inner),
        tree.calc_resolver,
      )
    } else {
      resolve_style_row_gap_opt(
        style,
        OptF64::some(prov_inner),
        tree.calc_resolver,
      )
    }
    if use_intrinsic_p {
      determined_main_inner = OptF64::some(prov_inner)
    }
    if new_gap_main != constants.gap_main {
      constants.gap_main = new_gap_main
      OptF64::some(prov_inner)
    } else if clamped_outer != raw_outer || use_intrinsic_p {
      OptF64::some(prov_inner)
    } else {
      OptF64::none()
    }
  }
  for line in lines_view {
    flex_resolve_flexible_lengths_slots(
      items_view,
      line,
      provisional_inner_main,
      constants.gap_main,
      allow_shrink=!constants.is_scroll_main,
    )
  }
  flex_refresh_targets_as_outer_slots(items_view)
  flex_determine_hypothetical_cross_slots(
    tree, items_view, lines_view, constants, avail_w, avail_h, measure,
  )
  let mut any_collapsed = false
  for it in items_view {
    if tree.style(it.node).visibility == Collapse {
      any_collapsed = true
      break
    }
  }
  collapsed_items.clear()
  if any_collapsed {
    let mut strut_cross = 0.0
    let mut vis_count = 0
    for k = 0; k < item_count; k = k + 1 {
      let it = item_pool[k]
      if tree.style(it.node).visibility == Collapse {
        let c = it.target_cross + it.margin_cross_start + it.margin_cross_end
        if c > strut_cross {
          strut_cross = c
        }
        collapsed_items.push((it.node, it.order, it.target_cross))
      } else {
        if vis_count != k {
          let tmp = item_pool[vis_count]
          item_pool[vis_count] = item_pool[k]
          item_pool[k] = tmp
        }
        vis_count = vis_count + 1
      }
    }
    item_count = vis_count
    items_view = item_pool[:item_count]
    line_count = if style.flex_wrap.is_balanced() {
      flex_collect_balanced_lines_slots_into(
        items_view,
        constants.known_main_size_is_definite,
        wrap_limit,
        constants.gap_main,
        style.flex_line_count,
        line_pool,
      )
    } else {
      flex_collect_lines_slots_into(
        items_view,
        constants.is_wrap,
        constants.known_main_size_is_definite,
        wrap_limit,
        constants.gap_main,
        line_pool,
      )
    }
    let def_main_opt = if constants.has_definite_main {
      OptF64::some(constants.inner_main)
    } else {
      OptF64::none()
    }
    for li = 0; li < line_count; li = li + 1 {
      let line = line_pool[li]
      if strut_cross > line.cross_size {
        line.cross_size = strut_cross
      }
      flex_resolve_flexible_lengths_slots(
        items_view,
        line,
        def_main_opt,
        constants.gap_main,
        allow_shrink=!constants.is_scroll_main,
      )
    }
    flex_refresh_targets_as_outer_slots(items_view)
    if line_count == 0 && strut_cross > 0.0 {
      line_count = push_flex_line_slot(line_pool, line_count, 0, 0)
      line_pool[line_count - 1].cross_size = strut_cross
    }
    lines_view = line_pool[:line_count]
  }
  flex_calculate_children_base_lines_slots(
    tree, items_view, lines_view, constants, is_perform_layout, measure,
  )
  flex_determine_line_cross_sizes_slots(items_view, lines_view, constants)
  let known_main_opt = if constants.is_row { known_w_opt } else { known_h_opt }
  let known_cross_opt = if constants.is_row { known_h_opt } else { known_w_opt }
  let (cbi_main, cbi_cross) = if constants.is_row {
    (cbi_w, cbi_h)
  } else {
    (cbi_h, cbi_w)
  }
  let (pb_main, pb_cross) = if constants.is_row {
    (pb_w, pb_h)
  } else {
    (pb_h, pb_w)
  }
  let cross_known_early = known_cross_opt.is_some()
  if cross_known_early {
    let outer = known_cross_opt.0
    constants.container_cross = outer
    constants.inner_cross = if outer > cbi_cross {
      outer - cbi_cross
    } else {
      0.0
    }
    constants.has_definite_cross = true
    flex_handle_align_content_stretch_slots(lines_view, constants)
  }
  let total_line_cross = flex_sum_line_cross_slots(
    lines_view,
    constants.gap_cross,
  )
  let main_outer = if known_main_opt.is_some() {
    known_main_opt.0
  } else {
    let use_intrinsic = if main_avail.is_max_content() {
      true
    } else if main_avail.is_min_content() {
      !constants.is_wrap
    } else {
      false
    }
    let mut longest_line = 0.0
    if use_intrinsic {
      if determined_main_inner.is_some() && collapsed_items.is_empty() {
        longest_line = determined_main_inner.0
      } else {
        longest_line = flex_intrinsic_main_size_slots(
          tree, items_view, lines_view, constants, main_avail, measure,
        )
      }
    } else if line_count > 1 {
      for line in lines_view {
        let end = line.start + line.count
        let mut lsum = flex_sum_axis_gaps(constants.gap_main, line.count)
        for i = line.start; i < end; i = i + 1 {
          let it = items_view[i]
          let mc = if it.overflow_main == LayoutOverflow::Scroll {
            it.flex_basis
          } else {
            it.target_main
          }
          lsum = lsum + mc + it.margin_main_sum()
        }
        if lsum > longest_line {
          longest_line = lsum
        }
      }
    } else {
      longest_line = flex_sum_outer_main_intrinsic_slots(
        items_view,
        constants.gap_main,
      )
    }
    let mut raw_main = longest_line + cbi_main
    if line_count > 1 &&
      !style.flex_wrap.is_balanced() &&
      main_avail.is_definite() {
      if main_avail.val > raw_main {
        raw_main = main_avail.val
      }
    }
    let clamped = flex_clamp_f64_opt(
      raw_main,
      constants.min_main,
      constants.max_main,
    )
    if clamped < pb_main {
      pb_main
    } else {
      clamped
    }
  }
  let cross_outer = if known_cross_opt.is_some() {
    known_cross_opt.0
  } else {
    let clamped = flex_clamp_f64_opt(
      total_line_cross + cbi_cross,
      constants.min_cross,
      constants.max_cross,
    )
    if clamped < pb_cross {
      pb_cross
    } else {
      clamped
    }
  }
  if cross_known_early {
    constants.container_cross = cross_outer
    constants.inner_cross = if cross_outer > cbi_cross {
      cross_outer - cbi_cross
    } else {
      0.0
    }
    constants.has_definite_cross = true
  } else {
    constants.container_cross = cross_outer
    constants.inner_cross = total_line_cross
  }
  constants.container_main = main_outer
  constants.inner_main = if main_outer > cbi_main {
    main_outer - cbi_main
  } else {
    0.0
  }
  flex_determine_used_cross_slots(tree, items_view, lines_view, constants)
  flex_align_items_cross_slots(items_view, lines_view, constants)
  flex_align_flex_lines_slots(lines_view, constants)
  let (width, height) = if constants.is_row {
    (main_outer, cross_outer)
  } else {
    (cross_outer, main_outer)
  }
  { width, height, item_count, line_count, cbi_l, cbi_r, cbi_t, cbi_b, }
}

///|
/// Zero-alloc `ComputeSize` Flexbox measurement taking bare scalars (`OptF64`,
/// `CompactAvail`) and returning `#valtype MeasureSize` (0 `LayoutInput`,
/// 0 `LayoutOutput`, 0 `Double?`, 0 OOF collection).
fn compute_flexbox_size_fast(
  tree : LayoutTree,
  node : NodeId,
  sizing_mode : SizingMode,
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
  let sized = if sizing_mode == InherentSize {
    style_sized_axes_opt(style, parent_w_opt, parent_h_opt)
  } else {
    { a: OptF64::none(), b: OptF64::none(), }
  }
  let pb = resolve_padding_border_axes_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let adj = resolve_box_sizing_adjustment_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let adj_w = adj.a
  let adj_h = adj.b
  let known_w_opt = known_w_in.max_floor(pb_w).or_else(sized.a.max_floor(pb_w))
  let known_h_opt = known_h_in.max_floor(pb_h).or_else(sized.b.max_floor(pb_h))
  if known_w_opt.is_none() {
    let cap0 = flex_resolve_dim_opt(style.max_width, parent_w_opt)
    if cap0.is_some() {
      let cap = cap0.0 + adj_w
      if cap > 0.0 && style.flex_direction.is_row() && style.flex_wrap.is_wrap() {
        return compute_flexbox_size_fast(
          tree,
          node,
          sizing_mode,
          OptF64::some(cap),
          known_h_in,
          parent_w_in,
          parent_h_in,
          CompactAvail::definite(cap),
          avail_h,
          measure,
        )
      }
      if cap > 0.0 {
        let over = if avail_w.is_definite() {
          avail_w.val > cap
        } else {
          avail_w.is_max_content()
        }
        if over {
          return compute_flexbox_size_fast(
            tree,
            node,
            sizing_mode,
            known_w_in,
            known_h_in,
            parent_w_opt,
            parent_h_opt,
            CompactAvail::definite(cap),
            avail_h,
            measure,
          )
        }
      }
    }
  }
  if known_w_opt.is_some() && known_h_opt.is_some() {
    return { width: known_w_opt.0, height: known_h_opt.0, baseline: 0.0 / 0.0, }
  }
  let child_count = tree.child_count(node)
  if child_count == 0 {
    let width = if known_w_opt.is_some() {
      known_w_opt.0
    } else if parent_w_opt.is_some() {
      parent_w_opt.0
    } else {
      pb_w
    }
    let height = if known_h_opt.is_some() {
      known_h_opt.0
    } else if parent_h_opt.is_some() {
      parent_h_opt.0
    } else {
      pb_h
    }
    return { width, height, baseline: 0.0 / 0.0, }
  }
  let pool_depth = flex_pool_depth.val
  flex_pool_depth.val = pool_depth + 1
  let (item_pool, line_pool, constants, collapsed_pool) = acquire_flex_pools(
    pool_depth,
  )
  let res = flex_run_sizing_phase(
    tree, node, style, item_pool, line_pool, constants, collapsed_pool, known_w_opt,
    known_h_opt, parent_w_opt, parent_h_opt, avail_w, avail_h, pb_w, pb_h, adj_w,
    adj_h, false, measure,
  )
  let bl = flex_compute_container_baseline_opt(
    tree,
    item_pool[:res.item_count],
    line_pool[:res.line_count],
    constants,
    res.cbi_t,
    false,
  )
  release_flex_pools(pool_depth)
  flex_pool_depth.val = pool_depth
  { width: res.width, height: res.height, baseline: bl.0, }
}

///|
/// Bare-scalar `compute_flexbox_layout` entrypoint so `max-width` recursion
/// allocates 0 `LayoutInput` structs.
fn compute_flexbox_layout_fast(
  tree : LayoutTree,
  node : NodeId,
  run_mode : RunMode,
  sizing_mode : SizingMode,
  known_w_in : OptF64,
  known_h_in : OptF64,
  parent_w_in : OptF64,
  parent_h_in : OptF64,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if run_mode == ComputeSize {
    let m = compute_flexbox_size_fast(
      tree, node, sizing_mode, known_w_in, known_h_in, parent_w_in, parent_h_in,
      avail_w, avail_h, measure,
    )
    return LayoutOutput::with_baseline(
      width=m.width,
      height=m.height,
      OptF64(m.baseline).to_opt(),
    )
  }
  let style = tree.style(node)
  let parent_w_opt = parent_w_in.or_else(avail_w.definite_opt())
  let parent_h_opt = parent_h_in.or_else(avail_h.definite_opt())
  let sized = if sizing_mode == InherentSize {
    style_sized_axes_opt(style, parent_w_opt, parent_h_opt)
  } else {
    { a: OptF64::none(), b: OptF64::none(), }
  }
  let pb = resolve_padding_border_axes_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let pb_w = pb.a
  let pb_h = pb.b
  let adj = resolve_box_sizing_adjustment_opt(
    style,
    parent_w_opt,
    tree.calc_resolver,
  )
  let adj_w = adj.a
  let adj_h = adj.b
  let known_w_opt = known_w_in.max_floor(pb_w).or_else(sized.a.max_floor(pb_w))
  let known_h_opt = known_h_in.max_floor(pb_h).or_else(sized.b.max_floor(pb_h))
  if known_w_opt.is_none() {
    let cap0 = flex_resolve_dim_opt(style.max_width, parent_w_opt)
    if cap0.is_some() {
      let cap = cap0.0 + adj_w
      if cap > 0.0 && style.flex_direction.is_row() && style.flex_wrap.is_wrap() {
        return compute_flexbox_layout_fast(
          tree,
          node,
          run_mode,
          sizing_mode,
          OptF64::some(cap),
          known_h_in,
          parent_w_in,
          parent_h_in,
          CompactAvail::definite(cap),
          avail_h,
          measure,
        )
      }
      if cap > 0.0 {
        let over = if avail_w.is_definite() {
          avail_w.val > cap
        } else {
          avail_w.is_max_content()
        }
        if over {
          return compute_flexbox_layout_fast(
            tree,
            node,
            run_mode,
            sizing_mode,
            known_w_in,
            known_h_in,
            parent_w_opt,
            parent_h_opt,
            CompactAvail::definite(cap),
            avail_h,
            measure,
          )
        }
      }
    }
  }
  let child_count = tree.child_count(node)
  if child_count == 0 {
    let width = if known_w_opt.is_some() {
      known_w_opt.0
    } else if parent_w_opt.is_some() {
      parent_w_opt.0
    } else {
      pb_w
    }
    let height = if known_h_opt.is_some() {
      known_h_opt.0
    } else if parent_h_opt.is_some() {
      parent_h_opt.0
    } else {
      pb_h
    }
    let (gx, gy) = style_scrollbar_gutter(style)
    let cw = if width - style.border.horizontal() - gx > 0.0 {
      width - style.border.horizontal() - gx
    } else {
      0.0
    }
    let ch = if height - style.border.vertical() - gy > 0.0 {
      height - style.border.vertical() - gy
    } else {
      0.0
    }
    let out = layout_output_box(
      width,
      height,
      None,
      0.0,
      0.0,
      0.0,
      0.0,
      cw,
      ch,
      empty_oof_candidates[:],
    )
    if run_mode == PerformLayout {
      let fclip : ClipRect? = if layout_style_clips(style) {
        Some({ x: 0.0, y: 0.0, w: width, h: height, })
      } else {
        None
      }
      tree.set_unrounded_layout(node, {
        order: 0U,
        z_index: style.z_index,
        x: 0.0,
        y: 0.0,
        width,
        height,
        content_width: cw,
        content_height: ch,
        clip: fclip,
      })
    }
    return out
  }
  let pool_depth = flex_pool_depth.val
  flex_pool_depth.val = pool_depth + 1
  let (item_pool, line_pool, constants, collapsed_items) = acquire_flex_pools(
    pool_depth,
  )
  let res = flex_run_sizing_phase(
    tree,
    node,
    style,
    item_pool,
    line_pool,
    constants,
    collapsed_items,
    known_w_opt,
    known_h_opt,
    parent_w_opt,
    parent_h_opt,
    avail_w,
    avail_h,
    pb_w,
    pb_h,
    adj_w,
    adj_h,
    run_mode == PerformLayout,
    measure,
  )
  let items_view = item_pool[:res.item_count]
  let lines_view = line_pool[:res.line_count]
  let width = res.width
  let height = res.height
  let (gx, gy) = style_scrollbar_gutter(style)
  let is_sc = style.overflow_x.is_scroll_container() ||
    style.overflow_y.is_scroll_container()
  let pb_inset_l = style.border.left + (if constants.is_rtl { gx } else { 0.0 })
  let pb_inset_t = style.border.top
  let client_w = if width - style.border.horizontal() - gx > 0.0 {
    width - style.border.horizontal() - gx
  } else {
    0.0
  }
  let client_h = if height - style.border.vertical() - gy > 0.0 {
    height - style.border.vertical() - gy
  } else {
    0.0
  }
  let rev_x = (
      constants.is_row &&
      (
        (constants.dir.is_reverse() && !constants.is_rtl) ||
        (!constants.dir.is_reverse() && constants.is_rtl)
      )
    ) ||
    (
      !constants.is_row &&
      (
        (constants.is_wrap_reverse && !constants.is_rtl) ||
        (!constants.is_wrap_reverse && constants.is_rtl)
      )
    )
  let rev_y = (constants.is_row && constants.is_wrap_reverse) ||
    (!constants.is_row && constants.dir.is_reverse())
  let mut final_ov = OverflowRect::zero()
  let mut scroll_cw = client_w
  let mut scroll_ch = client_h
  let mut bubbled_oof : Array[OofCandidate] = empty_oof_candidates
  if run_mode == PerformLayout {
    if res.item_count < child_count {
      for ci in 0..<child_count {
        let child = tree.get_child_id(node, ci)
        if tree.style(child).display == DisplayNone {
          let _ = compute_hidden_layout(tree, child, measure)
        }
      }
    }
    flex_distribute_main_auto_margins_slots(items_view, lines_view, constants)
    let ov_c : OvContainerFast = {
      parent_is_scroll_container: is_sc,
      parent_width: client_w,
      parent_height: client_h,
      reversed_x: rev_x,
      reversed_y: rev_y,
      pad_l: style.padding.left,
      pad_r: style.padding.right,
      pad_t: style.padding.top,
      pad_b: style.padding.bottom,
    }
    let (ov_acc, bubbled) = flex_place_items_slots(
      tree,
      items_view,
      lines_view,
      constants,
      res.cbi_l,
      res.cbi_t,
      res.cbi_r,
      pb_inset_l,
      pb_inset_t,
      ov_c,
      measure,
    )
    bubbled_oof = bubbled
    // Zero-main boxes for visibility: collapse items.
    for ci in collapsed_items {
      let (cid, corder, ccross) = ci
      let (cw_i, ch_i) = if constants.is_row {
        (0.0, ccross)
      } else {
        (ccross, 0.0)
      }
      tree.set_unrounded_layout(cid, {
        ..LayoutBox::with_order(corder),
        z_index: tree.style(cid).z_index,
        width: cw_i,
        height: ch_i,
      })
    }
    let (fov, scw, sch) = finalize_scrollable_overflow(
      ov_acc, client_w, client_h, rev_x, rev_y, is_sc,
    )
    final_ov = fov
    scroll_cw = scw
    scroll_ch = sch
    tree.set_unrounded_layout(node, {
      order: 0U,
      z_index: style.z_index,
      x: 0.0,
      y: 0.0,
      width,
      height,
      content_width: scroll_cw,
      content_height: scroll_ch,
      clip: if layout_style_clips(style) {
        Some({ x: 0.0, y: 0.0, w: width, h: height, })
      } else {
        None
      },
    })
  }
  let oof = flex_collect_oof_candidates(
    tree,
    node,
    constants,
    res.cbi_l,
    res.cbi_r,
    res.cbi_t,
    res.cbi_b,
    width,
    height,
    bubbled_oof[:],
  )
  let container_baseline = flex_compute_container_baseline(
    tree,
    items_view,
    lines_view,
    constants,
    res.cbi_t,
    run_mode == PerformLayout,
  )
  release_flex_pools(pool_depth)
  flex_pool_depth.val = pool_depth
  layout_output_box(
    width,
    height,
    container_baseline,
    final_ov.left,
    final_ov.top,
    final_ov.right,
    final_ov.bottom,
    scroll_cw,
    scroll_ch,
    oof,
  )
}

///|
/// taffy `compute_flexbox_layout` entry — short-circuit when both axes known
/// under ComputeSize; empty flex uses style/available; non-empty runs base /
/// lines / flexible / cross / place (slice 2–4).
pub fn compute_flexbox_layout(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  compute_flexbox_layout_fast(
    tree,
    node,
    inputs.run_mode,
    inputs.sizing_mode,
    OptF64::from_opt(inputs.known_width),
    OptF64::from_opt(inputs.known_height),
    OptF64::from_opt(inputs.parent_width),
    OptF64::from_opt(inputs.parent_height),
    avail_to_compact(inputs.available.width),
    avail_to_compact(inputs.available.height),
    measure,
  )
}

///|
/// taffy `determine_container_main_size` intrinsic branch: content
/// contributions + flex fractions (§9.9.1), returning inner main size.
fn flex_intrinsic_main_size_slots(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
  main_avail : CompactAvail,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double {
  let mut intrinsic_main = 0.0
  for line in lines {
    let end_l = line.start + line.count
    for i = line.start; i < end_l; i = i + 1 {
      let item = items[i]
      let margin_sum = item.margin_main_sum()
      let clamping_basis : OptF64 = if constants.is_row {
        if item.style_preferred_main.is_some() {
          let pref0 = item.style_preferred_main.0
          OptF64::some(
            if item.flex_basis > pref0 {
              item.flex_basis
            } else {
              pref0
            },
          )
        } else {
          OptF64::some(item.flex_basis)
        }
      } else {
        OptF64::some(item.flex_basis)
      }
      let flex_basis_min : OptF64 = if item.flex_shrink == 0.0 {
        clamping_basis
      } else {
        OptF64::none()
      }
      let flex_basis_max : OptF64 = if item.flex_grow == 0.0 {
        clamping_basis
      } else {
        OptF64::none()
      }
      let mut min_main_size = item.resolved_minimum_main
      if item.style_min_main.is_some() && item.style_min_main.0 > min_main_size {
        min_main_size = item.style_min_main.0
      }
      if flex_basis_min.is_some() && flex_basis_min.0 > min_main_size {
        min_main_size = flex_basis_min.0
      }
      let mut max_main_size = item.max_main
      if flex_basis_max.is_some() {
        if max_main_size.is_none() || flex_basis_max.0 < max_main_size.0 {
          max_main_size = flex_basis_max
        }
      }
      let max_le_min = max_main_size.is_some() &&
        max_main_size.0 <= min_main_size
      let max_le_pref = item.style_preferred_main.is_some() &&
        max_main_size.is_some() &&
        max_main_size.0 <= item.style_preferred_main.0
      let st_i = tree.style(item.node)
      let (pb_w_i, pb_h_i) = style_padding_border_axes(st_i)
      let pb_main_i = if constants.is_row { pb_w_i } else { pb_h_i }
      let is_scroll_item = st_i.overflow_x.is_scroll_container() ||
        st_i.overflow_y.is_scroll_container()
      let content_contribution : Double = if (max_le_min || max_le_pref) &&
        item.style_preferred_main.is_some() {
        let pref0 = item.style_preferred_main.0
        flex_clamp_f64_opt(pref0, OptF64::some(min_main_size), max_main_size) +
        margin_sum
      } else if max_le_min {
        min_main_size + margin_sum
      } else if is_scroll_item {
        item.flex_basis + margin_sum
      } else if item.style_preferred_main.is_some() {
        let pref0 = item.style_preferred_main.0
        let inner_pref = if pref0 > pb_main_i { pref0 } else { pb_main_i }
        let base_c = if constants.is_row {
          inner_pref
        } else if inner_pref > item.flex_basis {
          inner_pref
        } else {
          item.flex_basis
        }
        flex_clamp_f64_opt(
          base_c + margin_sum,
          item.style_min_main,
          item.max_main,
        )
      } else {
        let avail_cross2 : CompactAvail = if constants.has_definite_cross {
          CompactAvail::definite(
            flex_divided_cross_space_fast(constants, constants.inner_cross),
          )
        } else {
          CompactAvail::max_content()
        }
        let known_cross2 : OptF64 = if item.style_cross_size.is_some() {
          item.style_cross_size
        } else if item.align_self == Stretch &&
          !item.margin_cross_start_auto &&
          !item.margin_cross_end_auto &&
          constants.has_definite_cross {
          let s2 = flex_divided_cross_space_fast(
              constants,
              constants.inner_cross,
            ) -
            item.margin_cross_start -
            item.margin_cross_end
          OptF64::some(if s2 > 0.0 { s2 } else { 0.0 })
        } else {
          OptF64::none()
        }
        let main_avail_c = main_avail
        let (aw2, ah2) = if constants.is_row {
          (main_avail_c, avail_cross2)
        } else {
          (avail_cross2, main_avail_c)
        }
        let measured2 = tree.measure_child_size_fast(
          item.node,
          ContentSize,
          if constants.is_row {
            Horizontal
          } else {
            Vertical
          },
          if constants.is_row {
            OptF64::none()
          } else {
            known_cross2
          },
          if constants.is_row {
            known_cross2
          } else {
            OptF64::none()
          },
          flex_child_parent_width_fast(constants),
          flex_child_parent_height_fast(constants),
          aw2,
          ah2,
          false,
          false,
          measure,
        )
        let mut inner_sz = if constants.is_row {
          measured2.width
        } else {
          measured2.height
        }
        match st_i.aspect_ratio {
          Some(ratio2) if ratio2 > 0.0 && known_cross2.is_some() => {
            let c2 = known_cross2.0
            let transferred2 = if constants.is_row {
              c2 * ratio2
            } else {
              c2 / ratio2
            }
            if transferred2 > inner_sz {
              inner_sz = transferred2
            }
          }
          _ => ()
        }
        let base2 = if constants.is_row {
          inner_sz
        } else if inner_sz > item.flex_basis {
          inner_sz
        } else {
          item.flex_basis
        }
        flex_clamp_f64_opt(
          base2 + margin_sum,
          item.style_min_main,
          item.max_main,
        )
      }
      let diff = content_contribution - margin_sum - item.flex_basis
      item.content_flex_fraction = if diff > 0.0 {
        let denom = if item.flex_grow > 1.0 { item.flex_grow } else { 1.0 }
        diff / denom
      } else if diff < 0.0 {
        let shrink1 = if item.flex_shrink > 1.0 {
          item.flex_shrink
        } else {
          1.0
        }
        let denom2 = shrink1 * item.inner_flex_basis
        if denom2 == 0.0 {
          0.0
        } else {
          diff / denom2
        }
      } else {
        0.0
      }
    }
    let mut largest_item_size = 0.0
    let mut line_sum = 0.0
    for i = line.start; i < end_l; i = i + 1 {
      let item = items[i]
      let frac = item.content_flex_fraction
      let grow1 = if item.flex_grow > 1.0 { item.flex_grow } else { 1.0 }
      let flex_contrib = if frac > 0.0 {
        if item.flex_grow == 0.0 {
          0.0
        } else {
          grow1 * frac
        }
      } else if frac < 0.0 {
        let shrink1 = if item.flex_shrink > 1.0 {
          item.flex_shrink
        } else {
          1.0
        }
        let ss = shrink1 * item.inner_flex_basis
        if ss == 0.0 {
          0.0
        } else {
          ss * frac
        }
      } else {
        0.0
      }
      let size_i = flex_clamp_f64_opt(
          item.flex_basis + flex_contrib,
          OptF64::some(item.resolved_minimum_main),
          item.max_main,
        ) +
        item.margin_main_sum()
      line_sum = line_sum + size_i
      if constants.is_wrap && constants.is_row {
        let unclamped_contrib = if frac > 0.0 {
          grow1 * frac
        } else {
          flex_contrib
        }
        let unclamped_size = item.flex_basis +
          unclamped_contrib +
          item.margin_main_sum()
        if unclamped_size > largest_item_size {
          largest_item_size = unclamped_size
        }
      }
    }
    let gap_sum_l = flex_sum_axis_gaps(constants.gap_main, line.count)
    let mut line_main = line_sum + gap_sum_l
    if largest_item_size > line_main {
      line_main = largest_item_size
    }
    if line_main > intrinsic_main {
      intrinsic_main = line_main
    }
  }
  intrinsic_main
}
