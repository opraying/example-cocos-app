/// - **Overlay**: c-procedural — Flexbox item collection, intrinsic measurement sums, and final coordinate placement (`flex_place_items`).

///|
/// Available main/cross space for items (`determine_available_space`).
pub fn flex_determine_available_space(
  known_w : Double?,
  known_h : Double?,
  outer : SizeSpace,
  inset_w : Double,
  inset_h : Double,
) -> SizeSpace {
  let width = match known_w {
    Some(node_w) => {
      let inner = node_w - inset_w
      Definite(if inner < 0.0 { 0.0 } else { inner })
    }
    None =>
      match outer.width {
        Definite(v) => {
          let inner = v - inset_w
          Definite(if inner < 0.0 { 0.0 } else { inner })
        }
        other => other
      }
  }
  let height = match known_h {
    Some(node_h) => {
      let inner = node_h - inset_h
      Definite(if inner < 0.0 { 0.0 } else { inner })
    }
    None =>
      match outer.height {
        Definite(v) => {
          let inner = v - inset_h
          Definite(if inner < 0.0 { 0.0 } else { inner })
        }
        other => other
      }
  }
  { width, height, }
}

///|
#inline
fn flex_slot_height_is_definite(
  item : FlexSlot,
  item_style : LayoutStyle,
  constants : FlexConsts,
) -> Bool {
  if constants.is_row {
    let cross_auto_margins = item.margin_cross_start_auto ||
      item.margin_cross_end_auto
    let stretched = !cross_auto_margins &&
      (
        item_style.height == Stretch ||
        (item.align_self == Stretch && item_style.height == Auto)
      )
    stretched || item.style_cross_size.is_some()
  } else {
    constants.has_definite_main || item.flex_basis_is_definite
  }
}

///|
/// taffy `item_known_dimension_definiteness` (height component): whether the
/// item's height is definite for percentage resolution of its contents.
pub fn flex_item_height_is_definite(
  item : FlexItem,
  item_style : LayoutStyle,
  constants : FlexAlgoConstants,
) -> Bool {
  if constants.is_row {
    let cross_auto_margins = item.margin_cross_start_auto ||
      item.margin_cross_end_auto
    let stretched = !cross_auto_margins &&
      (
        item_style.height == Stretch ||
        (item.align_self == Stretch && item_style.height == Auto)
      )
    stretched || item.style_cross_size is Some(_)
  } else {
    constants.has_definite_main || item.flex_basis_is_definite
  }
}

///|
fn flex_populate_slot_from_style(
  item : FlexSlot,
  style : LayoutStyle,
  constants : FlexConsts,
  percent_w : OptF64,
  calc_resolver : ((Int32, Double) -> Double)?,
) -> Bool {
  if style.display == DisplayNone || style.position.is_out_of_flow() {
    return false
  }
  let align0 = match style.align_self {
    Some(a) => flex_resolve_normal_alignment(a)
    None => constants.align_items
  }
  let align = if !constants.is_row &&
    style.writing_direction.is_rtl() != constants.is_rtl {
    let flipped = match align0.keyword() {
      SelfStart => AlignItems::End
      SelfEnd => AlignItems::Start
      other => other
    }
    if align0.is_safe() {
      flipped.safe()
    } else {
      flipped
    }
  } else {
    align0
  }
  item.flex_grow = style.flex_grow
  item.flex_shrink = style.flex_shrink
  item.align_self = align
  item.overflow_main = if constants.is_row {
    style.overflow_x
  } else {
    style.overflow_y
  }
  let cm = resolve_style_margin_opt(style, percent_w, calc_resolver)
  let main_start_is_end = if constants.is_row {
    constants.is_rtl != constants.dir.is_reverse()
  } else {
    constants.dir.is_reverse()
  }
  let cross_start_is_end = if constants.is_row {
    false
  } else {
    constants.is_rtl
  }
  let phys_main_start = if constants.is_row { cm.left } else { cm.top }
  let phys_main_end = if constants.is_row { cm.right } else { cm.bottom }
  let phys_cross_start = if constants.is_row { cm.top } else { cm.left }
  let phys_cross_end = if constants.is_row { cm.bottom } else { cm.right }
  item.margin_main_start = if main_start_is_end {
    phys_main_end
  } else {
    phys_main_start
  }
  item.margin_main_end = if main_start_is_end {
    phys_main_start
  } else {
    phys_main_end
  }
  item.margin_cross_start = if cross_start_is_end {
    phys_cross_end
  } else {
    phys_cross_start
  }
  item.margin_cross_end = if cross_start_is_end {
    phys_cross_start
  } else {
    phys_cross_end
  }
  let phys_main_start_auto = if constants.is_row {
    style.margin_auto.left
  } else {
    style.margin_auto.top
  }
  let phys_main_end_auto = if constants.is_row {
    style.margin_auto.right
  } else {
    style.margin_auto.bottom
  }
  let phys_cross_start_auto = if constants.is_row {
    style.margin_auto.top
  } else {
    style.margin_auto.left
  }
  let phys_cross_end_auto = if constants.is_row {
    style.margin_auto.bottom
  } else {
    style.margin_auto.right
  }
  item.margin_main_start_auto = if main_start_is_end {
    phys_main_end_auto
  } else {
    phys_main_start_auto
  }
  item.margin_main_end_auto = if main_start_is_end {
    phys_main_start_auto
  } else {
    phys_main_end_auto
  }
  item.margin_cross_start_auto = if cross_start_is_end {
    phys_cross_end_auto
  } else {
    phys_cross_start_auto
  }
  item.margin_cross_end_auto = if cross_start_is_end {
    phys_cross_start_auto
  } else {
    phys_cross_end_auto
  }
  if item.margin_main_start_auto {
    item.margin_main_start = 0.0
  }
  if item.margin_main_end_auto {
    item.margin_main_end = 0.0
  }
  if item.margin_cross_start_auto {
    item.margin_cross_start = 0.0
  }
  if item.margin_cross_end_auto {
    item.margin_cross_end = 0.0
  }
  true
}

///|
fn flex_generate_slots_into(
  tree : LayoutTree,
  node : NodeId,
  constants : FlexConsts,
  pool : Array[FlexSlot],
) -> Int32 {
  let children = tree.children(node)
  let mut count = 0
  let mut order : UInt32 = 0U
  let percent_main = if constants.known_main_size_is_definite {
    OptF64::some(constants.inner_main)
  } else {
    OptF64::none()
  }
  let percent_w = if constants.is_row {
    percent_main
  } else if constants.has_definite_cross {
    OptF64::some(constants.inner_cross)
  } else {
    OptF64::none()
  }
  for child in children {
    let cs = tree.style(child)
    if cs.display == DisplayNone || cs.position.is_out_of_flow() {
      continue
    }
    let slot = ensure_flex_slot(pool, count, child, order)
    if flex_populate_slot_from_style(
        slot,
        cs,
        constants,
        percent_w,
        tree.calc_resolver,
      ) {
      count = count + 1
      order = order + 1U
    }
  }
  count
}

///|
/// Generate in-flow flex items (`generate_anonymous_flex_items`).
pub fn flex_generate_anonymous_items(
  tree : LayoutTree,
  node : NodeId,
  constants : FlexAlgoConstants,
) -> Array[FlexItem] {
  let tmp : Array[FlexSlot] = []
  let n = flex_generate_slots_into(
    tree,
    node,
    flex_consts_from_public(constants),
    tmp,
  )
  let items : Array[FlexItem] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    items.push(flex_slot_to_public(tmp[i]))
  }
  items
}

///|
/// Sum of items' outer target main + gaps.
pub fn flex_sum_outer_main(items : ArrayView[FlexItem], gap : Double) -> Double {
  let n = items.length()
  if n == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for item in items {
    sum = sum + item.target_main + item.margin_main_sum()
  }
  sum + flex_sum_axis_gaps(gap, n)
}

///|
fn flex_sum_outer_main_intrinsic_slots(
  items : ArrayView[FlexSlot],
  gap : Double,
) -> Double {
  let n = items.length()
  if n == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for item in items {
    let main_contrib = if item.overflow_main == LayoutOverflow::Scroll {
      item.flex_basis
    } else {
      item.target_main
    }
    sum = sum + main_contrib + item.margin_main_sum()
  }
  sum + flex_sum_axis_gaps(gap, n)
}

///|
/// Sum of items' intrinsic main contributions + gaps, clamping Scroll items to
/// `item.flex_basis + margin_main` so overflowing scrollports never expand parents.
pub fn flex_sum_outer_main_intrinsic(
  items : ArrayView[FlexItem],
  gap : Double,
) -> Double {
  let n = items.length()
  if n == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for item in items {
    let main_contrib = if item.overflow_main == LayoutOverflow::Scroll {
      item.flex_basis
    } else {
      item.target_main
    }
    sum = sum + main_contrib + item.margin_main_sum()
  }
  sum + flex_sum_axis_gaps(gap, n)
}

///|
/// Max outer cross among items.
pub fn flex_max_outer_cross(items : ArrayView[FlexItem]) -> Double {
  let mut max = 0.0
  for item in items {
    let outer = item.target_cross +
      item.margin_cross_start +
      item.margin_cross_end
    if outer > max {
      max = outer
    }
  }
  max
}

///|
#inline
fn flex_inset_resolve_opt(dim : Dimension, basis : OptF64) -> OptF64 {
  match dim {
    Length(v) => OptF64::some(v)
    Percent(p) =>
      if basis.is_some() {
        OptF64::some(basis.0 * p)
      } else {
        OptF64::none()
      }
    Calc(id) =>
      if basis.is_some() {
        match active_calc_resolver.val {
          Some(f) => OptF64::some(f(id, basis.0))
          None => OptF64::some(0.0)
        }
      } else {
        OptF64::none()
      }
    Auto
    | Content
    | Fr(_)
    | MinContent
    | MaxContent
    | FitContent(_)
    | FitContentPercent(_)
    | FitContentKeyword
    | Stretch => OptF64::none()
  }
}

///|
/// Zero-alloc relative-position offset for a flex item.
fn flex_relative_offset_opt(
  inset : InsetEdges,
  cb_w : OptF64,
  cb_h : OptF64,
  is_rtl : Bool,
) -> F64Pair {
  let left = flex_inset_resolve_opt(inset.left, cb_w)
  let right = flex_inset_resolve_opt(inset.right, cb_w)
  let top = flex_inset_resolve_opt(inset.top, cb_h)
  let bottom = flex_inset_resolve_opt(inset.bottom, cb_h)
  let dx = if is_rtl {
    if right.is_some() {
      0.0 - right.0
    } else if left.is_some() {
      left.0
    } else {
      0.0
    }
  } else if left.is_some() {
    left.0
  } else if right.is_some() {
    0.0 - right.0
  } else {
    0.0
  }
  let dy = if top.is_some() {
    top.0
  } else if bottom.is_some() {
    0.0 - bottom.0
  } else {
    0.0
  }
  { a: dx, b: dy, }
}

///|
/// Place all flex items in `lines` with zero intermediate heap boxing.
fn flex_place_items_slots(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
  cbi_left : Double,
  cbi_top : Double,
  cbi_right : Double,
  pb_inset_left : Double,
  pb_inset_top : Double,
  overflow_container : OvContainerFast,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> (OverflowRect, Array[OofCandidate]) {
  let pad_main_start = if constants.is_row { cbi_left } else { cbi_top }
  let pad_cross_start = if constants.is_row { cbi_top } else { cbi_left }
  let is_main_rev = constants.dir.is_reverse()
  let mut cross_cursor = pad_cross_start
  let n_lines = lines.length()
  let ov_acc = OverflowAcc::zero()
  let mut bubbled_oof : Array[OofCandidate] = empty_oof_candidates
  for k = 0; k < n_lines; k = k + 1 {
    let li = if constants.is_wrap_reverse { n_lines - 1 - k } else { k }
    let line = lines[li]
    cross_cursor = cross_cursor + line.offset_cross
    let end = line.start + line.count
    let mut used_no_gap = 0.0
    let mut any_auto_margin = false
    for i = line.start; i < end; i = i + 1 {
      used_no_gap = used_no_gap + items[i].outer_target_main
      if items[i].margin_main_start_auto || items[i].margin_main_end_auto {
        any_auto_margin = true
      }
    }
    let gap_sum = flex_sum_axis_gaps(constants.gap_main, line.count)
    let free_raw = constants.inner_main - used_no_gap - gap_sum
    let free_main = if any_auto_margin && free_raw > 0.0 {
      0.0
    } else {
      free_raw
    }
    let mut main_cursor = pad_main_start
    for step = 0; step < line.count; step = step + 1 {
      let i = if is_main_rev { end - 1 - step } else { line.start + step }
      let item = items[i]
      let is_first = step == 0
      let main_off = flex_compute_alignment_offset(
        free_main,
        line.count,
        if is_first {
          0.0
        } else {
          constants.gap_main
        },
        constants.justify_content,
        is_main_rev,
        is_first,
      )
      main_cursor = main_cursor + main_off
      let main_pos = main_cursor + item.margin_main_start
      let cross_pos = cross_cursor + item.offset_cross
      let (x0, y0, w, h) = if constants.is_row {
        (main_pos, cross_pos, item.target_main, item.target_cross)
      } else {
        (cross_pos, main_pos, item.target_cross, item.target_main)
      }
      let (x_flow, y_flow) = if constants.is_rtl {
        if constants.is_row {
          (constants.container_main - cbi_right - (x0 - cbi_left) - w, y0)
        } else {
          (constants.container_cross - cbi_right - (x0 - cbi_left) - w, y0)
        }
      } else {
        (x0, y0)
      }
      let item_style = tree.style(item.node)
      let cb_w_opt = if constants.is_row {
        OptF64::some(constants.inner_main)
      } else {
        OptF64::some(constants.inner_cross)
      }
      let cb_h_opt = if constants.is_row {
        OptF64::some(constants.inner_cross)
      } else {
        OptF64::some(constants.inner_main)
      }
      let (rdx, rdy) = if item_style.position.is_relative() {
        let rel = flex_relative_offset_opt(
          item_style.inset,
          cb_w_opt,
          cb_h_opt,
          constants.is_rtl,
        )
        (rel.a, rel.b)
      } else {
        (0.0, 0.0)
      }
      let x = x_flow + rdx
      let y = y_flow + rdy
      let height_definite = flex_slot_height_is_definite(
        item, item_style, constants,
      )
      let child_out = tree.compute_child_layout_fast(
        item.node,
        PerformLayout,
        InherentSize,
        Both,
        OptF64::some(w),
        if height_definite {
          OptF64::some(h)
        } else {
          OptF64::none()
        },
        cb_w_opt,
        cb_h_opt,
        CompactAvail::definite(w),
        if height_definite {
          CompactAvail::definite(h)
        } else {
          CompactAvail::max_content()
        },
        false,
        false,
        measure,
      )
      item.offset_main = if constants.is_row { x } else { y }
      if child_out.first_baseline is Some(b) {
        item.first_baseline = OptF64::some(b)
      }
      if child_out.oof_candidates.length() > 0 {
        if bubbled_oof.is_empty() {
          bubbled_oof = []
        }
        for c in child_out.oof_candidates {
          if c.position is Absolute {
            bubbled_oof.push(oof_candidate_translate(c, x, y))
          } else {
            bubbled_oof.push(c)
          }
        }
      }
      let iclip : ClipRect? = if layout_style_clips(item_style) {
        Some({ x: 0.0, y: 0.0, w, h, })
      } else {
        None
      }
      let (item_gx, item_gy) = style_scrollbar_gutter(item_style)
      let child_cw = if child_out.content_width > 0.0 {
        child_out.content_width
      } else {
        let cw0 = w - item_style.border.horizontal() - item_gx
        if cw0 > 0.0 {
          cw0
        } else {
          0.0
        }
      }
      let child_ch = if child_out.content_height > 0.0 {
        child_out.content_height
      } else {
        let ch0 = h - item_style.border.vertical() - item_gy
        if ch0 > 0.0 {
          ch0
        } else {
          0.0
        }
      }
      tree.set_unrounded_layout(item.node, {
        order: item.order,
        z_index: item_style.z_index,
        x,
        y,
        width: w,
        height: h,
        content_width: child_cw,
        content_height: child_ch,
        clip: iclip,
      })
      let main_start_is_end_p = if constants.is_row {
        constants.is_rtl != constants.dir.is_reverse()
      } else {
        constants.dir.is_reverse()
      }
      let cross_start_is_end_p = if constants.is_row {
        false
      } else {
        constants.is_rtl
      }
      let (ml, mt, mr, mb) = if constants.is_row {
        (
          if main_start_is_end_p {
            item.margin_main_end
          } else {
            item.margin_main_start
          },
          if cross_start_is_end_p {
            item.margin_cross_end
          } else {
            item.margin_cross_start
          },
          if main_start_is_end_p {
            item.margin_main_start
          } else {
            item.margin_main_end
          },
          if cross_start_is_end_p {
            item.margin_cross_start
          } else {
            item.margin_cross_end
          },
        )
      } else {
        (
          if cross_start_is_end_p {
            item.margin_cross_end
          } else {
            item.margin_cross_start
          },
          if main_start_is_end_p {
            item.margin_main_end
          } else {
            item.margin_main_start
          },
          if cross_start_is_end_p {
            item.margin_cross_start
          } else {
            item.margin_cross_end
          },
          if main_start_is_end_p {
            item.margin_main_start
          } else {
            item.margin_main_end
          },
        )
      }
      ov_acc.accumulate_child_fast(
        x - pb_inset_left,
        y - pb_inset_top,
        w,
        h,
        child_out.overflow_left,
        child_out.overflow_top,
        child_out.overflow_right,
        child_out.overflow_bottom,
        item_style.border,
        item_style.overflow_x,
        item_style.overflow_y,
        overflow_container,
        ml,
        mt,
        mr,
        mb,
      )
      main_cursor = main_cursor + item.target_main + item.margin_main_sum()
    }
    cross_cursor = cross_cursor + line.cross_size
  }
  (ov_acc.to_rect(), bubbled_oof)
}

///|
/// `flex_place_items` layout helper.
pub fn flex_place_items(
  tree : LayoutTree,
  items : ArrayView[FlexItem],
  lines : ArrayView[FlexLine],
  constants : FlexAlgoConstants,
  padding : Edges,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Unit {
  let slots = flex_items_to_slots(items)
  let line_slots = flex_lines_to_slots(lines)
  let ov_c : OvContainerFast = {
    parent_is_scroll_container: false,
    parent_width: if constants.is_row {
      constants.container_main
    } else {
      constants.container_cross
    },
    parent_height: if constants.is_row {
      constants.container_cross
    } else {
      constants.container_main
    },
    reversed_x: constants.is_rtl,
    reversed_y: false,
    pad_l: padding.left,
    pad_r: padding.right,
    pad_t: padding.top,
    pad_b: padding.bottom,
  }
  ignore(
    flex_place_items_slots(
      tree,
      slots[:],
      line_slots[:],
      flex_consts_from_public(constants),
      padding.left,
      padding.top,
      padding.right,
      0.0,
      0.0,
      ov_c,
      measure,
    ),
  )
  flex_slots_copy_back(slots[:], items)
}

///|
/// Collect direct OOF children with Flexbox static-position alignment plus bubbled OOF candidates.
fn flex_collect_oof_candidates(
  tree : LayoutTree,
  node : NodeId,
  constants : FlexConsts,
  cbi_l : Double,
  cbi_r : Double,
  cbi_t : Double,
  cbi_b : Double,
  width : Double,
  height : Double,
  bubbled_oof : ArrayView[OofCandidate],
) -> Array[OofCandidate] {
  let mut has_direct_oof = false
  for child in tree.children(node) {
    let cs = tree.style(child)
    if cs.display != DisplayNone && cs.position.is_out_of_flow() {
      has_direct_oof = true
      break
    }
  }
  if !has_direct_oof && bubbled_oof.is_empty() {
    return empty_oof_candidates
  }
  let oof : Array[OofCandidate] = []
  let main_rev_eff = (
      constants.dir.is_reverse() && !(constants.is_row && constants.is_rtl)
    ) ||
    (!constants.dir.is_reverse() && constants.is_row && constants.is_rtl)
  let cross_rev_eff = (
      constants.is_wrap_reverse && !(!constants.is_row && constants.is_rtl)
    ) ||
    (!constants.is_wrap_reverse && !constants.is_row && constants.is_rtl)
  let main_area_s = if constants.is_row { cbi_l } else { cbi_t }
  let main_area_e = if constants.is_row {
    width - cbi_r
  } else {
    height - cbi_b
  }
  let cross_area_s = if constants.is_row { cbi_t } else { cbi_l }
  let cross_area_e = if constants.is_row {
    height - cbi_b
  } else {
    width - cbi_r
  }
  let main_edge : AxisStaticEdge = match constants.justify_content.keyword() {
    Start => if constants.is_row && constants.is_rtl { End } else { Start }
    End => if constants.is_row && constants.is_rtl { Start } else { End }
    FlexStart | Stretch | SpaceBetween | Normal =>
      if main_rev_eff {
        End
      } else {
        Start
      }
    FlexEnd => if main_rev_eff { Start } else { End }
    Center | SpaceAround | SpaceEvenly => Center
    _ => if main_rev_eff { End } else { Start }
  }
  for c in bubbled_oof {
    oof.push(c)
  }
  for child in tree.children(node) {
    let cs = tree.style(child)
    if cs.display != DisplayNone && cs.position.is_out_of_flow() {
      let a_self0 = flex_resolve_normal_alignment(
        match cs.align_self {
          Some(a) => a
          None => constants.align_items
        },
      )
      let a_self = if !constants.is_row &&
        cs.writing_direction.is_rtl() != constants.is_rtl {
        let flipped = match a_self0.keyword() {
          SelfStart => AlignItems::End
          SelfEnd => AlignItems::Start
          other => other
        }
        if a_self0.is_safe() {
          flipped.safe()
        } else {
          flipped
        }
      } else {
        a_self0
      }
      let cross_edge : AxisStaticEdge = match a_self.keyword() {
        Center => Center
        Start | SelfStart =>
          if !constants.is_row && constants.is_rtl {
            End
          } else {
            Start
          }
        End | SelfEnd =>
          if !constants.is_row && constants.is_rtl {
            Start
          } else {
            End
          }
        FlexEnd => if cross_rev_eff { Start } else { End }
        Baseline =>
          if !constants.is_row && constants.is_rtl {
            End
          } else {
            Start
          }
        FlexStart | Stretch | Normal => if cross_rev_eff { End } else { Start }
        _ => if cross_rev_eff { End } else { Start }
      }
      let main_sp = AxisStaticPosition::new(
        area_start=main_area_s,
        area_end=main_area_e,
        edge=main_edge,
      )
      let cross_sp = AxisStaticPosition::new(
        area_start=cross_area_s,
        area_end=cross_area_e,
        edge=cross_edge,
        safe=a_self.is_safe(),
      )
      let (sp_x, sp_y) = if constants.is_row {
        (main_sp, cross_sp)
      } else {
        (cross_sp, main_sp)
      }
      oof.push({
        node: child,
        position: cs.position,
        static_x: cbi_l + cs.margin.left,
        static_y: cbi_t + cs.margin.top,
        static_x_pos: sp_x,
        static_y_pos: sp_y,
        avoid_left: None,
        avoid_right: None,
      })
    }
  }
  oof
}

///|
fn flex_row_line0_item_y(
  tree : LayoutTree,
  lines : ArrayView[FlexLineSlot],
  it : FlexSlot,
  line_idx : Int32,
  constants : FlexConsts,
  cbi_t : Double,
) -> Double {
  let n_lines = lines.length()
  let mut cross_cursor = cbi_t
  if constants.is_wrap_reverse {
    for k = 0; k < n_lines; k = k + 1 {
      let li = n_lines - 1 - k
      if li == line_idx {
        break
      }
      cross_cursor = cross_cursor +
        lines[li].offset_cross +
        lines[li].cross_size
    }
  } else {
    for li2 = 0; li2 < line_idx; li2 = li2 + 1 {
      cross_cursor = cross_cursor +
        lines[li2].offset_cross +
        lines[li2].cross_size
    }
  }
  cross_cursor = cross_cursor + lines[line_idx].offset_cross
  let y_flow = cross_cursor + it.offset_cross
  let item_style = tree.style(it.node)
  let rdy = if item_style.position.is_relative() {
    let (_, dy) = oof_relative_offset(
      item_style.inset,
      Some(constants.inner_main),
      Some(constants.inner_cross),
    )
    dy
  } else {
    0.0
  }
  y_flow + rdy
}

///|
fn flex_column_item0_placed_y(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  line0 : FlexLineSlot,
  target_idx : Int32,
  constants : FlexConsts,
  cbi_t : Double,
) -> Double {
  let end = line0.start + line0.count
  let mut used_no_gap = 0.0
  let mut n_auto = 0
  for i = line0.start; i < end; i = i + 1 {
    used_no_gap = used_no_gap + items[i].outer_target_main
    if items[i].margin_main_start_auto {
      n_auto = n_auto + 1
    }
    if items[i].margin_main_end_auto {
      n_auto = n_auto + 1
    }
  }
  let gap_sum = flex_sum_axis_gaps(constants.gap_main, line0.count)
  let free_raw = constants.inner_main - used_no_gap - gap_sum
  let auto_each = if n_auto > 0 && free_raw > 0.0 {
    free_raw / n_auto.to_double()
  } else {
    0.0
  }
  let free_main = if n_auto > 0 && free_raw > 0.0 { 0.0 } else { free_raw }
  let is_main_rev = constants.dir.is_reverse()
  let mut main_cursor = cbi_t
  let mut y_flow = cbi_t + items[target_idx].margin_main_start
  for step = 0; step < line0.count; step = step + 1 {
    let i = if is_main_rev { end - 1 - step } else { line0.start + step }
    let item = items[i]
    let is_first = step == 0
    let main_off = flex_compute_alignment_offset(
      free_main,
      line0.count,
      if is_first {
        0.0
      } else {
        constants.gap_main
      },
      constants.justify_content,
      is_main_rev,
      is_first,
    )
    main_cursor = main_cursor + main_off
    let m_start = if item.margin_main_start_auto {
      auto_each
    } else {
      item.margin_main_start
    }
    let m_end = if item.margin_main_end_auto {
      auto_each
    } else {
      item.margin_main_end
    }
    if i == target_idx {
      y_flow = main_cursor + m_start
      break
    }
    main_cursor = main_cursor + item.target_main + m_start + m_end
  }
  let item_style = tree.style(items[target_idx].node)
  let rdy = if item_style.position.is_relative() {
    let (_, dy) = oof_relative_offset(
      item_style.inset,
      Some(constants.inner_cross),
      Some(constants.inner_main),
    )
    dy
  } else {
    0.0
  }
  y_flow + rdy
}

///|
/// Compute the Flexbox container's first baseline from its first line / item (unboxed `OptF64`).
fn flex_compute_container_baseline_opt(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
  cbi_t : Double,
  is_perform_layout : Bool,
) -> OptF64 {
  if items.length() == 0 || lines.length() == 0 {
    return OptF64::none()
  }
  let line_idx = if constants.is_wrap_reverse { lines.length() - 1 } else { 0 }
  let line0 = lines[line_idx]
  if line0.count == 0 {
    return OptF64::none()
  }
  if constants.is_row {
    let end0 = line0.start + line0.count
    let mut cand = line0.start
    for i = line0.start; i < end0; i = i + 1 {
      if flex_participates_in_baseline_slot(items[i], true) {
        cand = i
        break
      }
    }
    let it = items[cand]
    let participates = flex_participates_in_baseline_slot(it, true)
    let raw_inner = if participates && it.baseline != 0.0 {
      it.baseline - it.margin_cross_start
    } else if it.first_baseline.is_some() {
      it.first_baseline.0
    } else {
      it.target_cross
    }
    let inner_b = if tree.style(it.node).overflow_y.is_scroll_container() {
      let clamped = if raw_inner > it.target_cross {
        it.target_cross
      } else {
        raw_inner
      }
      if clamped < 0.0 {
        0.0
      } else {
        clamped
      }
    } else {
      raw_inner
    }
    let placed_y = flex_row_line0_item_y(
      tree, lines, it, line_idx, constants, cbi_t,
    )
    OptF64::some(placed_y + inner_b)
  } else {
    let end0 = line0.start + line0.count
    let idx = if constants.dir.is_reverse() { end0 - 1 } else { line0.start }
    let it0 = items[idx]
    let placed_y = if is_perform_layout {
      it0.offset_main
    } else {
      flex_column_item0_placed_y(tree, items, line0, idx, constants, cbi_t)
    }
    let raw_b = if it0.first_baseline.is_some() {
      it0.first_baseline.0
    } else {
      it0.target_main
    }
    let child_b = if tree.style(it0.node).overflow_y.is_scroll_container() {
      let clamped = if raw_b > it0.target_main {
        it0.target_main
      } else {
        raw_b
      }
      if clamped < 0.0 {
        0.0
      } else {
        clamped
      }
    } else {
      raw_b
    }
    OptF64::some(placed_y + child_b)
  }
}

///|
/// Compute the Flexbox container's first baseline from its first line / item.
fn flex_compute_container_baseline(
  tree : LayoutTree,
  items : ArrayView[FlexSlot],
  lines : ArrayView[FlexLineSlot],
  constants : FlexConsts,
  cbi_t : Double,
  is_perform_layout : Bool,
) -> Double? {
  flex_compute_container_baseline_opt(
    tree, items, lines, constants, cbi_t, is_perform_layout,
  ).to_opt()
}
