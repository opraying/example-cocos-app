///|
/// Pure-MoonBit iOS / iPadOS / visionOS UIKit host backend (`UIKitSurface`)
/// implementing `@HostDriverCore.HostOps[Int32]` with pure frame-driven
/// `opraying/taffy` layout (`engine_layout = true`), Light/Dark `UIUserInterfaceStyle`
/// semantic tokens, SF Symbols, controlled `UITextField` IME guards, 60fps
/// animation frames, gestures, haptics, `DeviceHub` integration, E2E helpers,
/// and Retina PNG capture via `UIGraphicsImageRenderer`.

///|
priv struct UIKitNode {
  id : Int32
  kind : @UiHostCore.NativeKind
  view : @UIKit.UIView
  content_view : @UIKit.UIView
  scroll_view : @UIKit.UIScrollView?
  label : @UIKit.UILabel?
  field : @UIKit.UITextField?
  button : @UIKit.UIButton?
  switch_ : @UIKit.UISwitch?
  image_view : @UIKit.UIImageView?
  segmented : @UIKit.UISegmentedControl?
  slider : @UIKit.UISlider?
  progress : @UIKit.UIProgressView?
  spinner : @UIKit.UIActivityIndicatorView?
  refresh : @UIKit.UIRefreshControl?
  mut popover_overlay : @UIKit.UIView?
  mut popover_backdrop : @UIKit.UIButton?
  mut pan_recognizer_gr : @UIKit.UIPanGestureRecognizer?
  mut pan_recognizer_sub : @Objc2Runtime.Subscription?
  mut pan_threshold : Double
  mut pan_tap_gr : @UIKit.UITapGestureRecognizer?
  mut pan_tap_sub : @Objc2Runtime.Subscription?
  mut pan_enabled : Bool
  mut pan_axis : @UiHostCore.PanAxis
  mut pan_cancelable : Bool
  mut pan_active : Bool
  mut pan_last_loc : (Double, Double)
  mut target_scroll_x : Double?
  mut target_scroll_y : Double?
  mut has_last_scroll : Bool
  mut last_scroll_x : Double
  mut last_scroll_y : Double
  mut hover_enabled : Bool
  mut is_hovered : Bool
  mut tracked_states : UInt32
  mut hover_recognizer_gr : @UIKit.UIHoverGestureRecognizer?
  mut hover_recognizer_sub : @Objc2Runtime.Subscription?
  /// `input_enabled` (`uikit_input.mbt`).
  mut input_enabled : Bool
  mut input_wheel : @UiHostCore.WheelCapture
  mut input : @UiHostCore.InputStream?
  input_grs : Array[@UIKit.UIGestureRecognizer]
  input_subs : Array[@Objc2Runtime.Subscription]
  mut input_delegate : @Objc2Runtime.Object?
  mut surface_token : @UiHostCore.SurfaceToken
  mut pressed_surface : @UiHostCore.SurfaceToken
  mut pressed_opacity : Double
  mut is_pressed : Bool
  mut corner_radius : Double
  mut corner_curve : @TailwindTokens.CornerCurve
  mut corner_mask : @Objc2Runtime.Bitflags[@QuartzCore.CACornerMask]
  mut clips_to_bounds : Bool
  mut has_border : Bool
  mut insets : @UiHostCore.Insets
  mut popover_width : Double
  mut popover_height : Double
  mut want_open : Bool
  mut popover_shown : Bool
  mut items : Array[(String, String)]
  mut selected_id : String
  mut text_role : @UiHostCore.TextRole
  mut font_size : Double
  mut font_weight : @UiHostCore.FontWeight?
  mut text_max_lines : Int32
  mut color : @UiHostCore.ColorToken
  mut button_variant : String
  mut button_title : String
  mut button_symbol : String
  mut checked : Bool
  mut disabled : Bool
  mut is_hidden : Bool
  mut last_text_value : String
  mut slider_min : Double
  mut slider_max : Double
  mut slider_step : Double
  mut num_value : Double
  mut indeterminate : Bool
  mut last_x : Double
  mut last_y : Double
  mut last_w : Double
  mut last_h : Double
  mut has_frame : Bool
  mut last_applied_eff_radius : Double
  mut last_applied_continuous : Bool
  mut opacity : Double
  mut applied_alpha : Double
  mut bg_rgba : UInt32
  mut translate_x : Double
  mut translate_y : Double
  mut scale_x : Double
  mut scale_y : Double
  mut rotate_deg : Double
  mut transform_ops : Array[@TailwindTokens.TransformOp]
  mut transform_origin : String?
  mut pointer_events_none : Bool
  mut border_sides_spec : @TailwindTokens.BorderSides?
  mut border_layers : FixedArray[@QuartzCore.CALayer?]?
  mut shadows_spec : Array[@TailwindTokens.BoxShadowSpec]
  mut outline_spec : @TailwindTokens.OutlineSpec?
  mut outline_layer : @QuartzCore.CAShapeLayer?
  mut gradient_spec : @TailwindTokens.GradientSpec?
  mut gradient_layer : @QuartzCore.CAGradientLayer?
  mut backdrop_view : @UIKit.UIVisualEffectView?
  mut has_backdrop_blur : Bool
  mut image_intrinsic_w : Double
  mut image_intrinsic_h : Double
  mut parent_id : Int32
  children : Array[Int32]
  mut testid : String
  props : Map[String, @UiHostCore.HostProp]
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  applying : Ref[Bool]
  subs : Array[@Objc2Runtime.Subscription]
  mut visuals_applied : Bool
  mut visuals_active : Bool
  mut label_text : String
  mut label_lines : Int32
  mut has_visual_font : Bool
  mut visual_font_size : Double
  mut visual_font_weight : Int32
  mut visual_font_family : String?
  mut visual_italic : Bool
  mut unwrapped_w : Double
  mut unwrapped_h : Double
  mut last_wrap_avail : Double
  mut last_wrap_w : Double
  mut last_wrap_h : Double
}

///|
const UIKIT_NODE_TABLE_DENSE_CAP : Int32 = 16384

///|
const UIKIT_TEXT_MEASURE_HALF_CAP : Int32 = 2048

///|
/// Dense array + sparse overflow node table for `UIKitSurface.nodes`.
priv struct UIKitNodeTable {
  dense : Array[UIKitNode?]
  sparse : Map[Int32, UIKitNode]
  mut count : Int32
}

///|
fn UIKitNodeTable::new() -> UIKitNodeTable {
  { dense: [], sparse: Map([]), count: 0, }
}

///|
#inline
fn UIKitNodeTable::get(self : UIKitNodeTable, id : Int32) -> UIKitNode? {
  if id >= 0 && id < self.dense.length() {
    self.dense.unsafe_get(id)
  } else {
    self.sparse.get(id)
  }
}

///|
fn UIKitNodeTable::set(
  self : UIKitNodeTable,
  id : Int32,
  node : UIKitNode,
) -> Unit {
  if id >= 0 && id < UIKIT_NODE_TABLE_DENSE_CAP {
    while self.dense.length() <= id {
      self.dense.push(None)
    }
    if self.dense.unsafe_get(id) is None {
      self.count += 1
    }
    self.dense[id] = Some(node)
  } else {
    if !self.sparse.contains(id) {
      self.count += 1
    }
    self.sparse[id] = node
  }
}

///|
fn UIKitNodeTable::remove(self : UIKitNodeTable, id : Int32) -> Unit {
  if id >= 0 && id < self.dense.length() {
    if self.dense.unsafe_get(id) is Some(_) {
      self.dense[id] = None
      self.count -= 1
      while self.dense.length() > 0 &&
            self.dense.unsafe_get(self.dense.length() - 1) is None {
        ignore(self.dense.pop())
      }
    }
  } else if self.sparse.contains(id) {
    self.sparse.remove(id)
    self.count -= 1
  }
}

///|
#inline
fn UIKitNodeTable::length(self : UIKitNodeTable) -> Int32 {
  self.count
}

///|
#locals(f)
fn UIKitNodeTable::each(
  self : UIKitNodeTable,
  f : (Int32, UIKitNode) -> Unit,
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
#derive(Eq, Hash)
priv struct UIKitTextMeasureKey {
  text : String
  is_paragraph : Bool
  avail_q : Int64
  pad_w_q : Int64
  pad_h_q : Int64
  scale_q : Int64
  text_role_tag : Int32
  font_size_bits : Int64
  font_weight_tag : Int32
  label_lines : Int32
  has_visual_font : Bool
  visual_font_family : String?
  visual_italic : Bool
}

///|
#derive(Eq, Hash)
priv struct UIKitFontKey {
  size_bits : Int64
  weight : Int32
  family : String
  italic : Bool
}

///|
/// Live iOS / iPadOS / visionOS UIKit host surface driving a `UIWindow` for
/// `opraying/ui-native`.
pub struct UIKitSurface {
  priv window : @UIKit.UIWindow
  priv root_view : @UIKit.UIView
  priv nodes : UIKitNodeTable
  priv by_testid : Map[String, Int32]
  priv next_node_id : Ref[Int32]
  priv free_node_ids : Array[Int32]
  priv mut window_title : String
  priv mut last_clipboard : String
  priv mut last_shared : String
  priv mut vibrate_count : Int32
  priv mut status_bar_style : @UiHostCore.StatusBarStyle
  priv mut appearance_override : Bool?
  priv mut focused_node : Int32?
  priv mut flush_cb : (() -> Unit)?
  priv mut flush_waker : @Objc2Runtime.MainLoopWaker?
  priv mut frame_cb : ((Double) -> Unit)?
  priv mut frame_sub : @Objc2Runtime.Subscription?
  priv font_cache : Map[UIKitFontKey, @UIKit.UIFont]
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  priv mut share_handler : ((String) -> Bool)?
  priv mut device_hub : @UiHostCore.HostDeviceHub?
  priv env_listeners : Array[(Bool, Bool, Bool, @UiHostCore.Insets) -> Unit]
  priv mut style_sub_attached : Bool
  priv window_subs : Array[@Objc2Runtime.Subscription]
  priv pending_scrolls : Array[(Int32, Double, Double)]
  priv open_popovers : Array[Int32]
  priv mut display_scale_val : Double
  priv mut text_measure_hot : Map[UIKitTextMeasureKey, (Double, Double)]
  priv mut text_measure_warm : Map[UIKitTextMeasureKey, (Double, Double)]
  priv mut closed : Bool
}

///|
fn make_base_node(
  id : Int32,
  kind : @UiHostCore.NativeKind,
  view : @UIKit.UIView,
  content_view? : @UIKit.UIView,
) -> UIKitNode {
  {
    id,
    kind,
    view,
    content_view: content_view.unwrap_or(view),
    scroll_view: None,
    label: None,
    field: None,
    button: None,
    switch_: None,
    image_view: None,
    segmented: None,
    slider: None,
    progress: None,
    spinner: None,
    refresh: None,
    popover_overlay: None,
    popover_backdrop: None,
    pan_recognizer_gr: None,
    pan_recognizer_sub: None,
    pan_threshold: 10.0,
    pan_tap_gr: None,
    pan_tap_sub: None,
    pan_enabled: false,
    pan_axis: Any,
    pan_cancelable: true,
    pan_active: false,
    pan_last_loc: (0.0, 0.0),
    target_scroll_x: None,
    target_scroll_y: None,
    has_last_scroll: false,
    last_scroll_x: 0.0,
    last_scroll_y: 0.0,
    hover_enabled: false,
    is_hovered: false,
    tracked_states: 0U,
    hover_recognizer_gr: None,
    hover_recognizer_sub: None,
    input_enabled: false,
    input_wheel: Horizontal,
    input: None,
    input_grs: [],
    input_subs: [],
    input_delegate: None,
    surface_token: None,
    pressed_surface: None,
    pressed_opacity: 1.0,
    is_pressed: false,
    corner_radius: 0.0,
    corner_curve: Circular,
    corner_mask: all_ca_corners(),
    clips_to_bounds: false,
    has_border: false,
    insets: @UiHostCore.Insets::zero(),
    popover_width: 290.0,
    popover_height: 200.0,
    want_open: false,
    popover_shown: false,
    items: [],
    selected_id: "",
    text_role: Body,
    font_size: 0.0,
    font_weight: None,
    text_max_lines: 0,
    color: Primary,
    button_variant: "",
    button_title: "",
    button_symbol: "",
    checked: false,
    disabled: false,
    is_hidden: false,
    last_text_value: "",
    slider_min: 0.0,
    slider_max: 1.0,
    slider_step: 0.0,
    num_value: 0.0,
    indeterminate: false,
    last_x: 0.0,
    last_y: 0.0,
    last_w: 0.0,
    last_h: 0.0,
    has_frame: false,
    last_applied_eff_radius: -1.0,
    last_applied_continuous: false,
    opacity: 1.0,
    applied_alpha: 1.0,
    bg_rgba: 0U,
    translate_x: 0.0,
    translate_y: 0.0,
    scale_x: 1.0,
    scale_y: 1.0,
    rotate_deg: 0.0,
    transform_ops: [],
    transform_origin: None,
    pointer_events_none: false,
    border_sides_spec: None,
    border_layers: None,
    shadows_spec: [],
    outline_spec: None,
    outline_layer: None,
    gradient_spec: None,
    gradient_layer: None,
    backdrop_view: None,
    has_backdrop_blur: false,
    image_intrinsic_w: 0.0,
    image_intrinsic_h: 0.0,
    parent_id: -1,
    children: [],
    testid: "",
    props: Map([]),
    listener: None,
    applying: { val: false, },
    subs: [],
    visuals_applied: false,
    visuals_active: false,
    label_text: "",
    label_lines: if kind == Paragraph {
      0
    } else {
      1
    },
    has_visual_font: false,
    visual_font_size: 0.0,
    visual_font_weight: 0,
    visual_font_family: None,
    visual_italic: false,
    unwrapped_w: -1.0,
    unwrapped_h: -1.0,
    last_wrap_avail: -1.0,
    last_wrap_w: -1.0,
    last_wrap_h: -1.0,
  }
}

///|
/// Create a `UIWindow` configured with a root `UIViewController` and semantic
/// `systemBackgroundColor` for hosting a `UIKitSurface`.
pub fn make_uikit_window(
  width~ : Double = 1024.0,
  height~ : Double = 768.0,
) -> @UIKit.UIWindow {
  let frame = @CoreFoundation.CGRect::new(0.0, 0.0, width, height)
  let win = @UIKit.UIWindow::new_with_frame(frame)
  let vc = @UIKit.UIViewController::new()
  let root_v = @UIKit.UIView::new_with_frame(frame)
  root_v.set_background_color(Some(@UIKit.UIColor::system_background_color()))
  vc.set_view(Some(root_v))
  win.set_root_view_controller(Some(vc))
  win
  .as_uiview()
  .set_background_color(Some(@UIKit.UIColor::system_background_color()))
  win
}

///|
/// Create a new `UIKitSurface` attached to `window`.
pub fn UIKitSurface::new(window : @UIKit.UIWindow) -> UIKitSurface {
  let win_view = window.as_uiview()
  let bounds = win_view.bounds()
  let host_view = match window.root_view_controller() {
    Some(vc) =>
      match vc.view() {
        Some(v) => v
        None => win_view
      }
    None => win_view
  }
  let root_view = @UIKit.UIView::new_with_frame(bounds)
  root_view.set_background_color(
    Some(@UIKit.UIColor::system_background_color()),
  )
  host_view.add_subview(root_view)
  root_view.fill_superview()

  let root_base = make_base_node(0, Root, root_view)
  let root_node : UIKitNode = {
    ..root_base,
    last_x: bounds.origin.x,
    last_y: bounds.origin.y,
    last_w: bounds.size.width,
    last_h: bounds.size.height,
    has_frame: true,
    testid: "root",
  }
  let nodes = UIKitNodeTable::new()
  nodes.set(0, root_node)
  let surface : UIKitSurface = {
    window,
    root_view,
    nodes,
    by_testid: Map([]),
    next_node_id: { val: 1, },
    free_node_ids: [],
    window_title: "",
    last_clipboard: "",
    last_shared: "",
    vibrate_count: 0,
    status_bar_style: Default,
    appearance_override: None,
    focused_node: None,
    flush_cb: None,
    flush_waker: None,
    frame_cb: None,
    frame_sub: None,
    font_cache: Map([]),
    custom_views: Map([]),
    motion_ops: None,
    share_handler: None,
    device_hub: None,
    env_listeners: [],
    style_sub_attached: false,
    window_subs: [],
    pending_scrolls: [],
    open_popovers: [],
    display_scale_val: 0.0,
    text_measure_hot: Map([]),
    text_measure_warm: Map([]),
    closed: false,
  }
  surface.ensure_env_observers()
  surface.register_system_views()
  surface
}

///|
/// Attach an optional compositor/Core Animation `MotionOps[Int32]` backend to `self`
/// (call inside `mount_window(..., setup=fn(surface) { ... })` before root mount).
pub fn UIKitSurface::set_motion_ops(
  self : UIKitSurface,
  ops : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = ops
}

///|
/// Return distinct auxiliary decoration `CALayer`s (excluding `node.view.layer`)
/// whose `bounds.size` should animate in lockstep with `node.view`'s `Bounds`
/// FLIP transitions (e.g. `Popover` `content_view` layer, the `RowButton` hit
/// `UIButton`, the linear-gradient `CAGradientLayer`, and the backdrop-blur
/// `UIVisualEffectView`).
pub fn UIKitSurface::bounds_mirror_layers_of(
  self : UIKitSurface,
  node_id : Int32,
) -> Array[@QuartzCore.CALayer] {
  guard self.nodes.get(node_id) is Some(node) else { return [] }
  let out : Array[@QuartzCore.CALayer] = []
  let seen : Array[Int64] = [node.view.layer().as_object().raw_ptr().addr()]
  fn push_layer(l : @QuartzCore.CALayer) -> Unit {
    let addr = l.as_object().raw_ptr().addr()
    if !seen.contains(addr) {
      seen.push(addr)
      out.push(l)
    }
  }
  push_layer(node.content_view.layer())
  if node.kind == RowButton && node.button is Some(btn) {
    push_layer(btn.as_uiview().layer())
  }
  if node.gradient_layer is Some(gl) {
    push_layer(gl.as_calayer())
  }
  if node.backdrop_view is Some(bv) {
    push_layer(bv.as_uiview().layer())
  }
  out
}

///|
/// Move `node_id`'s view behind its active sibling subviews while keeping it
/// in front of its parent layer's `backgroundColor` (`zPosition == 0.0`).
pub fn UIKitSurface::send_to_back(self : UIKitSurface, node_id : Int32) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  guard node.parent_id > 0 else { return }
  guard self.nodes.get(node.parent_id) is Some(parent) else { return }
  for cid in parent.children {
    if cid != node_id {
      match self.nodes.get(cid) {
        Some(sib) => {
          parent.content_view.insert_subview_below_subview(node.view, sib.view)
          return
        }
        None => ()
      }
    }
  }
}

///|
/// Return the surface target `UIView` (where background, corner radius, and border
/// visuals are applied) for `id`, if it exists.
pub fn UIKitSurface::surface_view_of(
  self : UIKitSurface,
  id : Int32,
) -> @UIKit.UIView? {
  match self.nodes.get(id) {
    Some(n) => Some(UIKitSurface::surface_target_view(n))
    None => None
  }
}

///|
/// Register a custom native view implementation (`define_view`) for
/// `NativeKind::Custom(name)`.
pub fn UIKitSurface::define_view(
  self : UIKitSurface,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn UIKitSurface::has_custom_view(
  self : UIKitSurface,
  name : String,
) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn UIKitSurface::custom_view_names(self : UIKitSurface) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for UIKitSurface with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for UIKitSurface with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for UIKitSurface with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Register an externally constructed `UIView` with `self` and return its host
/// node id (for use inside `CustomViewSpec::create` with `define_view`).
fn UIKitSurface::alloc_node_id(self : UIKitSurface) -> Int32 {
  if !self.free_node_ids.is_empty() {
    self.free_node_ids.pop().unwrap()
  } else {
    let id = self.next_node_id.val
    self.next_node_id.val = id + 1
    id
  }
}

///|
pub fn UIKitSurface::register_view(
  self : UIKitSurface,
  view : @UIKit.UIView,
) -> Int32 {
  let id = self.alloc_node_id()
  self.nodes.set(id, make_base_node(id, Custom("external"), view))
  id
}

///|
/// Create and register a `UIView` for use inside `CustomViewSpec::create`.
pub fn UIKitSurface::create_custom_view(
  self : UIKitSurface,
  name~ : String = "external",
) -> (Int32, @UIKit.UIView) {
  let id = self.alloc_node_id()
  let view = @UIKit.UIView::new_with_frame(
    @CoreFoundation.CGRect::new(0.0, 0.0, 0.0, 0.0),
  )
  self.nodes.set(id, make_base_node(id, Custom(name), view))
  (id, view)
}

///|
/// Register an optional share callback for `share` host effects.
pub fn UIKitSurface::set_share_handler(
  self : UIKitSurface,
  handler : ((String) -> Bool)?,
) -> Unit {
  self.share_handler = handler
}

///|
/// Return the last payload passed to a `share` host effect.
pub fn UIKitSurface::last_shared(self : UIKitSurface) -> String {
  self.last_shared
}

///|
/// Return the number of `vibrate` haptic host effects executed.
pub fn UIKitSurface::vibrate_count(self : UIKitSurface) -> Int32 {
  self.vibrate_count
}

///|
/// Return the current logical window title recorded by `set_window_title`.
pub fn UIKitSurface::window_title(self : UIKitSurface) -> String {
  self.window_title
}

///|
/// Return the last clipboard string copied through `copy_clipboard`.
pub fn UIKitSurface::last_clipboard(self : UIKitSurface) -> String {
  self.last_clipboard
}

///|
/// Return the underlying `UIWindow` managed by `self`.
pub fn UIKitSurface::window(self : UIKitSurface) -> @UIKit.UIWindow {
  self.window
}

///|
fn UIKitSurface::notify_env_change(self : UIKitSurface) -> Unit {
  if self.closed {
    return
  }
  let snap = self.root_view.trait_snapshot()
  let dark = match self.appearance_override {
    Some(d) => d
    None => snap.is_dark
  }
  let reduce = @UIKit.is_reduce_motion_enabled()
  let safe = insets_from_ui_edge_insets(
    self.root_view.safe_area_insets_or_zero(),
  )
  for cb in self.env_listeners {
    cb(dark, reduce, snap.is_rtl, safe)
  }
}

///|
fn UIKitSurface::ensure_env_observers(self : UIKitSurface) -> Unit {
  if self.style_sub_attached || !is_uikit_available() {
    return
  }
  self.style_sub_attached = true
  self.window_subs.push(
    self.root_view.on_trait_changes(fn(_v, _snap) {
      if !self.closed {
        let prev_scale = self.display_scale_val
        self.display_scale_val = 0.0
        if prev_scale > 0.0 && self.display_scale() != prev_scale {
          self.text_measure_hot.clear()
          self.text_measure_warm.clear()
          self.nodes.each(fn(_, node) { uikit_clear_label_measures(node) })
        }
        self.refresh_all_chrome()
        self.sync_device_hub()
        self.notify_env_change()
      }
    }),
  )
  self.window_subs.push(
    self.root_view.on_safe_area_change(fn(_edge) {
      if !self.closed {
        self.sync_device_hub()
        self.notify_env_change()
      }
    }),
  )
  let center = @Foundation.NSNotificationCenter::default_center()
  self.window_subs.push(
    center.on_notification(
      "UIAccessibilityReduceMotionStatusDidChangeNotification",
      fn(_note) {
        if !self.closed {
          self.sync_device_hub()
          self.notify_env_change()
        }
      },
    ),
  )
  self.window_subs.push(
    center.on_notification("UIApplicationDidReceiveMemoryWarningNotification", fn(
      _note,
    ) {
      if !self.closed {
        self.font_cache.clear()
        self.text_measure_hot.clear()
        self.text_measure_warm.clear()
        uikit_clear_color_caches()
      }
    }),
  )
  for
    name in [
      "UIApplicationDidBecomeActiveNotification", "UIApplicationWillResignActiveNotification",
      "UIApplicationDidEnterBackgroundNotification", "UIApplicationWillEnterForegroundNotification",
    ] {
    self.window_subs.push(
      center.on_notification(name, fn(_note) {
        guard !self.closed && self.device_hub is Some(hub) else { return }
        match uikit_app_state_for_notification(name) {
          Some(state) => hub.set_app_state(state)
          None => ()
        }
      }),
    )
  }
  for
    name in [
      "UIWindowDidBecomeKeyNotification", "UIWindowDidResignKeyNotification",
    ] {
    self.window_subs.push(
      center.on_notification(name, object=self.window.as_nsobject(), fn(_note) {
        guard !self.closed && self.device_hub is Some(hub) else { return }
        hub.set_window_active(name == "UIWindowDidBecomeKeyNotification")
      }),
    )
  }
}

///|
/// Map a `UIApplicationState` onto `AppLifecycleState` (unknown raw values
/// are treated as `Active`).
fn uikit_app_state_for(
  state : @UIKit.UIApplicationState,
) -> @UiHostCore.AppLifecycleState {
  if state == @UIKit.UIApplicationState::background() {
    Background
  } else if state == @UIKit.UIApplicationState::inactive() {
    Inactive
  } else {
    Active
  }
}

///|
/// Map a `UIApplication` lifecycle notification name onto the state it
/// announces. `WillResignActive` / `WillEnterForeground` fire while the app
/// is still in its old `applicationState`, so the name (not a state read) is
/// the source of truth: both mean visible-but-not-active (`Inactive`).
fn uikit_app_state_for_notification(
  name : String,
) -> @UiHostCore.AppLifecycleState? {
  match name {
    "UIApplicationDidBecomeActiveNotification" => Some(Active)
    "UIApplicationWillResignActiveNotification" => Some(Inactive)
    "UIApplicationWillEnterForegroundNotification" => Some(Inactive)
    "UIApplicationDidEnterBackgroundNotification" => Some(Background)
    _ => None
  }
}

///|
/// Seed the attached hub with the current `applicationState` and key-window
/// state; the lifecycle / key-window notifications keep them current.
fn UIKitSurface::sync_device_hub_lifecycle(self : UIKitSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  match @UIKit.UIApplication::shared_application() {
    Some(app) => hub.set_app_state(uikit_app_state_for(app.application_state()))
    None => ()
  }
  hub.set_window_active(self.window.is_key_window())
}

///|
/// Override the window's `UIUserInterfaceStyle` (`None` = Unspecified/System,
/// `Some(false)` = Light, `Some(true)` = Dark), refresh resolved `CALayer`
/// borders, and synchronize any attached `DeviceHub` and mounted reconciler root.
pub fn UIKitSurface::set_appearance(self : UIKitSurface, dark : Bool?) -> Unit {
  self.appearance_override = dark
  let style = match dark {
    None => @UIKit.UIUserInterfaceStyle::unspecified()
    Some(false) => @UIKit.UIUserInterfaceStyle::light()
    Some(true) => @UIKit.UIUserInterfaceStyle::dark()
  }
  self.window.as_uiview().set_override_user_interface_style(style)
  self.root_view.set_override_user_interface_style(style)
  self.refresh_all_chrome()
  self.sync_device_hub()
  self.notify_env_change()
}

///|
/// Attach a `@UiHostCore.HostDeviceHub` to `self` so appearance, safe-area insets,
/// viewport dimensions, accessibility reduce-motion, layout direction, the
/// `UIApplication` lifecycle state, key-window state, and iOS software keyboard
/// notifications stay synchronized automatically.
pub fn UIKitSurface::attach_device_hub(
  self : UIKitSurface,
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  self.device_hub = Some(hub)
  self.sync_device_hub()
  if !is_uikit_available() {
    return
  }
  self.ensure_env_observers()
  self.sync_device_hub_lifecycle()
  self.window_subs.push(
    self.root_view.on_keyboard_frame_change(fn(ev) {
      if !self.closed {
        match self.device_hub {
          Some(h) =>
            h.set_keyboard({
              visible: ev.height > 0.0,
              height: ev.height,
              animation_duration_ms: ev.duration * 1000.0,
            })
          None => ()
        }
      }
    }),
  )
}

///|
/// Return whether dark mode is currently active on `self`, honoring any
/// explicit `set_appearance` override before falling back to the root view's
/// trait collection.
pub fn UIKitSurface::is_dark_mode(self : UIKitSurface) -> Bool {
  match self.appearance_override {
    Some(d) => d
    None => self.root_view.trait_snapshot().is_dark
  }
}

///|
fn UIKitSurface::sync_device_hub(self : UIKitSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  let (w, h, scale) = self.viewport_size()
  let snap = self.root_view.trait_snapshot()
  hub.set_dimensions({ width: w, height: h, scale, })
  hub.set_safe_area(
    insets_from_ui_edge_insets(self.root_view.safe_area_insets_or_zero()),
  )
  hub.set_color_scheme(if self.is_dark_mode() { Dark } else { Light })
  hub.set_layout_direction(if snap.is_rtl { Rtl } else { Ltr })
  hub.set_status_bar_style(self.status_bar_style)
  hub.set_accessibility({
    ..hub.state().accessibility,
    reduce_motion: @UIKit.is_reduce_motion_enabled(),
    high_contrast: snap.high_contrast,
  })
}

///|
fn UIKitSurface::sync_root_frame(self : UIKitSurface) -> Unit {
  let b = self.window.as_uiview().bounds()
  match self.window.root_view_controller() {
    Some(vc) =>
      match vc.view() {
        Some(v) => v.set_frame(b)
        None => ()
      }
    None => ()
  }
  self.root_view.set_frame(b)
  match self.nodes.get(0) {
    Some(root) => {
      root.last_x = b.origin.x
      root.last_y = b.origin.y
      root.last_w = b.size.width
      root.last_h = b.size.height
      root.has_frame = true
    }
    None => ()
  }
}

///|
fn UIKitSurface::emit_event(
  self : UIKitSurface,
  node_id : Int32,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if self.closed {
    return
  }
  match self.nodes.get(node_id) {
    Some(node) =>
      match node.listener {
        Some(cb) => cb(ev)
        None => ()
      }
    None => ()
  }
}

///|
fn UIKitSurface::stop_display_frame(self : UIKitSurface) -> Unit {
  self.frame_cb = None
  match self.frame_sub {
    Some(sub) => {
      self.frame_sub = None
      sub.cancel()
    }
    None => ()
  }
}

///|
fn UIKitSurface::schedule_frame(
  self : UIKitSurface,
  frame_cb : (Double) -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  self.frame_cb = Some(frame_cb)
  match self.frame_sub {
    Some(sub) if sub.is_active() => ()
    _ => {
      let range = @QuartzCore.CAFrameRateRange::new(60.0, 120.0, 120.0)
      let sub = self.root_view.on_display_frame(
        fn(ts_ms) {
          if self.closed {
            self.stop_display_frame()
            return
          }
          match self.frame_cb {
            Some(cb) => {
              self.frame_cb = None
              cb(ts_ms)
              if self.frame_cb is None {
                self.stop_display_frame()
              }
            }
            None => self.stop_display_frame()
          }
        },
        preferred_frame_rate_range=range,
      )
      if sub.is_active() {
        self.frame_sub = Some(sub)
      }
    }
  }
}

///|
fn UIKitSurface::schedule_flush(
  self : UIKitSurface,
  flush_cb : () -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  self.flush_cb = Some(flush_cb)
  let waker = match self.flush_waker {
    Some(w) if w.is_active() => w
    _ => {
      let w = @Objc2Runtime.MainLoopWaker::new(fn() {
        let pending = self.flush_cb
        self.flush_cb = None
        if !self.closed {
          match pending {
            Some(cb) => cb()
            None => ()
          }
        }
      })
      self.flush_waker = Some(w)
      w
    }
  }
  waker.wake()
}

///|
fn UIKitSurface::track_open_popover(
  self : UIKitSurface,
  node_id : Int32,
) -> Unit {
  if !self.open_popovers.contains(node_id) {
    self.open_popovers.push(node_id)
  }
}

///|
fn UIKitSurface::untrack_open_popover(
  self : UIKitSurface,
  node_id : Int32,
) -> Unit {
  for i = 0; i < self.open_popovers.length(); i = i + 1 {
    if self.open_popovers[i] == node_id {
      ignore(self.open_popovers.remove(i))
      return
    }
  }
}

///|
fn UIKitSurface::commit(self : UIKitSurface) -> Unit {
  if self.closed {
    return
  }
  let do_commit = fn() {
    self.flush_pending_scrolls()
    if !self.open_popovers.is_empty() {
      let mut i = 0
      while i < self.open_popovers.length() {
        let pid = self.open_popovers[i]
        match self.nodes.get(pid) {
          Some(node) if node.kind == Popover && node.want_open => {
            self.open_popover_overlay(node)
            if node.want_open {
              i += 1
            } else {
              ignore(self.open_popovers.remove(i))
            }
          }
          _ => ignore(self.open_popovers.remove(i))
        }
      }
    }
  }
  if is_uikit_available() {
    @QuartzCore.CATransaction::without_actions(do_commit)
  } else {
    do_commit()
  }
}

///|
/// Tear down all live UIKit widgets, cancel subscriptions, and invalidate pending timers.
pub fn UIKitSurface::close(self : UIKitSurface) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  self.pending_scrolls.clear()
  self.open_popovers.clear()
  self.flush_cb = None
  match self.flush_waker {
    Some(w) => {
      self.flush_waker = None
      w.close()
    }
    None => ()
  }
  self.stop_display_frame()
  self.font_cache.clear()
  self.text_measure_hot.clear()
  self.text_measure_warm.clear()
  self.env_listeners.clear()
  for sub in self.window_subs {
    sub.cancel()
  }
  self.window_subs.clear()
  let ids : Array[Int32] = []
  self.nodes.each(fn(id, _) { if id != 0 { ids.push(id) } })
  for id in ids {
    self.destroy_node(id)
  }
  self.free_node_ids.clear()
  self.root_view.remove_from_superview()
}
