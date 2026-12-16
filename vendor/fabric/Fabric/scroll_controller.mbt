///|
/// Unified Scroll + VirtualList subsystem (`ScrollAndVirtualList`): registration,
/// drag/wheel/programmatic input gestures, and zoom control.

///|
/// Platform-neutral scroll inertia & virtualized list controller.
pub struct ScrollAndVirtualList {
  scrolls : Map[Int32, ScrollViewState]
  lists : Map[Int32, VirtualListState]
  scroll_styles : Map[Int32, ScrollStyleSpec]
  touch_actions : Map[Int32, TouchActionSpec]
  mut pending_events : Array[GuestEvent]
  priv layout_commits : Array[(Int32, Rect, Transform2D, Double)]
}

///|
/// Create an empty `ScrollAndVirtualList` controller.
pub fn ScrollAndVirtualList::new() -> ScrollAndVirtualList {
  {
    scrolls: Map([]),
    lists: Map([]),
    scroll_styles: Map([]),
    touch_actions: Map([]),
    pending_events: [],
    layout_commits: [],
  }
}

///|
/// Register a `ScrollViewState`.
pub fn ScrollAndVirtualList::register_scroll(
  self : ScrollAndVirtualList,
  state : ScrollViewState,
) -> Unit {
  match self.scroll_styles.get(state.id) {
    Some(st) => state.apply_scroll_style(st)
    None => ()
  }
  self.scrolls.set(state.id, state)
}

///|
/// Register a `VirtualListState` and ensure a backing `ScrollViewState` exists.
pub fn ScrollAndVirtualList::register_list(
  self : ScrollAndVirtualList,
  list : VirtualListState,
) -> Unit {
  self.lists.set(list.list_id, list)
  let cw = if list.horizontal { list.content_len() } else { 0.0 }
  let ch = if list.horizontal { 0.0 } else { list.content_len() }
  match self.scrolls.get(list.list_id) {
    Some(existing) => {
      existing.horizontal = list.horizontal
      if cw > 0.0 {
        existing.content_w = cw
      }
      if ch > 0.0 {
        existing.content_h = ch
      }
      existing.dirty = true
    }
    None => {
      let created = ScrollViewState::new(
        list.list_id,
        horizontal=list.horizontal,
        content_w=cw,
        content_h=ch,
      )
      match self.scroll_styles.get(list.list_id) {
        Some(st) => created.apply_scroll_style(st)
        None => ()
      }
      self.scrolls.set(list.list_id, created)
    }
  }
}

///|
/// Update the viewport dimensions `(w, h)` of scroll container `id`.
pub fn ScrollAndVirtualList::set_viewport(
  self : ScrollAndVirtualList,
  id : Int32,
  w : Double,
  h : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      s.viewport_w = w
      s.viewport_h = h
      if !s.horizontal && s.content_w < w {
        s.content_w = w
      }
      if s.horizontal && s.content_h < h {
        s.content_h = h
      }
      s.dirty = true
    }
  }
}

///|
/// Update the scrollable content size `(w, h)` of scroll container `id`.
pub fn ScrollAndVirtualList::set_content_size(
  self : ScrollAndVirtualList,
  id : Int32,
  w : Double,
  h : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      s.content_w = w
      s.content_h = h
      s.dirty = true
    }
  }
}

///|
/// Add a reusable cell slot to virtualized list `list_id`.
pub fn ScrollAndVirtualList::add_list_slot(
  self : ScrollAndVirtualList,
  list_id : Int32,
  slot : Int32,
  cell_id : Int32,
) -> Unit {
  match self.lists.get(list_id) {
    Some(list) => list.add_slot(slot, cell_id)
    None => ()
  }
}

///|
fn ScrollAndVirtualList::interrupt(
  self : ScrollAndVirtualList,
  s : ScrollViewState,
) -> Unit {
  let was_momentum = match s.phase {
    Fling(..) => true
    AnimateTo(from_momentum~, ..) => from_momentum
    _ => false
  }
  s.phase = Idle
  if was_momentum {
    self.pending_events.push(ScrollMomentumEnd(id=s.id, x=s.x, y=s.y))
  }
}

///|
fn ScrollAndVirtualList::update_follow_flag(
  self : ScrollAndVirtualList,
  s : ScrollViewState,
) -> Unit {
  match self.lists.get(s.id) {
    None => ()
    Some(list) =>
      match list.follow_end_threshold {
        None => list.following_tail = false
        Some(thresh) => {
          let max_off = s.main_max()
          let cur = s.main_offset()
          list.following_tail = cur + thresh >= max_off
        }
      }
  }
}

///|
/// Begin a touch/trackpad drag gesture on scroll container `id`.
pub fn ScrollAndVirtualList::drag_begin(
  self : ScrollAndVirtualList,
  id : Int32,
  now_ms : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      self.interrupt(s)
      s.phase = Drag(raw=s.main_offset(), last_ms=now_ms, vx=0.0, vy=0.0)
      s.reveal_indicator(now_ms)
      self.pending_events.push(ScrollDragStart(id=s.id, x=s.x, y=s.y))
    }
  }
}

///|
/// Advance an active drag gesture by `(dx, dy)` at `now_ms`.
pub fn ScrollAndVirtualList::drag_move(
  self : ScrollAndVirtualList,
  id : Int32,
  dx : Double,
  dy : Double,
  now_ms : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      let (eff_dx, eff_dy) = match self.touch_actions.get(id) {
        Some(ta) if ta.is_specified() && !ta.is_auto =>
          (if ta.pan_x { dx } else { 0.0 }, if ta.pan_y { dy } else { 0.0 })
        _ => (dx, dy)
      }
      let (prev_raw, prev_ms) = match s.phase {
        Drag(raw~, last_ms~, ..) => (raw, last_ms)
        _ => {
          self.drag_begin(id, now_ms)
          (s.main_offset(), now_ms)
        }
      }
      let dt = (now_ms - prev_ms).max(1.0)
      let delta_main = if s.horizontal { eff_dx } else { eff_dy }
      let raw = prev_raw + delta_main
      let pos = scroll_dragged(
        raw,
        0.0,
        s.main_max(),
        s.main_viewport(),
        s.bounces,
      )
      let vx = if s.horizontal { delta_main / dt } else { 0.0 }
      let vy = if s.horizontal { 0.0 } else { delta_main / dt }
      s.phase = Drag(raw~, last_ms=now_ms, vx~, vy~)
      if s.horizontal {
        let ny = if s.zooms() {
          (s.y + eff_dy).clamp(min=0.0, max=s.max_y())
        } else {
          s.y
        }
        s.move_to(pos, ny, s.zoom, now_ms)
      } else {
        let nx = if s.zooms() {
          (s.x + eff_dx).clamp(min=0.0, max=s.max_x())
        } else {
          s.x
        }
        s.move_to(nx, pos, s.zoom, now_ms)
      }
      self.update_follow_flag(s)
    }
  }
}

///|
/// End an active drag gesture, launching bounce-back or momentum fling as needed.
pub fn ScrollAndVirtualList::drag_end(
  self : ScrollAndVirtualList,
  id : Int32,
  now_ms : Double,
  vx_override~ : Double? = None,
  vy_override~ : Double? = None,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      let (vx0, vy0) = match s.phase {
        Drag(vx~, vy~, ..) => (vx, vy)
        _ => return
      }
      let vx = vx_override.unwrap_or(vx0)
      let vy = vy_override.unwrap_or(vy0)
      s.phase = Idle
      self.pending_events.push(ScrollDragEnd(id=s.id, x=s.x, y=s.y))
      self.update_follow_flag(s)
      let pos = s.main_offset()
      let max_off = s.main_max()
      if pos < -0.5 || pos > max_off + 0.5 {
        let clamped = pos.clamp(min=0.0, max=max_off)
        let (tx, ty) = if s.horizontal {
          (clamped, s.y)
        } else {
          (s.x, clamped)
        }
        s.phase = AnimateTo(
          from_x=s.x,
          from_y=s.y,
          from_zoom=s.zoom,
          to_x=tx,
          to_y=ty,
          to_zoom=s.zoom,
          start_ms=now_ms,
          duration_ms=SCROLL_ANIMATION_MS,
          from_momentum=false,
          emit_end=true,
        )
        return
      }
      let speed = if s.horizontal { vx.abs() } else { vy.abs() }
      if speed >= SCROLL_FLING_STOP_VEL {
        let rate = scroll_deceleration_rate(0.0, s.paging)
        s.phase = Fling(vx~, vy~, last_ms=now_ms, rate~)
        self.pending_events.push(ScrollMomentumStart(id=s.id, x=s.x, y=s.y))
      } else {
        self.pending_events.push(ScrollEnd(id=s.id, x=s.x, y=s.y))
      }
    }
  }
}

///|
/// Apply a mouse-wheel or trackpad scroll delta `(dx, dy)` at `now_ms`.
pub fn ScrollAndVirtualList::wheel_step(
  self : ScrollAndVirtualList,
  id : Int32,
  dx : Double,
  dy : Double,
  now_ms : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      if !(s.phase is Wheel(..)) {
        self.interrupt(s)
      }
      let delta_main = if s.horizontal {
        if dx != 0.0 {
          dx
        } else {
          dy
        }
      } else {
        dy
      }
      let next = (s.main_offset() + delta_main).clamp(min=0.0, max=s.main_max())
      s.phase = Wheel(last_ms=now_ms)
      if s.horizontal {
        s.move_to(next, s.y, s.zoom, now_ms)
      } else {
        s.move_to(s.x, next, s.zoom, now_ms)
      }
      self.update_follow_flag(s)
    }
  }
}

///|
/// Programmatically scroll container `id` to `(x, y)` (optionally animated).
pub fn ScrollAndVirtualList::scroll_to(
  self : ScrollAndVirtualList,
  id : Int32,
  x : Double,
  y : Double,
  animated : Bool,
  now_ms : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) => {
      let tx = if s.horizontal || s.zooms() {
        x.clamp(min=0.0, max=s.max_x())
      } else {
        s.x
      }
      let ty = if !s.horizontal || s.zooms() {
        y.clamp(min=0.0, max=s.max_y())
      } else {
        s.y
      }
      if !animated {
        self.interrupt(s)
        s.move_to(tx, ty, s.zoom, now_ms)
        self.update_follow_flag(s)
        return
      }
      match s.phase {
        AnimateTo(to_x~, to_y~, ..) if (to_x - tx).abs() < 0.5 &&
          (to_y - ty).abs() < 0.5 => return
        _ => ()
      }
      self.interrupt(s)
      if (tx - s.x).abs() < 0.5 && (ty - s.y).abs() < 0.5 {
        s.move_to(tx, ty, s.zoom, now_ms)
        self.pending_events.push(ScrollEnd(id=s.id, x=s.x, y=s.y))
        self.update_follow_flag(s)
      } else {
        s.phase = AnimateTo(
          from_x=s.x,
          from_y=s.y,
          from_zoom=s.zoom,
          to_x=tx,
          to_y=ty,
          to_zoom=s.zoom,
          start_ms=now_ms,
          duration_ms=SCROLL_ANIMATION_MS,
          from_momentum=false,
          emit_end=true,
        )
      }
    }
  }
}

///|
/// Programmatically zoom scroll container `id` to `scale` around optional `center`.
pub fn ScrollAndVirtualList::zoom_to(
  self : ScrollAndVirtualList,
  id : Int32,
  scale : Double,
  center : (Double, Double)?,
  animated : Bool,
  now_ms : Double,
) -> Unit {
  match self.scrolls.get(id) {
    None => ()
    Some(s) if !s.zooms() => ()
    Some(s) => {
      let to_zoom = scroll_zoom_clamp(scale, s.min_zoom, s.max_zoom)
      let (rx, ry) = match center {
        Some((cx, cy)) =>
          (cx * to_zoom - s.viewport_w / 2.0, cy * to_zoom - s.viewport_h / 2.0)
        None =>
          scroll_zoom_anchor_offset(
            s.x,
            s.y,
            s.zoom,
            to_zoom,
            s.viewport_w / 2.0,
            s.viewport_h / 2.0,
          )
      }
      let (tx, ty) = scroll_zoom_clamp_offset(
        rx,
        ry,
        s.content_w,
        s.content_h,
        s.viewport_w,
        s.viewport_h,
        to_zoom,
      )
      if !animated {
        self.interrupt(s)
        s.move_to(tx, ty, to_zoom, now_ms)
      } else {
        self.interrupt(s)
        s.phase = AnimateTo(
          from_x=s.x,
          from_y=s.y,
          from_zoom=s.zoom,
          to_x=tx,
          to_y=ty,
          to_zoom~,
          start_ms=now_ms,
          duration_ms=SCROLL_ANIMATION_MS,
          from_momentum=false,
          emit_end=true,
        )
      }
    }
  }
}

///|
/// Apply or clear `ScrollStyleSpec` for node `id` (preserved across deferred `register_scroll`).
pub fn ScrollAndVirtualList::set_scroll_style(
  self : ScrollAndVirtualList,
  id : Int32,
  style : ScrollStyleSpec,
) -> Unit {
  if style.is_specified() {
    self.scroll_styles.set(id, style)
  } else {
    self.scroll_styles.remove(id)
  }
  match self.scrolls.get(id) {
    Some(s) => s.apply_scroll_style(style)
    None => ()
  }
}

///|
/// Return the active `ScrollStyleSpec` stored for node `id`, if specified.
pub fn ScrollAndVirtualList::scroll_style(
  self : ScrollAndVirtualList,
  id : Int32,
) -> ScrollStyleSpec? {
  self.scroll_styles.get(id)
}

///|
/// Apply or clear `TouchActionSpec` for node `id` (preserved across deferred `register_scroll`).
pub fn ScrollAndVirtualList::set_touch_action(
  self : ScrollAndVirtualList,
  id : Int32,
  spec : TouchActionSpec,
) -> Unit {
  if spec.is_specified() {
    self.touch_actions.set(id, spec)
  } else {
    self.touch_actions.remove(id)
  }
}

///|
/// Return the active `TouchActionSpec` stored for node `id`, if specified.
pub fn ScrollAndVirtualList::touch_action(
  self : ScrollAndVirtualList,
  id : Int32,
) -> TouchActionSpec? {
  self.touch_actions.get(id)
}

///|
/// Remove all retained scroll, virtual list, and scroll style state for node `id`.
pub fn ScrollAndVirtualList::remove_node(
  self : ScrollAndVirtualList,
  id : Int32,
) -> Unit {
  self.scrolls.remove(id)
  self.lists.remove(id)
  self.scroll_styles.remove(id)
  self.touch_actions.remove(id)
}

///|
/// Clear all retained scroll and virtual list state.
pub fn ScrollAndVirtualList::reset(self : ScrollAndVirtualList) -> Unit {
  self.scrolls.clear()
  self.lists.clear()
  self.scroll_styles.clear()
  self.touch_actions.clear()
  self.pending_events = []
  self.layout_commits.clear()
}
