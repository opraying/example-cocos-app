/// - **Overlay**: c-procedural — Full CSS Position 3 out-of-flow (`Absolute`/`Fixed`) sizing, IMCB, auto-margin centering, static-position alignment, and scrollable overflow merge (`compute_oof_layout_full`).

///|
/// Resolve a box's physical start within `[area_start, area_end]` for `edge`.
fn oof_align_in_line(
  area_start : Double,
  area_end : Double,
  size : Double,
  edge : AxisStaticEdge,
) -> Double {
  match edge {
    Start => area_start
    End => area_end - size
    Center => (area_start + area_end - size) / 2.0
  }
}

///|
/// Convert `AlignItems` self-alignment to a physical edge given `reversed` (RTL inline).
fn oof_alignment_physical_edge(
  align : AlignItems,
  reversed : Bool,
) -> AxisStaticEdge {
  match align.keyword() {
    Center => Center
    End | FlexEnd | SelfEnd => if reversed { Start } else { End }
    Start | FlexStart | SelfStart | Stretch | Normal | Baseline =>
      if reversed {
        End
      } else {
        Start
      }
    _ => if reversed { End } else { Start }
  }
}

///|
/// Stretch-fit size in one axis: IMCB size minus non-auto margins, floored at 0.
fn oof_axis_stretch_fit(
  imcb_s : Double,
  imcb_e : Double,
  m_s : Double,
  m_e : Double,
  auto_s : Bool,
  auto_e : Bool,
) -> Double {
  let non_auto = (if auto_s { 0.0 } else { m_s }) +
    (if auto_e { 0.0 } else { m_e })
  let v = imcb_e - imcb_s - non_auto
  if v > 0.0 {
    v
  } else {
    0.0
  }
}

///|
/// Resolve auto margins in one axis given final border-box `size`
/// (CSS Position 3 §5.3 / Taffy `OofAxis::resolve_margins`).
fn oof_axis_resolve_margins(
  imcb_s : Double,
  imcb_e : Double,
  both_insets : Bool,
  size : Double,
  m_s : Double,
  m_e : Double,
  auto_s : Bool,
  auto_e : Bool,
  is_inline : Bool,
  reversed : Bool,
) -> (Double, Double) {
  if !auto_s && !auto_e {
    return (m_s, m_e)
  }
  if !both_insets {
    return (if auto_s { 0.0 } else { m_s }, if auto_e { 0.0 } else { m_e })
  }
  let free = imcb_e - imcb_s - size
  match (auto_s, auto_e) {
    (false, true) => (m_s, free - m_s)
    (true, false) => (free - m_e, m_e)
    (true, true) =>
      if free < 0.0 && is_inline {
        if reversed {
          (free, 0.0)
        } else {
          (0.0, free)
        }
      } else {
        (free / 2.0, free / 2.0)
      }
    (false, false) => (m_s, m_e)
  }
}

///|
/// Resolve `self-start`/`self-end` against the item's own writing direction
/// relative to the containing block's (taffy `AlignSelf::resolve_self_relative`):
/// in the inline axis a direction mismatch flips the keyword; in the block
/// axis `self-start`→`start` and `self-end`→`end`. `safe` is preserved.
fn oof_resolve_self_relative(
  align : AlignItems,
  item_rtl : Bool,
  cb_rtl : Bool,
  is_inline : Bool,
) -> AlignItems {
  let flip = is_inline && item_rtl != cb_rtl
  let base : AlignItems = match align.keyword() {
    SelfStart => if flip { AlignItems::End } else { AlignItems::Start }
    SelfEnd => if flip { AlignItems::Start } else { AlignItems::End }
    _ => return align
  }
  if align.is_safe() {
    base.safe()
  } else {
    base
  }
}

///|
/// Measure a sizing keyword on an OOF child axis.
fn oof_resolve_keyword_axis(
  tree : LayoutTree,
  child : NodeId,
  dim : Dimension,
  stretch_fit : Double,
  cb_size : Double,
  known_w : Double?,
  known_h : Double?,
  parent_w : Double,
  parent_h : Double,
  avail_w : Double,
  avail_h : Double,
  is_horizontal : Bool,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> Double? {
  let kw = resolve_sizing_keyword_fast(
    dim,
    OptF64::some(stretch_fit),
    OptF64::some(cb_size),
  )
  if kw.tag == 1 {
    Some(kw.val)
  } else if kw.tag >= 2 {
    let sp = kw.measure_avail()
    let (aw, ah) = if is_horizontal {
      (sp, CompactAvail::definite(avail_h))
    } else {
      (CompactAvail::definite(avail_w), sp)
    }
    let axis : RequestedAxis = if is_horizontal { Horizontal } else { Vertical }
    let out = tree.measure_child_size_fast(
      child,
      ContentSize,
      axis,
      OptF64::from_opt(known_w),
      OptF64::from_opt(known_h),
      OptF64::some(parent_w),
      OptF64::some(parent_h),
      aw,
      ah,
      false,
      false,
      measure,
    )
    Some(if is_horizontal { out.width } else { out.height })
  } else {
    None
  }
}

///|
/// Full Taffy 0.16.0 `compute_oof_layout` pass: claims OOF candidates accepted by `node`,
/// resolves IMCB, sizing keywords, `BoxSizing::ContentBox`, transferred `aspect_ratio`,
/// auto-margin centering, static-position alignment, float avoidance, and merges claimed
/// boxes into `node`'s scrollable overflow.
pub fn compute_oof_layout_full(
  tree : LayoutTree,
  node : NodeId,
  output : LayoutOutput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  if output.oof_candidates.is_empty() {
    if tree.has_hoisted(node) {
      tree.set_hoisted(node, [])
    }
    return output
  }
  compute_oof_layout_with_style(
    tree,
    node,
    tree.style(node),
    output,
    None,
    measure,
  )
}

///|
#inline(never)
fn compute_oof_layout_with_style(
  tree : LayoutTree,
  node : NodeId,
  style : LayoutStyle,
  output : LayoutOutput,
  area_override : (Double, Double, Double, Double)?,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let is_root = match tree.parent(node) {
    None => true
    Some(_) => false
  }
  let claims = layout_style_containing_block_claims(style, is_root)
  let is_rtl = style.writing_direction.is_rtl()
  let (gx, gy) = style_scrollbar_gutter(style)
  let (area_w, area_h, offset_x, offset_y) = match area_override {
    Some((aw, ah, ox, oy)) => (aw, ah, ox, oy)
    None => {
      let area_w0 = output.width - style.border.horizontal() - gx
      let area_h0 = output.height - style.border.vertical() - gy
      // RTL classic scrollbar gutter sits at the padding box's left edge, but
      // cannot exceed the padding box itself: when `gx` exceeds the client
      // width the positioning area collapses onto the padding box's right
      // edge (Chrome `block_overflow_scrollbars_overridden_by_*_rtl`).
      let padding_box_w = output.width - style.border.horizontal()
      let gx_eff = if is_rtl {
        let cap = if padding_box_w > 0.0 { padding_box_w } else { 0.0 }
        if gx < cap {
          gx
        } else {
          cap
        }
      } else {
        0.0
      }
      (
        if area_w0 > 0.0 {
          area_w0
        } else {
          0.0
        },
        if area_h0 > 0.0 {
          area_h0
        } else {
          0.0
        },
        style.border.left + gx_eff,
        style.border.top,
      )
    }
  }
  let cb_is_sc = style.overflow_x.is_scroll_container() ||
    style.overflow_y.is_scroll_container()
  // Taffy `perform_oof_layout`: the OOF overflow container uses zero padding
  // (end padding extension applies only to in-flow contributions).
  let ov_c : ScrollableOverflowContainer = {
    parent_is_scroll_container: cb_is_sc,
    parent_width: area_w,
    parent_height: area_h,
    reversed_x: is_rtl,
    reversed_y: false,
    padding: { top: 0.0, right: 0.0, bottom: 0.0, left: 0.0, },
  }
  let mut ov_acc : OverflowRect = {
    left: output.overflow_left,
    top: output.overflow_top,
    right: output.overflow_right,
    bottom: output.overflow_bottom,
  }
  let hoisted : Array[NodeId] = []
  let unclaimed : Array[OofCandidate] = []
  let mut any_claimed = false
  for cand in output.oof_candidates {
    if containing_block_claims_accepts(claims, cand.position) {
      any_claimed = true
      // Root-ICB self pass: the root is not its own hoisted child.
      if !(area_override is Some(_) && cand.node == node) {
        hoisted.push(cand.node)
      }
      let cs = tree.style(cand.node)
      let inset = cs.inset
      let mut cb_w = area_w
      let mut cb_h = area_h
      let mut cb_ox = offset_x
      let mut cb_oy = offset_y
      // Upstream `perform_oof_layout` passes `Some(node_id)` as grid owner for
      // every claimed candidate, so a hoisted descendant whose containing
      // block is this grid container (not only a direct child) also resolves
      // its grid-placement against this grid.
      if cand.position == Absolute {
        match tree.detailed(node) {
          DetailedGrid(grid_info) => {
            let has_grid_placement = cs.grid_column_start != GridLineAuto ||
              cs.grid_column_end != GridLineAuto ||
              cs.grid_row_start != GridLineAuto ||
              cs.grid_row_end != GridLineAuto ||
              cs.grid_area is Some(_)
            if has_grid_placement {
              let (ga_l, ga_r, ga_t, ga_b) = grid_info.resolve_absolute_grid_area(
                cs.grid_row_start,
                cs.grid_row_end,
                cs.grid_column_start,
                cs.grid_column_end,
                cs.grid_area,
                is_rtl,
                offset_x,
                offset_x + area_w,
                offset_y,
                offset_y + area_h,
              )
              cb_ox = ga_l
              cb_oy = ga_t
              cb_w = if ga_r > ga_l { ga_r - ga_l } else { 0.0 }
              cb_h = if ga_b > ga_t { ga_b - ga_t } else { 0.0 }
            }
          }
          _ => ()
        }
      }
      let cb_w_opt = OptF64::some(cb_w)
      let cb_h_opt = OptF64::some(cb_h)
      let margin = resolve_style_margin_opt(cs, cb_w_opt, tree.calc_resolver)
      let ma = cs.margin_auto
      let pb = resolve_padding_border_axes_opt(cs, cb_w_opt, tree.calc_resolver)
      let pb_w = pb.a
      let pb_h = pb.b
      let adj = resolve_box_sizing_adjustment_opt(
        cs,
        cb_w_opt,
        tree.calc_resolver,
      )
      let adj_w = adj.a
      let adj_h = adj.b
      let calc_r = active_calc_resolver.val
      let left = resolve_dim_opt_with_calc(inset.left, cb_w_opt, calc_r)
      let right = resolve_dim_opt_with_calc(inset.right, cb_w_opt, calc_r)
      let top = resolve_dim_opt_with_calc(inset.top, cb_h_opt, calc_r)
      let bottom = resolve_dim_opt_with_calc(inset.bottom, cb_h_opt, calc_r)
      // Block emitters record only the static point at one content edge;
      // upstream `block.rs` instead spans the static parent's content box
      // and tags the segment with the physical self-alignment edge (and its
      // `safe` flag). Reconstruct that span here so `safe`/`unsafe`
      // alignment is evaluated against the outer containing block's IMCB
      // (Chrome `block_absolute_safe_static_outer_cb_tentative`). Non-point
      // areas (flex/grid emitters) are already upstream-shaped and pass
      // through unchanged.
      let mut sp_x_full : AxisStaticPosition = cand.static_x_pos
      if sp_x_full.area_start == sp_x_full.area_end {
        match tree.parent(cand.node) {
          Some(par) => {
            let par_style = tree.style(par)
            let block_like = match par_style.display {
              Block
              | FlowRoot
              | TableCell
              | TableCaption
              | TableHeaderGroup
              | TableRowGroup
              | TableFooterGroup => true
              _ => false
            }
            if block_like &&
              !inset_edges_depend_on_parent(par_style.padding_dim) &&
              !inset_edges_depend_on_parent(par_style.border_dim) {
              let par_outer_w = if par == node {
                output.width
              } else {
                tree.unrounded_layout(par).width
              }
              if par_outer_w > 0.0 {
                let (cbi_l, cbi_r, _, _) = style_content_box_inset(par_style)
                let cw0 = par_outer_w - cbi_l - cbi_r
                let cw = if cw0 > 0.0 { cw0 } else { 0.0 }
                let par_rtl = par_style.writing_direction.is_rtl()
                let pt = sp_x_full.area_start
                let (span_s, span_e) = if par_rtl {
                  (pt - cw, pt)
                } else {
                  (pt, pt + cw)
                }
                let justify_raw_p = match cs.justify_self {
                  Some(jj) => jj
                  None => par_style.justify_items
                }
                let justify_p = oof_resolve_self_relative(
                  justify_raw_p,
                  cs.writing_direction.is_rtl(),
                  par_rtl,
                  true,
                )
                sp_x_full = {
                  area_start: span_s,
                  area_end: span_e,
                  edge: oof_alignment_physical_edge(justify_p, par_rtl),
                  safe: sp_x_full.safe || justify_raw_p.is_safe(),
                }
              }
            }
          }
          None => ()
        }
      }
      let sp_x : AxisStaticPosition = {
        ..sp_x_full,
        area_start: sp_x_full.area_start - cb_ox,
        area_end: sp_x_full.area_end - cb_ox,
      }
      let sp_y : AxisStaticPosition = {
        ..cand.static_y_pos,
        area_start: cand.static_y_pos.area_start - cb_oy,
        area_end: cand.static_y_pos.area_end - cb_oy,
      }
      let imcb_x = oof_axis_imcb_opt(cb_w, left, right, sp_x, is_rtl)
      let imcb_xs = imcb_x.a
      let imcb_xe = imcb_x.b
      let imcb_y = oof_axis_imcb_opt(cb_h, top, bottom, sp_y, false)
      let imcb_ys = imcb_y.a
      let imcb_ye = imcb_y.b
      let sf_w = oof_axis_stretch_fit(
        imcb_xs,
        imcb_xe,
        margin.left,
        margin.right,
        ma.left,
        ma.right,
      )
      let sf_h = oof_axis_stretch_fit(
        imcb_ys,
        imcb_ye,
        margin.top,
        margin.bottom,
        ma.top,
        ma.bottom,
      )
      let is_replaced = cs.item_is_replaced ||
        cs.intrinsic_width is Some(_) ||
        cs.intrinsic_height is Some(_)
      let is_table = cs.item_is_table || cs.display == Table
      let j_self_raw = match cs.justify_self {
        Some(a) => a
        None => Normal
      }
      let a_self_raw = match cs.align_self {
        Some(a) => a
        None => Normal
      }
      let item_rtl = cs.writing_direction.is_rtl()
      let j_self = oof_resolve_self_relative(j_self_raw, item_rtl, is_rtl, true)
      let a_self = oof_resolve_self_relative(
        a_self_raw, item_rtl, is_rtl, false,
      )
      let sw0 = resolve_dim_opt_with_calc(cs.width, cb_w_opt, calc_r).or_else(
        OptF64::from_opt(cs.intrinsic_width),
      )
      let sh0 = resolve_dim_opt_with_calc(cs.height, cb_h_opt, calc_r).or_else(
        OptF64::from_opt(cs.intrinsic_height),
      )
      let s1 = size_apply_aspect_ratio_opt(sw0, sh0, cs.aspect_ratio)
      let sw2 = s1.a.add(adj_w)
      let sh2 = s1.b.add(adj_h)
      let min_p = size_apply_aspect_ratio_opt(
        resolve_dim_opt_with_calc(cs.min_width, cb_w_opt, calc_r),
        resolve_dim_opt_with_calc(cs.min_height, cb_h_opt, calc_r),
        cs.aspect_ratio,
      )
      let mut min_w = OptF64::some(
        if min_p.a.is_some() && min_p.a.0 + adj_w > pb_w {
          min_p.a.0 + adj_w
        } else {
          pb_w
        },
      )
      let mut min_h = OptF64::some(
        if min_p.b.is_some() && min_p.b.0 + adj_h > pb_h {
          min_p.b.0 + adj_h
        } else {
          pb_h
        },
      )
      let max_p = size_apply_aspect_ratio_opt(
        resolve_dim_opt_with_calc(cs.max_width, cb_w_opt, calc_r),
        resolve_dim_opt_with_calc(cs.max_height, cb_h_opt, calc_r),
        cs.aspect_ratio,
      )
      let max_w = max_p.a.add(adj_w)
      let max_h = max_p.b.add(adj_h)
      let mut known_w = flex_clamp_opt(sw2, min_w, max_w)
      let mut known_h = flex_clamp_opt(sh2, min_h, max_h)
      let mut height_is_definite = known_h.is_some()
      let mut keyword_h_measured = false
      let avail_w = flex_clamp_f64_opt(sf_w, min_w, max_w)
      let avail_h = flex_clamp_f64_opt(sf_h, min_h, max_h)
      if cs.width.is_sizing_keyword() || cs.height.is_sizing_keyword() {
        if known_w.is_none() && cs.width.is_sizing_keyword() {
          known_w = OptF64::from_opt(
            oof_resolve_keyword_axis(
              tree,
              cand.node,
              cs.width,
              sf_w,
              area_w,
              known_w.to_opt(),
              known_h.to_opt(),
              area_w,
              area_h,
              avail_w,
              avail_h,
              true,
              measure,
            ),
          )
        }
        if known_h.is_none() && cs.height.is_sizing_keyword() {
          known_h = OptF64::from_opt(
            oof_resolve_keyword_axis(
              tree,
              cand.node,
              cs.height,
              sf_h,
              area_h,
              known_w.to_opt(),
              known_h.to_opt(),
              area_w,
              area_h,
              avail_w,
              avail_h,
              false,
              measure,
            ),
          )
          if known_h.is_some() && cs.height != Stretch {
            keyword_h_measured = true
            height_is_definite = false
          }
        }
        let kp = size_apply_aspect_ratio_opt(known_w, known_h, cs.aspect_ratio)
        known_w = flex_clamp_opt(kp.a, min_w, max_w)
        known_h = flex_clamp_opt(kp.b, min_h, max_h)
      }
      let stretch_w = known_w.is_none() &&
        oof_axis_is_stretch_sized_opt(
          left, right, j_self, is_replaced, is_table,
        )
      let stretch_h = known_h.is_none() &&
        oof_axis_is_stretch_sized_opt(
          top, bottom, a_self, is_replaced, is_table,
        )
      let both_explicit_stretch = j_self == Stretch && a_self == Stretch
      let stretch_ar = if stretch_w && stretch_h && both_explicit_stretch {
        None
      } else {
        cs.aspect_ratio
      }
      if stretch_w {
        if is_table {
          let cur = min_w.unwrap_or(0.0)
          min_w = OptF64::some(if sf_w > cur { sf_w } else { cur })
        } else {
          let kp = size_apply_aspect_ratio_opt(
            OptF64::some(sf_w),
            known_h,
            stretch_ar,
          )
          known_w = flex_clamp_opt(kp.a, min_w, max_w)
          known_h = flex_clamp_opt(kp.b, min_h, max_h)
        }
      }
      if known_h.is_none() && stretch_h {
        if is_table {
          let cur = min_h.unwrap_or(0.0)
          min_h = OptF64::some(if sf_h > cur { sf_h } else { cur })
        } else {
          let kp = size_apply_aspect_ratio_opt(
            known_w,
            OptF64::some(sf_h),
            stretch_ar,
          )
          known_w = flex_clamp_opt(kp.a, min_w, max_w)
          known_h = flex_clamp_opt(kp.b, min_h, max_h)
        }
      }
      if known_h.is_some() && !keyword_h_measured {
        height_is_definite = true
      }
      let (w0, h0) = if known_w.is_some() && known_h.is_some() {
        (known_w.0, known_h.0)
      } else {
        let measured = tree.measure_child_size_fast(
          cand.node,
          ContentSize,
          Both,
          known_w,
          known_h,
          OptF64::some(cb_w),
          OptF64::some(cb_h),
          CompactAvail::definite(avail_w),
          CompactAvail::definite(avail_h),
          false,
          false,
          measure,
        )
        let mw = if known_w.is_some() {
          known_w
        } else {
          OptF64::some(measured.width)
        }
        let mh = if known_h.is_some() {
          known_h
        } else {
          OptF64::some(measured.height)
        }
        let ap = size_apply_aspect_ratio_opt(mw, mh, cs.aspect_ratio)
        (ap.a.unwrap_or(measured.width), ap.b.unwrap_or(measured.height))
      }
      let w = flex_clamp_f64_opt(w0, min_w, max_w)
      let h = flex_clamp_f64_opt(h0, min_h, max_h)
      let (rm_l, rm_r) = oof_axis_resolve_margins(
        imcb_xs,
        imcb_xe,
        left.is_some() && right.is_some(),
        w,
        margin.left,
        margin.right,
        ma.left,
        ma.right,
        true,
        is_rtl,
      )
      let (rm_t, rm_b) = oof_axis_resolve_margins(
        imcb_ys,
        imcb_ye,
        top.is_some() && bottom.is_some(),
        h,
        margin.top,
        margin.bottom,
        ma.top,
        ma.bottom,
        false,
        false,
      )
      let x0 = oof_axis_position_opt(
          imcb_xs,
          imcb_xe,
          left,
          right,
          sp_x,
          j_self,
          is_rtl,
          w,
          rm_l,
          rm_r,
          ma.left,
          ma.right,
          cb_w,
          style.overflow_x.is_scroll_container(),
        ) +
        cb_ox
      let y = oof_axis_position_opt(
          imcb_ys,
          imcb_ye,
          top,
          bottom,
          sp_y,
          a_self,
          false,
          h,
          rm_t,
          rm_b,
          ma.top,
          ma.bottom,
          cb_h,
          style.overflow_y.is_scroll_container(),
        ) +
        cb_oy
      let x = oof_float_avoid_x(x0, w, cand.avoid_left, cand.avoid_right)
      let child_out = tree.compute_child_layout_fast(
        cand.node,
        PerformLayout,
        ContentSize,
        Both,
        OptF64::some(w),
        if height_is_definite {
          OptF64::some(h)
        } else {
          OptF64::none()
        },
        OptF64::some(cb_w),
        OptF64::some(cb_h),
        CompactAvail::definite(avail_w),
        CompactAvail::definite(avail_h),
        false,
        false,
        measure,
      )
      let oof_clip : ClipRect? = if layout_style_clips(cs) {
        Some({ x: 0.0, y: 0.0, w, h, })
      } else {
        None
      }
      let prev_box = tree.unrounded_layout(cand.node)
      let (cs_gx, cs_gy) = style_scrollbar_gutter(cs)
      let cw = if prev_box.content_width > 0.0 {
        prev_box.content_width
      } else {
        content_axis_for_box(
          child_out.content_width,
          w,
          cs.border.horizontal(),
          cs_gx,
        )
      }
      let ch = if prev_box.content_height > 0.0 {
        prev_box.content_height
      } else {
        content_axis_for_box(
          child_out.content_height,
          h,
          cs.border.vertical(),
          cs_gy,
        )
      }
      tree.set_unrounded_layout(cand.node, {
        order: 0U,
        z_index: cs.z_index,
        x,
        y,
        width: w,
        height: h,
        content_width: cw,
        content_height: ch,
        clip: oof_clip,
      })
      // Merge claimed OOF child into CB's scrollable overflow.
      let child_ov : OverflowRect = {
        left: child_out.overflow_left,
        top: child_out.overflow_top,
        right: child_out.overflow_right,
        bottom: child_out.overflow_bottom,
      }
      let contrib = compute_scrollable_overflow_contribution(
        x - offset_x,
        y - offset_y,
        w,
        h,
        child_ov,
        cs.border,
        cs.overflow_x,
        cs.overflow_y,
        ov_c,
        { top: rm_t, right: rm_r, bottom: rm_b, left: rm_l, },
      )
      ov_acc = ov_acc.union(contrib)
      // Bubble any surfaced unclaimed candidates (e.g. Fixed inside an Absolute CB).
      for sc in child_out.oof_candidates {
        if sc.position is Absolute {
          unclaimed.push(oof_candidate_translate(sc, x, y))
        } else {
          unclaimed.push(sc)
        }
      }
    } else {
      unclaimed.push(cand)
    }
  }
  if area_override is Some(_) {
    // Root-ICB passes: union with hoisted children recorded by the root's own
    // layout (absolute descendants claimed against the root box).
    let existing = tree.hoisted(node)
    for h in existing {
      let mut seen = false
      for n2 in hoisted {
        if n2 == h {
          seen = true
        }
      }
      if !seen {
        hoisted.push(h)
      }
    }
  }
  tree.set_hoisted(node, hoisted)
  if any_claimed {
    let (fov, scw, sch) = finalize_scrollable_overflow(
      ov_acc, area_w, area_h, is_rtl, false, cb_is_sc,
    )
    let cur = tree.unrounded_layout(node)
    if area_override is None && (cur.width > 0.0 || cur.height > 0.0) {
      tree.set_unrounded_layout(node, {
        ..cur,
        content_width: scw,
        content_height: sch,
      })
    }
    output
    .with_overflow_rect(fov.left, fov.top, fov.right, fov.bottom, scw, sch)
    .with_oof(unclaimed)
  } else {
    output.with_oof(unclaimed)
  }
}

///|
/// Lay out an out-of-flow root against a definite initial containing block
/// (taffy `compute_root_layout` OOF-root branch): the root is its own
/// candidate with its margin box at the ICB origin, sized/positioned by the
/// regular OOF routine against the full ICB area. Candidates surfaced from
/// the root's subtree (e.g. `fixed` descendants) are then laid out against
/// the ICB with the root's location as the area offset.
pub fn layout_oof_root_icb(
  tree : LayoutTree,
  root : NodeId,
  area_w : Double,
  area_h : Double,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let style = tree.style(root)
  let is_rtl = style.writing_direction.is_rtl()
  let sx = if is_rtl { area_w } else { 0.0 }
  let cand : OofCandidate = {
    node: root,
    position: style.position,
    static_x: sx,
    static_y: 0.0,
    static_x_pos: AxisStaticPosition::new(
      area_start=sx,
      area_end=sx,
      edge=if is_rtl { End } else { Start },
    ),
    static_y_pos: AxisStaticPosition::new(
      area_start=0.0,
      area_end=0.0,
      edge=Start,
    ),
    avoid_left: None,
    avoid_right: None,
  }
  let fake = LayoutOutput::new(width=area_w, height=area_h).with_oof([cand])
  let out = compute_oof_layout_with_style(
    tree,
    root,
    style,
    fake,
    Some((area_w, area_h, 0.0, 0.0)),
    measure,
  )
  if !out.oof_candidates.is_empty() {
    let root_box = tree.unrounded_layout(root)
    let (gx, gy) = style_scrollbar_gutter(style)
    let sw = if area_w - gx > 0.0 { area_w - gx } else { 0.0 }
    let sh = if area_h - gy > 0.0 { area_h - gy } else { 0.0 }
    let fake2 = LayoutOutput::new(width=sw, height=sh).with_oof(
      out.oof_candidates,
    )
    ignore(
      compute_oof_layout_with_style(
        tree,
        root,
        style,
        fake2,
        Some((sw, sh, 0.0 - root_box.x, 0.0 - root_box.y)),
        measure,
      ),
    )
  }
  let root_box = tree.unrounded_layout(root)
  LayoutOutput::new(width=root_box.width, height=root_box.height).with_content_size(
    content_width=root_box.content_width,
    content_height=root_box.content_height,
  )
}
