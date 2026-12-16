///|
/// Window environment for `WinUI3Surface`: DPI scale, OS theme / reduce
/// motion / high contrast (a comctl32 subclass on the WinUI HWND forwards
/// `WM_SETTINGCHANGE`, `WM_THEMECHANGED`, `WM_SYSCOLORCHANGE` and
/// `WM_DPICHANGED`), `Window.Closed`, the frame clock, host effects, and
/// E2E `testid` helpers.

///|
/// `GetDpiForWindow` value to a DIP scale (`0` = unknown = `1.0`).
fn winui3_scale_for_dpi(dpi : UInt32) -> Double {
  if dpi == 0U {
    1.0
  } else {
    dpi.to_double() / 96.0
  }
}

///|
/// `state` with the polled reduce-motion / high-contrast flags.
fn winui3_accessibility(
  state : @UiHostCore.AccessibilityState,
  reduce_motion~ : Bool,
  high_contrast~ : Bool,
) -> @UiHostCore.AccessibilityState {
  { ..state, reduce_motion, high_contrast, }
}

///|
/// Theme to apply after an OS settings broadcast: only an actual change of
/// the OS app theme (`os_before` -> `os_now`) moves the surface, so a
/// surface forced dark/light keeps its theme across unrelated broadcasts.
fn winui3_follow_os_theme(
  os_before : Bool,
  os_now : Bool,
  surface_dark : Bool,
) -> Bool? {
  if os_before != os_now && os_now != surface_dark {
    Some(os_now)
  } else {
    None
  }
}

///|
fn WinUI3Surface::refresh_scale(self : WinUI3Surface) -> Unit {
  let dpi = c_window_dpi(self.hwnd)
  if dpi > 0U {
    let next = winui3_scale_for_dpi(dpi)
    if next != self.scale {
      self.scale = next
      for cb in self.scale_listeners {
        cb(next)
      }
    }
  }
}

///|
/// DIP scale of the window's monitor (`GetDpiForWindow / 96`), updated on
/// `WM_DPICHANGED` and window resizes.
pub fn WinUI3Surface::dpi_scale(self : WinUI3Surface) -> Double {
  self.scale
}

///|
/// Whether the surface currently renders dark (follows OS theme changes;
/// `set_dark_theme` overrides).
pub fn WinUI3Surface::is_dark_mode(self : WinUI3Surface) -> Bool {
  self.dark
}

///|
/// Run `cb` from `Window.Closed` (while the WinUI application is still
/// alive), so a runner can release the session and the surface before
/// `run_application` returns.
pub fn WinUI3Surface::set_on_closed(
  self : WinUI3Surface,
  cb : (() -> Unit)?,
) -> Unit {
  self.on_closed = cb
}

///|
/// Hook the WinUI HWND for settings / DPI broadcasts and subscribe
/// `Window.Closed` (called once by `WinUI3Surface::new`).
fn WinUI3Surface::bind_window_env(self : WinUI3Surface) -> Unit {
  let env_cb = register_event_cb(fn() {
    if !self.closed {
      self.on_window_env(c_last_event_i32())
    }
  })
  self.window_cb_ids.push(env_cb)
  ignore(c_hook_window(self.hwnd, env_cb))
  let closed_cb = register_event_cb(fn() {
    match self.on_closed {
      Some(cb) => {
        self.on_closed = None
        cb()
      }
      None => ()
    }
  })
  self.window_cb_ids.push(closed_cb)
  ignore(
    c_subscribe_event_iid(
      self.window.as_com().raw(),
      WINUI3_IWINDOW_ADD_CLOSED,
      closed_cb,
      iid_window_closed_handler.to_bytes(),
    ),
  )
}

///|
/// `WM_DPICHANGED`.
const WINUI3_WM_DPICHANGED : Int32 = 0x02E0

///|
fn WinUI3Surface::on_window_env(self : WinUI3Surface, msg : Int32) -> Unit {
  if msg == WINUI3_WM_DPICHANGED {
    self.refresh_scale()
    self.sync_device_hub()
    match self.relayout_cb {
      Some(cb) => cb()
      None => ()
    }
    return
  }
  let os_now = @Win32Runtime.system_is_dark_mode()
  let reduce = @Win32Runtime.is_reduce_motion_enabled()
  let hc = c_high_contrast() != 0
  let before = self.os_dark
  self.os_dark = os_now
  let theme = winui3_follow_os_theme(before, os_now, self.dark)
  match theme {
    Some(d) => self.set_dark_theme(d)
    None => ()
  }
  let changed = theme is Some(_) ||
    reduce != self.reduce_motion ||
    hc != self.high_contrast
  self.reduce_motion = reduce
  self.high_contrast = hc
  if changed {
    self.sync_device_hub()
    for cb in self.env_listeners {
      cb(self.dark, reduce)
    }
  }
}

///|
/// Attach WinUI window environment listeners (dark mode, reduce motion,
/// relayout): the surface follows OS theme changes itself, then reports `(dark, reduce_motion)`;
/// `on_relayout` runs after resizes and DPI changes. Returns the current
/// `(dark, reduce_motion)`.
pub fn bind_window_lifecycle(
  surface : WinUI3Surface,
  on_relayout~ : () -> Unit,
  on_dark_mode~ : (Bool) -> Unit,
  on_reduce_motion~ : (Bool) -> Unit,
) -> (Bool, Bool) {
  surface.env_listeners.push(fn(dark, reduce) {
    if !surface.closed {
      on_dark_mode(dark)
      on_reduce_motion(reduce)
    }
  })
  surface.relayout_cb = Some(on_relayout)
  (surface.dark, surface.reduce_motion)
}

///|
/// Drive `schedule_frame` from `CompositionTarget.Rendering` (display
/// rate) once XAML is up; the 16 ms timer stays as the fallback.
fn WinUI3Surface::install_frame_clock(_self : WinUI3Surface) -> Unit {
  try {
    let statics = @Roapi.ro_get_activation_factory(
      "Microsoft.UI.Xaml.Media.CompositionTarget", iid_composition_target_statics,
    )
    c_frame_clock_attach(statics.raw())
    ignore(statics.release())
  } catch {
    _ => ()
  }
}

///|
/// Run `cb(now_ms)` on the next composed frame (`CompositionTarget.Rendering`,
/// or the 16 ms timer before XAML is up). `now_ms` is a monotonic
/// millisecond clock. Callbacks requested during a frame run on the next one.
pub fn WinUI3Surface::request_frame(
  self : WinUI3Surface,
  cb : (Double) -> Unit,
) -> Unit {
  if !self.closed {
    schedule_winui3_frame(cb)
  }
}

///|
/// `"compositor"` once frames follow `CompositionTarget.Rendering`,
/// `"timer"` for the 16 ms fallback.
pub fn WinUI3Surface::frame_clock(_self : WinUI3Surface) -> String {
  if c_frame_clock_kind() == 1 {
    "compositor"
  } else {
    "timer"
  }
}

///|
/// Split a `native_alert` argument: `"title\nbody"`, else all title.
fn winui3_alert_parts(arg : String) -> (String, String) {
  let parts : Array[StringView] = []
  for p in arg.split("\n") {
    parts.push(p)
  }
  if parts.length() >= 2 {
    (parts[0].to_owned(), parts[1].to_owned())
  } else {
    (arg, "")
  }
}

///|
/// Host effects (`window_title`, `copy_clipboard`, `open_url`, `native_alert`, …).
fn WinUI3Surface::run_host_effect(
  self : WinUI3Surface,
  kind : String,
  _target : Int32?,
  arg : String,
) -> String {
  match kind {
    "window_title" => {
      self.window.set_title(arg) catch {
        _ => ()
      }
      "ok"
    }
    "copy_clipboard" => {
      @Winuser.clipboard_set_text(arg) catch {
        _ => ()
      }
      "ok"
    }
    "open_url" =>
      if arg.is_empty() {
        "false"
      } else {
        let mut ok = true
        @Shellapi.shell_execute_checked(arg, hwnd=self.hwnd, operation="open") catch {
          _ => ok = false
        }
        if ok {
          "true"
        } else {
          "false"
        }
      }
    "native_alert" => {
      let (title, body) = winui3_alert_parts(arg)
      let _ = @Winuser.message_box(
        body,
        title,
        style=@Winuser.MB_OK,
        owner=self.hwnd,
      ) catch {
        _ => 0
      }
      "ok"
    }
    "status_bar_style" | "accessibility_announce" | "back_exit" => "true"
    _ => ""
  }
}

///|
/// Visible text of a node (label text, button / checkbox title, field text).
fn WinUI3Surface::visible_text(
  _self : WinUI3Surface,
  node : WinUI3Node,
) -> String {
  match node.widget {
    WTextBox(_, tb) =>
      match node.secure_box {
        Some(pb) if node.secure =>
          com_get_string(pb, PASSWORD_BOX_GET_PASSWORD) catch {
            _ => node.text
          }
        _ => tb.text() catch { _ => node.text }
      }
    WButton(_, _) | WMenuButton(_, _, _) | WCheckbox(_, _) | WSwitch(_) =>
      if node.title.is_empty() {
        node.text
      } else {
        node.title
      }
    _ => node.text
  }
}

///|
/// Node id registered for `testid` (`TestId` prop).
pub fn WinUI3Surface::node_by_testid(
  self : WinUI3Surface,
  testid : String,
) -> Int32? {
  match self.testids.get(testid) {
    Some(id) if self.nodes.contains(id) => Some(id)
    _ => None
  }
}

///|
/// Visible text or title of the node matching `testid`.
pub fn WinUI3Surface::text_by_testid(
  self : WinUI3Surface,
  testid : String,
) -> String? {
  match self.node_by_testid(testid) {
    Some(id) =>
      match self.nodes.get(id) {
        Some(node) => Some(self.visible_text(node))
        None => None
      }
    None => None
  }
}

///|
/// Press the node matching `testid` (`PressIn` / `Press` / `PressOut` for
/// row buttons, `Press` otherwise), as a user click would.
pub fn WinUI3Surface::click_testid(
  self : WinUI3Surface,
  testid : String,
) -> Bool {
  match self.node_by_testid(testid) {
    Some(id) =>
      match self.nodes.get(id) {
        Some(node) => {
          if node.kind == RowButton {
            self.emit_event(id, PressIn)
            self.emit_event(id, Press)
            self.emit_event(id, PressOut)
          } else {
            self.emit_event(id, Press)
          }
          true
        }
        None => false
      }
    None => false
  }
}

///|
fn WinUI3Surface::snapshot_node_json(self : WinUI3Surface, id : Int32) -> Json {
  match self.nodes.get(id) {
    Some(node) => {
      let kids : Array[Json] = []
      for cid in node.children {
        kids.push(self.snapshot_node_json(cid))
      }
      Json::object({
        "id": Json::number(id.to_double()),
        "kind": Json::string(node.kind.tag()),
        "testid": Json::string(node.testid),
        "text": Json::string(self.visible_text(node)),
        "title": Json::string(node.title),
        "placeholder": Json::string(node.placeholder),
        "secure": Json::boolean(node.secure),
        "x": Json::number(node.frame_x),
        "y": Json::number(node.frame_y),
        "w": Json::number(node.frame_w),
        "h": Json::number(node.frame_h),
        "children": Json::array(kids),
      })
    }
    None => Json::null()
  }
}

///|
/// Deterministic JSON tree snapshot of this surface for E2E tests.
pub fn WinUI3Surface::snapshot_json(self : WinUI3Surface) -> Json {
  self.snapshot_node_json(0)
}
