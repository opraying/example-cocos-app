///|
/// Minimal 14-method platform driver trait (`ToolkitDriver`) and shared HIG / Material
/// native widget measurement fallback (`default_measure_native_widget`).

///|
/// Minimal 14-method platform driver contract (plus optional defaulted helpers).
/// Every `opraying/{objc2,jni,win32,linux,js}` backend implements ONLY this
/// thin surface (~300-600 LOC); all scroll inertia, virtual list recycling,
/// nav transitions, overlay focus-trap/z-order, keymap routing, element
/// state machines, and AX diffing live in platform-neutral `FabricCoordinator`.
pub(open) trait ToolkitDriver {
  fn platform_kind(Self) -> PlatformKind
  fn create_node(Self, id : Int32, kind : ViewKind) -> Unit
  fn mount_node(Self, parent : Int32, child : Int32, before : Int32) -> Unit
  fn unmount_node(Self, id : Int32, destroy : Bool) -> Unit
  fn recycle_node(Self, id : Int32, kind : ViewKind) -> Bool = _
  fn reuse_recycled_node(Self, id : Int32, kind : ViewKind) -> Bool = _
  fn patch_node_props(Self, id : Int32, patch : ViewPropsPatch) -> Unit
  fn apply_layout_and_transform(
    Self,
    id : Int32,
    frame : Rect,
    transform : Transform2D,
    opacity : Double,
  ) -> Unit
  fn measure_text(
    Self,
    text : String,
    font_size : Double,
    font_weight : Int32,
    max_width : Double,
  ) -> (Double, Double)
  fn measure_text_baseline(
    Self,
    text : String,
    font_size : Double,
    font_weight : Int32,
    max_width : Double,
  ) -> Double = _
  fn measure_text_batch(Self, items : Array[TextMeasureItem]) -> Array[
    (Double, Double),
  ] = _
  fn schedule_text_measure_async(
    Self,
    epoch : UInt64,
    items : Array[TextMeasureItem],
    on_complete : (UInt64, Array[(Double, Double)]) -> Unit,
  ) -> Bool = _
  fn measure_native_widget(
    Self,
    kind : Int32,
    text : String,
    options : Array[String],
    control_size : Int32,
    max_width : Double,
  ) -> (Double, Double) = _
  fn viewport_metrics(Self) -> (Double, Double, Double)
  fn set_scroll_state(
    Self,
    id : Int32,
    offset_x : Double,
    offset_y : Double,
    zoom : Double,
    content_w : Double,
    content_h : Double,
    indicator_alpha : Double,
    indicator_visible : Bool,
  ) -> Unit
  fn apply_nav_layer(Self, op : NavLayerOp) -> Unit
  fn present_overlay(Self, op : OverlayPresentation) -> Unit
  fn configure_input_and_focus(
    Self,
    focus_id : Int32,
    focus_scope : Int32,
    keymap_active_count : Int32,
  ) -> Unit
  fn sync_ax_node(Self, id : Int32, patch : AxNodePatch) -> Unit
  fn request_display_frame(Self, active : Bool, now_ms : Double) -> Unit
  fn supports_compositor_motion(Self) -> Bool = _
  fn animate_node_frame(
    Self,
    id : Int32,
    from : Rect,
    to : Rect,
    curve : MotionCurveSpec,
  ) -> Bool = _
  fn animate_node_visuals(
    Self,
    id : Int32,
    from : @FabricStyle.NodeVisuals,
    to : @FabricStyle.NodeVisuals,
    patch : @FabricStyle.VisualPatch,
    curve : MotionCurveSpec,
  ) -> Bool = _
  fn animate_node_presence_enter(
    Self,
    id : Int32,
    effect : MotionPresenceEffect,
    curve : MotionCurveSpec,
  ) -> Bool = _
  fn retire_node_with_motion(
    Self,
    id : Int32,
    effect : MotionPresenceEffect,
    curve : MotionCurveSpec,
    finalize : () -> Unit,
  ) -> Bool = _
  fn node_presentation_frame(Self, id : Int32) -> Rect? = _
  fn cancel_node_motion(Self, id : Int32) -> Unit = _
}

///|
impl ToolkitDriver with fn measure_text_batch(self, items) {
  let out : Array[(Double, Double)] = Array(capacity=items.length())
  for item in items {
    out.push(
      self.measure_text(
        item.text,
        item.font_size,
        item.font_weight,
        item.max_width,
      ),
    )
  }
  out
}

///|
impl ToolkitDriver with fn measure_text_baseline(
  _self,
  _text,
  _font_size,
  _font_weight,
  _max_width,
) {
  0.0
}

///|
/// HIG / Material intrinsic leaf measurement fallback for standalone OS-native
/// controls (`NATIVE_WIDGET_*`, `control_size`: 0=Regular, 1=Small, 2=Mini, 3=Large).
pub fn default_measure_native_widget(
  platform : PlatformKind,
  kind : Int32,
  text : String,
  options : Array[String],
  control_size : Int32,
  max_width : Double,
) -> (Double, Double) {
  if kind == 10 {
    let raw_w = 220.0
    let w = if max_width > 0.0 && raw_w > max_width { max_width } else { raw_w }
    return (w.ceil(), 72.0)
  }
  let sys_kind : @FabricStyle.SystemWidgetKind = match kind {
    1 => Switch
    2 => Button(Push)
    3 => Slider
    4 => Checkbox
    5 | 8 | 9 => SearchField
    6 => PopUp
    7 => Radio
    11 => Segmented
    12 => Stepper
    13 => Progress
    14 => DatePicker
    15 => ColorWell
    _ => return (0.0, 0.0)
  }
  let sys_platform : @FabricStyle.SystemPlatform = match platform {
    MacOS => MacOS
    IOS => IOS
    Android => Android
    Linux => Linux
    Windows => Windows
    Web => Web
  }
  let sys_size : @FabricStyle.ControlSize = match control_size {
    1 => Small
    2 => Mini
    3 => Large
    _ => Regular
  }
  let sz = @FabricStyle.measure_system_control(
    sys_platform,
    sys_kind,
    control_size=sys_size,
    text~,
    options=options[:],
    max_width~,
  )
  (sz.width, sz.height)
}

///|
impl ToolkitDriver with fn measure_native_widget(
  self,
  kind,
  text,
  options,
  control_size,
  max_width,
) {
  default_measure_native_widget(
    self.platform_kind(),
    kind,
    text,
    options,
    control_size,
    max_width,
  )
}

///|
impl ToolkitDriver with fn schedule_text_measure_async(
  _self,
  _epoch,
  _items,
  _on_complete,
) {
  false
}

///|
impl ToolkitDriver with fn recycle_node(_self, _id, _kind) {
  false
}

///|
impl ToolkitDriver with fn reuse_recycled_node(_self, _id, _kind) {
  false
}

///|
impl ToolkitDriver with fn supports_compositor_motion(_self) {
  false
}

///|
impl ToolkitDriver with fn animate_node_frame(_self, _id, _from, _to, _curve) {
  false
}

///|
impl ToolkitDriver with fn animate_node_visuals(
  _self,
  _id,
  _from,
  _to,
  _patch,
  _curve,
) {
  false
}

///|
impl ToolkitDriver with fn animate_node_presence_enter(
  _self,
  _id,
  _effect,
  _curve,
) {
  false
}

///|
impl ToolkitDriver with fn retire_node_with_motion(
  _self,
  _id,
  _effect,
  _curve,
  _finalize,
) {
  false
}

///|
impl ToolkitDriver with fn node_presentation_frame(_self, _id) {
  None
}

///|
impl ToolkitDriver with fn cancel_node_motion(_self, _id) {
  ()
}
