///|
/// High-level macOS AppKit application shell helpers: vibrant chromeless
/// window construction, configurable window chrome (materials, toolbar style,
/// separator style, traffic light position, window level, capture exclusion),
/// standard menu bar with Appearance & `⌘R` State Snapshot Reload, and
/// one-line `mount_window` entry point.

///|
/// Titlebar chrome style for `WindowChromeOptions`.
#derive(Eq, Debug)
pub(all) enum WindowTitlebarStyle {
  Default
  Hidden
  Transparent
}

///|
/// Window z-level presets matching AppKit (`NSNormalWindowLevel = 0`,
/// `NSFloatingWindowLevel = 3`, `NSStatusWindowLevel = 25`).
#derive(Eq, Debug)
pub(all) enum WindowLevel {
  Normal
  Floating
  Status
}

///|
/// Declarative macOS window chrome configuration applied via `configure_window_chrome`
/// or passed to `make_vibrant_window(..., chrome=...)`.
pub(all) struct WindowChromeOptions {
  titlebar_style : WindowTitlebarStyle?
  transparent_window : Bool?
  material : @AppKit.NSVisualEffectMaterial?
  toolbar_style : @AppKit.NSWindowToolbarStyle?
  titlebar_separator_style : @AppKit.NSTitlebarSeparatorStyle?
  window_level : WindowLevel?
  exclude_from_capture : Bool?
  traffic_light_offset : (Double, Double)?
  movable_by_window_background : Bool?
}

///|
/// Return empty `WindowChromeOptions` with all fields `None`.
pub fn WindowChromeOptions::default() -> WindowChromeOptions {
  {
    titlebar_style: None,
    transparent_window: None,
    material: None,
    toolbar_style: None,
    titlebar_separator_style: None,
    window_level: None,
    exclude_from_capture: None,
    traffic_light_offset: None,
    movable_by_window_background: None,
  }
}

///|
let traffic_light_baselines : Map[
  Int64,
  (@CoreFoundation.CGRect?, @CoreFoundation.CGRect?, @CoreFoundation.CGRect?),
] = Map([])

///|
let traffic_light_offsets : Map[Int64, (Double, Double)] = Map([])

///|
fn clear_traffic_light_baseline(window : @AppKit.NSWindow) -> Unit {
  let key = window.as_object().raw_ptr().addr()
  traffic_light_baselines.remove(key)
  traffic_light_offsets.remove(key)
}

///|
fn apply_traffic_light_offset(
  window : @AppKit.NSWindow,
  dx : Double,
  dy : Double,
) -> Unit {
  let close_btn = window.standard_window_button(
    @AppKit.NSWindowButton::close_button(),
  )
  let mini_btn = window.standard_window_button(
    @AppKit.NSWindowButton::miniaturize_button(),
  )
  let zoom_btn = window.standard_window_button(
    @AppKit.NSWindowButton::zoom_button(),
  )
  if close_btn is None && mini_btn is None && zoom_btn is None {
    return
  }
  let key = window.as_object().raw_ptr().addr()
  traffic_light_offsets[key] = (dx, dy)
  let (close_base, mini_base, zoom_base) = match
    traffic_light_baselines.get(key) {
    Some(base) => base
    None => {
      let captured = (
        close_btn.map(fn(b) { b.as_nsview().frame() }),
        mini_btn.map(fn(b) { b.as_nsview().frame() }),
        zoom_btn.map(fn(b) { b.as_nsview().frame() }),
      )
      traffic_light_baselines[key] = captured
      captured
    }
  }
  match (close_btn, close_base) {
    (Some(btn), Some(r)) =>
      btn
      .as_nsview()
      .set_frame(
        @CoreFoundation.CGRect::new(
          r.origin.x + dx,
          r.origin.y + dy,
          r.size.width,
          r.size.height,
        ),
      )
    _ => ()
  }
  match (mini_btn, mini_base) {
    (Some(btn), Some(r)) =>
      btn
      .as_nsview()
      .set_frame(
        @CoreFoundation.CGRect::new(
          r.origin.x + dx,
          r.origin.y + dy,
          r.size.width,
          r.size.height,
        ),
      )
    _ => ()
  }
  match (zoom_btn, zoom_base) {
    (Some(btn), Some(r)) =>
      btn
      .as_nsview()
      .set_frame(
        @CoreFoundation.CGRect::new(
          r.origin.x + dx,
          r.origin.y + dy,
          r.size.width,
          r.size.height,
        ),
      )
    _ => ()
  }
}

///|
fn apply_window_material(
  window : @AppKit.NSWindow,
  material : @AppKit.NSVisualEffectMaterial,
) -> Unit {
  match window.content_view() {
    Some(cv) => {
      let subs = cv.subviews()
      for i in 0..<subs.len() {
        let opt_v : @AppKit.NSView? = subs.get_as(i)
        match opt_v {
          Some(v) =>
            match @AppKit.NSVisualEffectView::cast(v) {
              Some(fx) => {
                fx.set_material(material)
                fx.set_blending_mode(
                  @AppKit.NSVisualEffectBlendingMode::behind_window(),
                )
                fx.set_state(
                  @AppKit.NSVisualEffectState::follows_window_active_state(),
                )
                return
              }
              None => ()
            }
          None => ()
        }
      }
      ignore(
        @AppKit.install_vibrancy_view(
          window,
          material=material.to_raw().to_int(),
        ),
      )
    }
    None => ()
  }
}

///|
/// Apply macOS window chrome configuration (`WindowChromeOptions`) to `window`.
/// Safe to call repeatedly; `traffic_light_offset` captures each button's
/// default frame once so repeated offsets remain idempotent.
pub fn configure_window_chrome(
  window : @AppKit.NSWindow,
  opts : WindowChromeOptions,
) -> Unit {
  match opts.titlebar_style {
    Some(Hidden) | Some(Transparent) =>
      window.configure_chromeless_titlebar(
        hidden_titlebar=true,
        transparent=true,
        full_size_content=true,
      )
    Some(Default) =>
      window.configure_chromeless_titlebar(
        hidden_titlebar=false,
        transparent=false,
        full_size_content=false,
      )
    None => ()
  }
  match opts.transparent_window {
    Some(true) => {
      window.set_opaque(false)
      window.set_background_color(@AppKit.NSColor::clear_color())
    }
    Some(false) => window.set_opaque(true)
    None => ()
  }
  match opts.material {
    Some(mat) => apply_window_material(window, mat)
    None => ()
  }
  match opts.toolbar_style {
    Some(st) => window.set_toolbar_style(st)
    None => ()
  }
  match opts.titlebar_separator_style {
    Some(st) => window.set_titlebar_separator_style(st)
    None => ()
  }
  match opts.window_level {
    Some(Normal) => window.set_level(0L)
    Some(Floating) => window.set_level(3L)
    Some(Status) => window.set_level(25L)
    None => ()
  }
  match opts.exclude_from_capture {
    Some(true) => window.set_sharing_type(@AppKit.NSWindowSharingType::none())
    Some(false) =>
      window.set_sharing_type(@AppKit.NSWindowSharingType::read_only())
    None => ()
  }
  match opts.movable_by_window_background {
    Some(b) => window.set_movable_by_window_background(b)
    None => ()
  }
  match opts.traffic_light_offset {
    Some((dx, dy)) => apply_traffic_light_offset(window, dx, dy)
    None => ()
  }
}

///|
/// Create a centered macOS `NSWindow` with optional chromeless full-bleed
/// titlebar, behind-window vibrancy (`NSVisualEffectView`), and optional
/// `WindowChromeOptions`. When `fit_screen=false`, skips synchronous
/// `NSScreen.mainScreen` lookup and honors `(width, height)` directly.
pub fn make_vibrant_window(
  title~ : String,
  width~ : Double = 1280.0,
  height~ : Double = 800.0,
  min_width~ : Double = 720.0,
  min_height~ : Double = 480.0,
  chromeless~ : Bool = true,
  fit_screen~ : Bool = true,
  material? : @AppKit.NSVisualEffectMaterial,
  chrome? : WindowChromeOptions,
) -> @AppKit.NSWindow {
  if !font_smoothing_configured.val {
    set_text_font_smoothing(false)
  }
  let (win_w, win_h) = if !fit_screen {
    (width, height)
  } else {
    let screen_sz = match @AppKit.NSScreen::main_screen() {
      Some(sc) => sc.visible_frame().size
      None => @CoreFoundation.CGSize::new(1440.0, 900.0)
    }
    let max_w = if screen_sz.width > 40.0 {
      screen_sz.width - 40.0
    } else {
      width
    }
    let max_h = if screen_sz.height > 60.0 {
      screen_sz.height - 60.0
    } else {
      height
    }
    (
      if width < max_w {
        width
      } else {
        max_w
      },
      if height < max_h {
        height
      } else {
        max_h
      },
    )
  }

  let style = @AppKit.NSWindowStyleMask::titled() |
    @AppKit.NSWindowStyleMask::closable() |
    @AppKit.NSWindowStyleMask::miniaturizable() |
    @AppKit.NSWindowStyleMask::resizable()
  let window = @AppKit.NSWindow::buffered_rect(
    @CoreFoundation.CGRect::new(0.0, 0.0, win_w, win_h),
    style,
  )
  window.set_title(title)
  window.set_content_min_size(
    @CoreFoundation.CGSize::new(min_width, min_height),
  )
  if chromeless {
    window.configure_chromeless_titlebar(
      hidden_titlebar=true,
      transparent=true,
      full_size_content=true,
    )
  }
  let root_container = @AppKit.NSView::with_frame(
    @CoreFoundation.CGRect::new(0.0, 0.0, win_w, win_h),
  )
  window.set_view(view=root_container)
  match material {
    Some(mat) =>
      ignore(
        @AppKit.install_vibrancy_view(window, material=mat.to_raw().to_int()),
      )
    None => ignore(@AppKit.install_vibrancy_view(window))
  }
  match chrome {
    Some(opts) => configure_window_chrome(window, opts)
    None => ()
  }
  window.center()
  window
}

///|
/// Switch `app`'s effective appearance (`None` = System, `Some(false)` = Light,
/// `Some(true)` = Dark). Visible windows redraw lazily without forcing synchronous
/// display flushes on offscreen windows.
pub fn set_app_appearance(app : @AppKit.NSApplication, dark : Bool?) -> Unit {
  let ap : @AppKit.NSAppearance? = match dark {
    None => None
    Some(false) =>
      @AppKit.NSAppearance::appearance_named("NSAppearanceNameAqua")
    Some(true) =>
      @AppKit.NSAppearance::appearance_named("NSAppearanceNameDarkAqua")
  }
  app.set_appearance(ap)
  let wins = app.windows()
  for i in 0..<wins.len() {
    let opt_win : @AppKit.NSWindow? = wins.get_as(i)
    match opt_win {
      Some(win) => {
        win.as_nsappearancecustomization().set_appearance(ap)
        if win.is_visible() {
          match win.content_view() {
            Some(cv) => cv.set_needs_display(true)
            None => ()
          }
          win.display_if_needed()
        }
      }
      None => ()
    }
  }
}

///|
/// Install standard macOS menus on `app`:
/// - App menu (`Quit`, `⌘Q`)
/// - Edit menu (`Cut` `⌘X`, `Copy` `⌘C`, `Paste` `⌘V`, `Select All` `⌘A`)
/// - View menu (optional `⌘R` State Snapshot Reload callback + System/Light/Dark Appearance)
///
/// Returns menu action `Subscription`s that the caller should keep alive for
/// the lifetime of the application.
pub fn setup_standard_menus(
  app : @AppKit.NSApplication,
  app_name~ : String = "App",
  on_reload? : () -> Unit,
  on_quit~ : (() -> Unit)? = None,
  on_open_urls~ : ((Array[String]) -> Unit)? = None,
) -> Array[@Objc2Runtime.Subscription] {
  let subs : Array[@Objc2Runtime.Subscription] = []
  let menu_bar = @AppKit.NSMenu::new()

  let app_item = @AppKit.NSMenuItem::alloc().init_with_title(
    "",
    action=None,
    key_equivalent="",
  )
  let app_menu = @AppKit.NSMenu::new_with_title(app_name)
  match on_quit {
    Some(quit_fn) =>
      subs.push(
        app_menu.add_action_item(
          "Quit " + app_name,
          fn(_) { quit_fn() },
          key_equivalent="q",
        ),
      )
    None =>
      ignore(
        app_menu.add_item_with_title(
          "Quit " + app_name,
          action=Some(@Objc2Runtime.sel_register(b"terminate:")),
          key_equivalent="q",
        ),
      )
  }
  app_item.set_submenu(Some(app_menu))
  menu_bar.add_item(app_item)

  let edit_item = @AppKit.NSMenuItem::alloc().init_with_title(
    "Edit",
    action=None,
    key_equivalent="",
  )
  let edit_menu = @AppKit.NSMenu::new_with_title("Edit")
  ignore(
    edit_menu.add_item_with_title(
      "Cut",
      action=Some(@Objc2Runtime.sel_register(b"cut:")),
      key_equivalent="x",
    ),
  )
  ignore(
    edit_menu.add_item_with_title(
      "Copy",
      action=Some(@Objc2Runtime.sel_register(b"copy:")),
      key_equivalent="c",
    ),
  )
  ignore(
    edit_menu.add_item_with_title(
      "Paste",
      action=Some(@Objc2Runtime.sel_register(b"paste:")),
      key_equivalent="v",
    ),
  )
  ignore(
    edit_menu.add_item_with_title(
      "Select All",
      action=Some(@Objc2Runtime.sel_register(b"selectAll:")),
      key_equivalent="a",
    ),
  )
  edit_item.set_submenu(Some(edit_menu))
  menu_bar.add_item(edit_item)

  let view_item = @AppKit.NSMenuItem::alloc().init_with_title(
    "View",
    action=None,
    key_equivalent="",
  )
  let view_menu = @AppKit.NSMenu::new_with_title("View")
  match on_reload {
    Some(reload_fn) => {
      subs.push(
        view_menu.add_action_item(
          "Reload State Snapshot",
          fn(_) { reload_fn() },
          key_equivalent="r",
        ),
      )
      view_menu.add_separator()
    }
    None => ()
  }
  subs.push(
    view_menu.add_action_item("System Appearance", fn(_) {
      set_app_appearance(app, None)
    }),
  )
  subs.push(
    view_menu.add_action_item("Light Appearance", fn(_) {
      set_app_appearance(app, Some(false))
    }),
  )
  subs.push(
    view_menu.add_action_item("Dark Appearance", fn(_) {
      set_app_appearance(app, Some(true))
    }),
  )
  view_item.set_submenu(Some(view_menu))
  menu_bar.add_item(view_item)

  app.set_main_menu(Some(menu_bar))
  match on_open_urls {
    Some(open_urls_fn) => {
      let delegate = @AppKit.NSApplicationDelegate::implement(fn(decl) {
        @AppKit.NSApplicationDelegate::on_open_urls(decl, fn(
          _self,
          _app,
          urls,
        ) {
          let out : Array[String] = []
          for obj in urls.to_objects() {
            match @Foundation.NSURL::cast(obj) {
              Some(url) =>
                match url.absolute_string() {
                  Some(s) => out.push(s)
                  None => ()
                }
              None => ()
            }
          }
          if !out.is_empty() {
            open_urls_fn(out)
          }
        })
      })
      app.set_delegate(Some(delegate))
      let active : Ref[Bool] = { val: true, }
      let holder : Ref[@AppKit.NSApplicationDelegate?] = {
        val: Some(delegate),
      }
      subs.push(
        @Objc2Runtime.Subscription::with_active(
          fn() {
            active.val = false
            match holder.val {
              Some(d) => {
                holder.val = None
                match app.delegate() {
                  Some(cur) if cur == d => app.set_delegate(None)
                  _ => ()
                }
              }
              None => ()
            }
          },
          fn() { active.val },
        ),
      )
    }
    None => ()
  }
  subs
}

///|
/// Attach macOS `AppKitSurface` window lifecycle observers (appearance,
/// reduce-motion, auto-focus clear on first key, resize, window active/resign,
/// application active/resign/hide/unhide, fullscreen enter/exit, and occlusion
/// state pause/cache-trim).
pub fn bind_window_lifecycle(
  surface : AppKitSurface,
  on_relayout~ : () -> Unit,
  on_dark_mode~ : (Bool) -> Unit,
  on_reduce_motion~ : (Bool) -> Unit,
  on_window_active~ : (Bool) -> Unit,
) -> Unit {
  surface.add_window_sub(
    surface.root_view.on_effective_appearance_change(fn(_v, is_dark) {
      if !surface.closed {
        surface.sync_device_hub()
        on_dark_mode(is_dark)
        on_reduce_motion(@AppKit.is_reduce_motion_enabled())
      }
    }),
  )
  surface.add_window_sub(
    @AppKit.NSWorkspace::shared_workspace()
    .notification_center()
    .on_notification(
      "NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification",
      fn(_) {
        if !surface.closed {
          surface.sync_device_hub()
          on_reduce_motion(@AppKit.is_reduce_motion_enabled())
          on_dark_mode(surface.is_dark_mode())
        }
      },
    ),
  )
  guard surface.window is Some(window) else { return }
  let auto_focus_cleared = Ref(false)
  surface.add_window_sub(
    @Foundation.NSNotificationCenter::default_center().on_notification(
      @AppKit.ns_window_did_become_key_notification().unwrap_or(
        "NSWindowDidBecomeKeyNotification",
      ),
      object=window.as_nsobject(),
      fn(_) {
        if !auto_focus_cleared.val && !surface.closed {
          auto_focus_cleared.val = true
          if surface.focused_node is None {
            ignore(window.make_first_responder(None))
          }
        }
      },
    ),
  )
  let run_resize_relayout = fn() {
    if !surface.closed {
      @QuartzCore.CATransaction::without_actions(fn() {
        surface.sync_root_frame()
        surface.sync_device_hub_dimensions_only()
        on_relayout()
      })
    }
  }
  let resize_name = @AppKit.ns_window_did_resize_notification().unwrap_or(
    "NSWindowDidResizeNotification",
  )
  surface.add_window_sub(
    @Foundation.NSNotificationCenter::default_center().on_notification(
      resize_name,
      object=window.as_nsobject(),
      fn(_) {
        if !surface.closed {
          if window.in_live_resize() {
            surface.in_live_resize = true
            surface.schedule_resize_frame(run_resize_relayout)
          } else {
            surface.in_live_resize = false
            surface.cancel_resize_frame()
            run_resize_relayout()
          }
        }
      },
    ),
  )
  let end_live_resize_name = @AppKit.ns_window_did_end_live_resize_notification().unwrap_or(
    "NSWindowDidEndLiveResizeNotification",
  )
  surface.add_window_sub(
    @Foundation.NSNotificationCenter::default_center().on_notification(
      end_live_resize_name,
      object=window.as_nsobject(),
      fn(_) {
        if !surface.closed {
          surface.in_live_resize = false
          surface.cancel_resize_frame()
          surface.flush_deferred_frames()
          run_resize_relayout()
        }
      },
    ),
  )
  surface.add_window_sub(
    @Foundation.NSNotificationCenter::default_center().on_notification(
      "NSWindowDidBecomeKeyNotification",
      object=window.as_nsobject(),
      fn(_) {
        if !surface.closed {
          surface.sync_device_hub()
          on_window_active(true)
        }
      },
    ),
  )
  surface.add_window_sub(
    @Foundation.NSNotificationCenter::default_center().on_notification(
      "NSWindowDidResignKeyNotification",
      object=window.as_nsobject(),
      fn(_) {
        if !surface.closed {
          cancel_all_interactive_presses()
          surface.sync_device_hub()
          on_window_active(false)
        }
      },
    ),
  )
  match @AppKit.ns_window_did_enter_full_screen_notification() {
    Some(name) =>
      surface.add_window_sub(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          name,
          object=window.as_nsobject(),
          fn(_) {
            if !surface.closed {
              surface.invalidate_safe_insets()
              surface.cancel_resize_frame()
              @QuartzCore.CATransaction::without_actions(fn() {
                surface.sync_root_frame()
                surface.sync_device_hub()
                on_relayout()
              })
            }
          },
        ),
      )
    None => ()
  }
  match @AppKit.ns_window_did_exit_full_screen_notification() {
    Some(name) =>
      surface.add_window_sub(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          name,
          object=window.as_nsobject(),
          fn(_) {
            if !surface.closed {
              surface.invalidate_safe_insets()
              surface.cancel_resize_frame()
              @QuartzCore.CATransaction::without_actions(fn() {
                surface.sync_root_frame()
                surface.sync_device_hub()
                on_relayout()
              })
            }
          },
        ),
      )
    None => ()
  }
  match @AppKit.ns_window_did_change_occlusion_state_notification() {
    Some(name) =>
      surface.add_window_sub(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          name,
          object=window.as_nsobject(),
          fn(_) { if !surface.closed { surface.handle_occlusion_change() } },
        ),
      )
    None => ()
  }
  for
    name in [
      @AppKit.ns_application_did_become_active_notification().unwrap_or(
        "NSApplicationDidBecomeActiveNotification",
      ),
      @AppKit.ns_application_did_resign_active_notification().unwrap_or(
        "NSApplicationDidResignActiveNotification",
      ),
      @AppKit.ns_application_did_hide_notification().unwrap_or(
        "NSApplicationDidHideNotification",
      ),
      @AppKit.ns_application_did_unhide_notification().unwrap_or(
        "NSApplicationDidUnhideNotification",
      ),
    ] {
    surface.add_window_sub(
      @Foundation.NSNotificationCenter::default_center().on_notification(name, fn(
        _,
      ) {
        if !surface.closed {
          surface.sync_device_hub_app_state()
        }
      }),
    )
  }
  surface.add_window_sub(
    window.on_did_change_backing_properties(fn(_win) {
      if !surface.closed {
        surface.sync_backing_scale()
        on_relayout()
      }
    }),
  )
}

///|
/// Attach an imperative `UiHostSession[Int32]` onto an `NSWindow`, returning
/// `(AppKitSurface, UiHostSession[Int32])`.
pub fn mount_session(
  window : @AppKit.NSWindow,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (AppKitSurface) -> Unit,
) -> (AppKitSurface, @UiHost.UiHostSession[Int32]) {
  let surface = AppKitSurface::new(window)
  match device_hub {
    Some(hub) => surface.attach_device_hub(hub)
    None => ()
  }
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    device?=device_hub,
    design?,
    window_key=surface.window_key(),
  )
  session.set_dark_mode(surface.is_dark_mode())
  session.set_reduce_motion(@AppKit.is_reduce_motion_enabled())
  session.set_safe_area(@UiHostCore.Insets::zero())
  bind_window_lifecycle(
    surface,
    on_relayout=fn() { session.relayout() },
    on_dark_mode=fn(d) { session.set_dark_mode(d) },
    on_reduce_motion=fn(r) { session.set_reduce_motion(r) },
    on_window_active=fn(a) { session.set_window_active(a) },
  )
  (surface, session)
}

///|
/// Match CSS `-webkit-font-smoothing: antialiased` (the Tailwind preflight /
/// design-system default on the Web): plain grayscale antialiasing without
/// CoreText's stem-darkening "font smoothing" pass, which renders every weight
/// visibly heavier than the browser does.
///
/// Sets `AppleFontSmoothing = 0` in the process' volatile argument domain (nothing
/// is persisted; an explicit `-AppleFontSmoothing N` launch argument wins). Must
/// run before the first text is drawn; `make_vibrant_window` calls it for you.
/// Pass `enabled=true` before creating a window to keep AppKit's default look.
pub fn set_text_font_smoothing(enabled : Bool) -> Unit {
  font_smoothing_configured.val = true
  if enabled {
    return
  }
  // CoreText reads the flag through CFPreferences, which consults the volatile
  // argument domain (same as launching with `-AppleFontSmoothing 0`) but not
  // NSUserDefaults' registration domain.
  let defaults = @Foundation.NSUserDefaults::standard_user_defaults()
  let args = @Foundation.NSMutableDictionary::new_with_dictionary(
    defaults.volatile_domain_for_name("NSArgumentDomain").as_nsdictionary(),
  )
  let key = @Foundation.NSString::of("AppleFontSmoothing").as_nsobject()
  if args.as_nsdictionary().object_for_key(key) is Some(_) {
    return
  }
  args.set_object_for_key(
    @Foundation.NSNumber::number_with_integer(0L).as_nsobject(),
    key,
  )
  defaults.set_volatile_domain(
    args.as_nsdictionary(),
    for_name="NSArgumentDomain",
  )
}

///|
let font_smoothing_configured : Ref[Bool] = Ref(false)
