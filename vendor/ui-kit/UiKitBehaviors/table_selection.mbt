///|
/// Table selection state supporting `None`, `Row`, `Rows`, `Cell`, and `RectRange`
/// with keyboard navigation (`Up`, `Down`, `Left`, `Right`, `PageUp`, `PageDown`, `First`, `Last`).

///|
#derive(Eq, Debug)
pub(all) enum SelectionMode {
  SelNone
  Row
  Rows
  Cell
  RectRange
}

///|
#derive(Eq, Hash, Debug)
pub(all) struct CellCoord {
  row : Int32
  col : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum TableSelection {
  Empty
  SingleRow(Int32)
  MultiRows(Array[Int32])
  SingleCell(CellCoord)
  Range(CellCoord, CellCoord)
}

///|
#derive(Eq, Debug)
pub(all) enum TableMove {
  Up
  Down
  Left
  Right
  PageUp
  PageDown
  First
  Last
}

///|
pub struct TableSelectionState {
  mode : SelectionMode
  mut selection : TableSelection
  mut anchor : CellCoord?
  mut rows : Int32
  mut cols : Int32
  page_size : Int32
}

///|
pub fn TableSelectionState::new(
  mode~ : SelectionMode = Row,
  rows~ : Int32 = 0,
  cols~ : Int32 = 0,
  page_size~ : Int32 = 10,
) -> TableSelectionState {
  {
    mode,
    selection: Empty,
    anchor: None,
    rows: rows.max(0),
    cols: cols.max(0),
    page_size: page_size.max(1),
  }
}

///|
fn TableSelectionState::reconcile_bounds(self : TableSelectionState) -> Unit {
  if self.rows == 0 ||
    self.mode == SelNone ||
    ((self.mode == Cell || self.mode == RectRange) && self.cols == 0) {
    self.selection = Empty
    self.anchor = None
    return
  }
  let max_r = self.rows - 1
  let max_c = self.cols - 1
  self.selection = match self.selection {
    Empty => Empty
    SingleRow(r) => if r >= 0 && r <= max_r { SingleRow(r) } else { Empty }
    MultiRows(rs) => {
      let kept : Array[Int32] = []
      for r in rs {
        if r >= 0 && r <= max_r {
          kept.push(r)
        }
      }
      if kept.length() == 0 {
        Empty
      } else {
        MultiRows(kept)
      }
    }
    SingleCell(c) =>
      if c.row >= 0 && c.row <= max_r && c.col >= 0 && c.col <= max_c {
        SingleCell(c)
      } else {
        Empty
      }
    Range(a, b) => {
      let r_lo = a.row.min(b.row)
      let r_hi = a.row.max(b.row)
      let c_lo = a.col.min(b.col)
      let c_hi = a.col.max(b.col)
      if self.cols == 0 || r_hi < 0 || r_lo > max_r || c_hi < 0 || c_lo > max_c {
        Empty
      } else {
        Range({ row: a.row.max(0).min(max_r), col: a.col.max(0).min(max_c), }, {
          row: b.row.max(0).min(max_r),
          col: b.col.max(0).min(max_c),
        })
      }
    }
  }
  self.anchor = match (self.selection, self.anchor) {
    (Empty, _) | (_, None) => None
    (_, Some(a)) =>
      Some({
        row: a.row.max(0).min(max_r),
        col: if self.cols > 0 {
          a.col.max(0).min(max_c)
        } else {
          0
        },
      })
  }
}

///|
pub fn TableSelectionState::set_dimensions(
  self : TableSelectionState,
  rows : Int32,
  cols : Int32,
) -> Unit {
  self.rows = rows.max(0)
  self.cols = cols.max(0)
  self.reconcile_bounds()
}

///|
pub fn TableSelectionState::clear(self : TableSelectionState) -> Unit {
  self.selection = Empty
  self.anchor = None
}

///|
pub fn TableSelectionState::select_row(
  self : TableSelectionState,
  row : Int32,
  additive~ : Bool = false,
  range~ : Bool = false,
) -> TableSelection {
  if row < 0 || row >= self.rows || self.mode == SelNone {
    return self.selection
  }
  match self.mode {
    SelNone => ()
    Row | Cell => {
      self.selection = SingleRow(row)
      self.anchor = Some({ row, col: 0, })
    }
    Rows =>
      if range {
        let start = match self.anchor {
          Some(a) => a.row.max(0).min(self.rows - 1)
          None => row
        }
        let lo = start.min(row)
        let hi = start.max(row)
        let out : Array[Int32] = []
        for r in lo..<=hi {
          out.push(r)
        }
        self.selection = MultiRows(out)
      } else if additive {
        let cur = match self.selection {
          MultiRows(rs) => rs.copy()
          SingleRow(r) => [r]
          _ => []
        }
        if cur.contains(row) {
          cur.retain(fn(x) { x != row })
        } else {
          cur.push(row)
        }
        self.selection = if cur.length() == 0 { Empty } else { MultiRows(cur) }
        self.anchor = Some({ row, col: 0, })
      } else {
        self.selection = MultiRows([row])
        self.anchor = Some({ row, col: 0, })
      }
    RectRange =>
      if self.cols > 0 {
        let r0 = if range {
          match self.anchor {
            Some(a) => a.row
            None => row
          }
        } else {
          row
        }
        if !range {
          self.anchor = Some({ row, col: 0, })
        }
        self.selection = Range({ row: r0.min(row), col: 0, }, {
          row: r0.max(row),
          col: self.cols - 1,
        })
      }
  }
  self.selection
}

///|
pub fn TableSelectionState::select_cell(
  self : TableSelectionState,
  row : Int32,
  col : Int32,
  additive~ : Bool = false,
) -> TableSelection {
  if row < 0 ||
    row >= self.rows ||
    col < 0 ||
    col >= self.cols ||
    self.mode == SelNone {
    return self.selection
  }
  match self.mode {
    SelNone => ()
    Row | Rows => ignore(self.select_row(row, range=additive))
    Cell => {
      let c = { row, col, }
      self.selection = SingleCell(c)
      self.anchor = Some(c)
    }
    RectRange => {
      let cur = { row, col, }
      if additive {
        let a = match self.anchor {
          Some(x) => x
          None => cur
        }
        self.selection = Range(
          { row: a.row.min(cur.row), col: a.col.min(cur.col), },
          { row: a.row.max(cur.row), col: a.col.max(cur.col), },
        )
      } else {
        self.anchor = Some(cur)
        self.selection = Range(cur, cur)
      }
    }
  }
  self.selection
}

///|
pub fn TableSelectionState::move_selection(
  self : TableSelectionState,
  mv : TableMove,
  additive~ : Bool = false,
) -> TableSelection {
  if self.rows == 0 || self.mode == SelNone {
    return self.selection
  }
  let (cur_r, cur_c) = match self.selection {
    SingleRow(r) => (r, 0)
    MultiRows(rs) =>
      if rs.length() > 0 {
        (rs[rs.length() - 1], 0)
      } else {
        (0, 0)
      }
    SingleCell(c) => (c.row, c.col)
    Range(_, b) => (b.row, b.col)
    Empty => (-1, 0)
  }
  let last_r = self.rows - 1
  let last_c = (self.cols - 1).max(0)
  let next_r = if cur_r < 0 {
    match mv {
      Last | Up => last_r
      _ => 0
    }
  } else {
    match mv {
      Up => (cur_r - 1).max(0)
      Down => (cur_r + 1).min(last_r)
      PageUp => (cur_r - self.page_size).max(0)
      PageDown => (cur_r + self.page_size).min(last_r)
      First => 0
      Last => last_r
      Left | Right => cur_r
    }
  }
  let next_c = if self.cols == 0 {
    0
  } else if cur_r < 0 {
    match mv {
      Last | Left => last_c
      _ => 0
    }
  } else {
    match mv {
      Left => (cur_c - 1).max(0)
      Right => (cur_c + 1).min(last_c)
      First => 0
      Last => last_c
      _ => cur_c
    }
  }
  match self.mode {
    Row | Rows => self.select_row(next_r, range=additive)
    Cell | RectRange => self.select_cell(next_r, next_c, additive~)
    SelNone => self.selection
  }
}

///|
pub fn TableSelectionState::is_row_selected(
  self : TableSelectionState,
  row : Int32,
) -> Bool {
  match self.selection {
    Empty => false
    SingleRow(r) => r == row
    MultiRows(rs) => rs.contains(row)
    SingleCell(c) => c.row == row
    Range(a, b) => row >= a.row.min(b.row) && row <= a.row.max(b.row)
  }
}

///|
pub fn TableSelectionState::is_cell_selected(
  self : TableSelectionState,
  row : Int32,
  col : Int32,
) -> Bool {
  match self.selection {
    Empty => false
    SingleRow(r) => r == row
    MultiRows(rs) => rs.contains(row)
    SingleCell(c) => c.row == row && c.col == col
    Range(a, b) =>
      row >= a.row.min(b.row) &&
      row <= a.row.max(b.row) &&
      col >= a.col.min(b.col) &&
      col <= a.col.max(b.col)
  }
}

///|
pub fn TableSelectionState::selected_rows(
  self : TableSelectionState,
) -> Array[Int32] {
  match self.selection {
    Empty => []
    SingleRow(r) => [r]
    MultiRows(rs) => rs.copy()
    SingleCell(c) => [c.row]
    Range(a, b) => {
      let lo = a.row.min(b.row)
      let hi = a.row.max(b.row)
      let out : Array[Int32] = []
      for r in lo..<=hi {
        out.push(r)
      }
      out
    }
  }
}
