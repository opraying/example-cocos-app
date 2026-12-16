/// - **Overlay**: c-procedural — CSS Table auto/fixed layout engine (`compute_table_layout`, `compute_table_row_layout`).

///|
/// Table layout: Auto = max-over-rows cols; Fixed = first-row cols with % quirks
/// (length lock / % of assignable / auto leftover / % renormalize); visibility:collapse
/// zeros used tracks while keeping ghost sizing; empty-cells paint suppress +
/// border-collapse conflict paint on `DetailedLayoutInfo`; caption by caption_side.
pub fn compute_table_layout(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let style = tree.style(node)
  let parent_w = flex_available_definite(inputs.available.width)
  let parent_h = flex_available_definite(inputs.available.height)
  let (styled_w, styled_h) = style_sized_axes(style, parent_w, parent_h)
  let (pad_w, pad_h) = flex_edges_sum_axes(style.padding)
  let known_w = match inputs.known_width {
    Some(v) => Some(if v < pad_w { pad_w } else { v })
    None =>
      match styled_w {
        Some(v) => Some(if v < pad_w { pad_w } else { v })
        None => None
      }
  }
  let known_h = match inputs.known_height {
    Some(v) => Some(if v < pad_h { pad_h } else { v })
    None =>
      match styled_h {
        Some(v) => Some(if v < pad_h { pad_h } else { v })
        None => None
      }
  }
  if inputs.run_mode == ComputeSize {
    match (known_w, known_h) {
      (Some(width), Some(height)) => return LayoutOutput::new(width~, height~)
      _ => ()
    }
  }
  let content_basis_w = match known_w {
    Some(w) => {
      let inner = w - pad_w
      if inner < 0.0 {
        Some(0.0)
      } else {
        Some(inner)
      }
    }
    None => parent_w
  }
  let content_basis_h = match known_h {
    Some(h) => {
      let inner = h - pad_h
      if inner < 0.0 {
        Some(0.0)
      } else {
        Some(inner)
      }
    }
    None => parent_h
  }
  let (captions, rows) = table_collect_plan(tree, node)
  let col_nodes = table_collect_columns(tree, node)
  let (places, cell_col_count) = table_resolve_placements(tree, rows)
  let col_count = if col_nodes.length() > cell_col_count {
    col_nodes.length()
  } else {
    cell_col_count
  }
  let col_widths : Array[Double] = Array::make(col_count, 0.0)
  let row_heights : Array[Double] = Array::make(rows.length(), 0.0)
  let fixed = style.table_layout == TableFixed
  // Seed tracks from table-column / colgroup widths.
  for i in 0..<col_nodes.length() {
    match table_column_seed_width(tree, col_nodes[i], content_basis_w) {
      Some(w) => if w > col_widths[i] { col_widths[i] = w }
      None => ()
    }
  }
  // Pass 1: non-spanning cells set track maxima.
  // Fixed: column widths from first row only; row heights still all rows (ghost).
  for p in places {
    let use_col = !fixed || p.row_i == 0
    let need_col = use_col && p.colspan == 1
    let need_row = p.rowspan == 1
    if !need_col && !need_row {
      continue
    }
    let (cw, ch) = table_cell_preferred(
      tree,
      p.cell,
      content_basis_w,
      content_basis_h,
      measure,
    )
    if need_col && cw > col_widths[p.col_i] {
      col_widths[p.col_i] = cw
    }
    if need_row && ch > row_heights[p.row_i] {
      row_heights[p.row_i] = ch
    }
  }
  // Pass 2: spanning cells distribute leftover preferred into covered tracks.
  for p in places {
    let use_col = !fixed || p.row_i == 0
    let need_col = use_col && p.colspan > 1
    let need_row = p.rowspan > 1
    if !need_col && !need_row {
      continue
    }
    let (cw, ch) = table_cell_preferred(
      tree,
      p.cell,
      content_basis_w,
      content_basis_h,
      measure,
    )
    if need_col {
      let cur = table_sum_tracks(col_widths, p.col_i, p.colspan, 0.0)
      if cw > cur {
        let extra = (cw - cur) / p.colspan.to_double()
        for i in 0..<p.colspan {
          col_widths[p.col_i + i] = col_widths[p.col_i + i] + extra
        }
      }
    }
    if need_row {
      let span_rows = if p.row_i + p.rowspan > rows.length() {
        rows.length() - p.row_i
      } else {
        p.rowspan
      }
      if span_rows > 0 {
        let cur = table_sum_tracks(row_heights, p.row_i, span_rows, 0.0)
        if ch > cur {
          let extra = (ch - cur) / span_rows.to_double()
          for i in 0..<span_rows {
            row_heights[p.row_i + i] = row_heights[p.row_i + i] + extra
          }
        }
      }
    }
  }
  let collapse = style.border_collapse == BorderCollapse::Collapse
  // Separate+Hide: empty cells contribute 0 border. Collapse ignores empty-cells.
  let hide_empty = !collapse && style.empty_cells == Hide
  // Separate: style.gap = CSS border-spacing (uniform both axes). Collapse: 0.
  let gap = if collapse { 0.0 } else { style.gap }
  let h_borders = if collapse {
    table_collapsed_h_borders(tree, style, rows, col_count)
  } else {
    table_separate_h_borders(tree, style, rows, col_count, hide_empty)
  }
  let v_borders = if collapse {
    table_collapsed_v_borders(tree, style, rows)
  } else {
    table_separate_v_borders(tree, style, rows, hide_empty)
  }
  // Fixed % quirks: replace uniform scale with length/percent/auto distribute.
  match known_w {
    Some(tw) => {
      let inner = tw - pad_w
      let target = if inner < 0.0 { 0.0 } else { inner }
      if fixed && col_count > 0 {
        let gutters = h_borders + flex_sum_axis_gaps(gap, col_count)
        let track_target = target - gutters
        let assignable = if track_target < 0.0 { 0.0 } else { track_target }
        table_fixed_assign_columns(
          tree,
          col_nodes,
          places,
          col_widths,
          Some(assignable),
        )
      } else if !fixed && target > 0.0 && col_count > 0 {
        // Auto: grow only (unchanged).
        let mut content_w0 = 0.0
        for i in 0..<col_count {
          content_w0 = content_w0 + col_widths[i]
        }
        content_w0 = content_w0 + h_borders + flex_sum_axis_gaps(gap, col_count)
        if target > content_w0 {
          let extra = (target - content_w0) / col_count.to_double()
          for i in 0..<col_count {
            col_widths[i] = col_widths[i] + extra
          }
        }
      }
    }
    None =>
      if fixed && col_count > 0 {
        // Indefinite fixed: Percent → 0 for column measure.
        table_fixed_assign_columns(tree, col_nodes, places, col_widths, None)
      }
  }
  // visibility:collapse → used tracks zeroed; ghost kept for other-axis sizing.
  let row_collapsed : Array[Bool] = Array::make(rows.length(), false)
  for ri in 0..<rows.length() {
    row_collapsed[ri] = table_row_plan_collapsed(tree, rows[ri])
  }
  let col_collapsed : Array[Bool] = Array::make(col_count, false)
  for ci in 0..<col_count {
    col_collapsed[ci] = table_col_node_collapsed(tree, col_nodes, ci)
  }
  let used_cols = table_used_tracks(col_widths, col_collapsed)
  let used_rows = table_used_tracks(row_heights, row_collapsed)
  let mut content_w = table_sum_used(used_cols) +
    h_borders +
    flex_sum_axis_gaps(gap, col_count)
  // Captions: preferred height; width = table content width (or max with caption).
  let caption_heights : Array[Double] = Array::make(captions.length(), 0.0)
  let mut caption_h_sum = 0.0
  for i in 0..<captions.length() {
    let (cw, ch) = table_cell_preferred(
      tree,
      captions[i],
      match content_basis_w {
        Some(_) => content_basis_w
        None => if content_w > 0.0 { Some(content_w) } else { parent_w }
      },
      content_basis_h,
      measure,
    )
    if cw > content_w {
      content_w = cw
    }
    caption_heights[i] = ch
    caption_h_sum = caption_h_sum + ch
  }
  let body_h = table_sum_used(used_rows)
  // Row gaps only between consecutive non-collapsed body rows.
  let mut row_gaps = 0.0
  if gap > 0.0 && rows.length() > 1 {
    let mut prev_live = false
    for ri in 0..<rows.length() {
      let live = !row_collapsed[ri]
      if live && prev_live {
        row_gaps = row_gaps + gap
      }
      if live {
        prev_live = true
      }
    }
  }
  let mut content_h = caption_h_sum + body_h + v_borders + row_gaps
  // Honor definite table size for Auto grow (fixed already assigned).
  match known_w {
    Some(tw) => {
      let inner = tw - pad_w
      let target = if inner < 0.0 { 0.0 } else { inner }
      if target > content_w {
        content_w = target
      }
    }
    None => ()
  }
  match known_h {
    Some(th) => {
      let inner = th - pad_h
      let target = if inner < 0.0 { 0.0 } else { inner }
      if target > content_h {
        let live = {
          let mut n = 0
          for ri in 0..<rows.length() {
            if !row_collapsed[ri] {
              n = n + 1
            }
          }
          n
        }
        if live > 0 {
          let extra = (target - content_h) / live.to_double()
          for ri in 0..<rows.length() {
            if !row_collapsed[ri] {
              used_rows[ri] = used_rows[ri] + extra
              row_heights[ri] = row_heights[ri] + extra
            }
          }
          content_h = target
        }
      }
    }
    None => ()
  }
  let width = match known_w {
    Some(v) => v
    None => content_w + pad_w
  }
  let height = match known_h {
    Some(v) => v
    None => content_h + pad_h
  }
  let out = LayoutOutput::new(width~, height~)
  if inputs.run_mode == PerformLayout {
    let tclip : ClipRect? = if layout_style_clips(style) {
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
      content_width: width,
      content_height: height,
      clip: tclip,
    })
    let origin_x = style.padding.left
    let caption_below = style.caption_side == Bottom
    fn place_captions(y0 : Double) -> Double {
      let mut cy = y0
      for i in 0..<captions.length() {
        let cap = captions[i]
        let ch = caption_heights[i]
        let cst = tree.require(cap).style
        let _ = tree.compute_child_layout(
          cap,
          LayoutInput::perform_layout_known(
            SizeSpace::definite(width=content_w, height=ch),
            Some(content_w),
            Some(ch),
          ),
          measure,
        )
        tree.set_unrounded_layout(cap, {
          order: 0U,
          z_index: cst.z_index,
          x: origin_x,
          y: cy,
          width: content_w,
          height: ch,
          content_width: content_w,
          content_height: ch,
          clip: None,
        })
        cy = cy + ch
      }
      cy
    }
    let mut y = style.padding.top
    if !caption_below {
      y = place_captions(y)
    }
    let body_y0 = y
    y = y + style.border.top
    let group_y0 : Map[Int32, Double] = Map([])
    let group_y1 : Map[Int32, Double] = Map([])
    for ri in 0..<rows.length() {
      let plan = rows[ri]
      let rh = used_rows[ri]
      let collapsed_row = row_collapsed[ri]
      let top_b = if collapsed_row {
        0.0
      } else {
        table_row_border_top(tree, plan, hide_empty)
      }
      let bot_b = if collapsed_row {
        0.0
      } else {
        table_row_border_bottom(tree, plan, hide_empty)
      }
      let y_pad_top = if collapse {
        if ri == 0 {
          if top_b > style.border.top {
            top_b - style.border.top
          } else {
            0.0
          }
        } else {
          0.0
        }
      } else {
        top_b
      }
      y = y + y_pad_top
      match plan.group {
        Some(g) => {
          let gk = g.key()
          match group_y0.get(gk) {
            None => group_y0.set(gk, y)
            Some(_) => ()
          }
          group_y1.set(gk, y + rh)
        }
        None => ()
      }
      match plan.row {
        Some(rn) => {
          let rst = tree.require(rn).style
          tree.set_unrounded_layout(rn, {
            order: 0U,
            z_index: rst.z_index,
            x: origin_x,
            y,
            width: content_w,
            height: rh,
            content_width: content_w,
            content_height: rh,
            clip: None,
          })
        }
        None => ()
      }
      for p in places {
        if p.row_i != ri {
          continue
        }
        let cell = p.cell
        let cst = tree.require(cell).style
        let cs = p.colspan
        let span_rows = if p.row_i + p.rowspan > rows.length() {
          rows.length() - p.row_i
        } else {
          p.rowspan
        }
        let cw = table_sum_tracks(used_cols, p.col_i, cs, gap)
        let ch = table_sum_tracks(used_rows, p.row_i, span_rows, gap)
        let suppress = hide_empty && table_cell_is_empty(tree, cell)
        // Collapsed row or fully collapsed column span → no chrome / zero box.
        let fully_collapsed = collapsed_row || cw <= 0.0
        let left_b = table_cell_border_or_zero(
          tree,
          cell,
          cst.border.left,
          hide_empty || fully_collapsed,
        )
        let x_pad = if collapse {
          if p.col_i == 0 {
            if left_b > style.border.left {
              left_b - style.border.left
            } else {
              0.0
            }
          } else {
            0.0
          }
        } else {
          left_b
        }
        let x = origin_x +
          style.border.left +
          table_col_x0(used_cols, p.col_i, gap) +
          x_pad
        let (_, pref_h) = table_cell_preferred(
          tree, cell, content_basis_w, content_basis_h, measure,
        )
        let content_h_cell = if fully_collapsed {
          0.0
        } else if pref_h < ch {
          pref_h
        } else {
          ch
        }
        let y_off = if fully_collapsed {
          0.0
        } else {
          table_cell_y_align_offset(cst.vertical_align, ch, content_h_cell)
        }
        if !fully_collapsed {
          let _ = tree.compute_child_layout(
            cell,
            LayoutInput::perform_layout_known(
              SizeSpace::definite(width=cw, height=content_h_cell),
              Some(cw),
              Some(content_h_cell),
            ),
            measure,
          )
        }
        let cell_w = if fully_collapsed { 0.0 } else { cw }
        let cell_h = content_h_cell
        tree.set_unrounded_layout(cell, {
          order: 0U,
          z_index: cst.z_index,
          x,
          y: y + y_off,
          width: cell_w,
          height: cell_h,
          content_width: cell_w,
          content_height: cell_h,
          clip: if layout_style_clips(cst) {
            Some({ x: 0.0, y: 0.0, w: cell_w, h: cell_h, })
          } else {
            None
          },
        })
        // Paint deepen: empty-cells suppress + collapse conflict edges.
        let raw_top = table_style_border_paint(cst, cst.border.top)
        let raw_right = table_style_border_paint(cst, cst.border.right)
        let raw_bottom = table_style_border_paint(cst, cst.border.bottom)
        let raw_left = table_style_border_paint(cst, cst.border.left)
        let (pt, pr, pb, pl) = if collapse && !fully_collapsed {
          // Conflict with table outer / neighbor cell on shared edges (lite).
          let mut top = raw_top
          let right = raw_right
          let bottom = raw_bottom
          let mut left = raw_left
          if p.row_i == 0 {
            top = table_border_conflict(
              top,
              table_style_border_paint(style, style.border.top),
            )
          }
          if p.col_i == 0 {
            left = table_border_conflict(
              left,
              table_style_border_paint(style, style.border.left),
            )
          }
          // Neighbor above (same col start).
          for q in places {
            if q.row_i + q.rowspan == p.row_i && q.col_i == p.col_i {
              let qs = tree.require(q.cell).style
              top = table_border_conflict(
                top,
                table_style_border_paint(qs, qs.border.bottom),
              )
            }
            if q.col_i + q.colspan == p.col_i && q.row_i == p.row_i {
              let qs = tree.require(q.cell).style
              left = table_border_conflict(
                left,
                table_style_border_paint(qs, qs.border.right),
              )
            }
          }
          (top, right, bottom, left)
        } else if suppress || fully_collapsed {
          (
            TableBorderPaint::zero(),
            TableBorderPaint::zero(),
            TableBorderPaint::zero(),
            TableBorderPaint::zero(),
          )
        } else {
          (raw_top, raw_right, raw_bottom, raw_left)
        }
        table_stamp_cell_paint(
          tree,
          cell,
          suppress || fully_collapsed,
          pt,
          pr,
          pb,
          pl,
        )
      }

      y = y + rh
      let y_pad_bot = if collapsed_row {
        0.0
      } else if collapse {
        if ri + 1 < rows.length() {
          let nxt_t = if row_collapsed[ri + 1] {
            0.0
          } else {
            table_row_border_top(tree, rows[ri + 1], hide_empty)
          }
          if bot_b > nxt_t {
            bot_b
          } else {
            nxt_t
          }
        } else if bot_b > style.border.bottom {
          bot_b
        } else {
          style.border.bottom
        }
      } else {
        bot_b
      }
      y = y + y_pad_bot
      // Separate border-spacing between consecutive non-collapsed rows.
      if ri + 1 < rows.length() {
        if !collapsed_row && !row_collapsed[ri + 1] {
          y = y + gap
        }
      }
    }
    if caption_below {
      y = place_captions(y)
    }
    for child in tree.children(node) {
      let st = tree.require(child).style
      if table_is_row_group(st.display) {
        let gk = child.key()
        match (group_y0.get(gk), group_y1.get(gk)) {
          (Some(y0), Some(y1)) =>
            tree.set_unrounded_layout(child, {
              order: 0U,
              z_index: st.z_index,
              x: origin_x,
              y: y0,
              width: content_w,
              height: y1 - y0,
              content_width: content_w,
              content_height: y1 - y0,
              clip: None,
            })
          _ =>
            tree.set_unrounded_layout(child, {
              order: 0U,
              z_index: st.z_index,
              x: origin_x,
              y: body_y0,
              width: content_w,
              height: 0.0,
              content_width: content_w,
              content_height: 0.0,
              clip: None,
            })
        }
      }
    }
  }
  out
}

///|
/// Standalone `display: table-row` — one row of cells, column width max.
pub fn compute_table_row_layout(
  tree : LayoutTree,
  node : NodeId,
  inputs : LayoutInput,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> LayoutOutput {
  let style = tree.style(node)
  let parent_w = flex_available_definite(inputs.available.width)
  let parent_h = flex_available_definite(inputs.available.height)
  let (styled_w, styled_h) = style_sized_axes(style, parent_w, parent_h)
  let (pad_w, pad_h) = flex_edges_sum_axes(style.padding)
  let known_w = match inputs.known_width {
    Some(_) => inputs.known_width
    None => styled_w
  }
  let known_h = match inputs.known_height {
    Some(_) => inputs.known_height
    None => styled_h
  }
  if inputs.run_mode == ComputeSize {
    match (known_w, known_h) {
      (Some(width), Some(height)) => return LayoutOutput::new(width~, height~)
      _ => ()
    }
  }
  let cells : Array[NodeId] = []
  for cell in tree.children(node) {
    if tree.require(cell).style.display != DisplayNone {
      cells.push(cell)
    }
  }
  let n = cells.length()
  let col_widths : Array[Double] = Array::make(n, 0.0)
  let mut row_h = 0.0
  for i in 0..<n {
    let (cw, ch) = table_cell_preferred(
      tree,
      cells[i],
      parent_w,
      parent_h,
      measure,
    )
    col_widths[i] = cw
    if ch > row_h {
      row_h = ch
    }
  }
  let mut content_w = 0.0
  for i in 0..<n {
    content_w = content_w + col_widths[i]
  }
  let width = match known_w {
    Some(v) => v
    None => content_w + pad_w
  }
  let height = match known_h {
    Some(v) => v
    None => row_h + pad_h
  }
  let out = LayoutOutput::new(width~, height~)
  if inputs.run_mode == PerformLayout {
    tree.set_unrounded_layout(node, {
      order: 0U,
      z_index: style.z_index,
      x: 0.0,
      y: 0.0,
      width,
      height,
      content_width: width,
      content_height: height,
      clip: None,
    })
    let mut x = style.padding.left
    let y = style.padding.top
    for i in 0..<n {
      let cell = cells[i]
      let cw = col_widths[i]
      let cst = tree.require(cell).style
      let (_, pref_h) = table_cell_preferred(
        tree, cell, parent_w, parent_h, measure,
      )
      let content_h = if pref_h < row_h { pref_h } else { row_h }
      let y_off = table_cell_y_align_offset(
        cst.vertical_align,
        row_h,
        content_h,
      )
      let _ = tree.compute_child_layout(
        cell,
        LayoutInput::perform_layout_known(
          SizeSpace::definite(width=cw, height=content_h),
          Some(cw),
          Some(content_h),
        ),
        measure,
      )
      tree.set_unrounded_layout(cell, {
        order: 0U,
        z_index: cst.z_index,
        x,
        y: y + y_off,
        width: cw,
        height: content_h,
        content_width: cw,
        content_height: content_h,
        clip: None,
      })
      x = x + cw
    }
  }
  out
}
