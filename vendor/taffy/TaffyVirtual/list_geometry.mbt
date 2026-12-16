/// - **Overlay**: c-procedural — Virtualized list geometry helpers (header/body/footer blocks, column grids, inverted & RTL coordinate transforms).

///|
/// Geometry helpers for [`ListState`] (natural/content coords, header/body/footer
/// blocks, multi-column grids, and padding).

///|
fn ListState::effective(self : ListState, i : Int32) -> Double {
  let s = self.sizes[i]
  if s.is_nan() {
    self.estimated
  } else {
    s
  }
}

///|
/// Return `true` when item `i` has an explicit measured main-axis size
/// (including an explicitly measured `0.0`), as opposed to being unmeasured.
pub fn ListState::is_measured(self : ListState, i : UInt32) -> Bool {
  let idx = i.reinterpret_as_int()
  if idx < 0 || idx >= self.sizes.length() {
    false
  } else {
    !self.sizes[idx].is_nan()
  }
}

///|
/// Return the explicitly measured main-axis size for item `i`, or `None` if
/// unmeasured. Distinguishes `Some(0.0)` from `None`.
pub fn ListState::measured_size(self : ListState, i : UInt32) -> Double? {
  let idx = i.reinterpret_as_int()
  if idx < 0 || idx >= self.sizes.length() {
    None
  } else {
    let s = self.sizes[idx]
    if s.is_nan() {
      None
    } else {
      Some(s)
    }
  }
}

///|
/// Return the effective main-axis size for item `i`: the measured size when
/// measured (including `0.0`), or `estimated` when unmeasured.
pub fn ListState::effective_size(self : ListState, i : UInt32) -> Double {
  let idx = i.reinterpret_as_int()
  if idx < 0 || idx >= self.sizes.length() {
    self.estimated
  } else {
    self.effective(idx)
  }
}

///|
fn ListState::row_count(self : ListState) -> UInt32 {
  if self.columns == 0U {
    0U
  } else {
    @TaffyKernel.list_row_count(
      self.count.reinterpret_as_int(),
      self.columns.reinterpret_as_int(),
    ).reinterpret_as_uint()
  }
}

///|
fn ListState::row_of(self : ListState, i : UInt32) -> UInt32 {
  @TaffyKernel.list_row_of(
    i.reinterpret_as_int(),
    self.columns.reinterpret_as_int(),
  ).reinterpret_as_uint()
}

///|
fn ListState::row_size(self : ListState, r : UInt32) -> Double {
  let start = (r * self.columns).reinterpret_as_int()
  let end = (start + self.columns.reinterpret_as_int()).min(self.sizes.length())
  let mut m = 0.0
  for i = start; i < end; i = i + 1 {
    m = m.max(self.effective(i))
  }
  m
}

///|
fn ListState::main_gap(self : ListState) -> Double {
  if self.horizontal {
    self.content.column_gap
  } else {
    self.content.row_gap
  }
}

///|
/// `ListState::cross_gap` layout helper.
pub fn ListState::cross_gap(self : ListState) -> Double {
  if self.horizontal {
    self.content.row_gap
  } else {
    self.content.column_gap
  }
}

///|
fn ListState::main_padding(self : ListState) -> (Double, Double) {
  let p = self.content.padding
  if self.horizontal && self.mirrored {
    (p.right, p.left)
  } else if self.horizontal {
    (p.left, p.right)
  } else {
    (p.top, p.bottom)
  }
}

///|
/// `ListState::cross_padding` layout helper.
pub fn ListState::cross_padding(self : ListState) -> (Double, Double) {
  let p = self.content.padding
  if self.horizontal {
    (p.top, p.bottom)
  } else {
    (p.left, p.right)
  }
}

///|
fn ListState::rows_changed(self : ListState) -> Unit {
  self.dirty = true
}

///|
fn ListState::rebuild_offsets(self : ListState) -> Unit {
  let gap = self.main_gap()
  let rc = self.row_count().reinterpret_as_int()
  let need = rc + 1
  let tree = if self.rows.tree.length() == need {
    let t = self.rows.tree
    for i = 0; i < need; i = i + 1 {
      t[i] = 0.0
    }
    t
  } else {
    Array::make(need, 0.0)
  }
  for r = 0; r < rc; r = r + 1 {
    let j = r + 1
    tree[j] = tree[j] + self.row_size(r.reinterpret_as_uint()) + gap
    let parent = j + (j & -j)
    if parent <= rc {
      tree[parent] = tree[parent] + tree[j]
    }
  }
  self.rows = { tree, len: rc, }
  self.dirty = true
}

///|
fn ListState::items_len(self : ListState) -> Double {
  if self.count == 0U {
    0.0
  } else {
    self.rows.total() - self.main_gap()
  }
}

///|
#inline
fn ListState::body_offset(self : ListState) -> Double {
  let start = self.main_padding().0
  let header = self.extras[0]
  if header.present() {
    start + header.size + self.main_gap()
  } else {
    start
  }
}

///|
/// Start of each block of content, in natural coordinates.
pub fn ListState::blocks(self : ListState) -> ListBlocks {
  let gap = self.main_gap()
  let (start, end) = self.main_padding()
  let header = self.extras[0]
  let footer = self.extras[1]
  let empty = self.extras[2]
  let mut at = start
  let mut any = false
  fn place(present : Bool, size : Double) -> Double {
    if !present {
      return at
    }
    if any {
      at = at + gap
    }
    any = true
    let here = at
    at = at + size
    here
  }
  let header_at = place(header.present(), header.size)
  let body_at = if self.count > 0U {
    place(true, self.items_len())
  } else {
    place(empty.present(), empty.size)
  }
  let footer_at = place(footer.present(), footer.size)
  { header: header_at, body: body_at, footer: footer_at, total: at + end, }
}

///|
/// `ListState::content_len` layout helper.
pub fn ListState::content_len(self : ListState) -> Double {
  let total = self.blocks().total
  if self.inverted {
    total.max(self.viewport)
  } else {
    total
  }
}

///|
/// `ListState::to_content` layout helper.
pub fn ListState::to_content(
  self : ListState,
  at : Double,
  size : Double,
) -> Double {
  if self.inverted {
    self.content_len() - at - size
  } else {
    at
  }
}

///|
fn ListState::natural_offset(self : ListState) -> Double {
  if self.inverted {
    self.content_len() - self.offset - self.viewport
  } else {
    self.offset
  }
}

///|
/// `ListState::item_at` layout helper.
pub fn ListState::item_at(self : ListState, i : UInt32) -> Double {
  self.body_offset() + self.rows.prefix(self.row_of(i).reinterpret_as_int())
}

///|
/// `ListState::column` layout helper.
pub fn ListState::column(
  self : ListState,
  cross : Double,
  col : UInt32,
) -> (Double, Double) {
  let (start, end) = self.cross_padding()
  let gap = self.cross_gap()
  let n = self.columns.reinterpret_as_int().to_double()
  let width = ((cross - start - end - gap * (n - 1.0)) / n).max(0.0)
  let c = col.reinterpret_as_int().to_double()
  (start + c * (width + gap), width)
}

///|
/// `ListState::full_width` layout helper.
pub fn ListState::full_width(
  self : ListState,
  cross : Double,
) -> (Double, Double) {
  let (start, end) = self.cross_padding()
  (start, (cross - start - end).max(0.0))
}

///|
/// `ListState::row_extent` layout helper.
pub fn ListState::row_extent(self : ListState, i : UInt32) -> Double {
  self.row_size(self.row_of(i))
}

///|
/// `ListState::column_of` layout helper.
pub fn ListState::column_of(self : ListState, i : UInt32) -> UInt32 {
  @TaffyKernel.list_col_of(
    i.reinterpret_as_int(),
    self.columns.reinterpret_as_int(),
  ).reinterpret_as_uint()
}
