/// - **Overlay**: c-procedural — Flexbox base sizing, line wrapping, flexible-length resolution, and baseline computation.

///|
/// Flex lines + base size + flexible lengths + cross/align (taffy §9.2–9.6 subset).

///|
/// A contiguous range of items in the flex item array.
#unsafe_cycle_free
#derive(Debug)
pub(all) struct FlexLine {
  start : Int32
  count : Int32
  mut cross_size : Double
  mut offset_cross : Double
}

///|
/// `FlexLine::new` layout helper.
pub fn FlexLine::new(start~ : Int32, count~ : Int32) -> FlexLine {
  { start, count, cross_size: 0.0, offset_cross: 0.0, }
}

///|
/// Row + align-self baseline + non-auto cross margins.
pub fn flex_participates_in_baseline_alignment(
  item : FlexItem,
  is_row : Bool,
) -> Bool {
  is_row &&
  item.align_self.is_baseline() &&
  !item.margin_cross_start_auto &&
  !item.margin_cross_end_auto
}

///|
fn flex_apply_base_sizes_slots(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  constants : FlexConsts,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  let percent_main_opt = if constants.known_main_size_is_definite {
    OptF64::some(constants.inner_main)
  } else {
    OptF64::none()
  }
  let cross_opt = if constants.has_definite_cross {
    OptF64::some(constants.inner_cross)
  } else {
    OptF64::none()
  }
  for item in items {
    let style = tree.style(item.node)
    let percent_w_opt = if constants.is_row {
      percent_main_opt
    } else {
      cross_opt
    }
    let cpad = resolve_style_padding_opt(
      style,
      percent_w_opt,
      tree.calc_resolver,
    )
    let cbdr = resolve_style_border_opt(
      style,
      percent_w_opt,
      tree.calc_resolver,
    )
    let pad_main = if constants.is_row {
      cpad.horizontal()
    } else {
      cpad.vertical()
    }
    let border_main = if constants.is_row {
      cbdr.horizontal()
    } else {
      cbdr.vertical()
    }
    let pb_main = pad_main + border_main
    let adj = resolve_box_sizing_adjustment_opt(
      style,
      percent_w_opt,
      tree.calc_resolver,
    )
    let adj_w = adj.a
    let adj_h = adj.b
    let adj_main = if constants.is_row { adj_w } else { adj_h }
    let adj_cross = if constants.is_row { adj_h } else { adj_w }
    let sized = if constants.is_row {
      style_sized_axes_opt(style, percent_main_opt, cross_opt)
    } else {
      style_sized_axes_opt(style, cross_opt, percent_main_opt)
    }
    let main_from_size_opt = if constants.is_row { sized.a } else { sized.b }
    let styled_cross_opt = if constants.is_row { sized.b } else { sized.a }
    item.style_preferred_main = main_from_size_opt
    item.style_cross_size = styled_cross_opt
    let cross_from_size_opt = if styled_cross_opt.is_some() {
      styled_cross_opt
    } else if !constants.is_wrap &&
      constants.has_definite_cross &&
      (item.align_self == Stretch || item.align_self == Normal) &&
      !item.margin_cross_start_auto &&
      !item.margin_cross_end_auto {
      let mut s = constants.inner_cross -
        item.margin_cross_start -
        item.margin_cross_end
      let (min_c, max_c) = if constants.is_row {
        (style.min_height, style.max_height)
      } else {
        (style.min_width, style.max_width)
      }
      let hi_opt = flex_resolve_dim_opt(max_c, cross_opt)
      if hi_opt.is_some() && s > hi_opt.0 + adj_cross {
        s = hi_opt.0 + adj_cross
      }
      let lo_opt = flex_resolve_dim_opt(min_c, cross_opt)
      if lo_opt.is_some() && s < lo_opt.0 + adj_cross {
        s = lo_opt.0 + adj_cross
      }
      OptF64::some(if s > 0.0 { s } else { 0.0 })
    } else {
      OptF64::none()
    }
    let resolved_basis_opt = flex_resolve_dim_opt(
      style.flex_basis,
      percent_main_opt,
    ).add(adj_main)
    let main_stretch_opt = if percent_main_opt.is_some() {
      let s = percent_main_opt.0 - item.margin_main_sum()
      OptF64::some(if s > 0.0 { s } else { 0.0 })
    } else {
      OptF64::none()
    }
    let main_dim_style = if constants.is_row {
      style.width
    } else {
      style.height
    }
    let kw_res = if style.flex_basis.is_sizing_keyword() {
      resolve_sizing_keyword_fast(
        style.flex_basis,
        main_stretch_opt,
        percent_main_opt,
      )
    } else if style.flex_basis == Auto &&
      resolved_basis_opt.is_none() &&
      main_from_size_opt.is_none() &&
      main_dim_style.is_sizing_keyword() {
      resolve_sizing_keyword_fast(
        main_dim_style, main_stretch_opt, percent_main_opt,
      )
    } else {
      SizingKeywordFast::none()
    }
    let (basis0, definite) = if kw_res.tag == 1 {
      (kw_res.val, true)
    } else if resolved_basis_opt.is_some() {
      (resolved_basis_opt.0, true)
    } else if style.flex_basis == Auto && main_from_size_opt.is_some() {
      (main_from_size_opt.0, true)
    } else {
      let ar_main_opt = match style.aspect_ratio {
        Some(ratio) if ratio > 0.0 && cross_from_size_opt.is_some() => {
          let c_sz = cross_from_size_opt.0
          let derived = if constants.is_row {
            c_sz * ratio
          } else {
            c_sz / ratio
          }
          OptF64::some(derived)
        }
        _ => OptF64::none()
      }
      if ar_main_opt.is_some() {
        (ar_main_opt.0, true)
      } else {
        let offered_main = if constants.is_row { avail_w } else { avail_h }
        let offered_cross = if constants.is_row { avail_h } else { avail_w }
        let avail_main : CompactAvail = if kw_res.tag >= 2 {
          kw_res.measure_avail()
        } else if offered_main.is_min_content() {
          CompactAvail::min_content()
        } else {
          CompactAvail::max_content()
        }
        let (pw_b, ph_b) = if constants.is_row {
          (percent_main_opt, cross_opt)
        } else {
          (cross_opt, percent_main_opt)
        }
        let raw_min_w_b = flex_resolve_dim_opt(style.min_width, pw_b).add(adj_w)
        let raw_min_h_b = flex_resolve_dim_opt(style.min_height, ph_b).add(
          adj_h,
        )
        let raw_max_w_b = flex_resolve_dim_opt(style.max_width, pw_b).add(adj_w)
        let raw_max_h_b = flex_resolve_dim_opt(style.max_height, ph_b).add(
          adj_h,
        )
        let tmin_b : OptF64Pair = if style.aspect_ratio is Some(_) {
          size_apply_aspect_ratio_opt(
            raw_min_w_b,
            raw_min_h_b,
            style.aspect_ratio,
          )
        } else {
          { a: raw_min_w_b, b: raw_min_h_b, }
        }
        let tmax_b : OptF64Pair = if style.aspect_ratio is Some(_) {
          size_apply_aspect_ratio_opt(
            raw_max_w_b,
            raw_max_h_b,
            style.aspect_ratio,
          )
        } else {
          { a: raw_max_w_b, b: raw_max_h_b, }
        }
        let (tmin_c_b, tmax_c_b) = if constants.is_row {
          (tmin_b.b, tmax_b.b)
        } else {
          (tmin_b.a, tmax_b.a)
        }
        let avail_cross : CompactAvail = if constants.has_definite_cross {
          let av3 = flex_divided_cross_space_fast(
              constants,
              constants.inner_cross,
            ) -
            item.margin_cross_start -
            item.margin_cross_end
          let clamped_av3 = flex_clamp_f64_opt(
            if av3 < 0.0 {
              0.0
            } else {
              av3
            },
            tmin_c_b,
            tmax_c_b,
          )
          CompactAvail::definite(clamped_av3)
        } else {
          offered_cross
        }
        let (aw_b, ah_b) = if constants.is_row {
          (avail_main, avail_cross)
        } else {
          (avail_cross, avail_main)
        }
        let measured = tree.measure_child_size_fast(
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
            cross_from_size_opt
          },
          if constants.is_row {
            cross_from_size_opt
          } else {
            OptF64::none()
          },
          flex_child_parent_width_fast(constants),
          flex_child_parent_height_fast(constants),
          aw_b,
          ah_b,
          false,
          false,
          measure,
        )
        if !measured.baseline.is_nan() {
          item.first_baseline = OptF64::some(measured.baseline)
        }
        let mut m = if constants.is_row {
          measured.width
        } else {
          measured.height
        }
        let item_ov = if constants.is_row {
          style.overflow_x
        } else {
          style.overflow_y
        }
        if item_ov == LayoutOverflow::Scroll && avail_main.is_definite() {
          if m > avail_main.val {
            m = avail_main.val
          }
        }
        (m, false)
      }
    }
    // Floor flex basis at padding+border main sum.
    let basis = if basis0 < pb_main { pb_main } else { basis0 }
    let inner = basis - pb_main
    item.flex_basis = basis
    item.inner_flex_basis = if inner < 0.0 { 0.0 } else { inner }
    item.flex_basis_is_definite = definite
    if styled_cross_opt.is_some() {
      let v = styled_cross_opt.0
      let pb_cross = if constants.is_row {
        cpad.vertical() + cbdr.vertical()
      } else {
        cpad.horizontal() + cbdr.horizontal()
      }
      let floored = if v < pb_cross { pb_cross } else { v }
      item.hypothetical_cross = floored
      item.target_cross = floored
    }
    let min_dim = if constants.is_row {
      style.min_width
    } else {
      style.min_height
    }
    let (pw_c, ph_c) = if constants.is_row {
      (percent_main_opt, cross_opt)
    } else {
      (cross_opt, percent_main_opt)
    }
    let raw_max_w = flex_resolve_dim_opt(style.max_width, pw_c).add(adj_w)
    let raw_max_h = flex_resolve_dim_opt(style.max_height, ph_c).add(adj_h)
    let tr_max : OptF64Pair = if style.aspect_ratio is Some(_) {
      size_apply_aspect_ratio_opt(raw_max_w, raw_max_h, style.aspect_ratio)
    } else {
      { a: raw_max_w, b: raw_max_h, }
    }
    let raw_min_w = flex_resolve_dim_opt(style.min_width, pw_c).add(adj_w)
    let raw_min_h = flex_resolve_dim_opt(style.min_height, ph_c).add(adj_h)
    let tr_min : OptF64Pair = if style.aspect_ratio is Some(_) {
      size_apply_aspect_ratio_opt(raw_min_w, raw_min_h, style.aspect_ratio)
    } else {
      { a: raw_min_w, b: raw_min_h, }
    }
    let max_main = if constants.is_row { raw_max_w } else { raw_max_h }
    let transferred_max_main = if constants.is_row {
      tr_max.a
    } else {
      tr_max.b
    }
    let transferred_min_main = if constants.is_row {
      tr_min.a
    } else {
      tr_min.b
    }
    item.max_main = max_main
    let item_overflow_main = if constants.is_row {
      style.overflow_x
    } else {
      style.overflow_y
    }
    item.resolved_minimum_main = match min_dim {
      Auto =>
        if constants.is_scroll_main {
          let mut unshrunk = basis
          if max_main.is_some() && unshrunk > max_main.0 {
            unshrunk = max_main.0
          }
          if unshrunk < pb_main {
            pb_main
          } else {
            unshrunk
          }
        } else if item_overflow_main.is_scroll_container() {
          pb_main
        } else {
          let avail_cross : CompactAvail = if constants.has_definite_cross {
            let av2 = flex_divided_cross_space_fast(
                constants,
                constants.inner_cross,
              ) -
              item.margin_cross_start -
              item.margin_cross_end
            let (tmin_c2, tmax_c2) = if constants.is_row {
              (tr_min.b, tr_max.b)
            } else {
              (tr_min.a, tr_max.a)
            }
            CompactAvail::definite(
              flex_clamp_f64_opt(
                if av2 < 0.0 {
                  0.0
                } else {
                  av2
                },
                tmin_c2,
                tmax_c2,
              ),
            )
          } else {
            CompactAvail::max_content()
          }
          let (aw_m, ah_m) = if constants.is_row {
            (CompactAvail::min_content(), avail_cross)
          } else {
            (avail_cross, CompactAvail::min_content())
          }
          let measured = tree.measure_child_size_fast(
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
              cross_from_size_opt
            },
            if constants.is_row {
              cross_from_size_opt
            } else {
              OptF64::none()
            },
            flex_child_parent_width_fast(constants),
            flex_child_parent_height_fast(constants),
            aw_m,
            ah_m,
            false,
            false,
            measure,
          )
          let mut min_content = if constants.is_row {
            measured.width
          } else {
            measured.height
          }
          if main_from_size_opt.is_some() && min_content > main_from_size_opt.0 {
            min_content = main_from_size_opt.0
          }
          if transferred_max_main.is_some() &&
            min_content > transferred_max_main.0 {
            min_content = transferred_max_main.0
          }
          if min_content < pb_main {
            pb_main
          } else {
            min_content
          }
        }
      other => {
        let resolved_style_min_opt = flex_resolve_dim_opt(
          other, percent_main_opt,
        ).add(adj_main)
        item.style_min_main = resolved_style_min_opt
        resolved_style_min_opt.unwrap_or(0.0)
      }
    }
    // taffy `maybe_clamp`: max first, then min, so min wins when min > max.
    let mut hypo = basis
    if transferred_max_main.is_some() && hypo > transferred_max_main.0 {
      hypo = transferred_max_main.0
    }
    let hypo_min = if transferred_min_main.is_some() &&
      transferred_min_main.0 > item.resolved_minimum_main {
      transferred_min_main.0
    } else {
      item.resolved_minimum_main
    }
    if hypo < hypo_min {
      hypo = hypo_min
    }
    if hypo < pb_main {
      hypo = pb_main
    }
    item.hypothetical_main = hypo
    item.target_main = hypo
    item.hypothetical_outer_main = hypo + item.margin_main_sum()
  }
}

///|
/// Apply flex base sizes from style; when main/basis Auto, content-measure
/// via `tree.compute_child_layout` (ComputeSize). Auto min → min-content.
pub fn flex_apply_base_sizes(
  tree : LayoutTree,
  items : ArrayView[FlexItem],
  constants : FlexAlgoConstants,
  available : SizeSpace,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  let slots = flex_items_to_slots(items)
  flex_apply_base_sizes_slots(
    tree,
    slots[:],
    flex_consts_from_public(constants),
    avail_to_compact(available.width),
    avail_to_compact(available.height),
    measure,
  )
  flex_slots_copy_back(slots[:], items)
}

///|
fn flex_collect_lines_slots_into(
  items : ArrayView[FlexSlot],
  is_wrap : Bool,
  known_main_size_is_definite : Bool,
  main_available : CompactAvail,
  gap_main : Double,
  line_pool : Array[FlexLineSlot],
) -> Int32 {
  let n = items.length()
  let mut line_count = 0
  if n == 0 {
    return 0
  }
  if !is_wrap {
    return push_flex_line_slot(line_pool, line_count, 0, n)
  }
  if !known_main_size_is_definite && main_available.tag == 2 {
    return push_flex_line_slot(line_pool, line_count, 0, n)
  }
  if main_available.tag == 2 {
    push_flex_line_slot(line_pool, line_count, 0, n)
  } else if main_available.tag == 1 {
    for i = 0; i < n; i = i + 1 {
      line_count = push_flex_line_slot(line_pool, line_count, i, 1)
    }
    line_count
  } else {
    let limit = main_available.val
    let wrap_eps = 1.0e-6
    let mut start = 0
    while start < n {
      let mut line_length = 0.0
      let mut end = start
      while end < n {
        let gap = if end == start { 0.0 } else { gap_main }
        let next_len = line_length + items[end].hypothetical_outer_main + gap
        if next_len > limit + wrap_eps && end != start {
          break
        }
        line_length = next_len
        end = end + 1
      }
      line_count = push_flex_line_slot(
        line_pool,
        line_count,
        start,
        end - start,
      )
      start = end
    }
    line_count
  }
}

///|
/// Collect items into lines. Index-based (no borrows).
/// `known_main_size_is_definite` gates wrapping; when indefinite, MaxContent
/// stays single-line while Definite/MinContent still wrap (row-vs-available).
pub fn flex_collect_lines(
  items : ArrayView[FlexItem],
  is_wrap : Bool,
  known_main_size_is_definite : Bool,
  main_available : AvailableSpace,
  gap_main : Double,
) -> Array[FlexLine] {
  let slots = flex_items_to_slots(items)
  let line_pool : Array[FlexLineSlot] = []
  let lc = flex_collect_lines_slots_into(
    slots[:],
    is_wrap,
    known_main_size_is_definite,
    avail_to_compact(main_available),
    gap_main,
    line_pool,
  )
  let out : Array[FlexLine] = Array(capacity=lc)
  for i = 0; i < lc; i = i + 1 {
    let ls = line_pool[i]
    out.push(FlexLine::new(start=ls.start, count=ls.count))
  }
  out
}

///|
fn flex_resolve_flexible_lengths_slots(
  items : ArrayView[FlexSlot],
  line : FlexLineSlot,
  inner_main : OptF64,
  gap_main : Double,
  allow_shrink~ : Bool = true,
) -> Unit {
  let end = line.start + line.count
  let n = line.count
  if n <= 0 || line.start < 0 || end > items.length() {
    return
  }
  let gap_sum = flex_sum_axis_gaps(gap_main, n)
  let mut hypo_sum = 0.0
  for i = line.start; i < end; i = i + 1 {
    // SAFETY: `0 <= line.start <= i < end <= items.length()` guarded above.
    hypo_sum = hypo_sum + items.unsafe_get(i).hypothetical_outer_main
  }
  let used_factor = gap_sum + hypo_sum
  let container = if inner_main.is_some() { inner_main.0 } else { used_factor }
  let growing = used_factor < container
  let shrinking = allow_shrink && used_factor > container
  let exactly = !growing && !shrinking
  for i = line.start; i < end; i = i + 1 {
    let item = items.unsafe_get(i)
    item.target_main = item.hypothetical_main
    let freeze = exactly ||
      (item.flex_grow == 0.0 && item.flex_shrink == 0.0) ||
      (growing && item.flex_basis > item.hypothetical_main) ||
      (shrinking && item.flex_basis < item.hypothetical_main)
    item.frozen = freeze
    item.outer_target_main = item.target_main + item.margin_main_sum()
  }
  if exactly {
    return
  }
  let mut used_space = gap_sum
  for i = line.start; i < end; i = i + 1 {
    let item = items.unsafe_get(i)
    let add = if item.frozen {
      item.outer_target_main
    } else {
      item.flex_basis + item.margin_main_sum()
    }
    used_space = used_space + add
  }
  let initial_free = container - used_space
  while true {
    let mut all_frozen = true
    for i = line.start; i < end; i = i + 1 {
      if !items.unsafe_get(i).frozen {
        all_frozen = false
      }
    }
    if all_frozen {
      break
    }
    used_space = gap_sum
    let mut sum_grow = 0.0
    let mut sum_shrink = 0.0
    let mut sum_scaled_shrink = 0.0
    for i = line.start; i < end; i = i + 1 {
      let item = items.unsafe_get(i)
      if item.frozen {
        used_space = used_space + item.outer_target_main
      } else {
        used_space = used_space + item.flex_basis + item.margin_main_sum()
        sum_grow = sum_grow + item.flex_grow
        sum_shrink = sum_shrink + item.flex_shrink
        sum_scaled_shrink = sum_scaled_shrink +
          item.inner_flex_basis * item.flex_shrink
      }
    }
    let mut free = container - used_space
    if growing && sum_grow < 1.0 && sum_grow > 0.0 {
      let scaled = initial_free * sum_grow
      if scaled.abs() < free.abs() {
        free = scaled
      }
    } else if shrinking && sum_shrink < 1.0 && sum_shrink > 0.0 {
      let scaled = initial_free * sum_shrink
      if scaled.abs() < free.abs() {
        free = scaled
      }
    }
    if free != 0.0 {
      if growing && sum_grow > 0.0 {
        for i = line.start; i < end; i = i + 1 {
          let item = items.unsafe_get(i)
          if !item.frozen {
            item.target_main = item.flex_basis +
              free * (item.flex_grow / sum_grow)
          }
        }
      } else if shrinking && sum_scaled_shrink > 0.0 {
        for i = line.start; i < end; i = i + 1 {
          let item = items.unsafe_get(i)
          if !item.frozen {
            let scaled = item.inner_flex_basis * item.flex_shrink
            item.target_main = item.flex_basis +
              free * (scaled / sum_scaled_shrink)
          }
        }
      }
    }
    let mut total_violation = 0.0
    for i = line.start; i < end; i = i + 1 {
      let item = items.unsafe_get(i)
      if item.frozen {
        continue
      }
      let unclamped = item.target_main
      let mut clamped = unclamped
      if item.max_main.is_some() && clamped > item.max_main.0 {
        clamped = item.max_main.0
      }
      if clamped < item.resolved_minimum_main {
        clamped = item.resolved_minimum_main
      }
      if clamped < 0.0 {
        clamped = 0.0
      }
      item.violation = clamped - unclamped
      item.target_main = clamped
      item.outer_target_main = clamped + item.margin_main_sum()
      total_violation = total_violation + item.violation
    }
    for i = line.start; i < end; i = i + 1 {
      let item = items.unsafe_get(i)
      if item.frozen {
        continue
      }
      if total_violation > 0.0 {
        item.frozen = item.violation > 0.0
      } else if total_violation < 0.0 {
        item.frozen = item.violation < 0.0
      } else {
        item.frozen = true
      }
    }
  }
}

///|
/// Distribute free space on one line (`resolve_flexible_lengths`).
pub fn flex_resolve_flexible_lengths(
  items : ArrayView[FlexItem],
  line : FlexLine,
  inner_main : Double?,
  gap_main : Double,
  allow_shrink~ : Bool = true,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let ls : FlexLineSlot = {
    start: line.start,
    count: line.count,
    cross_size: line.cross_size,
    offset_cross: line.offset_cross,
  }
  flex_resolve_flexible_lengths_slots(
    slots[:],
    ls,
    OptF64::from_opt(inner_main),
    gap_main,
    allow_shrink~,
  )
  flex_slots_copy_back(slots[:], items)
}

///|
fn flex_refresh_targets_as_outer_slots(items : ArrayView[FlexSlot]) -> Unit {
  for item in items {
    item.outer_target_main = item.target_main + item.margin_main_sum()
    item.hypothetical_outer_main = item.hypothetical_main +
      item.margin_main_sum()
  }
}

///|
/// `flex_refresh_targets_as_outer` layout helper.
pub fn flex_refresh_targets_as_outer(items : ArrayView[FlexItem]) -> Unit {
  for item in items {
    item.outer_target_main = item.target_main + item.margin_main_sum()
    item.hypothetical_outer_main = item.hypothetical_main +
      item.margin_main_sum()
  }
}

///|
fn flex_determine_hypothetical_cross_slots(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
  avail_w : CompactAvail,
  avail_h : CompactAvail,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  // The parent's definite cross size is a cap even when this container's
  // own cross size is auto. Otherwise a column item reports its
  // max-content width and paints wider than the column.
  let offered_cross = if constants.is_row { avail_h } else { avail_w }
  let container_cross_opt : OptF64 = if constants.has_definite_cross {
    OptF64::some(constants.inner_cross)
  } else {
    offered_cross.definite_opt()
  }
  for line in lines {
    let end = line.start + line.count
    for i = line.start; i < end; i = i + 1 {
      let item = items[i]
      let style = tree.style(item.node)
      let basis = container_cross_opt
      let (min_dim, max_dim) = if constants.is_row {
        (style.min_height, style.max_height)
      } else {
        (style.min_width, style.max_width)
      }
      let (adj_w, adj_h) = style_box_sizing_adjustment(style)
      let adj_cross = if constants.is_row { adj_h } else { adj_w }
      let (pb_w, pb_h) = style_padding_border_axes(style)
      let pb_cross = if constants.is_row { pb_h } else { pb_w }
      let min_cross = flex_resolve_dim_opt(min_dim, basis).add(adj_cross)
      let max_cross = flex_resolve_dim_opt(max_dim, basis).add(adj_cross)
      let cross_tp = if style.aspect_ratio is Some(_) {
        let main_basis_h = if constants.is_row {
          if constants.known_main_size_is_definite ||
            constants.has_definite_main {
            OptF64::some(constants.inner_main)
          } else {
            OptF64::none()
          }
        } else if constants.known_main_size_is_definite {
          OptF64::some(constants.inner_main)
        } else {
          OptF64::none()
        }
        let (main_min_dim, main_max_dim) = if constants.is_row {
          (style.min_width, style.max_width)
        } else {
          (style.min_height, style.max_height)
        }
        let adj_main_h = if constants.is_row { adj_w } else { adj_h }
        let raw_main_min = flex_resolve_dim_opt(main_min_dim, main_basis_h).add(
          adj_main_h,
        )
        let raw_main_max = flex_resolve_dim_opt(main_max_dim, main_basis_h).add(
          adj_main_h,
        )
        let tmn = if constants.is_row {
          size_apply_aspect_ratio_opt(
            raw_main_min,
            min_cross,
            style.aspect_ratio,
          )
        } else {
          size_apply_aspect_ratio_opt(
            min_cross,
            raw_main_min,
            style.aspect_ratio,
          )
        }
        let tmx = if constants.is_row {
          size_apply_aspect_ratio_opt(
            raw_main_max,
            max_cross,
            style.aspect_ratio,
          )
        } else {
          size_apply_aspect_ratio_opt(
            max_cross,
            raw_main_max,
            style.aspect_ratio,
          )
        }
        if constants.is_row {
          ({ a: tmn.b, b: tmx.b, } : OptF64Pair)
        } else {
          ({ a: tmn.a, b: tmx.a, } : OptF64Pair)
        }
      } else {
        ({ a: min_cross, b: max_cross, } : OptF64Pair)
      }
      let min_cross_t = cross_tp.a
      let max_cross_t = cross_tp.b
      let cross_dim_style = if constants.is_row {
        style.height
      } else {
        style.width
      }
      let cross_is_auto = cross_dim_style == Auto
      match style.aspect_ratio {
        Some(ratio) if ratio > 0.0 && cross_is_auto && item.target_main > 0.0 => {
          let derived = if constants.is_row {
            item.target_main / ratio
          } else {
            item.target_main * ratio
          }
          let cross0 = flex_clamp_f64_opt(derived, min_cross_t, max_cross_t)
          let cross = if cross0 < pb_cross { pb_cross } else { cross0 }
          item.hypothetical_cross = cross
          item.target_cross = cross
          continue
        }
        _ => ()
      }
      let cross_stretch_opt = if container_cross_opt.is_some() {
        let s = flex_divided_cross_space_fast(constants, container_cross_opt.0) -
          item.margin_cross_start -
          item.margin_cross_end
        OptF64::some(if s > 0.0 { s } else { 0.0 })
      } else {
        OptF64::none()
      }
      let kw_cross = resolve_sizing_keyword_fast(
        cross_dim_style, cross_stretch_opt, container_cross_opt,
      )
      if kw_cross.tag == 1 {
        let cross0 = flex_clamp_f64_opt(kw_cross.val, min_cross, max_cross)
        let cross = if cross0 < pb_cross { pb_cross } else { cross0 }
        item.hypothetical_cross = cross
        item.target_cross = cross
        continue
      }
      if item.target_cross > 0.0 || item.hypothetical_cross > 0.0 {
        continue
      }
      let stretched_cross = item.align_self == Stretch &&
        !item.margin_cross_start_auto &&
        !item.margin_cross_end_auto &&
        cross_is_auto
      let item_style_h = tree.style(item.node)
      let cross_indefinite_avail = item.style_cross_size.is_none() &&
        tree.child_count(item.node) > 0 &&
        !stretched_cross &&
        (
          constants.is_row ||
          (
            item_style_h.display == Flex &&
            (
              !item_style_h.flex_direction.is_row() ||
              !item_style_h.flex_wrap.is_wrap()
            )
          )
        )
      let avail_cross : CompactAvail = if kw_cross.tag >= 2 {
        kw_cross.measure_avail()
      } else if cross_indefinite_avail {
        if offered_cross.is_min_content() {
          CompactAvail::min_content()
        } else {
          CompactAvail::max_content()
        }
      } else if container_cross_opt.is_some() {
        let avail_v = flex_divided_cross_space_fast(
            constants,
            container_cross_opt.0,
          ) -
          item.margin_cross_start -
          item.margin_cross_end
        CompactAvail::definite(
          flex_clamp_f64_opt(
            if avail_v < 0.0 {
              0.0
            } else {
              avail_v
            },
            min_cross_t,
            max_cross_t,
          ),
        )
      } else {
        offered_cross
      }
      let (aw_c, ah_c) = if constants.is_row {
        (CompactAvail::definite(item.target_main), avail_cross)
      } else {
        (avail_cross, CompactAvail::definite(item.target_main))
      }
      let measured = tree.measure_child_size_fast(
        item.node,
        ContentSize,
        if constants.is_row {
          Vertical
        } else {
          Horizontal
        },
        if constants.is_row {
          OptF64::some(item.target_main)
        } else {
          OptF64::none()
        },
        if constants.is_row {
          OptF64::none()
        } else if constants.has_definite_main || item.flex_basis_is_definite {
          OptF64::some(item.target_main)
        } else {
          OptF64::none()
        },
        flex_child_parent_width_fast(constants),
        flex_child_parent_height_fast(constants),
        aw_c,
        ah_c,
        false,
        false,
        measure,
      )
      if !measured.baseline.is_nan() {
        item.first_baseline = OptF64::some(measured.baseline)
      }
      let raw = if constants.is_row { measured.height } else { measured.width }
      let capped = raw
      let cross0 = flex_clamp_f64_opt(capped, min_cross_t, max_cross_t)
      let cross = if cross0 < pb_cross { pb_cross } else { cross0 }
      item.hypothetical_cross = cross
      item.target_cross = cross
    }
  }
}

///|
/// `flex_determine_hypothetical_cross` layout helper.
pub fn flex_determine_hypothetical_cross(
  tree : LayoutTree,
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
  available_space : SizeSpace,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_determine_hypothetical_cross_slots(
    tree,
    slots[:],
    line_slots[:],
    flex_consts_from_public(constants),
    avail_to_compact(available_space.width),
    avail_to_compact(available_space.height),
    measure,
  )
  flex_slots_copy_back(slots[:], items)
}

///|
fn collect_subtree_layout_state(
  tree : LayoutTree,
  node : NodeId,
  out : Array[(NodeId, LayoutBox, (LayoutInput, LayoutOutput)?)],
) -> Unit {
  out.push((node, tree.unrounded_layout(node), tree.get_last(node)))
  let count = tree.child_count(node)
  for i = 0; i < count; i = i + 1 {
    collect_subtree_layout_state(tree, tree.get_child_id(node, i), out)
  }
}

///|
fn flex_calculate_children_base_lines_slots(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
  parent_is_perform_layout : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  if !constants.is_row {
    return
  }
  for line in lines {
    let end = line.start + line.count
    let mut n_base = 0
    for i = line.start; i < end; i = i + 1 {
      if flex_participates_in_baseline_slot(items[i], true) {
        n_base = n_base + 1
      }
    }
    if n_base == 0 {
      continue
    }
    for i = line.start; i < end; i = i + 1 {
      let item = items[i]
      if !flex_participates_in_baseline_slot(item, true) {
        continue
      }
      let is_leaf = tree.child_count(item.node) == 0
      let st_i = tree.style(item.node)
      let kh_bl = if item.target_cross > 0.0 &&
        flex_slot_height_is_definite(item, st_i, constants) {
        OptF64::some(item.target_cross)
      } else {
        OptF64::none()
      }
      let saved : Array[(NodeId, LayoutBox, (LayoutInput, LayoutOutput)?)] = []
      if !is_leaf && !parent_is_perform_layout {
        collect_subtree_layout_state(tree, item.node, saved)
      }
      let measured = tree.compute_child_layout_fast(
        item.node,
        if is_leaf {
          ComputeSize
        } else {
          PerformLayout
        },
        ContentSize,
        Both,
        OptF64::some(item.target_main),
        kh_bl,
        flex_child_parent_width_fast(constants),
        flex_child_parent_height_fast(constants),
        CompactAvail::definite(item.target_main),
        CompactAvail::max_content(),
        false,
        false,
        measure,
      )
      if !saved.is_empty() {
        for entry in saved {
          let (nid, prev_box, prev_last) = entry
          tree.set_unrounded_layout(nid, prev_box)
          tree.set_last(nid, prev_last)
          tree.cache_clear_final_only(nid)
        }
      }
      match measured.first_baseline {
        Some(b0) => item.first_baseline = OptF64::some(b0)
        None => ()
      }
      let raw_base = if item.first_baseline.is_some() {
        item.first_baseline.0
      } else {
        measured.height
      }
      let base = if st_i.overflow_y.is_scroll_container() {
        let clamped = if raw_base > measured.height {
          measured.height
        } else {
          raw_base
        }
        if clamped < 0.0 {
          0.0
        } else {
          clamped
        }
      } else {
        raw_base
      }
      item.baseline = base + item.margin_cross_start
    }
  }
}

///|
/// `flex_calculate_children_base_lines` layout helper: resolves baselines for baseline-participating row items
/// using parent target main size (falling back to border-box bottom and clamping scroll containers).
pub fn flex_calculate_children_base_lines(
  tree : LayoutTree,
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_calculate_children_base_lines_slots(
    tree,
    slots[:],
    line_slots[:],
    flex_consts_from_public(constants),
    true,
    measure,
  )
  flex_slots_copy_back(slots[:], items)
}

///|
#inline
fn flex_child_parent_width_fast(constants : FlexConsts) -> OptF64 {
  if constants.is_row {
    if constants.known_main_size_is_definite || constants.has_definite_main {
      OptF64::some(constants.inner_main)
    } else {
      OptF64::none()
    }
  } else if constants.has_definite_cross {
    OptF64::some(constants.inner_cross)
  } else {
    OptF64::none()
  }
}

///|
#inline
fn flex_child_parent_height_fast(constants : FlexConsts) -> OptF64 {
  if constants.is_row {
    if constants.has_definite_cross {
      OptF64::some(constants.inner_cross)
    } else {
      OptF64::none()
    }
  } else if constants.known_main_size_is_definite {
    OptF64::some(constants.inner_main)
  } else {
    OptF64::none()
  }
}
