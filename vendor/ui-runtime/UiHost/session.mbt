///|
pub using @HostDriverCore {type HostOps, type HostMotionOps, type DesignHub}

///|
/// Retained host tree node managed by `UiHostSession[Node]`.
///
/// Shared across Tailwind style cascade (`FabricStyle`), incremental layout
/// (`@Taffy.LayoutTree`), gesture/focus tracking, and compositor FLIP/presence
/// transitions.
pub struct HostNode[Node] {
  id : Int32
  mut node : Node
  kind : @UiHostCore.NativeKind
  props : Map[String, @UiHostCore.HostProp]
  mut parent : HostNode[Node]?
  children : Array[HostNode[Node]]
  mut has_events : Bool
  mut has_controlled_prop : Bool
  mut listening : Bool
  mut disposed : Bool
  mut last_edit_val : String?
  mut layout_id : @Taffy.NodeId?
  mut sub_layout_id : @Taffy.NodeId?
  mut style_dirty : Bool
  mut content_dirty : Bool
  mut last_frame : @Taffy.Rect?
  mut natural_frame : @Taffy.Rect?
  mut last_reported_layout : @Taffy.Rect?
  mut scroll_offset_x : Double
  mut scroll_offset_y : Double
  mut last_scroll_size : (Double, Double)?
  priv mut last_scroll_inner_w : Double
  priv mut last_scroll_inner_h : Double
  priv mut last_scroll_safe_insets : @UiHostCore.Insets?
  priv mut last_scroll_scale : Double
  mut last_popover_size : (Double, Double)?
  mut pan_recognizer : @UiHostCore.PanRecognizer?
  mut class_name : String
  mut chrome_override : @FabricStyle.ChromeMode?
  mut theme_scope : String?
  mut data_state : String
  mut hovered : Bool
  mut pressed : Bool
  mut focused : Bool
  mut focus_visible : Bool
  mut tracked_states : UInt32
  mut resolved_layout : @Taffy.LayoutStyle?
  mut committed_visuals : @FabricStyle.NodeVisuals?
  priv mut active_keyframe_anim : String?
  priv mut last_synced_keyframe : String?
  priv mut last_keyframe_w : Double
  priv mut last_keyframe_h : Double
  mut last_node_inherited : @FabricStyle.InheritedContext?
  mut last_child_inherited : @FabricStyle.InheritedContext?
  mut last_pos_mask : UInt32
  mut last_scope : String?
  mut last_rich_resolved : String
  mut event_listener : ((@UiHostCore.HostEvent) -> Unit)?
  mut layout_listener : ((@Taffy.Rect) -> Unit)?
  priv mut node_style_dirty : Bool
  priv mut descendant_style_dirty : Bool
  priv mut descendant_layout_dirty : Bool
  priv mut children_pos_dirty : Bool
  priv mut layout_children_dirty : Bool
  priv mut last_parent_ox : Double
  priv mut last_parent_oy : Double
  priv mut last_self_ox : Double
  priv mut last_self_oy : Double
  priv mut has_layout_transition_prop : Bool
  priv mut last_ancestor_styled : Bool
  priv mut z_order_dirty : Bool
  priv mut has_custom_z_order : Bool
  priv mut propagated_z_index : Int32
  priv native_child_order : Array[Int32]
  priv mut sticky_child_count : Int32
  priv mut sticky_pinned : Bool
  priv mut refresh_child_count : Int32
  priv mut vp_dep : Int32
  priv mut has_pos_variant : Bool
  priv mut legacy_style_prop_count : Int32
  priv mut host_view_alive : Bool
  priv mut last_style_epoch : UInt64
  priv mut last_passthrough_inherited : @FabricStyle.InheritedContext?
  priv mut portal_boundary : Bool
  priv leaf_measure_cache : Array[(Double, Double, Double, Double)]
  priv mut lm0_ew : Double
  priv mut lm0_eh : Double
  priv mut lm0_w : Double
  priv mut lm0_h : Double
  priv mut lm1_ew : Double
  priv mut lm1_eh : Double
  priv mut lm1_w : Double
  priv mut lm1_h : Double
  priv mut leaf_baseline_cache : Double??
}

///|
fn[Node] mark_node_style_dirty(live : HostNode[Node]) -> Unit {
  live.node_style_dirty = true
  let mut cur = live.parent
  while cur is Some(p) {
    if p.descendant_style_dirty {
      break
    }
    p.descendant_style_dirty = true
    cur = p.parent
  }
}

///|
fn[Node] mark_ancestors_style_dirty(live : HostNode[Node]) -> Unit {
  let mut cur = live.parent
  while cur is Some(p) {
    p.node_style_dirty = true
    p.descendant_style_dirty = true
    cur = p.parent
  }
}

///|
fn[Node] mark_node_layout_dirty(live : HostNode[Node]) -> Unit {
  let mut cur = live.parent
  while cur is Some(p) {
    if p.descendant_layout_dirty {
      break
    }
    p.descendant_layout_dirty = true
    cur = p.parent
  }
}

///|
fn[Node] UiHostSession::allows_pointer_event(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Bool {
  match self.style_driver {
    Some(sd) => (sd.allows_pointer_event)(live)
    None => true
  }
}

///|
fn[Node] UiHostSession::mark_style_dirty(self : UiHostSession[Node]) -> Unit {
  match self.style_driver {
    Some(sd) => (sd.mark_dirty)()
    None => ()
  }
}

///|
fn[Node] UiHostSession::mark_full_style_dirty_if_styled(
  self : UiHostSession[Node],
) -> Unit {
  match self.style_driver {
    Some(sd) => (sd.mark_full_dirty)()
    None => ()
  }
}

///|
pub fn[Node] UiHostSession::style_epoch(self : UiHostSession[Node]) -> UInt64 {
  match self.style_driver {
    Some(sd) => (sd.style_epoch)()
    None => 0UL
  }
}

///|
pub fn[Node] UiHostSession::viewport_dep_counts(
  self : UiHostSession[Node],
) -> (Int32, Int32) {
  match self.style_driver {
    Some(sd) => ((sd.vp_breakpoint_node_count)(), (sd.vp_unit_node_count)())
    None => (0, 0)
  }
}

///|
fn[Node] node_is_disabled(live : HostNode[Node]) -> Bool {
  live.props.get("disabled") is Some(Disabled(true))
}

///|
pub impl[Node] Eq for HostNode[Node] with fn equal(self, other) {
  self.id == other.id
}

///|
pub fn is_controlled_prop_key(
  kind : @UiHostCore.NativeKind,
  key : String,
) -> Bool {
  match (kind, key) {
    (TextField | SearchField, "value") => true
    (Checkbox | Switch, "checked") => true
    (Segmented, "selected") => true
    (Slider, "num_value") => true
    _ => false
  }
}

///|
fn strip_custom_prop_prefix(key : String) -> String {
  if key.has_prefix("custom:") {
    key.unsafe_substring(start=7, end=key.length())
  } else {
    key
  }
}

///|
/// Whether `key` is a controlled property for `kind` on `self`, checking both
/// built-in widget rules and `HostCustomViewSpec::controlled_props` (accepting
/// either bare `"checked"` or `"custom:checked"`).
pub fn[Node] UiHostSession::is_controlled_prop(
  self : UiHostSession[Node],
  kind : @UiHostCore.NativeKind,
  key : String,
) -> Bool {
  if is_controlled_prop_key(kind, key) {
    return true
  }
  match kind {
    Custom(name) =>
      match self.host.custom_views.get(name) {
        Some(spec) => {
          let bare = strip_custom_prop_prefix(key)
          spec.controlled_props.contains(key) ||
          spec.controlled_props.contains(bare)
        }
        None => false
      }
    _ => false
  }
}

///|
/// Returns declared `controlled_props` for `Custom(name)` views, or `[]` for
/// built-in widget kinds / unregistered custom views.
pub fn[Node] UiHostSession::controlled_props_for(
  self : UiHostSession[Node],
  kind : @UiHostCore.NativeKind,
) -> Array[String] {
  match kind {
    Custom(name) =>
      match self.host.custom_views.get(name) {
        Some(spec) => spec.controlled_props
        None => []
      }
    _ => []
  }
}

///|
fn[Node] UiHostSession::has_any_controlled_prop(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Bool {
  for k, _ in live.props {
    if self.is_controlled_prop(live.kind, k) {
      return true
    }
  }
  false
}

///|
fn build_pan_config(
  props : Map[String, @UiHostCore.HostProp],
) -> @UiHostCore.PanConfig {
  let threshold = match props.get("pan_threshold") {
    Some(PanThreshold(v)) => v
    _ => 10.0
  }
  let axis = match props.get("pan_axis") {
    Some(PanAxis(a)) => a
    _ => @UiHostCore.PanAxis::Any
  }
  let capture = match props.get("pan_capture") {
    Some(PanCapture(b)) => b
    _ => false
  }
  let cancelable = match props.get("pan_cancelable") {
    Some(PanCancelable(b)) => b
    _ => true
  }
  @UiHostCore.PanConfig::make(threshold~, axis~, capture~, cancelable~)
}

///|
fn[Node] sync_pan_recognizer(live : HostNode[Node]) -> Unit {
  let enabled = match live.props.get("pan_enabled") {
    Some(PanEnabled(true)) => true
    _ => false
  }
  if !enabled {
    live.pan_recognizer = None
    return
  }
  let cfg = build_pan_config(live.props)
  match live.pan_recognizer {
    Some(r) if r.config() == cfg => ()
    _ => live.pan_recognizer = Some(@UiHostCore.PanRecognizer::new(config=cfg))
  }
}

///|
/// Framework-agnostic retained UI host session owning:
/// - Retained node tree & properties
/// - Dual-track `@FabricStyle.StyleEngine` cascade + Tailwind transitions
/// - Embedded `@Taffy.LayoutTree` solver (or host-layout FLIP tracking)
/// - Pointer/Pan/Hover/Focus state machine & controlled widget echo tracking
/// - `@Fabric.FrameProfiler` + frame animation loop
///
/// Consumed directly by `opraying/ui-native` (Effect UI Reconciler), `Holt`
/// (`NativeSession` & `HermesSession`), or standalone imperative callers.
pub struct UiHostSession[Node] {
  priv host : @HostDriverCore.HostOps[Node]
  priv style_driver : StyleDriver[Node]?
  priv layout_driver : LayoutDriver[Node]?
  priv mut dark_val : Bool
  priv mut window_active_val : Bool
  priv mut reduce_motion_val : Bool
  priv mut rtl_val : Bool
  priv mut safe_area_val : (Double, Double, Double, Double)
  priv host_flip : HostFlipState?
  priv root_live : HostNode[Node]
  priv nodes_by_id : Map[Int32, HostNode[Node]]
  priv by_testid : Map[String, Array[HostNode[Node]]]
  priv next_live_id : Ref[Int32]
  priv frame_profiler : @Fabric.FrameProfiler
  priv now_us : () -> Int64
  priv mark_needs_layout : (() -> Unit)?
  priv active_pan_owner : Ref[HostNode[Node]?]
  priv active_pressed : Ref[HostNode[Node]?]
  priv active_focused : Ref[HostNode[Node]?]
  priv hovered_node : Ref[HostNode[Node]?]
  priv pending_tx_anim : Ref[@UiHostCore.AnimTransition?]
  priv ev_input_start_us : Ref[Int64?]
  priv flush_start_us : Ref[Int64?]
  priv batch_start_us : Ref[Int64]
  priv batch_nodes_created : Ref[Int32]
  priv batch_nodes_patched : Ref[Int32]
  priv mut batch_depth : Int32
  priv mut in_end_batch : Bool
  priv mut needs_followup_flush : Bool
  priv mut host_dirty : Bool
  priv anim_registry : @UiHostCore.AnimRegistry
  priv mut anim_registry_pushed : Bool
  priv recycle_pool : HostViewRecyclePool[Node]
  priv retiring_nodes : Map[Int32, Bool]
  priv retiring_by_parent : Map[Int32, Array[(Int32, () -> Unit)]]
  priv mut display_mode_val : DisplayMode
  priv mut needs_resume_flush : Bool
  priv in_advance_frame : Ref[Bool]
  priv adv_reconcile_us : Ref[Int64]
  priv adv_style_us : Ref[Int64]
  priv adv_layout_us : Ref[Int64]
  priv adv_layout_ran : Ref[Bool]
  priv adv_patched : Ref[Int32]
  priv adv_created : Ref[Int32]
  priv frame_scheduled : Ref[Bool]
  priv prev_frame_ts : Ref[Double?]
  priv frame_late_gate : @UiHostCore.FrameLateGate
  priv mut window_key_val : @UiHostCore.WindowKey
  priv mut stale_window_events : Int64
  priv mut anim_wakeup_unsub : () -> Unit
  priv device_unsubs : Array[() -> Unit]
  priv mut on_before_input : () -> Unit
  priv mut on_after_input : () -> Unit
  priv mut on_async_style_dirty : (() -> Unit)?
  priv mut global_event_sink : ((Int32, @UiHostCore.HostEvent) -> Unit)?
  priv global_event_sinks : Array[
    (Int32, (Int32, @UiHostCore.HostEvent) -> Unit),
  ]
  priv mut next_global_sink_id : Int32
  priv op_handlers : Map[
    String,
    (Int32?, @UiHostCore.HostPropValue) -> Result[
      @UiHostCore.HostPropValue,
      String,
    ],
  ]
  priv op_prefix_handlers : Array[
    (
      String,
      (String, Int32?, @UiHostCore.HostPropValue) -> Result[
        @UiHostCore.HostPropValue,
        String,
      ],
    ),
  ]
  priv before_flush_hooks : Array[(Int32, () -> Unit)]
  priv after_flush_hooks : Array[(Int32, () -> Unit)]
  priv mut next_hook_id : Int32
  priv dispose_hooks : Array[() -> Unit]
  priv disposed : Ref[Bool]
  priv device_hub : @UiHostCore.HostDeviceHub?
  priv warned_custom_views : Map[String, Bool]
  priv fallback_views : Map[String, @UiHostCore.HostCustomViewSpec[Node]]
  priv mut diagnostic_handler : ((String) -> Unit)?
}

///|
fn elapsed_us(start : Int64, end : Int64) -> Int64 {
  if end > start {
    end - start
  } else {
    0L
  }
}

///|
/// Create a `UiHostSession[Node]` bound to `host`.
///
/// When `use_engine_layout` is omitted, follows `host.engine_layout`. Pass
/// `use_engine_layout=false` when the host performs layout natively (e.g. DOM/CSS).
pub fn[Node] UiHostSession::new(
  host : @HostDriverCore.HostOps[Node],
  use_engine_layout? : Bool,
  device? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  design_hub? : @HostDriverCore.DesignHub,
  profiler? : @Fabric.FrameProfiler,
  clock_us? : () -> Int64,
  window_key? : @UiHostCore.WindowKey,
) -> UiHostSession[Node] {
  let effective_engine_layout = use_engine_layout.unwrap_or(host.engine_layout)
  let initial_design = match (design, design_hub) {
    (Some(d), _) => Some(d)
    (None, Some(dh)) => Some(dh.active_design_system())
    (None, None) => None
  }
  let initial_dark = match device {
    Some(hub) => hub.state().color_scheme == Dark
    None => false
  }
  let initial_window_active = match device {
    Some(hub) => hub.window_active()
    None => true
  }
  let initial_reduce_motion = match device {
    Some(hub) => hub.state().accessibility.reduce_motion
    None => false
  }
  let initial_rtl = match device {
    Some(hub) => hub.is_rtl()
    None => false
  }
  let initial_safe_area = match device {
    Some(hub) => clamp_safe_area_insets(hub.state().safe_area)
    None => (0.0, 0.0, 0.0, 0.0)
  }
  let style_state : StyleState[Node] = StyleState::new(
    design?=initial_design,
    dark=initial_dark,
    window_active=initial_window_active,
    reduce_motion=initial_reduce_motion,
    rtl=initial_rtl,
    safe_area=initial_safe_area,
  )
  let layout_driver : LayoutDriver[Node]? = if effective_engine_layout {
    Some(make_taffy_layout_driver(host, style_state))
  } else {
    None
  }
  style_state.defer_visuals_until_post_layout = layout_driver is Some(_)
  let style_driver = Some(make_fabric_style_driver(host, style_state))
  UiHostSession::new_internal(
    host,
    style_driver,
    layout_driver,
    initial_dark,
    initial_window_active,
    initial_reduce_motion,
    initial_rtl,
    initial_safe_area,
    device?,
    design_hub?,
    profiler?,
    clock_us?,
    window_key?,
  )
}

///|
/// Create a CSS-Native `UiHostSession[Node]` with zero embedded `@FabricStyle`
/// or `@Taffy` layout drivers so Web builds eliminate unused style/layout code.
pub fn[Node] UiHostSession::new_css_native(
  host : @HostDriverCore.HostOps[Node],
  device? : @UiHostCore.HostDeviceHub,
  profiler? : @Fabric.FrameProfiler,
  clock_us? : () -> Int64,
  window_key? : @UiHostCore.WindowKey,
) -> UiHostSession[Node] {
  let initial_dark = match device {
    Some(hub) => hub.state().color_scheme == Dark
    None => false
  }
  let initial_window_active = match device {
    Some(hub) => hub.window_active()
    None => true
  }
  let initial_reduce_motion = match device {
    Some(hub) => hub.state().accessibility.reduce_motion
    None => false
  }
  let initial_rtl = match device {
    Some(hub) => hub.is_rtl()
    None => false
  }
  let initial_safe_area = match device {
    Some(hub) => clamp_safe_area_insets(hub.state().safe_area)
    None => (0.0, 0.0, 0.0, 0.0)
  }
  let session = UiHostSession::new_internal(
    host,
    None,
    None,
    initial_dark,
    initial_window_active,
    initial_reduce_motion,
    initial_rtl,
    initial_safe_area,
    device?,
    profiler?,
    clock_us?,
    window_key?,
  )
  if initial_dark {
    ignore((host.run_host_effect)("__dark_mode", None, "1"))
  }
  session
}

///|
fn[Node] UiHostSession::new_internal(
  host : @HostDriverCore.HostOps[Node],
  style_driver : StyleDriver[Node]?,
  layout_driver : LayoutDriver[Node]?,
  initial_dark : Bool,
  initial_window_active : Bool,
  initial_reduce_motion : Bool,
  initial_rtl : Bool,
  initial_safe_area : (Double, Double, Double, Double),
  device? : @UiHostCore.HostDeviceHub,
  design_hub? : @HostDriverCore.DesignHub,
  profiler? : @Fabric.FrameProfiler,
  clock_us? : () -> Int64,
  window_key? : @UiHostCore.WindowKey,
) -> UiHostSession[Node] {
  let frame_profiler = profiler.unwrap_or(@Fabric.FrameProfiler::new())
  let now_us : () -> Int64 = clock_us.unwrap_or(fn() {
    @env.now().reinterpret_as_int64() * 1000L
  })
  let root_live : HostNode[Node] = {
    id: 0,
    node: (host.root_node)(),
    kind: @UiHostCore.NativeKind::VStack,
    props: Map([]),
    parent: None,
    children: [],
    has_events: false,
    has_controlled_prop: false,
    listening: false,
    disposed: false,
    last_edit_val: None,
    layout_id: None,
    sub_layout_id: None,
    style_dirty: false,
    content_dirty: false,
    last_frame: None,
    natural_frame: None,
    last_reported_layout: None,
    scroll_offset_x: 0.0,
    scroll_offset_y: 0.0,
    last_scroll_size: None,
    last_scroll_inner_w: -1.0,
    last_scroll_inner_h: -1.0,
    last_scroll_safe_insets: None,
    last_scroll_scale: 0.0,
    last_popover_size: None,
    pan_recognizer: None,
    class_name: "",
    chrome_override: None,
    theme_scope: None,
    data_state: "",
    hovered: false,
    pressed: false,
    focused: false,
    focus_visible: false,
    tracked_states: 0U,
    resolved_layout: None,
    committed_visuals: None,
    active_keyframe_anim: None,
    last_synced_keyframe: None,
    last_keyframe_w: 0.0,
    last_keyframe_h: 0.0,
    last_node_inherited: None,
    last_child_inherited: None,
    last_pos_mask: 0U,
    last_scope: None,
    last_rich_resolved: "",
    event_listener: None,
    layout_listener: None,
    node_style_dirty: false,
    descendant_style_dirty: false,
    descendant_layout_dirty: false,
    children_pos_dirty: false,
    layout_children_dirty: false,
    last_parent_ox: 0.0 / 0.0,
    last_parent_oy: 0.0 / 0.0,
    last_self_ox: 0.0 / 0.0,
    last_self_oy: 0.0 / 0.0,
    has_layout_transition_prop: false,
    last_ancestor_styled: false,
    z_order_dirty: false,
    has_custom_z_order: false,
    propagated_z_index: 0,
    native_child_order: [],
    sticky_child_count: 0,
    sticky_pinned: false,
    refresh_child_count: 0,
    vp_dep: 0,
    has_pos_variant: false,
    legacy_style_prop_count: 0,
    host_view_alive: true,
    last_style_epoch: 0UL,
    last_passthrough_inherited: None,
    portal_boundary: false,
    leaf_measure_cache: [],
    lm0_ew: 0.0 / 0.0,
    lm0_eh: 0.0 / 0.0,
    lm0_w: 0.0,
    lm0_h: 0.0,
    lm1_ew: 0.0 / 0.0,
    lm1_eh: 0.0 / 0.0,
    lm1_w: 0.0,
    lm1_h: 0.0,
    leaf_baseline_cache: None,
  }
  let host_flip : HostFlipState? = if layout_driver is None &&
    host.motion is Some(_) {
    Some(HostFlipState::new())
  } else {
    None
  }
  let mark_needs_layout : (() -> Unit)? = match layout_driver {
    Some(d) => Some(d.mark_needs_layout)
    None => None
  }
  let anim_registry = @UiHostCore.AnimRegistry::new()
  let session : UiHostSession[Node] = {
    host,
    style_driver,
    layout_driver,
    dark_val: initial_dark,
    window_active_val: initial_window_active,
    reduce_motion_val: initial_reduce_motion,
    rtl_val: initial_rtl,
    safe_area_val: initial_safe_area,
    host_flip,
    root_live,
    nodes_by_id: Map([]),
    by_testid: Map([]),
    next_live_id: Ref(1),
    frame_profiler,
    now_us,
    mark_needs_layout,
    active_pan_owner: Ref(None),
    active_pressed: Ref(None),
    active_focused: Ref(None),
    hovered_node: Ref(None),
    pending_tx_anim: Ref(None),
    ev_input_start_us: Ref(None),
    flush_start_us: Ref(None),
    batch_start_us: Ref(0L),
    batch_nodes_created: Ref(0),
    batch_nodes_patched: Ref(0),
    batch_depth: 0,
    in_end_batch: false,
    needs_followup_flush: false,
    host_dirty: false,
    anim_registry,
    anim_registry_pushed: false,
    recycle_pool: HostViewRecyclePool::new(),
    retiring_nodes: Map([]),
    retiring_by_parent: Map([]),
    display_mode_val: Visible,
    needs_resume_flush: false,
    in_advance_frame: Ref(false),
    adv_reconcile_us: Ref(0L),
    adv_style_us: Ref(0L),
    adv_layout_us: Ref(0L),
    adv_layout_ran: Ref(false),
    adv_patched: Ref(0),
    adv_created: Ref(0),
    frame_scheduled: Ref(false),
    prev_frame_ts: Ref(None),
    frame_late_gate: @UiHostCore.FrameLateGate::new(),
    window_key_val: window_key.unwrap_or(@UiHostCore.WindowKey::make(0U, 1U)),
    stale_window_events: 0L,
    anim_wakeup_unsub: fn() { () },
    device_unsubs: [],
    on_before_input: fn() { () },
    on_after_input: fn() { () },
    on_async_style_dirty: None,
    global_event_sink: None,
    global_event_sinks: [],
    next_global_sink_id: 1,
    op_handlers: Map([]),
    op_prefix_handlers: [],
    before_flush_hooks: [],
    after_flush_hooks: [],
    next_hook_id: 1,
    dispose_hooks: [],
    disposed: Ref(false),
    device_hub: device,
    warned_custom_views: Map([]),
    fallback_views: Map([]),
    diagnostic_handler: None,
  }
  session.anim_wakeup_unsub = session.anim_registry.on_wakeup(fn() {
    session.schedule_anim_tick()
  })
  match device {
    Some(hub) => session.wire_device_hub(hub)
    None => ()
  }
  match design_hub {
    Some(dh) => session.wire_design_hub(dh)
    None => ()
  }
  session
}

///|
fn[Node] UiHostSession::wire_design_hub(
  self : UiHostSession[Node],
  dh : @HostDriverCore.DesignHub,
) -> Unit {
  let notify_or_restyle = fn() {
    if self.disposed.val {
      return
    }
    self.mark_full_style_dirty_if_styled()
    match self.on_async_style_dirty {
      Some(cb) => cb()
      None => self.run_dirty_style_and_commit()
    }
  }
  match self.style_driver {
    Some(sd) => {
      self.device_unsubs.push(
        dh.on_design_system(fn(d) {
          (sd.set_design)(d)
          notify_or_restyle()
        }),
      )
      for entry in dh.scoped_designs_snapshot() {
        let (scope, d, dark_opt) = entry
        (sd.set_scoped_design)(scope, d, dark_opt)
      }
      self.device_unsubs.push(
        dh.on_scoped_design(fn(scope, d, dark_opt) {
          (sd.set_scoped_design)(scope, d, dark_opt)
          notify_or_restyle()
        }),
      )
    }
    None => ()
  }
}

///|
fn[Node] UiHostSession::wire_device_hub(
  self : UiHostSession[Node],
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  let notify_or_restyle = fn() {
    if self.disposed.val {
      return
    }
    self.mark_full_style_dirty_if_styled()
    match self.on_async_style_dirty {
      Some(cb) => cb()
      None => self.run_dirty_style_and_commit()
    }
  }
  self.device_unsubs.push(
    hub.on_color_scheme(fn(scheme) {
      let next_dark = scheme == Dark
      if self.dark_val != next_dark {
        self.dark_val = next_dark
        match self.style_driver {
          Some(sd) => (sd.set_dark)(next_dark)
          None => ()
        }
        ignore(
          (self.host.run_host_effect)(
            "__dark_mode",
            None,
            if next_dark {
              "1"
            } else {
              "0"
            },
          ),
        )
        notify_or_restyle()
      }
    }),
  )
  self.device_unsubs.push(
    hub.on_window_active(fn(active) {
      if self.window_active_val != active {
        self.window_active_val = active
        match self.style_driver {
          Some(sd) => (sd.set_window_active)(active)
          None => ()
        }
        notify_or_restyle()
      }
    }),
  )
  self.device_unsubs.push(
    hub.on_accessibility(fn(acc) {
      if self.reduce_motion_val != acc.reduce_motion {
        self.reduce_motion_val = acc.reduce_motion
        match self.style_driver {
          Some(sd) => (sd.set_reduce_motion)(acc.reduce_motion)
          None => ()
        }
        notify_or_restyle()
      }
    }),
  )
  self.device_unsubs.push(
    hub.on_direction(fn(dir) {
      let next_rtl = dir == Rtl
      if self.rtl_val != next_rtl {
        self.rtl_val = next_rtl
        match self.style_driver {
          Some(sd) => (sd.set_rtl)(next_rtl)
          None => ()
        }
        notify_or_restyle()
      }
    }),
  )
  self.device_unsubs.push(
    hub.on_safe_area(fn(ins) {
      let next = clamp_safe_area_insets(ins)
      if self.safe_area_val != next {
        self.safe_area_val = next
        match self.style_driver {
          Some(sd) => (sd.set_safe_area)(next)
          None => ()
        }
        notify_or_restyle()
      }
    }),
  )
}

///|
/// Register optional lifecycle hooks used by higher-level reconcilers (`UiNativeReconciler`)
/// to bracket host event dispatch and defer ambient style updates inside `send()`.
pub fn[Node] UiHostSession::set_runtime_hooks(
  self : UiHostSession[Node],
  on_before_input? : () -> Unit,
  on_after_input? : () -> Unit,
  on_async_style_dirty? : (() -> Unit)?,
) -> Unit {
  match on_before_input {
    Some(f) => self.on_before_input = f
    None => ()
  }
  match on_after_input {
    Some(f) => self.on_after_input = f
    None => ()
  }
  match on_async_style_dirty {
    Some(opt) => self.on_async_style_dirty = opt
    None => ()
  }
}

///|
/// Mark the start of an explicit flush/reconcile timing measurement (for FrameProfiler).
pub fn[Node] UiHostSession::mark_flush_start(
  self : UiHostSession[Node],
) -> Unit {
  self.flush_start_us.val = Some((self.now_us)())
}

///|
/// Return the root `HostNode[Node]` (id `0`).
pub fn[Node] UiHostSession::root_node(
  self : UiHostSession[Node],
) -> HostNode[Node] {
  self.root_live
}

///|
/// Return the root session node id (`0`).
pub fn[Node] UiHostSession::root_id(self : UiHostSession[Node]) -> Int32 {
  self.root_live.id
}

///|
/// Return the parent session id of `id` if mounted under a parent.
pub fn[Node] UiHostSession::parent_of(
  self : UiHostSession[Node],
  id : Int32,
) -> Int32? {
  match self.get_node(id) {
    Some(live) => live.parent.map(fn(p) { p.id })
    None => None
  }
}

///|
/// Return the ordered child session ids of `id` (empty if missing).
pub fn[Node] UiHostSession::children_of(
  self : UiHostSession[Node],
  id : Int32,
) -> Array[Int32] {
  match self.get_node(id) {
    Some(live) => live.children.map(fn(ch) { ch.id })
    None => []
  }
}

///|
/// Return the `NativeKind` of node `id`, if alive.
pub fn[Node] UiHostSession::node_kind_of(
  self : UiHostSession[Node],
  id : Int32,
) -> @UiHostCore.NativeKind? {
  self.get_node(id).map(fn(n) { n.kind })
}

///|
/// Return the non-empty `testid` prop set on node `id`, if any.
pub fn[Node] UiHostSession::node_testid_of(
  self : UiHostSession[Node],
  id : Int32,
) -> String? {
  match self.get_node(id) {
    Some(live) =>
      match live.props.get("testid") {
        Some(TestId(tid)) if !tid.is_empty() => Some(tid)
        _ => None
      }
    None => None
  }
}

///|
fn[Node] UiHostSession::index_node_testid(
  self : UiHostSession[Node],
  live : HostNode[Node],
  tid : String,
) -> Unit {
  if tid.is_empty() {
    return
  }
  match self.by_testid.get(tid) {
    Some(arr) => {
      for existing in arr {
        if existing.id == live.id {
          return
        }
      }
      arr.push(live)
    }
    None => self.by_testid[tid] = [live]
  }
}

///|
fn[Node] UiHostSession::unindex_node_testid(
  self : UiHostSession[Node],
  live : HostNode[Node],
  tid : String,
) -> Unit {
  if tid.is_empty() {
    return
  }
  match self.by_testid.get(tid) {
    Some(arr) => {
      for i = 0; i < arr.length(); i = i + 1 {
        if arr[i].id == live.id {
          ignore(arr.remove(i))
          break
        }
      }
      if arr.is_empty() {
        self.by_testid.remove(tid)
      }
    }
    None => ()
  }
}

///|
fn[Node] UiHostSession::unindex_node_current_testid(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  match live.props.get("testid") {
    Some(TestId(tid)) => self.unindex_node_testid(live, tid)
    _ => ()
  }
}

///|
fn[Node] node_attached_to_root(cand : HostNode[Node], root_id : Int32) -> Bool {
  let mut cur : HostNode[Node]? = Some(cand)
  while true {
    match cur {
      None => return false
      Some(node) => {
        if node.disposed {
          return false
        }
        if node.id == root_id {
          return true
        }
        cur = node.parent
      }
    }
  }
  false
}

///|
/// Depth-first search from `root_node()` for the first live node whose `testid` matches.
pub fn[Node] UiHostSession::find_node_by_testid(
  self : UiHostSession[Node],
  testid : String,
) -> Int32? {
  if testid.is_empty() {
    return None
  }
  match self.by_testid.get(testid) {
    None => return None
    Some(arr) => {
      if arr.is_empty() {
        return None
      }
      if arr.length() == 1 {
        let cand = arr[0]
        if cand.props.get("testid") == Some(TestId(testid)) &&
          node_attached_to_root(cand, self.root_live.id) {
          return Some(cand.id)
        }
        return None
      }
    }
  }
  fn walk(node : HostNode[Node]) -> Int32? {
    match node.props.get("testid") {
      Some(TestId(tid)) if tid == testid => return Some(node.id)
      _ => ()
    }
    for ch in node.children {
      match walk(ch) {
        Some(found) => return Some(found)
        None => ()
      }
    }
    None
  }
  walk(self.root_live)
}

///|
/// Look up a live `HostNode[Node]` by internal session id (`0` returns root).
pub fn[Node] UiHostSession::get_node(
  self : UiHostSession[Node],
  id : Int32,
) -> HostNode[Node]? {
  if id == 0 {
    Some(self.root_live)
  } else {
    self.nodes_by_id.get(id)
  }
}

///|
/// Return the backend host node handle bound to `id`, if alive.
pub fn[Node] UiHostSession::host_node_of(
  self : UiHostSession[Node],
  id : Int32,
) -> Node? {
  self.get_node(id).map(fn(n) { n.node })
}

///|
/// Return the number of live child/widget nodes currently tracked in `self` (excluding root).
pub fn[Node] UiHostSession::node_count(self : UiHostSession[Node]) -> Int32 {
  self.nodes_by_id.length()
}

///|
fn[Node] UiHostSession::current_layout_passes(
  self : UiHostSession[Node],
) -> Int32 {
  match self.layout_driver {
    Some(d) => (d.layout_pass_count)()
    None => 0
  }
}

///|
fn[Node] UiHostSession::take_input_us(self : UiHostSession[Node]) -> Int64 {
  match self.ev_input_start_us.val {
    Some(t0) => {
      self.ev_input_start_us.val = None
      elapsed_us(t0, (self.now_us)())
    }
    None => 0L
  }
}

///|
/// Return the session-scoped `AnimRegistry` owning `AnimValue`s bound to `self`.
pub fn[Node] UiHostSession::anim_registry(
  self : UiHostSession[Node],
) -> @UiHostCore.AnimRegistry {
  self.anim_registry
}

///|
/// Explicitly bind an `AnimValue` to this session's isolated `AnimRegistry`.
pub fn[Node] UiHostSession::attach_anim_value(
  self : UiHostSession[Node],
  av : @UiHostCore.AnimValue,
) -> Unit {
  av.bind_registry(self.anim_registry)
}

///|
/// Return `true` if any `AnimValue` bound to `self`, `LayoutAnimation`, or Tailwind CSS transition is active.
pub fn[Node] UiHostSession::has_active_animations(
  self : UiHostSession[Node],
) -> Bool {
  if self.disposed.val {
    return false
  }
  if self.anim_registry.has_active() {
    return true
  }
  if self.host.motion is Some(_) {
    return false
  }
  match self.style_driver {
    Some(sd) => if (sd.has_active_transitions)() { return true }
    None => ()
  }
  match self.layout_driver {
    Some(d) => (d.has_active_anims)()
    None => false
  }
}

///|
/// Advance active `AnimValue`, Tailwind transition, and `LayoutAnimation` frame
/// interpolations deterministically by `dt_ms` milliseconds. Returns `true`
/// while any animation remains in flight.
pub fn[Node] UiHostSession::advance_frame_ms(
  self : UiHostSession[Node],
  dt_ms : Double,
) -> Bool {
  if self.disposed.val || self.display_mode_val != Visible {
    return false
  }
  self.in_advance_frame.val = true
  self.adv_reconcile_us.val = 0L
  self.adv_style_us.val = 0L
  self.adv_layout_us.val = 0L
  self.adv_layout_ran.val = false
  self.adv_patched.val = 0
  self.adv_created.val = 0
  let t0 = (self.now_us)()
  // B-P1-16: batch all reactive AnimValue updates for this frame inside ONE
  // begin_batch/end_batch scope so N active animations trigger at most one
  // style/layout/commit cycle instead of N per frame.
  let was_outer = self.batch_depth == 0 && !self.in_end_batch
  if was_outer {
    self.begin_batch()
  }
  let mut still_running = self.anim_registry.advance_ms(dt_ms)
  if was_outer {
    self.finish_outer_batch(do_commit=false)
  }
  let mut patched_count = 0
  let t_sty0 = (self.now_us)()
  match self.style_driver {
    Some(sd) => {
      (sd.reset_patches_applied)()
      if (sd.step_transitions)(self.nodes_by_id, dt_ms) {
        still_running = true
      }
      patched_count = (sd.patches_applied)()
      (sd.reset_patches_applied)()
    }
    None => ()
  }
  let t_sty1 = (self.now_us)()
  self.adv_style_us.val += elapsed_us(t_sty0, t_sty1)
  self.adv_patched.val += patched_count
  let prev_passes = self.current_layout_passes()
  match self.layout_driver {
    Some(d) => if (d.step_frame_anims)(dt_ms) { still_running = true }
    None => ()
  }
  let layout_ran = self.current_layout_passes() != prev_passes
  let t_lay1 = if layout_ran {
    self.adv_layout_ran.val = true
    let t = (self.now_us)()
    self.adv_layout_us.val += elapsed_us(t_sty1, t)
    t
  } else {
    t_sty1
  }
  self.dispatch_layout_reports()
  (self.host.commit)()
  let t_com1 = (self.now_us)()
  self.in_advance_frame.val = false
  self.frame_profiler.record(
    reconcile_us=self.adv_reconcile_us.val,
    style_us=self.adv_style_us.val,
    layout_us=self.adv_layout_us.val,
    commit_us=elapsed_us(t_lay1, t_com1),
    total_us=elapsed_us(t0, t_com1),
    layout_skipped=!self.adv_layout_ran.val,
    nodes_patched=self.adv_patched.val,
    nodes_created=self.adv_created.val,
  )
  still_running
}

///|
fn[Node] UiHostSession::schedule_anim_tick(self : UiHostSession[Node]) -> Unit {
  if self.disposed.val || self.display_mode_val != Visible {
    self.frame_late_gate.break_chain()
    self.frame_scheduled.val = false
    self.prev_frame_ts.val = None
    return
  }
  if !self.has_active_animations() {
    self.frame_late_gate.break_chain()
    self.frame_scheduled.val = false
    self.prev_frame_ts.val = None
    return
  }
  if self.frame_scheduled.val || self.frame_late_gate.is_scheduled() {
    return
  }
  match self.host.schedule_frame {
    Some(sched) => {
      guard self.frame_late_gate.request_next() is Some(token) else { return }
      self.frame_scheduled.val = true
      sched(fn(now_ms : Double) {
        self.frame_scheduled.val = false
        let want_next = self.frame_late_gate.on_frame(token, fn() {
          if self.disposed.val || self.display_mode_val != Visible {
            self.prev_frame_ts.val = None
            return false
          }
          let dt_ms = if now_ms > 0.0 {
            let dt = match self.prev_frame_ts.val {
              Some(prev) => {
                let raw = now_ms - prev
                if raw < 1.0 {
                  1.0
                } else if raw > 50.0 {
                  50.0
                } else {
                  raw
                }
              }
              None => 16.6666667
            }
            self.prev_frame_ts.val = Some(now_ms)
            dt
          } else {
            self.prev_frame_ts.val = None
            16.6666667
          }
          self.advance_frame_ms(dt_ms)
        })
        if want_next {
          self.schedule_anim_tick()
        } else {
          self.prev_frame_ts.val = None
        }
      })
    }
    None => ()
  }
}

///|
fn[Node] UiHostSession::dispatch_layout_reports(
  self : UiHostSession[Node],
) -> Unit {
  match self.layout_driver {
    Some(d) =>
      for item in (d.drain_layout_reports)() {
        let (target_live, rect) = item
        if !target_live.disposed {
          match target_live.layout_listener {
            Some(cb) => cb(rect)
            None => ()
          }
        }
      }
    None => ()
  }
}

///|
/// Re-run `@Taffy.LayoutTree` at current viewport size without mutating props.
///
/// Incremental by default: a viewport / scale / safe-area change is picked up
/// and Taffy reuses every cached subtree whose constraints did not change, so a
/// window resize costs only the boxes it actually moves. `force=true` drops
/// every container cache, rebuilds every layout style and re-emits every frame
/// (a from-scratch pass, for a change Taffy was not told about).
pub fn[Node] UiHostSession::relayout(
  self : UiHostSession[Node],
  force~ : Bool = false,
) -> Unit {
  if self.disposed.val {
    return
  }
  if self.display_mode_val != Visible {
    self.needs_resume_flush = true
    return
  }
  let t_sty0 = (self.now_us)()
  match self.style_driver {
    Some(sd) => {
      ignore(
        (sd.run_pass)(
          self.mark_needs_layout,
          fn(n) { self.ensure_node_listener(n) },
          self.root_live,
          self.active_focused.val,
        ),
      )
      (sd.sync_z_order)()
    }
    None => ()
  }
  let t_sty1 = (self.now_us)()
  match self.layout_driver {
    Some(d) => {
      let prev_passes = (d.layout_pass_count)()
      let t_lay0 = (self.now_us)()
      let animating = if force {
        (d.run_relayout)(self.root_live)
      } else {
        (d.sync_and_layout)(self.root_live)
      }
      if animating {
        self.schedule_anim_tick()
      }
      match self.style_driver {
        Some(sd) => (sd.finalize_visuals)()
        None => ()
      }
      let layout_ran = (d.layout_pass_count)() != prev_passes
      let t_lay1 = if layout_ran { (self.now_us)() } else { t_lay0 }
      self.dispatch_layout_reports()
      (self.host.commit)()
      let t_com1 = (self.now_us)()
      self.frame_profiler.record(
        style_us=elapsed_us(t_sty0, t_sty1),
        layout_us=elapsed_us(t_lay0, t_lay1),
        commit_us=elapsed_us(t_lay1, t_com1),
        total_us=elapsed_us(t_sty0, t_com1),
        layout_skipped=!layout_ran,
      )
    }
    None => {
      match self.style_driver {
        Some(sd) => (sd.finalize_visuals)()
        None => ()
      }
      (self.host.commit)()
    }
  }
}

///|
/// Measure intrinsic `(width, height)` of the retained tree at `max_width`
/// without mutating host view frames.
pub fn[Node] UiHostSession::measure_content_size(
  self : UiHostSession[Node],
  max_width~ : Double,
  max_height? : Double,
) -> (Double, Double) {
  if self.disposed.val {
    return (0.0, 0.0)
  }
  match self.layout_driver {
    Some(d) =>
      (d.measure_content)(self.root_live.children, max_width, max_height)
    None => (max_width, max_height.unwrap_or(0.0))
  }
}

///|
/// Side-effect-free measurement of the retained tree under `(width, height)`
/// constraints. Unlike `measure_content_size`, this uses a scratch layout tree
/// and never poisons engine caches, mutates `last_frame`, increments
/// `layout_pass_count`, or invokes `host.set_frame` / `host.commit`.
pub fn[Node] UiHostSession::measure(
  self : UiHostSession[Node],
  width : Double,
  height : Double,
) -> (Double, Double) {
  if self.disposed.val {
    return (0.0, 0.0)
  }
  match self.layout_driver {
    Some(d) => (d.measure_readonly)(self.root_live.children, width, height)
    None => (width, height)
  }
}

///|
/// O(1) check for whether any live node tracks `:focus-within`.
fn[Node] UiHostSession::has_focus_within_tracked(
  self : UiHostSession[Node],
) -> Bool {
  match self.style_driver {
    Some(sd) => (sd.focus_within_tracked_count)() > 0
    None => false
  }
}

///|
/// Re-run dirty style paths, sync z-order, layout, finalize deferred visuals, and commit.
fn[Node] UiHostSession::run_dirty_style_and_commit(
  self : UiHostSession[Node],
) -> Unit {
  if self.disposed.val {
    return
  }
  if self.display_mode_val != Visible {
    self.needs_resume_flush = true
    return
  }
  let inp_us = self.take_input_us()
  match self.style_driver {
    Some(sd) => {
      (sd.reset_patches_applied)()
      (sd.mark_dirty)()
    }
    None => ()
  }
  match (self.host.motion, self.host_flip) {
    (Some(m), Some(hf)) if !self.reduce_motion_val &&
      !self.root_live.children.is_empty() => {
      let vt_fn = self.style_driver.map(fn(sd) { sd.visuals_transition_of })
      capture_host_flip_first(
        m,
        hf,
        self.root_live.children,
        has_active_host_tx_anim(
          self.pending_tx_anim.val,
          hf.pending_layout_anim,
        ),
        visuals_transition?=vt_fn,
      )
    }
    _ => ()
  }
  let t_sty0 = (self.now_us)()
  let layout_changed = match self.style_driver {
    Some(sd) => {
      let changed = (sd.run_pass)(
        self.mark_needs_layout,
        fn(n) { self.ensure_node_listener(n) },
        self.root_live,
        self.active_focused.val,
      )
      (sd.sync_z_order)()
      changed
    }
    None => false
  }
  let t_sty1 = (self.now_us)()
  let prev_passes = self.current_layout_passes()
  if layout_changed {
    match self.layout_driver {
      Some(d) =>
        if (d.sync_and_layout)(self.root_live) {
          self.schedule_anim_tick()
        }
      None =>
        match (self.host.motion, self.host_flip) {
          (Some(m), Some(hf)) => {
            let pan_id = self.active_pan_owner.val.map(fn(p) { p.id })
            let vt_fn = self.style_driver.map(fn(sd) {
              sd.visuals_transition_of
            })
            run_host_layout_flip_pass(
              m,
              hf,
              self.root_live.children,
              self.reduce_motion_val,
              pan_id,
              None,
              visuals_transition?=vt_fn,
            )
          }
          _ => ()
        }
    }
  }
  let (has_active_tx, patched) = match self.style_driver {
    Some(sd) => {
      (sd.finalize_visuals)()
      let active = (sd.has_active_transitions)()
      let p = (sd.patches_applied)()
      (sd.reset_patches_applied)()
      (active, p)
    }
    None => (false, 0)
  }
  let layout_ran = self.current_layout_passes() != prev_passes
  let t_lay1 = if layout_ran { (self.now_us)() } else { t_sty1 }
  if has_active_tx {
    self.schedule_anim_tick()
  }
  self.dispatch_layout_reports()
  (self.host.commit)()
  let t_com1 = (self.now_us)()
  self.frame_profiler.record(
    input_us=inp_us,
    style_us=elapsed_us(t_sty0, t_sty1),
    layout_us=elapsed_us(t_sty1, t_lay1),
    commit_us=elapsed_us(t_lay1, t_com1),
    total_us=inp_us + elapsed_us(t_sty0, t_com1),
    layout_skipped=!layout_ran,
    nodes_patched=patched,
  )
}

///|
/// Re-run the full style cascade, layout pass, and host commit.
pub fn[Node] UiHostSession::restyle_and_commit(
  self : UiHostSession[Node],
) -> Unit {
  if self.disposed.val {
    return
  }
  self.mark_full_style_dirty_if_styled()
  self.run_dirty_style_and_commit()
}

///|
fn[Node] UiHostSession::restyle_node_and_commit(
  self : UiHostSession[Node],
  changed : HostNode[Node],
) -> Unit {
  if self.disposed.val {
    return
  }
  if self.display_mode_val != Visible {
    mark_node_style_dirty(changed)
    self.mark_style_dirty()
    self.needs_resume_flush = true
    return
  }
  guard self.style_driver is Some(sd) else { return }
  if (sd.is_dirty)() ||
    changed.last_node_inherited is None ||
    changed.last_style_epoch != (sd.style_epoch)() {
    mark_node_style_dirty(changed)
    self.run_dirty_style_and_commit()
    return
  }
  let inp_us = self.take_input_us()
  (sd.reset_patches_applied)()
  let t_sty0 = (self.now_us)()
  let layout_changed = (sd.run_targeted_pass)(
    self.mark_needs_layout,
    fn(n) { self.ensure_node_listener(n) },
    changed,
  )
  (sd.sync_z_order)()
  let t_sty1 = (self.now_us)()
  let prev_passes = self.current_layout_passes()
  if layout_changed {
    match self.layout_driver {
      Some(d) =>
        if (d.sync_and_layout)(self.root_live) {
          self.schedule_anim_tick()
        }
      None => ()
    }
  }
  (sd.finalize_visuals)()
  let layout_ran = self.current_layout_passes() != prev_passes
  let t_lay1 = if layout_ran { (self.now_us)() } else { t_sty1 }
  if (sd.has_active_transitions)() {
    self.schedule_anim_tick()
  }
  self.dispatch_layout_reports()
  (self.host.commit)()
  let t_com1 = (self.now_us)()
  let patched = (sd.patches_applied)()
  (sd.reset_patches_applied)()
  self.frame_profiler.record(
    input_us=inp_us,
    style_us=elapsed_us(t_sty0, t_sty1),
    layout_us=elapsed_us(t_sty1, t_lay1),
    commit_us=elapsed_us(t_lay1, t_com1),
    total_us=inp_us + elapsed_us(t_sty0, t_com1),
    layout_skipped=!layout_ran,
    nodes_patched=patched,
  )
}

///|
fn[Node] UiHostSession::dispatch_node_event(
  self : UiHostSession[Node],
  target : HostNode[Node],
  mapped : @UiHostCore.HostEvent,
) -> Unit {
  match target.event_listener {
    Some(cb) => cb(mapped)
    None => ()
  }
  match self.global_event_sink {
    Some(sink) => sink(target.id, mapped)
    None => ()
  }
  if !self.global_event_sinks.is_empty() {
    for entry in self.global_event_sinks.copy() {
      (entry.1)(target.id, mapped)
    }
  }
}

///|
fn[Node] UiHostSession::ensure_node_listener(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  if !live.host_view_alive {
    return
  }
  let has_pan = live.pan_recognizer is Some(_)
  let has_custom_on_event = match live.kind {
    Custom(name) =>
      match self.host.custom_views.get(name) {
        Some(spec) => spec.on_event is Some(_)
        None => false
      }
    _ => false
  }
  let need_listener = live.has_events ||
    live.event_listener is Some(_) ||
    has_pan ||
    has_custom_on_event ||
    live.tracked_states != 0U ||
    live.has_controlled_prop ||
    live.kind == Scroll
  if live.listening == need_listener {
    return
  }
  live.listening = need_listener
  if !need_listener {
    (self.host.set_listener)(live.node, None)
    return
  }
  (self.host.set_listener)(
    live.node,
    Some(fn(ev : @UiHostCore.HostEvent) {
      if live.disposed || self.disposed.val {
        return
      }
      if self.ev_input_start_us.val is None {
        self.ev_input_start_us.val = Some((self.now_us)())
      }
      (self.on_before_input)()
      fn emit_to(
        target : HostNode[Node],
        mapped : @UiHostCore.HostEvent,
      ) -> Unit {
        self.dispatch_node_event(target, mapped)
      }
      fn cancel_active_pan() -> Unit {
        match self.active_pan_owner.val {
          Some(owner) if !owner.disposed =>
            match owner.pan_recognizer {
              Some(rec) if rec.config().cancelable => {
                self.active_pan_owner.val = None
                match rec.cancel() {
                  Some((_, g)) => emit_to(owner, Pan(Cancel, g))
                  None => ()
                }
              }
              _ => ()
            }
          _ => self.active_pan_owner.val = None
        }
      }
      fn cancel_active_press() -> Unit {
        match self.active_pressed.val {
          Some(pressed_node) if !pressed_node.disposed => {
            self.active_pressed.val = None
            let was_pressed = pressed_node.pressed
            pressed_node.pressed = false
            if was_pressed &&
              (pressed_node.tracked_states & @Tailwind.TW_STATE_PRESSED) != 0U {
              mark_node_style_dirty(pressed_node)
              self.restyle_node_and_commit(pressed_node)
            }
            emit_to(pressed_node, PressOut)
          }
          _ => self.active_pressed.val = None
        }
      }
      fn emit_pan_phase(
        phase : @UiHostCore.PanPhase,
        g : @UiHostCore.PanGesture,
      ) -> Unit {
        match phase {
          Start => {
            cancel_active_press()
            match self.active_pan_owner.val {
              Some(prev) if prev.id != live.id => cancel_active_pan()
              _ => ()
            }
            self.active_pan_owner.val = Some(live)
            emit_to(live, Pan(Start, g))
          }
          Move => emit_to(live, Pan(Move, g))
          End => {
            match self.active_pan_owner.val {
              Some(cur) if cur.id == live.id => self.active_pan_owner.val = None
              _ => ()
            }
            emit_to(live, Pan(End, g))
          }
          Cancel => {
            match self.active_pan_owner.val {
              Some(cur) if cur.id == live.id => self.active_pan_owner.val = None
              _ => ()
            }
            emit_to(live, Pan(Cancel, g))
          }
        }
      }
      match live.kind {
        Custom(name) =>
          match self.host.custom_views.get(name) {
            Some(spec) =>
              match spec.on_event {
                Some(f) => f(live.node, ev)
                None => ()
              }
            None => ()
          }
        _ => ()
      }
      match ev {
        Press => {
          let was_pressed = live.pressed
          live.pressed = false
          match self.active_pressed.val {
            Some(cur) if cur.id == live.id => self.active_pressed.val = None
            _ => ()
          }
          if was_pressed &&
            (live.tracked_states & @Tailwind.TW_STATE_PRESSED) != 0U {
            mark_node_style_dirty(live)
            self.restyle_node_and_commit(live)
          }
          if self.allows_pointer_event(live) && !node_is_disabled(live) {
            emit_to(live, Press)
          }
        }
        PressIn =>
          if self.allows_pointer_event(live) && !node_is_disabled(live) {
            let changed = !live.pressed
            live.pressed = true
            self.active_pressed.val = Some(live)
            if changed &&
              (live.tracked_states & @Tailwind.TW_STATE_PRESSED) != 0U {
              mark_node_style_dirty(live)
              self.restyle_node_and_commit(live)
            }
            emit_to(live, PressIn)
          }
        PressOut => {
          let changed = live.pressed
          live.pressed = false
          match self.active_pressed.val {
            Some(cur) if cur.id == live.id => self.active_pressed.val = None
            _ => ()
          }
          if changed && (live.tracked_states & @Tailwind.TW_STATE_PRESSED) != 0U {
            mark_node_style_dirty(live)
            self.restyle_node_and_commit(live)
          }
          emit_to(live, PressOut)
        }
        Hover(entered) =>
          if !entered || self.allows_pointer_event(live) {
            let changed = live.hovered != entered
            live.hovered = entered
            if entered {
              self.hovered_node.val = Some(live)
            } else {
              match self.hovered_node.val {
                Some(cur) if cur.id == live.id => self.hovered_node.val = None
                _ => ()
              }
            }
            if changed &&
              (live.tracked_states & @Tailwind.TW_STATE_HOVERED) != 0U {
              mark_node_style_dirty(live)
              self.restyle_node_and_commit(live)
            }
            emit_to(live, Hover(entered))
          }
        Focus(is_focused) => {
          let focus_mask = @Tailwind.TW_STATE_FOCUSED |
            @Tailwind.TW_STATE_FOCUS_VISIBLE |
            @Tailwind.TW_STATE_FOCUS_WITHIN
          let mut changed = false
          let mut prev_node : HostNode[Node]? = None
          let mut prev_needs_restyle = false
          if is_focused {
            match self.active_focused.val {
              Some(prev) if prev.id != live.id =>
                if prev.focused || prev.focus_visible {
                  prev.focused = false
                  prev.focus_visible = false
                  changed = true
                  prev_node = Some(prev)
                  if (prev.tracked_states & focus_mask) != 0U {
                    prev_needs_restyle = true
                  }
                }
              _ => ()
            }
            if !live.focused || !live.focus_visible {
              live.focused = true
              live.focus_visible = true
              changed = true
            }
            self.active_focused.val = Some(live)
          } else {
            if live.focused || live.focus_visible {
              live.focused = false
              live.focus_visible = false
              changed = true
            }
            match self.active_focused.val {
              Some(cur) if cur.id == live.id => self.active_focused.val = None
              _ => ()
            }
          }
          let has_fw = self.has_focus_within_tracked()
          if changed &&
            (
              prev_needs_restyle ||
              (live.tracked_states & focus_mask) != 0U ||
              has_fw
            ) {
            if has_fw || prev_needs_restyle {
              match prev_node {
                Some(prev) => {
                  mark_node_style_dirty(prev)
                  if has_fw {
                    mark_ancestors_style_dirty(prev)
                  }
                }
                None => ()
              }
              mark_node_style_dirty(live)
              if has_fw {
                mark_ancestors_style_dirty(live)
              }
              self.run_dirty_style_and_commit()
            } else {
              mark_node_style_dirty(live)
              self.restyle_node_and_commit(live)
            }
          }
          emit_to(live, Focus(is_focused))
        }
        Refresh => emit_to(live, Refresh)
        PointerDown(x, y, t) =>
          if self.allows_pointer_event(live) && !node_is_disabled(live) {
            match live.pan_recognizer {
              Some(rec) =>
                match rec.on_down(x, y, t) {
                  Some((phase, g)) => emit_pan_phase(phase, g)
                  None => ()
                }
              None => ()
            }
          }
        PointerMove(x, y, t) =>
          if self.allows_pointer_event(live) && !node_is_disabled(live) {
            match live.pan_recognizer {
              Some(rec) =>
                match rec.on_move(x, y, t) {
                  Some((phase, g)) => emit_pan_phase(phase, g)
                  None => ()
                }
              None => ()
            }
          }
        PointerUp(x, y, t) =>
          match live.pan_recognizer {
            Some(rec) =>
              match rec.on_up(x, y, t) {
                Some((phase, g)) => emit_pan_phase(phase, g)
                None => ()
              }
            None => ()
          }
        PointerCancel => {
          let was_pressed = live.pressed
          live.pressed = false
          let mut was_active_pressed = false
          match self.active_pressed.val {
            Some(cur) if cur.id == live.id => {
              self.active_pressed.val = None
              was_active_pressed = true
            }
            _ => ()
          }
          if was_pressed &&
            (live.tracked_states & @Tailwind.TW_STATE_PRESSED) != 0U {
            mark_node_style_dirty(live)
            self.restyle_node_and_commit(live)
          }
          if was_pressed || was_active_pressed {
            emit_to(live, PressOut)
          }
          match live.pan_recognizer {
            Some(rec) =>
              match rec.cancel() {
                Some((phase, g)) => emit_pan_phase(phase, g)
                None => ()
              }
            None => ()
          }
        }
        Pan(phase, g) =>
          match phase {
            Start | Move =>
              if self.allows_pointer_event(live) && !node_is_disabled(live) {
                emit_pan_phase(phase, g)
              }
            End | Cancel => emit_pan_phase(phase, g)
          }
        Dismiss => emit_to(live, Dismiss)
        KeyDown(k) => emit_to(live, KeyDown(k))
        Edit(s) => {
          if live.kind == TextField || live.kind == SearchField {
            live.last_edit_val = Some(s)
          }
          emit_to(live, Edit(s))
        }
        ChangeBool(b) => emit_to(live, ChangeBool(b))
        ChangeStr(s) => emit_to(live, ChangeStr(s))
        ChangeNum(v) => emit_to(live, ChangeNum(v))
        Scroll(x, y) => {
          live.scroll_offset_x = x
          live.scroll_offset_y = y
          match self.layout_driver {
            Some(d) => (d.apply_sticky_headers)(live)
            None => ()
          }
          cancel_active_press()
          cancel_active_pan()
          if y <= -40.0 && live.refresh_child_count > 0 {
            for child in live.children {
              if child.kind == RefreshControl {
                let already = match child.props.get("checked") {
                  Some(Checked(true)) => true
                  _ => false
                }
                if !already {
                  emit_to(child, Refresh)
                }
              }
            }
          }
          emit_to(live, Scroll(x, y))
        }
        Custom(name, args) => emit_to(live, Custom(name, args))
      }
      (self.on_after_input)()
      self.ev_input_start_us.val = None
    }),
  )
}

///|
/// Begin a structural/property batch transaction (capturing FLIP "First" frames
/// when running without an embedded Taffy layout engine).
pub fn[Node] UiHostSession::begin_batch(self : UiHostSession[Node]) -> Unit {
  if self.disposed.val {
    return
  }
  let prev_depth = self.batch_depth
  self.batch_depth += 1
  if prev_depth > 0 {
    return
  }
  if !self.anim_registry_pushed {
    self.anim_registry_pushed = true
    @UiHostCore.push_active_anim_registry(self.anim_registry)
  }
  if self.flush_start_us.val is None {
    self.batch_start_us.val = (self.now_us)()
  }
  match (self.host.motion, self.host_flip) {
    (Some(m), Some(hf)) if !self.reduce_motion_val &&
      !self.root_live.children.is_empty() => {
      match @UiHostCore.take_pending_animation() {
        Some(tr) => self.pending_tx_anim.val = Some(tr)
        None => ()
      }
      let vt_fn = self.style_driver.map(fn(sd) { sd.visuals_transition_of })
      capture_host_flip_first(
        m,
        hf,
        self.root_live.children,
        has_active_host_tx_anim(
          self.pending_tx_anim.val,
          hf.pending_layout_anim,
        ),
        visuals_transition?=vt_fn,
      )
    }
    _ => ()
  }
}

///|
fn[Node] UiHostSession::run_single_commit_pass(
  self : UiHostSession[Node],
  do_commit : Bool,
) -> Unit {
  if !self.before_flush_hooks.is_empty() {
    for entry in self.before_flush_hooks.copy() {
      (entry.1)()
    }
  }
  ignore((self.host.run_host_effect)("__begin_commit_tx", None, ""))
  defer ignore((self.host.run_host_effect)("__end_commit_tx", None, ""))
  let inp_us = if self.in_advance_frame.val { 0L } else { self.take_input_us() }
  let start_us = match self.flush_start_us.val {
    Some(t) => {
      self.flush_start_us.val = None
      t
    }
    None => self.batch_start_us.val
  }
  let t_rec1 = (self.now_us)()
  let rec_us = elapsed_us(start_us, t_rec1)
  match @UiHostCore.take_pending_animation() {
    Some(tr) => self.pending_tx_anim.val = Some(tr)
    None => ()
  }
  let tx_for_commit = self.pending_tx_anim.val
  self.pending_tx_anim.val = None
  let pan_id = self.active_pan_owner.val.map(fn(p) { p.id })
  let mut z_dirty = false
  match self.style_driver {
    Some(sd) => {
      (sd.set_commit_motion_context)(tx_for_commit, pan_id)
      if tx_for_commit is Some(_) {
        (sd.mark_dirty)()
      }
      (sd.reset_patches_applied)()
      ignore(
        (sd.run_pass)(
          self.mark_needs_layout,
          fn(n) { self.ensure_node_listener(n) },
          self.root_live,
          self.active_focused.val,
        ),
      )
      z_dirty = (sd.has_dirty_z_parents)()
      (sd.sync_z_order)()
      (sd.clear_pending_tx_anim)()
    }
    None => ()
  }
  let t_sty1 = (self.now_us)()
  let sd_active_tx = match self.style_driver {
    Some(sd) => (sd.has_active_transitions)()
    None => false
  }
  if self.host.motion is None && sd_active_tx {
    self.schedule_anim_tick()
  }
  let prev_passes = self.current_layout_passes()
  match self.layout_driver {
    Some(d) => {
      (d.set_motion_context)(self.reduce_motion_val, pan_id)
      if tx_for_commit is Some(_) {
        (d.set_pending_tx_anim)(tx_for_commit)
      }
      if (d.sync_and_layout)(self.root_live) && self.host.motion is None {
        self.schedule_anim_tick()
      }
      match self.style_driver {
        Some(sd) => (sd.finalize_visuals)()
        None => ()
      }
    }
    None => {
      match (self.host.motion, self.host_flip) {
        (Some(m), Some(hf)) => {
          let vt_fn = self.style_driver.map(fn(sd) { sd.visuals_transition_of })
          run_host_layout_flip_pass(
            m,
            hf,
            self.root_live.children,
            self.reduce_motion_val,
            pan_id,
            tx_for_commit,
            visuals_transition?=vt_fn,
          )
        }
        _ => ()
      }
      match self.style_driver {
        Some(sd) => (sd.finalize_visuals)()
        None => ()
      }
    }
  }
  let layout_ran = self.current_layout_passes() != prev_passes
  let t_lay1 = if layout_ran { (self.now_us)() } else { t_sty1 }
  self.dispatch_layout_reports()
  let sd_patched = match self.style_driver {
    Some(sd) => {
      let p = (sd.patches_applied)()
      (sd.reset_patches_applied)()
      p
    }
    None => 0
  }
  let patched = self.batch_nodes_patched.val + sd_patched
  let created = self.batch_nodes_created.val
  self.batch_nodes_patched.val = 0
  self.batch_nodes_created.val = 0
  let had_host_dirty = self.host_dirty
  self.host_dirty = false
  if do_commit &&
    (patched > 0 || created > 0 || layout_ran || z_dirty || had_host_dirty) {
    (self.host.commit)()
  }
  if !self.after_flush_hooks.is_empty() {
    for entry in self.after_flush_hooks.copy() {
      (entry.1)()
    }
  }
  let t_com1 = (self.now_us)()
  if self.in_advance_frame.val {
    self.adv_reconcile_us.val += rec_us
    self.adv_style_us.val += elapsed_us(t_rec1, t_sty1)
    self.adv_layout_us.val += elapsed_us(t_sty1, t_lay1)
    if layout_ran {
      self.adv_layout_ran.val = true
    }
    self.adv_patched.val += patched
    self.adv_created.val += created
  } else {
    self.frame_profiler.record(
      input_us=inp_us,
      reconcile_us=rec_us,
      style_us=elapsed_us(t_rec1, t_sty1),
      layout_us=elapsed_us(t_sty1, t_lay1),
      commit_us=elapsed_us(t_lay1, t_com1),
      total_us=inp_us + elapsed_us(start_us, t_com1),
      layout_skipped=!layout_ran,
      nodes_patched=patched,
      nodes_created=created,
    )
  }
}

///|
fn[Node] UiHostSession::finish_outer_batch(
  self : UiHostSession[Node],
  do_commit~ : Bool = true,
) -> Unit {
  // B-P1-17: hold `batch_depth = 1` while `in_end_batch = true` so re-entrant
  // `begin_batch`/`end_batch`/`flush` calls inside `layout_listener` or
  // `after_flush_hooks` coalesce cleanly into a follow-up iteration instead of
  // interleaving partial commits.
  self.batch_depth = 1
  self.in_end_batch = true
  let mut iter = 0
  for ;; {
    self.needs_followup_flush = false
    iter += 1
    if self.disposed.val {
      self.flush_start_us.val = None
      self.batch_nodes_patched.val = 0
      self.batch_nodes_created.val = 0
      match self.style_driver {
        Some(sd) => (sd.reset_patches_applied)()
        None => ()
      }
      if do_commit {
        (self.host.commit)()
      }
      break
    }
    if self.display_mode_val != Visible {
      self.needs_resume_flush = true
      self.flush_start_us.val = None
      self.batch_nodes_patched.val = 0
      self.batch_nodes_created.val = 0
      match self.style_driver {
        Some(sd) => (sd.reset_patches_applied)()
        None => ()
      }
      break
    }
    self.run_single_commit_pass(do_commit)
    if !self.needs_followup_flush || self.disposed.val || iter >= 32 {
      break
    }
  }
  self.in_end_batch = false
  self.batch_depth = 0
  self.needs_followup_flush = false
  if self.anim_registry_pushed {
    self.anim_registry_pushed = false
    @UiHostCore.remove_active_anim_registry(self.anim_registry)
  }
}

///|
/// End the current batch transaction, resolving Tailwind style cascade, running
/// `@Taffy.LayoutTree` or FLIP motion transitions, finalizing deferred visuals,
/// dispatching layout reports, invoking `host.commit()`, and recording telemetry.
pub fn[Node] UiHostSession::end_batch(self : UiHostSession[Node]) -> Unit {
  if self.in_end_batch {
    if self.batch_depth > 2 {
      self.batch_depth -= 1
      return
    }
    if self.batch_depth == 2 {
      self.batch_depth = 1
    }
    self.needs_followup_flush = true
    return
  }
  if self.batch_depth > 1 {
    self.batch_depth -= 1
    return
  }
  self.finish_outer_batch(do_commit=true)
}

///|
/// Re-resolve dirty styles/layout and commit immediately (convenience alias for `end_batch` when outside a batch).
pub fn[Node] UiHostSession::flush(self : UiHostSession[Node]) -> Unit {
  if self.in_end_batch {
    self.needs_followup_flush = true
    return
  }
  if self.batch_depth == 0 {
    self.begin_batch()
  }
  self.end_batch()
}

///|
fn[Node] mark_descendant_style_dirty(live : HostNode[Node]) -> Unit {
  let mut cur : HostNode[Node]? = Some(live)
  while cur is Some(p) {
    if p.descendant_style_dirty {
      break
    }
    p.descendant_style_dirty = true
    cur = p.parent
  }
}

///|
fn[Node] UiHostSession::acquire_or_create_os_view(
  self : UiHostSession[Node],
  kind : @UiHostCore.NativeKind,
) -> Node {
  match self.recycle_pool.acquire(kind) {
    Some(reused) => {
      (self.host.on_reuse_recycled)(kind, reused)
      reused
    }
    None =>
      match kind {
        Custom(name) =>
          match self.host.custom_views.get(name) {
            Some(spec) => (spec.create)()
            None => (self.host.create_node)(kind)
          }
        _ => (self.host.create_node)(kind)
      }
  }
}

///|
fn[Node] UiHostSession::destroy_os_view(
  self : UiHostSession[Node],
  kind : @UiHostCore.NativeKind,
  node : Node,
) -> Unit {
  match kind {
    Custom(name) =>
      match self.host.custom_views.get(name) {
        Some(spec) => {
          (spec.destroy)(node)
          (self.host.destroy_node)(node)
        }
        None => (self.host.destroy_node)(node)
      }
    _ => (self.host.destroy_node)(node)
  }
}

///|
fn[Node] UiHostSession::set_animated_override(
  self : UiHostSession[Node],
  live : HostNode[Node],
  prop : @UiHostCore.HostProp,
) -> Bool {
  match self.style_driver {
    Some(sd) => (sd.set_animated_override)(live, prop)
    None =>
      match prop {
        Opacity(_) | TranslateX(_) | TranslateY(_) | ScaleX(_) | ScaleY(_) =>
          true
        _ => false
      }
  }
}

///|
fn[Node] UiHostSession::clear_animated_override(
  self : UiHostSession[Node],
  live : HostNode[Node],
  key : String,
) -> Bool {
  match self.style_driver {
    Some(sd) => (sd.clear_animated_override)(live, key)
    None => false
  }
}

///|
/// Create a new `HostNode[Node]` for `kind` and register it in `self`.
pub fn[Node] UiHostSession::create_host_node(
  self : UiHostSession[Node],
  kind : @UiHostCore.NativeKind,
) -> HostNode[Node] {
  if kind is Custom(name) &&
    !self.host.custom_views.contains(name) &&
    !self.install_system_view_fallback(name) {
    self.warn_unknown_custom_view(name)
  }
  self.batch_nodes_created.val += 1
  let id = self.next_live_id.val
  self.next_live_id.val += 1
  let materialize = self.display_mode_val != Hidden
  let host_node = if materialize {
    self.acquire_or_create_os_view(kind)
  } else {
    (self.host.root_node)()
  }
  let live : HostNode[Node] = {
    id,
    node: host_node,
    kind,
    props: Map([]),
    parent: None,
    children: [],
    has_events: false,
    has_controlled_prop: false,
    listening: false,
    disposed: false,
    last_edit_val: None,
    layout_id: None,
    sub_layout_id: None,
    style_dirty: true,
    content_dirty: true,
    last_frame: None,
    natural_frame: None,
    last_reported_layout: None,
    scroll_offset_x: 0.0,
    scroll_offset_y: 0.0,
    last_scroll_size: None,
    last_scroll_inner_w: -1.0,
    last_scroll_inner_h: -1.0,
    last_scroll_safe_insets: None,
    last_scroll_scale: 0.0,
    last_popover_size: None,
    pan_recognizer: None,
    class_name: "",
    chrome_override: None,
    theme_scope: None,
    data_state: "",
    hovered: false,
    pressed: false,
    focused: false,
    focus_visible: false,
    tracked_states: 0U,
    resolved_layout: None,
    committed_visuals: None,
    active_keyframe_anim: None,
    last_synced_keyframe: None,
    last_keyframe_w: 0.0,
    last_keyframe_h: 0.0,
    last_node_inherited: None,
    last_child_inherited: None,
    last_pos_mask: 0U,
    last_scope: None,
    last_rich_resolved: "",
    event_listener: None,
    layout_listener: None,
    node_style_dirty: true,
    descendant_style_dirty: false,
    descendant_layout_dirty: false,
    children_pos_dirty: false,
    layout_children_dirty: false,
    last_parent_ox: 0.0 / 0.0,
    last_parent_oy: 0.0 / 0.0,
    last_self_ox: 0.0 / 0.0,
    last_self_oy: 0.0 / 0.0,
    has_layout_transition_prop: false,
    last_ancestor_styled: false,
    z_order_dirty: false,
    has_custom_z_order: false,
    propagated_z_index: 0,
    native_child_order: [],
    sticky_child_count: 0,
    sticky_pinned: false,
    refresh_child_count: 0,
    vp_dep: 0,
    has_pos_variant: false,
    legacy_style_prop_count: 0,
    host_view_alive: materialize,
    last_style_epoch: 0UL,
    last_passthrough_inherited: None,
    portal_boundary: false,
    leaf_measure_cache: [],
    lm0_ew: 0.0 / 0.0,
    lm0_eh: 0.0 / 0.0,
    lm0_w: 0.0,
    lm0_h: 0.0,
    lm1_ew: 0.0 / 0.0,
    lm1_eh: 0.0 / 0.0,
    lm1_w: 0.0,
    lm1_h: 0.0,
    leaf_baseline_cache: None,
  }
  self.nodes_by_id[id] = live
  match self.layout_driver {
    Some(d) => (d.attach_node)(live)
    None => ()
  }
  if materialize {
    match kind {
      Scroll => self.ensure_node_listener(live)
      Custom(name) =>
        match self.host.custom_views.get(name) {
          Some(spec) => {
            self.ensure_node_listener(live)
            match spec.attach {
              Some(attach_fn) =>
                attach_fn(live.node, fn(ev) {
                  self.emit_node_event(live.id, ev)
                })
              None => ()
            }
          }
          None => ()
        }
      _ => ()
    }
  }
  live
}

///|
/// Imperatively create a new node of `kind` and return its session node id.
pub fn[Node] UiHostSession::create_node(
  self : UiHostSession[Node],
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  self.create_host_node(kind).id
}

///|
pub fn[Node] UiHostSession::insert_before_nodes(
  self : UiHostSession[Node],
  parent : HostNode[Node],
  child : HostNode[Node],
  anchor : HostNode[Node]?,
) -> Unit {
  self.host_dirty = true
  let same_parent = match child.parent {
    Some(old_p) => old_p.id == parent.id
    None => false
  }
  if same_parent {
    for i = 0; i < parent.children.length(); i = i + 1 {
      if parent.children[i].id == child.id {
        ignore(parent.children.remove(i))
        break
      }
    }
  }
  match anchor {
    Some(a) => {
      let mut inserted = false
      for i = 0; i < parent.children.length(); i = i + 1 {
        if parent.children[i].id == a.id {
          parent.children.insert(i, child)
          inserted = true
          break
        }
      }
      if !inserted {
        parent.children.push(child)
      }
    }
    None => parent.children.push(child)
  }
  child.parent = Some(parent)
  if child.props.get("sticky") is Some(Sticky(true)) {
    parent.sticky_child_count += 1
  }
  if parent.sticky_child_count > 0 {
    for c in parent.children {
      c.sticky_pinned = false
    }
  }
  if child.kind == RefreshControl {
    parent.refresh_child_count += 1
  }
  if parent.host_view_alive &&
    !child.host_view_alive &&
    self.display_mode_val != Hidden {
    self.materialize_node_subtree(child)
  }
  if parent.host_view_alive && child.host_view_alive {
    (self.host.insert_before)(
      parent.node,
      child.node,
      anchor.map(fn(a) { a.node }),
    )
  }
  if parent.has_custom_z_order {
    let ord = parent.native_child_order
    if same_parent {
      for i = 0; i < ord.length(); i = i + 1 {
        if ord[i] == child.id {
          ignore(ord.remove(i))
          break
        }
      }
    }
    match anchor {
      Some(a) => {
        let mut ins = false
        for i = 0; i < ord.length(); i = i + 1 {
          if ord[i] == a.id {
            ord.insert(i, child.id)
            ins = true
            break
          }
        }
        if !ins {
          ord.push(child.id)
        }
      }
      None => ord.push(child.id)
    }
    match self.style_driver {
      Some(sd) => (sd.mark_z_dirty)(parent)
      None => ()
    }
  } else if effective_z_index(child) != 0 {
    match self.style_driver {
      Some(sd) => (sd.mark_z_dirty)(parent)
      None => ()
    }
  }
  if effective_z_index(child) != 0 {
    match self.style_driver {
      Some(sd) => (sd.propagate_z_upward)(parent)
      None => ()
    }
  }
  parent.children_pos_dirty = true
  parent.layout_children_dirty = true
  child.style_dirty = true
  mark_node_style_dirty(child)
  mark_node_layout_dirty(child)
  match self.layout_driver {
    Some(d) => {
      (d.mark_children_dirty)()
      (d.mark_needs_layout)()
    }
    None => ()
  }
  self.mark_style_dirty()
}

///|
/// Imperatively insert `child_id` under `parent_id` before optional `before_id`.
pub fn[Node] UiHostSession::insert_before(
  self : UiHostSession[Node],
  parent_id : Int32,
  child_id : Int32,
  before_id? : Int32,
) -> Unit {
  guard self.get_node(parent_id) is Some(parent) else { return }
  guard self.get_node(child_id) is Some(child) else { return }
  let anchor = match before_id {
    Some(bid) => self.get_node(bid)
    None => None
  }
  self.insert_before_nodes(parent, child, anchor)
}

///|
pub fn[Node] UiHostSession::remove_child_nodes(
  self : UiHostSession[Node],
  parent : HostNode[Node],
  child : HostNode[Node],
) -> Unit {
  self.host_dirty = true
  let child_parent_origin = if child.host_view_alive && !self.reduce_motion_val {
    Some(parent_screen_origin(child))
  } else {
    None
  }
  let parent_detached = parent.id != 0 && parent.parent is None
  let same_parent = match child.parent {
    Some(old_p) => old_p.id == parent.id
    None => false
  }
  if same_parent {
    // Check from the tail first so reverse-order subtree unmount is O(1) instead of O(N^2).
    let mut i = parent.children.length() - 1
    while i >= 0 {
      if parent.children[i].id == child.id {
        ignore(parent.children.remove(i))
        break
      }
      i -= 1
    }
  }
  child.parent = None
  if child.props.get("sticky") is Some(Sticky(true)) &&
    parent.sticky_child_count > 0 {
    parent.sticky_child_count -= 1
  }
  if child.kind == RefreshControl && parent.refresh_child_count > 0 {
    parent.refresh_child_count -= 1
  }
  if parent.has_custom_z_order {
    let ord = parent.native_child_order
    if same_parent {
      let mut i = ord.length() - 1
      while i >= 0 {
        if ord[i] == child.id {
          ignore(ord.remove(i))
          break
        }
        i -= 1
      }
    }
    if !parent_detached {
      match self.style_driver {
        Some(sd) => (sd.mark_z_dirty)(parent)
        None => ()
      }
    }
  }
  if !parent_detached && effective_z_index(child) != 0 {
    match self.style_driver {
      Some(sd) => (sd.propagate_z_upward)(parent)
      None => ()
    }
  }
  if !parent_detached && child.host_view_alive && !self.reduce_motion_val {
    match (self.host.motion, self.layout_driver, self.host_flip) {
      (Some(m), Some(d), _) => {
        let (ax, ay) = child_parent_origin.unwrap_or((0.0, 0.0))
        (d.record_matched_exits)(m, child, ax, ay)
      }
      (Some(m), None, Some(hf)) => record_host_matched_exits(m, hf, child)
      _ => ()
    }
  }
  if child.host_view_alive {
    (self.host.detach_node)(child.node)
  }
  if !parent_detached {
    parent.children_pos_dirty = true
    parent.layout_children_dirty = true
    parent.descendant_layout_dirty = true
    mark_descendant_style_dirty(parent)
    mark_node_layout_dirty(parent)
    match self.layout_driver {
      Some(d) => {
        (d.mark_children_dirty)()
        (d.mark_needs_layout)()
      }
      None => ()
    }
    self.mark_style_dirty()
  }
}

///|
/// Imperatively detach `child_id` from its current parent.
pub fn[Node] UiHostSession::detach_node(
  self : UiHostSession[Node],
  child_id : Int32,
) -> Unit {
  guard self.get_node(child_id) is Some(child) else { return }
  match child.parent {
    Some(parent) => self.remove_child_nodes(parent, child)
    None => ()
  }
}

///|
fn[Node] UiHostSession::flush_retiring_children(
  self : UiHostSession[Node],
  parent_id : Int32,
) -> Unit {
  match self.retiring_by_parent.get(parent_id) {
    Some(entries) => {
      self.retiring_by_parent.remove(parent_id)
      for entry in entries {
        (entry.1)()
      }
    }
    None => ()
  }
}

///|
/// Attempt compositor presence-exit retirement for `live`. Returns `true` when
/// deferred retirement took ownership of destroying the subtree.
pub fn[Node] UiHostSession::will_retire_host_node(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Bool {
  guard live.host_view_alive && self.display_mode_val == Visible else {
    return false
  }
  guard self.host.motion is Some(m) && !self.reduce_motion_val else {
    return false
  }
  guard node_presence_exit_spec(live.props) is Some((fx, ptr_opt)) else {
    return false
  }
  let parent_id_opt : Int32? = match live.parent {
    Some(p) => Some(p.id)
    None => None
  }
  match self.layout_driver {
    Some(d) => {
      let (ax, ay) = parent_screen_origin(live)
      (d.record_matched_exits)(m, live, ax, ay)
    }
    None => ()
  }
  let (vtr, _) = node_view_motion_transition(live.props)
  let exit_tr = ptr_opt.unwrap_or(
    vtr.unwrap_or(
      self.pending_tx_anim.val.unwrap_or(
        @UiHostCore.anim_timing(duration_ms=200.0, easing=EaseOut),
      ),
    ),
  )
  match live.parent {
    Some(parent) => {
      for i = 0; i < parent.children.length(); i = i + 1 {
        if parent.children[i].id == live.id {
          ignore(parent.children.remove(i))
          break
        }
      }
      live.parent = None
      if live.props.get("sticky") is Some(Sticky(true)) &&
        parent.sticky_child_count > 0 {
        parent.sticky_child_count -= 1
      }
      if live.kind == RefreshControl && parent.refresh_child_count > 0 {
        parent.refresh_child_count -= 1
      }
      if parent.has_custom_z_order {
        let ord = parent.native_child_order
        for i = 0; i < ord.length(); i = i + 1 {
          if ord[i] == live.id {
            ignore(ord.remove(i))
            break
          }
        }
        match self.style_driver {
          Some(sd) => (sd.mark_z_dirty)(parent)
          None => ()
        }
      }
      if effective_z_index(live) != 0 {
        match self.style_driver {
          Some(sd) => (sd.propagate_z_upward)(parent)
          None => ()
        }
      }
      parent.children_pos_dirty = true
      parent.layout_children_dirty = true
      parent.descendant_layout_dirty = true
      mark_descendant_style_dirty(parent)
      mark_node_layout_dirty(parent)
      match self.layout_driver {
        Some(d) => {
          (d.mark_children_dirty)()
          (d.mark_needs_layout)()
        }
        None => ()
      }
    }
    None => ()
  }
  let cleanup_fns : Array[() -> Unit] = []
  let retiring = self.retiring_nodes
  let retiring_by_parent = self.retiring_by_parent
  fn detach_subtree(cur : HostNode[Node]) -> Unit {
    for child in cur.children.copy() {
      if child.portal_boundary {
        self.remove_child_nodes(cur, child)
      } else {
        detach_subtree(child)
      }
    }
    cur.children.clear()
    cur.parent = None
    // Never allow retiring / exiting nodes to enter the view recycle pool.
    retiring[cur.id] = true
    self.unindex_node_current_testid(cur)
    match cur.props.get("testid") {
      Some(TestId(tid)) if !tid.is_empty() =>
        (self.host.set_prop)(cur.node, TestId(""))
      _ => ()
    }
    match self.style_driver {
      Some(sd) => (sd.remove_node_tracking)(cur)
      None => cur.tracked_states = 0U
    }
    match self.host_flip {
      Some(hf) if self.layout_driver is None =>
        record_host_matched_exits(m, hf, cur)
      _ => ()
    }
    cur.disposed = true
    cur.event_listener = None
    cur.layout_listener = None
    self.nodes_by_id.remove(cur.id)
    match self.active_pan_owner.val {
      Some(owner) if owner.id == cur.id => self.active_pan_owner.val = None
      _ => ()
    }
    match self.active_pressed.val {
      Some(pressed_node) if pressed_node.id == cur.id =>
        self.active_pressed.val = None
      _ => ()
    }
    match self.hovered_node.val {
      Some(h) if h.id == cur.id => self.hovered_node.val = None
      _ => ()
    }
    if cur.focused || cur.focus_visible {
      cur.focused = false
      cur.focus_visible = false
    }
    match self.active_focused.val {
      Some(focused_node) if focused_node.id == cur.id =>
        self.active_focused.val = None
      _ => ()
    }
    if cur.kind == TextField || cur.kind == SearchField {
      ignore((self.host.run_host_effect)("native_blur", Some(cur.node), ""))
    }
    if cur.listening {
      cur.listening = false
      (self.host.set_listener)(cur.node, None)
    }
    match self.layout_driver {
      Some(d) => (d.detach_node)(cur)
      None => ()
    }
    match self.host_flip {
      Some(hf) => hf.entered_nodes.remove(cur.id)
      None => ()
    }
    let cur_id = cur.id
    let hnode = cur.node
    let hkind = cur.kind
    cur.host_view_alive = false
    let host_ops = self.host
    cleanup_fns.push(fn() {
      match retiring_by_parent.get(cur_id) {
        Some(entries) => {
          retiring_by_parent.remove(cur_id)
          for entry in entries {
            (entry.1)()
          }
        }
        None => ()
      }
      retiring.remove(cur_id)
      (m.cancel_node)(hnode)
      match hkind {
        Custom(name) =>
          match host_ops.custom_views.get(name) {
            Some(spec) => {
              (spec.destroy)(hnode)
              (host_ops.destroy_node)(hnode)
            }
            None => (host_ops.destroy_node)(hnode)
          }
        _ => (host_ops.destroy_node)(hnode)
      }
    })
  }
  detach_subtree(live)
  let root_node = live.node
  let live_id = live.id
  let host_ops = self.host
  let finalized : Ref[Bool] = { val: false, }
  let finalize = fn() {
    if finalized.val {
      return
    }
    finalized.val = true
    match parent_id_opt {
      Some(pid) =>
        match retiring_by_parent.get(pid) {
          Some(entries) => {
            for i = 0; i < entries.length(); i = i + 1 {
              if entries[i].0 == live_id {
                ignore(entries.remove(i))
                break
              }
            }
            if entries.is_empty() {
              retiring_by_parent.remove(pid)
            }
          }
          None => ()
        }
      None => ()
    }
    (host_ops.detach_node)(root_node)
    for f in cleanup_fns {
      f()
    }
  }
  match parent_id_opt {
    Some(pid) =>
      match retiring_by_parent.get(pid) {
        Some(entries) => entries.push((live_id, finalize))
        None => retiring_by_parent[pid] = [(live_id, finalize)]
      }
    None => ()
  }
  if !(m.retire_node)(root_node, fx, exit_tr, finalize) {
    finalize()
  }
  true
}

///|
/// Destroy `live` immediately (after cleanup of listeners, animations, and layout state),
/// or recycle its OS view into the session `ViewRecyclePool` when opted in and eligible.
pub fn[Node] UiHostSession::destroy_host_node(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  if live.disposed {
    return
  }
  self.flush_retiring_children(live.id)
  self.host_dirty = true
  live.disposed = true
  self.unindex_node_current_testid(live)
  live.event_listener = None
  live.layout_listener = None
  match self.style_driver {
    Some(sd) => (sd.remove_node_tracking)(live)
    None => live.tracked_states = 0U
  }
  self.nodes_by_id.remove(live.id)
  match self.active_pan_owner.val {
    Some(owner) if owner.id == live.id => self.active_pan_owner.val = None
    _ => ()
  }
  match self.active_pressed.val {
    Some(pressed_node) if pressed_node.id == live.id =>
      self.active_pressed.val = None
    _ => ()
  }
  match self.hovered_node.val {
    Some(h) if h.id == live.id => self.hovered_node.val = None
    _ => ()
  }
  live.pressed = false
  live.hovered = false
  if live.focused || live.focus_visible {
    live.focused = false
    live.focus_visible = false
  }
  match self.active_focused.val {
    Some(focused_node) if focused_node.id == live.id =>
      self.active_focused.val = None
    _ => ()
  }
  if !live.children.is_empty() {
    for child in live.children.copy() {
      self.remove_child_nodes(live, child)
    }
  }
  if live.host_view_alive {
    if live.kind == TextField || live.kind == SearchField {
      ignore((self.host.run_host_effect)("native_blur", Some(live.node), ""))
    }
    if live.listening {
      live.listening = false
      (self.host.set_listener)(live.node, None)
    }
    match self.host.motion {
      Some(m) => (m.cancel_node)(live.node)
      None => ()
    }
  }
  match self.layout_driver {
    Some(d) => (d.detach_node)(live)
    None => ()
  }
  match self.host_flip {
    Some(hf) => hf.entered_nodes.remove(live.id)
    None => ()
  }
  if !live.host_view_alive {
    return
  }
  live.host_view_alive = false
  let can_recycle = !self.disposed.val &&
    self.display_mode_val == Visible &&
    !self.retiring_nodes.contains(live.id) &&
    live.children.is_empty() &&
    (match live.kind {
      Custom(name) =>
        match self.host.custom_views.get(name) {
          Some(spec) =>
            match spec.should_recycle {
              Some(f) => f(live.node)
              None => (self.host.should_recycle)(live.kind, live.node)
            }
          None => (self.host.should_recycle)(live.kind, live.node)
        }
      _ => (self.host.should_recycle)(live.kind, live.node)
    })
  if can_recycle {
    (self.host.detach_node)(live.node)
    match live.kind {
      Custom(name) =>
        match self.host.custom_views.get(name) {
          Some(spec) => {
            match spec.prepare_for_recycle {
              Some(f) => f(live.node)
              None => ()
            }
            (self.host.prepare_for_recycle)(live.kind, live.node)
          }
          None => (self.host.prepare_for_recycle)(live.kind, live.node)
        }
      _ => (self.host.prepare_for_recycle)(live.kind, live.node)
    }
    if self.recycle_pool.try_push(live.kind, live.node) {
      return
    }
  }
  self.destroy_os_view(live.kind, live.node)
}

///|
/// Mark `id` as an externally-owned portal/slot boundary so ancestor
/// presence-exit retirements or subtree destroys safely detach `id` instead
/// of recursively destroying it (direct `destroy_node(id)` still destroys it).
pub fn[Node] UiHostSession::set_portal_boundary(
  self : UiHostSession[Node],
  id : Int32,
  enabled : Bool,
) -> Unit {
  if self.nodes_by_id.get(id) is Some(live) {
    live.portal_boundary = enabled
  }
}

///|
fn[Node] UiHostSession::detach_portal_boundary_children(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  if !live.children.is_empty() {
    for child in live.children.copy() {
      if child.portal_boundary {
        self.remove_child_nodes(live, child)
      }
    }
  }
}

///|
fn[Node] UiHostSession::destroy_subtree_node(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  self.detach_portal_boundary_children(live)
  if self.will_retire_host_node(live) {
    return
  }
  live.parent = None
  if !live.children.is_empty() {
    // Detach parent's layout node first so Taffy clears child.parent = None
    // in O(N) instead of O(N^2) retain() per child.
    match self.layout_driver {
      Some(d) => (d.detach_node)(live)
      None => ()
    }
    let kids = live.children.copy()
    live.children.clear()
    for child in kids {
      self.destroy_subtree_node(child)
    }
  }
  self.destroy_host_node(live)
}

///|
/// Imperatively remove & destroy `id` (honoring presence-exit animations when armed).
pub fn[Node] UiHostSession::destroy_node(
  self : UiHostSession[Node],
  id : Int32,
) -> Unit {
  guard self.nodes_by_id.get(id) is Some(live) else { return }
  self.detach_portal_boundary_children(live)
  if self.will_retire_host_node(live) {
    return
  }
  self.detach_node(id)
  if !live.children.is_empty() {
    match self.layout_driver {
      Some(d) => (d.detach_node)(live)
      None => ()
    }
    let kids = live.children.copy()
    live.children.clear()
    for child in kids {
      self.destroy_subtree_node(child)
    }
  }
  self.destroy_host_node(live)
}

///|

///|
fn is_legacy_style_prop_key(key : String) -> Bool {
  match key {
    "width"
    | "height"
    | "min_width"
    | "max_width"
    | "min_height"
    | "max_height"
    | "padding"
    | "spacing"
    | "row_gap"
    | "column_gap"
    | "flex_grow"
    | "grow"
    | "flex_shrink"
    | "align"
    | "fill_cross"
    | "custom:__box_col"
    | "justify"
    | "wrap"
    | "corner_radius"
    | "opacity"
    | "font_size"
    | "font_weight"
    | "translate_x"
    | "translate_y"
    | "scale_x"
    | "scale_y" => true
    _ => false
  }
}

///|
fn is_mutable_native_prop(kind : @UiHostCore.NativeKind, key : String) -> Bool {
  if is_controlled_prop_key(kind, key) {
    return true
  }
  if kind is Custom(_) {
    return true
  }
  key == "scroll_offset_x" || key == "scroll_offset_y"
}

///|
pub fn[Node] UiHostSession::set_prop_on_node(
  self : UiHostSession[Node],
  live : HostNode[Node],
  key : String,
  prop : @UiHostCore.HostProp,
) -> Unit {
  if !is_mutable_native_prop(live.kind, key) &&
    live.props.get(key) == Some(prop) {
    return
  }
  self.batch_nodes_patched.val += 1
  if is_legacy_style_prop_key(key) && !live.props.contains(key) {
    live.legacy_style_prop_count += 1
  }
  if key == "testid" || prop is TestId(_) {
    self.unindex_node_current_testid(live)
  }
  match prop {
    Sticky(next_sticky) => {
      let was_sticky = live.props.get("sticky") is Some(Sticky(true))
      live.props[key] = prop
      if !next_sticky {
        live.sticky_pinned = false
      }
      if was_sticky != next_sticky {
        match live.parent {
          Some(p) =>
            if next_sticky {
              p.sticky_child_count += 1
            } else if p.sticky_child_count > 0 {
              p.sticky_child_count -= 1
            }
          None => ()
        }
      }
    }
    TestId(tid) => {
      live.props[key] = prop
      self.index_node_testid(live, tid)
    }
    _ => live.props[key] = prop
  }
  if key == "custom:__motion_transition" || key == "custom:__motion_layout" {
    live.has_layout_transition_prop = true
  }
  // B-P1-16: direct-prop bypass for animated visual channels. Write straight to
  // the host view and record an override so `run_style_pass` never clobbers it,
  // without dirtying `style_state` or triggering a full cascade/layout pass.
  if self.set_animated_override(live, prop) {
    if live.host_view_alive {
      (self.host.set_prop)(live.node, prop)
      match live.kind {
        Custom(name) =>
          match self.host.custom_views.get(name) {
            Some(spec) => (spec.set_prop)(live.node, prop)
            None => ()
          }
        _ => ()
      }
    }
    return
  }
  match prop {
    ClassName(s) => {
      live.class_name = s
      match self.style_driver {
        Some(sd) => {
          (sd.on_class_changed)(live, s)
          mark_node_style_dirty(live)
          (sd.mark_dirty)()
        }
        None => ()
      }
    }
    Chrome(raw) => {
      live.chrome_override = @FabricStyle.decode_chrome_mode(raw)
      mark_node_style_dirty(live)
      self.mark_style_dirty()
    }
    Disabled(true) => {
      mark_node_style_dirty(live)
      self.mark_style_dirty()
      // B-P1-06: disabling a node mid-press must immediately cancel active press
      // and emit `PressOut` so press state cannot stay stuck.
      let was_active_pressed = match self.active_pressed.val {
        Some(cur) if cur.id == live.id => {
          self.active_pressed.val = None
          true
        }
        _ => false
      }
      if live.pressed || was_active_pressed {
        live.pressed = false
        self.dispatch_node_event(live, PressOut)
      }
      match self.active_pan_owner.val {
        Some(owner) if owner.id == live.id => {
          self.active_pan_owner.val = None
          match live.pan_recognizer {
            Some(rec) =>
              match rec.cancel() {
                Some((_, g)) => self.dispatch_node_event(live, Pan(Cancel, g))
                None => ()
              }
            None => ()
          }
        }
        _ => ()
      }
    }
    CustomProp(ck, cv) =>
      if ck == "theme_scope" {
        match cv {
          Str(s) => {
            live.theme_scope = if s.is_empty() { None } else { Some(s) }
            mark_node_style_dirty(live)
            self.mark_style_dirty()
          }
          _ => ()
        }
      } else if ck == "data_state" {
        match cv {
          Str(s) => {
            live.data_state = s
            mark_node_style_dirty(live)
            self.mark_style_dirty()
          }
          _ => ()
        }
      } else if ck.has_prefix("__motion") || ck == "__rich_runs" {
        mark_node_style_dirty(live)
        self.mark_style_dirty()
      }
    _ =>
      if is_style_trigger_prop(key) {
        mark_node_style_dirty(live)
        self.mark_style_dirty()
      }
  }
  if self.is_controlled_prop(live.kind, key) {
    live.has_controlled_prop = true
    match prop {
      Value(s) => live.last_edit_val = Some(s)
      _ => ()
    }
    self.ensure_node_listener(live)
  }
  if key == "pan_enabled" ||
    key == "pan_threshold" ||
    key == "pan_axis" ||
    key == "pan_capture" ||
    key == "pan_cancelable" {
    sync_pan_recognizer(live)
    self.ensure_node_listener(live)
  }
  if key == "scroll_offset_x" || key == "scroll_offset_y" {
    match prop {
      ScrollOffsetX(x) => live.scroll_offset_x = x
      ScrollOffsetY(y) => live.scroll_offset_y = y
      _ => ()
    }
    if live.kind == Scroll && live.host_view_alive {
      (self.host.set_scroll_offset)(
        live.node,
        live.scroll_offset_x,
        live.scroll_offset_y,
      )
      match self.layout_driver {
        Some(d) => (d.apply_sticky_headers)(live)
        None => ()
      }
    }
  }
  let is_style_only_meta = match prop {
    CustomProp(ck, _) =>
      !(live.kind is Custom(_)) &&
      (ck == "theme_scope" || ck.has_prefix("__motion"))
    _ => false
  }
  if live.host_view_alive && !is_style_only_meta {
    (self.host.set_prop)(live.node, prop)
    match live.kind {
      Custom(name) =>
        match self.host.custom_views.get(name) {
          Some(spec) => (spec.set_prop)(live.node, prop)
          None => ()
        }
      _ => ()
    }
  }
  let skip_layout_prop_dirty = match prop {
    ClassName(_) | Chrome(_) => true
    CustomProp(_, _) => !(live.kind is Custom(_))
    _ => false
  }
  if !skip_layout_prop_dirty {
    match self.layout_driver {
      Some(d) => (d.mark_prop_dirty)(live, key)
      None => ()
    }
  }
}

///|
/// Apply a typed `@UiHostCore.HostProp` onto `id`.
pub fn[Node] UiHostSession::set_prop(
  self : UiHostSession[Node],
  id : Int32,
  prop : @UiHostCore.HostProp,
) -> Unit {
  guard self.get_node(id) is Some(live) else { return }
  self.set_prop_on_node(live, prop.key(), prop)
}

///|
/// Decode and apply a named prop value `(name, val)` onto `id` (falls back to
/// `CustomProp(name, val)` for `Custom(_)` nodes, `"theme_scope"`, `"data_state"`,
/// or `"__*"` metadata keys).
pub fn[Node] UiHostSession::set_raw_prop(
  self : UiHostSession[Node],
  id : Int32,
  name : String,
  val : @UiHostCore.HostPropValue,
) -> Unit {
  guard self.get_node(id) is Some(live) else { return }
  match @UiHostCore.decode_host_prop(name, val) {
    Some(hp) => self.set_prop_on_node(live, hp.key(), hp)
    None =>
      match live.kind {
        Custom(_) =>
          self.set_prop_on_node(live, "custom:" + name, CustomProp(name, val))
        _ => ()
      }
  }
}

///|
/// Convenience helper setting Tailwind `class` utility string on `id`.
pub fn[Node] UiHostSession::set_class(
  self : UiHostSession[Node],
  id : Int32,
  class_name : String,
) -> Unit {
  if class_name.is_empty() {
    self.remove_prop(id, "class")
  } else {
    self.set_prop(id, ClassName(class_name))
  }
}

///|
pub fn[Node] UiHostSession::remove_prop_on_node(
  self : UiHostSession[Node],
  live : HostNode[Node],
  key : String,
) -> Unit {
  self.batch_nodes_patched.val += 1
  if key == "sticky" {
    live.sticky_pinned = false
    if live.props.get("sticky") is Some(Sticky(true)) {
      match live.parent {
        Some(p) if p.sticky_child_count > 0 => p.sticky_child_count -= 1
        _ => ()
      }
    }
  }
  if key == "testid" {
    self.unindex_node_current_testid(live)
  }
  if is_legacy_style_prop_key(key) &&
    live.props.contains(key) &&
    live.legacy_style_prop_count > 0 {
    live.legacy_style_prop_count -= 1
  }
  live.props.remove(key)
  let raw_key = if key.has_prefix("custom:") {
    key[7:].to_owned()
  } else {
    let custom_k = "custom:" + key
    if is_legacy_style_prop_key(custom_k) &&
      live.props.contains(custom_k) &&
      live.legacy_style_prop_count > 0 {
      live.legacy_style_prop_count -= 1
    }
    live.props.remove(custom_k)
    key
  }
  if key == "custom:__motion_transition" ||
    key == "custom:__motion_layout" ||
    raw_key == "__motion_transition" ||
    raw_key == "__motion_layout" {
    live.has_layout_transition_prop = live.props.contains(
        "custom:__motion_transition",
      ) ||
      live.props.contains("custom:__motion_layout")
  }
  if raw_key == "value" {
    live.last_edit_val = None
  }
  let cleared_anim = self.clear_animated_override(live, key)
  if key == "class" {
    live.class_name = ""
    match self.style_driver {
      Some(sd) => {
        (sd.clear_node_vp_dep)(live)
        mark_node_style_dirty(live)
        (sd.mark_dirty)()
      }
      None => ()
    }
  } else if key == "chrome" {
    live.chrome_override = None
    mark_node_style_dirty(live)
    self.mark_style_dirty()
  } else if key == "custom:theme_scope" {
    live.theme_scope = None
    mark_node_style_dirty(live)
    self.mark_style_dirty()
  } else if key == "custom:data_state" {
    live.data_state = ""
    mark_node_style_dirty(live)
    self.mark_style_dirty()
  } else if cleared_anim ||
    is_style_trigger_prop(key) ||
    raw_key.has_prefix("__motion") ||
    raw_key == "__rich_runs" {
    mark_node_style_dirty(live)
    self.mark_style_dirty()
  }
  if self.is_controlled_prop(live.kind, key) {
    live.has_controlled_prop = self.has_any_controlled_prop(live)
    self.ensure_node_listener(live)
  }
  if key == "pan_enabled" ||
    key == "pan_threshold" ||
    key == "pan_axis" ||
    key == "pan_capture" ||
    key == "pan_cancelable" {
    sync_pan_recognizer(live)
    self.ensure_node_listener(live)
  }
  let custom_unset = match live.kind {
    Custom(name) =>
      match self.host.custom_views.get(name) {
        Some(spec) => spec.unset_prop
        None => None
      }
    _ => None
  }
  match custom_unset {
    Some(u) => {
      if live.host_view_alive {
        u(live.node, raw_key)
      }
      match self.layout_driver {
        Some(d) => (d.mark_prop_dirty)(live, key)
        None => ()
      }
    }
    None => {
      let reset_opt = match @UiHostCore.default_reset_prop(key) {
        Some(rp) => Some(rp)
        None => @UiHostCore.default_reset_prop(raw_key)
      }
      match reset_opt {
        Some(reset_prop) => {
          if live.host_view_alive {
            (self.host.set_prop)(live.node, reset_prop)
            match live.kind {
              Custom(name) =>
                match self.host.custom_views.get(name) {
                  Some(spec) => (spec.set_prop)(live.node, reset_prop)
                  None => ()
                }
              _ => ()
            }
          }
          match self.layout_driver {
            Some(d) => (d.mark_prop_dirty)(live, key)
            None => ()
          }
        }
        None =>
          match self.layout_driver {
            Some(d) => (d.mark_prop_dirty)(live, key)
            None => ()
          }
      }
    }
  }
}

///|
/// Remove property `key` from `id` and reset it to its default host value if applicable.
pub fn[Node] UiHostSession::remove_prop(
  self : UiHostSession[Node],
  id : Int32,
  key : String,
) -> Unit {
  guard self.get_node(id) is Some(live) else { return }
  self.remove_prop_on_node(live, key)
}

///|
/// Set per-node host event callback and update native listener attachment.
pub fn[Node] UiHostSession::set_event_listener(
  self : UiHostSession[Node],
  id : Int32,
  has_events~ : Bool = false,
  cb : ((@UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  guard self.get_node(id) is Some(live) else { return }
  live.has_events = has_events
  live.event_listener = cb
  self.ensure_node_listener(live)
}

///|
/// Toggle native listener attachment for node `id` without installing a per-node closure.
pub fn[Node] UiHostSession::set_node_events(
  self : UiHostSession[Node],
  id : Int32,
  has_events : Bool,
) -> Unit {
  guard self.get_node(id) is Some(live) else { return }
  live.has_events = has_events
  self.ensure_node_listener(live)
}

///|
/// Install or clear a session-wide event sink receiving `(node_id, event)` for every dispatched event.
pub fn[Node] UiHostSession::set_global_event_sink(
  self : UiHostSession[Node],
  sink : ((Int32, @UiHostCore.HostEvent) -> Unit)?,
) -> Unit {
  self.global_event_sink = sink
}

///|
/// Register an additional session-wide event listener receiving `(node_id, event)`.
/// Returns an idempotent unsubscribe closure; safe to use alongside `set_global_event_sink`
/// and multiple concurrent subscribers (e.g. `HostGuestUi` + DevTools).
pub fn[Node] UiHostSession::add_global_event_sink(
  self : UiHostSession[Node],
  sink : (Int32, @UiHostCore.HostEvent) -> Unit,
) -> () -> Unit {
  let sid = self.next_global_sink_id
  self.next_global_sink_id += 1
  self.global_event_sinks.push((sid, sink))
  let removed : Ref[Bool] = Ref(false)
  fn() {
    if removed.val {
      return
    }
    removed.val = true
    let kept : Array[(Int32, (Int32, @UiHostCore.HostEvent) -> Unit)] = []
    for entry in self.global_event_sinks {
      if entry.0 != sid {
        kept.push(entry)
      }
    }
    self.global_event_sinks.clear()
    for entry in kept {
      self.global_event_sinks.push(entry)
    }
  }
}

///|
/// Set per-node layout frame report callback (`on_layout`).
pub fn[Node] UiHostSession::set_layout_listener(
  self : UiHostSession[Node],
  id : Int32,
  cb : ((@Taffy.Rect) -> Unit)?,
) -> Unit {
  guard self.get_node(id) is Some(live) else { return }
  live.layout_listener = cb
  // B-P1-HOST-01: reset deduplication so attaching a listener after initial
  // layout guarantees delivery on the next relayout / flush pass.
  live.last_reported_layout = None
  if cb is Some(_) {
    mark_node_layout_dirty(live)
    match self.layout_driver {
      Some(d) => (d.mark_needs_layout)()
      None => ()
    }
  }
}

///|
/// Update whether `live` has an active event handler flag (used by reconcilers).
pub fn[Node] UiHostSession::set_host_node_events(
  self : UiHostSession[Node],
  live : HostNode[Node],
  has_events : Bool,
) -> Unit {
  live.has_events = has_events
  self.ensure_node_listener(live)
}

///|
/// Blur `live` (clears focused flags and issues `native_blur` host effect).
pub fn[Node] UiHostSession::blur_host_node(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  let was_focused = live.focused || live.focus_visible
  live.focused = false
  live.focus_visible = false
  match self.active_focused.val {
    Some(focused_node) if focused_node.id == live.id =>
      self.active_focused.val = None
    _ => ()
  }
  if live.host_view_alive {
    ignore((self.host.run_host_effect)("native_blur", Some(live.node), ""))
  }
  if was_focused && !live.disposed {
    mark_node_style_dirty(live)
    if self.has_focus_within_tracked() {
      mark_ancestors_style_dirty(live)
    }
    self.mark_style_dirty()
  }
}

///|
/// Arm a `LayoutAnimationConfig` for the next layout pass.
pub fn[Node] UiHostSession::configure_next_layout_animation(
  self : UiHostSession[Node],
  config : @UiHostCore.LayoutAnimationConfig,
) -> Unit {
  match (self.layout_driver, self.host_flip) {
    (Some(d), _) => (d.set_pending_anim)(config)
    (None, Some(hf)) => hf.pending_layout_anim = Some(config)
    _ => ()
  }
}

///|
/// Arm a transaction-level `AnimTransition` for the next commit pass.
pub fn[Node] UiHostSession::configure_next_animation(
  self : UiHostSession[Node],
  transition : @UiHostCore.AnimTransition,
) -> Unit {
  self.pending_tx_anim.val = Some(transition)
}

///|
/// Switch active Fabric `DesignSystemSpec` and restyle immediately.
pub fn[Node] UiHostSession::set_design_system(
  self : UiHostSession[Node],
  design : @TailwindTokens.DesignSystemSpec,
) -> Unit {
  match self.style_driver {
    Some(sd) => {
      (sd.set_design)(design)
      self.restyle_and_commit()
    }
    None => ()
  }
}

///|
/// Register or update a scoped `DesignSystemSpec` override for `theme_scope(scope, ...)`.
pub fn[Node] UiHostSession::set_scoped_design_system(
  self : UiHostSession[Node],
  scope : String,
  design : @TailwindTokens.DesignSystemSpec,
  dark? : Bool,
) -> Unit {
  match self.style_driver {
    Some(sd) => {
      (sd.set_scoped_design)(scope, design, dark)
      self.restyle_and_commit()
    }
    None => ()
  }
}

///|
/// Toggle dark mode (`dark:*`) and restyle immediately.
pub fn[Node] UiHostSession::set_dark_mode(
  self : UiHostSession[Node],
  dark : Bool,
) -> Unit {
  if self.dark_val != dark {
    self.dark_val = dark
    match self.style_driver {
      Some(sd) => (sd.set_dark)(dark)
      None => ()
    }
    ignore(
      (self.host.run_host_effect)(
        "__dark_mode",
        None,
        if dark {
          "1"
        } else {
          "0"
        },
      ),
    )
    self.restyle_and_commit()
  }
}

///|
/// Toggle window active/key status (`window-inactive:*`) and restyle immediately.
pub fn[Node] UiHostSession::set_window_active(
  self : UiHostSession[Node],
  active : Bool,
) -> Unit {
  if self.window_active_val != active {
    self.window_active_val = active
    match self.style_driver {
      Some(sd) => (sd.set_window_active)(active)
      None => ()
    }
    self.restyle_and_commit()
  }
}

///|
/// Toggle reduce-motion preference.
pub fn[Node] UiHostSession::set_reduce_motion(
  self : UiHostSession[Node],
  reduce : Bool,
) -> Unit {
  if self.reduce_motion_val != reduce {
    self.reduce_motion_val = reduce
    match self.style_driver {
      Some(sd) => (sd.set_reduce_motion)(reduce)
      None => ()
    }
    self.restyle_and_commit()
  }
}

///|
/// Toggle RTL layout direction (`ps-*`, `pe-*`, `ms-*`, `me-*`).
pub fn[Node] UiHostSession::set_rtl(
  self : UiHostSession[Node],
  rtl : Bool,
) -> Unit {
  if self.rtl_val != rtl {
    self.rtl_val = rtl
    match self.style_driver {
      Some(sd) => (sd.set_rtl)(rtl)
      None => ()
    }
    self.restyle_and_commit()
  }
}

///|
/// Update safe-area insets for `*-safe` utilities and restyle immediately.
pub fn[Node] UiHostSession::set_safe_area(
  self : UiHostSession[Node],
  insets : @UiHostCore.Insets,
) -> Unit {
  let next = clamp_safe_area_insets(insets)
  if self.safe_area_val != next {
    self.safe_area_val = next
    match self.style_driver {
      Some(sd) => (sd.set_safe_area)(next)
      None => ()
    }
    self.restyle_and_commit()
  }
}

///|
/// Collect distinct non-empty Tailwind class strings across mounted nodes.
pub fn[Node] UiHostSession::class_lists(
  self : UiHostSession[Node],
) -> Array[String] {
  let seen : Map[String, Unit] = Map([])
  let out : Array[String] = []
  let stack : Array[HostNode[Node]] = [self.root_live]
  while stack.pop() is Some(live) {
    if !live.class_name.is_empty() && !seen.contains(live.class_name) {
      seen[live.class_name] = ()
      out.push(live.class_name)
    }
    for i = live.children.length() - 1; i >= 0; i = i - 1 {
      stack.push(live.children[i])
    }
  }
  out
}

///|
/// Return the number of full Taffy layout passes executed (`0` if `use_engine_layout=false`).
pub fn[Node] UiHostSession::layout_pass_count(
  self : UiHostSession[Node],
) -> Int32 {
  self.current_layout_passes()
}

///|
/// Access rolling-window `@Fabric.FrameProfiler` telemetry.
pub fn[Node] UiHostSession::frame_profiler(
  self : UiHostSession[Node],
) -> @Fabric.FrameProfiler {
  self.frame_profiler
}

///|
fn[Node : Eq] find_host_node_frame(
  nodes : Array[HostNode[Node]],
  target : Node,
) -> @Taffy.Rect? {
  for live in nodes {
    if live.node == target {
      return live.last_frame
    }
    match find_host_node_frame(live.children, target) {
      Some(f) => return Some(f)
      None => ()
    }
  }
  None
}

///|
/// Return last rounded layout frame for backend handle `node`.
pub fn[Node : Eq] UiHostSession::frame_of(
  self : UiHostSession[Node],
  node : Node,
) -> @Taffy.Rect? {
  find_host_node_frame(self.root_live.children, node)
}

///|
/// Return last rounded layout frame for session node id `id`.
pub fn[Node] UiHostSession::frame_of_id(
  self : UiHostSession[Node],
  id : Int32,
) -> @Taffy.Rect? {
  match self.get_node(id) {
    Some(live) => live.last_frame
    None => None
  }
}

///|
/// Run a host effect directly against an optional `HostNode[Node]` target,
/// updating session focus/animation state coherently (`native_focus`, `native_blur`,
/// `layout_animation`, `motion_transaction`, `window_title`, `copy_clipboard`, etc.).
pub fn[Node] UiHostSession::run_host_effect_on_live(
  self : UiHostSession[Node],
  kind : String,
  target_live : HostNode[Node]?,
  arg : String,
) -> String {
  match kind {
    "window_title" => {
      (self.host.set_window_title)(arg)
      "ok"
    }
    "layout_animation" =>
      match @UiHostCore.LayoutAnimationConfig::decode(arg) {
        Some(cfg) => {
          self.configure_next_layout_animation(cfg)
          "ok"
        }
        None => "false"
      }
    "motion_transaction" =>
      match @UiHostCore.AnimTransition::decode(arg) {
        Some(tr) => {
          self.configure_next_animation(tr)
          "ok"
        }
        None => "false"
      }
    "native_focus" =>
      match target_live {
        Some(live) => {
          let res = if live.host_view_alive {
            (self.host.run_host_effect)(kind, Some(live.node), arg)
          } else {
            "false"
          }
          if res != "false" {
            let focus_mask = @Tailwind.TW_STATE_FOCUSED |
              @Tailwind.TW_STATE_FOCUS_VISIBLE |
              @Tailwind.TW_STATE_FOCUS_WITHIN
            let mut changed = false
            let mut needs_restyle = false
            let mut prev_node : HostNode[Node]? = None
            match self.active_focused.val {
              Some(prev) if prev.id != live.id =>
                if prev.focused || prev.focus_visible {
                  prev.focused = false
                  prev.focus_visible = false
                  changed = true
                  prev_node = Some(prev)
                  if (prev.tracked_states & focus_mask) != 0U {
                    needs_restyle = true
                  }
                }
              _ => ()
            }
            if !live.focused || !live.focus_visible {
              live.focused = true
              live.focus_visible = true
              changed = true
            }
            self.active_focused.val = Some(live)
            let has_fw = self.has_focus_within_tracked()
            if changed &&
              (
                needs_restyle ||
                (live.tracked_states & focus_mask) != 0U ||
                has_fw
              ) {
              match prev_node {
                Some(prev) => {
                  mark_node_style_dirty(prev)
                  if has_fw {
                    mark_ancestors_style_dirty(prev)
                  }
                }
                None => ()
              }
              mark_node_style_dirty(live)
              if has_fw {
                mark_ancestors_style_dirty(live)
              }
              self.run_dirty_style_and_commit()
            }
          }
          res
        }
        None => "false"
      }
    "native_blur" =>
      match target_live {
        Some(live) => {
          let res = if live.host_view_alive {
            (self.host.run_host_effect)(kind, Some(live.node), arg)
          } else {
            "false"
          }
          let focus_mask = @Tailwind.TW_STATE_FOCUSED |
            @Tailwind.TW_STATE_FOCUS_VISIBLE |
            @Tailwind.TW_STATE_FOCUS_WITHIN
          let was_focused = live.focused || live.focus_visible
          if was_focused {
            live.focused = false
            live.focus_visible = false
          }
          match self.active_focused.val {
            Some(cur) if cur.id == live.id => self.active_focused.val = None
            _ => ()
          }
          let has_fw = self.has_focus_within_tracked()
          if was_focused && ((live.tracked_states & focus_mask) != 0U || has_fw) {
            mark_node_style_dirty(live)
            if has_fw {
              mark_ancestors_style_dirty(live)
            }
            self.run_dirty_style_and_commit()
          }
          res
        }
        None => "false"
      }
    "set_selection" | "clear_text" =>
      match target_live {
        Some(live) => (self.host.run_host_effect)(kind, Some(live.node), arg)
        None => "false"
      }
    "copy_clipboard" => (self.host.run_host_effect)(kind, None, arg)
    _ =>
      match self.dispatch_custom_op(kind, target_live, Str(arg)) {
        Some(Ok(Str(s))) => s
        Some(Ok(Num(n))) => n.to_string()
        Some(Ok(Bool(b))) => b.to_string()
        Some(Ok(Bytes(_))) => "ok"
        Some(Err(_)) => ""
        None =>
          (self.host.run_host_effect)(
            kind,
            target_live.map(fn(l) { l.node }),
            arg,
          )
      }
  }
}

///|
/// Register a `HostCustomViewSpec[Node]` for `"ui:custom:<name>"` on this session.
pub fn[Node] UiHostSession::define_view(
  self : UiHostSession[Node],
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Node],
) -> Unit {
  self.host.custom_views[name] = spec
  self.fallback_views.remove(name)
  self.warned_custom_views.remove(name)
}

///|
/// Register `spec` for `"ui:custom:<name>"` on `host` and (when supplied)
/// mirror it onto `session` so pre-mount and post-mount registrations stay in sync.
pub fn[H : @UiHostCore.NativeViewHost] define_native_component(
  host : H,
  session : UiHostSession[Int32]?,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  host.define_view(name, spec)
  match session {
    Some(s) => s.define_view(name, spec)
    None => ()
  }
}

///|
/// Return the generational `WindowKey` currently bound to `self`.
pub fn[Node] UiHostSession::window_key(
  self : UiHostSession[Node],
) -> @UiHostCore.WindowKey {
  self.window_key_val
}

///|
/// Bind a new generational `WindowKey` to `self`.
pub fn[Node] UiHostSession::set_window_key(
  self : UiHostSession[Node],
  key : @UiHostCore.WindowKey,
) -> Unit {
  self.window_key_val = key
}

///|
/// Return `true` iff `self` is live and `key` matches `self.window_key()`.
/// Stale keys increment `stale_event_rejected_count()` and return `false`.
pub fn[Node] UiHostSession::accept_window_event(
  self : UiHostSession[Node],
  key : @UiHostCore.WindowKey,
) -> Bool {
  if self.disposed.val || !key.is_valid() || key != self.window_key_val {
    self.stale_window_events += 1L
    return false
  }
  true
}

///|
/// Gate a delayed/async node event by generational `WindowKey`. Returns `true`
/// if delivered, `false` if rejected as stale.
pub fn[Node] UiHostSession::emit_window_event(
  self : UiHostSession[Node],
  key : @UiHostCore.WindowKey,
  id : Int32,
  ev : @UiHostCore.HostEvent,
) -> Bool {
  if !self.accept_window_event(key) {
    return false
  }
  self.emit_node_event(id, ev)
  true
}

///|
/// Cumulative count of stale events rejected by `accept_window_event` / `emit_window_event`.
pub fn[Node] UiHostSession::stale_event_rejected_count(
  self : UiHostSession[Node],
) -> Int64 {
  self.stale_window_events
}

///|
/// Access the `FrameLateGate` protecting `self`'s frame animation loop.
pub fn[Node] UiHostSession::frame_late_gate(
  self : UiHostSession[Node],
) -> @UiHostCore.FrameLateGate {
  self.frame_late_gate
}

///|
/// Emit an event from a node or custom plugin into per-node and session event sinks.
pub fn[Node] UiHostSession::emit_node_event(
  self : UiHostSession[Node],
  id : Int32,
  ev : @UiHostCore.HostEvent,
) -> Unit {
  if self.disposed.val {
    return
  }
  guard self.get_node(id) is Some(live) && !live.disposed else { return }
  (self.on_before_input)()
  match live.event_listener {
    Some(cb) => cb(ev)
    None => ()
  }
  match self.global_event_sink {
    Some(sink) => sink(live.id, ev)
    None => ()
  }
  if !self.global_event_sinks.is_empty() {
    for entry in self.global_event_sinks.copy() {
      (entry.1)(live.id, ev)
    }
  }
  (self.on_after_input)()
}

///|
/// Register a session-scoped custom op handler.
pub fn[Node] UiHostSession::register_op(
  self : UiHostSession[Node],
  name : String,
  handler : (Int32?, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ],
) -> Unit {
  self.op_handlers[name] = handler
}

///|
/// Register a prefix-matched namespace op handler (e.g. `"canvas:"`, `"gpu:"`).
/// Re-registering an existing `prefix` replaces its handler in place.
pub fn[Node] UiHostSession::register_op_namespace(
  self : UiHostSession[Node],
  prefix : String,
  handler : (String, Int32?, @UiHostCore.HostPropValue) -> Result[
    @UiHostCore.HostPropValue,
    String,
  ],
) -> Unit {
  for i in 0..<self.op_prefix_handlers.length() {
    if self.op_prefix_handlers[i].0 == prefix {
      self.op_prefix_handlers[i] = (prefix, handler)
      return
    }
  }
  self.op_prefix_handlers.push((prefix, handler))
}

///|
/// Return the `HostDeviceHub` this session was created with (`device=` in
/// `UiHostSession::new`), if any.
pub fn[Node] UiHostSession::device_hub(
  self : UiHostSession[Node],
) -> @UiHostCore.HostDeviceHub? {
  self.device_hub
}

///|
/// Route session dev diagnostics (e.g. an unregistered `"ui:custom:<name>"`
/// view) to `handler`; `None` restores the default `eprintln` sink.
pub fn[Node] UiHostSession::set_diagnostic_handler(
  self : UiHostSession[Node],
  handler : ((String) -> Unit)?,
) -> Unit {
  self.diagnostic_handler = handler
}

///|
/// Emit one dev diagnostic per unknown custom view name: the host falls back to
/// its plain `create_node(Custom(name))` view (an empty container on most
/// backends), which otherwise fails silently.
fn[Node] UiHostSession::warn_unknown_custom_view(
  self : UiHostSession[Node],
  name : String,
) -> Unit {
  if self.warned_custom_views.contains(name) {
    return
  }
  self.warned_custom_views[name] = true
  let msg = "[ui-host] unknown custom view \"ui:custom:\{name}\": no define_view registered on this session; rendering an empty host view"
  match self.diagnostic_handler {
    Some(handler) => handler(msg)
    None => eprintln(msg)
  }
}

///|
/// Install the portable `system_view_fallback_spec` for an unregistered
/// system view `name`; returns `false` for names that are not system views.
fn[Node] UiHostSession::install_system_view_fallback(
  self : UiHostSession[Node],
  name : String,
) -> Bool {
  let paint_swatch = self.style_driver.map(fn(sd) { sd.paint_color_swatch })
  match make_system_view_fallback_spec(self.host, name, paint_swatch?) {
    Some(spec) => {
      self.host.custom_views[name] = spec
      self.fallback_views[name] = spec
      true
    }
    None => false
  }
}

///|
/// Return whether `"ui:custom:<name>"` is backed by a backend-native
/// `define_view` (not the portable system view fallback).
pub fn[Node] UiHostSession::has_native_view(
  self : UiHostSession[Node],
  name : String,
) -> Bool {
  match self.host.custom_views.get(name) {
    Some(spec) =>
      !(self.fallback_views.get(name) is Some(fb) && physical_equal(fb, spec))
    None => false
  }
}

///|
/// Return whether `"ui:custom:<name>"` renders through the portable system
/// view fallback on this session (installed on first use when the backend has
/// no native `define_view`); see `docs/system-views.md`.
pub fn[Node] UiHostSession::is_fallback_view(
  self : UiHostSession[Node],
  name : String,
) -> Bool {
  if self.has_native_view(name) {
    return false
  }
  @UiHostCore.is_system_view(name)
}

///|
/// Return whether a custom view `"ui:custom:<name>"` is registered on this session.
pub fn[Node] UiHostSession::has_view(
  self : UiHostSession[Node],
  name : String,
) -> Bool {
  self.host.custom_views.contains(name)
}

///|
/// Return sorted names of all registered `"ui:custom:<name>"` views on this session.
pub fn[Node] UiHostSession::registered_views(
  self : UiHostSession[Node],
) -> Array[String] {
  let out : Array[String] = []
  for name, _ in self.host.custom_views {
    out.push(name)
  }
  out.sort_by(String::lexical_compare)
  out
}

///|
/// Return whether an exact op handler or prefix namespace handles `name`.
pub fn[Node] UiHostSession::has_op(
  self : UiHostSession[Node],
  name : String,
) -> Bool {
  if self.op_handlers.contains(name) {
    return true
  }
  for entry in self.op_prefix_handlers {
    if name.has_prefix(entry.0) {
      return true
    }
  }
  false
}

///|
/// Return sorted deduplicated names/prefixes of registered session ops and namespaces.
pub fn[Node] UiHostSession::registered_ops(
  self : UiHostSession[Node],
) -> Array[String] {
  let out : Array[String] = []
  for name, _ in self.op_handlers {
    if !out.contains(name) {
      out.push(name)
    }
  }
  for entry in self.op_prefix_handlers {
    if !out.contains(entry.0) {
      out.push(entry.0)
    }
  }
  out.sort_by(String::lexical_compare)
  out
}

///|
fn[Node] UiHostSession::register_flush_hook(
  self : UiHostSession[Node],
  hooks : Array[(Int32, () -> Unit)],
  cb : () -> Unit,
) -> () -> Unit {
  let hid = self.next_hook_id
  self.next_hook_id += 1
  hooks.push((hid, cb))
  fn() {
    let kept : Array[(Int32, () -> Unit)] = []
    for entry in hooks {
      if entry.0 != hid {
        kept.push(entry)
      }
    }
    hooks.clear()
    for entry in kept {
      hooks.push(entry)
    }
  }
}

///|
/// Register a pre-pass flush hook invoked before style/layout/commit.
/// Returns an idempotent unsubscribe closure.
pub fn[Node] UiHostSession::add_before_flush_hook(
  self : UiHostSession[Node],
  cb : () -> Unit,
) -> () -> Unit {
  self.register_flush_hook(self.before_flush_hooks, cb)
}

///|
/// Register a post-commit flush hook. Returns an idempotent unsubscribe closure.
pub fn[Node] UiHostSession::add_after_flush_hook(
  self : UiHostSession[Node],
  cb : () -> Unit,
) -> () -> Unit {
  self.register_flush_hook(self.after_flush_hooks, cb)
}

///|
/// Register a cleanup hook invoked once during `UiHostSession::dispose`.
pub fn[Node] UiHostSession::add_dispose_hook(
  self : UiHostSession[Node],
  cb : () -> Unit,
) -> Unit {
  self.dispose_hooks.push(cb)
}

///|
fn[Node] UiHostSession::dispatch_custom_op(
  self : UiHostSession[Node],
  name : String,
  target_live : HostNode[Node]?,
  arg : @UiHostCore.HostPropValue,
) -> Result[@UiHostCore.HostPropValue, String]? {
  match target_live {
    Some(live) =>
      match live.kind {
        Custom(view_name) =>
          match self.host.custom_views.get(view_name) {
            Some(spec) =>
              match spec.run_command {
                Some(cmd) => return Some(cmd(live.node, name, arg))
                None => ()
              }
            None => ()
          }
        _ => ()
      }
    None => ()
  }
  match self.op_handlers.get(name) {
    Some(h) => return Some(h(target_live.map(fn(l) { l.id }), arg))
    None => ()
  }
  for entry in self.op_prefix_handlers {
    if name.has_prefix(entry.0) {
      return Some((entry.1)(name, target_live.map(fn(l) { l.id }), arg))
    }
  }
  None
}

///|
/// Execute a typed operation (`HostPropValue` argument and return value), routing through
/// target `HostCustomViewSpec.run_command`, registered op handlers/namespaces, then `run_host_effect`.
pub fn[Node] UiHostSession::run_op(
  self : UiHostSession[Node],
  name : String,
  target_id? : Int32,
  arg~ : @UiHostCore.HostPropValue = Str(""),
) -> Result[@UiHostCore.HostPropValue, String] {
  let target_live = match target_id {
    Some(id) => self.get_node(id)
    None => None
  }
  match self.dispatch_custom_op(name, target_live, arg) {
    Some(res) => res
    None => {
      let str_arg = match arg {
        Str(s) => s
        Num(n) => n.to_string()
        Bool(b) => b.to_string()
        Bytes(_) => ""
      }
      Ok(Str(self.run_host_effect_on_live(name, target_live, str_arg)))
    }
  }
}

///|
/// Imperative host effect helper accepting an optional session node id.
pub fn[Node] UiHostSession::run_host_effect(
  self : UiHostSession[Node],
  kind : String,
  target_id? : Int32,
  arg : String,
) -> String {
  let target_live = match target_id {
    Some(id) => self.get_node(id)
    None => None
  }
  self.run_host_effect_on_live(kind, target_live, arg)
}

///|
/// Return the current session `DisplayMode` (`Visible`, `Suspended`, or `Hidden`).
pub fn[Node] UiHostSession::display_mode(
  self : UiHostSession[Node],
) -> DisplayMode {
  self.display_mode_val
}

///|
/// Return session view recycle pool counters (hits, misses, pooled, evicted, current size).
pub fn[Node] UiHostSession::recycle_pool_stats(
  self : UiHostSession[Node],
) -> RecyclePoolStats {
  self.recycle_pool.stats()
}

///|
/// Configure the per-`NativeKind` capacity cap for this session's `ViewRecyclePool`.
/// Pass `0` to disable pooling and immediately drain all pooled OS views.
pub fn[Node] UiHostSession::set_recycle_pool_max_per_kind(
  self : UiHostSession[Node],
  max_per_kind : Int32,
) -> Unit {
  for item in self.recycle_pool.set_max_per_kind(max_per_kind) {
    self.destroy_os_view(item.0, item.1)
  }
}

///|
/// Destroy all OS views currently sitting in this session's `ViewRecyclePool`
/// (e.g. on OS memory pressure / `Hidden` mode / `dispose()`).
pub fn[Node] UiHostSession::drain_recycle_pool(
  self : UiHostSession[Node],
) -> Unit {
  for item in self.recycle_pool.drain_all() {
    self.destroy_os_view(item.0, item.1)
  }
}

///|
fn[Node] UiHostSession::teardown_os_views_hidden(
  self : UiHostSession[Node],
) -> Unit {
  fn walk(live : HostNode[Node]) -> Unit {
    for child in live.children {
      walk(child)
    }
    live.pressed = false
    live.hovered = false
    live.focused = false
    live.focus_visible = false
    live.tracked_states = 0U
    live.last_frame = None
    live.last_parent_ox = 0.0 / 0.0
    live.last_parent_oy = 0.0 / 0.0
    live.last_self_ox = 0.0 / 0.0
    live.last_self_oy = 0.0 / 0.0
    live.last_reported_layout = None
    live.last_scroll_size = None
    live.last_scroll_inner_w = -1.0
    live.last_scroll_inner_h = -1.0
    live.last_scroll_safe_insets = None
    live.last_scroll_scale = 0.0
    live.last_popover_size = None
    live.committed_visuals = None
    live.active_keyframe_anim = None
    live.last_synced_keyframe = None
    live.last_keyframe_w = 0.0
    live.last_keyframe_h = 0.0
    live.z_order_dirty = false
    live.has_custom_z_order = false
    live.native_child_order.clear()
    if live.host_view_alive {
      if live.kind == TextField || live.kind == SearchField {
        ignore((self.host.run_host_effect)("native_blur", Some(live.node), ""))
      }
      if live.listening {
        live.listening = false
        (self.host.set_listener)(live.node, None)
      }
      match self.host.motion {
        Some(m) => (m.cancel_node)(live.node)
        None => ()
      }
      (self.host.detach_node)(live.node)
      self.destroy_os_view(live.kind, live.node)
      live.host_view_alive = false
    }
  }
  for child in self.root_live.children {
    walk(child)
  }
  // Also release any detached live nodes still allocated in `nodes_by_id`.
  for _id, live in self.nodes_by_id {
    if live.host_view_alive {
      walk(live)
    }
  }
  self.root_live.z_order_dirty = false
  self.root_live.has_custom_z_order = false
  self.root_live.native_child_order.clear()
}

///|
fn[Node] UiHostSession::materialize_single_view(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  live.node = self.acquire_or_create_os_view(live.kind)
  live.host_view_alive = true
  for _k, prop in live.props {
    (self.host.set_prop)(live.node, prop)
    match live.kind {
      Custom(name) =>
        match self.host.custom_views.get(name) {
          Some(spec) => (spec.set_prop)(live.node, prop)
          None => ()
        }
      _ => ()
    }
  }
  if live.kind == Scroll &&
    (live.scroll_offset_x != 0.0 || live.scroll_offset_y != 0.0) {
    (self.host.set_scroll_offset)(
      live.node,
      live.scroll_offset_x,
      live.scroll_offset_y,
    )
  }
  match live.kind {
    Custom(name) =>
      match self.host.custom_views.get(name) {
        Some(spec) =>
          match spec.attach {
            Some(attach_fn) =>
              attach_fn(live.node, fn(ev) { self.emit_node_event(live.id, ev) })
            None => ()
          }
        None => ()
      }
    _ => ()
  }
  self.ensure_node_listener(live)
  live.style_dirty = true
  live.content_dirty = true
  live.node_style_dirty = true
  live.descendant_style_dirty = !live.children.is_empty()
  live.descendant_layout_dirty = !live.children.is_empty()
  live.layout_children_dirty = !live.children.is_empty()
}

///|
fn[Node] UiHostSession::materialize_node_subtree(
  self : UiHostSession[Node],
  live : HostNode[Node],
) -> Unit {
  if live.disposed {
    return
  }
  if !live.host_view_alive {
    self.materialize_single_view(live)
  }
  for child in live.children {
    if child.disposed {
      continue
    }
    let need_insert = !child.host_view_alive
    self.materialize_node_subtree(child)
    if need_insert {
      (self.host.insert_before)(live.node, child.node, None)
    }
  }
}

///|
fn[Node] UiHostSession::rematerialize_os_views(
  self : UiHostSession[Node],
) -> Unit {
  fn walk(parent : HostNode[Node]) -> Unit {
    for live in parent.children {
      if live.disposed {
        continue
      }
      if !live.host_view_alive {
        self.materialize_single_view(live)
        (self.host.insert_before)(parent.node, live.node, None)
      }
      walk(live)
    }
  }
  walk(self.root_live)
  self.root_live.layout_children_dirty = true
  self.root_live.descendant_layout_dirty = true
  self.root_live.descendant_style_dirty = true
  self.root_live.children_pos_dirty = true
}

///|
/// Switch surface lifecycle mode:
/// - `Visible`: active rendering, layout, and animation ticks.
/// - `Suspended`: keeps OS views mounted, pauses frame ticks, and defers commits until resumed.
/// - `Hidden`: tears down all mounted OS views and drains the recycle pool (0 live OS views)
///   while preserving the retained tree so returning to `Visible` re-materializes cleanly.
pub fn[Node] UiHostSession::set_display_mode(
  self : UiHostSession[Node],
  mode : DisplayMode,
) -> Unit {
  if self.disposed.val || self.display_mode_val == mode {
    return
  }
  let prev = self.display_mode_val
  self.display_mode_val = mode
  match (prev, mode) {
    (_, Suspended) => self.prev_frame_ts.val = None
    (_, Hidden) => {
      self.prev_frame_ts.val = None
      match self.style_driver {
        Some(sd) => (sd.clear_transient_state)()
        None => ()
      }
      match self.active_focused.val {
        Some(f) if !f.disposed => {
          f.focused = false
          f.focus_visible = false
          if f.host_view_alive {
            ignore((self.host.run_host_effect)("native_blur", Some(f.node), ""))
          }
        }
        _ => ()
      }
      self.active_focused.val = None
      self.active_pressed.val = None
      self.active_pan_owner.val = None
      self.hovered_node.val = None
      self.teardown_os_views_hidden()
      self.drain_recycle_pool()
      self.needs_resume_flush = true
      (self.host.commit)()
    }
    (Suspended, Visible) => {
      let style_dirty = match self.style_driver {
        Some(sd) => (sd.is_dirty)()
        None => false
      }
      if self.needs_resume_flush ||
        style_dirty ||
        self.root_live.descendant_style_dirty ||
        self.root_live.descendant_layout_dirty {
        self.needs_resume_flush = false
        self.flush()
      }
      if self.has_active_animations() {
        self.schedule_anim_tick()
      }
    }
    (Hidden, Visible) => {
      self.rematerialize_os_views()
      self.mark_full_style_dirty_if_styled()
      match self.layout_driver {
        Some(d) => {
          (d.mark_children_dirty)()
          (d.mark_needs_layout)()
        }
        None => ()
      }
      self.needs_resume_flush = false
      self.flush()
      if self.has_active_animations() {
        self.schedule_anim_tick()
      }
    }
    _ => ()
  }
}

///|
/// Unsubscribe device listeners, tear down all mounted & pooled OS views bottom-up,
/// reset active focus/press/pan/hover & animation state, and release the layout driver.
pub fn[Node] UiHostSession::dispose(self : UiHostSession[Node]) -> Unit {
  if self.disposed.val {
    return
  }
  self.disposed.val = true
  self.by_testid.clear()
  if self.anim_registry_pushed {
    self.anim_registry_pushed = false
    @UiHostCore.remove_active_anim_registry(self.anim_registry)
  }
  (self.anim_wakeup_unsub)()
  self.anim_registry.dispose()
  for unsub in self.device_unsubs {
    unsub()
  }
  self.device_unsubs.clear()
  match self.style_driver {
    Some(sd) => (sd.clear_dispose_state)()
    None => ()
  }
  // B-P0-09: blur and clear all active interaction pointers before teardown.
  match self.active_focused.val {
    Some(f) if !f.disposed => {
      f.focused = false
      f.focus_visible = false
      if f.host_view_alive {
        ignore((self.host.run_host_effect)("native_blur", Some(f.node), ""))
      }
    }
    _ => ()
  }
  self.active_focused.val = None
  match self.active_pressed.val {
    Some(p) => p.pressed = false
    None => ()
  }
  self.active_pressed.val = None
  self.active_pan_owner.val = None
  match self.hovered_node.val {
    Some(h) => h.hovered = false
    None => ()
  }
  self.hovered_node.val = None
  self.pending_tx_anim.val = None
  self.frame_late_gate.break_chain()
  self.window_key_val = @UiHostCore.WindowKey::invalid()
  self.frame_scheduled.val = false
  self.prev_frame_ts.val = None
  self.global_event_sink = None
  self.global_event_sinks.clear()
  for cb in self.dispose_hooks.copy() {
    cb()
  }
  self.dispose_hooks.clear()
  self.before_flush_hooks.clear()
  self.after_flush_hooks.clear()
  self.op_handlers.clear()
  self.op_prefix_handlers.clear()
  // B-P0-09: tear down all still-mounted (and detached live) nodes bottom-up so
  // zero OS views, listeners, or compositor animations leak past `dispose()`.
  fn teardown_bottom_up(live : HostNode[Node]) -> Unit {
    for child in live.children.copy() {
      teardown_bottom_up(child)
    }
    live.children.clear()
    live.parent = None
    self.flush_retiring_children(live.id)
    if live.disposed {
      return
    }
    live.disposed = true
    live.pressed = false
    live.hovered = false
    live.focused = false
    live.focus_visible = false
    live.tracked_states = 0U
    live.event_listener = None
    live.layout_listener = None
    self.nodes_by_id.remove(live.id)
    if live.host_view_alive {
      if live.kind == TextField || live.kind == SearchField {
        ignore((self.host.run_host_effect)("native_blur", Some(live.node), ""))
      }
      if live.listening {
        live.listening = false
        (self.host.set_listener)(live.node, None)
      }
      match self.host.motion {
        Some(m) => (m.cancel_node)(live.node)
        None => ()
      }
      (self.host.detach_node)(live.node)
      self.destroy_os_view(live.kind, live.node)
      live.host_view_alive = false
    }
    match self.layout_driver {
      Some(d) => (d.detach_node)(live)
      None => ()
    }
  }
  for child in self.root_live.children.copy() {
    teardown_bottom_up(child)
  }
  self.root_live.children.clear()
  self.root_live.native_child_order.clear()
  let detached : Array[HostNode[Node]] = []
  for _id, live in self.nodes_by_id {
    detached.push(live)
  }
  for live in detached {
    teardown_bottom_up(live)
  }
  self.nodes_by_id.clear()
  if !self.retiring_by_parent.is_empty() {
    let pending_retires : Array[() -> Unit] = []
    for _pid, entries in self.retiring_by_parent {
      for entry in entries {
        pending_retires.push(entry.1)
      }
    }
    self.retiring_by_parent.clear()
    for cb in pending_retires {
      cb()
    }
  }
  self.retiring_nodes.clear()
  self.drain_recycle_pool()
  match self.layout_driver {
    Some(d) => (d.dispose)()
    None => ()
  }
  match self.host_flip {
    Some(hf) => hf.clear()
    None => ()
  }
}

///|
/// Return the node ID that currently holds session focus, if any.
pub fn[Node] UiHostSession::focused_node_id(
  self : UiHostSession[Node],
) -> Int32? {
  self.active_focused.val.map(fn(live) { live.id })
}

///|
/// Return whether this session is currently styled in dark mode.
pub fn[Node] UiHostSession::is_dark_mode(self : UiHostSession[Node]) -> Bool {
  self.dark_val
}

///|
fn composite_rgba_over(
  src : @TailwindTokens.RgbaColor,
  dst : @TailwindTokens.RgbaColor,
  opacity : Double,
) -> @TailwindTokens.RgbaColor {
  let op = opacity.max(0.0).min(1.0)
  let sa = src.a().to_double() / 255.0 * op
  if sa <= 0.0 {
    return dst
  }
  if sa >= 1.0 {
    return @TailwindTokens.RgbaColor::rgba(src.r(), src.g(), src.b(), a=255)
  }
  let inv = 1.0 - sa
  let r = (src.r().to_double() * sa + dst.r().to_double() * inv)
    .round()
    .to_int()
    .max(0)
    .min(255)
  let g = (src.g().to_double() * sa + dst.g().to_double() * inv)
    .round()
    .to_int()
    .max(0)
    .min(255)
  let b = (src.b().to_double() * sa + dst.b().to_double() * inv)
    .round()
    .to_int()
    .max(0)
    .min(255)
  @TailwindTokens.RgbaColor::rgba(r, g, b, a=255)
}

///|
/// Resolve the effective `(foreground, background, chrome_mode)` colors of
/// node `id` by compositing translucent ancestor backgrounds over the root
/// canvas (`#111111` dark / `#FFFFFF` light) and compositing semi-transparent
/// text colors over that effective background.
pub fn[Node] UiHostSession::resolved_visual_colors(
  self : UiHostSession[Node],
  id : Int32,
) -> (
  @TailwindTokens.RgbaColor,
  @TailwindTokens.RgbaColor,
  @FabricStyle.ChromeMode,
)? {
  guard self.nodes_by_id.get(id) is Some(target) else { return None }
  if target.disposed {
    return None
  }
  let chain : Array[HostNode[Node]] = []
  let mut cur : HostNode[Node]? = Some(target)
  while cur is Some(node) {
    chain.push(node)
    cur = node.parent
  }
  let mut bg = if self.dark_val {
    @TailwindTokens.RgbaColor::rgba(17, 17, 17, a=255)
  } else {
    @TailwindTokens.RgbaColor::rgba(255, 255, 255, a=255)
  }
  let mut i = chain.length() - 1
  while i >= 0 {
    match chain[i].committed_visuals {
      Some(vis) =>
        bg = composite_rgba_over(vis.view.background, bg, vis.view.opacity)
      None => ()
    }
    i -= 1
  }
  let default_fg = if self.dark_val {
    @TailwindTokens.RgbaColor::rgba(245, 245, 245, a=255)
  } else {
    @TailwindTokens.RgbaColor::rgba(17, 17, 17, a=255)
  }
  let (raw_fg, opacity, chrome_mode) = match target.committed_visuals {
    // No own or inherited colour: the platform default text colour.
    Some(vis) if !vis.text.color_explicit && vis.text.color.a() == 0 =>
      (default_fg, vis.view.opacity, vis.chrome_mode)
    Some(vis) => (vis.text.color, vis.view.opacity, vis.chrome_mode)
    None => (default_fg, 1.0, @FabricStyle.ChromeMode::Styled)
  }
  let fg = composite_rgba_over(raw_fg, bg, opacity)
  Some((fg, bg, chrome_mode))
}

///|
/// Return `node_id`'s live root-space presentation frame (combining
/// `HostMotionOps::presentation_frame` with ancestor layout origins when present).
pub fn[Node] UiHostSession::presentation_frame_of(
  self : UiHostSession[Node],
  node_id : Int32,
) -> @Taffy.Rect? {
  guard self.nodes_by_id.get(node_id) is Some(live) else { return None }
  if live.disposed || !live.host_view_alive {
    return None
  }
  let local_rect = match self.host.motion {
    Some(m) =>
      match (m.presentation_frame)(live.node) {
        Some(r) => Some(r)
        None => live.last_frame
      }
    None => live.last_frame
  }
  match (self.layout_driver, local_rect) {
    (Some(_), Some(r)) => {
      let (ax, ay) = parent_screen_origin(live)
      Some(@Taffy.Rect::new(x=r.x + ax, y=r.y + ay, w=r.w, h=r.h))
    }
    (_, rect) => rect
  }
}

///|
/// Cancel all active compositor animations on `node_id`, if a `HostMotionOps`
/// backend is attached.
pub fn[Node] UiHostSession::cancel_motion_of(
  self : UiHostSession[Node],
  node_id : Int32,
) -> Unit {
  guard !self.disposed.val else { return }
  guard self.nodes_by_id.get(node_id) is Some(live) else { return }
  if live.disposed || !live.host_view_alive {
    return
  }
  match self.host.motion {
    Some(m) => (m.cancel_node)(live.node)
    None => ()
  }
}

///|
/// Forward an imperative frame transition (`from_rect -> to_rect`) directly
/// through the attached `opraying/motion` compositor (`HostMotionOps::animate_frame`).
/// Returns `false` when `reduce_motion` is active or no compositor is attached.
pub fn[Node] UiHostSession::animate_frame_imperative(
  self : UiHostSession[Node],
  node_id : Int32,
  from_rect : @Taffy.Rect,
  to_rect : @Taffy.Rect,
  transition : @UiHostCore.AnimTransition,
) -> Bool {
  if self.disposed.val || self.reduce_motion_val {
    return false
  }
  guard self.nodes_by_id.get(node_id) is Some(live) else { return false }
  if live.disposed || !live.host_view_alive {
    return false
  }
  match self.host.motion {
    Some(m) => {
      (m.animate_frame)(live.node, from_rect, to_rect, transition)
      true
    }
    None => false
  }
}

///|
/// Recover the typed live platform surface backing this `UiHostSession`, if
/// registered with `slot` on `HostOps::make(surface=slot.pack(surface))`.
pub fn[Node, S] UiHostSession::host_surface(
  self : UiHostSession[Node],
  slot : @UiHostCore.SurfaceSlot[S],
) -> S? {
  if self.disposed.val {
    return None
  }
  self.host.host_surface(slot)
}

///|
/// Return a `ViewSessionContext[Node]` view onto this session so custom view
/// plugins (`PluginSpec.FeaturePlugin`, `GpuViews::install`) can attach without
/// depending on `UiHost`.
pub fn[Node] UiHostSession::view_context(
  self : UiHostSession[Node],
) -> @UiHostCore.ViewSessionContext[Node] {
  @UiHostCore.ViewSessionContext::new(
    define_view=fn(name, spec) { self.define_view(name, spec) },
    register_op_namespace=fn(prefix, handler) {
      self.register_op_namespace(prefix, handler)
    },
    add_after_flush_hook=fn(hook) { self.add_after_flush_hook(hook) },
    add_dispose_hook=fn(hook) { self.add_dispose_hook(hook) },
    has_native_view=fn(name) { self.has_native_view(name) },
    surface?=self.host.surface,
  )
}
