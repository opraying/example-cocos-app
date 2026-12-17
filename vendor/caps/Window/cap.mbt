///|
/// Serializable primary-window chrome metadata.
#derive(Eq, Debug)
pub(all) struct WindowChromeState {
  titlebar_style : String
  window_chrome : String?
  window_material : String?
  transparent : Bool
}

///|
pub fn WindowChromeState::default(
  titlebar_style~ : String = "",
  window_chrome~ : String? = None,
  window_material~ : String? = None,
  transparent~ : Bool = false,
) -> WindowChromeState {
  { titlebar_style, window_chrome, window_material, transparent, }
}

///|
/// Dynamic primary-window control callbacks bound into `WindowCapHost`.
pub(all) struct WindowPrimaryHooks {
  title : String
  chrome : WindowChromeState
  set_title : (String) -> Unit
  resize : (Double, Double) -> Unit
  minimize : () -> Unit
  toggle_maximize : () -> Unit
  start_drag : () -> Unit
  close : () -> Unit
  configure_chrome : (String) -> Unit
  dimensions : () -> (Double, Double, Double)
}

///|
/// Per-session `window` capability host managing primary-window chrome hooks
/// and session-isolated secondary windows.
pub struct WindowCapHost {
  priv session : WindowSession
  priv mut title_override : String?
  priv initial_title : String
  priv default_chrome : WindowChromeState
  priv get_hooks : () -> WindowPrimaryHooks?
  priv fallback_dimensions : () -> (Double, Double, Double)
}

///|
pub fn WindowCapHost::new(
  driver : &WindowManagerDriver,
  title~ : String = "App",
  chrome~ : WindowChromeState = WindowChromeState::default(),
  get_hooks~ : () -> WindowPrimaryHooks? = fn() { None },
  fallback_dimensions~ : () -> (Double, Double, Double) = fn() {
    (0.0, 0.0, 1.0)
  },
) -> WindowCapHost {
  {
    session: WindowSession::new(driver),
    title_override: None,
    initial_title: title,
    default_chrome: chrome,
    get_hooks,
    fallback_dimensions,
  }
}

///|
pub fn WindowCapHost::session(self : WindowCapHost) -> WindowSession {
  self.session
}

///|
pub fn WindowCapHost::title(self : WindowCapHost) -> String {
  match self.title_override {
    Some(t) => t
    None =>
      match (self.get_hooks)() {
        Some(h) => h.title
        None => self.initial_title
      }
  }
}

///|
pub fn WindowCapHost::set_title(self : WindowCapHost, t : String) -> Unit {
  self.title_override = Some(t)
  if (self.get_hooks)() is Some(h) {
    (h.set_title)(t)
  }
}

///|
pub fn WindowCapHost::info_json(self : WindowCapHost) -> String {
  let (vw, vh, scale) = match (self.get_hooks)() {
    Some(h) => {
      let (w, hh, s) = (h.dimensions)()
      if w > 0.0 || hh > 0.0 {
        (w, hh, s)
      } else {
        (self.fallback_dimensions)()
      }
    }
    None => (self.fallback_dimensions)()
  }
  let out = Json::object({
    "width": Json::number(vw),
    "height": Json::number(vh),
    "scale": Json::number(scale),
    "minWidth": Json::number(0.0),
    "minHeight": Json::number(0.0),
    "fullScreen": Json::boolean(false),
    "resizable": Json::boolean(true),
  })
  out.stringify()
}

///|
pub fn WindowCapHost::chrome_state_json(self : WindowCapHost) -> String {
  let c = match (self.get_hooks)() {
    Some(h) => h.chrome
    None => self.default_chrome
  }
  let out = Json::object({
    "titlebarStyle": Json::string(c.titlebar_style),
    "windowChrome": match c.window_chrome {
      Some(s) => Json::string(s)
      None => Json::null()
    },
    "windowMaterial": match c.window_material {
      Some(s) => Json::string(s)
      None => Json::null()
    },
    "transparent": Json::boolean(c.transparent),
  })
  out.stringify()
}

///|
pub fn WindowCapHost::configure(self : WindowCapHost, json : String) -> Unit {
  if (self.get_hooks)() is Some(h) {
    (h.configure_chrome)(json)
  }
}

///|
pub fn WindowCapHost::resize(
  self : WindowCapHost,
  w : Double,
  h : Double,
) -> Unit {
  if w > 0.0 && h > 0.0 {
    if (self.get_hooks)() is Some(hooks) {
      (hooks.resize)(w, h)
    }
  }
}

///|
pub fn WindowCapHost::toggle_maximize(self : WindowCapHost) -> Unit {
  if (self.get_hooks)() is Some(h) {
    (h.toggle_maximize)()
  }
}

///|
pub fn WindowCapHost::minimize(self : WindowCapHost) -> Unit {
  if (self.get_hooks)() is Some(h) {
    (h.minimize)()
  }
}

///|
pub fn WindowCapHost::start_drag(self : WindowCapHost) -> Unit {
  if (self.get_hooks)() is Some(h) {
    (h.start_drag)()
  }
}

///|
pub fn WindowCapHost::close(self : WindowCapHost) -> Unit {
  if (self.get_hooks)() is Some(h) {
    (h.close)()
  }
}

///|
pub fn WindowCapHost::close_all_secondary(self : WindowCapHost) -> Unit {
  self.session.close_all_secondary()
}

///|
/// Capability contract of `window` (primary window chrome & sizing plus
/// multi-display queries and session-scoped secondary windows).
pub fn window_cap_table() -> @cap_table.CapTable[WindowCapHost] {
  @cap_table.CapTable::new(
    "window",
    doc="Primary window chrome/bounds controls and session-isolated secondary windows.",
    [
      @cap_table.OpSpec::new("setTitle", args=[("title", Str)], ret=Int, fn(
        h,
        args,
      ) {
        h.set_title(@HostValue.arg_str(args, 0))
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new("title", ret=Str, fn(h, _args) {
        Ok(Str(h.title()))
      }),
      @cap_table.OpSpec::new("info", ret=Str, fn(h, _args) {
        Ok(Str(h.info_json()))
      }),
      @cap_table.OpSpec::new("configure", args=[("configJson", Str)], ret=Int, fn(
        h,
        args,
      ) {
        h.configure(@HostValue.arg_str(args, 0))
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new(
        "resize",
        args=[("width", Num), ("height", Num)],
        ret=Int,
        fn(h, args) {
          h.resize(
            @HostValue.arg_number(args, 0).unwrap_or(0.0),
            @HostValue.arg_number(args, 1).unwrap_or(0.0),
          )
          Ok(Int(0))
        },
      ),
      @cap_table.OpSpec::new(
        "setFrame",
        args=[
          ("height", Opt(Num)),
          ("anchorTop", Opt(Int)),
          ("animated", Opt(Int)),
        ],
        ret=Int,
        fn(_h, _args) { Ok(Int(0)) },
      ),
      @cap_table.OpSpec::new(
        "setMinSize",
        args=[("width", Opt(Num)), ("height", Opt(Num))],
        ret=Int,
        fn(_h, _args) { Ok(Int(0)) },
      ),
      @cap_table.OpSpec::new(
        "setResizable",
        args=[("resizable", Opt(Bool))],
        ret=Int,
        fn(_h, _args) { Ok(Int(0)) },
      ),
      @cap_table.OpSpec::new("toggleFullScreen", ret=Int, fn(_h, _args) {
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new("toggleMaximize", ret=Int, fn(h, _args) {
        h.toggle_maximize()
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new("minimize", ret=Int, fn(h, _args) {
        h.minimize()
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new("startDrag", ret=Int, fn(h, _args) {
        h.start_drag()
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new("close", ret=Int, fn(h, _args) {
        h.close()
        Ok(Int(0))
      }),
      @cap_table.OpSpec::new("chromeState", ret=Str, fn(h, _args) {
        Ok(Str(h.chrome_state_json()))
      }),
      @cap_table.OpSpec::new("listDisplays", ret=Str, fn(h, _args) {
        Ok(Str(serialize_displays_json(h.session().list_displays())))
      }),
      @cap_table.OpSpec::new("openWindow", args=[("specJson", Str)], ret=Str, fn(
        h,
        args,
      ) {
        match parse_secondary_window_spec_json(@HostValue.arg_str(args, 0)) {
          Ok(spec) =>
            match h.session().open_window(spec) {
              Ok(win_id) => Ok(Str(win_id))
              Err(e) => Err(@HostValue.HostError::internal(e))
            }
          Err(e) => Err(@HostValue.HostError::bad_args(e))
        }
      }),
      @cap_table.OpSpec::new("closeWindow", args=[("id", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        Ok(Bool(h.session().close_window(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "setWindowBounds",
        args=[
          ("id", Str),
          ("x", Num),
          ("y", Num),
          ("width", Num),
          ("height", Num),
        ],
        ret=Bool,
        fn(h, args) {
          Ok(
            Bool(
              h
              .session()
              .set_window_bounds(
                @HostValue.arg_str(args, 0),
                @HostValue.arg_number(args, 1).unwrap_or(0.0),
                @HostValue.arg_number(args, 2).unwrap_or(0.0),
                @HostValue.arg_number(args, 3).unwrap_or(0.0),
                @HostValue.arg_number(args, 4).unwrap_or(0.0),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setWindowTitle",
        args=[("id", Str), ("title", Str)],
        ret=Bool,
        fn(h, args) {
          Ok(
            Bool(
              h
              .session()
              .set_window_title(
                @HostValue.arg_str(args, 0),
                @HostValue.arg_str(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("showWindow", args=[("id", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        Ok(Bool(h.session().show_window(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new("hideWindow", args=[("id", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        Ok(Bool(h.session().hide_window(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new("focusWindow", args=[("id", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        Ok(Bool(h.session().focus_window(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new("listWindows", ret=Str, fn(h, _args) {
        let arr = h.session().list_windows().map(fn(w) { Json::string(w) })
        Ok(Str(Json::array(arr).stringify()))
      }),
    ],
  )
}

///|
/// Package the `window` capability for `CapSession::mount` or Hermes
/// `extension_of`. Reload and close destroy session-owned secondary windows.
pub fn window_cap_mount(
  driver~ : &WindowManagerDriver? = None,
  title~ : String = "App",
  chrome~ : WindowChromeState = WindowChromeState::default(),
  get_hooks~ : () -> WindowPrimaryHooks? = fn() { None },
  fallback_dimensions~ : () -> (Double, Double, Double) = fn() {
    (0.0, 0.0, 1.0)
  },
) -> @cap_mount.CapMount[WindowCapHost] {
  @cap_mount.CapMount::new(
    window_cap_table(),
    make_host=fn() {
      let drv : &WindowManagerDriver = match driver {
        Some(d) => d
        None => MemoryWindowManager::single_display(1280.0, 800.0, 1.0)
      }
      WindowCapHost::new(drv, title~, chrome~, get_hooks~, fallback_dimensions~)
    },
    on_reload=Destroy,
    destroy=fn(h) { h.close_all_secondary() },
  )
}
