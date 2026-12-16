/// - **Overlay**: c-procedural — Virtualized list visible windowing, overscan slot recycling, paced binds, sticky pins, and viewability tracking.

///|
/// Cell recycling, visible + overscan render window, sticky headers, paced binds,
/// and viewability tracking for [`ListState`].

///|
pub fn ListState::add_slot_cell(
  self : ListState,
  slot : ListCellSlot,
  cell : UInt32,
) -> Unit {
  match slot {
    ListCellSlotHeader => {
      self.set_extra(ListExtraKindHeader, cell)
      return
    }
    ListCellSlotFooter => {
      self.set_extra(ListExtraKindFooter, cell)
      return
    }
    ListCellSlotEmpty => {
      self.set_extra(ListExtraKindEmpty, cell)
      return
    }
    ListCellSlotItem(s) => {
      let si = s.reinterpret_as_int()
      if si >= self.slots.length() {
        self.slots.resize(si + 1, ListSlot::empty())
      }
      self.slots[si].cell = cell
      self.dirty = true
    }
  }
}

///|
fn ListState::set_extra(
  self : ListState,
  kind : ListExtraKind,
  cell : UInt32,
) -> Unit {
  self.extras[kind.index()] = { cell, size: 0.0, }
  self.dirty = true
}

///|
/// `ListState::frees` layout helper.
pub fn ListState::frees(self : ListState, cell : UInt32) -> Bool {
  for s in self.slots {
    match s.index {
      None => if s.cell == cell { return true }
      Some(_) => ()
    }
  }
  false
}

///|
/// `ListState::remove_cell` layout helper.
pub fn ListState::remove_cell(self : ListState, cell : UInt32) -> Unit {
  for slot in self.slots {
    if slot.cell == cell {
      slot.cell = LIST_CELL_NONE
      slot.rendered = None
      slot.requested = None
      self.dirty = true
    }
  }
  for i = 0; i < 3; i = i + 1 {
    let extra = self.extras[i]
    if extra.cell == cell {
      self.extras[i] = ListExtra::none()
      self.dirty = true
    }
  }
}

///|
/// `ListState::rendered` layout helper.
pub fn ListState::rendered(
  self : ListState,
  cell : UInt32,
  index : UInt32,
) -> Unit {
  for slot in self.slots {
    if slot.cell == cell {
      slot.rendered = Some(index)
      self.dirty = true
      return
    }
  }
}

///|

///|
/// Inclusive item index range covering `[start, end)` in content coords.
pub fn ListState::items_in(
  self : ListState,
  start : Double,
  end : Double,
) -> (UInt32, UInt32)? {
  if self.count == 0U {
    return None
  }
  let body = self.body_offset()
  if end < body || start > body + self.items_len() {
    return None
  }
  let first_row = self.rows.find((start - body).max(0.0)).reinterpret_as_uint()
  let last_found = self.rows.find((end - body).max(0.0)).reinterpret_as_uint()
  let last_row = last_found.min(self.row_count() - 1U)
  let first = first_row * self.columns
  let last = ((last_row + 1U) * self.columns - 1U).min(self.count - 1U)
  Some((first, last))
}

///|
/// `ListState::render_window` layout helper.
pub fn ListState::render_window(self : ListState) -> (Double, Double) {
  let overscan = self.viewport * LIST_OVERSCAN
  (self.offset - overscan, self.offset + self.viewport + overscan)
}

///|
/// `ListState::sticky_enabled` layout helper.
pub fn ListState::sticky_enabled(self : ListState) -> Bool {
  self.sticky.length() > 0 && self.columns == 1U && !self.inverted
}

///|
/// `ListState::active_sticky` layout helper.
pub fn ListState::active_sticky(self : ListState) -> UInt32? {
  if !self.sticky_enabled() {
    return None
  }
  let at = self.natural_offset() + self.sticky_offset
  let mut active : UInt32? = None
  for s in self.sticky {
    if s >= self.count || self.item_at(s) > at {
      break
    }
    active = Some(s)
  }
  active
}

///|
/// `ListState::sticky_range` layout helper.
pub fn ListState::sticky_range(
  self : ListState,
  index : UInt32,
  cell : UInt32,
  size : Double,
) -> ListStickyRange {
  let start = self.item_at(index) - self.sticky_offset
  let mut next : UInt32? = None
  for s in self.sticky {
    if s > index && s < self.count {
      next = Some(s)
      break
    }
  }
  let end = match next {
    Some(n) => (self.item_at(n) - size - self.sticky_offset).max(start)
    None =>
      if self.parent {
        let end = self.blocks().total - self.main_padding().1
        (end - size - self.sticky_offset).max(start)
      } else {
        @double.infinity
      }
  }
  if self.parent {
    let at = self.outer_start
    { cell, start: at + start, end: at + end, offset: self.sticky_node, }
  } else {
    { cell, start, end, offset: self.sticky_node, }
  }
}

///|
/// Compute sticky rows' travel ranges for host scroll pinning: one range per
/// ready slot whose item is a sticky header, sorted by cell id. Returns `Some`
/// only when the set differs from `sent_sticky`; `Some([])` clears all pins.
pub fn ListState::sticky_cells(self : ListState) -> Array[ListStickyRange]? {
  let out : Array[ListStickyRange] = []
  if self.sticky_enabled() {
    for s in self.slots {
      match s.ready() {
        Some(index) =>
          if s.cell != LIST_CELL_NONE &&
            self.sticky.binary_search(index) is Ok(_) {
            out.push(self.sticky_range(index, s.cell, self.row_extent(index)))
          }
        None => ()
      }
    }
  }
  out.sort_by((a, b) => a.cell.compare(b.cell))
  if out == self.sent_sticky {
    None
  } else {
    self.sent_sticky = out
    Some(out)
  }
}

///|
fn ListState::unbind(self : ListState, slot : UInt32) -> Unit {
  let si = slot.reinterpret_as_int()
  match self.slots[si].index {
    None => ()
    Some(i) => {
      self.slots[si].index = None
      self.by_index.remove(i)
      self.free.push(slot)
    }
  }
}

///|
fn ListState::bind_index(self : ListState, i : UInt32) -> Unit {
  if self.by_index.contains(i) {
    return
  }
  let slot = match self.free.pop() {
    Some(slot) => slot
    None => {
      self.slots.push(ListSlot::empty())
      (self.slots.length() - 1).reinterpret_as_uint()
    }
  }
  self.slots[slot.reinterpret_as_int()].index = Some(i)
  self.by_index.set(i, slot)
}

///|
fn ListState::urgent_span(self : ListState, at : Double) -> (Double, Double) {
  let step = self.lead.abs()
  let ahead = if step <= self.viewport {
    (2.0 * step).min(self.viewport * LIST_OVERSCAN)
  } else {
    0.0
  }
  if self.lead > 0.0 {
    (at, at + self.viewport + ahead)
  } else {
    (at - ahead, at + self.viewport)
  }
}

///|
fn ListState::item_overlaps(
  self : ListState,
  i : UInt32,
  start : Double,
  end : Double,
) -> Bool {
  let top = self.item_at(i)
  top < end && top + self.row_size(self.row_of(i)) > start
}

///|
/// Recompute the visible + overscan window, recycle/assign cell slots, and return
/// `{ edges, binds }` (where each bind is `(slot_index, item_index)`).
pub fn ListState::update_window(self : ListState) -> ListWindowUpdate {
  let binds : Array[(UInt32, UInt32)] = []
  self.dirty = false
  for m in self.moved {
    binds.push(m)
  }
  self.moved.clear()
  if self.count == 0U || self.viewport <= 0.0 {
    let n = self.slots.length()
    for slot = 0; slot < n; slot = slot + 1 {
      self.unbind(slot.reinterpret_as_uint())
    }
    return { edges: ListEdges::default(), binds, }
  }
  let at = self.natural_offset()
  let overscan = self.viewport * LIST_OVERSCAN
  let range = self.items_in(at - overscan, at + self.viewport + overscan)
  let sticky = self.active_sticky()
  let mut before : UInt32? = None
  match sticky {
    None => ()
    Some(s) => {
      let mut prev : UInt32? = None
      for p in self.sticky {
        if p < s {
          prev = Some(p)
        }
      }
      before = prev
    }
  }
  let kept = self.kept
  self.kept = []
  fn wanted(i : UInt32) -> Bool {
    let in_range = match range {
      None => false
      Some((f, l)) => i >= f && i <= l
    }
    let is_sticky = match sticky {
      Some(s) => s == i
      None => false
    }
    let is_before = match before {
      Some(b) => b == i
      None => false
    }
    let is_kept = !kept.is_empty() && kept.binary_search(i) is Ok(_)
    in_range || is_sticky || is_before || is_kept
  }
  let nslots = self.slots.length()
  for slot = 0; slot < nslots; slot = slot + 1 {
    match self.slots[slot].index {
      None => ()
      Some(i) => if !wanted(i) { self.unbind(slot.reinterpret_as_uint()) }
    }
  }
  match range {
    None => ()
    Some((first, last)) => {
      let mut i = first
      while i <= last {
        self.bind_index(i)
        if i == last {
          break
        }
        i = i + 1U
      }
    }
  }
  match before {
    Some(s) => self.bind_index(s)
    None => ()
  }
  match sticky {
    Some(s) => self.bind_index(s)
    None => ()
  }
  let count = self.count
  for i in kept {
    if i < count {
      self.bind_index(i)
    }
  }
  let (start, end) = self.urgent_span(at)
  let new_binds : Array[(UInt32, UInt32)] = []
  let nslots2 = self.slots.length()
  for slot = 0; slot < nslots2; slot = slot + 1 {
    let s = self.slots[slot]
    match s.index {
      None => ()
      Some(i) => {
        let already = match s.requested {
          Some(r) => r == i
          None => false
        }
        if already {
          continue
        }
        let is_sticky = match sticky {
          Some(st) => st == i
          None => false
        }
        let is_before = match before {
          Some(b) => b == i
          None => false
        }
        let urgent = !self.paced ||
          is_sticky ||
          is_before ||
          (!kept.is_empty() && kept.binary_search(i) is Ok(_)) ||
          self.item_overlaps(i, start, end)
        if urgent {
          self.slots[slot].requested = Some(i)
          new_binds.push((slot.reinterpret_as_uint(), i))
        }
      }
    }
  }
  new_binds.sort_by_key(b => {
    let (_, i) = b
    i
  })
  for b in new_binds {
    binds.push(b)
  }
  self.kept = kept
  let total = self.blocks().total
  let near_end = at + self.viewport >=
    total - self.viewport * self.end_threshold
  let last_in_window = match range {
    Some((_, last)) => last == self.count - 1U
    None => false
  }
  let edges = ListEdges::default()
  if !near_end {
    self.load_more_at = None
  } else if last_in_window {
    match self.load_more_at {
      Some(c) =>
        if c != self.count {
          self.load_more_at = Some(self.count)
          edges.end = true
        }
      None => {
        self.load_more_at = Some(self.count)
        edges.end = true
      }
    }
  }
  let near_start = at <= self.viewport * self.start_threshold
  if !near_start {
    self.load_more_at_start = None
  } else if self.moved_by_scroll {
    match self.load_more_at_start {
      Some(c) =>
        if c != self.count {
          self.load_more_at_start = Some(self.count)
          edges.start = true
        }
      None => {
        self.load_more_at_start = Some(self.count)
        edges.start = true
      }
    }
  }
  { edges, binds, }
}

///|
/// `ListState::has_paced` layout helper.
pub fn ListState::has_paced(self : ListState) -> Bool {
  for s in self.slots {
    match s.index {
      None => ()
      Some(i) => {
        let same = match s.requested {
          Some(r) => r == i
          None => false
        }
        if !same {
          return true
        }
      }
    }
  }
  false
}

///|
fn ListState::nearest_waiting(self : ListState) -> (UInt32, UInt32)? {
  let at = self.natural_offset()
  let top = at
  let bottom = at + self.viewport
  let forward = self.lead >= 0.0
  let mut best_key0 = false
  let mut best_key1 = 0.0
  let mut best_slot = 0U
  let mut best_i = 0U
  let mut has = false
  let n = self.slots.length()
  for slot = 0; slot < n; slot = slot + 1 {
    let s = self.slots[slot]
    match s.index {
      None => ()
      Some(i) => {
        let same = match s.requested {
          Some(r) => r == i
          None => false
        }
        if same {
          continue
        }
        let start = self.item_at(i)
        let (distance, below) = if start >= bottom {
          (start - bottom, true)
        } else {
          let end = start + self.row_size(self.row_of(i))
          ((top - end).max(0.0), false)
        }
        let key0 = below != forward
        let key1 = distance
        // (below != forward, distance): ahead (false) before behind (true).
        let better = if !has {
          true
        } else if key0 && !best_key0 {
          false
        } else if !key0 && best_key0 {
          true
        } else {
          key1 < best_key1
        }
        if better {
          has = true
          best_key0 = key0
          best_key1 = key1
          best_slot = slot.reinterpret_as_uint()
          best_i = i
        }
      }
    }
  }
  if has {
    Some((best_slot, best_i))
  } else {
    None
  }
}

///|
/// Take up to `max` waiting paced `(slot, item_index)` binds nearest to the
/// viewport along the scroll direction.
pub fn ListState::take_paced(
  self : ListState,
  max : Int32,
) -> Array[(UInt32, UInt32)] {
  let binds : Array[(UInt32, UInt32)] = []
  let mut taken = 0
  while taken < max {
    match self.nearest_waiting() {
      None => break
      Some((slot, i)) => {
        self.slots[slot.reinterpret_as_int()].requested = Some(i)
        binds.push((slot, i))
        taken = taken + 1
      }
    }
  }
  binds
}

///|
/// `ListState::viewable_items` layout helper.
pub fn ListState::viewable_items(self : ListState) -> (UInt32, UInt32)? {
  if self.viewport <= 0.0 {
    return None
  }
  let top = self.natural_offset()
  let bottom = top + self.viewport
  match self.items_in(top, bottom) {
    None => None
    Some((first, last)) => {
      fn viewable(row : UInt32) -> Bool {
        let start = self.item_at(row * self.columns)
        let size = self.row_size(row)
        let end = start + size
        if start >= top && end <= bottom {
          return true
        }
        let pixels = (end.min(bottom) - start.max(top)).max(0.0)
        match
          (
            self.viewability.view_area_coverage_threshold,
            self.viewability.item_visible_threshold,
          ) {
          (Some(t), _) => {
            let share = pixels / self.viewport
            if t > 0.0 {
              share >= t
            } else {
              pixels > 0.0
            }
          }
          (None, Some(t)) => {
            let denom = size.max(2.220446049250313e-16)
            let share = pixels / denom
            if t > 0.0 {
              share >= t
            } else {
              pixels > 0.0
            }
          }
          (None, None) => pixels > 0.0
        }
      }
      let mut first_row = self.row_of(first)
      let mut last_row = self.row_of(last)
      while first_row <= last_row && !viewable(first_row) {
        first_row = first_row + 1U
      }
      while last_row >= first_row && !viewable(last_row) {
        if last_row == 0U {
          return None
        }
        last_row = last_row - 1U
      }
      if first_row <= last_row {
        Some(
          (
            first_row * self.columns,
            ((last_row + 1U) * self.columns - 1U).min(self.count - 1U),
          ),
        )
      } else {
        None
      }
    }
  }
}
