/// - **Overlay**: c-procedural — CSS Table border collection, colspan/rowspan slot planning, and row/column group discovery.

///|
/// Lite CSS `display: table` / `table-row` / `table-cell` / `table-caption` /
/// row-groups (`table-header-group` / `table-row-group` / `table-footer-group`).
/// Column width = max preferred cell width; row height = max preferred cell
/// height. Captions place above body when `caption_side == Top` (default),
/// below body when `Bottom` (order only; size unchanged).
/// `border-collapse:separate` uses uniform `LayoutStyle.gap` as border-spacing
/// between adjacent cells/rows (captions ignore row gaps). Collapse ignores gap.
/// colspan/rowspan lite: style.colspan/rowspan widen occupancy; a cell is
/// placed at its first free origin slot (Chrome table-grid algorithm), even
/// if a later covered slot is already occupied by a rowspan from above.
/// vertical-align lite: shorter cells keep preferred height and offset y within the
/// track box (Top/Baseline=0, Middle=center, Bottom=end).
/// table-layout:fixed: first-row cols + % quirks (length lock / % of assignable /
/// auto leftover / % renormalize). Auto keeps max-over-rows.
/// table-column / colgroup lite: document-order cols seed track widths (Length/%).
/// visibility:collapse on row/col: used track 0, ghost sizing kept for other axis.
/// empty-cells: Separate+Hide zeros empty-cell borders in sizing/place and stamps
/// `suppress_chrome` paint hint; Collapse ignores empty-cells.
/// border-collapse paint: conflict resolution (hidden > width > style > darker)
/// stamped on `DetailedLayoutInfo::TableCellPaint`.

///|
fn table_is_row_group(d : LayoutDisplay) -> Bool {
  match d {
    TableHeaderGroup | TableRowGroup | TableFooterGroup => true
    _ => false
  }
}

///|
/// Lite: empty cell = TableCell with no children (ignore text).
fn table_cell_is_empty(tree : LayoutTree, cell : NodeId) -> Bool {
  tree.children(cell).length() == 0
}

///|
/// Cell border side, or 0 when `hide_empty` and the cell has no children.
fn table_cell_border_or_zero(
  tree : LayoutTree,
  cell : NodeId,
  side : Double,
  hide_empty : Bool,
) -> Double {
  if hide_empty && table_cell_is_empty(tree, cell) {
    0.0
  } else {
    side
  }
}

///|
/// Max border.left among cells in column `ci` (missing cell → 0).
/// When `hide_empty`, empty cells contribute 0.
fn table_col_border_left(
  tree : LayoutTree,
  rows : Array[TableRowPlan],
  ci : Int32,
  hide_empty : Bool,
) -> Double {
  let mut m = 0.0
  for r in rows {
    if ci < r.cells.length() {
      let cell = r.cells[ci]
      let b = table_cell_border_or_zero(
        tree,
        cell,
        tree.require(cell).style.border.left,
        hide_empty,
      )
      if b > m {
        m = b
      }
    }
  }
  m
}

///|
fn table_col_border_right(
  tree : LayoutTree,
  rows : Array[TableRowPlan],
  ci : Int32,
  hide_empty : Bool,
) -> Double {
  let mut m = 0.0
  for r in rows {
    if ci < r.cells.length() {
      let cell = r.cells[ci]
      let b = table_cell_border_or_zero(
        tree,
        cell,
        tree.require(cell).style.border.right,
        hide_empty,
      )
      if b > m {
        m = b
      }
    }
  }
  m
}

///|
fn table_row_border_top(
  tree : LayoutTree,
  plan : TableRowPlan,
  hide_empty : Bool,
) -> Double {
  let mut m = 0.0
  for c in plan.cells {
    let b = table_cell_border_or_zero(
      tree,
      c,
      tree.require(c).style.border.top,
      hide_empty,
    )
    if b > m {
      m = b
    }
  }
  m
}

///|
fn table_row_border_bottom(
  tree : LayoutTree,
  plan : TableRowPlan,
  hide_empty : Bool,
) -> Double {
  let mut m = 0.0
  for c in plan.cells {
    let b = table_cell_border_or_zero(
      tree,
      c,
      tree.require(c).style.border.bottom,
      hide_empty,
    )
    if b > m {
      m = b
    }
  }
  m
}

///|
/// Collapsed horizontal border contribution: shared edges counted once (max).
/// Includes table border left/right on the outside.
fn table_collapsed_h_borders(
  tree : LayoutTree,
  table_style : LayoutStyle,
  rows : Array[TableRowPlan],
  col_count : Int32,
) -> Double {
  if col_count == 0 {
    return table_style.border.left + table_style.border.right
  }
  let mut sum = table_style.border.left
  // Collapse ignores empty-cells — always count cell borders.
  let hide_empty = false
  // first column left shares with table left → max once already as table; add cell left only if larger excess:
  let first_l = table_col_border_left(tree, rows, 0, hide_empty)
  if first_l > table_style.border.left {
    sum = sum + (first_l - table_style.border.left)
  }
  for i in 0..<(col_count - 1) {
    let shared = table_col_border_right(tree, rows, i, hide_empty)
    let nxt = table_col_border_left(tree, rows, i + 1, hide_empty)
    sum = sum + (if shared > nxt { shared } else { nxt })
  }
  let last_r = table_col_border_right(tree, rows, col_count - 1, hide_empty)
  let outer_r = table_style.border.right
  sum = sum + (if last_r > outer_r { last_r } else { outer_r })
  sum
}

///|
/// Collapsed vertical border contribution (shared edges once) + table top/bottom.
fn table_collapsed_v_borders(
  tree : LayoutTree,
  table_style : LayoutStyle,
  rows : Array[TableRowPlan],
) -> Double {
  let n = rows.length()
  if n == 0 {
    return table_style.border.top + table_style.border.bottom
  }
  let mut sum = table_style.border.top
  // Collapse ignores empty-cells — always count cell borders.
  let hide_empty = false
  let first_t = table_row_border_top(tree, rows[0], hide_empty)
  if first_t > table_style.border.top {
    sum = sum + (first_t - table_style.border.top)
  }
  for i in 0..<(n - 1) {
    let shared = table_row_border_bottom(tree, rows[i], hide_empty)
    let nxt = table_row_border_top(tree, rows[i + 1], hide_empty)
    sum = sum + (if shared > nxt { shared } else { nxt })
  }
  let last_b = table_row_border_bottom(tree, rows[n - 1], hide_empty)
  let outer_b = table_style.border.bottom
  sum = sum + (if last_b > outer_b { last_b } else { outer_b })
  sum
}

///|
/// Separate mode: sum all adjacent borders (double-count shared edges) — contrast stub.
/// When `hide_empty`, empty cells contribute 0 border (CSS empty-cells:hide).
fn table_separate_h_borders(
  tree : LayoutTree,
  table_style : LayoutStyle,
  rows : Array[TableRowPlan],
  col_count : Int32,
  hide_empty : Bool,
) -> Double {
  let mut sum = table_style.border.left + table_style.border.right
  for i in 0..<col_count {
    sum = sum +
      table_col_border_left(tree, rows, i, hide_empty) +
      table_col_border_right(tree, rows, i, hide_empty)
  }
  sum
}

///|
fn table_separate_v_borders(
  tree : LayoutTree,
  table_style : LayoutStyle,
  rows : Array[TableRowPlan],
  hide_empty : Bool,
) -> Double {
  let mut sum = table_style.border.top + table_style.border.bottom
  for r in rows {
    sum = sum +
      table_row_border_top(tree, r, hide_empty) +
      table_row_border_bottom(tree, r, hide_empty)
  }
  sum
}

///|
/// Preferred outer size of a table cell / caption (style Length/% first, else measure).
fn table_cell_preferred(
  tree : LayoutTree,
  cell : NodeId,
  parent_w : Double?,
  parent_h : Double?,
  measure : (LayoutInput, NodeId, LeafContext?, LayoutStyle) -> LayoutOutput,
) -> (Double, Double) {
  let style = tree.require(cell).style
  let (sw, sh) = style_sized_axes(style, parent_w, parent_h)
  match (sw, sh) {
    (Some(w), Some(h)) => (w, h)
    (ow, oh) => {
      let avail_w = match parent_w {
        Some(v) => Definite(v)
        None => MaxContent
      }
      let avail_h = match parent_h {
        Some(v) => Definite(v)
        None => MaxContent
      }
      let out = tree.compute_child_layout(
        cell,
        LayoutInput::compute_size_axis(
          { width: avail_w, height: avail_h, },
          Both,
          known_width=ow,
          known_height=oh,
        ),
        measure,
      )
      let w = match ow {
        Some(v) => v
        None => out.width
      }
      let h = match oh {
        Some(v) => v
        None => out.height
      }
      (w, h)
    }
  }
}

///|
/// Extra y inside a taller cell track for `vertical-align` (lite).
/// `Baseline` ≈ `Top`. When `content_h >= area_h`, offset is 0.
fn table_cell_y_align_offset(
  align : VerticalAlign,
  area_h : Double,
  content_h : Double,
) -> Double {
  let free = area_h - content_h
  if free <= 0.0 {
    0.0
  } else {
    match align {
      VerticalAlign::Top | VerticalAlign::Baseline => 0.0
      VerticalAlign::Middle => free / 2.0
      VerticalAlign::Bottom => free
    }
  }
}

///|
/// One logical table row: optional row node, cells, optional row-group parent.
priv struct TableRowPlan {
  row : NodeId?
  cells : Array[NodeId]
  group : NodeId?
}

///|
/// Resolved cell placement after colspan/rowspan occupancy.
priv struct TableCellPlace {
  cell : NodeId
  row_i : Int32
  col_i : Int32
  colspan : Int32
  rowspan : Int32
}

///|
fn table_span_clamp(n : Int32) -> Int32 {
  if n < 1 {
    1
  } else {
    n
  }
}

///|
fn table_occ_key(ri : Int32, ci : Int32) -> Int64 {
  // Injective Int64 packing proved in `@TaffyKernel.table_slot_key`
  // (Milestone 6). The former `ri * 4096 + ci` Int32 key aliased slot
  // (1, 0) with (0, 4096) once a row grew past 4096 columns.
  @TaffyKernel.table_slot_key(ri.to_int64(), ci.to_int64())
}

///|
/// Document-order place into a grid: advance the cursor past occupied
/// origin slots, then place the cell covering its colspan × rowspan
/// rectangle (Chrome places at the free origin even when a later covered
/// slot is occupied by a downward-growing cell from an earlier row).
fn table_resolve_placements(
  tree : LayoutTree,
  rows : Array[TableRowPlan],
) -> (Array[TableCellPlace], Int32) {
  let occ : Map[Int64, Bool] = Map([])
  let places : Array[TableCellPlace] = []
  let mut col_count = 0
  for ri in 0..<rows.length() {
    let mut cursor = 0
    for cell in rows[ri].cells {
      let st = tree.require(cell).style
      let cs = table_span_clamp(st.colspan)
      let rs = table_span_clamp(st.rowspan)
      while true {
        match occ.get(table_occ_key(ri, cursor)) {
          Some(true) => cursor = cursor + 1
          _ => break
        }
      }
      for r in 0..<rs {
        for c in 0..<cs {
          occ.set(table_occ_key(ri + r, cursor + c), true)
        }
      }
      places.push({ cell, row_i: ri, col_i: cursor, colspan: cs, rowspan: rs, })
      let end = cursor + cs
      if end > col_count {
        col_count = end
      }
      cursor = end
    }
  }
  (places, col_count)
}

///|
fn table_sum_tracks(
  vals : Array[Double],
  start : Int32,
  count : Int32,
  gap : Double,
) -> Double {
  let mut s = 0.0
  for i in 0..<count {
    s = s + vals[start + i]
  }
  if count > 1 {
    s = s + gap * (count - 1).to_double()
  }
  s
}

///|
fn table_col_x0(
  col_widths : Array[Double],
  col_i : Int32,
  gap : Double,
) -> Double {
  let mut x = 0.0
  for i in 0..<col_i {
    x = x + col_widths[i] + gap
  }
  x
}

///|
/// Document-order `table-column` nodes: direct cols, then cols under colgroups.
/// No principal box — widths seed tracks in `compute_table_layout`.
fn table_collect_columns(tree : LayoutTree, table : NodeId) -> Array[NodeId] {
  let cols : Array[NodeId] = []
  for child in tree.children(table) {
    let st = tree.require(child).style
    if st.display == DisplayNone {
      continue
    }
    if st.display == TableColumn {
      cols.push(child)
    } else if st.display == TableColumnGroup {
      for sub in tree.children(child) {
        let sst = tree.require(sub).style
        if sst.display == DisplayNone {
          continue
        }
        if sst.display == TableColumn {
          cols.push(sub)
        }
      }
    }
  }
  cols
}

///|
/// Length/Percent width seed for a `table-column` (Auto → no seed).
fn table_column_seed_width(
  tree : LayoutTree,
  col : NodeId,
  parent_w : Double?,
) -> Double? {
  let style = tree.require(col).style
  let (cw, _) = style_sized_axes(style, parent_w, None)
  cw
}

///|
/// Captions + flattened rows from direct rows / row-groups.
/// Header / body / footer groups expand in document order (lite; no reorder).
/// Caption vertical order is decided later from `style.caption_side`.
/// `table-column` / `table-column-group` are skipped (no principal row).
fn table_collect_plan(
  tree : LayoutTree,
  table : NodeId,
) -> (Array[NodeId], Array[TableRowPlan]) {
  let captions : Array[NodeId] = []
  let rows : Array[TableRowPlan] = []
  fn push_row(
    row_node : NodeId?,
    cells : Array[NodeId],
    group : NodeId?,
  ) -> Unit {
    if cells.length() > 0 {
      rows.push({ row: row_node, cells, group, })
    }
  }
  fn cells_of_row(row : NodeId) -> Array[NodeId] {
    let cells : Array[NodeId] = []
    for cell in tree.children(row) {
      if tree.require(cell).style.display != DisplayNone {
        cells.push(cell)
      }
    }
    cells
  }
  for child in tree.children(table) {
    let st = tree.require(child).style
    if st.display == DisplayNone {
      continue
    }
    if st.display == TableColumn || st.display == TableColumnGroup {
      // No principal box; widths applied via table_collect_columns.
      continue
    }
    if st.display == TableCaption {
      captions.push(child)
    } else if st.display == TableRow {
      push_row(Some(child), cells_of_row(child), None)
    } else if table_is_row_group(st.display) {
      for sub in tree.children(child) {
        let sst = tree.require(sub).style
        if sst.display == DisplayNone {
          continue
        }
        if sst.display == TableRow {
          push_row(Some(sub), cells_of_row(sub), Some(child))
        } else {
          // Anonymous cell inside group (rare) → one-cell row.
          push_row(None, [sub], Some(child))
        }
      }
    } else {
      // Anonymous single-cell row.
      push_row(None, [child], None)
    }
  }
  (captions, rows)
}
