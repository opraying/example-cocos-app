///|
/// 4-direction safe-triangle geometry and `HoverIntent` submenu movement grace
/// tracker for desktop/cross-platform menus, menubars, and hover popovers.

///|
fn point_in_rect(rect : AimRect, p : AimPoint) -> Bool {
  p.x >= rect.x &&
  p.x <= rect.x + rect.w &&
  p.y >= rect.y &&
  p.y <= rect.y + rect.h
}

///|
fn triangle_contains(
  ax : Double,
  ay : Double,
  bx : Double,
  by : Double,
  cx : Double,
  cy : Double,
  px : Double,
  py : Double,
) -> Bool {
  fn cross(
    x1 : Double,
    y1 : Double,
    x2 : Double,
    y2 : Double,
    qx : Double,
    qy : Double,
  ) -> Double {
    (x2 - x1) * (qy - y1) - (y2 - y1) * (qx - x1)
  }
  let d1 = cross(ax, ay, bx, by, px, py)
  let d2 = cross(bx, by, cx, cy, px, py)
  let d3 = cross(cx, cy, ax, ay, px, py)
  let has_neg = d1 < 0.0 || d2 < 0.0 || d3 < 0.0
  let has_pos = d1 > 0.0 || d2 > 0.0 || d3 > 0.0
  !(has_neg && has_pos)
}

///|
/// Return `true` when pointer motion `from -> to` lies inside the safe
/// aiming triangle toward `panel` (supporting Left, Right, Top, and Bottom
/// submenu placements) or lands inside `panel`.
pub fn in_safe_triangle(
  panel : AimRect,
  from : AimPoint,
  to : AimPoint,
  padding~ : Double = 0.0,
) -> Bool {
  if panel.w <= 0.0 || panel.h <= 0.0 {
    return false
  }
  let pad = if padding > 0.0 { padding } else { 0.0 }
  let box : AimRect = {
    x: panel.x - pad,
    y: panel.y - pad,
    w: panel.w + pad * 2.0,
    h: panel.h + pad * 2.0,
  }
  if point_in_rect(box, to) {
    return true
  }
  let x0 = box.x
  let y0 = box.y
  let x1 = box.x + box.w
  let y1 = box.y + box.h
  if from.x < x0 &&
    to.x > from.x &&
    triangle_contains(from.x, from.y, x0, y0, x0, y1, to.x, to.y) {
    return true
  }
  if from.x > x1 &&
    to.x < from.x &&
    triangle_contains(from.x, from.y, x1, y0, x1, y1, to.x, to.y) {
    return true
  }
  if from.y < y0 &&
    to.y > from.y &&
    triangle_contains(from.x, from.y, x0, y0, x1, y0, to.x, to.y) {
    return true
  }
  if from.y > y1 &&
    to.y < from.y &&
    triangle_contains(from.x, from.y, x0, y1, x1, y1, to.x, to.y) {
    return true
  }
  false
}

///|
/// Stateful hover-intent tracker combining safe-triangle diagonal submenu
/// grace (`grace_ms`) with optional fresh-item dwell delay (`dwell_ms`).
#derive(Eq, Debug)
pub struct HoverIntent {
  grace_ms : Double
  dwell_ms : Double
  padding : Double
  priv mut active_id : String?
  priv mut pending_id : String?
  priv mut pending_since_ms : Double
  priv mut grace_until_ms : Double
  priv mut last_point : AimPoint?
  priv mut anchor_point : AimPoint?
  priv mut submenu_panel : AimRect?
}

///|
pub fn HoverIntent::new(
  grace_ms~ : Double = 300.0,
  dwell_ms~ : Double = 0.0,
  padding~ : Double = 0.0,
) -> HoverIntent {
  {
    grace_ms: if grace_ms > 0.0 {
      grace_ms
    } else {
      0.0
    },
    dwell_ms: if dwell_ms > 0.0 {
      dwell_ms
    } else {
      0.0
    },
    padding: if padding > 0.0 {
      padding
    } else {
      0.0
    },
    active_id: None,
    pending_id: None,
    pending_since_ms: 0.0,
    grace_until_ms: 0.0,
    last_point: None,
    anchor_point: None,
    submenu_panel: None,
  }
}

///|
pub fn HoverIntent::active_id(self : HoverIntent) -> String? {
  self.active_id
}

///|
pub fn HoverIntent::pending_id(self : HoverIntent) -> String? {
  self.pending_id
}

///|
pub fn HoverIntent::is_holding(self : HoverIntent, now_ms : Double) -> Bool {
  self.active_id is Some(_) &&
  self.pending_id is Some(_) &&
  now_ms < self.grace_until_ms
}

///|
pub fn HoverIntent::set_submenu_panel(
  self : HoverIntent,
  panel : AimRect?,
) -> Unit {
  self.submenu_panel = panel
}

///|
pub fn HoverIntent::reset(self : HoverIntent) -> Unit {
  self.active_id = None
  self.pending_id = None
  self.pending_since_ms = 0.0
  self.grace_until_ms = 0.0
  self.last_point = None
  self.anchor_point = None
  self.submenu_panel = None
}

///|
fn HoverIntent::commit_pending(self : HoverIntent, now_ms : Double) -> Unit {
  match self.pending_id {
    Some(pid) =>
      if now_ms - self.pending_since_ms >= self.dwell_ms {
        self.active_id = Some(pid)
        self.pending_id = None
        self.pending_since_ms = 0.0
        self.grace_until_ms = 0.0
        self.anchor_point = self.last_point
      }
    None => ()
  }
}

///|
/// Handle pointer entering trigger/item `id` at `point` and `now_ms`.
/// Returns the resulting `active_id`.
pub fn HoverIntent::on_enter(
  self : HoverIntent,
  id : String,
  point : AimPoint,
  now_ms : Double,
  submenu_panel? : AimRect,
) -> String? {
  match submenu_panel {
    Some(panel) => self.submenu_panel = Some(panel)
    None => ()
  }
  if self.active_id == Some(id) {
    self.pending_id = None
    self.pending_since_ms = 0.0
    self.grace_until_ms = 0.0
    self.anchor_point = Some(point)
    self.last_point = Some(point)
    return self.active_id
  }
  match (self.active_id, self.submenu_panel) {
    (Some(_), Some(panel)) => {
      let origin = match self.anchor_point {
        Some(a) => Some(a)
        None => self.last_point
      }
      let aiming = match origin {
        Some(from) => in_safe_triangle(panel, from, point, padding=self.padding)
        None => false
      }
      self.last_point = Some(point)
      if aiming && self.grace_ms > 0.0 {
        self.pending_id = Some(id)
        self.pending_since_ms = now_ms
        self.grace_until_ms = now_ms + self.grace_ms
        return self.active_id
      }
      if now_ms < self.grace_until_ms {
        self.pending_id = Some(id)
        self.pending_since_ms = now_ms
        return self.active_id
      }
    }
    _ => self.last_point = Some(point)
  }
  self.pending_id = Some(id)
  self.pending_since_ms = now_ms
  self.grace_until_ms = 0.0
  self.commit_pending(now_ms)
  self.active_id
}

///|
/// Track pointer movement at `point` and `now_ms`.
/// Extends grace while diagonally moving inside the safe triangle, cancels
/// pending switch if the pointer enters `submenu_panel`, and commits pending
/// switch immediately if moving outside the safe triangle or after grace/dwell.
pub fn HoverIntent::on_move(
  self : HoverIntent,
  point : AimPoint,
  now_ms : Double,
  submenu_panel? : AimRect,
) -> String? {
  match submenu_panel {
    Some(panel) => self.submenu_panel = Some(panel)
    None => ()
  }
  let prev = self.last_point
  self.last_point = Some(point)
  match self.submenu_panel {
    Some(panel) if point_in_rect(panel, point) => {
      self.pending_id = None
      self.pending_since_ms = 0.0
      self.grace_until_ms = 0.0
      return self.active_id
    }
    _ => ()
  }
  match (self.active_id, self.pending_id, self.submenu_panel, prev) {
    (Some(_), Some(_), Some(panel), Some(from)) =>
      if now_ms < self.grace_until_ms &&
        in_safe_triangle(panel, from, point, padding=self.padding) {
        self.grace_until_ms = now_ms + self.grace_ms
      } else {
        self.grace_until_ms = 0.0
        self.commit_pending(now_ms)
      }
    (Some(_), Some(_), _, _) =>
      if now_ms >= self.grace_until_ms {
        self.commit_pending(now_ms)
      }
    (None, Some(_), _, _) => self.commit_pending(now_ms)
    _ => ()
  }
  self.active_id
}

///|
/// Handle pointer leaving item `id` at `now_ms`.
pub fn HoverIntent::on_leave(
  self : HoverIntent,
  id : String,
  now_ms : Double,
) -> String? {
  if self.pending_id == Some(id) {
    self.pending_id = None
    self.pending_since_ms = 0.0
  }
  if self.active_id == Some(id) {
    self.anchor_point = self.last_point
    if self.submenu_panel is Some(_) && self.grace_ms > 0.0 {
      self.grace_until_ms = now_ms + self.grace_ms
    }
  }
  self.active_id
}

///|
/// Advance time to `now_ms` without pointer motion; commits any pending
/// trigger once both safe-triangle grace and dwell delay have elapsed.
pub fn HoverIntent::tick(self : HoverIntent, now_ms : Double) -> String? {
  if self.pending_id is Some(_) && now_ms >= self.grace_until_ms {
    self.commit_pending(now_ms)
  } else if now_ms >= self.grace_until_ms {
    self.grace_until_ms = 0.0
  }
  self.active_id
}
