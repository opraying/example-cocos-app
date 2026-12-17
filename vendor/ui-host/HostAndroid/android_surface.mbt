///|
/// Native Android (`android.view` / `android.widget` JNI) host surface for
/// `opraying/ui-native`.
///
/// Maps all `@UiHostCore.NativeKind` widgets and all `NativeProp`s onto real
/// Android `View` / `Widget` objects positioned by `UiNativeReconciler`'s
/// `@Taffy.LayoutTree` engine (`engine_layout = true`) inside
/// `@AndroidWidget.FrameLayout` containers, wraps JNI passes in
/// `@JniRuntime.with_local_frame(512, ...)` so local references never overflow
/// on large flushes, and wires `WindowInsets`, `OnBackInvokedDispatcher`,
/// `AccessibilityManager`, `DisplayMetrics`, `Configuration`, and Activity
/// lifecycle transitions directly into `@UiHostCore.HostDeviceHub`.

///|
fn[T] with_jni_frame(body : () -> T) -> T {
  @JniRuntime.with_local_frame(512, body) catch {
    _ => body()
  }
}

///|
priv enum AndroidWidgetKind {
  AFrame(@AndroidWidget.FrameLayout)
  ADivider(@AndroidView.View)
  AScroll(
    @AndroidWidget.FrameLayout,
    @AndroidWidget.ScrollView,
    @AndroidWidget.HorizontalScrollView,
    @AndroidWidget.FrameLayout,
    @ref.Ref[Bool],
  )
  APopover(
    @AndroidWidget.Button,
    @AndroidWidget.PopupWindow,
    @AndroidWidget.FrameLayout,
    @ref.Ref[@AndroidApp.Dialog?],
  )
  AText(@AndroidWidget.TextView, Bool)
  AImage(
    @AndroidWidget.FrameLayout,
    @AndroidWidget.ImageView,
    @AndroidWidget.TextView,
  )
  AButton(@AndroidWidget.Button)
  ARowButton(@AndroidWidget.FrameLayout)
  ACheckbox(@AndroidWidget.CheckBox)
  ASwitch(@AndroidWidget.Switch)
  ASegmented(
    @AndroidWidget.LinearLayout,
    Array[(String, @AndroidWidget.Button)],
  )
  AMenuButton(@AndroidWidget.Button, Array[(String, String)])
  AEditText(@AndroidWidget.EditText, @ref.Ref[String])
  ASlider(@AndroidWidget.SeekBar)
  AProgress(@AndroidWidget.ProgressBar)
  ARefresh(@AndroidWidget.ProgressBar)
  ACustomView(@AndroidView.View)
}

///|
priv struct AndroidNode {
  widget : AndroidWidgetKind
  mut parent_id : Int32?
  children : Array[Int32]
  listener : @ref.Ref[((@UiHostCore.HostEvent) -> Unit)?]
  syncing : @ref.Ref[Bool]
  disposed : @ref.Ref[Bool]
  // Layout frame tracking (logical dp)
  mut frame_x : Double
  mut frame_y : Double
  mut frame_w : Double
  mut frame_h : Double
  mut has_frame : Bool
  mut last_density : Double
  mut leaf_pad_w : Double
  mut leaf_pad_h : Double
  // Visual style state for GradientDrawable
  mut surface : @UiHostCore.SurfaceToken
  mut corner_radius : Double
  mut has_border : Bool
  mut opacity : Double
  mut transform_base : @FabricStyle.Transform2D
  mut transform_ops : Array[@TailwindTokens.TransformOp]
  mut pressed : Bool
  mut pressed_surface : @UiHostCore.SurfaceToken?
  mut pressed_opacity : Double?
  // Typography & widget state
  mut text_role : @UiHostCore.TextRole
  mut font_size : Double?
  mut font_weight : @UiHostCore.FontWeight?
  mut color_token : @UiHostCore.ColorToken
  mut title : String
  mut symbol : String
  mut selected : String
  mut min_val : Double
  mut max_val : Double
  mut step_val : Double
  mut num_val : Double
  mut indeterminate : Bool
  mut is_open : Bool
  mut popover_w : Double
  mut popover_h : Double
  mut testid : String
  // Gesture state
  mut pan_enabled : Bool
  mut pan_threshold : Double
  mut pan_axis : @UiHostCore.PanAxis
  mut pan_capture : Bool
  mut pan_cancelable : Bool
  mut pan_recognizer : @UiHostCore.PanRecognizer?
  mut touch_bound : Bool
  mut hover_enabled : Bool
  mut tracked_states : UInt32
  mut hover_bound : Bool
  mut focus_bound : Bool
  mut pull_start_y : Double?
  mut pull_triggered : Bool
  mut text_watcher : @AndroidText.TextWatcher?
  /// Last Fabric visuals, re-applied by `restyle_all`.
  mut visuals : @FabricStyle.NodeVisuals?
}

///|
const ANDROID_NODE_TABLE_DENSE_CAP : Int32 = 16384

///|
/// Dense array + sparse overflow node table for `AndroidSurface.nodes`.
priv struct AndroidNodeTable {
  dense : Array[AndroidNode?]
  sparse : Map[Int32, AndroidNode]
}

///|
fn AndroidNodeTable::new() -> AndroidNodeTable {
  { dense: [], sparse: Map([]), }
}

///|
#inline
fn AndroidNodeTable::get(self : AndroidNodeTable, id : Int32) -> AndroidNode? {
  if id >= 0 && id < self.dense.length() {
    self.dense.unsafe_get(id)
  } else {
    self.sparse.get(id)
  }
}

///|
fn AndroidNodeTable::set(
  self : AndroidNodeTable,
  id : Int32,
  node : AndroidNode,
) -> Unit {
  if id >= 0 && id < ANDROID_NODE_TABLE_DENSE_CAP {
    while self.dense.length() <= id {
      self.dense.push(None)
    }
    self.dense[id] = Some(node)
  } else {
    self.sparse[id] = node
  }
}

///|
fn AndroidNodeTable::remove(self : AndroidNodeTable, id : Int32) -> Unit {
  if id >= 0 && id < self.dense.length() {
    if self.dense.unsafe_get(id) is Some(_) {
      self.dense[id] = None
      while self.dense.length() > 0 &&
            self.dense.unsafe_get(self.dense.length() - 1) is None {
        ignore(self.dense.pop())
      }
    }
  } else {
    self.sparse.remove(id)
  }
}

///|
fn AndroidNodeTable::clear(self : AndroidNodeTable) -> Unit {
  self.dense.clear()
  self.sparse.clear()
}

///|
#locals(f)
fn AndroidNodeTable::each(
  self : AndroidNodeTable,
  f : (Int32, AndroidNode) -> Unit,
) -> Unit {
  for i = 0; i < self.dense.length(); i = i + 1 {
    match self.dense.unsafe_get(i) {
      Some(node) => f(i, node)
      None => ()
    }
  }
  for id, node in self.sparse {
    f(id, node)
  }
}

///|
/// Native Android host surface backing `@HostDriverCore.HostOps[Int32]`.
pub struct AndroidSurface {
  priv activity : @AndroidApp.Activity
  priv root_frame : @AndroidWidget.FrameLayout
  priv mut next_id : Int32
  priv free_node_ids : Array[Int32]
  priv nodes : AndroidNodeTable
  priv testids : Map[String, Int32]
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut density : Double
  priv mut dark_mode : Bool
  priv mut appearance : Bool?
  priv mut is_rtl : Bool
  priv mut safe_insets : @UiHostCore.Insets
  priv mut device_hub : @UiHostCore.HostDeviceHub?
  priv env_listeners : Array[(Bool, Bool, @UiHostCore.Insets) -> Unit]
  priv mut share_handler : ((String) -> Bool)?
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  // Paint overrides of animating nodes (`android_presentation.mbt`).
  priv presentation_paints : Map[Int32, AndroidPresentationPaint]
  priv mut relayout_cb : (() -> Unit)?
  priv mut back_callback : @AndroidWindow.OnBackInvokedCallback?
  priv mut window_focus_listener : @AndroidView.ViewTreeObserver_OnWindowFocusChangeListener?
  priv mut closed : Bool
}

///|
fn AndroidNode::outer_view(self : AndroidNode) -> @AndroidView.View {
  match self.widget {
    AFrame(fl) => fl.as_view()
    ADivider(v) => v
    AScroll(outer, _, _, _, _) => outer.as_view()
    APopover(btn, _, _, _) => btn.as_view()
    AText(tv, _) => tv.as_view()
    AImage(fl, _, _) => fl.as_view()
    AButton(btn) => btn.as_view()
    ARowButton(fl) => fl.as_view()
    ACheckbox(cb) => cb.as_view()
    ASwitch(sw) => sw.as_view()
    ASegmented(ll, _) => ll.as_view()
    AMenuButton(btn, _) => btn.as_view()
    AEditText(et, _) => et.as_view()
    ASlider(sb) => sb.as_view()
    AProgress(pb) => pb.as_view()
    ARefresh(pb) => pb.as_view()
    ACustomView(v) => v
  }
}

///|
fn AndroidNode::container_frame(
  self : AndroidNode,
) -> @AndroidWidget.FrameLayout? {
  match self.widget {
    AFrame(fl) => Some(fl)
    AScroll(_, _, _, inner, _) => Some(inner)
    APopover(_, _, inner, _) => Some(inner)
    ARowButton(fl) => Some(fl)
    _ => None
  }
}

///|
fn emit_node_event(
  disposed : @ref.Ref[Bool],
  syncing : @ref.Ref[Bool],
  listener : @ref.Ref[((@UiHostCore.HostEvent) -> Unit)?],
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if disposed.val || syncing.val {
    return
  }
  match listener.val {
    Some(cb) => cb(ev)
    None => ()
  }
}

///|
fn new_android_node(widget : AndroidWidgetKind) -> AndroidNode {
  {
    widget,
    parent_id: None,
    children: [],
    listener: @ref.Ref(None),
    syncing: @ref.Ref(false),
    disposed: @ref.Ref(false),
    frame_x: 0.0,
    frame_y: 0.0,
    frame_w: 0.0,
    frame_h: 0.0,
    has_frame: false,
    last_density: 0.0,
    leaf_pad_w: 0.0,
    leaf_pad_h: 0.0,
    surface: @UiHostCore.SurfaceToken::None,
    corner_radius: 0.0,
    has_border: false,
    opacity: 1.0,
    transform_base: @FabricStyle.Transform2D::identity(),
    transform_ops: [],
    pressed: false,
    pressed_surface: None,
    pressed_opacity: None,
    text_role: @UiHostCore.TextRole::Body,
    font_size: None,
    font_weight: None,
    color_token: @UiHostCore.ColorToken::Primary,
    title: "",
    symbol: "",
    selected: "",
    min_val: 0.0,
    max_val: 1.0,
    step_val: 0.01,
    num_val: 0.0,
    indeterminate: false,
    is_open: false,
    popover_w: 320.0,
    popover_h: 240.0,
    testid: "",
    pan_enabled: false,
    pan_threshold: 8.0,
    pan_axis: @UiHostCore.PanAxis::Any,
    pan_capture: false,
    pan_cancelable: true,
    pan_recognizer: None,
    touch_bound: false,
    hover_enabled: false,
    tracked_states: 0U,
    hover_bound: false,
    focus_bound: false,
    pull_start_y: None,
    pull_triggered: false,
    text_watcher: None,
    visuals: None,
  }
}

///|
fn read_activity_density_and_dark(
  activity : @AndroidApp.Activity,
) -> (Double, Bool, @UiHostCore.LayoutDirection, Double, Double) {
  let mut density = 1.0
  let mut vw = 412.0
  let mut vh = 915.0
  let mut dark = false
  let mut dir = @UiHostCore.LayoutDirection::Ltr
  let res = activity.resources()
  match res.display_metrics() {
    Some(dm) => {
      let d = dm.get_density().to_double()
      if d > 0.0 {
        density = d
      }
      let wp = dm.get_width_pixels()
      let hp = dm.get_height_pixels()
      if wp > 0 {
        vw = px_to_dp(wp, density)
      }
      if hp > 0 {
        vh = px_to_dp(hp, density)
      }
    }
    None => ()
  }
  match res.configuration() {
    Some(cfg) => {
      let night = cfg.get_ui_mode() &
        @AndroidContentRes.Configuration_UI_MODE_NIGHT_MASK
      dark = night == @AndroidContentRes.Configuration_UI_MODE_NIGHT_YES
      if cfg.layout_direction() == 1 {
        dir = @UiHostCore.LayoutDirection::Rtl
      }
    }
    None => ()
  }
  (density, dark, dir, vw, vh)
}

///|
fn read_accessibility_state(
  activity : @AndroidApp.Activity,
) -> @UiHostCore.AccessibilityState {
  let mut screen_reader = false
  match
    activity.get_system_service(@AndroidContent.Context_ACCESSIBILITY_SERVICE) {
    Some(obj) =>
      match @AndroidViewAccessibility.AccessibilityManager::cast(obj) {
        Some(am) =>
          screen_reader = am.is_enabled() && am.is_touch_exploration_enabled()
        None => ()
      }
    None => ()
  }
  let anim_scale = @AndroidProvider.Settings_Global::get_float_float(
    activity.content_resolver(),
    @AndroidProvider.Settings_Global_ANIMATOR_DURATION_SCALE,
    1.0,
  )
  let reduce_motion = anim_scale <= 0.0
  { reduce_motion, screen_reader, bold_text: false, high_contrast: false, }
}

///|
/// Create a new `AndroidSurface` hosting a root `@AndroidWidget.FrameLayout`
/// attached to `activity`.
pub fn AndroidSurface::new(
  activity : @AndroidApp.Activity,
  device_hub? : @UiHostCore.HostDeviceHub,
) -> AndroidSurface {
  with_jni_frame(fn() {
    let (density, dark_mode, direction, vw, vh) = read_activity_density_and_dark(
      activity,
    )
    let root_frame = @AndroidWidget.FrameLayout::new(activity)
    let root_lp = @AndroidWidget.FrameLayout_LayoutParams::new(
      @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
      @AndroidView.ViewGroup_LayoutParams_MATCH_PARENT,
    )
    root_frame.set_layout_params(root_lp)
    root_frame.set_background_color(surface_argb(Window, dark=dark_mode))
    @AndroidView.configure_edge_to_edge(
      activity.window(),
      light_status_bar=!dark_mode,
      light_nav_bar=!dark_mode,
    )
    activity.set_content_view(root_frame.as_view())

    let root_node = new_android_node(AFrame(root_frame))
    root_node.surface = @UiHostCore.SurfaceToken::Window
    let nodes = AndroidNodeTable::new()
    nodes.set(0, root_node)
    let surface : AndroidSurface = {
      activity,
      root_frame,
      next_id: 1,
      free_node_ids: [],
      nodes,
      testids: Map([]),
      custom_views: Map([]),
      density,
      dark_mode,
      appearance: None,
      is_rtl: direction == Rtl,
      safe_insets: @UiHostCore.Insets::zero(),
      device_hub,
      env_listeners: [],
      share_handler: None,
      motion_ops: None,
      presentation_paints: Map([]),
      relayout_cb: None,
      back_callback: None,
      window_focus_listener: None,
      closed: false,
    }
    match device_hub {
      Some(hub) => {
        hub.set_color_scheme(if dark_mode { Dark } else { Light })
        hub.set_layout_direction(direction)
        hub.set_dimensions({ width: vw, height: vh, scale: density, })
        hub.set_safe_area(surface.safe_insets)
        hub.set_accessibility(read_accessibility_state(activity))
        hub.set_app_state(Active)
        hub.apply(window_focus_device_change(activity.has_window_focus()))
      }
      None => ()
    }
    surface.attach_system_listeners()
    surface.register_system_views()
    surface
  })
}

///|
/// Attach a `@UiHostCore.HostDeviceHub` to this Android surface so viewport metrics,
/// `WindowInsets` safe-area insets, dark mode, RTL direction, accessibility,
/// and window focus (`WindowActive`) stay synchronized.
pub fn AndroidSurface::attach_device_hub(
  self : AndroidSurface,
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  self.device_hub = Some(hub)
  let (vw, vh, scale) = self.viewport_size()
  hub.set_color_scheme(if self.dark_mode { Dark } else { Light })
  hub.set_layout_direction(if self.is_rtl { Rtl } else { Ltr })
  hub.set_dimensions({ width: vw, height: vh, scale, })
  hub.set_safe_area(self.safe_insets)
  with_jni_frame(fn() {
    hub.apply(window_focus_device_change(self.activity.has_window_focus()))
  })
}

///|
/// Map Android window focus (`onWindowFocusChanged`) onto the hub's
/// window-active flag: the activity window loses focus to dialogs, the
/// notification shade, or another app in multi-window mode.
fn window_focus_device_change(has_focus : Bool) -> @UiHostCore.DeviceChange {
  WindowActive(has_focus)
}

///|
fn AndroidSurface::notify_env_change(self : AndroidSurface) -> Unit {
  if self.closed {
    return
  }
  for cb in self.env_listeners {
    cb(self.dark_mode, self.is_rtl, self.safe_insets)
  }
}

///|
fn AndroidSurface::attach_system_listeners(self : AndroidSurface) -> Unit {
  // 1. WindowInsets listener (systemBars + IME keyboard height -> DeviceHub + relayout)
  try {
    let insets_listener = @AndroidView.View_OnApplyWindowInsetsListener::implement(fn(
        _view,
        insets,
      ) {
        if self.closed {
          return insets
        }
        let (in_l, in_t, in_r, in_b, ime_b) = if @AndroidView.WindowInsets::get_insets_available() &&
          @AndroidView.WindowInsets_Type::system_bars_available() &&
          @AndroidView.WindowInsets_Type::ime_available() {
          try {
            let bars = insets.get_insets(
              @AndroidView.WindowInsets_Type::system_bars(),
            )
            let ime = insets.get_insets(@AndroidView.WindowInsets_Type::ime())
            (
              bars.get_left(),
              bars.get_top(),
              bars.get_right(),
              bars.get_bottom(),
              ime.get_bottom(),
            )
          } catch {
            _ =>
              (
                insets.system_window_inset_left(),
                insets.system_window_inset_top(),
                insets.system_window_inset_right(),
                insets.system_window_inset_bottom(),
                0,
              )
          }
        } else {
          (
            insets.system_window_inset_left(),
            insets.system_window_inset_top(),
            insets.system_window_inset_right(),
            insets.system_window_inset_bottom(),
            0,
          )
        }
        let d = self.density
        self.root_frame.as_view().set_padding(in_l, in_t, in_r, in_b)
        // System bar insets are already consumed by `root_frame` padding so
        // child nodes (including `titlebar_safe_area`) do not double-inset.
        self.safe_insets = @UiHostCore.Insets::zero()
        let kb_px = if ime_b > in_b { ime_b - in_b } else { 0 }
        let kb_dp = px_to_dp(kb_px, d)
        match self.device_hub {
          Some(hub) => {
            hub.set_safe_area(self.safe_insets)
            hub.set_keyboard({
              visible: kb_dp > 0.0,
              height: kb_dp,
              animation_duration_ms: 250.0,
            })
          }
          None => ()
        }
        self.notify_env_change()
        match self.relayout_cb {
          Some(cb) => cb()
          None => ()
        }
        insets
      },
    )
    self.root_frame.set_on_apply_window_insets_listener(insets_listener)
    self.root_frame.request_apply_insets()
  } catch {
    _ => ()
  }

  // 2. Layout change listener (orientation / split-screen resize -> DeviceHub + relayout)
  try {
    let layout_listener = @AndroidView.View_OnLayoutChangeListener::implement(fn(
      _v,
      left,
      top,
      right,
      bottom,
      old_left,
      old_top,
      old_right,
      old_bottom,
    ) {
      if self.closed {
        return
      }
      let v = self.root_frame.as_view()
      let w_px = (right - left - v.padding_left() - v.padding_right()).max(0)
      let h_px = (bottom - top - v.padding_top() - v.padding_bottom()).max(0)
      let old_w = old_right - old_left
      let old_h = old_bottom - old_top
      if w_px > 0 &&
        h_px > 0 &&
        (right - left != old_w || bottom - top != old_h) {
        let vw = px_to_dp(w_px, self.density)
        let vh = px_to_dp(h_px, self.density)
        match self.device_hub {
          Some(hub) =>
            hub.set_dimensions({ width: vw, height: vh, scale: self.density, })
          None => ()
        }
        match self.relayout_cb {
          Some(cb) => cb()
          None => ()
        }
      }
    })
    self.root_frame.add_on_layout_change_listener(layout_listener)
  } catch {
    _ => ()
  }

  // 3. Window focus (ViewTreeObserver.OnWindowFocusChangeListener -> DeviceHub WindowActive)
  try {
    let focus_listener = @AndroidView.ViewTreeObserver_OnWindowFocusChangeListener::implement(fn(
        has_focus,
      ) {
        if self.closed {
          return
        }
        match self.device_hub {
          Some(hub) => hub.apply(window_focus_device_change(has_focus))
          None => ()
        }
      },
    )
    match self.root_frame.as_view().view_tree_observer() {
      Some(vto) => {
        vto.add_on_window_focus_change_listener(focus_listener)
        self.window_focus_listener = Some(focus_listener)
      }
      None => ()
    }
  } catch {
    _ => ()
  }

  // 4. Predictive Back / BackHandler (Android 13+ OnBackInvokedDispatcher -> DeviceHub)
  if @AndroidApp.Activity::on_back_invoked_dispatcher_available() &&
    @AndroidWindow.OnBackInvokedDispatcher::register_on_back_invoked_callback_available() {
    try {
      let dispatcher = self.activity.on_back_invoked_dispatcher()
      let back_cb = @AndroidWindow.OnBackInvokedCallback::implement(fn() {
        ignore(self.handle_back_pressed())
      })
      dispatcher.register_on_back_invoked_callback(
        @AndroidWindow.OnBackInvokedDispatcher_PRIORITY_DEFAULT,
        back_cb,
      )
      self.back_callback = Some(back_cb)
    } catch {
      _ => ()
    }
  }
}

///|
/// Register a custom native view implementation (`define_view`) for
/// `NativeKind::Custom(name)`.
pub fn AndroidSurface::define_view(
  self : AndroidSurface,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn AndroidSurface::has_custom_view(
  self : AndroidSurface,
  name : String,
) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn AndroidSurface::custom_view_names(
  self : AndroidSurface,
) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for AndroidSurface with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for AndroidSurface with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for AndroidSurface with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Wrap an arbitrary `@AndroidView.View` into a managed `AndroidSurface` node
/// ID for use inside `CustomViewSpec::create`.
fn AndroidSurface::alloc_node_id(self : AndroidSurface) -> Int32 {
  if !self.free_node_ids.is_empty() {
    self.free_node_ids.pop().unwrap()
  } else {
    let id = self.next_id
    self.next_id += 1
    id
  }
}

///|
pub fn AndroidSurface::register_view(
  self : AndroidSurface,
  view : @AndroidView.View,
) -> Int32 {
  let id = self.alloc_node_id()
  self.nodes.set(id, new_android_node(ACustomView(view)))
  id
}

///|
/// Register an optional custom share handler overriding Android's `ACTION_SEND`
/// chooser `Intent`.
pub fn AndroidSurface::set_share_handler(
  self : AndroidSurface,
  handler : ((String) -> Bool)?,
) -> Unit {
  self.share_handler = handler
}

///|
/// Return the root node identifier (`0`).
pub fn AndroidSurface::root_id(self : AndroidSurface) -> Int32 {
  ignore(self)
  0
}

///|
/// Return the display density multiplier read from `DisplayMetrics`.
pub fn AndroidSurface::density(self : AndroidSurface) -> Double {
  self.density
}

///|
/// Return `true` when Android dark mode (`UI_MODE_NIGHT_YES`) is active.
pub fn AndroidSurface::is_dark(self : AndroidSurface) -> Bool {
  self.dark_mode
}

///|
/// Look up the host node ID registered with `testid`, if present.
pub fn AndroidSurface::node_by_testid(
  self : AndroidSurface,
  testid : String,
) -> Int32? {
  self.testids.get(testid)
}

///|
/// Return the underlying `@AndroidView.View` for host node `id`, if present.
pub fn AndroidSurface::view_of(
  self : AndroidSurface,
  id : Int32,
) -> @AndroidView.View? {
  match self.nodes.get(id) {
    Some(node) => Some(node.outer_view())
    None => None
  }
}

///|
/// Dispatch a hardware/gesture Back press through `DeviceHub::trigger_back()`.
/// Finishes the `Activity` when no MoonBit handler consumes the event.
pub fn AndroidSurface::handle_back_pressed(self : AndroidSurface) -> Bool {
  if self.closed {
    return false
  }
  let handled = match self.device_hub {
    Some(hub) => hub.trigger_back()
    None => false
  }
  if !handled {
    with_jni_frame(fn() { self.activity.finish() })
  }
  handled
}

///|
/// Notify `DeviceHub` that the hosting `Activity` resumed into the foreground
/// and refresh accessibility / configuration state.
pub fn AndroidSurface::on_resume(self : AndroidSurface) -> Unit {
  if self.closed {
    return
  }
  with_jni_frame(fn() {
    let (density, dark, dir, vw, vh) = read_activity_density_and_dark(
      self.activity,
    )
    self.density = density
    let dark = self.appearance.unwrap_or(dark)
    self.dark_mode = dark
    self.is_rtl = dir == Rtl
    match self.device_hub {
      Some(hub) => {
        hub.set_color_scheme(if dark { Dark } else { Light })
        hub.set_layout_direction(dir)
        hub.set_dimensions({ width: vw, height: vh, scale: density, })
        hub.set_safe_area(self.safe_insets)
        hub.set_accessibility(read_accessibility_state(self.activity))
        hub.set_app_state(Active)
      }
      None => ()
    }
    self.notify_env_change()
  })
}

///|
/// Force the light (`Some(false)`) or dark (`Some(true)`) appearance, or
/// follow the system again (`None`): window background, system-bar icons,
/// the hub's colour scheme and every environment listener (the session
/// re-resolves its tokens).
pub fn AndroidSurface::set_appearance(
  self : AndroidSurface,
  dark : Bool?,
) -> Unit {
  if self.closed {
    return
  }
  self.appearance = dark
  with_jni_frame(fn() {
    let d = match dark {
      Some(d) => d
      None => read_activity_density_and_dark(self.activity).1
    }
    if d == self.dark_mode {
      return
    }
    self.dark_mode = d
    self.root_frame.set_background_color(surface_argb(Window, dark=d))
    self.restyle_all()
    @AndroidView.configure_edge_to_edge(
      self.activity.window(),
      light_status_bar=!d,
      light_nav_bar=!d,
    )
    match self.device_hub {
      Some(hub) => hub.set_color_scheme(if d { Dark } else { Light })
      None => ()
    }
    self.notify_env_change()
  })
}

///|
/// Notify `DeviceHub` that the hosting `Activity` paused (`Inactive`).
pub fn AndroidSurface::on_pause(self : AndroidSurface) -> Unit {
  match self.device_hub {
    Some(hub) => hub.set_app_state(Inactive)
    None => ()
  }
}

///|
/// Notify `DeviceHub` that the hosting `Activity` moved to the background.
pub fn AndroidSurface::on_stop(self : AndroidSurface) -> Unit {
  match self.device_hub {
    Some(hub) => hub.set_app_state(Background)
    None => ()
  }
}

///|
/// Dispose listeners, dismiss any open popups/dialogs, and detach the surface.
pub fn AndroidSurface::close(self : AndroidSurface) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  self.relayout_cb = None
  self.env_listeners.clear()
  with_jni_frame(fn() {
    self.nodes.each(fn(_id, node) {
      node.disposed.val = true
      node.listener.val = None
      match node.widget {
        APopover(_, pop, _, dlg_ref) => {
          pop.dismiss()
          match dlg_ref.val {
            Some(dlg) => {
              dlg.dismiss()
              dlg_ref.val = None
            }
            None => ()
          }
        }
        _ => ()
      }
    })
    self.root_frame.remove_all_views()
    self.nodes.clear()
    self.free_node_ids.clear()
    self.testids.clear()
    match self.back_callback {
      Some(cb) => {
        if @AndroidApp.Activity::on_back_invoked_dispatcher_available() {
          try {
            let dispatcher = self.activity.on_back_invoked_dispatcher()
            dispatcher.unregister_on_back_invoked_callback(cb)
          } catch {
            _ => ()
          }
        }
        self.back_callback = None
      }
      None => ()
    }
    match self.window_focus_listener {
      Some(listener) => {
        match self.root_frame.as_view().view_tree_observer() {
          Some(vto) if vto.is_alive() =>
            vto.remove_on_window_focus_change_listener(listener)
          _ => ()
        }
        self.window_focus_listener = None
      }
      None => ()
    }
  })
}

///|
fn AndroidSurface::px(self : AndroidSurface, dp : Double) -> Int32 {
  dp_to_px(dp, self.density)
}
