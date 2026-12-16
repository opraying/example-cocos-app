///|
/// Unified Fenwick-tree (`@TaffyVirtual.Fenwick`) virtualized list and `LazyGrid`
/// geometry engine: O(log N) prefix offsets, point measurement updates, viewport
/// windowing, scroll-to-index alignment, and anchor preservation.

///|
/// Slot state for virtualized cell recycling.
#derive(Eq, @debug.Debug)
pub(all) struct VirtualSlot {
  slot : Int32
  cell_id : Int32
  mut index : Int32?
  mut rendered : Int32?
  mut spare : Bool
}

///|
/// Active sticky header pin interval along the scroll axis.
#derive(Eq, @debug.Debug)
pub(all) struct StickyRange {
  index : Int32
  cell_id : Int32
  start : Double
  end : Double
}

///|
/// Optional grid layout parameters enabling `LazyGrid` on `VirtualListState`
/// (cells in the same row share the same `y` offset, aligned via `grid_row_start`).
#derive(Eq, @debug.Debug)
pub(all) struct GridGeometry {
  columns : Int32
  min_cell_width : Double
  col_spacing : Double
  row_spacing : Double
  cell_height : Double
}

///|
/// Construct a normalized `GridGeometry` (clamping `columns >= 1` and non-negative spacings).
pub fn GridGeometry::new(
  columns~ : Int32 = 2,
  min_cell_width~ : Double = 0.0,
  col_spacing~ : Double = 0.0,
  row_spacing~ : Double = 0.0,
  cell_height~ : Double = 0.0,
) -> GridGeometry {
  {
    columns: if columns < 1 {
      1
    } else {
      columns
    },
    min_cell_width: if min_cell_width > 0.0 {
      min_cell_width
    } else {
      0.0
    },
    col_spacing: if col_spacing > 0.0 {
      col_spacing
    } else {
      0.0
    },
    row_spacing: if row_spacing > 0.0 {
      row_spacing
    } else {
      0.0
    },
    cell_height: if cell_height > 0.0 {
      cell_height
    } else {
      0.0
    },
  }
}

///|
/// Compute the effective column count for `container_width` (adaptive when `min_cell_width > 0`).
pub fn GridGeometry::resolve_columns(
  self : GridGeometry,
  container_width : Double,
) -> Int32 {
  if self.min_cell_width <= 0.0 || container_width <= 0.0 {
    return if self.columns < 1 { 1 } else { self.columns }
  }
  let denom = self.min_cell_width + self.col_spacing
  if denom <= 0.0 {
    return 1
  }
  let cols = ((container_width + self.col_spacing) / denom).floor().to_int()
  if cols < 1 {
    1
  } else {
    cols
  }
}

///|
priv struct SlotEmitCache {
  cell_id : Int32
  mut valid : Bool
  mut x : Double
  mut y : Double
  mut w : Double
  mut h : Double
  mut tx : Double
  mut ty : Double
  mut pinned : Bool
  mut hidden : Bool
}

///|
/// Internal `@TaffyVirtual.Fenwick` prefix-sum cache owned by `VirtualListState`.
pub struct VirtualFenwickCache {
  priv mut row_fenwick : @TaffyVirtual.Fenwick
  priv mut row_extents : Array[Double]
  priv mut dirty : Bool
  priv mut count : Int32
  priv mut cols : Int32
  priv mut gap : Double
  priv mut est : Double
  priv mut cell_h : Double
  priv mut last_synced_offset : Double
  priv mut last_synced_vp : Double
  priv mut last_synced_cross : Double
  priv mut window_dirty : Bool
  priv slot_emit : Array[SlotEmitCache]
}

///|
fn VirtualFenwickCache::new() -> VirtualFenwickCache {
  {
    row_fenwick: @TaffyVirtual.Fenwick::empty(),
    row_extents: [],
    dirty: true,
    count: -1,
    cols: 0,
    gap: -1.0,
    est: -1.0,
    cell_h: -1.0,
    last_synced_offset: @double.not_a_number,
    last_synced_vp: @double.not_a_number,
    last_synced_cross: @double.not_a_number,
    window_dirty: true,
    slot_emit: [],
  }
}

///|
/// Retained virtualized list state backed by `@TaffyVirtual.Fenwick`, tracking
/// variable item extents, recycled slots, sticky headers, optional `LazyGrid`
/// geometry, anchor preservation, and tail-following behavior.
pub(all) struct VirtualListState {
  list_id : Int32
  mut count : Int32
  mut estimated_size : Double
  mut gap : Double
  mut padding_start : Double
  mut padding_end : Double
  mut horizontal : Bool
  mut follow_end_threshold : Double?
  mut following_tail : Bool
  mut sizes : Array[Double]
  mut sticky_indices : Array[Int32]
  mut grid : GridGeometry?
  slots : Array[VirtualSlot]
  by_index : Map[Int32, Int32]
  free_slots : Array[Int32]
  mut active_sticky : Array[StickyRange]
  mut load_more_sent_at : Int32?
  fenwick : VirtualFenwickCache
}

///|
/// Construct a `VirtualListState` for list node `list_id`.
pub fn VirtualListState::new(
  list_id : Int32,
  count~ : Int32 = 0,
  estimated_size~ : Double = 50.0,
  gap~ : Double = 0.0,
  padding_start~ : Double = 0.0,
  padding_end~ : Double = 0.0,
  horizontal~ : Bool = false,
  follow_end_threshold~ : Double? = None,
  sticky_indices~ : Array[Int32] = [],
  grid~ : GridGeometry? = None,
) -> VirtualListState {
  let n = if count > 0 { count } else { 0 }
  let est = if estimated_size > 1.0 { estimated_size } else { 50.0 }
  let sizes : Array[Double] = Array::make(n, -1.0)
  let sorted_sticky = sticky_indices.copy()
  sorted_sticky.sort()
  let st : VirtualListState = {
    list_id,
    count: n,
    estimated_size: est,
    gap,
    padding_start,
    padding_end,
    horizontal,
    follow_end_threshold,
    following_tail: follow_end_threshold is Some(_),
    sizes,
    sticky_indices: sorted_sticky,
    grid,
    slots: [],
    by_index: Map([]),
    free_slots: [],
    active_sticky: [],
    load_more_sent_at: None,
    fenwick: VirtualFenwickCache::new(),
  }
  st.ensure_fenwick()
  st
}

///|
fn VirtualListState::effective_columns(self : VirtualListState) -> Int32 {
  match self.grid {
    Some(g) => if g.columns < 1 { 1 } else { g.columns }
    None => 1
  }
}

///|
fn VirtualListState::effective_row_gap(self : VirtualListState) -> Double {
  match self.grid {
    Some(g) => if g.row_spacing > 0.0 { g.row_spacing } else { self.gap }
    None => self.gap
  }
}

///|
fn VirtualListState::effective_cell_height(self : VirtualListState) -> Double {
  match self.grid {
    Some(g) => g.cell_height
    None => 0.0
  }
}

///|
fn VirtualListState::compute_row_extent(
  self : VirtualListState,
  row : Int32,
  cols : Int32,
  cell_h : Double,
) -> Double {
  if cell_h > 0.0 {
    return cell_h
  }
  let row_start = row * cols
  let row_end = (row_start + cols - 1).min(self.count - 1)
  let mut max_h = 0.0
  for idx = row_start; idx <= row_end; idx = idx + 1 {
    let h = self.item_extent(idx)
    if h > max_h {
      max_h = h
    }
  }
  max_h
}

///|
fn VirtualListState::ensure_fenwick(self : VirtualListState) -> Unit {
  let n = if self.count > 0 { self.count } else { 0 }
  let cols = self.effective_columns()
  let row_gap = self.effective_row_gap()
  let cell_h = self.effective_cell_height()
  let fw = self.fenwick
  if !fw.dirty &&
    fw.count == n &&
    fw.cols == cols &&
    fw.gap == row_gap &&
    fw.est == self.estimated_size &&
    fw.cell_h == cell_h &&
    self.sizes.length() == n {
    return
  }
  while self.sizes.length() < n {
    self.sizes.push(-1.0)
  }
  while self.sizes.length() > n {
    ignore(self.sizes.pop())
  }
  let rc = if n == 0 { 0 } else { (n + cols - 1) / cols }
  let row_extents : Array[Double] = Array(capacity=rc)
  let fw_entries : Array[Double] = Array(capacity=rc)
  for r in 0..<rc {
    let ext = self.compute_row_extent(r, cols, cell_h)
    row_extents.push(ext)
    fw_entries.push(ext + row_gap)
  }
  fw.row_extents = row_extents
  fw.row_fenwick = @TaffyVirtual.Fenwick::from_sizes(fw_entries)
  fw.dirty = false
  fw.count = n
  fw.cols = cols
  fw.gap = row_gap
  fw.est = self.estimated_size
  fw.cell_h = cell_h
}

///|
/// Update the item count, keeping measured sizes for retained prefix items and
/// marking the backing `@TaffyVirtual.Fenwick` index for rebuild.
pub fn VirtualListState::set_count(
  self : VirtualListState,
  count : Int32,
) -> Unit {
  let n = if count > 0 { count } else { 0 }
  if self.count == n && self.sizes.length() == n {
    return
  }
  self.count = n
  while self.sizes.length() < n {
    self.sizes.push(-1.0)
  }
  while self.sizes.length() > n {
    ignore(self.sizes.pop())
  }
  self.fenwick.dirty = true
  self.fenwick.window_dirty = true
}

///|
/// Append `added_count` unmeasured items to the list.
pub fn VirtualListState::append_items(
  self : VirtualListState,
  added_count : Int32,
) -> Unit {
  if added_count <= 0 {
    return
  }
  self.set_count(self.count + added_count)
}

///|
/// Update the optional `GridGeometry` and refresh the Fenwick row index on next query.
pub fn VirtualListState::set_grid(
  self : VirtualListState,
  grid : GridGeometry?,
) -> Unit {
  if self.grid != grid {
    self.grid = grid
    self.fenwick.dirty = true
    self.fenwick.window_dirty = true
  }
}

///|
/// Update the default estimated item extent (`> 0.0`).
pub fn VirtualListState::set_estimated_size(
  self : VirtualListState,
  estimated_size : Double,
) -> Unit {
  let est = if estimated_size > 1.0 { estimated_size } else { 50.0 }
  if self.estimated_size != est {
    self.estimated_size = est
    self.fenwick.dirty = true
    self.fenwick.window_dirty = true
  }
}

///|
/// Update the inter-item gap along the scroll axis.
pub fn VirtualListState::set_gap(self : VirtualListState, gap : Double) -> Unit {
  let g = if gap > 0.0 { gap } else { 0.0 }
  if self.gap != g {
    self.gap = g
    self.fenwick.dirty = true
    self.fenwick.window_dirty = true
  }
}

///|
/// Return `true` when item `i` has an explicitly measured extent (`> 0.0`).
pub fn VirtualListState::is_item_measured(
  self : VirtualListState,
  i : Int32,
) -> Bool {
  i >= 0 && i < self.sizes.length() && self.sizes[i] > 0.0
}

///|
/// Return the explicitly measured extent for item `i`, or `None` when unmeasured.
pub fn VirtualListState::measured_item_size(
  self : VirtualListState,
  i : Int32,
) -> Double? {
  if self.is_item_measured(i) {
    Some(self.sizes[i])
  } else {
    None
  }
}

///|
fn VirtualListState::update_size_entry(
  self : VirtualListState,
  index : Int32,
  stored_extent : Double,
) -> Double {
  self.ensure_fenwick()
  let fw = self.fenwick
  let cols = fw.cols
  let row = index / cols
  let old_row_ext = fw.row_extents[row]
  self.sizes[index] = stored_extent
  let new_row_ext = self.compute_row_extent(row, cols, fw.cell_h)
  let delta = new_row_ext - old_row_ext
  if delta != 0.0 {
    fw.row_extents[row] = new_row_ext
    fw.row_fenwick.add(row, delta)
  }
  fw.window_dirty = true
  delta
}

///|
/// Record a measured extent for `index` with an O(log N) in-place
/// `@TaffyVirtual.Fenwick::add` update. Returns the resulting row-extent delta.
pub fn VirtualListState::set_item_size(
  self : VirtualListState,
  index : Int32,
  actual_extent : Double,
) -> Double {
  if index < 0 || index >= self.count || actual_extent <= 0.0 {
    return 0.0
  }
  self.update_size_entry(index, actual_extent)
}

///|
/// Clear any measured extent for `index` back to `estimated_size` and update
/// `@TaffyVirtual.Fenwick` in O(log N). Returns the resulting row-extent delta.
pub fn VirtualListState::reset_item_size(
  self : VirtualListState,
  index : Int32,
) -> Double {
  if index < 0 || index >= self.count {
    return 0.0
  }
  self.update_size_entry(index, -1.0)
}

///|
/// Measure item `index` at `actual_extent` in O(log N) and return the scroll-offset
/// adjustment needed to preserve the visible anchor above `current_offset`
/// (or follow the tail when `following_tail` is active).
pub fn VirtualListState::measure_item(
  self : VirtualListState,
  index : Int32,
  actual_extent : Double,
  current_offset~ : Double = 0.0,
  viewport_extent~ : Double = 0.0,
) -> Double {
  if index < 0 || index >= self.count || actual_extent <= 0.0 {
    return 0.0
  }
  let old_offset = self.item_offset(index)
  let delta = self.set_item_size(index, actual_extent)
  if delta == 0.0 {
    return 0.0
  }
  let max_off = (self.content_len() - viewport_extent).max(0.0)
  if self.following_tail {
    max_off - current_offset
  } else if old_offset < current_offset {
    let shifted = (current_offset + delta).clamp(min=0.0, max=max_off)
    shifted - current_offset
  } else {
    0.0
  }
}

///|
/// Align item index `i` to the first item in its grid row (identity for 1D lists).
pub fn VirtualListState::grid_row_start(
  self : VirtualListState,
  i : Int32,
) -> Int32 {
  if i <= 0 {
    return 0
  }
  let cols = self.effective_columns()
  if cols <= 1 {
    i
  } else {
    i / cols * cols
  }
}

///|
/// Return the inclusive last item index in `i`'s grid row (clamped to `count - 1`).
pub fn VirtualListState::grid_row_end(
  self : VirtualListState,
  i : Int32,
) -> Int32 {
  if self.count <= 0 {
    return 0
  }
  let max_idx = self.count - 1
  let cols = self.effective_columns()
  if cols <= 1 {
    if i > max_idx {
      max_idx
    } else if i < 0 {
      0
    } else {
      i
    }
  } else {
    let end = self.grid_row_start(i) + cols - 1
    if end > max_idx {
      max_idx
    } else {
      end
    }
  }
}

///|
/// Return the measured or estimated extent of item `i`.
pub fn VirtualListState::item_extent(
  self : VirtualListState,
  i : Int32,
) -> Double {
  if i < 0 || i >= self.sizes.length() {
    self.estimated_size
  } else {
    let s = self.sizes[i]
    if s > 0.0 {
      s
    } else {
      self.estimated_size
    }
  }
}

///|
/// Return the cumulative start offset of `index` along the scroll axis in O(log N).
/// In `LazyGrid` mode, all cells in the same row share the exact same `y` offset.
pub fn VirtualListState::item_offset(
  self : VirtualListState,
  index : Int32,
) -> Double {
  self.ensure_fenwick()
  if self.count == 0 || index <= 0 {
    return self.padding_start
  }
  let fw = self.fenwick
  let limit = if index < self.count { index } else { self.count }
  let row = if limit >= self.count {
    fw.row_fenwick.length()
  } else {
    limit / fw.cols
  }
  self.padding_start + fw.row_fenwick.prefix(row)
}

///|
/// Return the total content length of the list/grid including gaps and padding in O(log N).
pub fn VirtualListState::content_len(self : VirtualListState) -> Double {
  self.ensure_fenwick()
  if self.count == 0 {
    return self.padding_start + self.padding_end
  }
  let fw = self.fenwick
  let body = (fw.row_fenwick.total() - fw.gap).max(0.0)
  self.padding_start + self.padding_end + body
}

///|
/// Compute the 2D layout `Rect` of item `index` within a container of width/height `cross_extent`.
pub fn VirtualListState::item_rect(
  self : VirtualListState,
  index : Int32,
  cross_extent : Double,
) -> Rect {
  let y = self.item_offset(index)
  let fw = self.fenwick
  match self.grid {
    Some(g) => {
      let cols = fw.cols
      let col = if index >= 0 { index % cols } else { 0 }
      let avail = (cross_extent - g.col_spacing * (cols - 1).to_double()).max(
        0.0,
      )
      let cell_w = avail / cols.to_double()
      let x = col.to_double() * (cell_w + g.col_spacing)
      let row = if index >= 0 && index < self.count { index / cols } else { 0 }
      let h = if row >= 0 && row < fw.row_extents.length() {
        fw.row_extents[row]
      } else {
        self.item_extent(index)
      }
      if self.horizontal {
        Rect::new(x=y, y=x, w=h, h=cell_w)
      } else {
        Rect::new(x~, y~, w=cell_w, h~)
      }
    }
    None => {
      let ext = self.item_extent(index)
      if self.horizontal {
        Rect::new(x=y, y=0.0, w=ext, h=cross_extent)
      } else {
        Rect::new(x=0.0, y~, w=cross_extent, h=ext)
      }
    }
  }
}
