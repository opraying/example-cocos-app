///|
/// Virtualized list slot pool recycling, 2D grid hit-testing, and sticky-header
/// pin interval computation over `VirtualListState`'s `@TaffyVirtual.Fenwick` index.

///|
/// Register a reusable cell node `(slot, cell_id)` in this list's slot pool.
pub fn VirtualListState::add_slot(
  self : VirtualListState,
  slot : Int32,
  cell_id : Int32,
) -> Unit {
  for s in self.slots {
    if s.slot == slot {
      return
    }
  }
  self.slots.push({ slot, cell_id, index: None, rendered: None, spare: true, })
  self.free_slots.push(slot)
  self.fenwick.window_dirty = true
}

///|
fn VirtualListState::find_slot_idx(
  self : VirtualListState,
  slot : Int32,
) -> Int32? {
  for i, s in self.slots {
    if s.slot == slot {
      return Some(i)
    }
  }
  None
}

///|
fn VirtualListState::unbind_slot(
  self : VirtualListState,
  slot_arr_idx : Int32,
) -> Int32? {
  let s = self.slots[slot_arr_idx]
  match s.index {
    None => None
    Some(prev) => {
      s.index = None
      s.spare = true
      self.by_index.remove(prev)
      if !self.free_slots.contains(s.slot) {
        self.free_slots.push(s.slot)
      }
      self.fenwick.window_dirty = true
      Some(s.cell_id)
    }
  }
}

///|
fn VirtualListState::bind_index(
  self : VirtualListState,
  index : Int32,
) -> (Int32, Int32)? {
  if self.by_index.contains(index) {
    return None
  }
  let slot_id = match self.free_slots.pop() {
    Some(s) => s
    None => {
      // No free pre-registered slot; synthesize deterministic virtual slot id.
      let next_slot = self.slots.length()
      let synthetic_cell = self.list_id * 1000 + next_slot + 1
      self.slots.push({
        slot: next_slot,
        cell_id: synthetic_cell,
        index: None,
        rendered: None,
        spare: true,
      })
      next_slot
    }
  }
  match self.find_slot_idx(slot_id) {
    None => None
    Some(si) => {
      let s = self.slots[si]
      s.index = Some(index)
      s.rendered = Some(index)
      s.spare = false
      self.by_index.set(index, s.slot)
      self.fenwick.window_dirty = true
      Some((s.slot, s.cell_id))
    }
  }
}

///|
/// Hit-test the item index at `(main_offset, cross_offset)` within `cross_extent`.
pub fn VirtualListState::hit_index_at(
  self : VirtualListState,
  main_offset : Double,
  cross_offset~ : Double = 0.0,
  cross_extent~ : Double = 0.0,
) -> Int32? {
  match self.items_in(main_offset, main_offset + 1.0e-3) {
    None => None
    Some((first, last)) =>
      match self.grid {
        Some(g) => {
          let row_start = self.grid_row_start(first)
          let cols = if g.columns < 1 { 1 } else { g.columns }
          let col = if cross_extent > 0.0 && cols > 1 {
            let avail = (cross_extent - g.col_spacing * (cols - 1).to_double()).max(
              0.0,
            )
            let stride = avail / cols.to_double() + g.col_spacing
            let raw = if stride > 0.0 {
              (cross_offset / stride).floor().to_int()
            } else {
              0
            }
            if raw < 0 {
              0
            } else if raw >= cols {
              cols - 1
            } else {
              raw
            }
          } else {
            0
          }
          let cand = row_start + col
          if cand <= last {
            Some(cand)
          } else {
            Some(last)
          }
        }
        None => Some(first)
      }
  }
}

///|
/// Active sticky header index at `offset` (largest sticky index <= top of viewport).
pub fn VirtualListState::active_sticky_index(
  self : VirtualListState,
  offset : Double,
) -> Int32? {
  let mut active : Int32? = None
  for s in self.sticky_indices {
    if s < 0 || s >= self.count {
      continue
    }
    if self.item_offset(s) > offset {
      break
    }
    active = Some(s)
  }
  active
}

///|
/// Compute active `StickyRange` pin intervals at scroll `offset`.
pub fn VirtualListState::compute_sticky_ranges(
  self : VirtualListState,
  offset : Double,
) -> Array[StickyRange] {
  let out : Array[StickyRange] = []
  let active = self.active_sticky_index(offset)
  for s in self.sticky_indices {
    if s < 0 || s >= self.count {
      continue
    }
    let bound_to_cell = self.by_index.contains(s) || active == Some(s)
    if !bound_to_cell {
      continue
    }
    match self.by_index.get(s) {
      None => ()
      Some(slot_id) =>
        match self.find_slot_idx(slot_id) {
          None => ()
          Some(si) => {
            let cell_id = self.slots[si].cell_id
            let start = self.item_offset(s)
            let size = self.item_extent(s)
            let mut next_sticky : Int32? = None
            for cand in self.sticky_indices {
              if cand > s && cand < self.count {
                next_sticky = Some(cand)
                break
              }
            }
            let end = match next_sticky {
              Some(n) => (self.item_offset(n) - size).max(start)
              None => @double.infinity
            }
            out.push({ index: s, cell_id, start, end, })
          }
        }
    }
  }
  out
}

///|
/// Return currently bound `(slot, cell_id, item_index)` triples sorted by `item_index`.
pub fn VirtualListState::bound_items(
  self : VirtualListState,
) -> Array[(Int32, Int32, Int32)] {
  let out : Array[(Int32, Int32, Int32)] = []
  for s in self.slots {
    match s.index {
      Some(idx) => out.push((s.slot, s.cell_id, idx))
      None => ()
    }
  }
  out.sort_by((a, b) => a.2.compare(b.2))
  out
}

///|
/// Return the cell IDs of currently unbound spare slots.
pub fn VirtualListState::spare_cell_ids(
  self : VirtualListState,
) -> Array[Int32] {
  let out : Array[Int32] = []
  for s in self.slots {
    if s.spare {
      out.push(s.cell_id)
    }
  }
  out
}
