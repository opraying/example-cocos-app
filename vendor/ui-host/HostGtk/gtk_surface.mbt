///|
priv enum GtkWidgetKind {
  WFixed(@Gtk.Fixed)
  WScroll(@Gtk.ScrolledWindow, @Gtk.Fixed)
  WSeparator(@Gtk.Separator)
  WPopover(@Gtk.Button, @Gtk.Popover, @Gtk.Fixed)
  WLabel(@Gtk.Label)
  /// `Icon`: holder box, theme image, symbol area (`icons_draw.mbt`)
  WImage(@Gtk.Box, @Gtk.Image, @Gtk.DrawingArea)
  /// `Image`: holder box, bitmap picture, symbol area
  WPicture(@Gtk.Box, @Gtk.Picture, @Gtk.DrawingArea)
  WButton(@Gtk.Button)
  WRowButton(@Gtk.Button, @Gtk.Fixed)
  WCheckbox(@Gtk.CheckButton)
  WSwitch(@Gtk.Box, @Gtk.Switch, @Gtk.Label)
  WSegmented(@Gtk.Box, Array[(String, @Gtk.ToggleButton)])
  WMenuButton(@Gtk.MenuButton, @Gtk.Popover, @Gtk.Box)
  WSearchField(@Gtk.SearchEntry)
  WTextField(@Gtk.Entry)
  WSlider(@Gtk.Scale)
  WProgress(@Gtk.ProgressBar)
  WRefresh(@Gtk.Spinner)
  /// A leaf widget owned by a system extended view spec
  /// (`gtk_system_views.mbt`); the spec handles its props and events.
  WCustomWidget(@Gtk.Widget)
}

///|
priv struct GtkNode {
  widget : GtkWidgetKind
  mut parent_id : Int32?
  children : Array[Int32]
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  subs : Array[@LinuxRuntime.Subscription]
  item_subs : Array[@LinuxRuntime.Subscription]
  mut syncing : Bool
  mut disposed : Bool
  // Layout frame tracking for @Gtk.Fixed
  mut frame_x : Double
  mut frame_y : Double
  mut frame_w : Double
  mut frame_h : Double
  mut has_frame : Bool
  mut translate_x : Double
  mut translate_y : Double
  mut scale_x : Double
  mut scale_y : Double
  mut leaf_pad_w : Double
  mut leaf_pad_h : Double
  // Cached composite prop state
  mut title : String
  mut symbol : String
  mut selected : String
  mut min_val : Double
  mut max_val : Double
  mut step_val : Double
  mut num_val : Double
  mut indeterminate : Bool
  mut pulse_active : Ref[Bool]?
  mut surface_class : String?
  mut radius_class : String?
  mut role_class : String?
  mut weight_class : String?
  mut color_class : String?
  mut visual_css_class : String?
  mut node_css_provider : @Gtk.CssProvider?
  mut font_css_provider : @Gtk.CssProvider?
  mut last_visual_css : String
  mut last_font_css : String
  mut pointer_events_none : Bool
  mut pres_interactive : Bool?
  mut hover_enabled : Bool
  mut pan_enabled : Bool
  mut pan_threshold : Double
  mut pan_capture : Bool
  mut press_cancelled : Bool
  mut tracked_states : UInt32
  mut motion_ctrl : @Gtk.EventControllerMotion?
  motion_subs : Array[@LinuxRuntime.Subscription]
  mut focus_ctrl : @Gtk.EventControllerFocus?
  focus_subs : Array[@LinuxRuntime.Subscription]
  mut click_ctrl : @Gtk.GestureClick?
  click_subs : Array[@LinuxRuntime.Subscription]
  mut drag_ctrl : @Gtk.GestureDrag?
  drag_subs : Array[@LinuxRuntime.Subscription]
  /// `input_enabled` (`gtk_input.mbt`).
  mut input_enabled : Bool
  mut input_wheel : @UiHostCore.WheelCapture
  mut input : @UiHostCore.InputStream?
  input_ctrls : Array[@Gtk.EventController]
  input_subs : Array[@LinuxRuntime.Subscription]
  mut input_last_x : Double
  mut input_last_y : Double
  variant_classes : Array[String]
  mut testid : String
  // Motion presentation layer (`gtk_presentation.mbt`): sampled values
  // drawn over the model without touching it.
  mut model_opacity : Double
  mut pres_opacity : Double?
  mut pres_affine : (Double, Double, Double, Double, Double, Double)?
  mut pres_size : (Double, Double)?
  mut pres_css_provider : @Gtk.CssProvider?
}

///|
const GTK_NODE_TABLE_DENSE_CAP : Int32 = 16384

///|
/// Dense array + sparse overflow node table for `GtkSurface.nodes`.
priv struct GtkNodeTable {
  dense : Array[GtkNode?]
  sparse : Map[Int32, GtkNode]
}

///|
fn GtkNodeTable::new() -> GtkNodeTable {
  { dense: [], sparse: Map([]), }
}

///|
#inline
fn GtkNodeTable::get(self : GtkNodeTable, id : Int32) -> GtkNode? {
  if id >= 0 && id < self.dense.length() {
    self.dense.unsafe_get(id)
  } else {
    self.sparse.get(id)
  }
}

///|
fn GtkNodeTable::set(self : GtkNodeTable, id : Int32, node : GtkNode) -> Unit {
  if id >= 0 && id < GTK_NODE_TABLE_DENSE_CAP {
    while self.dense.length() <= id {
      self.dense.push(None)
    }
    self.dense[id] = Some(node)
  } else {
    self.sparse[id] = node
  }
}

///|
fn GtkNodeTable::remove(self : GtkNodeTable, id : Int32) -> Unit {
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
fn GtkNodeTable::clear(self : GtkNodeTable) -> Unit {
  self.dense.clear()
  self.sparse.clear()
}

///|
#locals(f)
fn GtkNodeTable::each(
  self : GtkNodeTable,
  f : (Int32, GtkNode) -> Unit,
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
/// Native Linux GTK4 host surface for `opraying/ui-native`.
///
/// Maps all 22 `@UiHostCore.NativeKind` widgets and all `NativeProp`s onto real
/// GTK4 widgets positioned by `UiNativeReconciler`'s `@Taffy.LayoutTree`
/// engine (`engine_layout = true`) inside `@Gtk.Fixed` containers, batches
/// dirty flushes onto the `@GLib.MainContext` idle loop, and exposes
/// `HostOps[Int32]` for `UiNativeReconciler`.
pub struct GtkSurface {
  priv root_box : @Gtk.Box
  priv root_fixed : @Gtk.Fixed
  priv window : @Gtk.Window?
  priv mut next_id : Int32
  priv free_node_ids : Array[Int32]
  priv nodes : GtkNodeTable
  priv testids : Map[String, Int32]
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut share_handler : ((String) -> Bool)?
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  priv mut device_hub : @UiHostCore.HostDeviceHub?
  priv resize_subs : Array[@LinuxRuntime.Subscription]
  priv device_subs : Array[@LinuxRuntime.Subscription]
  priv mut scheme_unsub : (() -> Unit)?
  priv mut closed : Bool
}

///|
/// Register a custom native view implementation (`define_view`) for `NativeKind::Custom(name)`.
pub fn GtkSurface::define_view(
  self : GtkSurface,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn GtkSurface::has_custom_view(self : GtkSurface, name : String) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn GtkSurface::custom_view_names(self : GtkSurface) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for GtkSurface with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for GtkSurface with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for GtkSurface with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Register an optional share callback for `share` host effects on Linux.
pub fn GtkSurface::set_share_handler(
  self : GtkSurface,
  handler : ((String) -> Bool)?,
) -> Unit {
  self.share_handler = handler
}

///|
/// Install or clear an optional `@HostDriverCore.HostMotionOps[Int32]` capability
/// table (call inside `mount_window(..., setup=fn(surface) { ... })` before mount).
pub fn GtkSurface::set_motion_ops(
  self : GtkSurface,
  motion : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = motion
}

///|
fn GtkNode::outer_widget(self : GtkNode) -> @Gtk.Widget {
  match self.widget {
    WFixed(f) => f.as_gtk_widget()
    WScroll(sw, _) => sw.as_gtk_widget()
    WSeparator(sep) => sep.as_gtk_widget()
    WPopover(btn, _, _) => btn.as_gtk_widget()
    WLabel(lbl) => lbl.as_gtk_widget()
    WImage(holder, _, _) | WPicture(holder, _, _) => holder.as_gtk_widget()
    WButton(btn) => btn.as_gtk_widget()
    WRowButton(btn, _) => btn.as_gtk_widget()
    WCheckbox(cb) => cb.as_gtk_widget()
    WSwitch(b, _, _) => b.as_gtk_widget()
    WSegmented(b, _) => b.as_gtk_widget()
    WMenuButton(mb, _, _) => mb.as_gtk_widget()
    WSearchField(se) => se.as_gtk_widget()
    WTextField(e) => e.as_gtk_widget()
    WSlider(s) => s.as_gtk_widget()
    WProgress(p) => p.as_gtk_widget()
    WRefresh(sp) => sp.as_gtk_widget()
    WCustomWidget(w) => w
  }
}

///|
fn GtkNode::focus_widget(self : GtkNode) -> @Gtk.Widget {
  match self.widget {
    WSwitch(_, sw, _) => sw.as_gtk_widget()
    _ => self.outer_widget()
  }
}

///|
fn GtkNode::emit(self : GtkNode, ev : @UiHostCore.HostEvent) -> Unit {
  if self.disposed || self.syncing {
    return
  }
  match self.listener {
    Some(cb) => cb(ev)
    None => ()
  }
}

///|
fn new_gtk_node(widget : GtkWidgetKind) -> GtkNode {
  {
    widget,
    parent_id: None,
    children: [],
    listener: None,
    subs: [],
    item_subs: [],
    syncing: false,
    disposed: false,
    frame_x: 0.0,
    frame_y: 0.0,
    frame_w: 0.0,
    frame_h: 0.0,
    has_frame: false,
    translate_x: 0.0,
    translate_y: 0.0,
    scale_x: 1.0,
    scale_y: 1.0,
    leaf_pad_w: 0.0,
    leaf_pad_h: 0.0,
    title: "",
    symbol: "",
    selected: "",
    min_val: 0.0,
    max_val: 1.0,
    step_val: 0.01,
    num_val: 0.0,
    indeterminate: false,
    pulse_active: None,
    surface_class: None,
    radius_class: None,
    role_class: None,
    weight_class: None,
    color_class: None,
    visual_css_class: None,
    node_css_provider: None,
    font_css_provider: None,
    last_visual_css: "",
    last_font_css: "",
    pointer_events_none: false,
    pres_interactive: None,
    hover_enabled: false,
    pan_enabled: false,
    pan_threshold: 10.0,
    pan_capture: false,
    press_cancelled: false,
    tracked_states: 0U,
    motion_ctrl: None,
    motion_subs: [],
    focus_ctrl: None,
    focus_subs: [],
    click_ctrl: None,
    click_subs: [],
    drag_ctrl: None,
    drag_subs: [],
    input_enabled: false,
    input_wheel: Horizontal,
    input: None,
    input_ctrls: [],
    input_subs: [],
    input_last_x: 0.0,
    input_last_y: 0.0,
    variant_classes: [],
    testid: "",
    model_opacity: 1.0,
    pres_opacity: None,
    pres_affine: None,
    pres_size: None,
    pres_css_provider: None,
  }
}

///|
let gtk_gdk_key_names : ReadOnlyArray[(String, String)] = [
  ("Up", "ArrowUp"),
  ("End", "End"),
  ("Tab", "Tab"),
  ("Down", "ArrowDown"),
  ("Home", "Home"),
  ("Left", "ArrowLeft"),
  ("KP_Up", "ArrowUp"),
  ("Right", "ArrowRight"),
  ("space", " "),
  ("Delete", "Delete"),
  ("Escape", "Escape"),
  ("KP_End", "End"),
  ("Return", "Enter"),
  ("KP_Down", "ArrowDown"),
  ("KP_Home", "Home"),
  ("KP_Left", "ArrowLeft"),
  ("Page_Up", "PageUp"),
  ("KP_Enter", "Enter"),
  ("KP_Right", "ArrowRight"),
  ("BackSpace", "Backspace"),
  ("ISO_Enter", "Enter"),
  ("KP_Delete", "Delete"),
  ("Page_Down", "PageDown"),
  ("ISO_Left_Tab", "Tab"),
]

///|
fn normalize_gdk_key_name(keyval : UInt32) -> String {
  match @Gdk.keyval_name(keyval) {
    None => ""
    Some(name) => {
      let mut lo = 0
      let mut hi = gtk_gdk_key_names.length()
      while lo < hi {
        let mid = lo + (hi - lo) / 2
        let (k, v) = gtk_gdk_key_names[mid]
        let cmp = name.compare(k)
        if cmp == 0 {
          return v
        } else if cmp < 0 {
          hi = mid
        } else {
          lo = mid + 1
        }
      }
      name
    }
  }
}

///|
fn replace_css_class(
  widget : @Gtk.Widget,
  prev : String?,
  next : String?,
) -> String? {
  match prev {
    Some(old_cls) if next != Some(old_cls) => widget.remove_css_class(old_cls)
    _ => ()
  }
  match next {
    Some(new_cls) if prev != Some(new_cls) => widget.add_css_class(new_cls)
    _ => ()
  }
  next
}

///|
fn surface_css_class(tok : @UiHostCore.SurfaceToken) -> String? {
  match tok {
    None => Option::None
    Window => Some("uin-surface-window")
    Sidebar => Some("uin-surface-sidebar")
    Toolbar => Some("uin-surface-toolbar")
    Card => Some("uin-surface-card")
    SelectedRow => Some("uin-surface-selected-row")
    SubtleCard => Some("uin-surface-subtle-card")
    Banner => Some("uin-surface-banner")
    Popover => Some("uin-surface-popover")
  }
}

///|
fn radius_css_class(r : Double) -> String? {
  if r <= 0.0 {
    None
  } else if r >= 99.0 {
    Some("uin-radius-pill")
  } else if r >= 12.0 {
    Some("uin-radius-lg")
  } else if r >= 8.0 {
    Some("uin-radius-md")
  } else {
    Some("uin-radius-sm")
  }
}

///|
fn text_role_css_class(role : @UiHostCore.TextRole) -> String {
  match role {
    HeroTitle => "uin-role-hero-title"
    Title => "uin-role-title"
    SectionHeader => "uin-role-section-header"
    Body => "uin-role-body"
    Caption => "uin-role-caption"
    Mono => "uin-role-mono"
  }
}

///|
fn font_weight_css_class(weight : @UiHostCore.FontWeight) -> String {
  match weight {
    Regular => "uin-weight-regular"
    Medium => "uin-weight-medium"
    Semibold => "uin-weight-semibold"
    Bold => "uin-weight-bold"
  }
}

///|
fn color_token_css_class(color : @UiHostCore.ColorToken) -> String {
  match color {
    Primary => "uin-color-primary"
    Secondary => "uin-color-secondary"
    Tertiary => "uin-color-tertiary"
    Accent => "uin-color-accent"
    Blue => "uin-color-blue"
    Green => "uin-color-green"
    Orange => "uin-color-orange"
    Teal => "uin-color-teal"
    Purple => "uin-color-purple"
    Pink => "uin-color-pink"
    Danger => "uin-color-danger"
  }
}

///|
fn sync_button_chrome(
  btn : @Gtk.Button,
  title : String,
  symbol : String,
) -> Unit {
  match gtk_symbol_chrome(btn.as_gtk_widget(), symbol) {
    Some(icon) if !title.is_empty() => {
      let row = @Gtk.Box::new(@Gtk.Orientation::Horizontal, 6)
      row.set_halign(@Gtk.Align::Center)
      let lbl = @Gtk.Label::new(title)
      row.append(icon)
      row.append(lbl)
      btn.set_child(Some(row))
    }
    Some(icon) => btn.set_child(Some(icon))
    None => {
      btn.set_child(None)
      btn.set_label(title)
    }
  }
}

///|
fn sync_menu_button_chrome(
  mb : @Gtk.MenuButton,
  title : String,
  symbol : String,
) -> Unit {
  match gtk_symbol_chrome(mb.as_gtk_widget(), symbol) {
    Some(icon) if !title.is_empty() => {
      let row = @Gtk.Box::new(@Gtk.Orientation::Horizontal, 6)
      let lbl = @Gtk.Label::new(title)
      row.append(icon)
      row.append(lbl)
      mb.set_child(Some(row))
    }
    Some(icon) => mb.set_child(Some(icon))
    None => {
      let lbl = @Gtk.Label::new(title)
      lbl.set_halign(@Gtk.Align::Center)
      mb.set_child(Some(lbl))
    }
  }
}

///|
fn apply_button_variant(
  node : GtkNode,
  widget : @Gtk.Widget,
  variant : String,
) -> Unit {
  for cls in node.variant_classes {
    widget.remove_css_class(cls)
  }
  node.variant_classes.clear()
  match variant {
    "accent" | "primary" | "suggested" => {
      widget.add_css_class("suggested-action")
      node.variant_classes.push("suggested-action")
    }
    "danger" | "destructive" => {
      widget.add_css_class("destructive-action")
      node.variant_classes.push("destructive-action")
    }
    "plain" | "ghost" | "flat" | "borderless" => {
      widget.add_css_class("flat")
      node.variant_classes.push("flat")
    }
    "pill" => {
      widget.add_css_class("pill")
      node.variant_classes.push("pill")
    }
    "toolbar" => {
      widget.add_css_class("uin-toolbar-button")
      node.variant_classes.push("uin-toolbar-button")
    }
    _ => ()
  }
}

///|
fn clamp_double(v : Double, lo : Double, hi : Double) -> Double {
  if v < lo {
    lo
  } else if v > hi {
    hi
  } else {
    v
  }
}

///|
fn sync_progress_fraction(node : GtkNode, pb : @Gtk.ProgressBar) -> Unit {
  if node.indeterminate {
    return
  }
  let span = node.max_val - node.min_val
  let frac = if span <= 0.0 {
    0.0
  } else {
    clamp_double((node.num_val - node.min_val) / span, 0.0, 1.0)
  }
  pb.set_fraction(frac)
}

///|
fn stop_progress_pulse(node : GtkNode) -> Unit {
  match node.pulse_active {
    Some(flag) => {
      flag.val = false
      node.pulse_active = None
    }
    None => ()
  }
}

///|
fn start_progress_pulse(node : GtkNode, pb : @Gtk.ProgressBar) -> Unit {
  stop_progress_pulse(node)
  let flag : Ref[Bool] = Ref(true)
  node.pulse_active = Some(flag)
  pb.pulse()
  ignore(
    @GLib.timeout_add_full(@GLib.PRIORITY_DEFAULT_IDLE, 120U, fn() {
      if !flag.val || node.disposed {
        return false
      }
      pb.pulse()
      true
    }),
  )
}

///|
fn sync_scale_range(node : GtkNode, scale : @Gtk.Scale) -> Unit {
  let prev = node.syncing
  node.syncing = true
  let hi = if node.max_val > node.min_val {
    node.max_val
  } else {
    node.min_val + 1.0
  }
  scale.set_range(node.min_val, hi)
  let step = if node.step_val > 0.0 {
    node.step_val
  } else {
    (hi - node.min_val) / 100.0
  }
  scale.set_increments(step, step * 10.0)
  scale.set_value(clamp_double(node.num_val, node.min_val, hi))
  node.syncing = prev
}

///|
fn clear_box_children(b : @Gtk.Box) -> Unit {
  while true {
    match b.first_child() {
      Some(child) => b.remove(child)
      None => break
    }
  }
}

///|
fn attach_key_controller(node : GtkNode, widget : @Gtk.Widget) -> Unit {
  let key_ctrl = @Gtk.EventControllerKey::new()
  let sub = key_ctrl
    .connect_key_pressed(fn(_ctrl, keyval, _keycode, _state) {
      let name = normalize_gdk_key_name(keyval)
      if !name.is_empty() {
        node.emit(KeyDown(name))
      }
      false
    })
    .to_subscription(key_ctrl)
  node.subs.push(sub)
  widget.add_controller(key_ctrl)
}

///|
/// Create a new `GtkSurface` bound to an existing root `@Gtk.Box`.
///
/// Installs the semantic `UiNative` GTK4 CSS stylesheet on `root_box.display()`.
/// Pass `window~` if you want `set_window_title` to target a specific
/// `@Gtk.Window` before the box is realized.
pub fn GtkSurface::new(
  root_box : @Gtk.Box,
  window? : @Gtk.Window,
) -> GtkSurface {
  let provider = @Gtk.CssProvider::new()
  provider.load_from_string(GTK_THEME_CSS)
  @Gtk.StyleContext::add_provider_for_display(
    root_box.display(),
    provider,
    @Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION.reinterpret_as_uint(),
  )
  let root_fixed = @Gtk.Fixed::new()
  root_fixed.set_hexpand(true)
  root_fixed.set_vexpand(true)
  // The UiHost layout sizes the tree from the root allocation; a GtkFixed
  // reports its children's extents as its minimum size, so content wider or
  // taller than the window would grow the window, which grows the layout
  // viewport again (a feedback loop on X11 / Xvfb, where nothing caps the
  // window). An EXTERNAL-policy scrolled window clips instead of
  // propagating the size; it never scrolls on its own.
  let root_clip = @Gtk.ScrolledWindow::new()
  root_clip.set_policy(@Gtk.PolicyType::External, @Gtk.PolicyType::External)
  root_clip.set_has_frame(false)
  root_clip.set_hexpand(true)
  root_clip.set_vexpand(true)
  let root_viewport = @Gtk.Viewport::new(None)
  root_viewport.set_scroll_to_focus(false)
  root_viewport.set_child(Some(root_fixed))
  root_clip.set_child(Some(root_viewport))
  root_box.append(root_clip)
  let root_node = new_gtk_node(WFixed(root_fixed))
  let nodes = GtkNodeTable::new()
  nodes.set(0, root_node)
  let surface : GtkSurface = {
    root_box,
    root_fixed,
    window,
    next_id: 1,
    free_node_ids: [],
    nodes,
    testids: Map([]),
    custom_views: Map([]),
    share_handler: None,
    motion_ops: None,
    device_hub: None,
    resize_subs: [],
    device_subs: [],
    scheme_unsub: None,
    closed: false,
  }
  surface.register_system_views()
  surface
}

///|
/// Attach a `@UiHostCore.HostDeviceHub` to this GTK4 surface so viewport dimensions,
/// desktop safe-area insets (`Insets::zero()`), color scheme
/// (`gtk-application-prefer-dark-theme` / `*-dark` theme), accessibility
/// (`gtk-enable-animations`, `HighContrast` theme), layout direction, and
/// (window-backed surfaces) window active / app lifecycle state stay synchronized.
pub fn GtkSurface::attach_device_hub(
  self : GtkSurface,
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  self.device_hub = Some(hub)
  self.sync_device_hub()
  self.bind_device_observers()
  // A colour scheme the app picks (`hub.set_color_scheme`) styles GTK's own
  // chrome too, so theme colours (`@theme_fg_color` behind `ColorToken`
  // classes, symbol tints, entries, scrollbars) match the app's surfaces.
  match self.scheme_unsub {
    Some(unsub) => unsub()
    None => ()
  }
  self.scheme_unsub = Some(
    hub.on_color_scheme(fn(scheme) {
      if !self.closed {
        self.apply_color_scheme(scheme)
      }
    }),
  )
}

///|
/// Force the light (`Some(false)`) or dark (`Some(true)`) scheme for this
/// surface's GTK chrome, or go back to the theme's default (`None`); the
/// same call as `AppKitSurface::set_appearance` and
/// `UIKitSurface::set_appearance`. An attached device hub follows.
pub fn GtkSurface::set_appearance(self : GtkSurface, dark : Bool?) -> Unit {
  self.apply_color_scheme(if dark == Some(true) { Dark } else { Light })
  match self.device_hub {
    Some(hub) =>
      match dark {
        Some(d) => hub.set_color_scheme(if d { Dark } else { Light })
        None => ()
      }
    None => ()
  }
}

///|
/// Point GTK's `gtk-application-prefer-dark-theme` at `scheme` (no-op when
/// it already matches; the resulting settings notification feeds the same
/// scheme back into the hub, which ignores it).
fn GtkSurface::apply_color_scheme(
  self : GtkSurface,
  scheme : @UiHostCore.ColorScheme,
) -> Unit {
  let settings = @Gtk.Settings::get_for_display(self.root_box.display())
  let want = gtk_prefer_dark_for(scheme)
  if settings.is_dark_mode() != want {
    @LinuxRuntime.set_property_bool(
      settings, "gtk-application-prefer-dark-theme", want,
    )
  }
}

///|
/// `gtk-application-prefer-dark-theme` for an app colour scheme.
fn gtk_prefer_dark_for(scheme : @UiHostCore.ColorScheme) -> Bool {
  scheme is Dark
}

///|
fn GtkSurface::sync_device_hub(self : GtkSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  let (w, h, scale) = self.viewport_size()
  hub.set_dimensions({ width: w, height: h, scale, })
  hub.set_safe_area(@UiHostCore.Insets::zero())
  self.sync_device_hub_env()
}

///|
/// Push the GTK settings-derived environment (color scheme, accessibility,
/// direction) and the window lifecycle state into the attached hub.
fn GtkSurface::sync_device_hub_env(self : GtkSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  let settings = @Gtk.Settings::get_for_display(self.root_box.display())
  let theme_name = gtk_effective_theme_name(
    @LinuxRuntime.get_property_string(settings, "gtk-theme-name").unwrap_or(""),
    @GLib.getenv("GTK_THEME"),
  )
  hub.set_color_scheme(
    gtk_color_scheme_for(prefer_dark=settings.is_dark_mode(), theme_name~),
  )
  hub.set_accessibility({
    ..hub.state().accessibility,
    reduce_motion: settings.is_reduce_motion_enabled(),
    high_contrast: gtk_theme_is_high_contrast(theme_name),
  })
  hub.set_layout_direction(gtk_layout_direction_for(self.root_box.direction()))
  self.sync_device_hub_window_state()
}

///|
/// Push `GtkWindow` `is-active` / `suspended` / `visible` into the attached
/// hub. Surfaces without a window have no lifecycle and leave it untouched.
fn GtkSurface::sync_device_hub_window_state(self : GtkSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  guard self.window is Some(win) else { return }
  let active = win.is_active()
  hub.set_window_active(active)
  hub.set_app_state(
    gtk_app_state_for(
      visible=win.visible(),
      suspended=win.is_suspended(),
      active~,
    ),
  )
}

///|
/// Subscribe to the GTK signals backing `sync_device_hub_env`: `GtkSettings`
/// theme / dark / animation notifications, root `direction-changed`, and the
/// window's `is-active` / `suspended` / `visible` notifications. Cancelled
/// by `close`.
fn GtkSurface::bind_device_observers(self : GtkSurface) -> Unit {
  if !self.device_subs.is_empty() {
    return
  }
  let settings = @Gtk.Settings::get_for_display(self.root_box.display())
  for
    detail in [
      "gtk-application-prefer-dark-theme", "gtk-theme-name", "gtk-enable-animations",
    ] {
    self.device_subs.push(
      settings
      .connect_notify(detail~, fn(_s, _p) {
        if !self.closed {
          self.sync_device_hub_env()
        }
      })
      .to_subscription(settings),
    )
  }
  self.device_subs.push(
    self.root_box
    .connect_direction_changed(fn(_w, _prev) {
      if !self.closed {
        self.sync_device_hub_env()
      }
    })
    .to_subscription(self.root_box),
  )
  match self.window {
    Some(win) =>
      for detail in ["is-active", "suspended", "visible"] {
        self.device_subs.push(
          win
          .connect_notify(detail~, fn(_w, _p) {
            if !self.closed {
              self.sync_device_hub_window_state()
            }
          })
          .to_subscription(win),
        )
      }
    None => ()
  }
}

///|
/// GTK has no portal-level color scheme before 4.20: dark is either the
/// `gtk-application-prefer-dark-theme` setting or a `*-dark` theme variant
/// (`Adwaita-dark`, `Theme:dark`).
fn gtk_color_scheme_for(
  prefer_dark~ : Bool,
  theme_name~ : String,
) -> @UiHostCore.ColorScheme {
  let lower = theme_name.to_lower()
  if prefer_dark || lower.has_suffix("-dark") || lower.has_suffix(":dark") {
    Dark
  } else {
    Light
  }
}

///|
/// The theme GTK styles with: `GTK_THEME` (`Adwaita:dark`, `Adwaita-dark`)
/// overrides the `gtk-theme-name` setting when set.
fn gtk_effective_theme_name(setting : String, env : String?) -> String {
  match env {
    Some(t) if !t.is_empty() => t
    _ => setting
  }
}

///|
/// `HighContrast` / `HighContrastInverse` are the GTK high-contrast themes.
fn gtk_theme_is_high_contrast(theme_name : String) -> Bool {
  theme_name.to_lower().contains("highcontrast")
}

///|
/// Map a resolved `GtkTextDirection` (`gtk_widget_get_direction` already falls
/// back to the default direction) onto `LayoutDirection`.
fn gtk_layout_direction_for(
  dir : @Gtk.TextDirection,
) -> @UiHostCore.LayoutDirection {
  match dir {
    Rtl => Rtl
    _ => Ltr
  }
}

///|
/// Map `GtkWindow` visibility onto `AppLifecycleState`: a hidden or
/// suspended (minimized / fully occluded) window is `Background`, the active
/// window is `Active`, and a visible window that lost focus is `Inactive`.
fn gtk_app_state_for(
  visible~ : Bool,
  suspended~ : Bool,
  active~ : Bool,
) -> @UiHostCore.AppLifecycleState {
  if !visible || suspended {
    Background
  } else if active {
    Active
  } else {
    Inactive
  }
}

///|
/// Return the root node handle (`0`).
pub fn GtkSurface::root_id(self : GtkSurface) -> Int32 {
  ignore(self)
  0
}

///|
/// Look up the underlying `@Gtk.Widget` for a live node handle.
pub fn GtkSurface::widget_of(self : GtkSurface, id : Int32) -> @Gtk.Widget? {
  self.nodes.get(id).map(fn(n) { n.outer_widget() })
}

///|
/// Look up a live node handle by its `testid` prop.
pub fn GtkSurface::node_by_testid(self : GtkSurface, testid : String) -> Int32? {
  self.testids.get(testid)
}

///|
/// Click the node with `testid`: buttons get `Press` (what their
/// "clicked" handler emits), other pressables `PressIn` / `Press` /
/// `PressOut`, all delivered synchronously. `false` when no node has that
/// test id. For smoke tests and automation.
pub fn GtkSurface::click_testid(self : GtkSurface, testid : String) -> Bool {
  guard self.testids.get(testid) is Some(id) else { return false }
  guard self.nodes.get(id) is Some(node) else { return false }
  match node.widget {
    // `gtk_widget_activate` on a GtkButton only emits "clicked" after a
    // 250 ms activate timeout; deliver the press synchronously like the
    // other hosts so a caller can observe its effect right away.
    WButton(_) | WRowButton(_, _) | WPopover(_, _, _) => node.emit(Press)
    _ => {
      node.emit(PressIn)
      node.emit(Press)
      node.emit(PressOut)
    }
  }
  true
}

///|
/// Disconnect all GTK4 signal handlers and timers owned by this surface.
pub fn GtkSurface::close(self : GtkSurface) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  match self.scheme_unsub {
    Some(unsub) => unsub()
    None => ()
  }
  self.scheme_unsub = None
  for sub in self.resize_subs {
    sub.cancel()
  }
  self.resize_subs.clear()
  for sub in self.device_subs {
    sub.cancel()
  }
  self.device_subs.clear()
  self.nodes.each(fn(_id, node) {
    node.disposed = true
    node.listener = None
    stop_progress_pulse(node)
    for sub in node.subs {
      sub.cancel()
    }
    node.subs.clear()
    for sub in node.item_subs {
      sub.cancel()
    }
    node.item_subs.clear()
    cleanup_gtk_node_tracked_and_css(node)
    match node.widget {
      WPopover(_, pop, _) => pop.unparent()
      _ => ()
    }
  })
  self.nodes.clear()
  self.free_node_ids.clear()
  self.testids.clear()
}

///|
fn GtkSurface::alloc_node_id(self : GtkSurface) -> Int32 {
  if !self.free_node_ids.is_empty() {
    self.free_node_ids.pop().unwrap()
  } else {
    let id = self.next_id
    self.next_id += 1
    id
  }
}
