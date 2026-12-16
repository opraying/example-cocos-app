///|
/// Per-frame scroll stepping, virtualized list window synchronization, and item measurement.

///|
/// Report measured item height/width; returns anchor delta for items above viewport
/// and preserves `follow_tail` when pinned to bottom.
pub fn ScrollAndVirtualList::measure_list_item(
  self : ScrollAndVirtualList,
  list_id : Int32,
  index : Int32,
  actual_extent : Double,
  now_ms : Double,
) -> Double {
  match (self.lists.get(list_id), self.scrolls.get(list_id)) {
    (Some(list), Some(s)) if index >= 0 && index < list.count => {
      let old_offset = list.item_offset(index)
      let delta = list.set_item_size(index, actual_extent)
      let total = list.content_len()
      if list.horizontal {
        s.content_w = total
      } else {
        s.content_h = total
      }
      s.dirty = true
      let cur = s.main_offset()
      let anchor_delta = if list.following_tail {
        let target = s.main_max()
        self.scroll_follow(list_id, target, now_ms)
        target - cur
      } else if old_offset < cur && delta != 0.0 {
        let shifted = (cur + delta).clamp(min=0.0, max=s.main_max())
        self.scroll_follow(list_id, shifted, now_ms)
        shifted - cur
      } else {
        0.0
      }
      anchor_delta
    }
    _ => 0.0
  }
}

///|
/// Append `added_count` items to list; automatically pins to tail if `following_tail`.
pub fn ScrollAndVirtualList::append_list_items(
  self : ScrollAndVirtualList,
  list_id : Int32,
  added_count : Int32,
  now_ms : Double,
) -> Unit {
  if added_count <= 0 {
    return
  }
  match (self.lists.get(list_id), self.scrolls.get(list_id)) {
    (Some(list), Some(s)) => {
      list.append_items(added_count)
      let total = list.content_len()
      if list.horizontal {
        s.content_w = total
      } else {
        s.content_h = total
      }
      s.dirty = true
      if list.following_tail {
        let target = s.main_max()
        let animating = s.phase is AnimateTo(..)
        if animating {
          self.scroll_follow(list_id, target, now_ms)
        } else if list.horizontal {
          s.move_to(target, s.y, s.zoom, now_ms)
        } else {
          s.move_to(s.x, target, s.zoom, now_ms)
        }
      }
    }
    _ => ()
  }
}

///|
fn ScrollAndVirtualList::scroll_follow(
  self : ScrollAndVirtualList,
  id : Int32,
  target_main : Double,
  now_ms : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      let animating = s.phase is AnimateTo(..)
      if s.horizontal {
        self.scroll_to(id, target_main, s.y, animating, now_ms)
      } else {
        self.scroll_to(id, s.x, target_main, animating, now_ms)
      }
    }
  }
}

///|
fn ScrollAndVirtualList::list_needs_sync(
  self : ScrollAndVirtualList,
  id : Int32,
  s : ScrollViewState,
) -> Bool {
  match self.lists.get(id) {
    None => false
    Some(list) => {
      let vp = s.main_viewport()
      if list.count == 0 || vp <= 0.0 {
        return false
      }
      let fw = list.fenwick
      let cross = if list.horizontal { s.viewport_h } else { s.viewport_w }
      fw.window_dirty ||
      fw.last_synced_offset != s.main_offset() ||
      fw.last_synced_vp != vp ||
      fw.last_synced_cross != cross
    }
  }
}

///|
fn[D : ToolkitDriver] ScrollAndVirtualList::sync_list_window(
  self : ScrollAndVirtualList,
  list_id : Int32,
  s : ScrollViewState,
  driver : D,
) -> Unit {
  let list = match self.lists.get(list_id) {
    Some(l) => l
    None => return
  }
  let vp = s.main_viewport()
  if list.count == 0 || vp <= 0.0 {
    return
  }
  let offset = s.main_offset()
  let overscan = vp * LIST_OVERSCAN_FACTOR
  let range = list.items_in(offset - overscan, offset + vp + overscan)
  let active_sticky = list.active_sticky_index(offset)

  let wanted = fn(idx : Int32) -> Bool {
    let in_win = match range {
      Some((f, l)) => idx >= f && idx <= l
      None => false
    }
    let is_sticky = active_sticky == Some(idx)
    in_win || is_sticky
  }

  let emit_cache = list.fenwick.slot_emit
  while emit_cache.length() < list.slots.length() {
    let sc = list.slots[emit_cache.length()]
    emit_cache.push({
      cell_id: sc.cell_id,
      valid: false,
      x: 0.0,
      y: 0.0,
      w: 0.0,
      h: 0.0,
      tx: 0.0,
      ty: 0.0,
      pinned: false,
      hidden: false,
    })
  }

  for i in 0..<list.slots.length() {
    match list.slots[i].index {
      Some(idx) if !wanted(idx) =>
        match list.unbind_slot(i) {
          Some(spare_cell) => {
            driver.patch_node_props(spare_cell, {
              ..ViewPropsPatch::empty(),
              hidden: Some(true),
            })
            let c = emit_cache[i]
            c.valid = false
            c.hidden = true
          }
          None => ()
        }
      _ => ()
    }
  }

  let new_binds : Array[(Int32, Int32)] = []
  match range {
    None => ()
    Some((first, last)) =>
      for idx in first..<=last {
        match list.bind_index(idx) {
          Some((slot_id, _cell_id)) => new_binds.push((slot_id, idx))
          None => ()
        }
      }
  }
  match active_sticky {
    Some(st_idx) =>
      match list.bind_index(st_idx) {
        Some((slot_id, _cell_id)) => new_binds.push((slot_id, st_idx))
        None => ()
      }
    None => ()
  }
  if new_binds.length() > 0 {
    self.pending_events.push(ListBinds(list_id~, pairs=new_binds))
  }

  let sticky_ranges = list.compute_sticky_ranges(offset)
  list.active_sticky = sticky_ranges
  let cross_len = if list.horizontal { s.viewport_h } else { s.viewport_w }

  while emit_cache.length() < list.slots.length() {
    let sc = list.slots[emit_cache.length()]
    emit_cache.push({
      cell_id: sc.cell_id,
      valid: false,
      x: 0.0,
      y: 0.0,
      w: 0.0,
      h: 0.0,
      tx: 0.0,
      ty: 0.0,
      pinned: false,
      hidden: false,
    })
  }

  for i, slot in list.slots {
    match slot.index {
      None => ()
      Some(idx) => {
        let base_main = list.item_offset(idx)
        let ext_main = list.item_extent(idx)
        let mut pin_delta = 0.0
        let mut is_pinned = false
        for sr in sticky_ranges {
          if sr.index == idx {
            pin_delta = (offset - sr.start).clamp(
              min=0.0,
              max=(sr.end - sr.start).max(0.0),
            )
            is_pinned = true
            break
          }
        }
        let fx = if list.horizontal { base_main } else { 0.0 }
        let fy = if list.horizontal { 0.0 } else { base_main }
        let fw = if list.horizontal { ext_main } else { cross_len }
        let fh = if list.horizontal { cross_len } else { ext_main }
        let tx = if list.horizontal { pin_delta } else { 0.0 }
        let ty = if list.horizontal { 0.0 } else { pin_delta }
        let c = emit_cache[i]
        let same_cell = c.cell_id == slot.cell_id
        if !same_cell || !c.valid || c.hidden {
          driver.patch_node_props(slot.cell_id, {
            ..ViewPropsPatch::empty(),
            hidden: Some(false),
          })
        }
        if !same_cell ||
          !c.valid ||
          c.x != fx ||
          c.y != fy ||
          c.w != fw ||
          c.h != fh ||
          c.tx != tx ||
          c.ty != ty {
          let frame = Rect::new(x=fx, y=fy, w=fw, h=fh)
          let tr = Transform2D::translate(tx, ty)
          driver.apply_layout_and_transform(slot.cell_id, frame, tr, 1.0)
          self.layout_commits.push((slot.cell_id, frame, tr, 1.0))
        }
        if !same_cell || !c.valid || c.pinned != is_pinned {
          driver.apply_nav_layer(
            SetZOrder(id=slot.cell_id, z_index=if is_pinned { 100 } else { 0 }),
          )
        }
        if same_cell {
          c.valid = true
          c.x = fx
          c.y = fy
          c.w = fw
          c.h = fh
          c.tx = tx
          c.ty = ty
          c.pinned = is_pinned
          c.hidden = false
        } else {
          emit_cache[i] = {
            cell_id: slot.cell_id,
            valid: true,
            x: fx,
            y: fy,
            w: fw,
            h: fh,
            tx,
            ty,
            pinned: is_pinned,
            hidden: false,
          }
        }
      }
    }
  }

  list.fenwick.last_synced_offset = offset
  list.fenwick.last_synced_vp = vp
  list.fenwick.last_synced_cross = cross_len
  list.fenwick.window_dirty = false

  let total = list.content_len()
  if offset + vp >= total - vp * 0.5 &&
    list.load_more_sent_at != Some(list.count) {
    list.load_more_sent_at = Some(list.count)
    self.pending_events.push(ListLoadMore(list_id~, at_start=false))
  }
}

///|
/// Step all live scroll views (momentum fling, bounce/ease animations, wheel
/// idle, indicator fade) and sync virtualized list windows/sticky headers.
pub fn[D : ToolkitDriver] ScrollAndVirtualList::tick_scrolls(
  self : ScrollAndVirtualList,
  now_ms : Double,
  driver : D,
) -> Bool {
  let mut any_work = false
  for id, s in self.scrolls {
    if s.wants_frames() || self.list_needs_sync(id, s) {
      any_work = true
      break
    }
  }
  if !any_work {
    return false
  }
  let ids : Array[Int32] = []
  for id, s in self.scrolls {
    if s.wants_frames() || self.list_needs_sync(id, s) {
      ids.push(id)
    }
  }
  if ids.length() > 1 {
    ids.sort()
  }
  for id in ids {
    let s = match self.scrolls.get(id) {
      Some(v) => v
      None => continue
    }
    match s.phase {
      Fling(vx~, vy~, last_ms~, rate~) => {
        let dt = (now_ms - last_ms).max(0.0)
        if dt > 0.0 {
          let (dx, nvx) = scroll_glide_step(vx, rate, dt)
          let (dy, nvy) = scroll_glide_step(vy, rate, dt)
          let next_x = (s.x + dx).clamp(min=0.0, max=s.max_x())
          let next_y = (s.y + dy).clamp(min=0.0, max=s.max_y())
          let hit_edge_x = s.horizontal &&
            (s.x + dx <= 0.0 || s.x + dx >= s.max_x())
          let hit_edge_y = !s.horizontal &&
            (s.y + dy <= 0.0 || s.y + dy >= s.max_y())
          s.move_to(next_x, next_y, s.zoom, now_ms)
          let speed = if s.horizontal { nvx.abs() } else { nvy.abs() }
          if speed < SCROLL_FLING_STOP_VEL || hit_edge_x || hit_edge_y {
            s.phase = Idle
            self.pending_events.push(ScrollMomentumEnd(id=s.id, x=s.x, y=s.y))
            self.pending_events.push(ScrollEnd(id=s.id, x=s.x, y=s.y))
          } else {
            s.phase = Fling(vx=nvx, vy=nvy, last_ms=now_ms, rate~)
          }
          self.update_follow_flag(s)
        }
      }
      AnimateTo(
        from_x~,
        from_y~,
        from_zoom~,
        to_x~,
        to_y~,
        to_zoom~,
        start_ms~,
        duration_ms~,
        from_momentum~,
        emit_end~,
      ) => {
        let t = if duration_ms > 0.0 {
          (now_ms - start_ms) / duration_ms
        } else {
          1.0
        }
        if t >= 1.0 {
          s.phase = Idle
          let (cx, cy) = scroll_zoom_clamp_offset(
            to_x,
            to_y,
            s.content_w,
            s.content_h,
            s.viewport_w,
            s.viewport_h,
            to_zoom,
          )
          s.move_to(cx, cy, to_zoom, now_ms)
          if from_momentum {
            self.pending_events.push(ScrollMomentumEnd(id=s.id, x=s.x, y=s.y))
          }
          if emit_end {
            self.pending_events.push(ScrollEnd(id=s.id, x=s.x, y=s.y))
          }
          self.update_follow_flag(s)
        } else {
          let e = scroll_ease_out(t)
          s.move_to(
            from_x + (to_x - from_x) * e,
            from_y + (to_y - from_y) * e,
            from_zoom + (to_zoom - from_zoom) * e,
            now_ms,
          )
        }
      }
      Wheel(last_ms~) =>
        if now_ms - last_ms > SCROLL_WHEEL_IDLE_MS {
          s.phase = Idle
          self.pending_events.push(ScrollEnd(id=s.id, x=s.x, y=s.y))
        }
      Idle => {
        let max_off = s.main_max()
        if s.main_offset() > max_off + 0.5 {
          if s.horizontal {
            s.move_to(max_off, s.y, s.zoom, now_ms)
          } else {
            s.move_to(s.x, max_off, s.zoom, now_ms)
          }
        }
      }
      Drag(..) => ()
    }
    if s.indicator_alpha > 0.0 && !(s.phase is Drag(..)) {
      let next_a = scroll_indicator_alpha(now_ms - s.last_shown_ms)
      if next_a != s.indicator_alpha {
        s.indicator_alpha = next_a
        s.dirty = true
      }
    }
    if s.dirty {
      s.dirty = false
      driver.set_scroll_state(
        s.id,
        s.x,
        s.y,
        s.zoom,
        s.content_w,
        s.content_h,
        s.indicator_alpha,
        s.indicator && s.indicator_alpha > 0.0,
      )
      if s.x != s.last_reported_x || s.y != s.last_reported_y {
        s.last_reported_x = s.x
        s.last_reported_y = s.y
        self.pending_events.push(ScrollOffset(id=s.id, x=s.x, y=s.y))
      }
    }
    if self.list_needs_sync(id, s) {
      self.sync_list_window(id, s, driver)
    }
  }
  self.wants_frames()
}

///|
/// Return `true` if any scroll view requires another display frame tick.
pub fn ScrollAndVirtualList::wants_frames(self : ScrollAndVirtualList) -> Bool {
  for _, s in self.scrolls {
    if s.wants_frames() {
      return true
    }
  }
  false
}

///|
/// Drain pending scroll and virtual-list `GuestEvent`s.
pub fn ScrollAndVirtualList::take_events(
  self : ScrollAndVirtualList,
) -> Array[GuestEvent] {
  let out = self.pending_events
  self.pending_events = []
  out
}
