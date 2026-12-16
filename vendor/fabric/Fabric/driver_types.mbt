///|
/// Platform-neutral driver data types (`ToolkitDriver` surface, `ViewPropsPatch`,
/// navigation/overlay/accessibility commands, and semantic `GuestEvent`s).

///|
pub using @FabricStyle {
  type PointerEventsMode,
  type TouchActionSpec,
  type CursorMode,
  type UserSelectMode,
  type ScrollBehaviorMode,
  type ScrollSnapAxis,
  type ScrollSnapStrictness,
  type ScrollSnapAlign,
  type ScrollSnapStop,
  type OverscrollMode,
  type ScrollStyleSpec,
}

///|
/// Clamp a floating-point opacity value into `[0.0, 1.0]` (treating `NaN` as `1.0`).
pub fn clamp_opacity(opacity : Double) -> Double {
  if opacity.is_nan() {
    1.0
  } else if opacity < 0.0 {
    0.0
  } else if opacity > 1.0 {
    1.0
  } else {
    opacity
  }
}

///|
/// Platform classification used by `FabricCoordinator` for modifier normalization
/// (`Primary` = Cmd on Apple, Ctrl elsewhere) and desktop/touch overlay rules.
#derive(Eq, @debug.Debug)
pub(all) enum PlatformKind {
  MacOS
  IOS
  Android
  Linux
  Windows
  Web
}

///|
/// Return `true` on Apple platforms (`MacOS` or `IOS`).
pub fn PlatformKind::is_apple(self : PlatformKind) -> Bool {
  match self {
    MacOS | IOS => true
    _ => false
  }
}

///|
/// Return `true` on desktop/web pointer platforms (`MacOS`, `Linux`, `Windows`, `Web`).
pub fn PlatformKind::is_desktop(self : PlatformKind) -> Bool {
  match self {
    MacOS | Linux | Windows | Web => true
    IOS | Android => false
  }
}

///|
/// Core node kinds mounted on any platform toolkit driver.
#derive(Eq, @debug.Debug)
pub(all) enum ViewKind {
  View
  Text
  Image
  Scroll
  List
  Input
  Stack
  Screen
  Modal
  Canvas
  GpuSurface
  Svg
  WebView
  Video
}

///|
/// Mutable 2D layout rectangle `(x, y, w, h)` in logical points.
#derive(Eq, @debug.Debug)
pub(all) struct Rect {
  mut x : Double
  mut y : Double
  mut w : Double
  mut h : Double
}

///|
/// Construct a `Rect` with optional logical point coordinates.
pub fn Rect::new(
  x~ : Double = 0.0,
  y~ : Double = 0.0,
  w~ : Double = 0.0,
  h~ : Double = 0.0,
) -> Rect {
  { x, y, w, h, }
}

///|
/// Return the zero rectangle `(0, 0, 0, 0)`.
pub fn Rect::zero() -> Rect {
  { x: 0.0, y: 0.0, w: 0.0, h: 0.0, }
}

///|
/// 2D affine transform `(tx, ty, sx, sy, rotate_deg)` applied to a driver view.
#derive(Eq, @debug.Debug)
pub(all) struct Transform2D {
  tx : Double
  ty : Double
  sx : Double
  sy : Double
  rotate_deg : Double
}

///|
/// Return the identity `Transform2D`.
pub fn Transform2D::identity() -> Transform2D {
  { tx: 0.0, ty: 0.0, sx: 1.0, sy: 1.0, rotate_deg: 0.0, }
}

///|
/// Return a pure translation `Transform2D`.
pub fn Transform2D::translate(tx : Double, ty : Double) -> Transform2D {
  { tx, ty, sx: 1.0, sy: 1.0, rotate_deg: 0.0, }
}

///|
/// Return a pure scale `Transform2D`.
pub fn Transform2D::scale(sx : Double, sy : Double) -> Transform2D {
  { tx: 0.0, ty: 0.0, sx, sy, rotate_deg: 0.0, }
}

///|
/// Normalized `[0.0, 1.0]` RGBA color passed to `ToolkitDriver`.
#derive(Eq, @debug.Debug)
pub(all) struct ColorRGBA {
  r : Double
  g : Double
  b : Double
  a : Double
}

///|
/// Batched text measurement query passed to `ToolkitDriver::measure_text_batch`.
#derive(Eq, @debug.Debug)
pub(all) struct TextMeasureItem {
  text : String
  font_size : Double
  font_weight : Int32
  max_width : Double
}

///|
/// Rich inline text span inside a nested `<Text>` subtree.
#derive(Eq, @debug.Debug)
pub(all) struct TextSpanPatch {
  text : String
  text_color : ColorRGBA?
  font_size : Double?
  font_weight : Int32?
  font_family : String?
  italic : Bool?
  letter_spacing : Double?
  text_decoration : Int32?
}

///|
/// Coalesced node property/content patch applied through `ToolkitDriver::patch_node_props`.
#derive(Eq, @debug.Debug)
pub(all) struct ViewPropsPatch {
  text : String?
  text_spans : Array[TextSpanPatch]?
  text_color : ColorRGBA?
  font_size : Double?
  font_weight : Int32?
  line_height : Double?
  text_align : Int32?
  max_lines : Int32?
  background : ColorRGBA?
  border_width : Double?
  border_color : ColorRGBA?
  corner_radius : Double?
  hidden : Bool?
  clips : Bool?
  pointer_events : PointerEventsMode?
  user_select : UserSelectMode?
  scroll : ScrollStyleSpec?
  touch_action : TouchActionSpec?
  focusable : Int32?
  focused_visual : Bool?
  image_uri : String?
  svg_uri : String?
  input_placeholder : String?
  input_value : String?
  input_editable : Bool?
  input_secure : Bool?
  input_multiline : Bool?
  input_selection : (Int32, Int32)?
  canvas_rgba : (Int32, Int32, Bytes)?
  canvas_draw_batch : (Int32, Int32, Bytes)?
  border_widths : (Double, Double, Double, Double)?
  border_colors : (ColorRGBA, ColorRGBA, ColorRGBA, ColorRGBA)?
  border_style : Int32?
  corner_radii : (Double, Double, Double, Double)?
  corner_continuous : Bool?
  shadow : (Double, Double, Double, Double, ColorRGBA, Bool)?
  ring : (Double, Double, ColorRGBA, ColorRGBA, Bool)?
  gradient : (Int32, Int32, ColorRGBA, ColorRGBA?, Double, ColorRGBA)?
  backdrop_blur : Double?
  cursor : Int32?
  font_family : String?
  italic : Bool?
  letter_spacing : Double?
  text_decoration : Int32?
  placeholder_color : ColorRGBA?
  appearance_dark : Bool?
  native_kind : Int32?
  native_value : Double?
  native_min : Double?
  native_max : Double?
  native_options : Array[String]?
  native_date_mode : Int32?
  native_bezel : Int32?
  native_control_size : Int32?
  native_tint : ColorRGBA?
}

///|
priv struct FabricSingletons {
  mut empty_view_props_patch : ViewPropsPatch?
  mut zero_rect : Rect?
  mut identity_transform : Transform2D?
}

///|
let fabric_singletons : FabricSingletons = {
  empty_view_props_patch: None,
  zero_rect: None,
  identity_transform: None,
}

///|
fn get_default_zero_rect() -> Rect {
  match fabric_singletons.zero_rect {
    Some(r) => r
    None => {
      let r = Rect::zero()
      fabric_singletons.zero_rect = Some(r)
      r
    }
  }
}

///|
fn get_default_identity_transform() -> Transform2D {
  match fabric_singletons.identity_transform {
    Some(t) => t
    None => {
      let t = Transform2D::identity()
      fabric_singletons.identity_transform = Some(t)
      t
    }
  }
}

///|
fn get_empty_view_props_patch() -> ViewPropsPatch {
  match fabric_singletons.empty_view_props_patch {
    Some(p) => p
    None => {
      let p : ViewPropsPatch = {
        text: None,
        text_spans: None,
        text_color: None,
        font_size: None,
        font_weight: None,
        line_height: None,
        text_align: None,
        max_lines: None,
        background: None,
        border_width: None,
        border_color: None,
        corner_radius: None,
        hidden: None,
        clips: None,
        pointer_events: None,
        user_select: None,
        scroll: None,
        touch_action: None,
        focusable: None,
        focused_visual: None,
        image_uri: None,
        svg_uri: None,
        input_placeholder: None,
        input_value: None,
        input_editable: None,
        input_secure: None,
        input_multiline: None,
        input_selection: None,
        canvas_rgba: None,
        canvas_draw_batch: None,
        border_widths: None,
        border_colors: None,
        border_style: None,
        corner_radii: None,
        corner_continuous: None,
        shadow: None,
        ring: None,
        gradient: None,
        backdrop_blur: None,
        cursor: None,
        font_family: None,
        italic: None,
        letter_spacing: None,
        text_decoration: None,
        placeholder_color: None,
        appearance_dark: None,
        native_kind: None,
        native_value: None,
        native_min: None,
        native_max: None,
        native_options: None,
        native_date_mode: None,
        native_bezel: None,
        native_control_size: None,
        native_tint: None,
      }
      fabric_singletons.empty_view_props_patch = Some(p)
      p
    }
  }
}

///|
/// Return an empty `ViewPropsPatch` with every field set to `None`.
pub fn ViewPropsPatch::empty() -> ViewPropsPatch {
  get_empty_view_props_patch()
}

///|
fn[T] patch_pick(next : T?, prev : T?) -> T? {
  match next {
    Some(_) => next
    None => prev
  }
}

///|
/// Merge `next` on top of `self`, preferring any `Some(_)` field from `next`.
pub fn ViewPropsPatch::merge(
  self : ViewPropsPatch,
  next : ViewPropsPatch,
) -> ViewPropsPatch {
  {
    text: patch_pick(next.text, self.text),
    text_spans: patch_pick(next.text_spans, self.text_spans),
    text_color: patch_pick(next.text_color, self.text_color),
    font_size: patch_pick(next.font_size, self.font_size),
    font_weight: patch_pick(next.font_weight, self.font_weight),
    line_height: patch_pick(next.line_height, self.line_height),
    text_align: patch_pick(next.text_align, self.text_align),
    max_lines: patch_pick(next.max_lines, self.max_lines),
    background: patch_pick(next.background, self.background),
    border_width: patch_pick(next.border_width, self.border_width),
    border_color: patch_pick(next.border_color, self.border_color),
    corner_radius: patch_pick(next.corner_radius, self.corner_radius),
    hidden: patch_pick(next.hidden, self.hidden),
    clips: patch_pick(next.clips, self.clips),
    pointer_events: patch_pick(next.pointer_events, self.pointer_events),
    user_select: patch_pick(next.user_select, self.user_select),
    scroll: patch_pick(next.scroll, self.scroll),
    touch_action: patch_pick(next.touch_action, self.touch_action),
    focusable: patch_pick(next.focusable, self.focusable),
    focused_visual: patch_pick(next.focused_visual, self.focused_visual),
    image_uri: patch_pick(next.image_uri, self.image_uri),
    svg_uri: patch_pick(next.svg_uri, self.svg_uri),
    input_placeholder: patch_pick(
      next.input_placeholder,
      self.input_placeholder,
    ),
    input_value: patch_pick(next.input_value, self.input_value),
    input_editable: patch_pick(next.input_editable, self.input_editable),
    input_secure: patch_pick(next.input_secure, self.input_secure),
    input_multiline: patch_pick(next.input_multiline, self.input_multiline),
    input_selection: patch_pick(next.input_selection, self.input_selection),
    canvas_rgba: patch_pick(next.canvas_rgba, self.canvas_rgba),
    canvas_draw_batch: patch_pick(
      next.canvas_draw_batch,
      self.canvas_draw_batch,
    ),
    border_widths: patch_pick(next.border_widths, self.border_widths),
    border_colors: patch_pick(next.border_colors, self.border_colors),
    border_style: patch_pick(next.border_style, self.border_style),
    corner_radii: patch_pick(next.corner_radii, self.corner_radii),
    corner_continuous: patch_pick(
      next.corner_continuous,
      self.corner_continuous,
    ),
    shadow: patch_pick(next.shadow, self.shadow),
    ring: patch_pick(next.ring, self.ring),
    gradient: patch_pick(next.gradient, self.gradient),
    backdrop_blur: patch_pick(next.backdrop_blur, self.backdrop_blur),
    cursor: patch_pick(next.cursor, self.cursor),
    font_family: patch_pick(next.font_family, self.font_family),
    italic: patch_pick(next.italic, self.italic),
    letter_spacing: patch_pick(next.letter_spacing, self.letter_spacing),
    text_decoration: patch_pick(next.text_decoration, self.text_decoration),
    placeholder_color: patch_pick(
      next.placeholder_color,
      self.placeholder_color,
    ),
    appearance_dark: patch_pick(next.appearance_dark, self.appearance_dark),
    native_kind: patch_pick(next.native_kind, self.native_kind),
    native_value: patch_pick(next.native_value, self.native_value),
    native_min: patch_pick(next.native_min, self.native_min),
    native_max: patch_pick(next.native_max, self.native_max),
    native_options: patch_pick(next.native_options, self.native_options),
    native_date_mode: patch_pick(next.native_date_mode, self.native_date_mode),
    native_bezel: patch_pick(next.native_bezel, self.native_bezel),
    native_control_size: patch_pick(
      next.native_control_size,
      self.native_control_size,
    ),
    native_tint: patch_pick(next.native_tint, self.native_tint),
  }
}

///|
/// Navigation layer & snapshot commands issued by `NavAndOverlayController`.
#derive(Eq, @debug.Debug)
pub(all) enum NavLayerOp {
  SetScreenShown(id~ : Int32, shown~ : Bool)
  SettleStack(stack~ : Int32, top_screen~ : Int32)
  CaptureSnapshot(snapshot_id~ : Int32, source_id~ : Int32, host_id~ : Int32)
  PlaceSnapshot(
    snapshot_id~ : Int32,
    tx~ : Double,
    ty~ : Double,
    opacity~ : Double,
  )
  DropSnapshot(snapshot_id~ : Int32)
  SetZOrder(id~ : Int32, z_index~ : Int32)
}

///|
/// Overlay presentation kind for z-ordering and focus-trapping rules.
#derive(Eq, @debug.Debug)
pub(all) enum OverlayKind {
  Modal
  Sheet
  Popover
  Menu
  Tooltip
  Alert
}

///|
/// Reason an overlay opened or closed.
#derive(Eq, @debug.Debug)
pub(all) enum OpenChangeReason {
  Cancel
  PressOutside
  Backdrop
  Programmatic
  HoverDelay
}

///|
/// Overlay lifecycle and positioning commands issued to `ToolkitDriver::present_overlay`.
#derive(Eq, @debug.Debug)
pub(all) enum OverlayPresentation {
  Present(
    id~ : Int32,
    kind~ : OverlayKind,
    z_order~ : Int32,
    backdrop_id~ : Int32,
  )
  Place(id~ : Int32, rect~ : Rect)
  Dismiss(id~ : Int32)
}

///|
/// Semantic accessibility role synchronized to OS screen readers.
#derive(Eq, @debug.Debug)
pub(all) enum AxRole {
  AxNone
  AxView
  AxText
  AxHeader
  AxImage
  AxButton
  AxCheckbox
  AxSwitch
  AxRadio
  AxSlider
  AxProgressBar
  AxTextField
  AxMenu
  AxMenuItem
  AxDialog
  AxAlertDialog
  AxTooltip
  AxList
  AxOption
  AxTreeItem
  AxTab
  AxGroup
}

///|
/// Custom accessibility action registered on a node.
#derive(Eq, @debug.Debug)
pub(all) struct AxActionSpec {
  name : String
  label : String
}

///|
/// Accessibility value reported by `AxNodePatch`.
#derive(Eq, @debug.Debug)
pub(all) enum AxValue {
  AxNoValue
  AxTextValue(String)
  AxNumberValue(Double)
  AxRangeValue(now~ : Double, min~ : Double?, max~ : Double?)
}

///|
/// Spoken accessibility notification emitted on subsequent property changes.
#derive(Eq, @debug.Debug)
pub(all) enum AxChangeKind {
  AxValueChanged
  AxSelectedChanged
  AxExpandedChanged
  AxCollapsedChanged
}

///|
/// Minimal diffed accessibility patch passed to `ToolkitDriver::sync_ax_node`.
#derive(Eq, @debug.Debug)
pub(all) struct AxNodePatch {
  element_on : Bool
  role : AxRole
  label : String
  hint : String
  identifier : String
  disabled : Bool
  selected : Bool
  expanded : Int32
  busy : Bool
  checked : Int32
  pressed : Int32
  current : Int32
  value : AxValue
  level : Int32
  live_region : Int32
  focusable : Int32
  hidden : Bool
  actions : Array[AxActionSpec]
  changes : Array[AxChangeKind]
}

///|
/// Guest-facing semantic events emitted by `FabricCoordinator` during `step_display_frame`.
#derive(Eq, @debug.Debug)
pub(all) enum GuestEvent {
  ScrollOffset(id~ : Int32, x~ : Double, y~ : Double)
  ScrollDragStart(id~ : Int32, x~ : Double, y~ : Double)
  ScrollDragEnd(id~ : Int32, x~ : Double, y~ : Double)
  ScrollMomentumStart(id~ : Int32, x~ : Double, y~ : Double)
  ScrollMomentumEnd(id~ : Int32, x~ : Double, y~ : Double)
  ScrollEnd(id~ : Int32, x~ : Double, y~ : Double)
  ListBinds(list_id~ : Int32, pairs~ : Array[(Int32, Int32)])
  ListLoadMore(list_id~ : Int32, at_start~ : Bool)
  NavShow(id~ : Int32)
  NavDismiss(id~ : Int32)
  NavRequestClose(stack_id~ : Int32)
  NavAppBackPress
  OverlayOpenChange(id~ : Int32, open~ : Bool, reason~ : OpenChangeReason)
  KeyCommand(owner_id~ : Int32, binding_id~ : UInt32)
  ComponentEvent(
    root_id~ : Int32,
    name~ : String,
    checked~ : Bool?,
    number~ : Double?,
    string_val~ : String?,
  )
  FocusChanged(id~ : Int32, focused~ : Bool)
  AxAnnouncement(text~ : String, live_region~ : Int32)
  AxActionEvent(id~ : Int32, name~ : String)
  InputTextEvent(id~ : Int32, text~ : String, edit_count~ : Int32)
  InputSelectionEvent(id~ : Int32, start~ : Int32, end~ : Int32)
  InputSubmitEvent(id~ : Int32, text~ : String)
  NativeWidgetEvent(id~ : Int32, kind~ : Int32, value~ : Double, text~ : String)
}
