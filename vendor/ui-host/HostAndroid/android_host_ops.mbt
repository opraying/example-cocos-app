///|
fn AndroidSurface::set_window_title(
  self : AndroidSurface,
  title : String,
) -> Unit {
  with_jni_frame(fn() { self.activity.set_title(title) })
}

///|
fn AndroidSurface::run_host_effect(
  self : AndroidSurface,
  kind : String,
  target : Int32?,
  arg : String,
) -> String {
  with_jni_frame(fn() {
    match kind {
      "copy_clipboard" =>
        match
          self.activity.get_system_service(
            @AndroidContent.Context_CLIPBOARD_SERVICE,
          ) {
          Some(obj) =>
            match @AndroidContent.ClipboardManager::cast(obj) {
              Some(cm) =>
                match @AndroidContent.ClipData::new_plain_text("text", arg) {
                  Some(clip) => {
                    cm.set_primary_clip(clip)
                    "ok"
                  }
                  None => ""
                }
              None => ""
            }
          None => ""
        }
      "native_focus" =>
        match target {
          Some(id) =>
            match self.nodes.get(id) {
              Some(node) =>
                if node.outer_view().request_focus() {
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
              Some(node) => {
                node.outer_view().clear_focus()
                "true"
              }
              None => "false"
            }
          None => "false"
        }
      "set_selection" =>
        match (target, parse_selection_range(arg)) {
          (Some(id), Some((start, end))) =>
            match self.nodes.get(id) {
              Some(node) =>
                match node.widget {
                  AEditText(et, shown) => {
                    let max_len = shown.val.length()
                    let s = if start > max_len { max_len } else { start }
                    let e = if end > max_len { max_len } else { end }
                    et.set_selection_int(s, e)
                    "true"
                  }
                  _ => "false"
                }
              None => "false"
            }
          _ => "false"
        }
      "clear_text" =>
        match target {
          Some(id) =>
            match self.nodes.get(id) {
              Some(node) =>
                match node.widget {
                  AEditText(et, shown) => {
                    shown.val = ""
                    et.set_text("")
                    "true"
                  }
                  _ => "false"
                }
              None => "false"
            }
          None => "false"
        }
      "dismiss_keyboard" =>
        match self.activity.current_focus() {
          Some(focused) => {
            match
              self.activity.get_system_service(
                @AndroidContent.Context_INPUT_METHOD_SERVICE,
              ) {
              Some(obj) =>
                match @AndroidViewInputmethod.InputMethodManager::cast(obj) {
                  Some(imm) =>
                    match focused.window_token() {
                      Some(tok) =>
                        ignore(imm.hide_soft_input_from_window(tok, 0))
                      None => ()
                    }
                  None => ()
                }
              None => ()
            }
            focused.clear_focus()
            "true"
          }
          None =>
            match self.root_frame.as_view().window_token() {
              Some(tok) => {
                match
                  self.activity.get_system_service(
                    @AndroidContent.Context_INPUT_METHOD_SERVICE,
                  ) {
                  Some(obj) =>
                    match
                      @AndroidViewInputmethod.InputMethodManager::cast(obj) {
                      Some(imm) =>
                        ignore(imm.hide_soft_input_from_window(tok, 0))
                      None => ()
                    }
                  None => ()
                }
                "true"
              }
              None => "false"
            }
        }
      "open_url" =>
        if arg.is_empty() {
          "false"
        } else {
          let uri = @AndroidNet.Uri::parse(arg)
          let intent = @AndroidContent.Intent::new_string_uri(
            @AndroidContent.Intent_ACTION_VIEW,
            uri,
          )
          self.activity.start_activity(intent)
          "true"
        }
      "native_share" =>
        match self.share_handler {
          Some(cb) => if cb(arg) { "true" } else { "false" }
          None => {
            let (subject, body) = parse_share_payload(arg)
            let intent = @AndroidContent.Intent::new_string(
              @AndroidContent.Intent_ACTION_SEND,
            )
            ignore(intent.set_type(Some("text/plain")))
            ignore(
              intent.put_extra(@AndroidContent.Intent_EXTRA_TEXT, Some(body)),
            )
            if !subject.is_empty() {
              ignore(
                intent.put_extra(
                  @AndroidContent.Intent_EXTRA_SUBJECT,
                  Some(subject),
                ),
              )
            }
            let chooser_title = if subject.is_empty() {
              "Share"
            } else {
              subject
            }
            match
              @AndroidContent.Intent::create_chooser(intent, chooser_title) {
              Some(chooser) => {
                self.activity.start_activity(chooser)
                "true"
              }
              None => {
                self.activity.start_activity(intent)
                "true"
              }
            }
          }
        }
      "native_vibrate" => {
        let code = haptic_token_to_android_constant(arg)
        if self.root_frame.as_view().perform_haptic_feedback(code) {
          "true"
        } else {
          "false"
        }
      }
      "native_alert" => {
        let (title, msg) = parse_alert_payload(arg)
        let builder = @AndroidApp.AlertDialog_Builder::new(self.activity)
        ignore(builder.set_title(title))
        if !msg.is_empty() {
          ignore(builder.set_message(msg))
        }
        try {
          let ok = @AndroidContent.DialogInterface_OnClickListener::implement(fn(
            _d,
            _w,
          ) {
            ()
          })
          ignore(builder.set_positive_button("OK", ok))
        } catch {
          _ => ()
        }
        ignore(builder.show())
        "ok"
      }
      "accessibility_announce" => {
        self.root_frame.as_view().announce_for_accessibility(arg)
        "true"
      }
      "status_bar_style" => {
        let style = @UiHostCore.StatusBarStyle::from_token(arg).unwrap_or(
          @UiHostCore.StatusBarStyle::Default,
        )
        let color = match style {
          LightContent => (0xFF14161A : UInt32).reinterpret_as_int()
          DarkContent => (0xFFF6F7F9 : UInt32).reinterpret_as_int()
          Hidden | Default => surface_argb(Window, dark=self.dark_mode)
        }
        self.activity.window().set_status_bar_color(color)
        match self.device_hub {
          Some(hub) => hub.set_status_bar_style(style)
          None => ()
        }
        "true"
      }
      "back_exit" => {
        self.activity.finish()
        "true"
      }
      _ => ""
    }
  })
}

///|
pub let surface_slot : @UiHostCore.SurfaceSlot[AndroidSurface] = @UiHostCore.SurfaceSlot::new(
  "android",
)

///|
/// Build a `@HostDriverCore.HostOps[Int32]` capability table backed by this
/// Android surface.
pub fn AndroidSurface::host_ops(
  self : AndroidSurface,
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
    apply_visuals=fn(id, vis, patch) { self.apply_visuals(id, vis, patch) },
    set_tracked_states=fn(id, mask) { self.set_tracked_states(id, mask) },
    schedule_flush=fn(flush_cb) {
      if self.closed {
        return
      }
      with_jni_frame(fn() {
        try {
          let r = @JavaLang.Runnable::implement(fn() {
            if !self.closed {
              with_jni_frame(fn() { flush_cb() })
            }
          })
          ignore(self.root_frame.as_view().post(r))
        } catch {
          _ => flush_cb()
        }
      })
    },
    schedule_frame=fn(frame_cb) {
      if self.closed {
        return
      }
      with_jni_frame(fn() {
        try {
          let r = @JavaLang.Runnable::implement(fn() {
            if !self.closed {
              with_jni_frame(fn() {
                frame_cb(@AndroidOs.uptime_millis().to_double())
              })
            }
          })
          ignore(self.root_frame.as_view().post_delayed(r, 16L))
        } catch {
          _ => ()
        }
      })
    },
    commit=fn() {
      if !self.closed {
        with_jni_frame(fn() { self.root_frame.as_view().request_layout() })
      }
    },
    engine_layout=true,
    viewport_size=fn() { self.viewport_size() },
    titlebar_safe_insets=fn() { self.safe_insets },
    measure_leaf=fn(id, avail_w, avail_h) {
      self.measure_leaf(id, avail_w, avail_h)
    },
    set_frame=fn(id, x, y, w, h) { self.set_frame(id, x, y, w, h) },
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
/// Install or clear an optional `@HostDriverCore.HostMotionOps[Int32]` capability
/// table (call inside `mount_activity(..., setup=fn(surface) { ... })` before mount).
pub fn AndroidSurface::set_motion_ops(
  self : AndroidSurface,
  motion : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = motion
}

///|
/// Attach Android activity lifecycle listeners (dark mode, RTL, safe-area insets, relayout).
pub fn bind_activity_lifecycle(
  surface : AndroidSurface,
  on_relayout~ : () -> Unit,
  on_dark_mode~ : (Bool) -> Unit,
  on_rtl~ : (Bool) -> Unit,
  on_safe_area~ : (@UiHostCore.Insets) -> Unit,
) -> (Bool, Bool, @UiHostCore.Insets) {
  surface.env_listeners.push(fn(dark, rtl, safe) {
    if !surface.closed {
      on_dark_mode(dark)
      on_rtl(rtl)
      on_safe_area(safe)
    }
  })
  surface.relayout_cb = Some(on_relayout)
  (surface.dark_mode, surface.is_rtl, surface.safe_insets)
}

///|
/// Attach an imperative `UiHostSession[Int32]` onto an Android `@AndroidApp.Activity`.
pub fn mount_session(
  activity : @AndroidApp.Activity,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (AndroidSurface) -> Unit,
) -> (AndroidSurface, @UiHost.UiHostSession[Int32]) {
  let surface = AndroidSurface::new(activity, device_hub?)
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    device?=device_hub,
    design?,
  )
  let (d, rtl, safe) = bind_activity_lifecycle(
    surface,
    on_relayout=fn() { session.relayout() },
    on_dark_mode=fn(v) { session.set_dark_mode(v) },
    on_rtl=fn(v) { session.set_rtl(v) },
    on_safe_area=fn(v) { session.set_safe_area(v) },
  )
  session.set_dark_mode(d)
  session.set_rtl(rtl)
  session.set_safe_area(safe)
  (surface, session)
}
