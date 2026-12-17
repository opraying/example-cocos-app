///|
/// Per-session isolation wrapper over a shared `&WindowManagerDriver`: tracks
/// secondary window IDs opened through this session so mutations and
/// `close_all_secondary()` affect only this session's windows.
pub struct WindowSession {
  priv driver : &WindowManagerDriver
  priv owned_ids : Map[String, Bool]
}

///|
pub fn WindowSession::new(driver : &WindowManagerDriver) -> WindowSession {
  { driver, owned_ids: Map([]), }
}

///|
pub fn WindowSession::list_displays(self : WindowSession) -> Array[DisplayInfo] {
  self.driver.list_displays()
}

///|
pub fn WindowSession::open_window(
  self : WindowSession,
  spec : SecondaryWindowSpec,
) -> Result[String, String] {
  match self.driver.open_window(spec) {
    Ok(id) => {
      self.owned_ids[id] = true
      Ok(id)
    }
    Err(e) => Err(e)
  }
}

///|
pub fn WindowSession::close_window(self : WindowSession, id : String) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.owned_ids.remove(id)
  self.driver.close_window(id)
}

///|
pub fn WindowSession::set_window_bounds(
  self : WindowSession,
  id : String,
  x : Double,
  y : Double,
  width : Double,
  height : Double,
) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.set_window_bounds(id, x, y, width, height)
}

///|
pub fn WindowSession::set_window_title(
  self : WindowSession,
  id : String,
  title : String,
) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.set_window_title(id, title)
}

///|
pub fn WindowSession::show_window(self : WindowSession, id : String) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.show_window(id)
}

///|
pub fn WindowSession::hide_window(self : WindowSession, id : String) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.hide_window(id)
}

///|
pub fn WindowSession::focus_window(self : WindowSession, id : String) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.focus_window(id)
}

///|
pub fn WindowSession::configure_panel(
  self : WindowSession,
  id : String,
  spec : PanelSpec,
) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.configure_panel(id, spec)
}

///|
pub fn WindowSession::set_hit_test_mode(
  self : WindowSession,
  id : String,
  mode : HitTestMode,
) -> Bool {
  if !self.owned_ids.contains(id) {
    return false
  }
  self.driver.set_hit_test_mode(id, mode)
}

///|
pub fn WindowSession::list_windows(self : WindowSession) -> Array[String] {
  let out : Array[String] = []
  for id in self.driver.list_windows() {
    if self.owned_ids.contains(id) {
      out.push(id)
    }
  }
  out
}

///|
/// Close only secondary windows opened through this session.
pub fn WindowSession::close_all_secondary(self : WindowSession) -> Unit {
  let ids = self.owned_ids.keys().collect()
  self.owned_ids.clear()
  for id in ids {
    ignore(self.driver.close_window(id))
  }
}

///|
pub impl WindowManagerDriver for WindowSession with fn list_displays(self) {
  self.list_displays()
}

///|
pub impl WindowManagerDriver for WindowSession with fn open_window(self, spec) {
  self.open_window(spec)
}

///|
pub impl WindowManagerDriver for WindowSession with fn close_window(self, id) {
  self.close_window(id)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_window_bounds(
  self,
  id,
  x,
  y,
  w,
  h,
) {
  self.set_window_bounds(id, x, y, w, h)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_window_title(
  self,
  id,
  title,
) {
  self.set_window_title(id, title)
}

///|
pub impl WindowManagerDriver for WindowSession with fn show_window(self, id) {
  self.show_window(id)
}

///|
pub impl WindowManagerDriver for WindowSession with fn hide_window(self, id) {
  self.hide_window(id)
}

///|
pub impl WindowManagerDriver for WindowSession with fn focus_window(self, id) {
  self.focus_window(id)
}

///|
pub impl WindowManagerDriver for WindowSession with fn list_windows(self) {
  self.list_windows()
}

///|
pub impl WindowManagerDriver for WindowSession with fn close_all_secondary(self) {
  self.close_all_secondary()
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_content_protection(
  self,
  window_id,
  enabled,
) {
  self.driver.set_content_protection(window_id, enabled)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_click_through(
  self,
  window_id,
  enabled,
) {
  self.driver.set_click_through(window_id, enabled)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_app_badge(
  self,
  label,
) {
  self.driver.set_app_badge(label)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_taskbar_progress(
  self,
  window_id,
  progress,
) {
  self.driver.set_taskbar_progress(window_id, progress)
}

///|
pub impl WindowManagerDriver for WindowSession with fn configure_panel(
  self,
  id,
  spec,
) {
  self.configure_panel(id, spec)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_hit_test_mode(
  self,
  id,
  mode,
) {
  self.set_hit_test_mode(id, mode)
}

///|
pub impl WindowManagerDriver for WindowSession with fn set_quit_interceptor(
  self,
  cb,
) {
  self.driver.set_quit_interceptor(cb)
}

///|
pub impl WindowManagerDriver for WindowSession with fn request_quit(
  self,
  reason,
) {
  self.driver.request_quit(reason)
}
