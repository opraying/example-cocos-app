///|
pub let surface_slot : @UiHostCore.SurfaceSlot[AppKitSurface] = @UiHostCore.SurfaceSlot::new(
  "appkit",
)

///|
/// Build the `HostOps[Int32]` capability table connecting `UiNativeReconciler` to `self`.
pub fn AppKitSurface::host_ops(
  self : AppKitSurface,
) -> @UiHostCore.HostOps[Int32] {
  @UiHostCore.HostOps::make(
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
    leaf_baseline=fn(id) {
      match self.nodes.get(id) {
        Some(node) => appkit_label_first_baseline(node)
        None => None
      }
    },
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
    should_recycle=fn(kind, id) { self.should_recycle(kind, id) },
    prepare_for_recycle=fn(kind, id) { self.prepare_for_recycle(kind, id) },
    on_reuse_recycled=fn(kind, id) { self.on_reuse_recycled(kind, id) },
  )
}

///|
/// Look up the live host node id registered under `testid`.
pub fn AppKitSurface::node_by_testid(
  self : AppKitSurface,
  testid : String,
) -> Int32? {
  self.by_testid.get(testid)
}

///|
/// Return the underlying `NSView` for `node_id`, if it exists.
pub fn AppKitSurface::view_of(
  self : AppKitSurface,
  node_id : Int32,
) -> @AppKit.NSView? {
  match self.nodes.get(node_id) {
    Some(n) => Some(n.view)
    None => None
  }
}

///|
/// Return the live native frame (`@Taffy.Rect`) of the widget identified by `testid`.
pub fn AppKitSurface::frame_by_testid(
  self : AppKitSurface,
  testid : String,
) -> @Taffy.Rect? {
  self.flush_batched_frames()
  match self.by_testid.get(testid) {
    Some(id) =>
      match self.nodes.get(id) {
        Some(node) => {
          let fr = node.view.frame()
          Some(
            @Taffy.Rect::new(
              x=fr.origin.x,
              y=fr.origin.y,
              w=fr.size.width,
              h=fr.size.height,
            ),
          )
        }
        None => None
      }
    None => None
  }
}

///|
/// Return the live native text/title string of the widget identified by `testid`.
pub fn AppKitSurface::text_by_testid(
  self : AppKitSurface,
  testid : String,
) -> String? {
  match self.by_testid.get(testid) {
    Some(id) =>
      match self.nodes.get(id) {
        Some(node) =>
          if appkit_node_is_label(node) {
            flush_label_text(node)
            Some(node.label_shown)
          } else {
            match node.field {
              Some(tf) => Some(tf.text())
              None =>
                match node.button {
                  Some(btn) => Some(btn.title())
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
/// Programmatically scroll a `Scroll` view identified by `testid` to `(x, y)`
/// and emit its `NativeEvent::Scroll`.
pub fn AppKitSurface::scroll_testid(
  self : AppKitSurface,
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
  guard node.clip_view is Some(clip) else { return false }
  node.applying.val = true
  self.clear_pending_scroll_for(id)
  clip.scroll_to_point(@CoreFoundation.CGPoint::new(x, y))
  sv.reflect_scrolled_clip_view(clip)
  node.applying.val = false
  let b = clip.as_nsview().bounds()
  self.emit_event(id, Scroll(b.origin.x, b.origin.y))
  true
}

///|
/// Programmatically click the button/row/checkbox/popover trigger identified by `testid`.
pub fn AppKitSurface::click_testid(
  self : AppKitSurface,
  testid : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind == RowButton {
    // A pressable row is a plain view: run the same PressIn / PressOut / Press
    // sequence a mouse click produces.
    if node.disabled {
      return false
    }
    self.emit_event(id, PressIn)
    self.emit_event(id, PressOut)
    self.emit_event(id, Press)
    return true
  }
  match node.button {
    Some(btn) => {
      if !btn.as_nscontrol().is_enabled() {
        return false
      }
      if node.kind == MenuButton {
        // Avoid blocking the run loop with a modal NSMenu popup in automated clicks.
        return false
      }
      btn.as_nscontrol().perform_click()
      true
    }
    None => false
  }
}

///|
/// Click the widget identified by `testid` the way the window would route a
/// real mouse click: hit-test the centre of its frame from the window's
/// content view and require the hit to land on the widget (or a subview of
/// it), after scrolling it into view. Anything stacked above it that is not
/// `pointer-events-none` (a texture overlay, a scrim) makes this return
/// `false` without clicking. A
/// pressable row then receives a synthesized mouse-down / mouse-up pair at that
/// point; controls are clicked as in `click_testid`.
pub fn AppKitSurface::click_through_window_testid(
  self : AppKitSurface,
  testid : String,
) -> Bool {
  self.flush_batched_frames()
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  let target = node.view
  let b = target.bounds()
  // A user scrolls the widget into view before clicking it.
  ignore(target.scroll_rect_to_visible(b))
  match self.enclosing_scroll_id(id) {
    Some(scroll_id) => self.clear_pending_scroll_for(scroll_id)
    None => ()
  }
  let top = match self.window {
    Some(win) => {
      let cv = match win.content_view() {
        Some(cv) => cv
        None => self.root_nsview()
      }
      cv.layout_subtree_if_needed()
      win.display_if_needed()
      cv
    }
    None => {
      let rv = self.root_nsview()
      rv.layout_subtree_if_needed()
      rv
    }
  }
  let in_window = target.convert_point_to_view(
    @CoreFoundation.CGPoint::new(
      b.origin.x + b.size.width / 2.0,
      b.origin.y + b.size.height / 2.0,
    ),
  )
  let q = match top.superview() {
    Some(sv) => sv.convert_point_from_view(in_window)
    None => in_window
  }
  guard top.hit_test(q) is Some(hit) else { return false }
  if !hit.is_descendant_of(target) {
    return false
  }
  if node.kind == RowButton {
    if node.disabled {
      return false
    }
    let mouse = fn(ty : @AppKit.NSEventType) {
      @AppKit.NSEvent::mouse_event_with_type(
        ty,
        location=in_window,
        modifier_flags=@Objc2Runtime.Bitflags::empty(),
        timestamp=0.0,
        window_number=match self.window {
          Some(win) => win.window_number()
          None => 0L
        },
        context=None,
        event_number=0L,
        click_count=1L,
        pressure=1.0,
      )
    }
    guard mouse(@AppKit.NSEventType::left_mouse_down()) is Some(down) else {
      return false
    }
    guard mouse(@AppKit.NSEventType::left_mouse_up()) is Some(up) else {
      return false
    }
    hit.as_nsresponder().mouse_down(down)
    hit.as_nsresponder().mouse_up(up)
    return true
  }
  self.click_testid(testid)
}

///|
/// Programmatically edit a `TextField` or `SearchField` identified by `testid`.
pub fn AppKitSurface::edit_testid(
  self : AppKitSurface,
  testid : String,
  value : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind != TextField && node.kind != SearchField {
    return false
  }
  guard node.field is Some(tf) else { return false }
  if !tf.as_nscontrol().is_enabled() {
    return false
  }
  node.applying.val = true
  node.last_text_value = value
  tf.set_text(value)
  node.applying.val = false
  self.emit_event(id, Edit(value))
  true
}

///|
/// Programmatically toggle a `Checkbox` or `Switch` identified by `testid` to `checked`.
pub fn AppKitSurface::toggle_testid(
  self : AppKitSurface,
  testid : String,
  checked : Bool,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  let target_state = if checked { 1L } else { 0L }
  if node.kind == Checkbox {
    guard node.button is Some(btn) else { return false }
    if !btn.as_nscontrol().is_enabled() {
      return false
    }
    node.applying.val = true
    btn.set_state(target_state)
    node.applying.val = false
    self.emit_event(id, ChangeBool(checked))
    true
  } else if node.kind == Switch {
    guard node.switch_ is Some(sw) else { return false }
    if !sw.as_nscontrol().is_enabled() {
      return false
    }
    node.applying.val = true
    sw.set_state(target_state)
    node.applying.val = false
    self.emit_event(id, ChangeBool(checked))
    true
  } else {
    false
  }
}

///|
/// Programmatically select `item_id` on a `Segmented` or `MenuButton` identified by `testid`.
pub fn AppKitSurface::select_testid(
  self : AppKitSurface,
  testid : String,
  item_id : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind == Segmented {
    guard node.segmented is Some(seg) else { return false }
    if !seg.as_nscontrol().is_enabled() {
      return false
    }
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
    seg.set_selected_segment(found)
    node.selected_id = item_id
    node.applying.val = false
    self.emit_event(id, ChangeStr(item_id))
    true
  } else if node.kind == MenuButton {
    match node.button {
      Some(btn) if !btn.as_nscontrol().is_enabled() => return false
      _ => ()
    }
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
pub fn AppKitSurface::dismiss_testid(
  self : AppKitSurface,
  testid : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  if node.kind != Popover {
    return false
  }
  guard node.popover is Some(pop) else { return false }
  node.want_open = false
  if pop.is_shown() {
    node.applying.val = true
    pop.close()
    node.applying.val = false
  }
  self.emit_event(id, Dismiss)
  true
}

///|
/// Programmatically move a `Slider` identified by `testid` to `value`.
pub fn AppKitSurface::set_num_testid(
  self : AppKitSurface,
  testid : String,
  value : Double,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  guard node.slider is Some(sl) else { return false }
  if !sl.as_nscontrol().is_enabled() {
    return false
  }
  let val = snap_slider_value(
    value,
    node.slider_min,
    node.slider_max,
    node.slider_step,
  )
  node.applying.val = true
  sl.as_nscontrol().set_double_value(val)
  node.applying.val = false
  self.emit_event(id, ChangeNum(val))
  true
}

///|
/// Programmatically deliver a `KeyDown(key)` event to the widget identified by `testid`.
pub fn AppKitSurface::press_key_testid(
  self : AppKitSurface,
  testid : String,
  key : String,
) -> Bool {
  guard self.by_testid.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(_) else { return false }
  self.emit_event(id, KeyDown(key))
  true
}

///|
fn prop_to_json(prop : @UiHostCore.HostProp) -> @json.Json {
  match prop {
    Padding(ins) =>
      @json.Json::object(
        Map([
          ("top", @json.Json::number(ins.top)),
          ("right", @json.Json::number(ins.right)),
          ("bottom", @json.Json::number(ins.bottom)),
          ("left", @json.Json::number(ins.left)),
        ]),
      )
    Spacing(v)
    | FlexGrow(v)
    | FlexShrink(v)
    | Width(v)
    | Height(v)
    | MinWidth(v)
    | MaxWidth(v)
    | MinHeight(v)
    | MaxHeight(v)
    | RowGap(v)
    | ColumnGap(v)
    | CornerRadius(v)
    | FontSize(v)
    | NumValue(v)
    | Min(v)
    | Max(v)
    | Step(v)
    | AnchorWidth(v)
    | Opacity(v)
    | TranslateX(v)
    | TranslateY(v)
    | ScaleX(v)
    | ScaleY(v)
    | PanThreshold(v)
    | PressedOpacity(v)
    | ScrollOffsetX(v)
    | ScrollOffsetY(v) => @json.Json::number(v)
    Grow(b)
    | FillCross(b)
    | TitlebarSafeArea(b)
    | Vertical(b)
    | Horizontal(b)
    | Sticky(b)
    | Border(b)
    | Selectable(b)
    | Checked(b)
    | Indeterminate(b)
    | Open(b)
    | PanEnabled(b)
    | PanCapture(b)
    | PanCancelable(b)
    | HoverEnabled(b)
    | Disabled(b) => @json.Json::boolean(b)
    Align(a) => @json.Json::string(a.to_token())
    Justify(j) => @json.Json::string(j.to_token())
    Wrap(w) => @json.Json::string(w.to_token())
    Surface(s) | PressedSurface(s) | HoverSurface(s) =>
      @json.Json::string(s.to_token())
    TextRole(r) => @json.Json::string(r.to_token())
    FontWeight(w) => @json.Json::string(w.to_token())
    Color(c) => @json.Json::string(c.to_token())
    ImageSource(src) => @json.Json::string(Show::to_string(src))
    ImageFit(fit) => @json.Json::string(fit.to_token())
    PanAxis(a) => @json.Json::string(a.to_token())
    CustomProp(_, v) =>
      match v {
        Str(s) => @json.Json::string(s)
        Bool(b) => @json.Json::boolean(b)
        Num(n) => @json.Json::number(n)
        Bytes(bs) => @json.Json::string("bytes(\{bs.length()})")
      }
    GridColumns(tracks) | GridRows(tracks) => {
      let arr : Array[@json.Json] = Array(capacity=tracks.length())
      for t in tracks {
        arr.push(@json.Json::string(t.to_token()))
      }
      @json.Json::array(arr)
    }
    Chrome(m) => @json.Json::string(@UiHostCore.encode_chrome_mode(m))
    ClassName(s)
    | Variant(s)
    | Text(s)
    | Title(s)
    | Value(s)
    | Selected(s)
    | Placeholder(s)
    | Symbol(s)
    | TestId(s)
    | Tooltip(s) => @json.Json::string(s)
    Items(pairs) => {
      let arr : Array[@json.Json] = Array(capacity=pairs.length())
      for p in pairs {
        arr.push(
          @json.Json::array([@json.Json::string(p.0), @json.Json::string(p.1)]),
        )
      }
      @json.Json::array(arr)
    }
  }
}

///|
/// Export a deterministic JSON snapshot of the live AppKit widget tree and host state.
pub fn AppKitSurface::snapshot_json(self : AppKitSurface) -> @json.Json {
  self.flush_batched_frames()
  fn node_json(id : Int32) -> @json.Json {
    match self.nodes.get(id) {
      Some(n) => {
        let prop_obj : Map[String, @json.Json] = Map([])
        for k, v in n.props {
          prop_obj[k] = prop_to_json(v)
        }
        let native_obj : Map[String, @json.Json] = Map([])
        let fr = n.view.frame()
        native_obj["frame"] = @json.Json::array([
          @json.Json::number(fr.origin.x),
          @json.Json::number(fr.origin.y),
          @json.Json::number(fr.size.width),
          @json.Json::number(fr.size.height),
        ])
        if appkit_node_is_label(n) {
          flush_label_text(n)
          native_obj["text"] = @json.Json::string(n.label_shown)
        } else {
          match n.field {
            Some(tf) => native_obj["text"] = @json.Json::string(tf.text())
            None => ()
          }
        }
        match n.button {
          Some(btn) => {
            native_obj["title"] = @json.Json::string(btn.title())
            if n.kind == Checkbox {
              native_obj["checked"] = @json.Json::boolean(btn.state() == 1L)
            }
          }
          None => ()
        }
        match n.switch_ {
          Some(sw) =>
            native_obj["checked"] = @json.Json::boolean(sw.state() == 1L)
          None => ()
        }
        match n.segmented {
          Some(seg) => {
            let idx = seg.selected_segment().to_int()
            native_obj["selected_index"] = @json.Json::number(idx.to_double())
            if idx >= 0 && idx < n.items.length() {
              native_obj["selected_id"] = @json.Json::string(n.items[idx].0)
            }
          }
          None => ()
        }
        match n.slider {
          Some(sl) =>
            native_obj["double_value"] = @json.Json::number(
              sl.as_nscontrol().double_value(),
            )
          None => ()
        }
        match n.progress {
          Some(prog) => {
            native_obj["double_value"] = @json.Json::number(prog.double_value())
            native_obj["indeterminate"] = @json.Json::boolean(
              prog.is_indeterminate(),
            )
          }
          None => ()
        }
        match n.popover {
          Some(pop) => {
            native_obj["popover_shown"] = @json.Json::boolean(pop.is_shown())
            native_obj["popover_size"] = @json.Json::array([
              @json.Json::number(n.popover_width),
              @json.Json::number(n.popover_height),
            ])
          }
          None => ()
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
        obj["props"] = @json.Json::object(prop_obj)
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
  root_obj["focused_node"] = match self.focused_node {
    Some(id) => @json.Json::number(id.to_double())
    None => @json.Json::null()
  }
  root_obj["tree"] = node_json(0)
  @json.Json::object(root_obj)
}

///|
/// Capture the window's live content view directly into a Retina PNG at `path`
/// using in-process AppKit display caching (100% TCC / Screen-Recording free).
pub fn AppKitSurface::capture_window_png(
  self : AppKitSurface,
  path : String,
) -> Bool {
  self.flush_batched_frames()
  let content = match self.window {
    Some(win) =>
      match win.content_view() {
        Some(cv) => cv
        None => return false
      }
    None => self.root_view
  }
  content.layout_subtree_if_needed()
  let bounds = content.bounds()
  if bounds.size.width <= 0.0 || bounds.size.height <= 0.0 {
    return false
  }
  guard content.bitmap_image_rep_for_caching_display_in_rect(bounds)
    is Some(rep) else {
    return false
  }
  content.cache_display_in_rect(bounds, to_bitmap_image_rep=rep)
  guard rep.representation_using_type(
      @AppKit.NSBitmapImageFileType::png(),
      properties=@Foundation.NSDictionary::new(),
    )
    is Some(png_data) else {
    return false
  }
  png_data.write_to_file(path, atomically=true)
}

///|
fn AppKitSurface::capture_bitmap_rep(
  self : AppKitSurface,
) -> Result[(@AppKit.NSBitmapImageRep, Int32, Int32, Double), String] {
  self.flush_batched_frames()
  let content = match self.window {
    Some(win) =>
      match win.content_view() {
        Some(cv) => cv
        None => self.root_view
      }
    None => self.root_view
  }
  content.layout_subtree_if_needed()
  let bounds = content.bounds()
  if bounds.size.width <= 0.0 || bounds.size.height <= 0.0 {
    return Err("empty AppKit content bounds")
  }
  guard content.bitmap_image_rep_for_caching_display_in_rect(bounds)
    is Some(rep) else {
    return Err("bitmap_image_rep_for_caching_display_in_rect failed")
  }
  content.cache_display_in_rect(bounds, to_bitmap_image_rep=rep)
  let img_rep = rep.as_nsimagerep()
  let pw = img_rep.pixels_wide().to_int()
  let ph = img_rep.pixels_high().to_int()
  let px_w = if pw > 0 { pw } else { bounds.size.width.to_int().max(1) }
  let px_h = if ph > 0 { ph } else { bounds.size.height.to_int().max(1) }
  let scale = (px_w.to_double() / bounds.size.width).max(1.0)
  Ok((rep, px_w, px_h, scale))
}

///|
/// Capture the surface's live content view as `(width, height, scale, rgba8_bytes)`.
pub fn AppKitSurface::capture_frame_rgba(
  self : AppKitSurface,
) -> Result[(Int32, Int32, Double, Bytes), String] {
  let (rep, _px_w, _px_h, scale) = match self.capture_bitmap_rep() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match rep.to_rgba_bytes() {
    Some((rw, rh, rgba)) => {
      let bw = self.root_view.bounds().size.width
      let eff_scale = match self.window {
        Some(win) =>
          match win.content_view() {
            Some(cv) if cv.bounds().size.width > 0.0 =>
              (rw.to_double() / cv.bounds().size.width).max(1.0)
            _ => scale
          }
        None => if bw > 0.0 { (rw.to_double() / bw).max(1.0) } else { scale }
      }
      Ok((rw, rh, eff_scale, rgba))
    }
    None => Err("to_rgba_bytes failed")
  }
}

///|
/// Capture the surface's live content view as `(width, height, scale, png_bytes)`.
pub fn AppKitSurface::capture_frame_png(
  self : AppKitSurface,
) -> Result[(Int32, Int32, Double, Bytes), String] {
  let (rep, px_w, px_h, scale) = match self.capture_bitmap_rep() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  guard rep.representation_using_type(
      @AppKit.NSBitmapImageFileType::png(),
      properties=@Foundation.NSDictionary::new(),
    )
    is Some(png_data) else {
    return Err("png representation failed")
  }
  Ok((px_w, px_h, scale, png_data.to_bytes()))
}

///|
/// Snapshot the live window content view into `publisher`'s global BGRA8
/// `IOSurface` for zero-copy cross-process mirroring.
pub fn AppKitSurface::publish_window_iosurface(
  self : AppKitSurface,
  publisher : AppKitIOSurfacePublisher,
) -> AppKitIOSurfaceFrame? {
  publisher.publish_window(self)
}

///|
/// Programmatically dispatch a typed `ZoomGesture` to `node_id` when `zoom_enabled`
/// is active and the node is enabled.
pub fn AppKitSurface::zoom_node(
  self : AppKitSurface,
  node_id : Int32,
  gesture : @UiHostCore.ZoomGesture,
) -> Bool {
  guard self.nodes.get(node_id) is Some(node) else { return false }
  if node.disabled || !node.zoom_enabled {
    return false
  }
  self.emit_event(node_id, @UiHostCore.HostEvent::zoom(gesture))
  true
}

///|
/// Programmatically dispatch a typed `ZoomGesture` to the node matching `testid`.
pub fn AppKitSurface::zoom_testid(
  self : AppKitSurface,
  testid : String,
  gesture : @UiHostCore.ZoomGesture,
) -> Bool {
  match self.node_by_testid(testid) {
    Some(id) => self.zoom_node(id, gesture)
    None => false
  }
}

///|
/// Capture the window exactly as WindowServer composites it (masks, per-layer
/// shadows, backdrop blur / vibrancy, filters) into a Retina PNG at `path`.
///
/// `capture_window_png` renders through `-[CALayer renderInContext:]`, which skips
/// layer masks, content-less shadow layers and backdrop materials; use this variant
/// for visual-fidelity QA. A process may always read back its own windows, so no
/// Screen-Recording (TCC) permission is involved. The window must be on screen.
/// Returns `false` when `CGWindowListCreateImage` is unavailable on the running OS.
#warnings("-deprecated")
pub fn AppKitSurface::capture_window_composited_png(
  self : AppKitSurface,
  path : String,
) -> Bool {
  if !@CoreGraphics.cg_window_list_create_image_available() {
    return false
  }
  guard self.window is Some(win) else { return false }
  self.flush_batched_frames()
  let wid = win.window_number()
  if wid <= 0L {
    return false
  }
  win.display_if_needed()
  @QuartzCore.CATransaction::flush()
  // `CGRectNull`: capture the window's own bounds.
  let inf = 1.0 / 0.0
  let null_rect = @CoreFoundation.CGRect::new(inf, inf, 0.0, 0.0)
  let img = @CoreGraphics.cg_window_list_create_image(
    null_rect,
    @CoreGraphics.CGWindowListOption::including_window(),
    wid.to_int().reinterpret_as_uint(),
    @CoreGraphics.CGWindowImageOption::bounds_ignore_framing() |
    @CoreGraphics.CGWindowImageOption::best_resolution(),
  ) catch {
    _ => None
  }
  guard img is Some(cg) else { return false }
  cg.with_raw(fn(raw) {
    let rep = @AppKit.NSBitmapImageRep::new_with_cg_image(raw)
    match
      rep.representation_using_type(
        @AppKit.NSBitmapImageFileType::png(),
        properties=@Foundation.NSDictionary::new(),
      ) {
      Some(png_data) => png_data.write_to_file(path, atomically=true)
      None => false
    }
  })
}
