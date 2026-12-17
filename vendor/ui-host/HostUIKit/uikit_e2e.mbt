///|
pub let surface_slot : @UiHostCore.SurfaceSlot[UIKitSurface] = @UiHostCore.SurfaceSlot::new(
  "uikit",
)

///|
/// Build the `HostOps[Int32]` capability table connecting `UiNativeReconciler` to `self`.
pub fn UIKitSurface::host_ops(
  self : UIKitSurface,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(kind) { self.create_node(kind) },
    insert_before=fn(parent, child, before) {
      self.insert_before(parent, child, before)
    },
    detach_node=fn(id) { self.detach_node(id) },
    destroy_node=fn(id) { self.destroy_node(id) },
    set_prop=fn(id, prop) { self.set_prop(id, prop) },
    set_listener=fn(id, listener) { self.set_listener(id, listener) },
    run_host_effect=fn(kind, target, arg) {
      self.run_host_effect(kind, target, arg)
    },
    set_window_title=fn(title) { self.set_window_title(title) },
    schedule_flush=fn(cb) { self.schedule_flush(cb) },
    schedule_frame=fn(cb) { self.schedule_frame(cb) },
    commit=fn() { self.commit() },
    engine_layout=true,
    viewport_size=fn() { self.viewport_size() },
    titlebar_safe_insets=fn() { self.titlebar_safe_insets() },
    measure_leaf=fn(id, avail_w, avail_h) {
      self.measure_leaf(id, avail_w, avail_h)
    },
    leaf_baseline=fn(id) { self.label_first_baseline(id) },
    set_frame=fn(id, x, y, w, h) { self.set_frame(id, x, y, w, h) },
    set_scroll_content_size=fn(id, doc_w, doc_h) {
      self.set_scroll_content_size(id, doc_w, doc_h)
    },
    set_scroll_offset=fn(id, x, y) { self.set_scroll_offset(id, x, y) },
    bring_to_front=fn(parent_id, child_id) {
      self.bring_to_front(parent_id, child_id)
    },
    set_popover_frame=fn(id, pop_w, pop_h) {
      self.set_popover_frame(id, pop_w, pop_h)
    },
    apply_visuals=fn(id, vis, patch) { self.apply_visuals(id, vis, patch) },
    apply_layout=fn(id, layout) { self.apply_layout(id, layout) },
    set_tracked_states=fn(id, mask) { self.set_tracked_states(id, mask) },
    custom_views=self.custom_views,
    motion?=self.motion_ops,
    surface=surface_slot.pack(self),
  )
}

///|
/// Look up the live host node id registered under `testid`.
pub fn UIKitSurface::node_by_testid(
  self : UIKitSurface,
  testid : String,
) -> Int32? {
  self.by_testid.get(testid)
}

///|
/// Return the underlying `UIView` for `node_id`, if it exists.
pub fn UIKitSurface::view_of(
  self : UIKitSurface,
  node_id : Int32,
) -> @UIKit.UIView? {
  match self.nodes.get(node_id) {
    Some(n) => Some(n.view)
    None => None
  }
}

///|
/// Return the live native frame (`@Taffy.Rect`) of the widget identified by `testid`.
pub fn UIKitSurface::frame_by_testid(
  self : UIKitSurface,
  testid : String,
) -> @Taffy.Rect? {
  match self.by_testid.get(testid) {
    Some(id) =>
      match self.nodes.get(id) {
        Some(node) => {
          let (x, y, w, h) = node.view.frame_rect()
          Some(@Taffy.Rect::new(x~, y~, w~, h~))
        }
        None => None
      }
    None => None
  }
}

///|
/// Return the live native text/title string of the widget identified by `testid`.
pub fn UIKitSurface::text_by_testid(
  self : UIKitSurface,
  testid : String,
) -> String? {
  match self.by_testid.get(testid) {
    Some(id) =>
      match self.nodes.get(id) {
        Some(node) =>
          match node.label {
            Some(lbl) => Some(lbl.text().unwrap_or(""))
            None =>
              match node.field {
                Some(tf) => Some(tf.text().unwrap_or(""))
                None =>
                  match node.button {
                    Some(btn) =>
                      Some(
                        btn
                        .title_for_state(@UIKit.UIControlState::normal())
                        .unwrap_or(node.button_title),
                      )
                    None => None
                  }
              }
          }
        None => None
      }
    None => None
  }
}

///|
/// Programmatically tap the button/row/checkbox/popover trigger identified by `testid`.
pub fn UIKitSurface::tap_testid(self : UIKitSurface, testid : String) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.disabled {
    return false
  }
  match node.button {
    Some(btn) => {
      if !btn.as_uicontrol().is_enabled() {
        return false
      }
      if node.kind == MenuButton {
        return false
      }
      btn
      .as_uicontrol()
      .send_actions_for_control_events(
        @UIKit.UIControlEvents::touch_up_inside(),
      )
      true
    }
    None => false
  }
}

///|
/// Alias for `tap_testid` for cross-backend E2E parity with `AppKitSurface`.
pub fn UIKitSurface::click_testid(self : UIKitSurface, testid : String) -> Bool {
  self.tap_testid(testid)
}

///|
/// Programmatically edit a `TextField` or `SearchField` identified by `testid`.
pub fn UIKitSurface::edit_testid(
  self : UIKitSurface,
  testid : String,
  value : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind != TextField && node.kind != SearchField {
    return false
  }
  guard node.field is Some(tf) else { return false }
  if node.disabled || !tf.as_uicontrol().is_enabled() {
    return false
  }
  node.applying.val = true
  node.last_text_value = value
  tf.set_text(Some(@Foundation.NSString::of(value)))
  node.applying.val = false
  self.emit_event(id, Edit(value))
  true
}

///|
/// Programmatically toggle a `Checkbox` or `Switch` identified by `testid` to `checked`.
pub fn UIKitSurface::toggle_testid(
  self : UIKitSurface,
  testid : String,
  checked : Bool,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.disabled {
    return false
  }
  if node.kind == Checkbox {
    guard node.button is Some(btn) else { return false }
    node.applying.val = true
    node.checked = checked
    configure_checkbox_visual(node, btn)
    node.applying.val = false
    self.emit_event(id, ChangeBool(checked))
    true
  } else if node.kind == Switch {
    guard node.switch_ is Some(sw) else { return false }
    node.applying.val = true
    node.checked = checked
    sw.set_on(checked)
    node.applying.val = false
    self.emit_event(id, ChangeBool(checked))
    true
  } else {
    false
  }
}

///|
/// Programmatically select `item_id` on a `Segmented` or `MenuButton` identified by `testid`.
pub fn UIKitSurface::select_testid(
  self : UIKitSurface,
  testid : String,
  item_id : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.disabled {
    return false
  }
  if node.kind == Segmented {
    guard node.segmented is Some(seg) else { return false }
    let mut found = -1L
    for i in 0..<node.items.length() {
      if node.items[i].0 == item_id {
        found = i.to_int64()
        break
      }
    }
    if found < 0L {
      return false
    }
    node.applying.val = true
    seg.set_selected_segment_index(found)
    node.selected_id = item_id
    node.applying.val = false
    self.emit_event(id, ChangeStr(item_id))
    true
  } else if node.kind == MenuButton {
    let mut exists = false
    for pair in node.items {
      if pair.0 == item_id {
        exists = true
        break
      }
    }
    if !exists {
      return false
    }
    self.emit_event(id, ChangeStr(item_id))
    true
  } else {
    false
  }
}

///|
/// Programmatically dismiss an open `Popover` identified by `testid`.
pub fn UIKitSurface::dismiss_testid(
  self : UIKitSurface,
  testid : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind != Popover {
    return false
  }
  node.want_open = false
  self.untrack_open_popover(id)
  if node.popover_shown {
    node.applying.val = true
    self.close_popover_overlay(node)
    node.applying.val = false
  }
  self.emit_event(id, Dismiss)
  true
}

///|
/// Programmatically move a `Slider` identified by `testid` to `value`.
pub fn UIKitSurface::set_num_testid(
  self : UIKitSurface,
  testid : String,
  value : Double,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  guard node.slider is Some(sl) else { return false }
  if node.disabled {
    return false
  }
  let val = snap_slider_value(
    value,
    node.slider_min,
    node.slider_max,
    node.slider_step,
  )
  node.applying.val = true
  sl.set_value(val)
  node.num_value = val
  node.applying.val = false
  self.emit_event(id, ChangeNum(val))
  true
}

///|
/// Programmatically scroll a `Scroll` view identified by `testid` to `(x, y)`
/// and emit its `NativeEvent::Scroll`.
pub fn UIKitSurface::scroll_testid(
  self : UIKitSurface,
  testid : String,
  x : Double,
  y : Double,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind != Scroll {
    return false
  }
  guard node.scroll_view is Some(sv) else { return false }
  node.applying.val = true
  sv.set_content_offset(@CoreFoundation.CGPoint::new(x, y))
  node.applying.val = false
  let off = sv.content_offset()
  node.target_scroll_x = Some(off.x)
  node.target_scroll_y = Some(off.y)
  self.emit_event(id, Scroll(off.x, off.y))
  true
}

///|
/// Programmatically deliver a `KeyDown(key)` event to the widget identified by `testid`.
pub fn UIKitSurface::press_key_testid(
  self : UIKitSurface,
  testid : String,
  key : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(_) else { return false }
  self.emit_event(id, KeyDown(key))
  true
}

///|
/// Export a deterministic JSON snapshot of the live UIKit widget tree and host state.
pub fn UIKitSurface::snapshot_json(self : UIKitSurface) -> @json.Json {
  fn node_json(id : Int32) -> @json.Json {
    match self.nodes.get(id) {
      Some(n) => {
        let native_obj : Map[String, @json.Json] = Map([])
        let (fx, fy, fw, fh) = n.view.frame_rect()
        native_obj["frame"] = @json.Json::array([
          @json.Json::number(fx),
          @json.Json::number(fy),
          @json.Json::number(fw),
          @json.Json::number(fh),
        ])
        match n.label {
          Some(lbl) =>
            native_obj["text"] = @json.Json::string(lbl.text().unwrap_or(""))
          None => ()
        }
        match n.field {
          Some(tf) =>
            native_obj["text"] = @json.Json::string(tf.text().unwrap_or(""))
          None => ()
        }
        match n.button {
          Some(btn) => {
            native_obj["title"] = @json.Json::string(
              btn
              .title_for_state(@UIKit.UIControlState::normal())
              .unwrap_or(n.button_title),
            )
            if n.kind == Checkbox {
              native_obj["checked"] = @json.Json::boolean(n.checked)
            }
          }
          None => ()
        }
        match n.switch_ {
          Some(sw) => native_obj["checked"] = @json.Json::boolean(sw.is_on())
          None => ()
        }
        match n.segmented {
          Some(seg) => {
            let idx = seg.selected_segment_index().to_int()
            native_obj["selected_index"] = @json.Json::number(idx.to_double())
            if idx >= 0 && idx < n.items.length() {
              native_obj["selected_id"] = @json.Json::string(n.items[idx].0)
            }
          }
          None => ()
        }
        match n.slider {
          Some(sl) =>
            native_obj["double_value"] = @json.Json::number(sl.value())
          None => ()
        }
        if n.kind == Popover {
          native_obj["popover_shown"] = @json.Json::boolean(n.popover_shown)
        }
        let kids : Array[@json.Json] = Array(capacity=n.children.length())
        for cid in n.children {
          kids.push(node_json(cid))
        }
        let obj : Map[String, @json.Json] = Map([])
        obj["id"] = @json.Json::number(n.id.to_double())
        obj["kind"] = @json.Json::string(n.kind.tag())
        if !n.testid.is_empty() {
          obj["testid"] = @json.Json::string(n.testid)
        }
        obj["native"] = @json.Json::object(native_obj)
        obj["children"] = @json.Json::array(kids)
        @json.Json::object(obj)
      }
      None => @json.Json::null()
    }
  }
  let root_obj : Map[String, @json.Json] = Map([])
  root_obj["window_title"] = @json.Json::string(self.window_title)
  root_obj["clipboard_text"] = @json.Json::string(self.last_clipboard)
  root_obj["node_count"] = @json.Json::number(self.nodes.length().to_double())
  root_obj["tree"] = node_json(0)
  @json.Json::object(root_obj)
}

///|
/// Render the live `UIWindow` hierarchy into a Retina PNG at `path` via
/// `UIGraphicsImageRenderer` (`drawViewHierarchyInRect:afterScreenUpdates:`
/// with automatic `CALayer::renderInContext:` fallback for headless Simulator runs).
pub fn UIKitSurface::capture_window_png(
  self : UIKitSurface,
  path : String,
) -> Bool {
  if !is_uikit_available() {
    return false
  }
  let win_view = self.window.as_uiview()
  win_view.set_needs_layout()
  win_view.layout_if_needed()
  self.root_view.set_needs_layout()
  self.root_view.layout_if_needed()
  let bounds = self.root_view.bounds()
  if bounds.size.width <= 0.0 || bounds.size.height <= 0.0 {
    return false
  }
  let fmt = @UIKit.UIGraphicsImageRendererFormat::default_format()
  let win_scale = self.window.as_uiview().backing_scale_factor()
  let scale = if win_scale > 1.0 {
    win_scale
  } else {
    let trait_scale = self.root_view.trait_snapshot().display_scale
    if trait_scale > 1.0 {
      trait_scale
    } else {
      2.0
    }
  }
  fmt.set_scale(scale)
  fmt.set_opaque(true)
  let renderer = @UIKit.UIGraphicsImageRenderer::new_with_bounds_format(
    bounds, fmt,
  )
  let png_data = renderer.png_data_with_actions(fn(ctx) {
    let ok = self.root_view.draw_view_hierarchy_in_rect(
      bounds,
      after_screen_updates=true,
    )
    if !ok {
      ctx
      .as_uigraphicsrenderercontext()
      .with_cg_context(fn(cg) { self.root_view.layer().render_in_context(cg) })
    }
  })
  png_data.write_to_file(path, atomically=true)
}

///|
/// Attach iOS `UIKitSurface` environment listeners (dark mode, reduce motion, RTL, safe area).
pub fn bind_window_lifecycle(
  surface : UIKitSurface,
  on_relayout~ : () -> Unit,
  on_dark_mode~ : (Bool) -> Unit,
  on_reduce_motion~ : (Bool) -> Unit,
  on_rtl~ : (Bool) -> Unit,
  on_safe_area~ : (@UiHostCore.Insets) -> Unit,
) -> (Bool, Bool, Bool, @UiHostCore.Insets) {
  let snap = surface.root_view.trait_snapshot()
  let init_dark = surface.is_dark_mode()
  let init_reduce = @UIKit.is_reduce_motion_enabled()
  let init_rtl = snap.is_rtl
  let init_safe = insets_from_ui_edge_insets(
    surface.root_view.safe_area_insets_or_zero(),
  )
  let last_safe_ref = Ref(init_safe)
  surface.env_listeners.push(fn(dark, reduce, rtl, safe) {
    if !surface.closed {
      on_dark_mode(dark)
      on_reduce_motion(reduce)
      on_rtl(rtl)
      on_safe_area(safe)
      if last_safe_ref.val != safe {
        last_safe_ref.val = safe
        on_relayout()
      }
    }
  })
  (init_dark, init_reduce, init_rtl, init_safe)
}

///|
/// Attach an imperative `UiHostSession[Int32]` onto a `UIWindow`.
pub fn mount_session(
  window : @UIKit.UIWindow,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (UIKitSurface) -> Unit,
) -> (UIKitSurface, @UiHost.UiHostSession[Int32]) {
  let surface = UIKitSurface::new(window)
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
  let (d, r, rtl, safe) = bind_window_lifecycle(
    surface,
    on_relayout=fn() { session.relayout() },
    on_dark_mode=fn(v) { session.set_dark_mode(v) },
    on_reduce_motion=fn(v) { session.set_reduce_motion(v) },
    on_rtl=fn(v) { session.set_rtl(v) },
    on_safe_area=fn(v) { session.set_safe_area(v) },
  )
  session.set_dark_mode(d)
  session.set_reduce_motion(r)
  session.set_rtl(rtl)
  session.set_safe_area(safe)
  (surface, session)
}
