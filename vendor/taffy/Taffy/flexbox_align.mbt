/// - **Overlay**: c-procedural — Flexbox cross-axis line sizing, item alignment, `align-content`, auto-margin distribution, and Taffy 0.16.0 alignment offset helpers.

///|
/// `AlignItems::Normal` → Stretch (taffy `resolve_normal_alignment`).
pub fn flex_resolve_normal_alignment(alignment : AlignItems) -> AlignItems {
  match alignment {
    Normal => Stretch
    other => other
  }
}

///|
/// Sum of gaps between `num_items` flex items (`sum_axis_gaps`).
pub fn flex_sum_axis_gaps(gap : Double, num_items : Int32) -> Double {
  if num_items <= 1 {
    0.0
  } else {
    gap * (num_items - 1).to_double()
  }
}

///|
/// Resolve a style Dimension against an optional parent axis size.
#inline
pub fn flex_resolve_dimension(dim : Dimension, parent : Double?) -> Double? {
  match dim {
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => None
    Length(v) => Some(v)
    Percent(p) =>
      match parent {
        None => None
        Some(basis) => Some(p * basis)
      }
    Calc(id) =>
      match (parent, active_calc_resolver.val) {
        (Some(basis), Some(f)) => Some(f(id, basis))
        (Some(_), None) => Some(0.0)
        (None, _) => None
      }
  }
}

///|
/// Clamp `size` into [min, max] when present. Matches taffy `maybe_clamp`
/// (`base.min(max).max(min)`): when min > max, min wins (CSS).
#inline
pub fn flex_clamp_size(size : Double?, min : Double?, max : Double?) -> Double? {
  match size {
    None => None
    Some(v) => {
      let mut out = v
      let mut clamped = false
      match max {
        Some(hi) =>
          if out > hi {
            out = hi
            clamped = true
          }
        None => ()
      }
      match min {
        Some(lo) =>
          if out < lo {
            out = lo
            clamped = true
          }
        None => ()
      }
      // Unclamped: hand back the caller's box instead of re-boxing `v`.
      if clamped {
        Some(out)
      } else {
        size
      }
    }
  }
}

///|
/// Edges sum on both axes → Size (padding+border contribution).
pub fn flex_edges_sum_axes(e : Edges) -> (Double, Double) {
  (e.horizontal(), e.vertical())
}

///|
#inline
fn flex_divided_cross_space_fast(
  constants : FlexConsts,
  value : Double,
) -> Double {
  if constants.line_count > 1 {
    let inner = (
        value - (constants.line_count - 1).to_double() * constants.gap_cross
      ) /
      constants.line_count.to_double()
    if inner < 0.0 {
      0.0
    } else {
      inner
    }
  } else {
    value
  }
}

///|
/// taffy `AlgoConstants::divided_cross_space`: with a requested line count,
/// definite cross space is divided between lines (after cross gaps).
pub fn flex_divided_cross_space(
  constants : FlexAlgoConstants,
  value : Double,
) -> Double {
  flex_divided_cross_space_fast(flex_consts_from_public(constants), value)
}

///|
#inline
fn flex_participates_in_baseline_slot(item : FlexSlot, is_row : Bool) -> Bool {
  is_row &&
  item.align_self.is_baseline() &&
  !item.margin_cross_start_auto &&
  !item.margin_cross_end_auto
}

///|
fn flex_determine_line_cross_sizes_slots(
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
) -> Unit {
  if !constants.is_wrap && constants.has_definite_cross && lines.length() == 1 {
    lines[0].cross_size = constants.inner_cross
    return
  }
  for line in lines {
    let end = line.start + line.count
    let mut max_baseline = 0.0
    let mut has_baseline = false
    for i = line.start; i < end; i = i + 1 {
      if flex_participates_in_baseline_slot(items[i], constants.is_row) {
        has_baseline = true
        if items[i].baseline > max_baseline {
          max_baseline = items[i].baseline
        }
      }
    }
    let mut max_cross = 0.0
    for i = line.start; i < end; i = i + 1 {
      let item = items[i]
      let outer = item.target_cross +
        item.margin_cross_start +
        item.margin_cross_end
      let contrib = if has_baseline &&
        flex_participates_in_baseline_slot(item, constants.is_row) {
        max_baseline - item.baseline + outer
      } else {
        outer
      }
      if contrib > max_cross {
        max_cross = contrib
      }
    }
    if line.cross_size > max_cross {
      max_cross = line.cross_size
    }
    line.cross_size = max_cross
  }
  // taffy `calculate_cross_size`: a single-line container's line cross size
  // is clamped by the container's own min/max cross size (inner bounds).
  if !constants.is_wrap && lines.length() == 1 {
    let line = lines[0]
    if constants.max_cross.is_some() {
      let hi_inner = constants.max_cross.0 - constants.content_box_cross
      let cap = if hi_inner < 0.0 { 0.0 } else { hi_inner }
      if line.cross_size > cap {
        line.cross_size = cap
      }
    }
    if constants.min_cross.is_some() {
      let lo_inner = constants.min_cross.0 - constants.content_box_cross
      if lo_inner > line.cross_size {
        line.cross_size = lo_inner
      }
    }
  }
}

///|
/// `flex_determine_line_cross_sizes` layout helper.
pub fn flex_determine_line_cross_sizes(
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_determine_line_cross_sizes_slots(
    slots[:],
    line_slots[:],
    flex_consts_from_public(constants),
  )
  flex_line_slots_copy_back(line_slots[:], lines)
}

///|
fn flex_sum_line_cross_slots(
  lines : ArrayView[FlexLineSlot],
  gap_cross : Double,
) -> Double {
  let n = lines.length()
  if n == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for line in lines {
    sum = sum + line.cross_size
  }
  sum + flex_sum_axis_gaps(gap_cross, n)
}

///|
/// `flex_sum_line_cross` layout helper.
pub fn flex_sum_line_cross(
  lines : ArrayView[FlexLine],
  gap_cross : Double,
) -> Double {
  let line_slots = flex_lines_to_slots(lines)
  flex_sum_line_cross_slots(line_slots[:], gap_cross)
}

///|
#inline(never)
fn flex_apply_used_cross_slot(
  item : FlexSlot,
  style : LayoutStyle,
  line : FlexLineSlot,
  constants : FlexConsts,
) -> Unit {
  let cross_dim = if constants.is_row { style.height } else { style.width }
  let should_stretch = match cross_dim {
    Stretch => true
    Auto => item.align_self == Stretch
    _ => false
  }
  if should_stretch {
    let stretched = line.cross_size -
      item.margin_cross_start -
      item.margin_cross_end
    let basis = if constants.has_definite_cross {
      OptF64::some(constants.inner_cross)
    } else {
      OptF64::none()
    }
    let percent_w_pb = if constants.is_row {
      if constants.has_definite_main {
        OptF64::some(constants.inner_main)
      } else {
        OptF64::none()
      }
    } else if constants.has_definite_cross {
      OptF64::some(constants.inner_cross)
    } else {
      OptF64::none()
    }
    let cpad_u = resolve_style_padding_opt(
      style,
      percent_w_pb,
      active_calc_resolver.val,
    )
    let cbdr_u = resolve_style_border_opt(
      style,
      percent_w_pb,
      active_calc_resolver.val,
    )
    let pb_cross = if constants.is_row {
      cpad_u.vertical() + cbdr_u.vertical()
    } else {
      cpad_u.horizontal() + cbdr_u.horizontal()
    }
    let adj_cross = if style.box_sizing == ContentBox { pb_cross } else { 0.0 }
    let (min_dim, max_dim) = if constants.is_row {
      (style.min_height, style.max_height)
    } else {
      (style.min_width, style.max_width)
    }
    let min_c = flex_resolve_dim_opt(min_dim, basis).add(adj_cross)
    let max_c = flex_resolve_dim_opt(max_dim, basis).add(adj_cross)
    let clamped = flex_clamp_f64_opt(
      if stretched < 0.0 {
        0.0
      } else {
        stretched
      },
      min_c,
      max_c,
    )
    item.target_cross = if clamped < pb_cross { pb_cross } else { clamped }
  }
}

///|
fn flex_determine_used_cross_slots(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
) -> Unit {
  for line in lines {
    let end = line.start + line.count
    for i = line.start; i < end; i = i + 1 {
      let item = items[i]
      if item.margin_cross_start_auto || item.margin_cross_end_auto {
        continue
      }
      flex_apply_used_cross_slot(item, tree.style(item.node), line, constants)
    }
  }
}

///|
/// `flex_determine_used_cross` layout helper (CSS Flexbox §9.4 step 11: stretch auto/stretch cross items
/// without cross auto margins, honouring cross min/max & box-sizing).
pub fn flex_determine_used_cross(
  tree : LayoutTree,
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_determine_used_cross_slots(
    tree,
    slots[:],
    line_slots[:],
    flex_consts_from_public(constants),
  )
  flex_slots_copy_back(slots[:], items)
}

///|
fn flex_align_items_cross_slots(
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
) -> Unit {
  let cross_rtl = !constants.is_row && constants.is_rtl
  let flip_flex = constants.is_wrap_reverse
  let baseline_col_flip = if cross_rtl && constants.is_wrap {
    !constants.is_wrap_reverse
  } else {
    constants.is_wrap_reverse
  }
  for line in lines {
    let end = line.start + line.count
    let mut max_baseline = 0.0
    let mut max_bl_to_bottom = 0.0
    for i = line.start; i < end; i = i + 1 {
      let it = items[i]
      if flex_participates_in_baseline_slot(it, constants.is_row) {
        if it.baseline > max_baseline {
          max_baseline = it.baseline
        }
        let outer_c = it.target_cross +
          it.margin_cross_start +
          it.margin_cross_end
        let to_bottom = outer_c - it.baseline
        if to_bottom > max_bl_to_bottom {
          max_bl_to_bottom = to_bottom
        }
      }
    }
    for i = line.start; i < end; i = i + 1 {
      let item = items[i]
      let outer = item.target_cross +
        item.margin_cross_start +
        item.margin_cross_end
      let free = line.cross_size - outer
      if item.margin_cross_start_auto && item.margin_cross_end_auto {
        item.margin_cross_start = free / 2.0
        item.margin_cross_end = free / 2.0
        item.offset_cross = item.margin_cross_start
      } else if item.margin_cross_start_auto {
        item.margin_cross_start = free
        item.offset_cross = item.margin_cross_start
      } else if item.margin_cross_end_auto {
        item.margin_cross_end = free
        item.offset_cross = item.margin_cross_start
      } else {
        let effective_align = if item.align_self.is_safe() && free < 0.0 {
          AlignItems::Start
        } else {
          item.align_self.keyword()
        }
        let align_off = match effective_align {
          Start | SelfStart => 0.0
          End | SelfEnd => free
          FlexStart => if flip_flex { free } else { 0.0 }
          Stretch | Normal => if flip_flex { free } else { 0.0 }
          FlexEnd => if flip_flex { 0.0 } else { free }
          Center => free / 2.0
          Baseline =>
            if constants.is_row {
              if constants.is_wrap_reverse {
                line.cross_size - max_bl_to_bottom - item.baseline
              } else {
                max_baseline - item.baseline
              }
            } else if baseline_col_flip {
              free
            } else {
              0.0
            }
          _ => if flip_flex { free } else { 0.0 }
        }
        item.offset_cross = item.margin_cross_start + align_off
      }
    }
  }
}

///|
/// `flex_align_items_cross` layout helper: resolves cross-axis `margin: auto` first (CSS Flexbox §9.6 step 13),
/// then aligns non-auto items along the cross axis (step 14) with full `wrap-reverse` and RTL-column support.
pub fn flex_align_items_cross(
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_align_items_cross_slots(
    slots[:],
    line_slots[:],
    flex_consts_from_public(constants),
  )
  flex_slots_copy_back(slots[:], items)
}

///|
/// Taffy 0.16.0 `apply_alignment_fallback` (`compute/common/alignment.rs`):
/// - When `num_items <= 1 || free_space <= 0.0`, distributed keywords (`Stretch`, `Space*`)
///   fall back (`Stretch` -> `FlexStart`, `SpaceBetween` -> safe `FlexStart`,
///   `SpaceAround`/`SpaceEvenly` -> safe `Center`).
/// - Safe fallback collapses to `Start` when `free_space <= 0.0`.
/// - Positional keywords (`Center`, `FlexEnd`, `End`) remain unsafe on overflow so items
///   overflow symmetrically / past start just like W3C CSS & Chromium.
fn flex_apply_alignment_fallback(
  free_space : Double,
  num_items : Int32,
  alignment_mode : AlignContent,
) -> AlignContent {
  let mut is_safe = alignment_mode.is_safe()
  let mut mode = match alignment_mode.keyword() {
    Normal => AlignContent::Stretch
    other => other
  }
  if num_items <= 1 || free_space <= 0.0 {
    match mode {
      Stretch => mode = FlexStart
      SpaceBetween => {
        mode = FlexStart
        is_safe = true
      }
      SpaceAround | SpaceEvenly => {
        mode = Center
        is_safe = true
      }
      other => mode = other
    }
  }
  if free_space <= 0.0 && is_safe {
    Start
  } else {
    mode
  }
}

///|
/// Taffy 0.16.0 `compute_alignment_offset` (`compute/common/alignment.rs`).
/// Always preserves `gap` on non-first items even when `free_space < 0.0`.
fn flex_compute_alignment_offset(
  free_space : Double,
  num_items : Int32,
  gap : Double,
  alignment_mode : AlignContent,
  layout_is_flex_reversed : Bool,
  is_first : Bool,
) -> Double {
  let mode = flex_apply_alignment_fallback(
    free_space, num_items, alignment_mode,
  )
  if is_first {
    match mode {
      Start | SafeStart => 0.0
      FlexStart | SafeFlexStart =>
        if layout_is_flex_reversed {
          free_space
        } else {
          0.0
        }
      End | SafeEnd => free_space
      FlexEnd | SafeFlexEnd =>
        if layout_is_flex_reversed {
          0.0
        } else {
          free_space
        }
      Center | SafeCenter => free_space / 2.0
      Normal | Stretch => 0.0
      SpaceBetween => 0.0
      SpaceAround =>
        if free_space >= 0.0 {
          free_space / (2.0 * num_items.to_double())
        } else {
          free_space / 2.0
        }
      SpaceEvenly =>
        if free_space >= 0.0 {
          free_space / (num_items.to_double() + 1.0)
        } else {
          free_space / 2.0
        }
    }
  } else {
    let pos_free = if free_space > 0.0 { free_space } else { 0.0 }
    let extra = match mode {
      Start
      | FlexStart
      | End
      | FlexEnd
      | Center
      | Stretch
      | Normal
      | SafeStart
      | SafeEnd
      | SafeFlexStart
      | SafeFlexEnd
      | SafeCenter => 0.0
      SpaceBetween => pos_free / (num_items.to_double() - 1.0)
      SpaceAround => pos_free / num_items.to_double()
      SpaceEvenly => pos_free / (num_items.to_double() + 1.0)
    }
    gap + extra
  }
}

///|
fn flex_handle_align_content_stretch_slots(
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
) -> Unit {
  if constants.align_content != AlignContent::Stretch &&
    constants.align_content != AlignContent::Normal {
    return
  }
  if !constants.has_definite_cross {
    return
  }
  let n = lines.length()
  if n == 0 {
    return
  }
  let total = flex_sum_line_cross_slots(lines, constants.gap_cross)
  let free = constants.inner_cross - total
  if free <= 0.0 {
    return
  }
  let add = free / n.to_double()
  for line in lines {
    line.cross_size = line.cross_size + add
  }
}

///|
/// taffy `handle_align_content_stretch` — grow line cross when free space > 0.
pub fn flex_handle_align_content_stretch(
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
) -> Unit {
  ignore(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_handle_align_content_stretch_slots(
    line_slots[:],
    flex_consts_from_public(constants),
  )
  flex_line_slots_copy_back(line_slots[:], lines)
}

///|
fn flex_align_flex_lines_slots(
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
) -> Unit {
  let n = lines.length()
  if n == 0 {
    return
  }
  let total = flex_sum_line_cross_slots(lines, constants.gap_cross)
  let free = constants.inner_cross - total
  let mode = constants.align_content
  let rev = constants.is_wrap_reverse
  if rev {
    for i = 0; i < n; i = i + 1 {
      let line = lines[n - 1 - i]
      line.offset_cross = flex_compute_alignment_offset(
        free,
        n,
        constants.gap_cross,
        mode,
        rev,
        i == 0,
      )
    }
  } else {
    for i = 0; i < n; i = i + 1 {
      let line = lines[i]
      line.offset_cross = flex_compute_alignment_offset(
        free,
        n,
        constants.gap_cross,
        mode,
        rev,
        i == 0,
      )
    }
  }
}

///|
/// taffy `align_flex_lines_per_align_content` — set each line's `offset_cross`.
pub fn flex_align_flex_lines(
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
) -> Unit {
  let line_slots = flex_lines_to_slots(lines)
  flex_align_flex_lines_slots(line_slots[:], flex_consts_from_public(constants))
  flex_line_slots_copy_back(line_slots[:], lines)
}

///|
fn flex_distribute_main_auto_margins_slots(
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
) -> Unit {
  for li = 0; li < lines.length(); li = li + 1 {
    let line = lines[li]
    let end = line.start + line.count
    let gap_sum = flex_sum_axis_gaps(constants.gap_main, line.count)
    let mut used = gap_sum
    let mut n_auto = 0
    for i = line.start; i < end; i = i + 1 {
      used = used + items[i].outer_target_main
      if items[i].margin_main_start_auto {
        n_auto = n_auto + 1
      }
      if items[i].margin_main_end_auto {
        n_auto = n_auto + 1
      }
    }
    let free = constants.inner_main - used
    if free > 0.0 && n_auto > 0 {
      let each = free / n_auto.to_double()
      for i = line.start; i < end; i = i + 1 {
        if items[i].margin_main_start_auto {
          items[i].margin_main_start = each
        }
        if items[i].margin_main_end_auto {
          items[i].margin_main_end = each
        }
        items[i].outer_target_main = items[i].target_main +
          items[i].margin_main_sum()
      }
    }
  }
}

///|
/// CSS Flexbox §9.5: distribute positive remaining main free space equally among main-axis `margin: auto`.
pub fn flex_distribute_main_auto_margins(
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  flex_distribute_main_auto_margins_slots(
    slots[:],
    line_slots[:],
    flex_consts_from_public(constants),
  )
  flex_slots_copy_back(slots[:], items)
}
