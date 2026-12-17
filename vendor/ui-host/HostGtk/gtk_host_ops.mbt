///|
fn GtkSurface::set_window_title(self : GtkSurface, title : String) -> Unit {
  match self.window {
    Some(win) => win.set_title(title)
    None =>
      match self.root_box.root() {
        Some(r) =>
          match (@LinuxRuntime.cast(r) : @Gtk.Window?) {
            Some(win) => win.set_title(title)
            None => ()
          }
        None => ()
      }
  }
}

///|
fn GtkSurface::run_host_effect(
  self : GtkSurface,
  kind : String,
  target : Int32?,
  arg : String,
) -> String {
  match kind {
    "copy_clipboard" => {
      self.root_box.clipboard().set_text(arg)
      "ok"
    }
    "native_focus" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) =>
              if node.focus_widget().grab_focus() {
                "true"
              } else {
                "false"
              }
            None => "false"
          }
        None => "false"
      }
    "native_blur" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) =>
              match node.focus_widget().root() {
                Some(r) => {
                  r.set_focus(None)
                  "true"
                }
                None => "false"
              }
            None => "false"
          }
        None => "false"
      }
    "set_selection" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) => {
              let parts : Array[StringView] = []
              for p in arg.split(",") {
                parts.push(p)
              }
              if parts.length() == 2 {
                match
                  (
                    @UiHostCore.parse_double_wire(parts[0]),
                    @UiHostCore.parse_double_wire(parts[1]),
                  ) {
                  (Some(s), Some(e)) => {
                    let start = s.to_int().max(0)
                    let end = e.to_int().max(start)
                    match node.widget {
                      WTextField(ent) => {
                        ent.select_region(start, end)
                        "true"
                      }
                      WSearchField(se) => {
                        se.select_region(start, end)
                        "true"
                      }
                      _ => "false"
                    }
                  }
                  _ => "false"
                }
              } else {
                "false"
              }
            }
            None => "false"
          }
        None => "false"
      }
    "clear_text" =>
      match target {
        Some(id) =>
          match self.nodes.get(id) {
            Some(node) =>
              match node.widget {
                WTextField(ent) => {
                  ent.set_text("")
                  "true"
                }
                WSearchField(se) => {
                  se.set_text("")
                  "true"
                }
                _ => "false"
              }
            None => "false"
          }
        None => "false"
      }
    "dismiss_keyboard" =>
      match self.root_box.root() {
        Some(r) => {
          r.set_focus(None)
          "true"
        }
        None => "false"
      }
    "native_share" =>
      match self.share_handler {
        Some(cb) => if cb(arg) { "true" } else { "false" }
        None => {
          self.root_box.clipboard().set_text(arg)
          "true"
        }
      }
    "native_vibrate"
    | "status_bar_style"
    | "accessibility_announce"
    | "back_exit" => "true"
    _ => ""
  }
}

///|
pub let surface_slot : @UiHostCore.SurfaceSlot[GtkSurface] = @UiHostCore.SurfaceSlot::new(
  "gtk",
)

///|
/// Build a `@HostDriverCore.HostOps[Int32]` table backed by this GTK4 surface.
pub fn GtkSurface::host_ops(
  self : GtkSurface,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(kind) { self.create_node(kind) },
    insert_before=fn(parent, child, anchor) {
      self.insert_before(parent, child, anchor)
    },
    detach_node=fn(child) { self.detach_node(child) },
    destroy_node=fn(id) { self.destroy_node(id) },
    set_prop=fn(id, prop) { self.set_prop(id, prop) },
    set_listener=fn(id, cb) { self.set_listener(id, cb) },
    run_host_effect=fn(kind, target, arg) {
      self.run_host_effect(kind, target, arg)
    },
    set_window_title=fn(title) { self.set_window_title(title) },
    schedule_flush=fn(flush_cb) {
      @GLib.MainContext::default().invoke_full(@GLib.PRIORITY_DEFAULT_IDLE, fn() {
        if !self.closed {
          flush_cb()
        }
        false
      })
    },
    schedule_frame=fn(frame_cb) {
      if !self.closed {
        ignore(
          self.root_box.add_tick_callback(fn(_w, clock) {
            if !self.closed {
              frame_cb(clock.frame_time().to_double() / 1000.0)
            }
            false
          }),
        )
      }
    },
    engine_layout=true,
    viewport_size=fn() { self.viewport_size() },
    titlebar_safe_insets=fn() { @UiHostCore.Insets::zero() },
    measure_leaf=fn(id, avail_w, avail_h) {
      self.measure_leaf(id, avail_w, avail_h)
    },
    set_frame=fn(id, x, y, w, h) { self.set_frame(id, x, y, w, h) },
    apply_visuals=fn(id, vis, patch) { self.apply_visuals(id, vis, patch) },
    set_tracked_states=fn(id, mask) { self.set_tracked_states(id, mask) },
    set_scroll_content_size=fn(id, w, h) {
      self.set_scroll_content_size(id, w, h)
    },
    set_scroll_offset=fn(id, x, y) { self.set_scroll_offset(id, x, y) },
    bring_to_front=fn(parent_id, child_id) {
      self.bring_to_front(parent_id, child_id)
    },
    set_popover_frame=fn(id, w, h) { self.set_popover_frame(id, w, h) },
    custom_views=self.custom_views,
    motion?=self.motion_ops,
    surface=surface_slot.pack(self),
  )
}

///|
/// Attach GTK4 resize relayout hook.
pub fn bind_surface_lifecycle(
  surface : GtkSurface,
  on_relayout~ : () -> Unit,
) -> Unit {
  surface.attach_resize_relayout(on_relayout)
}

///|
/// Attach an imperative `UiHostSession[Int32]` onto a GTK4 `@Gtk.Box`.
pub fn mount_box_session(
  root_box : @Gtk.Box,
  window? : @Gtk.Window,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (GtkSurface) -> Unit,
) -> (GtkSurface, @UiHost.UiHostSession[Int32]) {
  let surface = GtkSurface::new(root_box, window?)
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
  )
  session.set_safe_area(@UiHostCore.Insets::zero())
  bind_surface_lifecycle(surface, on_relayout=fn() { session.relayout() })
  (surface, session)
}

///|
/// Attach an imperative `UiHostSession[Int32]` as child of a `@Gtk.Window`.
pub fn mount_window_session(
  window : @Gtk.Window,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (GtkSurface) -> Unit,
) -> (GtkSurface, @UiHost.UiHostSession[Int32]) {
  let root_box = @Gtk.Box::new(@Gtk.Orientation::Vertical, 0)
  root_box.set_hexpand(true)
  root_box.set_vexpand(true)
  window.set_child(Some(root_box))
  mount_box_session(root_box, window~, device_hub?, design?, setup?)
}
