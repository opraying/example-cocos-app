///|
/// Pure-MoonBit Windows 11 WinUI 3 Fluent 2 native host surface for
/// `opraying/ui-native`. Uses WinUI 3 `Canvas` + `Border` containers driven by
/// Taffy absolute frames and native Fluent 2 controls (`Button`, `CheckBox`,
/// `ToggleSwitch`, `TextBox`, `Slider`, `ProgressBar`, `TextBlock`, `ScrollViewer`).

///|
extern "C" fn c_scb_set_color(
  scb_raw : UInt64,
  a : Byte,
  r : Byte,
  g : Byte,
  b : Byte,
) -> Unit = "uin_winui3_scb_set_color"

///|
extern "C" fn c_tb_set_fw(tb_raw : UInt64, weight : UInt16) -> Unit = "uin_winui3_textblock_set_font_weight"

///|
extern "C" fn c_set_event_dispatch(f : FuncRef[(Int32) -> Unit]) -> Unit = "uin_winui3_set_event_dispatch"

///|
extern "C" fn c_set_frame_dispatch(f : FuncRef[(Double) -> Unit]) -> Unit = "uin_winui3_set_frame_dispatch"

///|
extern "C" fn c_request_frame() -> Unit = "uin_winui3_request_frame"

///|
extern "C" fn c_subscribe_event(
  iface_raw : UInt64,
  add_slot : Int32,
  cb_id : Int32,
) -> Int64 = "uin_winui3_subscribe_event"

///|
extern "C" fn c_subscribe_event_args(
  iface_raw : UInt64,
  add_slot : Int32,
  cb_id : Int32,
  arg_kind : Int32,
  arg_slot : Int32,
) -> Int64 = "uin_winui3_subscribe_event_args"

///|
extern "C" fn c_last_event_i32() -> Int32 = "uin_winui3_last_event_i32"

///|
extern "C" fn c_last_event_width() -> Double = "uin_winui3_last_event_width"

///|
extern "C" fn c_last_event_height() -> Double = "uin_winui3_last_event_height"

///|
/// `c_subscribe_event_args` getter kinds (see `winui3_brush.c`).
const WINUI3_ARG_I32 : Int32 = 1

///|
const WINUI3_ARG_SIZE : Int32 = 2

///|
/// `Microsoft.UI.Xaml.IWindow` event vtable slots (WinMD order; the binding
/// skips these `add_*` methods because it cannot marshal
/// `EventRegistrationToken`).
const WINUI3_IWINDOW_ADD_ACTIVATED : Int32 = 18

///|
const WINUI3_IWINDOW_ADD_SIZE_CHANGED : Int32 = 22

///|
const WINUI3_IWINDOW_ADD_VISIBILITY_CHANGED : Int32 = 24

///|
/// `IWindowActivatedEventArgs::get_WindowActivationState`,
/// `IWindowSizeChangedEventArgs::get_Size`, and
/// `IWindowVisibilityChangedEventArgs::get_Visible` all sit at slot 8
/// (after `get_Handled` / `put_Handled`).
const WINUI3_WINDOW_EVENT_ARGS_SLOT : Int32 = 8

///|
let event_callbacks : Map[Int32, () -> Unit] = Map([])

///|
let next_event_cb_id : Ref[Int32] = { val: 1, }

///|
let event_dispatch_installed : Ref[Bool] = { val: false, }

///|
let pending_frame_callbacks : Array[(Double) -> Unit] = []

///|
let frame_dispatch_installed : Ref[Bool] = { val: false, }

///|
fn dispatch_winui3_frame(now_ms : Double) -> Unit {
  if pending_frame_callbacks.is_empty() {
    return
  }
  let batch = pending_frame_callbacks.copy()
  pending_frame_callbacks.clear()
  for cb in batch {
    cb(now_ms)
  }
}

///|
fn schedule_winui3_frame(cb : (Double) -> Unit) -> Unit {
  if !frame_dispatch_installed.val {
    frame_dispatch_installed.val = true
    c_set_frame_dispatch(fn(now_ms) { dispatch_winui3_frame(now_ms) })
  }
  pending_frame_callbacks.push(cb)
  c_request_frame()
}

///|
fn dispatch_winui3_event(cb_id : Int32) -> Unit {
  match event_callbacks.get(cb_id) {
    Some(cb) => cb()
    None => ()
  }
}

///|
fn ensure_event_dispatch() -> Unit {
  if !event_dispatch_installed.val {
    event_dispatch_installed.val = true
    c_set_event_dispatch(fn(id) { dispatch_winui3_event(id) })
  }
}

///|
fn register_event_cb(cb : () -> Unit) -> Int32 {
  ensure_event_dispatch()
  let id = next_event_cb_id.val
  next_event_cb_id.val = id + 1
  event_callbacks[id] = cb
  id
}

///|
priv enum WinUI3Widget {
  WContainer(@Microsoft_UI_Xaml_Controls.IBorder, @Win32Runtime.ComPtr) // outer Border, inner Canvas children IVector
  WScroll(
    @Microsoft_UI_Xaml_Controls.IBorder,
    @Microsoft_UI_Xaml.IFrameworkElement,
    @Win32Runtime.ComPtr,
    @Microsoft_UI_Xaml_Controls.IScrollViewer,
  ) // outer Border, inner Canvas IFrameworkElement, children IVector, ScrollViewer
  WDivider(@Microsoft_UI_Xaml_Controls.IBorder)
  WLabel(
    @Microsoft_UI_Xaml_Controls.ITextBlock,
    @Microsoft_UI_Xaml_Controls.IBorder,
  ) // TextBlock inside an outer Border (styled background / border)
  WIcon(@Microsoft_UI_Xaml_Controls.ITextBlock)
  WButton(
    @Microsoft_UI_Xaml_Controls.IControl,
    @Microsoft_UI_Xaml_Controls.IContentControl,
  )
  WMenuButton(
    @Microsoft_UI_Xaml_Controls.IControl,
    @Microsoft_UI_Xaml_Controls.IContentControl,
    @Microsoft_UI_Xaml_Controls.IButton,
  )
  WSegmented(
    @Microsoft_UI_Xaml_Controls.IBorder,
    @Win32Runtime.ComPtr,
    Array[(String, @Win32Runtime.ComPtr)],
  )
  WCheckbox(
    @Microsoft_UI_Xaml_Controls.IContentControl,
    @Microsoft_UI_Xaml_Controls_Primitives.IToggleButton,
  )
  WSwitch(@Microsoft_UI_Xaml_Controls.IToggleSwitch)
  WTextBox(
    @Microsoft_UI_Xaml_Controls.IBorder,
    @Microsoft_UI_Xaml_Controls.ITextBox,
  ) // outer Border hosting the TextBox, or a PasswordBox while `__secure`
  WSlider(@Microsoft_UI_Xaml_Controls_Primitives.IRangeBase)
  WProgress(@Microsoft_UI_Xaml_Controls_Primitives.IRangeBase)
  WEmpty(@Microsoft_UI_Xaml_Controls.IBorder)
  WImage(
    @Microsoft_UI_Xaml_Controls.IBorder,
    @Win32Runtime.ComPtr,
    @Microsoft_UI_Xaml_Controls.ITextBlock,
  ) // outer Border hosting the XAML Image (bitmap sources) or a Segoe glyph TextBlock (Symbol)
  WNative(@Win32Runtime.ComPtr) // native system view control (outer element)
}

///|
priv struct WinUI3Node {
  kind : @UiHostCore.NativeKind
  outer : @Microsoft_UI_Xaml.IUIElement
  outer_fe : @Microsoft_UI_Xaml.IFrameworkElement
  widget : WinUI3Widget
  mut parent_id : Int32?
  children : Array[Int32]
  mut text : String
  mut title : String
  mut symbol : String
  mut selected : String
  mut items : Array[(String, String)]
  mut font_size : Double
  mut font_weight : Int32
  multiline : Bool
  mut vertical : Bool
  mut popover_open : Bool
  mut leaf_pad_w : Double
  mut leaf_pad_h : Double
  mut surface_tok : @UiHostCore.SurfaceToken?
  mut border_on : Bool
  mut corner_radius : Double?
  mut styled_radii : (Double, Double, Double, Double)?
  mut frame_x : Double
  mut frame_y : Double
  mut frame_w : Double
  mut frame_h : Double
  mut has_frame : Bool
  mut color_tok : @UiHostCore.ColorToken?
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  mut suppress_echo : Bool
  event_cb_ids : Array[Int32]
  // `apply_visuals` (`Styled`) paint, kept so theme refreshes do not wipe it.
  mut visual_bg : @TailwindTokens.RgbaColor?
  mut visual_fg : @TailwindTokens.RgbaColor?
  mut visual_border : WinUI3BorderPaint?
  mut placeholder : String
  mut secure : Bool
  mut secure_box : @Win32Runtime.ComPtr? // IPasswordBox
  mut testid : String
  // Model opacity from the last `apply_visuals` (motion presentation restores it).
  mut visual_opacity : Double
  mut pointer_events_none : Bool
  mut pres_interactive : Bool?
}

///|
/// Per-side border widths and one colour (XAML `Border` / `Control` take a
/// single `BorderBrush`).
priv struct WinUI3BorderPaint {
  left : Double
  top : Double
  right : Double
  bottom : Double
  color : @TailwindTokens.RgbaColor
}

///|
fn new_winui3_node(
  kind : @UiHostCore.NativeKind,
  widget : WinUI3Widget,
  outer : @Microsoft_UI_Xaml.IUIElement,
  outer_fe : @Microsoft_UI_Xaml.IFrameworkElement,
) -> WinUI3Node {
  {
    kind,
    outer,
    outer_fe,
    widget,
    parent_id: None,
    children: [],
    text: "",
    title: "",
    symbol: "",
    selected: "",
    items: [],
    font_size: 13.0,
    font_weight: 400,
    multiline: kind == Paragraph,
    vertical: false,
    popover_open: false,
    leaf_pad_w: 0.0,
    leaf_pad_h: 0.0,
    surface_tok: None,
    border_on: false,
    corner_radius: None,
    styled_radii: None,
    frame_x: 0.0,
    frame_y: 0.0,
    frame_w: 0.0,
    frame_h: 0.0,
    has_frame: false,
    color_tok: None,
    listener: None,
    suppress_echo: false,
    event_cb_ids: [],
    visual_bg: None,
    visual_fg: None,
    visual_border: None,
    placeholder: "",
    secure: false,
    secure_box: None,
    testid: "",
    visual_opacity: 1.0,
    pointer_events_none: false,
    pres_interactive: None,
  }
}

///|
const WINUI3_NODE_TABLE_DENSE_CAP : Int32 = 16384

///|
/// Dense array + sparse overflow node table for `WinUI3Surface.nodes`.
priv struct WinUI3NodeTable {
  dense : Array[WinUI3Node?]
  sparse : Map[Int32, WinUI3Node]
}

///|
fn WinUI3NodeTable::new() -> WinUI3NodeTable {
  { dense: [], sparse: Map([]), }
}

///|
#inline
fn WinUI3NodeTable::get(self : WinUI3NodeTable, id : Int32) -> WinUI3Node? {
  if id >= 0 && id < self.dense.length() {
    self.dense.unsafe_get(id)
  } else {
    self.sparse.get(id)
  }
}

///|
#inline
fn WinUI3NodeTable::contains(self : WinUI3NodeTable, id : Int32) -> Bool {
  self.get(id) is Some(_)
}

///|
fn WinUI3NodeTable::set(
  self : WinUI3NodeTable,
  id : Int32,
  node : WinUI3Node,
) -> Unit {
  if id >= 0 && id < WINUI3_NODE_TABLE_DENSE_CAP {
    while self.dense.length() <= id {
      self.dense.push(None)
    }
    self.dense[id] = Some(node)
  } else {
    self.sparse[id] = node
  }
}

///|
fn WinUI3NodeTable::remove(self : WinUI3NodeTable, id : Int32) -> Unit {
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
#locals(f)
fn WinUI3NodeTable::each(
  self : WinUI3NodeTable,
  f : (Int32, WinUI3Node) -> Unit,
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
/// WinUI 3 Fluent 2 native host surface bound to a `@Microsoft_UI_Xaml.IWindow`.
pub struct WinUI3Surface {
  priv window : @Microsoft_UI_Xaml.IWindow
  priv canvas_statics : @Microsoft_UI_Xaml_Controls.ICanvasStatics
  priv pv : @Windows_Foundation.IPropertyValueStatics
  priv icon_font : @Win32Runtime.ComPtr?
  priv dwrite_factory : @Dwrite.IDWriteFactory?
  priv dwrite_fonts : @Dwrite.IDWriteFontCollection?
  priv dwrite_formats : Map[String, @Dwrite.IDWriteTextFormat]
  priv mut brush_cache_cur : Map[UInt32, @Win32Runtime.ComPtr]
  priv mut brush_cache_prev : Map[UInt32, @Win32Runtime.ComPtr]
  priv nodes : WinUI3NodeTable
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut next_id : Int32
  priv free_node_ids : Array[Int32]
  priv mut viewport_w : Double
  priv mut viewport_h : Double
  priv mut dark : Bool
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  priv mut device_hub : @UiHostCore.HostDeviceHub?
  priv mut relayout_cb : (() -> Unit)?
  priv mut window_active : Bool
  priv mut window_visible : Bool
  priv window_cb_ids : Array[Int32]
  priv mut window_events_bound : Bool
  priv mut closed : Bool
  priv hwnd : UInt64
  priv mut scale : Double
  priv mut os_dark : Bool
  priv mut reduce_motion : Bool
  priv mut high_contrast : Bool
  priv env_listeners : Array[(Bool, Bool) -> Unit]
  // DPI scale changes (`WM_DPICHANGED`, monitor moves): GPU canvases resize
  // their swap chains.
  priv scale_listeners : Array[(Double) -> Unit]
  // Light / dark switches (`set_dark_theme`): GPU canvases redraw on the
  // new backdrop colour.
  priv theme_listeners : Array[() -> Unit]
  priv mut on_closed : (() -> Unit)?
  priv testids : Map[String, Int32]
  // `input_enabled` nodes (`winui3_input.mbt`).
  priv inputs : Map[Int32, WinUI3Input]
}

///|
const WINUI3_BRUSH_CACHE_GEN_CAP : Int32 = 256

///|
fn WinUI3Surface::make_brush(
  self : WinUI3Surface,
  a : Byte,
  r : Byte,
  g : Byte,
  b : Byte,
) -> @Win32Runtime.ComPtr? {
  let key = (a.to_uint() << 24) |
    (r.to_uint() << 16) |
    (g.to_uint() << 8) |
    b.to_uint()
  match self.brush_cache_cur.get(key) {
    Some(br) => return Some(br)
    None => ()
  }
  match self.brush_cache_prev.get(key) {
    Some(br) => {
      if self.brush_cache_cur.length() >= WINUI3_BRUSH_CACHE_GEN_CAP {
        self.brush_cache_prev = self.brush_cache_cur
        self.brush_cache_cur = Map([])
      }
      self.brush_cache_cur[key] = br
      return Some(br)
    }
    None => ()
  }
  try {
    let scb = @Microsoft_UI_Xaml_Media.solid_color_brush_new()
    c_scb_set_color(scb.as_com().raw(), a, r, g, b)
    let brush = @Microsoft_UI_Xaml_Media.IBrush::query(scb.as_com())
    let com = brush.as_com()
    if self.brush_cache_cur.length() >= WINUI3_BRUSH_CACHE_GEN_CAP {
      self.brush_cache_prev = self.brush_cache_cur
      self.brush_cache_cur = Map([])
    }
    self.brush_cache_cur[key] = com
    Some(com)
  } catch {
    _ => None
  }
}

///|
fn WinUI3Surface::make_brush_rgba(
  self : WinUI3Surface,
  c : @TailwindTokens.RgbaColor,
) -> @Win32Runtime.ComPtr? {
  self.make_brush(
    c.a().to_byte(),
    c.r().to_byte(),
    c.g().to_byte(),
    c.b().to_byte(),
  )
}

///|
fn make_font_family(name : String) -> @Win32Runtime.ComPtr? {
  try {
    let fac = @Roapi.ro_get_activation_factory(
      "Microsoft.UI.Xaml.Media.FontFamily",
      @Microsoft_UI_Xaml_Media.IFontFamilyFactory::iid(),
    )
    let h = @Win32Runtime.HString::from_string(name)
    defer h.delete()
    let out_inner = FixedArray::make(8, b'\x00')
    let out_ff = FixedArray::make(8, b'\x00')
    defer @Win32Runtime.keep_alive_fixed(out_inner)
    defer @Win32Runtime.keep_alive_fixed(out_ff)
    let hr = fac.call4(
      6,
      h.raw_ptr(),
      0UL,
      @Win32Runtime.fixed_bytes_ptr(out_inner),
      @Win32Runtime.fixed_bytes_ptr(out_ff),
    )
    @Win32Runtime.check_hresult(hr)
    let inner_raw = @Win32Runtime.read_u64_le_fixed(out_inner, 0)
    match @Win32Runtime.ComPtr::from_raw(inner_raw) {
      Some(p) => ignore(p.release())
      None => ()
    }
    let raw = @Win32Runtime.read_u64_le_fixed(out_ff, 0)
    @Win32Runtime.ComPtr::from_raw(raw)
  } catch {
    _ => None
  }
}

///|
fn WinUI3Surface::measure_text(
  self : WinUI3Surface,
  text : String,
  font_size : Double,
  font_weight : Int32,
  max_w : Double?,
  multiline : Bool,
) -> (Double, Double) {
  let eff_sz = if font_size > 0.0 { font_size } else { 13.0 }
  let eff_wt = if font_weight > 0 { font_weight } else { 400 }
  if text.is_empty() {
    return (0.0, (eff_sz * 1.4).ceil())
  }
  match (self.dwrite_factory, self.dwrite_fonts) {
    (Some(dw), Some(col)) => {
      let sz_q = (eff_sz * 10.0).round().to_int()
      let key = "\{sz_q}:\{eff_wt}"
      let fmt_opt : @Dwrite.IDWriteTextFormat? = match
        self.dwrite_formats.get(key) {
        Some(f) => Some(f)
        None =>
          try {
            let f = dw.create_text_format_checked(
              "Segoe UI",
              col,
              eff_wt,
              @Dwrite.DWRITE_FONT_STYLE_NORMAL,
              @Dwrite.DWRITE_FONT_STRETCH_NORMAL,
              Float::from_double(eff_sz),
              "en-US",
            )
            self.dwrite_formats[key] = f
            Some(f)
          } catch {
            _ => None
          }
      }
      match fmt_opt {
        Some(fmt) =>
          try {
            let lim_w = match max_w {
              Some(mw) if multiline && mw > 8.0 => mw
              _ => 10000.0
            }
            let layout = dw.create_text_layout_checked(
              text,
              text.length().reinterpret_as_uint(),
              fmt,
              Float::from_double(lim_w),
              Float::from_double(10000.0),
            )
            defer ignore(layout.release())
            let m = layout.get_metrics_checked()
            let w = m.width_including_trailing_whitespace.to_double().ceil()
            let h = m.height.to_double().ceil()
            let final_w = match max_w {
              Some(mw) if !multiline && mw > 8.0 && w > mw => mw
              _ => w
            }
            // Whole pixels, like every other measure here: a fractional
            // line-height floor (16.2 at 12 px) rounds differently in the
            // leaf and its container, so text overflowed its row by 1 px.
            return (final_w + 2.0, h.max((eff_sz * 1.35).ceil()))
          } catch {
            _ => ()
          }
        None => ()
      }
    }
    _ => ()
  }
  let cw = (eff_sz * 0.54).max(5.5)
  let lh = (eff_sz * 1.42).max(16.0).ceil()
  let raw_w = text.length().to_double() * cw + 4.0
  match max_w {
    Some(mw) if multiline && mw > 20.0 && raw_w > mw => {
      let lines = (raw_w / mw).ceil().max(1.0)
      (mw, lines * lh)
    }
    Some(mw) if !multiline && mw > 20.0 && raw_w > mw => (mw, lh)
    _ => (raw_w, lh)
  }
}

///|
fn WinUI3Surface::box_str(
  self : WinUI3Surface,
  s : String,
) -> @Win32Runtime.ComPtr? {
  let res : Result[@Win32Runtime.ComPtr, @Win32Runtime.Win32Failure] = Ok(
    self.pv.create_string(s),
  ) catch {
    e => Err(e)
  }
  match res {
    Ok(p) => Some(p)
    Err(_) => None
  }
}

///|
fn WinUI3Surface::box_bool(
  self : WinUI3Surface,
  b : Bool,
) -> @Win32Runtime.ComPtr? {
  let res : Result[@Win32Runtime.ComPtr, @Win32Runtime.Win32Failure] = Ok(
    self.pv.create_boolean(b),
  ) catch {
    e => Err(e)
  }
  match res {
    Ok(p) => Some(p)
    Err(_) => None
  }
}

///|
fn make_border_canvas() -> (
  @Microsoft_UI_Xaml_Controls.IBorder,
  @Win32Runtime.ComPtr,
  @Microsoft_UI_Xaml.IUIElement,
  @Microsoft_UI_Xaml.IFrameworkElement,
) raise @Win32Runtime.Win32Failure {
  let border_raw = @Roapi.ro_activate_instance(
    "Microsoft.UI.Xaml.Controls.Border",
  )
  let border = @Microsoft_UI_Xaml_Controls.IBorder::query(border_raw)
  let canvas_raw = @Roapi.ro_activate_instance(
    "Microsoft.UI.Xaml.Controls.Canvas",
  )
  let canvas_ui = @Microsoft_UI_Xaml.IUIElement::query(canvas_raw)
  let canvas_panel = @Microsoft_UI_Xaml_Controls.IPanel::query(canvas_raw)
  let kids = match canvas_panel.children() {
    Some(c) => c
    None => @Win32Runtime.raise_hresult(-2147467261)
  }
  border.set_child(canvas_ui)
  let outer = @Microsoft_UI_Xaml.IUIElement::query(border_raw)
  let outer_fe = @Microsoft_UI_Xaml.IFrameworkElement::query(border_raw)
  (border, kids, outer, outer_fe)
}

///|
/// Create a `WinUI3Surface` mounted onto `window` with initial viewport size.
pub fn WinUI3Surface::new(
  window : @Microsoft_UI_Xaml.IWindow,
  width~ : Double = 1180.0,
  height~ : Double = 780.0,
  dark~ : Bool = false,
) -> WinUI3Surface raise @Win32Runtime.Win32Failure {
  let canvas_fac = @Roapi.ro_get_activation_factory(
    "Microsoft.UI.Xaml.Controls.Canvas",
    @Microsoft_UI_Xaml_Controls.ICanvasStatics::iid(),
  )
  let canvas_statics = @Microsoft_UI_Xaml_Controls.ICanvasStatics::query(
    canvas_fac,
  )
  let pv_fac = @Roapi.ro_get_activation_factory(
    "Windows.Foundation.PropertyValue",
    @Windows_Foundation.IPropertyValueStatics::iid(),
  )
  let pv = @Windows_Foundation.IPropertyValueStatics::query(pv_fac)
  // Segoe Fluent Icons ships with Windows 11 only; Windows 10 has the same
  // codepoints in Segoe MDL2 Assets.
  let icon_font = make_font_family("Segoe Fluent Icons, Segoe MDL2 Assets")
  let (dwrite_factory, dwrite_fonts) : (
    @Dwrite.IDWriteFactory?,
    @Dwrite.IDWriteFontCollection?,
  ) = try {
    let dw = @Dwrite.IDWriteFactory::from_com_ptr(
      @Dwrite.create_factory(0, @Dwrite.iid_idwrite_factory()),
    )
    let col = dw.system_font_collection()
    (Some(dw), Some(col))
  } catch {
    _ => (None, None)
  }

  let (border, kids, outer, outer_fe) = make_border_canvas()
  outer_fe.set_width(width)
  outer_fe.set_height(height)
  outer_fe.set_requested_theme(
    if dark {
      @Microsoft_UI_Xaml.ElementTheme::Dark
    } else {
      @Microsoft_UI_Xaml.ElementTheme::Light
    },
  )
  window.set_content(outer)

  let root_node = new_winui3_node(
    Root,
    WContainer(border, kids),
    outer,
    outer_fe,
  )
  root_node.surface_tok = Some(Window)
  root_node.frame_w = width
  root_node.frame_h = height
  root_node.has_frame = true
  let hwnd = window.hwnd()
  let nodes = WinUI3NodeTable::new()
  nodes.set(0, root_node)
  let surf : WinUI3Surface = {
    window,
    canvas_statics,
    pv,
    icon_font,
    dwrite_factory,
    dwrite_fonts,
    dwrite_formats: Map([]),
    brush_cache_cur: Map([]),
    brush_cache_prev: Map([]),
    nodes,
    custom_views: Map([]),
    next_id: 1,
    free_node_ids: [],
    viewport_w: width,
    viewport_h: height,
    dark,
    motion_ops: None,
    device_hub: None,
    relayout_cb: None,
    window_active: true,
    window_visible: true,
    window_cb_ids: [],
    window_events_bound: false,
    closed: false,
    hwnd,
    scale: winui3_scale_for_dpi(c_window_dpi(hwnd)),
    os_dark: @Win32Runtime.system_is_dark_mode(),
    reduce_motion: @Win32Runtime.is_reduce_motion_enabled(),
    high_contrast: c_high_contrast() != 0,
    env_listeners: [],
    scale_listeners: [],
    theme_listeners: [],
    on_closed: None,
    testids: Map([]),
    inputs: Map([]),
  }
  surf.apply_semantic_surface(root_node)
  surf.register_system_views()
  surf.install_frame_clock()
  surf.bind_window_env()
  surf
}

///|
/// Register a custom native view implementation (`define_view`) for
/// `NativeKind::Custom(name)`.
pub fn WinUI3Surface::define_view(
  self : WinUI3Surface,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn WinUI3Surface::has_custom_view(
  self : WinUI3Surface,
  name : String,
) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn WinUI3Surface::custom_view_names(self : WinUI3Surface) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for WinUI3Surface with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for WinUI3Surface with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for WinUI3Surface with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Install or clear an optional `@HostDriverCore.HostMotionOps[Int32]` capability
/// table (call inside `mount_window(..., setup=fn(surface) { ... })` before mount).
pub fn WinUI3Surface::set_motion_ops(
  self : WinUI3Surface,
  motion : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = motion
}

///|
pub fn WinUI3Surface::set_viewport_size(
  self : WinUI3Surface,
  width : Double,
  height : Double,
) -> Unit {
  self.viewport_w = width
  self.viewport_h = height
  match self.nodes.get(0) {
    Some(root) => {
      root.outer_fe.set_width(width.max(0.0)) catch {
        _ => ()
      }
      root.outer_fe.set_height(height.max(0.0)) catch {
        _ => ()
      }
    }
    None => ()
  }
  match self.device_hub {
    Some(hub) => hub.set_dimensions({ width, height, scale: self.scale, })
    None => ()
  }
}

///|
/// Attach a `@UiHostCore.HostDeviceHub` so viewport dimensions (`Window.SizeChanged`),
/// desktop safe-area insets (`Insets::zero()`), the surface theme, reduce-motion,
/// root `FlowDirection`, window activation (`Window.Activated`), and app
/// lifecycle (`Window.VisibilityChanged`) stay synchronized.
pub fn WinUI3Surface::attach_device_hub(
  self : WinUI3Surface,
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  self.device_hub = Some(hub)
  self.sync_device_hub()
  self.bind_window_events()
}

///|
/// Run `cb` after `Window.SizeChanged` has resized the viewport (e.g.
/// `session.relayout()`); `mount_session` installs it.
pub fn WinUI3Surface::set_relayout_callback(
  self : WinUI3Surface,
  cb : (() -> Unit)?,
) -> Unit {
  self.relayout_cb = cb
}

///|
fn WinUI3Surface::sync_device_hub(self : WinUI3Surface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  hub.set_dimensions({
    width: self.viewport_w,
    height: self.viewport_h,
    scale: self.scale,
  })
  hub.set_safe_area(@UiHostCore.Insets::zero())
  hub.set_color_scheme(if self.dark { Dark } else { Light })
  hub.set_accessibility(
    winui3_accessibility(
      hub.state().accessibility,
      reduce_motion=self.reduce_motion,
      high_contrast=self.high_contrast,
    ),
  )
  let flow = match self.nodes.get(0) {
    Some(root) => Some(root.outer_fe.flow_direction()) catch { _ => None }
    None => None
  }
  match flow {
    Some(f) => hub.set_layout_direction(winui3_layout_direction_for(f))
    None => ()
  }
  hub.apply_all(
    winui3_lifecycle_device_changes(
      visible=self.window_visible,
      active=self.window_active,
    ),
  )
}

///|
/// Subscribe once to `Window.Activated` / `SizeChanged` / `VisibilityChanged`
/// through the universal delegate (`close` drops the callbacks).
fn WinUI3Surface::bind_window_events(self : WinUI3Surface) -> Unit {
  if self.window_events_bound {
    return
  }
  self.window_events_bound = true
  let win_raw = self.window.as_com().raw()
  let activated = register_event_cb(fn() {
    if !self.closed {
      self.window_active = winui3_window_active_for(c_last_event_i32())
      self.sync_device_hub()
    }
  })
  let size_changed = register_event_cb(fn() {
    if !self.closed {
      let w = c_last_event_width()
      let h = c_last_event_height()
      if w > 0.0 && h > 0.0 {
        self.refresh_scale()
        self.set_viewport_size(w, h)
        match self.relayout_cb {
          Some(cb) => cb()
          None => ()
        }
      }
    }
  })
  let visibility_changed = register_event_cb(fn() {
    if !self.closed {
      self.window_visible = c_last_event_i32() != 0
      self.sync_device_hub()
    }
  })
  self.window_cb_ids.push(activated)
  self.window_cb_ids.push(size_changed)
  self.window_cb_ids.push(visibility_changed)
  ignore(
    c_subscribe_event_args(
      win_raw,
      WINUI3_IWINDOW_ADD_ACTIVATED,
      activated,
      WINUI3_ARG_I32,
      WINUI3_WINDOW_EVENT_ARGS_SLOT,
    ),
  )
  ignore(
    c_subscribe_event_args(
      win_raw,
      WINUI3_IWINDOW_ADD_SIZE_CHANGED,
      size_changed,
      WINUI3_ARG_SIZE,
      WINUI3_WINDOW_EVENT_ARGS_SLOT,
    ),
  )
  ignore(
    c_subscribe_event_args(
      win_raw,
      WINUI3_IWINDOW_ADD_VISIBILITY_CHANGED,
      visibility_changed,
      WINUI3_ARG_I32,
      WINUI3_WINDOW_EVENT_ARGS_SLOT,
    ),
  )
}

///|
/// `WindowActivationState`: `CodeActivated` (0) / `Deactivated` (1) /
/// `PointerActivated` (2).
fn winui3_window_active_for(activation_state : Int32) -> Bool {
  activation_state != 1
}

///|
/// Map WinUI window visibility + activation onto hub changes: a hidden
/// (minimized) window is `Background`, the activated window `Active`, and a
/// visible deactivated window `Inactive`.
fn winui3_lifecycle_device_changes(
  visible~ : Bool,
  active~ : Bool,
) -> Array[@UiHostCore.DeviceChange] {
  let state : @UiHostCore.AppLifecycleState = if !visible {
    Background
  } else if active {
    Active
  } else {
    Inactive
  }
  [WindowActive(active), AppState(state)]
}

///|
fn winui3_layout_direction_for(
  flow : @Microsoft_UI_Xaml.FlowDirection,
) -> @UiHostCore.LayoutDirection {
  match flow {
    RightToLeft => Rtl
    _ => Ltr
  }
}

///|
pub fn WinUI3Surface::close(self : WinUI3Surface) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  c_unhook_window(self.hwnd)
  for cb_id in self.window_cb_ids {
    event_callbacks.remove(cb_id)
  }
  self.window_cb_ids.clear()
  self.env_listeners.clear()
  self.scale_listeners.clear()
  self.theme_listeners.clear()
  self.on_closed = None
  self.relayout_cb = None
  self.device_hub = None
  self.brush_cache_cur.clear()
  self.brush_cache_prev.clear()
}

///|
/// Force the light (`Some(false)`) or dark (`Some(true)`) theme, or follow
/// the OS app theme (`None`); the same call as
/// `AppKitSurface::set_appearance` and the other hosts' `set_appearance`.
pub fn WinUI3Surface::set_appearance(
  self : WinUI3Surface,
  dark : Bool?,
) -> Unit {
  self.set_dark_theme(
    match dark {
      Some(d) => d
      None => @Win32Runtime.system_is_dark_mode()
    },
  )
}

///|
pub fn WinUI3Surface::set_dark_theme(self : WinUI3Surface, dark : Bool) -> Unit {
  self.dark = dark
  match self.nodes.get(0) {
    Some(root) => {
      root.outer_fe.set_requested_theme(
        if dark {
          @Microsoft_UI_Xaml.ElementTheme::Dark
        } else {
          @Microsoft_UI_Xaml.ElementTheme::Light
        },
      ) catch {
        _ => ()
      }
      self.apply_semantic_surface(root)
    }
    None => ()
  }
  self.nodes.each(fn(_id, n) {
    self.apply_semantic_surface(n)
    self.apply_semantic_color(n)
  })
  ignore(@Dwmapi.set_immersive_dark_mode(self.hwnd, dark))
  for cb in self.theme_listeners {
    cb()
  }
  match self.device_hub {
    Some(hub) => hub.set_color_scheme(if dark { Dark } else { Light })
    None => ()
  }
}

///|
/// ARGB bytes for a node's fill: the `apply_visuals` background wins, then
/// the semantic `SurfaceToken`; `None` leaves the fill alone (dividers paint
/// their own line), `Some((0, ..))` clears it.
fn winui3_node_fill(
  kind : @UiHostCore.NativeKind,
  tok : @UiHostCore.SurfaceToken?,
  visual_bg : @TailwindTokens.RgbaColor?,
  dark : Bool,
) -> (Int32, Int32, Int32, Int32)? {
  match visual_bg {
    Some(c) => return Some((c.a(), c.r(), c.g(), c.b()))
    None => ()
  }
  let d = dark
  match tok {
    Some(Window) =>
      Some(if d { (255, 0x20, 0x20, 0x20) } else { (255, 0xF3, 0xF3, 0xF3) })
    Some(Sidebar) =>
      Some(if d { (255, 0x1C, 0x1C, 0x1C) } else { (255, 0xEC, 0xEC, 0xEE) })
    Some(Toolbar) =>
      Some(if d { (255, 0x25, 0x25, 0x25) } else { (255, 0xF7, 0xF7, 0xF8) })
    Some(Card) =>
      Some(if d { (255, 0x2B, 0x2B, 0x2B) } else { (255, 0xFF, 0xFF, 0xFF) })
    Some(SubtleCard) =>
      Some(if d { (255, 0x2D, 0x2D, 0x30) } else { (255, 0xF6, 0xF6, 0xF8) })
    Some(SelectedRow) | Some(Banner) =>
      Some(if d { (0x44, 0x4C, 0xC2, 0xFF) } else { (0x22, 0x00, 0x67, 0xC0) })
    Some(Popover) =>
      Some(if d { (255, 0x2C, 0x2C, 0x2C) } else { (255, 0xFF, 0xFF, 0xFF) })
    _ => if kind == Divider { None } else { Some((0, 0, 0, 0)) }
  }
}

///|
/// Corner radius implied by a semantic `SurfaceToken`.
fn winui3_token_radius(tok : @UiHostCore.SurfaceToken?) -> Double? {
  match tok {
    Some(Card) | Some(SubtleCard) | Some(Popover) => Some(8.0)
    Some(SelectedRow) | Some(Banner) => Some(6.0)
    _ => None
  }
}

///|
fn WinUI3Surface::apply_semantic_surface(
  self : WinUI3Surface,
  node : WinUI3Node,
) -> Unit {
  let border_opt : @Microsoft_UI_Xaml_Controls.IBorder? = match node.widget {
    WContainer(b, _) | WScroll(b, _, _, _) | WSegmented(b, _, _) => Some(b)
    WDivider(b) | WEmpty(b) | WLabel(_, b) | WImage(b, _, _) => Some(b)
    _ => None
  }
  guard border_opt is Some(border) else { return }
  let d = self.dark
  match winui3_node_fill(node.kind, node.surface_tok, node.visual_bg, d) {
    Some((a, r, g, b)) =>
      match
        self.make_brush(a.to_byte(), r.to_byte(), g.to_byte(), b.to_byte()) {
        Some(br) => border.set_background(br) catch { _ => () }
        None => ()
      }
    None => ()
  }
  match winui3_token_radius(node.surface_tok) {
    Some(rad) =>
      border.set_corner_radius({
        top_left: rad,
        top_right: rad,
        bottom_right: rad,
        bottom_left: rad,
      }) catch {
        _ => ()
      }
    None => ()
  }
  match node.visual_border {
    Some(bp) if node.kind != Divider => {
      match self.make_brush_rgba(bp.color) {
        Some(br) => border.set_border_brush(br) catch { _ => () }
        None => ()
      }
      border.set_border_thickness({
        left: bp.left,
        top: bp.top,
        right: bp.right,
        bottom: bp.bottom,
      }) catch {
        _ => ()
      }
    }
    _ =>
      if node.border_on || node.kind == Divider {
        let br_opt = if d {
          self.make_brush(b'\xFF', b'\x3D', b'\x3D', b'\x3D')
        } else {
          self.make_brush(b'\xFF', b'\xDF', b'\xDF', b'\xE2')
        }
        match br_opt {
          Some(br) =>
            if node.kind == Divider {
              border.set_background(br) catch {
                _ => ()
              }
            } else {
              border.set_border_brush(br) catch {
                _ => ()
              }
              border.set_border_thickness({
                left: 1.0,
                top: 1.0,
                right: 1.0,
                bottom: 1.0,
              }) catch {
                _ => ()
              }
            }
          None => ()
        }
      } else {
        border.set_border_thickness({
          left: 0.0,
          top: 0.0,
          right: 0.0,
          bottom: 0.0,
        }) catch {
          _ => ()
        }
      }
  }
  if node.styled_radii is Some(_) || node.corner_radius is Some(_) {
    self.apply_clamped_corner_radius(node, border)
  }
}

///|
fn WinUI3Surface::apply_semantic_color(
  self : WinUI3Surface,
  node : WinUI3Node,
) -> Unit {
  let tb_opt : @Microsoft_UI_Xaml_Controls.ITextBlock? = match node.widget {
    WLabel(tb, _) | WIcon(tb) | WImage(_, _, tb) => Some(tb)
    _ => None
  }
  guard tb_opt is Some(tb) else { return }
  match node.visual_fg {
    Some(c) => {
      match self.make_brush_rgba(c) {
        Some(br) => tb.set_foreground(br) catch { _ => () }
        None => ()
      }
      return
    }
    None => ()
  }
  let d = self.dark
  let br_opt = match node.color_tok {
    Some(Primary) | None =>
      if d {
        self.make_brush(b'\xFF', b'\xF3', b'\xF3', b'\xF3')
      } else {
        self.make_brush(b'\xFF', b'\x1B', b'\x1B', b'\x1B')
      }
    Some(Secondary) =>
      if d {
        self.make_brush(b'\xFF', b'\xA6', b'\xA6', b'\xA6')
      } else {
        self.make_brush(b'\xFF', b'\x5C', b'\x5C', b'\x5C')
      }
    Some(Tertiary) =>
      if d {
        self.make_brush(b'\xFF', b'\x80', b'\x80', b'\x80')
      } else {
        self.make_brush(b'\xFF', b'\x86', b'\x86', b'\x8A')
      }
    Some(Accent) | Some(Blue) =>
      if d {
        self.make_brush(b'\xFF', b'\x60', b'\xCD', b'\xFF')
      } else {
        self.make_brush(b'\xFF', b'\x00', b'\x67', b'\xC0')
      }
    Some(Green) => self.make_brush(b'\xFF', b'\x0F', b'\x7B', b'\x0F')
    Some(Orange) => self.make_brush(b'\xFF', b'\xC8', b'\x5A', b'\x00')
    Some(Teal) => self.make_brush(b'\xFF', b'\x00', b'\x78', b'\x7A')
    Some(Purple) => self.make_brush(b'\xFF', b'\x74', b'\x4D', b'\xA9')
    Some(Pink) => self.make_brush(b'\xFF', b'\xC2', b'\x39', b'\xB3')
    Some(Danger) => self.make_brush(b'\xFF', b'\xC4', b'\x2B', b'\x1C')
  }
  match br_opt {
    Some(br) => tb.set_foreground(br) catch { _ => () }
    None => ()
  }
}
