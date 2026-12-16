/// - **Overlay**: c-procedural — Virtualized list mutations (count, estimated size, measurements, splices, sticky/kept indices, and scroll anchoring).

///|
/// Count / style / measure / splice / anchor updates for [`ListState`].

///|
pub fn ListState::set_count(self : ListState, count : UInt32) -> Unit {
  if count == self.count {
    return
  }
  let old_count = self.count
  self.count = count
  self.items_changed = true
  self.sizes.resize(count.reinterpret_as_int(), @double.not_a_number)
  if count < old_count {
    let nslots = self.slots.length()
    for slot_i = 0; slot_i < nslots; slot_i = slot_i + 1 {
      let s = self.slots[slot_i]
      match s.index {
        Some(idx) if idx >= count => self.unbind(slot_i.reinterpret_as_uint())
        _ => ()
      }
      if count == 0U {
        s.requested = None
        s.rendered = None
      } else {
        let stale_req = match s.requested {
          Some(r) => r >= count
          None => false
        }
        let stale_ren = match s.rendered {
          Some(r) => r >= count
          None => false
        }
        if stale_req || stale_ren {
          s.requested = None
          s.rendered = None
        }
      }
    }
    self.kept.retain(fn(i) { i < count })
    if !self.moved.is_empty() {
      self.moved.retain(fn(m) { m.1 < count })
    }
  }
  self.rebuild_offsets()
  match self.load_more_at {
    Some(c) => if c != count { self.load_more_at = None }
    None => ()
  }
}

///|
/// `ListState::set_estimated` layout helper.
pub fn ListState::set_estimated(self : ListState, estimated : Double) -> Unit {
  if estimated > 0.0 && estimated != self.estimated {
    self.estimated = estimated
    self.rebuild_offsets()
  }
}

///|
/// `ListState::set_columns` layout helper.
pub fn ListState::set_columns(self : ListState, columns : UInt32) -> Unit {
  let columns = columns.max(1U)
  if columns != self.columns {
    self.columns = columns
    for i = 0; i < self.sizes.length(); i = i + 1 {
      self.sizes[i] = @double.not_a_number
    }
    self.cells_cross = @double.not_a_number
    self.rebuild_offsets()
  }
}

///|
/// `ListState::set_content` layout helper.
pub fn ListState::set_content(
  self : ListState,
  content : ListContentStyle,
) -> Unit {
  self.content_style = content
  self.apply_content()
}

///|
/// `ListState::set_class_content` layout helper.
pub fn ListState::set_class_content(
  self : ListState,
  content : ListContentStyle,
) -> Unit {
  self.content_class = content
  self.apply_content()
}

///|
fn ListState::apply_content(self : ListState) -> Unit {
  let content = if self.content_style != ListContentStyle::default() {
    self.content_style
  } else {
    self.content_class
  }
  if content != self.content {
    let (old_start, old_end) = self.cross_padding()
    let old_gap = self.cross_gap()
    let p = content.padding
    let (new_start, new_end) = if self.horizontal {
      (p.top, p.bottom)
    } else {
      (p.left, p.right)
    }
    let new_gap = if self.horizontal {
      content.row_gap
    } else {
      content.column_gap
    }
    let cross_changed = old_start != new_start ||
      old_end != new_end ||
      old_gap != new_gap
    self.content = content
    if cross_changed {
      self.cells_cross = @double.not_a_number
    }
    self.rebuild_offsets()
  }
}

///|
/// `ListState::set_horizontal` layout helper.
pub fn ListState::set_horizontal(self : ListState, horizontal : Bool) -> Unit {
  if horizontal != self.horizontal {
    self.horizontal = horizontal
    for i = 0; i < self.sizes.length(); i = i + 1 {
      self.sizes[i] = @double.not_a_number
    }
    self.rebuild_offsets()
  }
}

///|
/// `ListState::set_mirrored` layout helper.
pub fn ListState::set_mirrored(self : ListState, mirrored : Bool) -> Unit {
  if mirrored != self.mirrored {
    self.mirrored = mirrored
    let p = self.content.padding
    if self.horizontal && p.left != p.right {
      self.rebuild_offsets()
    }
  }
}

///|
/// `ListState::set_inverted` layout helper.
pub fn ListState::set_inverted(self : ListState, inverted : Bool) -> Unit {
  if self.parent {
    if inverted {
      self.ignored = self.ignored | LIST_IGNORED_INVERTED
    }
    return
  }
  if inverted != self.inverted {
    self.inverted = inverted
    self.anchored_end = @double.not_a_number
    self.dirty = true
  }
}

///|
/// `ListState::set_follow_end` layout helper.
pub fn ListState::set_follow_end(self : ListState, threshold : Double?) -> Unit {
  if self.parent {
    match threshold {
      Some(_) => self.ignored = self.ignored | LIST_IGNORED_FOLLOW_END
      None => ()
    }
    return
  }
  if threshold != self.follow_end {
    self.follow_end = threshold
    self.anchored_end = match threshold {
      Some(_) if self.viewport > 0.0 =>
        (self.content_len() - self.viewport).max(0.0)
      _ => @double.not_a_number
    }
    self.dirty = true
  }
}

///|
/// Set item indices that must remain mounted even when outside the overscan window.
pub fn ListState::set_kept(self : ListState, items : ArrayView[UInt32]) -> Unit {
  let next = items.to_owned()
  next.sort()
  next.dedup()
  if next != self.kept {
    self.kept = next
    self.dirty = true
  }
}

///|
/// Set item indices that behave as sticky headers along the scroll axis.
pub fn ListState::set_sticky(
  self : ListState,
  sticky : ArrayView[UInt32],
) -> Unit {
  let next = sticky.to_owned()
  next.sort()
  next.dedup()
  if next != self.sticky {
    self.sticky = next
    self.dirty = true
  }
}

///|
/// `ListState::set_sticky_node` layout helper.
pub fn ListState::set_sticky_node(self : ListState, node : Int32?) -> Unit {
  if node != self.sticky_node {
    self.sticky_node = node
    self.dirty = true
  }
}

///|
/// `ListState::set_sticky_offset` layout helper.
pub fn ListState::set_sticky_offset(self : ListState, offset : Double) -> Unit {
  let offset = if offset.is_nan() || offset.is_inf() { 0.0 } else { offset }
  if offset != self.sticky_offset {
    self.sticky_offset = offset
    self.dirty = true
  }
}

///|
fn ListState::keeps_visible_rows(self : ListState) -> Bool {
  !self.inverted ||
  (
    self.loads_at_start &&
    !self.anchored_end.is_nan() &&
    self.natural_offset() > LIST_PIN_SLACK
  )
}

///|
fn list_shift_index(
  i : UInt32,
  at : UInt32,
  removed : UInt32,
  inserted : UInt32,
) -> UInt32? {
  if i < at {
    Some(i)
  } else if i >= at + removed {
    Some(i - removed + inserted)
  } else {
    None
  }
}

///|
/// Replace `removed` items at `at` with `inserted` new ones.
pub fn ListState::splice(
  self : ListState,
  at : UInt32,
  removed : UInt32,
  inserted : UInt32,
) -> Unit {
  let at = at.min(self.count)
  let removed = removed.min(self.count - at)
  if removed == 0U && inserted == 0U {
    return
  }
  self.items_changed = true
  self.pin = None
  let can_anchor = self.count > 0U &&
    self.viewport > 0.0 &&
    self.keeps_visible_rows() &&
    (!self.parent || self.offset > 0.0)
  let mut anchor_index : UInt32? = None
  let mut anchor_from_top = 0.0
  if can_anchor {
    let top = self.natural_offset()
    let body = self.body_offset()
    let row = self.rows.find((top - body).max(0.0)).reinterpret_as_uint()
    let index = (row * self.columns).min(self.count - 1U)
    anchor_index = Some(index)
    anchor_from_top = self.item_at(index) - top
  }
  let natural_before = self.natural_offset()
  // Rebuild sizes: keep before `at`, insert NaNs, keep after removed.
  let start_i = at.reinterpret_as_int()
  let end_i = (at + removed).reinterpret_as_int()
  let next_count = self.count - removed + inserted
  let new_sizes : Array[Double] = Array(
    capacity=next_count.reinterpret_as_int(),
  )
  for i = 0; i < start_i; i = i + 1 {
    new_sizes.push(self.sizes[i])
  }
  for _ in 0..<inserted.reinterpret_as_int() {
    new_sizes.push(@double.not_a_number)
  }
  for i = end_i; i < self.sizes.length(); i = i + 1 {
    new_sizes.push(self.sizes[i])
  }
  self.sizes = new_sizes
  self.count = next_count
  let new_kept : Array[UInt32] = Array(capacity=self.kept.length())
  for i in self.kept {
    match list_shift_index(i, at, removed, inserted) {
      None => ()
      Some(n) => new_kept.push(n)
    }
  }
  self.kept = new_kept
  self.by_index.clear()
  let mut slot_i = 0
  let nslots = self.slots.length()
  while slot_i < nslots {
    let s = self.slots[slot_i]
    let slot_u = slot_i.reinterpret_as_uint()
    match s.index {
      None => ()
      Some(old) =>
        match list_shift_index(old, at, removed, inserted) {
          None => {
            s.index = None
            self.free.push(slot_u)
            s.rendered = None
            s.requested = None
          }
          Some(new) => {
            s.index = Some(new)
            match s.rendered {
              None => ()
              Some(r) => s.rendered = list_shift_index(r, at, removed, inserted)
            }
            match s.requested {
              None => ()
              Some(r) =>
                match list_shift_index(r, at, removed, inserted) {
                  Some(n) => {
                    s.requested = Some(n)
                    if n != r {
                      self.moved.push((slot_u, n))
                    }
                  }
                  None => {
                    s.requested = None
                    s.rendered = None
                  }
                }
            }
            self.by_index.set(new, slot_u)
          }
        }
    }
    slot_i = slot_i + 1
  }
  self.free.sort()
  self.free.dedup()
  self.rebuild_offsets()
  match self.load_more_at {
    Some(_) => self.load_more_at = None
    None => ()
  }
  match anchor_index {
    None => ()
    Some(index) =>
      if index >= at + removed {
        let moved_to = index - removed + inserted
        if self.inverted {
          let delta = (self.item_at(moved_to) - anchor_from_top).max(0.0) -
            natural_before
          self.offset = self.offset - delta
          self.splice_anchor = self.splice_anchor - delta
        } else {
          let delta = self.item_at(moved_to) -
            anchor_from_top -
            self.natural_offset()
          self.offset = self.offset + delta
          self.splice_anchor = self.splice_anchor + delta
        }
      }
  }
}

///|
fn ListState::before_viewport_changed(
  self : ListState,
  keep : Bool,
  delta : Double,
  natural : Double,
) -> Double {
  match (keep, self.inverted) {
    (false, _) => 0.0
    (true, false) => delta
    (true, true) => -delta.max(-natural)
  }
}

///|
/// Record a measured main-axis size for item `i`.
/// Measured `0.0` is strictly distinguished from unmeasured (`NaN`) and is never
/// overwritten by `estimated`; non-finite inputs are ignored and negative values
/// clamp to `0.0`.
pub fn ListState::measured(
  self : ListState,
  i : UInt32,
  size : Double,
) -> Double {
  if size.is_nan() || size.is_inf() {
    return 0.0
  }
  let size = if size < 0.0 { 0.0 } else { size }
  let idx = i.reinterpret_as_int()
  if idx < 0 || idx >= self.sizes.length() || self.sizes[idx] == size {
    return 0.0
  }
  let row = self.row_of(i)
  let before = self.row_size(row)
  let row_start = self.item_at(i)
  let natural = self.natural_offset()
  let above_viewport = row_start < natural && row_start + before <= natural
  let keep = above_viewport && self.keeps_visible_rows()
  self.sizes[idx] = size
  let delta = self.row_size(row) - before
  if delta != 0.0 {
    self.rows.add(row.reinterpret_as_int(), delta)
  }
  self.dirty = true
  self.before_viewport_changed(keep, delta, natural)
}

///|
/// `ListState::measured_extra` layout helper.
pub fn ListState::measured_extra(
  self : ListState,
  kind : ListExtraKind,
  size : Double,
) -> Double {
  let blocks = self.blocks()
  let natural = self.natural_offset()
  let keeps = self.keeps_visible_rows()
  let ki = kind.index()
  let extra = self.extras[ki]
  if extra.size == size {
    return 0.0
  }
  let delta = size - extra.size
  extra.size = size
  self.rows_changed()
  let at = match kind {
    ListExtraKindHeader => blocks.header
    ListExtraKindFooter => blocks.footer
    ListExtraKindEmpty => blocks.body
  }
  let old_end = at + size - delta
  let keep = keeps && at < natural && old_end <= natural
  self.before_viewport_changed(keep, delta, natural)
}

///|
/// `ListState::anchor_end` layout helper.
pub fn ListState::anchor_end(self : ListState) -> Double {
  if self.viewport <= 0.0 {
    return 0.0
  }
  let end = (self.content_len() - self.viewport).max(0.0)
  if !self.inverted {
    match self.follow_end {
      None => return 0.0
      Some(threshold) => {
        let was = self.anchored_end
        self.anchored_end = end
        if was.is_nan() || end <= was || was - self.offset > threshold {
          return 0.0
        }
        let delta = end - self.offset
        self.offset = end
        return delta
      }
    }
  }
  let delta = if self.anchored_end.is_nan() {
    end - self.offset
  } else {
    end - self.anchored_end
  }
  self.anchored_end = end
  self.offset = self.offset + delta
  delta
}

///|
/// `ListState::jump` layout helper.
pub fn ListState::jump(self : ListState, offset : Double) -> Unit {
  self.offset = offset
  if self.inverted {
    self.anchored_end = (self.content_len() - self.viewport).max(0.0)
  }
  self.dirty = true
}

///|
/// `ListState::offset_for_index` layout helper.
pub fn ListState::offset_for_index(
  self : ListState,
  index : UInt32,
  view_position : Double,
  view_offset : Double,
) -> Double {
  let index = if self.count == 0U { 0U } else { index.min(self.count - 1U) }
  let size = self.row_size(self.row_of(index))
  let at = self.to_content(self.item_at(index), size)
  let free = self.viewport - size
  let offset = if self.inverted {
    at - (1.0 - view_position) * free + view_offset
  } else {
    at - view_position * free - view_offset
  }
  let (min, max) = self.offset_limits()
  offset.clamp(min~, max~)
}

///|
/// `ListState::end_offset` layout helper.
pub fn ListState::end_offset(self : ListState) -> Double {
  if self.inverted {
    0.0
  } else if self.parent {
    let (min, max) = (self.limits_min, self.limits_max)
    (self.content_len() - self.viewport).clamp(min~, max~)
  } else {
    (self.content_len() - self.viewport).max(0.0)
  }
}
