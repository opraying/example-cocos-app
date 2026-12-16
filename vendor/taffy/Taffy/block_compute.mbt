/// - **Overlay**: c-procedural — CSS Block formatting context layout engine (margin collapse, BFC rules, floats/clear, intrinsic sizing, scrollable overflow, `compute_block_layout`).

///|
/// Fallback outer axis when unknown: parent available, else padding+border floor.
fn block_axis_or_parent(
  known : Double?,
  parent : Double?,
  floor : Double,
) -> Double {
  match known {
    Some(v) => v
    None =>
      match parent {
        Some(v) => v
        None => floor
      }
  }
}

///|
/// CSS2 §9.4.1 Block Formatting Context predicate (Taffy `block.rs`).
/// Returns `true` for `FlowRoot`, scroll/clipped containers (`overflow != Visible`),
/// floated or out-of-flow boxes, or non-Block display modes (Flex, Grid, Table, TableCell).
/// Plain in-flow `display: block` returns `false` (unless it is the document root).
pub fn block_establishes_new_bfc(style : LayoutStyle) -> Bool {
  if style.display != Block {
    return true
  }
  if style.overflow_x.is_scroll_container() ||
    style.overflow_y.is_scroll_container() {
    return true
  }
  if style.css_float != FloatNone {
    return true
  }
  if style.position.is_out_of_flow() {
    return true
  }
  if style.contain.establishes_independent_formatting_context() {
    return true
  }
  false
}

///|
/// Whether this container's block-start/end margins can collapse with its children
/// (CSS2 §8.3.1 / Taffy `own_margins_collapse_with_children`).
fn block_own_margins_collapse_with_children(
  style : LayoutStyle,
  establishes_new_bfc : Bool,
  inputs : LayoutInput,
) -> (Bool, Bool) {
  let has_explicit_h = style.height != Auto
  let start = !establishes_new_bfc &&
    inputs.collapsible_top &&
    style.padding.top == 0.0 &&
    style.border.top == 0.0
  // Upstream `own_margins_collapse_with_children.end` does not check
  // min-height here; a min-height that determines the used height instead
  // blocks the bottom collapse after the height is known (handled by the
  // caller via `height_constrained_by_min_height`).
  let end = !establishes_new_bfc &&
    inputs.collapsible_bottom &&
    style.padding.bottom == 0.0 &&
    style.border.bottom == 0.0 &&
    !has_explicit_h
  (start, end)
}

///|
/// Block-axis group offset for `align-content` on a block container
/// (upstream `compute_block_align_content_offset`): the stack is a single
/// alignment subject, so distribution keywords use single-item fallbacks.
fn block_align_content_offset(
  align_content : AlignContent,
  free_space : Double,
) -> Double {
  if align_content.is_safe() && free_space <= 0.0 {
    return 0.0
  }
  match align_content.keyword() {
    Center => free_space / 2.0
    End | FlexEnd => free_space
    SpaceAround | SpaceEvenly =>
      if free_space >= 0.0 {
        free_space / 2.0
      } else {
        0.0
      }
    _ => 0.0
  }
}

///|
/// Relative-position offset (upstream `resolve_relative_offset`): in RTL
/// the `right` inset wins over `left`; percentages resolve against the
/// containing block's content box and unresolved percentages behave as auto.
fn block_relative_offset(
  style : LayoutStyle,
  content_w : Double,
  content_h : Double?,
  is_rtl : Bool,
) -> (Double, Double) {
  if !style.position.is_relative() {
    return (0.0, 0.0)
  }
  let left = inset_resolve(style.inset.left, Some(content_w))
  let right = inset_resolve(style.inset.right, Some(content_w))
  let top = inset_resolve(style.inset.top, content_h)
  let bottom = inset_resolve(style.inset.bottom, content_h)
  let dx = if is_rtl {
    match right {
      Some(v) => -v
      None =>
        match left {
          Some(v) => v
          None => 0.0
        }
    }
  } else {
    match left {
      Some(v) => v
      None =>
        match right {
          Some(v) => -v
          None => 0.0
        }
    }
  }
  let dy = match top {
    Some(v) => v
    None =>
      match bottom {
        Some(v) => -v
        None => 0.0
      }
  }
  (dx, dy)
}

///|
/// Core Block Formatting Context layout (`compute_inner`):
/// stacks in-flow children top-to-bottom with CSS2 margin collapsing, empty self-collapsing
/// block margin propagation, multi-float placement + clearance + BFC float avoidance,
/// `BoxSizing::ContentBox`, `scrollbar_width` gutters, and scrollable overflow.
fn block_compute_inner(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
  known_w : Double?,
  known_h : Double?,
  pb_w : Double,
  pb_h : Double,
) -> LayoutOutput {
  let style = tree.style(node)
  let is_root = match tree.parent(node) {
    None => true
    Some(_) => false
  }
  // Upstream: a non-`normal` `align-content` also establishes a new BFC.
  // `Stretch` is treated as `normal` here because `LayoutStyle::default()`
  // uses `Stretch` (RN-style defaults) while callers using CSS defaults
  // (`css_default()`, the conformance harness) get `Normal`.
  let align_bfc = style.align_content != Normal &&
    style.align_content != Stretch
  let establishes_new_bfc = is_root ||
    block_establishes_new_bfc(style) ||
    align_bfc
  let (collapse_start, collapse_end) = block_own_margins_collapse_with_children(
    style, establishes_new_bfc, inputs,
  )
  // Upstream `children_margins_adjoin_own_edges`: unlike the collapse flags
  // above, the end edge does not require an auto height. Used for
  // `height: stretch` margin treatment.
  let adjoin_start = !establishes_new_bfc &&
    inputs.collapsible_top &&
    style.padding.top == 0.0 &&
    style.border.top == 0.0
  let adjoin_end = !establishes_new_bfc &&
    inputs.collapsible_bottom &&
    style.padding.bottom == 0.0 &&
    style.border.bottom == 0.0
  let parent_w_opt = match inputs.parent_width {
    Some(w) => OptF64::some(w)
    None => avail_definite_opt(inputs.available.width)
  }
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
  let outer_w0 = match known_w {
    Some(v) => v
    None =>
      match inputs.available.width {
        Definite(av) =>
          if style.css_float != FloatNone || style.position.is_out_of_flow() {
            let cw_in = block_content_based_width(
              tree,
              node,
              inputs.available.width,
              measure,
            )
            let cand = cw_in + cbi_w
            if cand > pb_w {
              cand
            } else {
              pb_w
            }
          } else if av > pb_w {
            av
          } else {
            pb_w
          }
        MinContent | MaxContent => {
          let cw_in = block_content_based_width(
            tree,
            node,
            inputs.available.width,
            measure,
          )
          let cand = cw_in + cbi_w
          if cand > pb_w {
            cand
          } else {
            pb_w
          }
        }
      }
  }
  let min_w_cl_raw = flex_resolve_dim_opt(style.min_width, parent_w_opt).add(
    adj_w,
  )
  let min_w_cl = OptF64::some(
    if min_w_cl_raw.is_some() && min_w_cl_raw.0 > pb_w {
      min_w_cl_raw.0
    } else {
      pb_w
    },
  )
  let max_w_cl = flex_resolve_dim_opt(style.max_width, parent_w_opt).add(adj_w)
  let outer_w = flex_clamp_f64_opt(outer_w0, min_w_cl, max_w_cl)
  let content_w = if outer_w - cbi_w > 0.0 { outer_w - cbi_w } else { 0.0 }
  let is_rtl = style.writing_direction.is_rtl()
  let is_sc = style.overflow_x.is_scroll_container() ||
    style.overflow_y.is_scroll_container()
  let (gx, gy) = style_scrollbar_gutter(style)
  let pb_inset_l = style.border.left + (if is_rtl { gx } else { 0.0 })
  let pb_inset_t = style.border.top
  let client_w = if outer_w - style.border.horizontal() - gx > 0.0 {
    outer_w - style.border.horizontal() - gx
  } else {
    0.0
  }
  let mut y = cbi_t
  let mut active = CollapsibleMarginSet::zero()
  let mut first_top_margin = CollapsibleMarginSet::zero()
  let mut collapsing_with_first = true
  let mut has_inflow_non_collapsing = false
  let mut active_has_clearance = false
  let bands = FloatBands::new(cbi_l, content_w)
  let mut adjoining_left = false
  let mut adjoining_right = false
  let placed_children : Array[NodeId] = []
  let oof_acc : Array[OofCandidate] = []
  let mut ov_acc = OverflowRect::zero()
  let ov_c : ScrollableOverflowContainer = {
    parent_is_scroll_container: is_sc,
    parent_width: client_w,
    parent_height: 0.0,
    reversed_x: is_rtl,
    reversed_y: false,
    padding: style.padding,
  }
  let mut first_baseline = OptF64::none()
  let mut i : Int32 = 0
  let n = tree.child_count(node)
  while i < n {
    let child = tree.get_child_id(node, i)
    let child_style = tree.style(child)
    if child_style.display == DisplayNone {
      if inputs.run_mode == PerformLayout {
        let _ = compute_hidden_layout(tree, child, measure)
      }
      i = i + 1
      continue
    }
    let margin = resolve_style_margin(
      child_style,
      Some(content_w),
      tree.calc_resolver,
    )
    let ma = child_style.margin_auto
    if child_style.position.is_out_of_flow() {
      let static_y = y +
        (if collapsing_with_first && collapse_start {
          0.0
        } else {
          active.resolve()
        })
      let (al, ar) = bands.avoid_edges_at(static_y)
      let static_x_edge = if is_rtl { outer_w - cbi_r } else { cbi_l }
      oof_acc.push({
        node: child,
        position: child_style.position,
        static_x: cbi_l + (if ma.left { 0.0 } else { margin.left }),
        static_y,
        static_x_pos: AxisStaticPosition::new(
          area_start=static_x_edge,
          area_end=static_x_edge,
          edge=if is_rtl { End } else { Start },
        ),
        static_y_pos: AxisStaticPosition::point(static_y),
        avoid_left: al,
        avoid_right: ar,
      })
      i = i + 1
      continue
    }
    let is_float = child_style.css_float != FloatNone
    let child_establishes_bfc = block_establishes_new_bfc(child_style) ||
      (
        child_style.align_content != Normal &&
        child_style.align_content != Stretch
      )
    let same_bfc = !is_float && !child_establishes_bfc
    let ml_for_stretch = if ma.left { 0.0 } else { margin.left }
    let mr_for_stretch = if ma.right { 0.0 } else { margin.right }
    let mt_non_auto = if ma.top { 0.0 } else { margin.top }
    let mb_non_auto = if ma.bottom { 0.0 } else { margin.bottom }
    // Percentage-resolution height for children (upstream
    // `container_percentage_resolution_height`): the container's content-box
    // height, but only when that height is definite. A parent that withholds
    // its `known_height` while passing an indefinite (`MinContent`/
    // `MaxContent`) available height is signalling an indefinite height
    // (e.g. a flex item with an unresolved percentage flex basis in an
    // indefinite-height column container, whose final size is content-derived
    // even when its `height` style resolves): descendants' percentage heights
    // then behave as `auto`, exactly as upstream's
    // `known_dimensions_are_definite` filter on the percentage basis.
    let avail_h_indefinite = match inputs.available.height {
      Definite(_) => false
      MinContent | MaxContent => true
    }
    // An auto/stretch height derived through `aspect-ratio` from a definite
    // known width is itself definite (widths are resolved before contents).
    let ar_height_from_known_width = (
        style.height == Auto || style.height == Stretch
      ) &&
      style.aspect_ratio is Some(_) &&
      inputs.known_width is Some(_)
    let height_withheld_indefinite = inputs.known_height is None &&
      avail_h_indefinite &&
      !ar_height_from_known_width
    let content_h_basis = if height_withheld_indefinite {
      None
    } else {
      match known_h {
        Some(h) => {
          let inner = h - cbi_h
          Some(if inner > 0.0 { inner } else { 0.0 })
        }
        None => None
      }
    }
    // Effective `justify-self`: child's own, else container's `justify-items`,
    // with self-start/self-end resolved against the item's direction.
    let justify_raw = match child_style.justify_self {
      Some(j) => j
      None => style.justify_items
    }
    let justify_kw = match justify_raw.keyword() {
      SelfStart =>
        if child_style.writing_direction != style.writing_direction {
          AlignItems::End
        } else {
          AlignItems::Start
        }
      SelfEnd =>
        if child_style.writing_direction != style.writing_direction {
          AlignItems::Start
        } else {
          AlignItems::End
        }
      other => other
    }
    let justify_is_safe = justify_raw.is_safe()
    let justify_non_stretch = justify_kw != Normal && justify_kw != Stretch
    let (child_known_w, child_known_h, width_from_style) = block_child_known_axes(
      tree,
      child,
      child_style,
      content_w,
      content_h_basis,
      is_float,
      ml_for_stretch,
      mr_for_stretch,
      same_bfc,
      adjoin_start && !is_float,
      adjoin_end && !is_float,
      justify_non_stretch,
      measure,
    )
    // A float's available width excludes its own margins (shrink-to-fit
    // sizing of leaf/flex/grid floats depends on it).
    let child_avail_w = if is_float {
      let aw = content_w - ml_for_stretch - mr_for_stretch
      if aw > 0.0 {
        aw
      } else {
        0.0
      }
    } else {
      content_w
    }
    let mut child_out = tree.compute_child_layout_fast(
      child,
      inputs.run_mode,
      InherentSize,
      Both,
      OptF64::from_opt(child_known_w),
      OptF64::from_opt(child_known_h),
      OptF64::some(content_w),
      OptF64::from_opt(content_h_basis),
      CompactAvail::definite(child_avail_w),
      CompactAvail::max_content(),
      same_bfc,
      same_bfc,
      measure,
    )
    let mut placed_w = match child_known_w {
      Some(v) => v
      None => child_out.width
    }
    let mut placed_h = match child_known_h {
      Some(v) => v
      None => child_out.height
    }
    if is_float {
      let dir = child_style.css_float
      let min_y_float = y +
        (if collapsing_with_first && collapse_start {
          0.0
        } else {
          active.resolve()
        })
      let mbox_w = placed_w + ml_for_stretch + mr_for_stretch
      let mbox_h = placed_h + mt_non_auto + mb_non_auto
      let (mx, my) = bands.place_float(
        dir,
        child_style.clear,
        mbox_w,
        mbox_h,
        min_y_float,
      )
      // A float placed while this block's top margin strut is unresolved
      // adjoins it (upstream `adjoining_floats`); such floats later force
      // clearance on cleared elements adjoining the same strut.
      if collapsing_with_first && collapse_start {
        match dir {
          FloatLeft => adjoining_left = true
          FloatRight => adjoining_right = true
          FloatNone => ()
        }
      }
      // A relatively positioned float is placed as a float first, then
      // offset by its inset; the offset does not affect other content.
      let (frdx, frdy) = block_relative_offset(
        child_style, content_w, content_h_basis, is_rtl,
      )
      let fx = mx + ml_for_stretch + frdx
      let fy = my + mt_non_auto + frdy
      placed_children.push(child)
      if inputs.run_mode == PerformLayout {
        let fclip : ClipRect? = if layout_style_clips(child_style) {
          Some({ x: 0.0, y: 0.0, w: placed_w, h: placed_h, })
        } else {
          None
        }
        let (cgx, cgy) = style_scrollbar_gutter(child_style)
        let child_client_w = {
          let v = placed_w - child_style.border.horizontal() - cgx
          if v > 0.0 {
            v
          } else {
            0.0
          }
        }
        let child_client_h = {
          let v = placed_h - child_style.border.vertical() - cgy
          if v > 0.0 {
            v
          } else {
            0.0
          }
        }
        tree.set_unrounded_layout(child, {
          order: 0U,
          z_index: child_style.z_index,
          x: fx,
          y: fy,
          width: placed_w,
          height: placed_h,
          content_width: if child_out.content_width > 0.0 {
            child_out.content_width
          } else {
            child_client_w
          },
          content_height: if child_out.content_height > 0.0 {
            child_out.content_height
          } else {
            child_client_h
          },
          clip: fclip,
        })
        let contrib = compute_scrollable_overflow_contribution(
          fx - pb_inset_l,
          fy - pb_inset_t,
          placed_w,
          placed_h,
          {
            left: child_out.overflow_left,
            top: child_out.overflow_top,
            right: child_out.overflow_right,
            bottom: child_out.overflow_bottom,
          },
          child_style.border,
          child_style.overflow_x,
          child_style.overflow_y,
          ov_c,
          {
            top: mt_non_auto,
            right: mr_for_stretch,
            bottom: mb_non_auto,
            left: ml_for_stretch,
          },
        )
        ov_acc = ov_acc.union(contrib)
      }
      for c in child_out.oof_candidates {
        if c.position is Absolute {
          oof_acc.push(oof_candidate_translate(c, fx, fy))
        } else {
          oof_acc.push(c)
        }
      }
      i = i + 1
      continue
    }
    // In-flow child: collapse child's own + bubbled top/bottom margins.
    let child_top_set = CollapsibleMarginSet::from_parts(
      child_out.top_margin_pos,
      child_out.top_margin_neg,
    ).collapse_with_margin(mt_non_auto)
    let child_bottom_set = CollapsibleMarginSet::from_parts(
      child_out.bottom_margin_pos,
      child_out.bottom_margin_neg,
    ).collapse_with_margin(mb_non_auto)
    let combined_top = active.collapse_with_set(child_top_set)
    let hypothetical_y = y + combined_top.resolve()
    let mut has_clearance = false
    let mut child_y0 = if collapsing_with_first && collapse_start {
      y
    } else {
      hypothetical_y
    }
    // Clearance (CSS2 §9.5.2): forced when a float on the cleared side
    // adjoins the unresolved margin strut this child's top margin would
    // collapse into; otherwise when the hypothetical position is above the
    // relevant floats' bottom. Escaped margins (collapsing with this
    // block's own top margin) are applied outside the container.
    let adjoining = match child_style.clear {
      ClearLeft => adjoining_left
      ClearRight => adjoining_right
      ClearBoth => adjoining_left || adjoining_right
      ClearNone => false
    }
    match bands.clear_bottom(child_style.clear) {
      Some(th) if adjoining || th > hypothetical_y => {
        has_clearance = true
        let escaped = if collapsing_with_first && collapse_start {
          active.resolve()
        } else {
          0.0
        }
        child_y0 = th - escaped
      }
      _ => ()
    }
    // BFC child avoids overlapping floats when floats exist in this BFC.
    // An auto width narrows to the slot (re-laid out at the slot width);
    // a styled width must fit the slot or move below the floats.
    let mut bfc_slot_x = OptF64::none()
    let mut bfc_slot_w = content_w
    let mut pushed_below_float = false
    if child_establishes_bfc && bands.has_floats() {
      let pb_w_c = resolve_padding_border_axes_opt(
          child_style,
          OptF64::some(content_w),
          tree.calc_resolver,
        ).a
      let adj_c = resolve_box_sizing_adjustment_opt(
        child_style,
        OptF64::some(content_w),
        tree.calc_resolver,
      )
      let adj_w_c = adj_c.a
      let min_w_c_opt = flex_resolve_dim_opt(
        child_style.min_width,
        OptF64::some(content_w),
      )
      let min_w_c = if min_w_c_opt.is_some() && min_w_c_opt.0 + adj_w_c > pb_w_c {
        min_w_c_opt.0 + adj_w_c
      } else {
        pb_w_c
      }
      let slot_min_y = child_y0
      let mut slot_x = cbi_l + ml_for_stretch
      let mut slot_w = content_w - ml_for_stretch - mr_for_stretch
      let mut slot_y = child_y0
      // Negative margins force a minimum auto width (upstream
      // `min_auto_width = -margin_sum`).
      let min_auto_w = if ml_for_stretch + mr_for_stretch < 0.0 {
        -(ml_for_stretch + mr_for_stretch)
      } else {
        0.0
      }
      let mut iter : Int32 = 0
      while iter < 4 {
        iter = iter + 1
        let need_w = if width_from_style {
          placed_w
        } else if min_w_c > min_auto_w {
          min_w_c
        } else {
          min_auto_w
        }
        let (sx, sbw, ssw, sy) = bands.find_bfc_slot(
          slot_min_y, need_w, ml_for_stretch, mr_for_stretch, placed_h, is_rtl,
        )
        slot_x = sx
        slot_w = sbw
        slot_y = sy
        if width_from_style {
          break
        }
        let eff_target = if ssw > min_auto_w { ssw } else { min_auto_w }
        if eff_target + 0.001 >= placed_w {
          break
        }
        let target_w = if eff_target > 0.0 { eff_target } else { 0.0 }
        child_out = tree.compute_child_layout_fast(
          child,
          inputs.run_mode,
          InherentSize,
          Both,
          OptF64::some(target_w),
          OptF64::from_opt(child_known_h),
          OptF64::some(content_w),
          OptF64::from_opt(content_h_basis),
          CompactAvail::definite(child_avail_w),
          CompactAvail::max_content(),
          same_bfc,
          same_bfc,
          measure,
        )
        // The slot stretch width is the child's used width in the slot,
        // unless its own minimum size forces it wider.
        placed_w = if child_out.width > target_w {
          child_out.width
        } else {
          target_w
        }
        placed_h = match child_known_h {
          Some(v) => v
          None => child_out.height
        }
      }
      if slot_y > child_y0 {
        child_y0 = slot_y
        has_clearance = true
        pushed_below_float = true
      }
      if slot_x > cbi_l + ml_for_stretch ||
        slot_w < content_w - ml_for_stretch - mr_for_stretch {
        bfc_slot_x = OptF64::some(slot_x)
        bfc_slot_w = slot_w
      }
    }
    let (ml, mr) = if width_from_style || ma.left || ma.right {
      resolve_horizontal_auto_margins(
        content_w,
        placed_w,
        margin.left,
        margin.right,
        ma.left,
        ma.right,
      )
    } else {
      (ml_for_stretch, mr_for_stretch)
    }
    let mut child_x0 = if bfc_slot_x.is_some() {
      if is_rtl {
        bfc_slot_x.0 + bfc_slot_w - placed_w
      } else {
        bfc_slot_x.0
      }
    } else {
      inline_start_x(content_w, cbi_l, placed_w, ml, mr, is_rtl)
    }
    // `justify-self` aligns the margin box in the containing block (or the
    // BFC slot beside floats) and takes precedence over legacy `text-align`;
    // auto margins, which already absorb the free space, take precedence
    // over `justify-self` (upstream block layout).
    if justify_non_stretch && !ma.left && !ma.right {
      let (align_start, free_x) = if bfc_slot_x.is_some() {
        // `sx` is already the border-box slot edge (margin-inclusive slots
        // report `slot.x - margin.left` as their alignment container start).
        (bfc_slot_x.0 - ml, bfc_slot_w - placed_w)
      } else {
        (cbi_l, content_w - placed_w - ml - mr)
      }
      let kw = if justify_is_safe && free_x < 0.0 {
        AlignItems::Start
      } else {
        justify_kw
      }
      let offset = match kw {
        Center => free_x / 2.0
        End | FlexEnd => if is_rtl { 0.0 } else { free_x }
        _ => if is_rtl { free_x } else { 0.0 }
      }
      child_x0 = align_start + ml + offset
    } else if bfc_slot_x.is_none() && !ma.left && !ma.right {
      let free_x = content_w - placed_w - ml - mr
      if free_x > 0.0 {
        match (style.text_align, is_rtl) {
          (Auto, _) => ()
          (LegacyLeft, false) => ()
          (LegacyLeft, true) => child_x0 = child_x0 - free_x
          (LegacyRight, false) => child_x0 = child_x0 + free_x
          (LegacyRight, true) => ()
          (LegacyCenter, false) => child_x0 = child_x0 + free_x / 2.0
          (LegacyCenter, true) => child_x0 = child_x0 - free_x / 2.0
        }
      }
    }
    let (rdx, rdy) = block_relative_offset(
      child_style, content_w, content_h_basis, is_rtl,
    )
    let child_x = child_x0 + rdx
    let child_y = child_y0 + rdy
    // A block container's first baseline ignores the child's relative
    // offset (upstream: `location.y - inset_offset.y + baseline`).
    // Scroll-container children report a baseline clamped to their border
    // box, synthesized from their border-box bottom edge when they have
    // none (upstream `child_first_baseline`).
    if first_baseline.is_none() {
      if child_style.overflow_y.is_scroll_container() {
        let raw = match child_out.first_baseline {
          Some(b) => b
          None => placed_h
        }
        let clamped = if raw > placed_h { placed_h } else { raw }
        first_baseline = OptF64::some(
          child_y0 + (if clamped < 0.0 { 0.0 } else { clamped }),
        )
      } else {
        match child_out.first_baseline {
          Some(b) => first_baseline = OptF64::some(child_y0 + b)
          None => ()
        }
      }
    }
    placed_children.push(child)
    if inputs.run_mode == PerformLayout {
      let iclip : ClipRect? = if layout_style_clips(child_style) {
        Some({ x: 0.0, y: 0.0, w: placed_w, h: placed_h, })
      } else {
        None
      }
      let (cgx, cgy) = style_scrollbar_gutter(child_style)
      let child_client_w = {
        let v = placed_w - child_style.border.horizontal() - cgx
        if v > 0.0 {
          v
        } else {
          0.0
        }
      }
      let child_client_h = {
        let v = placed_h - child_style.border.vertical() - cgy
        if v > 0.0 {
          v
        } else {
          0.0
        }
      }
      tree.set_unrounded_layout(child, {
        order: 0U,
        z_index: child_style.z_index,
        x: child_x,
        y: child_y,
        width: placed_w,
        height: placed_h,
        content_width: if child_out.content_width > 0.0 {
          child_out.content_width
        } else {
          child_client_w
        },
        content_height: if child_out.content_height > 0.0 {
          child_out.content_height
        } else {
          child_client_h
        },
        clip: iclip,
      })
      let contrib = compute_scrollable_overflow_contribution(
        child_x - pb_inset_l,
        child_y - pb_inset_t,
        placed_w,
        placed_h,
        {
          left: child_out.overflow_left,
          top: child_out.overflow_top,
          right: child_out.overflow_right,
          bottom: child_out.overflow_bottom,
        },
        child_style.border,
        child_style.overflow_x,
        child_style.overflow_y,
        ov_c,
        { top: mt_non_auto, right: mr, bottom: mb_non_auto, left: ml, },
      )
      ov_acc = ov_acc.union(contrib)
    }
    for c in child_out.oof_candidates {
      if c.position is Absolute {
        oof_acc.push(oof_candidate_translate(c, child_x0, child_y0))
      } else {
        oof_acc.push(c)
      }
    }
    // Floats inside a same-BFC child belong to this BFC: harvest them into
    // the shared bands before the next sibling is processed.
    if !child_establishes_bfc && inputs.run_mode == PerformLayout {
      let (hl, hr) = harvest_same_bfc_floats(
        tree, bands, child, child_x0, child_y0,
      )
      if collapsing_with_first && collapse_start {
        if hl {
          adjoining_left = true
        }
        if hr {
          adjoining_right = true
        }
      }
    }
    // A zero-height child with line-box/replaced content does not collapse
    // through even though it has no tree children.
    let has_text_ctx = match tree.get_node_context(child) {
      Some(ctx) => !ctx.text.is_empty()
      None => false
    }
    let has_content = has_text_ctx ||
      (tree.child_count(child) == 0 && child_out.content_height > placed_h)
    let child_self_collapsing = placed_h == 0.0 &&
      child_style.padding.vertical() == 0.0 &&
      child_style.border.vertical() == 0.0 &&
      !child_establishes_bfc &&
      (
        child_out.margins_can_collapse_through ||
        (tree.child_count(child) == 0 && !has_content)
      )
    let child_collapses_through = child_self_collapsing && !has_clearance
    if child_collapses_through {
      active = combined_top.collapse_with_set(child_bottom_set)
    } else {
      if collapsing_with_first {
        // Clearance / being pushed below a float separates the child from
        // the container's top margin strut: its top margin does not
        // propagate to the parent.
        if !has_clearance && !pushed_below_float {
          first_top_margin = combined_top
        }
        collapsing_with_first = false
      }
      has_inflow_non_collapsing = true
      // Committing in-flow content resolves the margin strut.
      adjoining_left = false
      adjoining_right = false
      if has_clearance && child_self_collapsing {
        // Self-collapsing element with clearance: its border edge stays at
        // the cleared position, but its collapsed top+bottom margins extend
        // below it (upstream `active_margin_set_has_clearance`).
        y = child_y0 - combined_top.resolve() + placed_h
        active = combined_top.collapse_with_set(child_bottom_set)
        active_has_clearance = true
      } else {
        active_has_clearance = false
        y = child_y0 + placed_h
        active = child_bottom_set
      }
    }
    i = i + 1
  }
  let can_collapse_through = !establishes_new_bfc &&
    style.padding.vertical() == 0.0 &&
    style.border.vertical() == 0.0 &&
    !has_inflow_non_collapsing &&
    known_h is None &&
    style.height == Auto
  let (out_top_m, out_bot_m0, trailing) = if can_collapse_through {
    (active, CollapsibleMarginSet::zero(), 0.0)
  } else {
    let top_out = if collapse_start {
      if collapsing_with_first {
        active
      } else {
        first_top_margin
      }
    } else {
      CollapsibleMarginSet::zero()
    }
    let bot_out = if collapse_end && !active_has_clearance {
      active
    } else {
      CollapsibleMarginSet::zero()
    }
    // Upstream `bottom_y_margin_offset`: zero when the bottom margin
    // collapses out, or when every child collapsed through the top strut
    // (the active margin already escaped through the top edge).
    let tr = if active_has_clearance {
      active.resolve()
    } else if collapse_end || (collapsing_with_first && collapse_start) {
      0.0
    } else {
      active.resolve()
    }
    (top_out, bot_out, tr)
  }
  let inflow_h = y + trailing + cbi_b
  let float_bottom = if establishes_new_bfc && bands.has_floats() {
    bands.max_bottom() + cbi_b
  } else {
    0.0
  }
  let intrinsic_h = if float_bottom > inflow_h {
    float_bottom
  } else {
    inflow_h
  }
  let parent_h = match inputs.parent_height {
    Some(_) => inputs.parent_height
    None => flex_available_definite(inputs.available.height)
  }
  // Under `ContentSize` measuring the box's own `height` is ignored (it is
  // already excluded from `known_h` by `block_known_axes`); resurrecting it
  // here would inflate the measured content height (and with it any
  // automatic minimum size derived from that measure). Upstream derives the
  // outer height from `known_dimensions` or the intrinsic content height.
  let parent_h_opt = OptF64::from_opt(parent_h)
  let outer_h0 = match known_h {
    Some(v) => v
    None =>
      if inputs.sizing_mode == InherentSize {
        let hh_opt = flex_resolve_dim_opt(style.height, parent_h_opt)
        if hh_opt.is_some() {
          hh_opt.0 + adj_h
        } else if intrinsic_h > pb_h {
          intrinsic_h
        } else {
          pb_h
        }
      } else if intrinsic_h > pb_h {
        intrinsic_h
      } else {
        pb_h
      }
  }
  let min_h_dim = flex_resolve_dim_opt(style.min_height, parent_h_opt)
  let min_h_cl_raw = min_h_dim.add(adj_h)
  let min_h_cl = OptF64::some(
    if min_h_cl_raw.is_some() && min_h_cl_raw.0 > pb_h {
      min_h_cl_raw.0
    } else {
      pb_h
    },
  )
  let max_h_cl = flex_resolve_dim_opt(style.max_height, parent_h_opt).add(adj_h)
  let outer_h = flex_clamp_f64_opt(outer_h0, min_h_cl, max_h_cl)
  let mut out_bot_m = out_bot_m0
  let min_h_resolved = if min_h_dim.is_some() {
    min_h_dim.0 + adj_h
  } else {
    0.0
  }
  if min_h_resolved > 0.0 && min_h_resolved >= outer_h {
    out_bot_m = CollapsibleMarginSet::zero()
  }
  // Upstream: collapse-through is judged by the *used* height being zero
  // (e.g. `height: 10px; max-height: 0` collapses) and every in-flow child
  // collapsing through (floats do not block it).
  let can_collapse_through_used = !establishes_new_bfc &&
    style.padding.vertical() == 0.0 &&
    style.border.vertical() == 0.0 &&
    !has_inflow_non_collapsing &&
    outer_h == 0.0
  // `align-content` on a block container: the whole in-flow stack (and
  // floats) is one alignment subject, shifted by a single group offset.
  let mut first_baseline = first_baseline
  if align_bfc {
    let free_space = outer_h - intrinsic_h
    let group_offset = block_align_content_offset(
      style.align_content,
      free_space,
    )
    if group_offset != 0.0 {
      first_baseline = first_baseline.add(group_offset)
      let mut oi : Int32 = 0
      while oi < oof_acc.length() {
        let c = oof_acc[oi]
        oof_acc[oi] = { ..c, static_y: c.static_y + group_offset, }
        oi = oi + 1
      }
      if inputs.run_mode == PerformLayout {
        for pc in placed_children {
          let lay = tree.unrounded_layout(pc)
          tree.set_unrounded_layout(pc, { ..lay, y: lay.y + group_offset, })
        }
      }
    }
  }
  let client_h = if outer_h - style.border.vertical() - gy > 0.0 {
    outer_h - style.border.vertical() - gy
  } else {
    0.0
  }
  let (fov, scw, sch) = finalize_scrollable_overflow(
    ov_acc, client_w, client_h, is_rtl, false, is_sc,
  )
  let out = {
    ..layout_output_box(
      outer_w,
      outer_h,
      first_baseline.to_opt(),
      fov.left,
      fov.top,
      fov.right,
      fov.bottom,
      scw,
      sch,
      oof_acc,
    ),
    top_margin_pos: out_top_m.positive,
    top_margin_neg: out_top_m.negative,
    bottom_margin_pos: out_bot_m.positive,
    bottom_margin_neg: out_bot_m.negative,
    margins_can_collapse_through: can_collapse_through_used,
  }
  if inputs.run_mode == PerformLayout {
    let node_clip : ClipRect? = if layout_style_clips(style) {
      Some({ x: 0.0, y: 0.0, w: outer_w, h: outer_h, })
    } else {
      None
    }
    tree.set_unrounded_layout(node, {
      order: 0U,
      z_index: style.z_index,
      x: 0.0,
      y: 0.0,
      width: outer_w,
      height: outer_h,
      content_width: scw,
      content_height: sch,
      clip: node_clip,
    })
    let mut j : Int32 = 0
    let n2 = tree.child_count(node)
    while j < n2 {
      let child = tree.get_child_id(node, j)
      tree.refresh_sticky_range(child)
      j = j + 1
    }
    tree.refresh_paint_order(node)
  }
  out
}

///|
/// Taffy `compute_block_layout` entry.
pub fn compute_block_layout(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let style = tree.style(node)
  let (known_w, known_h, pb_w, pb_h) = block_known_axes(style, inputs)
  if inputs.run_mode == ComputeSize {
    match (known_w, known_h) {
      (Some(width), Some(height)) => return LayoutOutput::new(width~, height~)
      _ => ()
    }
  }
  let child_count = tree.child_count(node)
  if child_count == 0 {
    let parent_w = match inputs.parent_width {
      Some(_) => inputs.parent_width
      None => flex_available_definite(inputs.available.width)
    }
    let parent_h = match inputs.parent_height {
      Some(_) => inputs.parent_height
      None => flex_available_definite(inputs.available.height)
    }
    let width = block_axis_or_parent(known_w, parent_w, pb_w)
    let height = block_axis_or_parent(known_h, parent_h, pb_h)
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
    let is_root = match tree.parent(node) {
      None => true
      Some(_) => false
    }
    let can_collapse = !is_root &&
      !block_establishes_new_bfc(style) &&
      height == 0.0 &&
      style.padding.vertical() == 0.0 &&
      style.border.vertical() == 0.0
    let out = {
      ..layout_output_box(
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
      ),
      margins_can_collapse_through: can_collapse,
    }
    if inputs.run_mode == PerformLayout {
      let leaf_clip : ClipRect? = if layout_style_clips(style) {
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
        clip: leaf_clip,
      })
    }
    return out
  }
  block_compute_inner(tree, node, inputs, measure, known_w, known_h, pb_w, pb_h)
}
