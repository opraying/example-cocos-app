///|
/// O(log N) viewport windowing, scroll-to-index alignment, and anchor
/// preservation over `VirtualListState`'s `@TaffyVirtual.Fenwick` index.

///|
/// Scroll-to-index alignment mode for `VirtualListState::scroll_offset_for_index`.
#derive(Eq, @debug.Debug)
pub(all) enum VirtualAlign {
  Auto
  Start
  Center
  End
}

///|
/// Visible window slice `[start_index, end_index)` and exact top/bottom spacer
/// extents computed via O(log N) `@TaffyVirtual.Fenwick` prefix sums.
#derive(Eq, @debug.Debug)
pub(all) struct VirtualWindow {
  start_index : Int32
  end_index : Int32
  top_spacer : Double
  bottom_spacer : Double
  total_height : Double
}

///|
/// Compute inclusive item index range `[first, last]` overlapping `[start, end)` in O(log N).
/// In `LazyGrid` mode, aligns boundaries to full grid rows (`grid_row_start`..`grid_row_end`).
pub fn VirtualListState::items_in(
  self : VirtualListState,
  start : Double,
  end : Double,
) -> (Int32, Int32)? {
  self.ensure_fenwick()
  let fw = self.fenwick
  let rc = fw.row_fenwick.length()
  if self.count == 0 || rc == 0 || end <= start {
    return None
  }
  let rel_start = start - self.padding_start
  let rel_end = end - self.padding_start
  if rel_end <= 0.0 {
    return None
  }
  let mut r0 = if rel_start <= 0.0 { 0 } else { fw.row_fenwick.find(rel_start) }
  if r0 >= rc {
    return None
  }
  // Skip row r0 if rel_start falls strictly inside its trailing inter-row gap.
  if fw.row_fenwick.prefix(r0) + fw.row_extents[r0] <= rel_start {
    r0 += 1
  }
  if r0 >= rc {
    return None
  }
  let mut r1 = fw.row_fenwick.find(rel_end)
  if r1 >= rc {
    r1 = rc - 1
  } else if fw.row_fenwick.prefix(r1) >= rel_end {
    r1 -= 1
  }
  if r1 < r0 {
    return None
  }
  let cols = fw.cols
  let first = r0 * cols
  let last = ((r1 + 1) * cols - 1).min(self.count - 1)
  Some((first, last))
}

///|
/// Compute the exclusive visible window `[start_index, end_index)` and exact
/// top/bottom spacer extents for `(scroll_offset, viewport_extent, overscan)` in O(log N).
pub fn VirtualListState::visible_window(
  self : VirtualListState,
  scroll_offset : Double,
  viewport_extent : Double,
  overscan~ : Double = 0.0,
) -> VirtualWindow {
  let total_height = self.content_len()
  if self.count == 0 {
    return {
      start_index: 0,
      end_index: 0,
      top_spacer: 0.0,
      bottom_spacer: 0.0,
      total_height,
    }
  }
  let sy = if scroll_offset < 0.0 { 0.0 } else { scroll_offset }
  let vp = if viewport_extent < 0.0 { 0.0 } else { viewport_extent }
  let os = if overscan < 0.0 { 0.0 } else { overscan }
  let win_start = (sy - os).max(0.0)
  let win_end = (sy + vp + os).min(total_height)
  match self.items_in(win_start, win_end) {
    None =>
      {
        start_index: 0,
        end_index: 0,
        top_spacer: 0.0,
        bottom_spacer: total_height,
        total_height,
      }
    Some((first, last)) => {
      let fw = self.fenwick
      // Proved bounds (`runtime_window_clamp`): `0 <= start <= end <= count`.
      let win = @FabricKernel.runtime_window_clamp(first, last + 1, self.count)
      let end_index = win.end
      let top_spacer = (self.item_offset(win.start) - self.padding_start).max(
        0.0,
      )
      let last_row = last / fw.cols
      let rendered_bottom = self.padding_start +
        fw.row_fenwick.prefix(last_row) +
        fw.row_extents[last_row]
      let bottom_spacer = (total_height - self.padding_end - rendered_bottom).max(
        0.0,
      )
      {
        start_index: first,
        end_index,
        top_spacer,
        bottom_spacer,
        total_height,
      }
    }
  }
}

///|
/// Compute the clamped scroll offset required to align `index` within
/// `viewport_extent` according to `align` (`Start | Center | End | Auto`) and
/// optional pixel `view_offset` in O(log N).
pub fn VirtualListState::scroll_offset_for_index(
  self : VirtualListState,
  index : Int32,
  viewport_extent : Double,
  align~ : VirtualAlign = Start,
  current_offset~ : Double = 0.0,
  view_offset~ : Double = 0.0,
) -> Double {
  self.ensure_fenwick()
  if self.count == 0 {
    return 0.0
  }
  let fw = self.fenwick
  let idx = index.clamp(min=0, max=self.count - 1)
  let row = idx / fw.cols
  let item_start = self.padding_start + fw.row_fenwick.prefix(row)
  let item_size = fw.row_extents[row]
  let vp = if viewport_extent > 0.0 { viewport_extent } else { 0.0 }
  let max_off = (self.content_len() - vp).max(0.0)
  let raw = match align {
    Start => item_start - view_offset
    Center => item_start + item_size * 0.5 - vp * 0.5 - view_offset
    End => item_start + item_size - vp - view_offset
    Auto => {
      let item_end = item_start + item_size
      if item_start < current_offset {
        item_start - view_offset
      } else if item_end > current_offset + vp {
        item_end - vp - view_offset
      } else {
        current_offset
      }
    }
  }
  raw.clamp(min=0.0, max=max_off)
}

///|
/// Return the leading visible anchor `(item_index, offset_within_item)` at
/// `scroll_offset` in O(log N), for `maintainVisibleContentPosition` across splices.
pub fn VirtualListState::anchor_at(
  self : VirtualListState,
  scroll_offset : Double,
) -> (Int32, Double)? {
  self.ensure_fenwick()
  let fw = self.fenwick
  let rc = fw.row_fenwick.length()
  if self.count == 0 || rc == 0 {
    return None
  }
  let rel = (scroll_offset - self.padding_start).max(0.0)
  let row = fw.row_fenwick.find(rel).min(rc - 1)
  let item_idx = row * fw.cols
  let item_start = self.padding_start + fw.row_fenwick.prefix(row)
  Some((item_idx, (scroll_offset - item_start).max(0.0)))
}

///|
/// Restore a saved anchor `(anchor_index, offset_within_item)` after item
/// insertions/removals, returning the clamped target scroll offset in O(log N).
pub fn VirtualListState::restore_anchor(
  self : VirtualListState,
  anchor_index : Int32,
  offset_within_item : Double,
  viewport_extent~ : Double = 0.0,
) -> Double {
  if self.count == 0 {
    return 0.0
  }
  let idx = anchor_index.clamp(min=0, max=self.count - 1)
  let desired = (self.item_offset(idx) + offset_within_item).max(0.0)
  let max_off = (self.content_len() - viewport_extent.max(0.0)).max(0.0)
  if viewport_extent > 0.0 {
    desired.min(max_off)
  } else {
    desired
  }
}

///|
/// Stateless O(log N) Fenwick virtual-window helper over an explicit `sizes`
/// slice with optional inter-item `gap` and `overscan`.
pub fn compute_virtual_window(
  sizes : ArrayView[Double],
  scroll_offset~ : Double,
  viewport_extent~ : Double,
  overscan~ : Double = 200.0,
  gap~ : Double = 0.0,
) -> VirtualWindow {
  let n = sizes.length()
  if n == 0 {
    return {
      start_index: 0,
      end_index: 0,
      top_spacer: 0.0,
      bottom_spacer: 0.0,
      total_height: 0.0,
    }
  }
  let g = if gap > 0.0 { gap } else { 0.0 }
  let entries : Array[Double] = Array(capacity=n)
  for i in 0..<n {
    let h = sizes[i].max(0.0)
    entries.push(if i + 1 < n { h + g } else { h })
  }
  let fw = @TaffyVirtual.Fenwick::from_sizes(entries)
  let total_height = fw.total()
  let sy = if scroll_offset < 0.0 { 0.0 } else { scroll_offset }
  let vh = if viewport_extent < 0.0 { 0.0 } else { viewport_extent }
  let os = if overscan < 0.0 { 0.0 } else { overscan }
  let win_start = (sy - os).max(0.0)
  let win_end = (sy + vh + os).min(total_height)
  let raw_start = fw.find(win_start)
  let start_index = raw_start.clamp(min=0, max=n)
  let raw_end = fw.find(win_end)
  let end_clamped = if raw_end >= n {
    n
  } else if fw.prefix(raw_end) < win_end {
    raw_end + 1
  } else {
    raw_end
  }
  // Proved bounds (`runtime_window_clamp`): `0 <= start <= end <= n`.
  let win = @FabricKernel.runtime_window_clamp(start_index, end_clamped, n)
  let start_index = win.start
  let end_index = win.end
  let top_spacer = fw.prefix(start_index)
  let bottom_spacer = (total_height - fw.prefix(end_index)).max(0.0)
  { start_index, end_index, top_spacer, bottom_spacer, total_height, }
}
