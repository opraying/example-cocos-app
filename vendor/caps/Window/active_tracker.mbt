///|
/// Window active appearance tracker.
/// Keeps a parent window drawn active while one of its flyouts holds keyboard focus
/// treats unparented flyouts/panels and unseen-focus windows as drawn active.

///|
pub(all) struct TrackedWindowState {
  id : String
  parent_id : String?
  is_flyout : Bool
  is_panel : Bool
  mut keep_active : Bool
  mut focus_known : Bool
  mut drawn_active : Bool
}

///|
pub struct WindowActiveTracker {
  priv windows : Map[String, TrackedWindowState]
  priv order : Array[String]
  priv mut focused_id : String?
}

///|
pub fn WindowActiveTracker::new() -> WindowActiveTracker {
  { windows: Map([]), order: [], focused_id: None, }
}

///|
pub fn WindowActiveTracker::register(
  self : WindowActiveTracker,
  id : String,
  parent_id~ : String? = None,
  is_flyout~ : Bool = false,
  is_panel~ : Bool = false,
  keep_active~ : Bool = false,
) -> Unit {
  if !self.windows.contains(id) {
    self.order.push(id)
  }
  self.windows.set(id, {
    id,
    parent_id,
    is_flyout,
    is_panel,
    keep_active,
    focus_known: false,
    drawn_active: true,
  })
}

///|
pub fn WindowActiveTracker::unregister(
  self : WindowActiveTracker,
  id : String,
) -> Unit {
  ignore(self.windows.remove(id))
  for i = 0; i < self.order.length(); i = i + 1 {
    if self.order[i] == id {
      ignore(self.order.remove(i))
      break
    }
  }
  if self.focused_id == Some(id) {
    self.focused_id = None
  }
}

///|
pub fn WindowActiveTracker::set_keep_active(
  self : WindowActiveTracker,
  id : String,
  keep_active : Bool,
) -> Unit {
  match self.windows.get(id) {
    Some(w) => w.keep_active = keep_active
    None => ()
  }
}

///|
pub fn WindowActiveTracker::mark_shown_without_focus(
  self : WindowActiveTracker,
  id : String,
) -> Unit {
  match self.windows.get(id) {
    Some(w) => w.focus_known = true
    None => ()
  }
}

///|
pub fn WindowActiveTracker::set_focused(
  self : WindowActiveTracker,
  id : String?,
) -> Unit {
  self.focused_id = id
  match id {
    Some(fid) =>
      match self.windows.get(fid) {
        Some(w) => w.focus_known = true
        None => ()
      }
    None =>
      // Application lost focus: any window whose focus wasn't known yet now knows.
      self.windows.each(fn(_k, w) { w.focus_known = true })
  }
}

///|
fn WindowActiveTracker::compute_drawn_active(
  self : WindowActiveTracker,
  id : String,
  depth : Int32,
) -> Bool {
  if depth > 32 {
    return false
  }
  let w = match self.windows.get(id) {
    Some(win) => win
    None => return false
  }
  if w.keep_active {
    return true
  }
  if w.is_flyout {
    match w.parent_id {
      Some(pid) => return self.compute_drawn_active(pid, depth + 1)
      None => return true
    }
  }
  if w.is_panel || !w.focus_known {
    return true
  }
  let mut cur = self.focused_id
  let mut steps = 0
  while steps < 32 {
    match cur {
      None => break
      Some(cid) => {
        if cid == id {
          return true
        }
        match self.windows.get(cid) {
          Some(cw) if cw.is_flyout => {
            cur = cw.parent_id
            steps = steps + 1
          }
          _ => break
        }
      }
    }
  }
  false
}

///|
pub fn WindowActiveTracker::is_drawn_active(
  self : WindowActiveTracker,
  id : String,
) -> Bool {
  match self.windows.get(id) {
    Some(w) => w.drawn_active
    None => false
  }
}

///|
/// Recompute `drawn_active` for all tracked windows and return `(id, active)` pairs
/// for windows whose active appearance state changed.
pub fn WindowActiveTracker::recompute(
  self : WindowActiveTracker,
) -> Array[(String, Bool)] {
  let changed : Array[(String, Bool)] = []
  for id in self.order {
    match self.windows.get(id) {
      Some(w) => {
        let next = self.compute_drawn_active(id, 0)
        if w.drawn_active != next {
          w.drawn_active = next
          changed.push((id, next))
        }
      }
      None => ()
    }
  }
  changed
}
