///|
/// Pure-MoonBit macOS AppKit host driver (`AppKitSurface`) implementing
/// `UiNativeReconciler.HostOps[Int32]` with pure frame-driven `opraying/taffy`
/// positioning (`engine_layout = true`) across all 22 `NativeKind`s and 49
/// `NativeProp`s, plus E2E inspection helpers and TCC-free Retina PNG capture.

///|
priv struct AppKitRichRun {
  text : String
  font : @AppKit.NSFont
  color : @AppKit.NSColor?
  bg_color : @AppKit.NSColor?
  decoration : Int32
  letter_spacing : Double
  text_transform : Int32
}

///|
priv struct AppKitNode {
  id : Int32
  kind : @UiHostCore.NativeKind
  view : @AppKit.NSView
  mut cached_layer : @QuartzCore.CALayer?
  content_view : @AppKit.NSView
  mut scroll_view : @AppKit.NSScrollView?
  mut clip_view : @AppKit.NSClipView?
  mut field : @AppKit.NSTextField?
  mut button : @AppKit.NSButton?
  mut switch_ : @AppKit.NSSwitch?
  mut image_view : @AppKit.NSImageView?
  mut segmented : @AppKit.NSSegmentedControl?
  mut slider : @AppKit.NSSlider?
  mut progress : @AppKit.NSProgressIndicator?
  mut popover : @AppKit.NSPopover?
  mut clip_container : @AppKit.NSView?
  mut backdrop_view : @AppKit.NSView?
  mut border_box : @AppKit.NSBox?
  mut surface_token : @UiHostCore.SurfaceToken
  mut pressed_surface : @UiHostCore.SurfaceToken
  mut hover_surface : @UiHostCore.SurfaceToken
  mut pressed_opacity : Double
  mut is_pressed : Bool
  mut is_hovered : Bool
  mut backing_scale : Double
  mut corner_radius : Double
  mut corner_mask : @Objc2Runtime.Bitflags[@QuartzCore.CACornerMask]
  mut corner_curve : @TailwindTokens.CornerCurve
  mut has_border : Bool
  mut insets : @UiHostCore.Insets
  mut wrap_mode : @UiHostCore.WrapMode
  mut popover_width : Double
  mut popover_height : Double
  mut want_open : Bool
  mut items : Array[(String, String)]
  mut selected_id : String
  mut text_role : @UiHostCore.TextRole
  mut font_size : Double
  mut font_weight : @UiHostCore.FontWeight?
  mut color : @UiHostCore.ColorToken
  mut button_variant : String
  mut button_title : String
  mut button_symbol : String
  mut last_text_value : String
  mut slider_min : Double
  mut slider_max : Double
  mut slider_step : Double
  mut last_x : Double
  mut last_y : Double
  mut last_w : Double
  mut last_h : Double
  mut disabled : Bool
  mut is_hidden : Bool
  mut opacity : Double
  mut applied_alpha : Double
  mut translate_x : Double
  mut translate_y : Double
  mut scale_x : Double
  mut scale_y : Double
  mut rotate_deg : Double
  mut transform_ops : Array[@TailwindTokens.TransformOp]
  mut transform_origin : String?
  mut clips_to_bounds : Bool
  mut has_overflow_hit_descendant : Bool
  mut overflow_dirty : Bool
  mut scroll_ancestor_id : Int32
  mut has_deferred_frame : Bool
  mut defer_x : Double
  mut defer_y : Double
  mut defer_w : Double
  mut defer_h : Double
  mut last_applied_eff_radius : Double
  mut last_applied_continuous : Bool
  mut prev_frame_y : Double
  mut frame_pass_id : Int32
  mut image_fit : @UiHostCore.ImageFit
  mut loaded_image : @AppKit.NSImage?
  mut cover_layer : @QuartzCore.CALayer?
  mut border_sides_spec : @TailwindTokens.BorderSides?
  mut border_layers : FixedArray[@QuartzCore.CALayer?]?
  border_edge_colors : FixedArray[UInt32]
  mut shadows_spec : Array[@TailwindTokens.BoxShadowSpec]
  mut inset_shadow_layer : @QuartzCore.CALayer?
  mut outer_shadow_layer : @QuartzCore.CALayer?
  mut outer_shadow_mask_layer : @QuartzCore.CAShapeLayer?
  outer_shadow_sublayers : Array[@QuartzCore.CALayer]
  outer_shadow_shape_layers : Array[@QuartzCore.CAShapeLayer?]
  inset_shadow_sublayers : Array[@QuartzCore.CAShapeLayer]
  mut shadow_layers_ver : Int32
  mut shadow_layers_opaque : Bool
  mut shadow_bg_cover_layer : @QuartzCore.CALayer?
  mut bg_alpha : Int32
  mut bg_rgba : UInt32
  mut bg_opaque : Bool
  mut shadow_ver : Int32
  mut shadow_sig : (Double, Double, Double, Bool, Int32, Double)?
  mut outline_spec : @TailwindTokens.OutlineSpec?
  mut outline_style_sig : (Double, UInt32)?
  mut outline_layer : @QuartzCore.CAShapeLayer?
  mut border_dash_layer : @QuartzCore.CAShapeLayer?
  mut gradient_spec : @TailwindTokens.GradientSpec?
  mut gradient_layer : @QuartzCore.CAGradientLayer?
  mut paint_spec : @FabricStyle.BackgroundPaint?
  mut paint_layers : Array[@QuartzCore.CALayer]
  mut paint_tiled : Bool
  mut paint_scroll_sub : @Objc2Runtime.Subscription?
  mut pointer_events : @AppKit.PointerEvents
  mut cursor_mode : @FabricStyle.CursorMode?
  mut prop_cursor_mode : @FabricStyle.CursorMode?
  mut visual_cursor_mode : @FabricStyle.CursorMode?
  mut drag_cursor_mode : @FabricStyle.CursorMode?
  mut zoom_enabled : Bool
  mut focus_ring_rad_set : Bool
  mut tab_index_override : Bool
  mut tab_index_focusable : Bool
  mut tab_index_val : Int32?
  mut has_key_view_link : Bool
  mut aria_role : String
  mut aria_label : String
  mut aria_checked : String
  mut aria_selected : String
  mut derived_ax_label : String
  mut ax_dirty : Bool
  mut user_scrolling : Bool
  mut has_last_scroll : Bool
  mut last_scroll_x : Double
  mut last_scroll_y : Double
  mut pan_enabled : Bool
  mut has_backdrop_blur : Bool
  /// `(blur px, saturate)` the current `backdrop_view` was built with.
  mut backdrop_amounts : (Double, Double)
  mut image_intrinsic_w : Double
  mut image_intrinsic_h : Double
  mut parent_id : Int32
  children : Array[Int32]
  logical_children : Array[Int32]
  mut testid : String
  props : Map[String, @UiHostCore.HostProp]
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  applying : Ref[Bool]
  subs : Array[@Objc2Runtime.Subscription]
  field_subs : Array[@Objc2Runtime.Subscription]
  menu_subs : Array[@Objc2Runtime.Subscription]
  mut popover_prev_responder : @AppKit.NSResponder?
  mut popover_prev_focused_node : Int32?
  mut secure_field : Bool
  mut hover_enabled : Bool
  mut tracked_states : UInt32
  mut hover_sub : @Objc2Runtime.Subscription?
  mut visuals_applied : Bool
  /// CSS typography resolved from `FabricStyle.TextVisuals` (`0.0` / `0` = unset).
  mut text_line_height : Double
  mut text_letter_spacing : Double
  mut text_max_lines : Int32
  mut text_decoration : Int32
  /// CSS `text-transform`: `0` none, `1` uppercase, `2` lowercase, `3` capitalize.
  mut text_transform : Int32
  /// CSS `text-shadow` layers (first on top). Layer 0 is an `NSShadow` text
  /// attribute, layer 1 the label layer's own `CALayer` shadow; more are dropped.
  mut text_shadows : Array[@FabricStyle.TextShadow]
  mut label_layer_shadow : Bool
  /// Line-box height actually applied by `sync_label_text` (`0.0` = natural font metrics).
  mut text_eff_line_height : Double
  mut placeholder_text : String
  mut placeholder_color : @TailwindTokens.RgbaColor?
  /// `Label` / `Paragraph` state. The node's own view draws the text (display-only
  /// `NSView::static_text`); `field` is only set for a selectable label.
  mut label_text : String
  /// Displayed copy of `label_text` after `text-transform`.
  mut label_shown : String
  mut label_font : @AppKit.NSFont?
  mut font_key : AppKitFontKey
  mut label_color : @AppKit.NSColor?
  mut label_color_key : Int64
  mut label_align : @AppKit.NSTextAlignment
  mut label_attr : @Foundation.NSAttributedString?
  mut label_dirty : Bool
  /// Memoized `(constraint, width, height)` measurements of `label_attr`.
  label_measures : Array[(Double, Double, Double)]
  mut unwrapped_w : Double
  mut unwrapped_h : Double
  mut last_wrap_avail : Double
  mut last_wrap_w : Double
  mut last_wrap_h : Double
  mut last_wrap_upper : Double
  mut text_raw_baseline : Double?
  rich_runs : Array[AppKitRichRun]
  mut rich_raw : String
}

///|
#derive(Eq, Hash)
priv struct AppKitFontKey {
  size_bits : Int64
  weight : Int32
  family : String
  italic : Bool
}

///|
fn default_appkit_font_key() -> AppKitFontKey {
  {
    size_bits: (13.0 : Double).reinterpret_as_int64(),
    weight: 400,
    family: "",
    italic: false,
  }
}

///|
#derive(Eq, Hash)
priv struct AppKitTextMeasureKey {
  text : String
  font_family : String
  font_size_bits : Int64
  line_height_bits : Int64
  letter_spacing_bits : Int64
  avail_w_q : Int64
  flags : UInt64
}

///|
const TEXT_MEASURE_CACHE_HALF_CAP : Int32 = 4096

///|
let appkit_window_slots : @UiHostCore.WindowSlotTable = @UiHostCore.WindowSlotTable::new()

///|
const APPKIT_NODE_TABLE_DENSE_CAP : Int32 = 16384

///|
/// Dense array + sparse overflow node table for `AppKitSurface.nodes`.
/// Fast O(1) array indexing for `0 <= id < 16384`, with `Map` spillover for higher IDs.
priv struct AppKitNodeTable {
  dense : Array[AppKitNode?]
  sparse : Map[Int32, AppKitNode]
  mut count : Int32
}

///|
fn AppKitNodeTable::new() -> AppKitNodeTable {
  { dense: [], sparse: Map([]), count: 0, }
}

///|
#inline
fn AppKitNodeTable::get(self : AppKitNodeTable, id : Int32) -> AppKitNode? {
  if id >= 0 && id < self.dense.length() {
    self.dense.unsafe_get(id)
  } else {
    self.sparse.get(id)
  }
}

///|
fn AppKitNodeTable::set(
  self : AppKitNodeTable,
  id : Int32,
  node : AppKitNode,
) -> Unit {
  if id >= 0 && id < APPKIT_NODE_TABLE_DENSE_CAP {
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
fn AppKitNodeTable::remove(self : AppKitNodeTable, id : Int32) -> Unit {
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
fn AppKitNodeTable::length(self : AppKitNodeTable) -> Int32 {
  self.count
}

///|
#locals(f)
fn AppKitNodeTable::each(
  self : AppKitNodeTable,
  f : (Int32, AppKitNode) -> Unit,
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
/// Live macOS AppKit host surface driving an `NSWindow` for `opraying/ui-native`.
pub struct AppKitSurface {
  priv window : @AppKit.NSWindow?
  priv window_key_val : @UiHostCore.WindowKey
  priv mut headless_width : Double
  priv mut headless_height : Double
  priv mut backing_scale_val : Double
  priv root_view : @AppKit.NSView
  priv nodes : AppKitNodeTable
  priv by_testid : Map[String, Int32]
  priv next_node_id : Ref[Int32]
  priv free_node_ids : Array[Int32]
  priv mut window_title : String
  priv mut last_clipboard : String
  priv mut last_shared : String
  priv mut last_announcement : String
  priv mut vibrate_count : Int32
  priv mut focused_node : Int32?
  priv mut flush_cb : (() -> Unit)?
  priv mut flush_waker : @Objc2Runtime.MainLoopWaker?
  priv mut frame_cb : ((Double) -> Unit)?
  priv mut resize_frame_cb : (() -> Unit)?
  priv mut frame_sub : @Objc2Runtime.Subscription?
  priv mut occluded : Bool
  priv mut active_live_scrolls : Int32
  priv hovered_nodes : Map[Int32, Bool]
  priv synth_clock : Ref[Double]
  priv mut key_view_loop_dirty : Bool
  priv key_view_loop_members : Array[Int32]
  priv dirty_ax_buttons : Array[Int32]
  priv mut last_hub_dims : (Double, Double, Double)?
  priv font_cache : Map[AppKitFontKey, @AppKit.NSFont]
  priv mut text_measure_hot : Map[
    AppKitTextMeasureKey,
    (Double, Double, Bool, Double),
  ]
  priv mut text_measure_warm : Map[
    AppKitTextMeasureKey,
    (Double, Double, Bool, Double),
  ]
  priv mut text_measure_hits : Int64
  priv mut text_measure_misses : Int64
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  priv mut share_handler : ((String) -> Bool)?
  priv mut device_hub : @UiHostCore.HostDeviceHub?
  priv window_subs : Array[@Objc2Runtime.Subscription]
  priv pending_attaches : Array[(Int32, Int32)]
  priv pending_scrolls : Array[(Int32, Double, Double)]
  priv pending_reveals : Array[(Int32, Double)]
  priv mut dirty_overflow_nodes : Array[Int32]
  priv mut dirty_overflow_scratch : Array[Int32]
  priv deferred_frame_nodes : Array[Int32]
  priv mut cached_safe_insets : @UiHostCore.Insets?
  priv mut cached_safe_key : (UInt64, Bool, Double, (Double, Double)?)?
  priv mut layout_frame_pass_id : Int32
  priv mut in_live_resize : Bool
  priv mut batch_frame_ptrs : FixedArray[UInt64]
  priv mut batch_frame_rects : FixedArray[Double]
  priv mut batch_frame_flags : FixedArray[Int32]
  priv mut batch_frame_refs : FixedArray[@AppKit.NSView?]
  priv mut batch_frame_scratch_ptrs : FixedArray[UInt64]
  priv mut batch_frame_scratch_rects : FixedArray[Double]
  priv mut batch_frame_scratch_flags : FixedArray[Int32]
  priv mut batch_frame_scratch_refs : FixedArray[@AppKit.NSView?]
  priv mut batch_frame_len : Int32
  priv mut flushing_batched_frames : Bool
  priv mut has_pending_popovers : Bool
  priv mut closed : Bool
}

///|
fn make_base_node(
  id : Int32,
  kind : @UiHostCore.NativeKind,
  view : @AppKit.NSView,
  content_view? : @AppKit.NSView,
  backing_scale~ : Double = 2.0,
) -> AppKitNode {
  {
    id,
    kind,
    view,
    cached_layer: None,
    content_view: content_view.unwrap_or(view),
    scroll_view: None,
    clip_view: None,
    field: None,
    button: None,
    switch_: None,
    image_view: None,
    segmented: None,
    slider: None,
    progress: None,
    popover: None,
    clip_container: None,
    backdrop_view: None,
    border_box: None,
    surface_token: None,
    pressed_surface: None,
    hover_surface: None,
    pressed_opacity: 1.0,
    is_pressed: false,
    is_hovered: false,
    backing_scale: if backing_scale > 0.0 {
      backing_scale
    } else {
      2.0
    },
    corner_radius: 0.0,
    corner_mask: all_ca_corners(),
    corner_curve: Circular,
    has_border: false,
    insets: @UiHostCore.Insets::zero(),
    wrap_mode: NoWrap,
    popover_width: 290.0,
    popover_height: 200.0,
    want_open: false,
    items: [],
    selected_id: "",
    text_role: Body,
    font_size: 0.0,
    font_weight: None,
    color: Primary,
    button_variant: "",
    button_title: "",
    button_symbol: "",
    last_text_value: "",
    slider_min: 0.0,
    slider_max: 1.0,
    slider_step: 0.0,
    last_x: 0.0,
    last_y: 0.0,
    last_w: 0.0,
    last_h: 0.0,
    disabled: false,
    is_hidden: false,
    opacity: 1.0,
    applied_alpha: 1.0,
    translate_x: 0.0,
    translate_y: 0.0,
    scale_x: 1.0,
    scale_y: 1.0,
    rotate_deg: 0.0,
    transform_ops: [],
    transform_origin: None,
    clips_to_bounds: false,
    has_overflow_hit_descendant: false,
    overflow_dirty: false,
    scroll_ancestor_id: -1,
    has_deferred_frame: false,
    defer_x: 0.0,
    defer_y: 0.0,
    defer_w: 0.0,
    defer_h: 0.0,
    last_applied_eff_radius: -1.0,
    last_applied_continuous: false,
    prev_frame_y: 0.0,
    frame_pass_id: -1,
    image_fit: Contain,
    loaded_image: None,
    cover_layer: None,
    border_sides_spec: None,
    border_layers: None,
    border_edge_colors: FixedArray::make(4, 0U),
    shadows_spec: [],
    inset_shadow_layer: None,
    outer_shadow_layer: None,
    outer_shadow_mask_layer: None,
    outer_shadow_sublayers: [],
    outer_shadow_shape_layers: [],
    inset_shadow_sublayers: [],
    shadow_layers_ver: -1,
    shadow_layers_opaque: false,
    shadow_bg_cover_layer: None,
    bg_alpha: 0,
    bg_rgba: 0U,
    bg_opaque: false,
    shadow_ver: 0,
    shadow_sig: None,
    outline_spec: None,
    outline_style_sig: None,
    outline_layer: None,
    border_dash_layer: None,
    gradient_spec: None,
    gradient_layer: None,
    paint_spec: None,
    paint_layers: [],
    paint_tiled: false,
    paint_scroll_sub: None,
    pointer_events: @AppKit.PointerEvents::Auto,
    cursor_mode: None,
    prop_cursor_mode: None,
    visual_cursor_mode: None,
    drag_cursor_mode: None,
    zoom_enabled: false,
    focus_ring_rad_set: false,
    tab_index_override: false,
    tab_index_focusable: false,
    tab_index_val: None,
    has_key_view_link: false,
    aria_role: "",
    aria_label: "",
    aria_checked: "",
    aria_selected: "",
    derived_ax_label: "",
    ax_dirty: false,
    user_scrolling: false,
    has_last_scroll: false,
    last_scroll_x: 0.0,
    last_scroll_y: 0.0,
    pan_enabled: false,
    has_backdrop_blur: false,
    backdrop_amounts: (0.0, 1.0),
    image_intrinsic_w: 0.0,
    image_intrinsic_h: 0.0,
    parent_id: -1,
    children: [],
    logical_children: [],
    testid: "",
    props: Map([]),
    listener: None,
    applying: { val: false, },
    subs: [],
    field_subs: [],
    menu_subs: [],
    popover_prev_responder: None,
    popover_prev_focused_node: None,
    secure_field: false,
    hover_enabled: false,
    tracked_states: 0U,
    hover_sub: None,
    visuals_applied: false,
    text_line_height: 0.0,
    text_letter_spacing: 0.0,
    text_max_lines: 0,
    text_decoration: 0,
    text_transform: 0,
    text_shadows: [],
    label_layer_shadow: false,
    text_eff_line_height: 0.0,
    placeholder_text: "",
    placeholder_color: None,
    label_text: "",
    label_shown: "",
    label_font: None,
    font_key: default_appkit_font_key(),
    label_color: None,
    label_color_key: -1L,
    label_align: @AppKit.NSTextAlignment::left(),
    label_attr: None,
    label_dirty: false,
    label_measures: [],
    unwrapped_w: -1.0,
    unwrapped_h: -1.0,
    last_wrap_avail: -1.0,
    last_wrap_w: -1.0,
    last_wrap_h: -1.0,
    last_wrap_upper: -1.0,
    text_raw_baseline: None,
    rich_runs: [],
    rich_raw: "",
  }
}

///|
/// Create a new `AppKitSurface` attached to `window`'s content view, with the
/// macOS system extended views (`register_system_views`) pre-registered.
pub fn AppKitSurface::new(window : @AppKit.NSWindow) -> AppKitSurface {
  let content = match window.content_view() {
    Some(cv) => cv
    None => {
      let v = @AppKit.NSView::with_frame(
        @CoreFoundation.CGRect::new(0.0, 0.0, 1280.0, 800.0),
      )
      window.set_view(view=v)
      v
    }
  }
  content.set_wants_layer(true)
  let root_view = make_flipped_container_view()
  root_view.set_translates_autoresizing_mask_into_constraints(true)
  content.add_subview(root_view)
  root_view.set_wants_layer(true)
  root_view.fill_superview()
  // Without an initial first responder AppKit focuses the first text field
  // (select-all highlight included) when the window is first shown. The root
  // container refuses first responder, so nothing is focused until the user
  // or the app asks, like a web page. Keep autorecalculatesKeyViewLoop false
  // so `rebuild_key_view_loop()` stays the single authoritative key-view loop
  // (preventing resize/frame updates from clobbering explicit tab_index order).
  window.set_initial_first_responder(Some(root_view))
  window.set_autorecalculates_key_view_loop(false)
  let b = content.bounds()

  let win_scale = {
    let raw = window.backing_scale_factor()
    if raw > 0.0 {
      raw
    } else {
      2.0
    }
  }
  let root_base = make_base_node(0, Root, root_view, backing_scale=win_scale)
  let root_node : AppKitNode = {
    ..root_base,
    last_x: b.origin.x,
    last_y: b.origin.y,
    last_w: b.size.width,
    last_h: b.size.height,
    testid: "root",
  }
  let nodes = AppKitNodeTable::new()
  nodes.set(0, root_node)
  let surface : AppKitSurface = {
    window: Some(window),
    window_key_val: appkit_window_slots.alloc(),
    headless_width: b.size.width,
    headless_height: b.size.height,
    backing_scale_val: win_scale,
    root_view,
    nodes,
    by_testid: Map([]),
    next_node_id: { val: 1, },
    free_node_ids: [],
    window_title: window.title(),
    last_clipboard: "",
    last_shared: "",
    last_announcement: "",
    vibrate_count: 0,
    focused_node: None,
    flush_cb: None,
    flush_waker: None,
    frame_cb: None,
    resize_frame_cb: None,
    frame_sub: None,
    occluded: false,
    active_live_scrolls: 0,
    hovered_nodes: Map([]),
    synth_clock: Ref(0.0),
    key_view_loop_dirty: false,
    key_view_loop_members: [],
    dirty_ax_buttons: [],
    last_hub_dims: None,
    font_cache: Map([]),
    text_measure_hot: Map([]),
    text_measure_warm: Map([]),
    text_measure_hits: 0L,
    text_measure_misses: 0L,
    custom_views: Map([]),
    motion_ops: None,
    share_handler: None,
    device_hub: None,
    window_subs: [],
    pending_attaches: [],
    pending_scrolls: [],
    pending_reveals: [],
    dirty_overflow_nodes: [],
    dirty_overflow_scratch: [],
    deferred_frame_nodes: [],
    cached_safe_insets: None,
    cached_safe_key: None,
    layout_frame_pass_id: 0,
    in_live_resize: false,
    batch_frame_ptrs: FixedArray::make(256, 0UL),
    batch_frame_rects: FixedArray::make(1024, 0.0),
    batch_frame_flags: FixedArray::make(256, 0),
    batch_frame_refs: FixedArray::make(256, None),
    batch_frame_scratch_ptrs: FixedArray::make(256, 0UL),
    batch_frame_scratch_rects: FixedArray::make(1024, 0.0),
    batch_frame_scratch_flags: FixedArray::make(256, 0),
    batch_frame_scratch_refs: FixedArray::make(256, None),
    batch_frame_len: 0,
    flushing_batched_frames: false,
    has_pending_popovers: false,
    closed: false,
  }
  register_system_views(surface)
  surface
}

///|
/// Create a headless `AppKitSurface` backed by a standalone flipped `NSView`
/// of size `(width, height)` with no `NSWindow` required, with the macOS
/// system extended views (`register_system_views`) pre-registered.
pub fn AppKitSurface::new_headless(
  width~ : Double = 1280.0,
  height~ : Double = 800.0,
) -> AppKitSurface {
  let w = if width > 0.0 { width } else { 1280.0 }
  let h = if height > 0.0 { height } else { 800.0 }
  let root_view = make_flipped_container_view()
  root_view.set_frame(@CoreFoundation.CGRect::new(0.0, 0.0, w, h))
  root_view.set_wants_layer(true)
  let root_base = make_base_node(0, Root, root_view, backing_scale=2.0)
  let root_node : AppKitNode = {
    ..root_base,
    last_x: 0.0,
    last_y: 0.0,
    last_w: w,
    last_h: h,
    testid: "root",
  }
  let nodes = AppKitNodeTable::new()
  nodes.set(0, root_node)
  let surface : AppKitSurface = {
    window: None,
    window_key_val: appkit_window_slots.alloc(),
    headless_width: w,
    headless_height: h,
    backing_scale_val: 2.0,
    root_view,
    nodes,
    by_testid: Map([]),
    next_node_id: { val: 1, },
    free_node_ids: [],
    window_title: "",
    last_clipboard: "",
    last_shared: "",
    last_announcement: "",
    vibrate_count: 0,
    focused_node: None,
    flush_cb: None,
    flush_waker: None,
    frame_cb: None,
    resize_frame_cb: None,
    frame_sub: None,
    occluded: false,
    active_live_scrolls: 0,
    hovered_nodes: Map([]),
    synth_clock: Ref(0.0),
    key_view_loop_dirty: false,
    key_view_loop_members: [],
    dirty_ax_buttons: [],
    last_hub_dims: None,
    font_cache: Map([]),
    text_measure_hot: Map([]),
    text_measure_warm: Map([]),
    text_measure_hits: 0L,
    text_measure_misses: 0L,
    custom_views: Map([]),
    motion_ops: None,
    share_handler: None,
    device_hub: None,
    window_subs: [],
    pending_attaches: [],
    pending_scrolls: [],
    pending_reveals: [],
    dirty_overflow_nodes: [],
    dirty_overflow_scratch: [],
    deferred_frame_nodes: [],
    cached_safe_insets: None,
    cached_safe_key: None,
    layout_frame_pass_id: 0,
    in_live_resize: false,
    batch_frame_ptrs: FixedArray::make(256, 0UL),
    batch_frame_rects: FixedArray::make(1024, 0.0),
    batch_frame_flags: FixedArray::make(256, 0),
    batch_frame_refs: FixedArray::make(256, None),
    batch_frame_scratch_ptrs: FixedArray::make(256, 0UL),
    batch_frame_scratch_rects: FixedArray::make(1024, 0.0),
    batch_frame_scratch_flags: FixedArray::make(256, 0),
    batch_frame_scratch_refs: FixedArray::make(256, None),
    batch_frame_len: 0,
    flushing_batched_frames: false,
    has_pending_popovers: false,
    closed: false,
  }
  register_system_views(surface)
  surface
}

///|
/// Return `true` when `self` was constructed via `AppKitSurface::new_headless`
/// without an underlying `NSWindow`.
pub fn AppKitSurface::is_headless(self : AppKitSurface) -> Bool {
  self.window is None
}

///|
/// Attach an optional compositor/Core Animation `MotionOps[Int32]` backend to `self`
/// (call inside `mount_window(..., setup=fn(surface) { ... })` before root mount).
pub fn AppKitSurface::set_motion_ops(
  self : AppKitSurface,
  motion : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = motion
}

///|
/// Return the root flipped `NSView` container hosting all top-level nodes on `self`.
pub fn AppKitSurface::root_nsview(self : AppKitSurface) -> @AppKit.NSView {
  self.root_view
}

///|
/// Return the surface target `NSView` (where background, corner radius, and border
/// visuals are applied) for `node_id`, if it exists.
pub fn AppKitSurface::surface_view_of(
  self : AppKitSurface,
  node_id : Int32,
) -> @AppKit.NSView? {
  match self.nodes.get(node_id) {
    Some(n) => Some(surface_target_view(n))
    None => None
  }
}

///|
/// Return distinct auxiliary decoration `CALayer`s (excluding `node.view.layer`)
/// whose `bounds.size` should animate in lockstep with `node.view`'s `Bounds`
/// FLIP transitions (`clip_container`, `backdrop_view`, `border_box`, `cover_layer`).
pub fn AppKitSurface::bounds_mirror_layers_of(
  self : AppKitSurface,
  node_id : Int32,
) -> Array[@QuartzCore.CALayer] {
  guard self.nodes.get(node_id) is Some(node) else { return [] }
  let out : Array[@QuartzCore.CALayer] = []
  let seen : Array[Int64] = []
  if node.view.layer() is Some(main_layer) {
    seen.push(main_layer.as_object().raw_ptr().addr())
  }
  fn push_view_layer(v : @AppKit.NSView) -> Unit {
    if v.ensure_layer() is Some(l) {
      let addr = l.as_object().raw_ptr().addr()
      if !seen.contains(addr) {
        seen.push(addr)
        out.push(l)
      }
    }
  }
  if node.clip_container is Some(cc) {
    push_view_layer(cc)
  }
  if node.backdrop_view is Some(bv) {
    push_view_layer(bv)
  }
  if node.border_box is Some(bx) {
    push_view_layer(bx.as_nsview())
  }
  if node.cover_layer is Some(cl) {
    let addr = cl.as_object().raw_ptr().addr()
    if !seen.contains(addr) {
      seen.push(addr)
      out.push(cl)
    }
  }
  out
}

///|
/// Move `node_id`'s view behind its active sibling subviews while keeping it
/// above any `backdrop_view` and in front of its parent layer's `backgroundColor`
/// (`zPosition == 0.0`).
pub fn AppKitSurface::send_to_back(
  self : AppKitSurface,
  node_id : Int32,
) -> Unit {
  guard self.nodes.get(node_id) is Some(node) else { return }
  guard node.parent_id > 0 else { return }
  guard self.nodes.get(node.parent_id) is Some(parent) else { return }
  let host = node_children_host(parent)
  let subs = host.subviews()
  for i in 0..<subs.len() {
    match subs.get_as(i) {
      Some(v) => {
        let is_backdrop = match parent.backdrop_view {
          Some(bv) => bv == v
          None => false
        }
        if is_backdrop {
          continue
        }
        if v != node.view {
          host.add_subview_positioned(
            node.view,
            @AppKit.NSWindowOrderingMode::below(),
            relative_to=v,
          )
        }
        return
      }
      None => ()
    }
  }
}

///|
/// Register a custom native view implementation (`define_view`) for `NativeKind::Custom(name)`.
pub fn AppKitSurface::define_view(
  self : AppKitSurface,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn AppKitSurface::has_custom_view(
  self : AppKitSurface,
  name : String,
) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn AppKitSurface::custom_view_names(self : AppKitSurface) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for AppKitSurface with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for AppKitSurface with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for AppKitSurface with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Register an externally constructed `NSView` with `self` and return its host
/// node id (for use inside `CustomViewSpec::create` with `define_view`).
///
/// The registered node uses kind `Custom("external")` and automatically wires
/// `PointerMove` and `Hover` mouse-tracking events only (not `PointerDown`,
/// `PointerUp`, or `Press`; use `create_custom_view` or `dispatch_event` if
/// click/drag events are needed).
fn AppKitSurface::alloc_node_id(self : AppKitSurface) -> Int32 {
  while !self.free_node_ids.is_empty() {
    match self.free_node_ids.pop() {
      Some(id) if id > 0 &&
        id < APPKIT_NODE_TABLE_DENSE_CAP &&
        self.nodes.get(id) is None => return id
      _ => ()
    }
  }
  let id = self.next_node_id.val
  self.next_node_id.val = id + 1
  id
}

///|
pub fn AppKitSurface::register_view(
  self : AppKitSurface,
  view : @AppKit.NSView,
) -> Int32 {
  let id = self.alloc_node_id()
  let node = make_base_node(
    id,
    Custom("external"),
    view,
    backing_scale=self.backing_scale(),
  )
  let weak_view = @Objc2Runtime.WeakRef::new(view)
  let track_sub = view.on_mouse_tracking(
    on_moved=fn(ev) {
      guard weak_view.get() is Some(v) else { return }
      let pt = v.convert_layer_point_from_view(ev.location_in_window())
      self.emit_event(id, PointerMove(pt.x, pt.y, ev.timestamp() * 1000.0))
    },
    on_entered=fn(ev) {
      if self.active_live_scrolls > 0 {
        return
      }
      guard weak_view.get() is Some(v) else { return }
      if !v.is_hit_at_window_point(ev.location_in_window()) {
        return
      }
      match self.nodes.get(id) {
        Some(n) => {
          n.is_hovered = true
          self.hovered_nodes[id] = true
          self.emit_event(id, Hover(true))
        }
        None => ()
      }
    },
    on_exited=fn(_) {
      match self.nodes.get(id) {
        Some(n) if n.is_hovered => {
          n.is_hovered = false
          self.hovered_nodes.remove(id)
          self.emit_event(id, Hover(false))
        }
        _ => ()
      }
    },
    occlusion_guard=false,
  )
  node.subs.push(track_sub)
  self.nodes.set(id, node)
  id
}

///|
/// Create and register a flipped, pointer-interactive `NSView` for use inside
/// `CustomViewSpec::create`, automatically forwarding `PointerDown`,
/// `PointerMove`, `PointerUp`, `Hover`, and `Press` events to the reconciler
/// and `CustomViewSpec::on_event`.
pub fn AppKitSurface::create_custom_view(
  self : AppKitSurface,
  name~ : String = "external",
) -> (Int32, @AppKit.NSView) {
  let id = self.alloc_node_id()
  let (view, sub) = make_interactive_flipped_view(fn(ev) {
    match ev {
      Hover(entered) =>
        match self.nodes.get(id) {
          Some(n) =>
            if entered {
              if self.active_live_scrolls == 0 && !n.disabled && !n.is_hovered {
                n.is_hovered = true
                self.hovered_nodes[id] = true
                self.emit_event(id, Hover(true))
              }
            } else if n.is_hovered {
              n.is_hovered = false
              self.hovered_nodes.remove(id)
              self.emit_event(id, Hover(false))
            }
          None => ()
        }
      _ => self.emit_event(id, ev)
    }
  })
  let node = make_base_node(
    id,
    Custom(name),
    view,
    backing_scale=self.backing_scale(),
  )
  node.subs.push(sub)
  self.nodes.set(id, node)
  (id, view)
}

///|
/// Return the generational `WindowKey` assigned to `self`.
pub fn AppKitSurface::window_key(self : AppKitSurface) -> @UiHostCore.WindowKey {
  self.window_key_val
}

///|
/// Dispatch an event to `node_id` gated by generational `WindowKey`.
/// Returns `true` if `self` is open and `key` matches `self.window_key()`.
pub fn AppKitSurface::dispatch_window_event(
  self : AppKitSurface,
  key : @UiHostCore.WindowKey,
  node_id : Int32,
  event : @UiHostCore.HostEvent,
) -> Bool {
  if self.closed ||
    !appkit_window_slots.is_live(key) ||
    key != self.window_key_val {
    return false
  }
  self.emit_event(node_id, event)
  true
}

///|
/// Programmatically dispatch a `NativeEvent` on `node_id` (useful for custom
/// `NSView` subclasses and headless pointer/interaction tests).
pub fn AppKitSurface::dispatch_event(
  self : AppKitSurface,
  node_id : Int32,
  event : @UiHostCore.HostEvent,
) -> Unit {
  self.emit_event(node_id, event)
}

///|
/// Register an optional custom share callback (e.g. for headless tests instead of presenting `NSSharingServicePicker`).
pub fn AppKitSurface::set_share_handler(
  self : AppKitSurface,
  handler : ((String) -> Bool)?,
) -> Unit {
  self.share_handler = handler
}

///|
/// Return the last text/JSON payload passed to `share` on this surface.
pub fn AppKitSurface::last_shared(self : AppKitSurface) -> String {
  self.last_shared
}

///|
/// Return the number of `vibrate` / haptic invocations performed on this surface.
pub fn AppKitSurface::vibrate_count(self : AppKitSurface) -> Int32 {
  self.vibrate_count
}

///|
/// Return `true` when `node_id`'s view is registered as a native macOS window
/// drag region (`window_drag=true`).
pub fn AppKitSurface::is_window_drag(
  self : AppKitSurface,
  node_id : Int32,
) -> Bool {
  match self.nodes.get(node_id) {
    Some(n) => is_view_window_drag(n.view)
    None => false
  }
}

///|
/// Return the last accessibility announcement dispatched via `announce_accessibility`.
pub fn AppKitSurface::last_announcement(self : AppKitSurface) -> String {
  self.last_announcement
}

///|
/// Return `true` when the surface is currently paused due to window occlusion
/// or miniaturization.
pub fn AppKitSurface::is_occluded(self : AppKitSurface) -> Bool {
  self.occluded
}

///|
/// Return the surface's current backing scale factor (`window.backing_scale_factor()`,
/// defaulting to `2.0` when headless or offscreen/unknown).
fn AppKitSurface::backing_scale(self : AppKitSurface) -> Double {
  if self.backing_scale_val > 0.0 {
    self.backing_scale_val
  } else {
    2.0
  }
}

///|
/// Re-synchronize `contentsScale` on all live standalone decoration layers and
/// invalidate scale-dependent caches when the window moves between 1x/2x screens.
fn AppKitSurface::sync_backing_scale(self : AppKitSurface) -> Unit {
  if self.closed {
    return
  }
  match self.window {
    Some(win) => {
      let raw = win.backing_scale_factor()
      if raw > 0.0 {
        self.backing_scale_val = raw
      }
    }
    None => ()
  }
  let scale = self.backing_scale()
  @QuartzCore.CATransaction::without_actions(fn() {
    self.nodes.each(fn(_, node) {
      let changed = (node.backing_scale - scale).abs() > 0.001
      node.backing_scale = scale
      if changed {
        clear_label_measures(node)
      }
      sync_node_decoration_scales(node, scale, rebuild_tiles=changed)
    })
  })
  self.sync_device_hub()
}

///|
/// Lookup a layout-wise text measurement in the bounded cross-node cache (cap 1024).
fn AppKitSurface::text_measure_cache_get(
  self : AppKitSurface,
  key : AppKitTextMeasureKey,
) -> (Double, Double, Bool, Double)? {
  match self.text_measure_hot.get(key) {
    Some(v) => {
      self.text_measure_hits += 1L
      Some(v)
    }
    None =>
      match self.text_measure_warm.get(key) {
        Some(v) => {
          self.text_measure_hits += 1L
          self.text_measure_warm.remove(key)
          if self.text_measure_hot.length() >= TEXT_MEASURE_CACHE_HALF_CAP {
            self.text_measure_warm = self.text_measure_hot
            self.text_measure_hot = Map([])
          }
          self.text_measure_hot[key] = v
          Some(v)
        }
        None => {
          self.text_measure_misses += 1L
          None
        }
      }
  }
}

///|
/// Non-accounting peek into the shared text measurement cache (used to check
/// whether an unconstrained measurement already fits within a constrained width).
fn AppKitSurface::text_measure_cache_peek(
  self : AppKitSurface,
  key : AppKitTextMeasureKey,
) -> (Double, Double, Bool, Double)? {
  match self.text_measure_hot.get(key) {
    Some(v) => Some(v)
    None => self.text_measure_warm.get(key)
  }
}

///|
/// Store a layout-wise text measurement in the bounded cross-node cache (cap 1024).
fn AppKitSurface::text_measure_cache_put(
  self : AppKitSurface,
  key : AppKitTextMeasureKey,
  size : (Double, Double, Bool, Double),
) -> Unit {
  if self.text_measure_hot.length() >= TEXT_MEASURE_CACHE_HALF_CAP {
    self.text_measure_warm = self.text_measure_hot
    self.text_measure_hot = Map([])
  }
  self.text_measure_hot[key] = size
}

///|
/// Release cached `NSFont` and memoized text measurement tables to reclaim
/// memory while idle or occluded.
pub fn AppKitSurface::trim_caches(self : AppKitSurface) -> Unit {
  self.font_cache.clear()
  self.text_measure_hot.clear()
  self.text_measure_warm.clear()
  self.nodes.each(fn(_, node) { clear_label_measures(node) })
}

///|
/// Return the underlying `NSWindow` managed by `self` (aborts if headless).
pub fn AppKitSurface::window(self : AppKitSurface) -> @AppKit.NSWindow {
  match self.window {
    Some(win) => win
    None => abort("AppKitSurface::window: headless surface has no NSWindow")
  }
}

///|
fn AppKitSurface::add_window_sub(
  self : AppKitSurface,
  sub : @Objc2Runtime.Subscription,
) -> Unit {
  self.window_subs.push(sub)
}

///|
/// Resize this `AppKitSurface` viewport cleanly for both headless and windowed
/// surfaces, updating root bounds and syncing `HostDeviceHub` dimensions.
pub fn AppKitSurface::set_viewport_size(
  self : AppKitSurface,
  width : Double,
  height : Double,
) -> Unit {
  self.flush_batched_frames()
  let w = if width > 0.0 { width } else { 1.0 }
  let h = if height > 0.0 { height } else { 1.0 }
  self.headless_width = w
  self.headless_height = h
  match self.window {
    Some(win) => win.set_content_size(@CoreFoundation.CGSize::new(w, h))
    None => ()
  }
  let rect = @CoreFoundation.CGRect::new(0.0, 0.0, w, h)
  self.root_view.set_frame(rect)
  match self.nodes.get(0) {
    Some(root_node) => {
      root_node.view.set_frame(rect)
      root_node.last_x = 0.0
      root_node.last_y = 0.0
      root_node.last_w = w
      root_node.last_h = h
    }
    None => ()
  }
  self.sync_device_hub_dimensions_only()
}

///|
fn AppKitSurface::sync_root_frame(self : AppKitSurface) -> Unit {
  self.flush_batched_frames()
  guard self.window is Some(win) else { return }
  match (win.content_view(), self.nodes.get(0)) {
    (Some(cv), Some(root_node)) => {
      let b = cv.bounds()
      if root_node.last_x == b.origin.x &&
        root_node.last_y == b.origin.y &&
        root_node.last_w == b.size.width &&
        root_node.last_h == b.size.height {
        return
      }
      root_node.view.set_frame(b)
      root_node.last_x = b.origin.x
      root_node.last_y = b.origin.y
      root_node.last_w = b.size.width
      root_node.last_h = b.size.height
    }
    _ => ()
  }
}

///|
fn AppKitSurface::emit_event(
  self : AppKitSurface,
  node_id : Int32,
  event : @UiHostCore.HostEvent,
) -> Unit {
  if self.closed {
    return
  }
  match self.nodes.get(node_id) {
    Some(node) =>
      match node.listener {
        Some(cb) => cb(event)
        None => ()
      }
    None => ()
  }
}

///|
/// Return `true` when the surface's root view is currently resolving a Dark Aqua
/// effective appearance.
pub fn AppKitSurface::is_dark_mode(self : AppKitSurface) -> Bool {
  self.root_view.is_dark_mode()
}

///|
/// Override the window's effective `NSAppearance` (`None` = System,
/// `Some(false)` = Light Aqua, `Some(true)` = Dark Aqua).
pub fn AppKitSurface::set_appearance(
  self : AppKitSurface,
  dark : Bool?,
) -> Unit {
  let ap : @AppKit.NSAppearance? = match dark {
    None => None
    Some(false) =>
      @AppKit.NSAppearance::appearance_named("NSAppearanceNameAqua")
    Some(true) =>
      @AppKit.NSAppearance::appearance_named("NSAppearanceNameDarkAqua")
  }
  match self.window {
    Some(win) => {
      win.as_nsappearancecustomization().set_appearance(ap)
      if win.is_visible() {
        self.root_view.set_needs_display(true)
        win.display_if_needed()
      }
    }
    None => {
      self.root_view.as_nsappearancecustomization().set_appearance(ap)
      self.root_view.set_needs_display(true)
    }
  }
  self.sync_device_hub()
}

///|
/// Attach a `@UiHostCore.HostDeviceHub` to this AppKit surface so viewport dimensions,
/// desktop safe-area insets (`Insets::zero()`), appearance, window-active state,
/// reduce-motion accessibility, layout direction (`userInterfaceLayoutDirection`),
/// and (window-backed surfaces) the `NSApplication` lifecycle state stay
/// synchronized. `bind_window_lifecycle` keeps them current.
pub fn AppKitSurface::attach_device_hub(
  self : AppKitSurface,
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  self.device_hub = Some(hub)
  self.sync_device_hub()
}

///|
fn AppKitSurface::sync_device_hub_dimensions_only(self : AppKitSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  let dims = self.viewport_size()
  if self.last_hub_dims == Some(dims) {
    return
  }
  self.last_hub_dims = Some(dims)
  hub.set_dimensions({ width: dims.0, height: dims.1, scale: dims.2, })
}

///|
fn AppKitSurface::sync_device_hub(self : AppKitSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  let (w, h, scale) = self.viewport_size()
  self.last_hub_dims = Some((w, h, scale))
  hub.set_dimensions({ width: w, height: h, scale, })
  hub.set_safe_area(@UiHostCore.Insets::zero())
  hub.set_color_scheme(if self.is_dark_mode() { Dark } else { Light })
  let active = match self.window {
    Some(win) => win.is_key_window()
    None => true
  }
  hub.set_window_active(active)
  hub.set_accessibility({
    ..hub.state().accessibility,
    reduce_motion: @AppKit.is_reduce_motion_enabled(),
  })
  hub.set_layout_direction(
    layout_direction_for(self.root_view.user_interface_layout_direction()),
  )
  self.sync_device_hub_app_state()
}

///|
/// Push the `NSApplication` lifecycle state (`isHidden` / `isActive`) into the
/// attached hub. Headless surfaces have no app lifecycle and leave it untouched.
fn AppKitSurface::sync_device_hub_app_state(self : AppKitSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  guard self.window is Some(_) else { return }
  let app = @AppKit.ns_app()
  hub.set_app_state(
    app_lifecycle_state_for(hidden=app.is_hidden(), active=app.is_active()),
  )
}

///|
/// Map `NSApplication` visibility/activation onto `AppLifecycleState`: a
/// hidden app is `Background`, the frontmost app is `Active`, and a visible
/// app that resigned active is `Inactive`.
fn app_lifecycle_state_for(
  hidden~ : Bool,
  active~ : Bool,
) -> @UiHostCore.AppLifecycleState {
  if hidden {
    Background
  } else if active {
    Active
  } else {
    Inactive
  }
}

///|
fn layout_direction_for(
  dir : @AppKit.NSUserInterfaceLayoutDirection,
) -> @UiHostCore.LayoutDirection {
  if dir.0 == @AppKit.NSUserInterfaceLayoutDirection::right_to_left().0 {
    Rtl
  } else {
    Ltr
  }
}

///|
fn AppKitSurface::pause_display_link_keeping_cb(self : AppKitSurface) -> Unit {
  match self.frame_sub {
    Some(sub) => {
      self.frame_sub = None
      sub.cancel()
    }
    None => ()
  }
}

///|
fn AppKitSurface::stop_display_frame(self : AppKitSurface) -> Unit {
  self.frame_cb = None
  self.resize_frame_cb = None
  self.pause_display_link_keeping_cb()
}

///|
fn AppKitSurface::ensure_display_link(self : AppKitSurface) -> Bool {
  if self.closed {
    return false
  }
  let miniaturized = match self.window {
    Some(win) => win.is_miniaturized()
    None => false
  }
  if self.occluded || miniaturized {
    return false
  }
  match self.frame_sub {
    Some(sub) if sub.is_active() => true
    _ => {
      let range = @QuartzCore.CAFrameRateRange::new(60.0, 120.0, 120.0)
      let sub = self.root_view.on_display_frame(
        fn(ts_ms) {
          if self.closed {
            self.stop_display_frame()
            return
          }
          match self.resize_frame_cb {
            Some(rcb) => {
              self.resize_frame_cb = None
              rcb()
            }
            None => ()
          }
          match self.frame_cb {
            Some(cb) => {
              self.frame_cb = None
              cb(ts_ms)
            }
            None => ()
          }
          if self.frame_cb is None && self.resize_frame_cb is None {
            self.stop_display_frame()
          }
        },
        preferred_frame_rate_range=range,
      )
      if sub.is_active() {
        self.frame_sub = Some(sub)
        true
      } else {
        false
      }
    }
  }
}

///|
fn AppKitSurface::apply_occlusion(
  self : AppKitSurface,
  is_occluded : Bool,
) -> Unit {
  if self.closed {
    return
  }
  if is_occluded {
    self.occluded = true
    self.pause_display_link_keeping_cb()
    self.trim_caches()
  } else if self.occluded {
    self.occluded = false
    if self.frame_cb is Some(_) || self.resize_frame_cb is Some(_) {
      ignore(self.ensure_display_link())
    }
  }
}

///|
fn AppKitSurface::handle_occlusion_change(self : AppKitSurface) -> Unit {
  guard self.window is Some(win) else { return }
  let visible = win
    .occlusion_state()
    .contains(@AppKit.NSWindowOcclusionState::visible()) &&
    !win.is_miniaturized()
  self.apply_occlusion(!visible)
}

///|
fn AppKitSurface::schedule_frame(
  self : AppKitSurface,
  frame_cb : (Double) -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  self.frame_cb = Some(frame_cb)
  ignore(self.ensure_display_link())
}

///|
fn AppKitSurface::schedule_resize_frame(
  self : AppKitSurface,
  resize_cb : () -> Unit,
) -> Unit {
  if self.closed {
    return
  }
  self.resize_frame_cb = Some(resize_cb)
  if !self.ensure_display_link() {
    // Headless / offscreen fallback: flush synchronously when no display link is active.
    match self.resize_frame_cb {
      Some(cb) => {
        self.resize_frame_cb = None
        cb()
      }
      None => ()
    }
  }
}

///|
fn AppKitSurface::cancel_resize_frame(self : AppKitSurface) -> Unit {
  self.resize_frame_cb = None
  if self.frame_cb is None {
    self.pause_display_link_keeping_cb()
  }
}

///|
fn AppKitSurface::schedule_flush(
  self : AppKitSurface,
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
fn AppKitSurface::queue_batched_frame(
  self : AppKitSurface,
  view : @AppKit.NSView,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  size_changed : Bool,
) -> Unit {
  let n = self.batch_frame_len
  let cap = self.batch_frame_ptrs.length()
  if n >= cap {
    let next_cap = cap * 2
    let next_ptrs = FixedArray::make(next_cap, 0UL)
    let next_rects = FixedArray::make(next_cap * 4, 0.0)
    let next_flags = FixedArray::make(next_cap, 0)
    let next_refs : FixedArray[@AppKit.NSView?] = FixedArray::make(
      next_cap,
      None,
    )
    for i in 0..<n {
      next_ptrs[i] = self.batch_frame_ptrs[i]
      next_flags[i] = self.batch_frame_flags[i]
      next_refs[i] = self.batch_frame_refs[i]
    }
    for j in 0..<(n * 4) {
      next_rects[j] = self.batch_frame_rects[j]
    }
    self.batch_frame_ptrs = next_ptrs
    self.batch_frame_rects = next_rects
    self.batch_frame_flags = next_flags
    self.batch_frame_refs = next_refs
  }
  self.batch_frame_ptrs[n] = view
    .as_object()
    .raw_ptr()
    .addr()
    .reinterpret_as_uint64()
  self.batch_frame_refs[n] = Some(view)
  let off = n * 4
  self.batch_frame_rects[off] = x
  self.batch_frame_rects[off + 1] = y
  self.batch_frame_rects[off + 2] = w
  self.batch_frame_rects[off + 3] = h
  self.batch_frame_flags[n] = if size_changed { 1 } else { 0 }
  self.batch_frame_len = n + 1
}

///|
fn AppKitSurface::flush_batched_frames(self : AppKitSurface) -> Unit {
  let n = self.batch_frame_len
  if n <= 0 {
    return
  }
  let ptrs = self.batch_frame_ptrs
  let rects = self.batch_frame_rects
  let flags = self.batch_frame_flags
  let refs = self.batch_frame_refs
  let nested = self.flushing_batched_frames
  if nested {
    self.batch_frame_ptrs = FixedArray::make(64, 0UL)
    self.batch_frame_rects = FixedArray::make(256, 0.0)
    self.batch_frame_flags = FixedArray::make(64, 0)
    self.batch_frame_refs = FixedArray::make(64, None)
  } else {
    self.flushing_batched_frames = true
    self.batch_frame_ptrs = self.batch_frame_scratch_ptrs
    self.batch_frame_rects = self.batch_frame_scratch_rects
    self.batch_frame_flags = self.batch_frame_scratch_flags
    self.batch_frame_refs = self.batch_frame_scratch_refs
  }
  self.batch_frame_len = 0
  @AppKit.apply_frames_batch(n, ptrs, rects, flags)
  for i in 0..<n {
    refs[i] = None
  }
  if !nested {
    self.batch_frame_scratch_ptrs = ptrs
    self.batch_frame_scratch_rects = rects
    self.batch_frame_scratch_flags = flags
    self.batch_frame_scratch_refs = refs
    self.flushing_batched_frames = false
  }
}

///|
fn AppKitSurface::commit(self : AppKitSurface) -> Unit {
  if self.closed {
    return
  }
  if !self.in_live_resize && !self.deferred_frame_nodes.is_empty() {
    match self.window {
      Some(win) => if !win.in_live_resize() { self.flush_deferred_frames() }
      None => self.flush_deferred_frames()
    }
  }
  @QuartzCore.CATransaction::without_actions(fn() {
    self.flush_batched_frames()
    flush_pending_label_syncs()
    self.flush_pending_attaches()
    self.flush_pending_scrolls()
    self.flush_dirty_overflow_hit()
    self.flush_dirty_ax_buttons()
    if self.key_view_loop_dirty {
      self.rebuild_key_view_loop()
    }
    // Open any popovers requested open after layout_popover_subpass has sized them.
    if self.has_pending_popovers {
      let mut still_pending = false
      self.nodes.each(fn(_, node) {
        if node.kind == Popover && node.want_open {
          self.try_open_popover(node)
          if node.want_open {
            still_pending = true
          }
        }
      })
      self.has_pending_popovers = still_pending
    }
    self.layout_frame_pass_id += 1
  })
}

///|
fn AppKitSurface::attach_text_field_callbacks(
  self : AppKitSurface,
  id : Int32,
  node : AppKitNode,
  tf : @AppKit.NSTextField,
) -> Unit {
  let applying = node.applying
  node.field_subs.push(
    tf.on_committed_change(fn(_, txt) {
      if !applying.val {
        match self.nodes.get(id) {
          Some(n) => n.last_text_value = txt
          None => ()
        }
        self.emit_event(id, Edit(txt))
      }
    }),
  )
  node.field_subs.push(
    tf.on_submit(fn(txt) {
      if !applying.val {
        let changed = match self.nodes.get(id) {
          Some(n) =>
            if n.last_text_value != txt {
              n.last_text_value = txt
              true
            } else {
              false
            }
          None => false
        }
        if changed {
          self.emit_event(id, Edit(txt))
        }
        self.emit_event(id, KeyDown("Enter"))
      }
    }),
  )
  self.attach_field_focus_notifications(id, node, tf)
}

///|
fn AppKitSurface::attach_field_focus_notifications(
  self : AppKitSurface,
  id : Int32,
  node : AppKitNode,
  tf : @AppKit.NSTextField,
) -> Unit {
  // B-P0-13 / APPKIT-04: emit immediate Focus(true) when NSTextField/NSSearchField
  // becomes first responder (before any keystroke / NSControlTextDidBeginEditing).
  node.field_subs.push(
    tf.on_become_first_responder(fn(field) {
      if self.focused_node != Some(id) {
        match self.focused_node {
          Some(prev) => self.emit_event(prev, Focus(false))
          None => ()
        }
        self.focused_node = Some(id)
        self.emit_event(id, Focus(true))
      }
      let fv = field.as_nsview()
      ignore(fv.scroll_rect_to_visible(fv.bounds()))
    }),
  )
  match @AppKit.ns_control_text_did_begin_editing_notification() {
    Some(name) =>
      node.field_subs.push(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          name,
          object=tf.as_nsobject(),
          fn(_) {
            if self.focused_node != Some(id) {
              match self.focused_node {
                Some(prev) => self.emit_event(prev, Focus(false))
                None => ()
              }
              self.focused_node = Some(id)
              self.emit_event(id, Focus(true))
            }
          },
        ),
      )
    None => ()
  }
  match @AppKit.ns_control_text_did_end_editing_notification() {
    Some(name) =>
      node.field_subs.push(
        @Foundation.NSNotificationCenter::default_center().on_notification(
          name,
          object=tf.as_nsobject(),
          fn(_) {
            if self.focused_node == Some(id) {
              self.focused_node = None
              self.emit_event(id, Focus(false))
            }
          },
        ),
      )
    None => ()
  }
}

///|
fn AppKitSurface::clear_all_hovered_nodes(self : AppKitSurface) -> Unit {
  if self.hovered_nodes.is_empty() {
    return
  }
  let ids : Array[Int32] = []
  for id, _ in self.hovered_nodes {
    ids.push(id)
  }
  self.hovered_nodes.clear()
  for nid in ids {
    match self.nodes.get(nid) {
      Some(n) =>
        if n.is_hovered {
          n.is_hovered = false
          if !n.visuals_applied && n.hover_surface != None {
            apply_surface_and_chrome(n)
          }
          self.emit_event(nid, Hover(false))
        }
      None => ()
    }
  }
}

///|
fn AppKitSurface::sync_hover_tracking(
  self : AppKitSurface,
  node : AppKitNode,
) -> Unit {
  let want = node.hover_enabled ||
    node.hover_surface != None ||
    (node.tracked_states & @UiHostCore.TRACKED_STATE_HOVERED) != 0U
  if !want {
    match node.hover_sub {
      Some(sub) => {
        sub.cancel()
        node.hover_sub = None
      }
      None => ()
    }
    if node.is_hovered {
      node.is_hovered = false
      self.hovered_nodes.remove(node.id)
      if !node.visuals_applied && node.hover_surface != None {
        apply_surface_and_chrome(node)
      }
    }
    return
  }
  if node.hover_sub is Some(_) {
    return
  }
  let node_id = node.id
  let sub = node.view.on_mouse_tracking(
    on_entered=fn(ev) {
      if self.active_live_scrolls > 0 {
        return
      }
      match self.nodes.get(node_id) {
        Some(n) if !n.disabled => {
          if !n.view.is_hit_at_window_point(ev.location_in_window()) {
            return
          }
          n.is_hovered = true
          self.hovered_nodes[node_id] = true
          if n.hover_surface != None && !n.visuals_applied {
            apply_surface_and_chrome(n)
          }
          self.emit_event(node_id, Hover(true))
        }
        _ => ()
      }
    },
    on_exited=fn(_) {
      match self.nodes.get(node_id) {
        Some(n) => {
          let was = n.is_hovered
          n.is_hovered = false
          self.hovered_nodes.remove(node_id)
          if was && n.hover_surface != None && !n.visuals_applied {
            apply_surface_and_chrome(n)
          }
          if was {
            self.emit_event(node_id, Hover(false))
          }
        }
        None => ()
      }
    },
    occlusion_guard=false,
  )
  node.hover_sub = Some(sub)
}

///|
fn AppKitSurface::set_tracked_states(
  self : AppKitSurface,
  node_id : Int32,
  mask : UInt32,
) -> Unit {
  match self.nodes.get(node_id) {
    Some(node) =>
      if node.tracked_states != mask {
        node.tracked_states = mask
        self.sync_hover_tracking(node)
      }
    None => ()
  }
}

///|
/// Return cumulative `(hits, misses)` for the shared layout-wise text measure cache.
pub fn AppKitSurface::text_measure_cache_stats(
  self : AppKitSurface,
) -> (Int64, Int64) {
  (self.text_measure_hits, self.text_measure_misses)
}

///|
/// Tear down all live AppKit widgets, cancel subscriptions, and invalidate pending timers.
pub fn AppKitSurface::close(self : AppKitSurface) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  ignore(appkit_window_slots.close(self.window_key_val))
  self.flush_cb = None
  match self.flush_waker {
    Some(w) => {
      self.flush_waker = None
      w.close()
    }
    None => ()
  }
  self.stop_display_frame()
  match self.window {
    Some(win) => clear_traffic_light_baseline(win)
    None => ()
  }
  self.trim_caches()
  for sub in self.window_subs {
    sub.cancel()
  }
  self.window_subs.clear()
  self.pending_attaches.clear()
  let ids : Array[Int32] = []
  self.nodes.each(fn(id, _) { if id != 0 { ids.push(id) } })
  for id in ids {
    self.destroy_node(id)
  }
  match self.nodes.get(0) {
    Some(root) => {
      set_view_has_overflow_hit(root.view, false)
      root.has_overflow_hit_descendant = false
      root.children.clear()
      root.logical_children.clear()
      root.view.remove_from_superview()
    }
    None => ()
  }
  self.hovered_nodes.clear()
  self.key_view_loop_members.clear()
  self.dirty_ax_buttons.clear()
  self.dirty_overflow_nodes.clear()
  self.dirty_overflow_scratch.clear()
  self.deferred_frame_nodes.clear()
  for i in 0..<self.batch_frame_len {
    self.batch_frame_refs[i] = None
  }
  self.batch_frame_len = 0
  self.free_node_ids.clear()
  self.cached_safe_insets = None
  self.cached_safe_key = None
  self.in_live_resize = false
  self.active_live_scrolls = 0
  self.key_view_loop_dirty = false
  self.by_testid.clear()
  self.focused_node = None
}
