///|
/// Submenu pointer aiming triangle (`toward_submenu`)
/// so diagonal pointer motion toward an open submenu
/// does not prematurely switch sibling menu items.

///|
#derive(Eq, Debug)
pub(all) struct AimRect {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
#derive(Eq, Debug)
pub(all) struct AimPoint {
  x : Double
  y : Double
}

///|
pub fn toward_submenu(panel : AimRect, from : AimPoint, to : AimPoint) -> Bool {
  if panel.w <= 0.0 || panel.h <= 0.0 {
    return false
  }
  let px = from.x - panel.x
  let py = from.y - panel.y
  let cx = to.x - panel.x
  let cy = to.y - panel.y
  let edge = if px < 0.0 {
    0.0
  } else if px > panel.w {
    panel.w
  } else {
    return false
  }
  if (cx - px) * (edge - px) <= 0.0 {
    return false
  }
  fn side(
    ax : Double,
    ay : Double,
    bx : Double,
    by : Double,
    x : Double,
    y : Double,
  ) -> Double {
    (bx - ax) * (y - ay) - (by - ay) * (x - ax)
  }
  let d1 = side(px, py, edge, 0.0, cx, cy)
  let d2 = side(edge, 0.0, edge, panel.h, cx, cy)
  let d3 = side(edge, panel.h, px, py, cx, cy)
  let neg = d1 < 0.0 || d2 < 0.0 || d3 < 0.0
  let pos = d1 > 0.0 || d2 > 0.0 || d3 > 0.0
  !(neg && pos)
}

///|
pub struct MenuAimState {
  mut last_point : AimPoint?
  priv mut last_panel : AimRect?
  mut aim_until_ms : Double
  grace_ms : Double
}

///|
pub fn MenuAimState::new(grace_ms~ : Double = 300.0) -> MenuAimState {
  { last_point: None, last_panel: None, aim_until_ms: 0.0, grace_ms, }
}

///|
pub fn MenuAimState::reset(self : MenuAimState) -> Unit {
  self.last_point = None
  self.last_panel = None
  self.aim_until_ms = 0.0
}

///|
/// Track pointer move `to` at `now_ms`; returns `true` when the pointer is
/// aiming toward `submenu_panel` and sibling hover should be held until grace expires.
pub fn MenuAimState::should_hold(
  self : MenuAimState,
  submenu_panel : AimRect?,
  to : AimPoint,
  now_ms : Double,
) -> Bool {
  let held = match (self.last_point, submenu_panel) {
    (Some(from), Some(panel)) => {
      if self.last_panel != Some(panel) {
        self.aim_until_ms = 0.0
        self.last_panel = Some(panel)
      }
      if toward_submenu(panel, from, to) {
        self.aim_until_ms = now_ms + self.grace_ms
        true
      } else {
        now_ms < self.aim_until_ms
      }
    }
    (_, Some(panel)) => {
      if self.last_panel != Some(panel) {
        self.aim_until_ms = 0.0
        self.last_panel = Some(panel)
      }
      false
    }
    (_, None) => {
      self.last_panel = None
      self.aim_until_ms = 0.0
      false
    }
  }
  self.last_point = Some(to)
  if submenu_panel is None || (!held && now_ms >= self.aim_until_ms) {
    self.aim_until_ms = 0.0
  }
  held
}
