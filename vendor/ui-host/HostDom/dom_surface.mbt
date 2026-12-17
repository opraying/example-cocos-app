///|
priv enum DomWidgetKind {
  DContainer(@Dom.Element)
  DDivider(@Dom.Element)
  DPopover(@Dom.Element, @Dom.Element, @Dom.Element) // wrap, trigger btn, panel
  DText(@Dom.Element)
  DIcon(@Dom.Element)
  DButton(@Dom.Element)
  DRowButton(@Dom.Element)
  DLink(@Dom.Element)
  DForm(@Dom.Element)
  DCheckbox(@Dom.Element, @Dom.Element, @Dom.Element) // label, input, span
  DSwitch(@Dom.Element, @Dom.Element, @Dom.Element) // label, input, span
  DSegmented(@Dom.Element, Array[(String, @Dom.Element)])
  DMenuButton(@Dom.Element, @Dom.Element, @Dom.Element) // wrap, trigger btn, popup
  DInput(@Dom.Element)
  DSlider(@Dom.Element)
  DProgress(@Dom.Element)
}

///|
priv struct DomNode {
  kind : @UiHostCore.NativeKind
  mut widget : DomWidgetKind
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  subs : Array[@JsRuntime.Subscription]
  tracked_subs : Array[@JsRuntime.Subscription]
  item_subs : Array[@JsRuntime.Subscription]
  dismiss_subs : Array[@JsRuntime.Subscription]
  mut syncing : Bool
  mut disposed : Bool
  mut hidden : Bool
  mut layout_display : String
  mut hover_enabled : Bool
  mut zoom_enabled : Bool
  mut pan_enabled : Bool
  mut pan_threshold : Double
  mut pointer_down_active : Bool
  mut down_x : Double
  mut down_y : Double
  mut suppress_next_click : Bool
  /// `input_enabled`: the node emits one `HostEvent::input` stream
  mut input_enabled : Bool
  mut input_wheel : @UiHostCore.WheelCapture
  mut input : @UiHostCore.InputStream?
  mut tracked_states : UInt32
  mut title : String
  mut symbol : String
  mut selected : String
  mut min_val : Double
  mut max_val : Double
  mut num_val : Double
  mut indeterminate : Bool
  mut menu_open : Bool
  mut surface_class : String?
  mut role_class : String?
  mut color_class : String?
  mut variant_class : String?
  mut last_user_class : String
  mut is_adopted : Bool
  mut is_composing : Bool
  mut testid : String
  mut pre_hydration_val : String?
  mut pre_hydration_checked : Bool?
}

///|
priv struct StagedDomNode {
  kind : @UiHostCore.NativeKind
  mut parent : Int32?
  children : Array[Int32]
  props : Array[@UiHostCore.HostProp]
  mut listener : ((@UiHostCore.HostEvent) -> Unit)?
  custom_el : @Dom.Element?
}

///|
fn new_staged_dom_node(
  kind : @UiHostCore.NativeKind,
  custom_el? : @Dom.Element,
) -> StagedDomNode {
  { kind, parent: None, children: [], props: [], listener: None, custom_el, }
}

///|
/// Semantic HTML5 / Browser DOM host surface for `opraying/ui-native`.
pub struct DomNativeSurface {
  priv doc : @Dom.Document
  priv container : @Dom.Element
  priv css_native : Bool
  priv mut next_id : Int32
  priv nodes : Map[Int32, DomNode]
  priv testids : Map[String, Int32]
  priv custom_views : Map[String, @UiHostCore.HostCustomViewSpec[Int32]]
  priv mut motion_ops : @HostDriverCore.HostMotionOps[Int32]?
  priv mut device_hub : @UiHostCore.HostDeviceHub?
  priv env_unsubs : Array[() -> Unit]
  priv mut adopt_el_override : @Dom.Element?
  priv mut hydrating : Bool
  priv mut defer_button_label : Bool
  priv staged_nodes : Map[Int32, StagedDomNode]
  priv mut closed : Bool
}

///|
fn DomNode::outer_el(self : DomNode) -> @Dom.Element {
  match self.widget {
    DContainer(el) => el
    DDivider(el) => el
    DPopover(wrap, _, _) => wrap
    DText(el) => el
    DIcon(el) => el
    DButton(el) => el
    DRowButton(el) => el
    DLink(el) => el
    DForm(el) => el
    DCheckbox(lbl, _, _) => lbl
    DSwitch(lbl, _, _) => lbl
    DSegmented(el, _) => el
    DMenuButton(wrap, _, _) => wrap
    DInput(el) => el
    DSlider(el) => el
    DProgress(el) => el
  }
}

///|
fn DomNode::child_host_el(self : DomNode) -> @Dom.Element {
  match self.widget {
    DPopover(_, _, panel) => panel
    _ => self.outer_el()
  }
}

///|
fn DomNode::focus_el(self : DomNode) -> @Dom.Element {
  match self.widget {
    DCheckbox(_, inp, _) | DSwitch(_, inp, _) => inp
    DPopover(_, btn, _) | DMenuButton(_, btn, _) => btn
    _ => self.outer_el()
  }
}

///|
fn DomNode::emit(self : DomNode, ev : @UiHostCore.HostEvent) -> Unit {
  if self.disposed || self.syncing {
    return
  }
  match self.listener {
    Some(cb) => cb(ev)
    None => ()
  }
}

///|
extern "js" fn set_attr_if_changed_js(
  el : @JsRuntime.Any,
  name : String,
  value : String,
) -> Unit =
  #|(el, name, value) => {
  #|  try {
  #|    if (!el || typeof el.setAttribute !== "function") return;
  #|    if (typeof el.getAttribute === "function" && el.getAttribute(name) === value) return;
  #|    el.setAttribute(name, value);
  #|  } catch (_e) {}
  #|}

///|
extern "js" fn remove_attr_if_present_js(
  el : @JsRuntime.Any,
  name : String,
) -> Unit =
  #|(el, name) => {
  #|  try {
  #|    if (!el || typeof el.removeAttribute !== "function") return;
  #|    if (typeof el.hasAttribute === "function") {
  #|      if (!el.hasAttribute(name)) return;
  #|    } else if (typeof el.getAttribute === "function" && el.getAttribute(name) === null) {
  #|      return;
  #|    }
  #|    el.removeAttribute(name);
  #|  } catch (_e) {}
  #|}

///|
extern "js" fn set_style_if_changed_js(
  el : @JsRuntime.Any,
  prop : String,
  value : String,
) -> Unit =
  #|(el, prop, value) => {
  #|  const s = el && el.style;
  #|  if (s && s[prop] !== value) s[prop] = value;
  #|}

///|
extern "js" fn set_text_if_changed_js(
  el : @JsRuntime.Any,
  value : String,
) -> Unit =
  #|(el, value) => {
  #|  if (el && el.textContent !== value) el.textContent = value;
  #|}

///|
extern "js" fn add_class_fast_js(el : @JsRuntime.Any, cls : String) -> Unit =
  #|(el, cls) => {
  #|  const cl = el && el.classList;
  #|  if (!cl) return;
  #|  if (typeof cl.contains === "function" && cl.contains(cls)) return;
  #|  cl.add(cls);
  #|}

///|
extern "js" fn remove_class_fast_js(el : @JsRuntime.Any, cls : String) -> Unit =
  #|(el, cls) => {
  #|  const cl = el && el.classList;
  #|  if (!cl) return;
  #|  if (typeof cl.contains === "function" && !cl.contains(cls)) return;
  #|  cl.remove(cls);
  #|}

///|
extern "js" fn dom_append_child_js(
  parent : @JsRuntime.Any,
  child : @JsRuntime.Any,
) -> Unit =
  #|(parent, child) => {
  #|  if (parent && child) parent.appendChild(child);
  #|}

///|
extern "js" fn dom_insert_before_js(
  parent : @JsRuntime.Any,
  child : @JsRuntime.Any,
  anchor : @JsRuntime.Any,
) -> Unit =
  #|(parent, child, anchor) => {
  #|  if (!parent || !child) return;
  #|  try {
  #|    parent.insertBefore(child, anchor);
  #|  } catch (_e) {
  #|    parent.appendChild(child);
  #|  }
  #|}

///|
extern "js" fn dom_remove_if_connected_js(el : @JsRuntime.Any) -> Unit =
  #|(el) => {
  #|  if (!el) return;
  #|  if (el.nodeType === 1) {
  #|    if (el.isConnected) el.remove();
  #|  } else if (typeof el.remove === "function") {
  #|    el.remove();
  #|  }
  #|}

///|
extern "js" fn sync_user_classes_js(
  el : @JsRuntime.Any,
  prev : String,
  next : String,
  is_fresh : Bool,
) -> Unit =
  #|(el, prev, next, isFresh) => {
  #|  if (!el || prev === next) return;
  #|  const cl = el.classList;
  #|  if (!prev) {
  #|    const isStrClass = typeof el.className === "string";
  #|    if (isFresh && isStrClass && el.nodeType === 1) {
  #|      if (!next) return;
  #|      const cur = el.className;
  #|      el.className = cur ? cur + " " + next : next;
  #|      return;
  #|    }
  #|    const clean = next.trim();
  #|    if (!clean) return;
  #|    const cur = isStrClass ? el.className : "";
  #|    if (isStrClass && (cur === clean || cur.endsWith(" " + clean))) return;
  #|    const rawToks = clean.split(/\s+/);
  #|    const missing = [];
  #|    const seen = new Set();
  #|    for (let i = 0; i < rawToks.length; i++) {
  #|      const t = rawToks[i];
  #|      if (!t || seen.has(t)) continue;
  #|      seen.add(t);
  #|      if (!cl || typeof cl.contains !== "function" || !cl.contains(t)) {
  #|        missing.push(t);
  #|      }
  #|    }
  #|    if (missing.length === 0) return;
  #|    if (isStrClass && el.nodeType === 1 && cur.indexOf(" ") === -1) {
  #|      el.className = cur ? cur + " " + missing.join(" ") : missing.join(" ");
  #|      return;
  #|    }
  #|    if (!cl) return;
  #|    for (let i = 0; i < missing.length; i++) {
  #|      cl.add(missing[i]);
  #|    }
  #|    return;
  #|  }
  #|  if (!cl) return;
  #|  const prevArr = prev.trim() ? prev.trim().split(/\s+/) : [];
  #|  const nextArr = next.trim() ? next.trim().split(/\s+/) : [];
  #|  const prevSet = new Set(prevArr);
  #|  const nextSet = new Set(nextArr);
  #|  for (let i = 0; i < prevArr.length; i++) {
  #|    const c = prevArr[i];
  #|    if (c && !nextSet.has(c)) cl.remove(c);
  #|  }
  #|  for (let i = 0; i < nextArr.length; i++) {
  #|    const c = nextArr[i];
  #|    if (c && !prevSet.has(c)) cl.add(c);
  #|  }
  #|}

///|
extern "js" fn button_label_matches_js(
  btn : @JsRuntime.Any,
  glyph : String,
  title : String,
) -> Bool =
  #|(btn, glyph, title) => {
  #|  if (!btn || !btn.childNodes) return false;
  #|  const kids = btn.childNodes;
  #|  const isGlyphSpan = (n) =>
  #|    n &&
  #|    n.tagName === "SPAN" &&
  #|    n.className === "uin-icon" &&
  #|    typeof n.getAttribute === "function" &&
  #|    n.getAttribute("aria-hidden") === "true" &&
  #|    n.textContent === glyph;
  #|  const isTitleSpan = (n) =>
  #|    n &&
  #|    n.tagName === "SPAN" &&
  #|    !n.className &&
  #|    (typeof n.hasAttribute !== "function" || !n.hasAttribute("aria-hidden")) &&
  #|    n.textContent === title;
  #|  if (!glyph && !title) return kids.length === 0;
  #|  if (!glyph && title) return kids.length === 1 && isTitleSpan(kids[0]);
  #|  if (glyph && !title) return kids.length === 1 && isGlyphSpan(kids[0]);
  #|  return kids.length === 2 && isGlyphSpan(kids[0]) && isTitleSpan(kids[1]);
  #|}

///|
fn set_attr_safe(el : @Dom.Element, name : String, value : String) -> Unit {
  set_attr_if_changed_js(el.as_any(), name, value)
}

///|
fn remove_attr_safe(el : @Dom.Element, name : String) -> Unit {
  remove_attr_if_present_js(el.as_any(), name)
}

///|
extern "js" fn set_style_prop(
  style : @JsRuntime.Any,
  prop : String,
  value : String,
) -> Unit =
  #|(style, prop, value) => {
  #|  if (style && style[prop] !== value) style[prop] = value;
  #|}

///|
fn set_style(el : @Dom.Element, prop : String, value : String) -> Unit {
  set_style_if_changed_js(el.as_any(), prop, value)
}

///|
fn add_class(el : @Dom.Element, cls : String) -> Unit {
  if cls.is_empty() {
    return
  }
  add_class_fast_js(el.as_any(), cls)
}

///|
fn remove_class(el : @Dom.Element, cls : String) -> Unit {
  if cls.is_empty() {
    return
  }
  remove_class_fast_js(el.as_any(), cls)
}

///|
fn replace_dom_class(
  el : @Dom.Element,
  prev : String?,
  next : String?,
) -> String? {
  match prev {
    Some(old_cls) if next != Some(old_cls) => remove_class(el, old_cls)
    _ => ()
  }
  match next {
    Some(new_cls) if prev != Some(new_cls) => add_class(el, new_cls)
    _ => ()
  }
  next
}

///|
extern "js" fn create_el_fast_js(
  doc : @JsRuntime.Any,
  tag : String,
) -> @Dom.Element =
  #|(doc, tag) => doc.createElement(tag)

///|
extern "js" fn create_el_with_class_js(
  doc : @JsRuntime.Any,
  tag : String,
  cls : String,
) -> @Dom.Element =
  #|(doc, tag, cls) => {
  #|  const el = doc.createElement(tag);
  #|  if (cls) {
  #|    if (el.nodeType === 1) el.className = cls;
  #|    else if (el.classList) {
  #|      const toks = cls.split(" ");
  #|      for (let i = 0; i < toks.length; i++) if (toks[i]) el.classList.add(toks[i]);
  #|    } else el.className = cls;
  #|  }
  #|  return el;
  #|}

///|
fn create_el_or_abort(doc : @Dom.Document, tag : String) -> @Dom.Element {
  create_el_fast_js(doc.as_any(), tag)
}

///|
fn create_el_with_class(
  doc : @Dom.Document,
  tag : String,
  cls : String,
) -> @Dom.Element {
  create_el_with_class_js(doc.as_any(), tag, cls)
}

///|
fn DomNativeSurface::take_adopted_or_create_el(
  self : DomNativeSurface,
  tag : String,
) -> @Dom.Element {
  match self.adopt_el_override {
    Some(el) => {
      self.adopt_el_override = None
      return el
    }
    None => ()
  }
  create_el_or_abort(self.doc, tag)
}

///|
extern "js" fn dom_str_prop_js(el : @JsRuntime.Any, name : String) -> String =
  #|(el, name) => (el && el[name] !== undefined && el[name] !== null ? String(el[name]) : "")

///|
extern "js" fn dom_bool_prop_js(el : @JsRuntime.Any, name : String) -> Bool =
  #|(el, name) => !!(el && el[name])

///|
extern "js" fn dom_clone_el_swap_js(
  from_el : @JsRuntime.Any,
  to_el : @JsRuntime.Any,
  copy_type : Bool,
) -> Unit =
  #|(fromEl, toEl, copyType) => {
  #|  if (!fromEl || !toEl) return;
  #|  toEl.className = fromEl.className || "";
  #|  if (fromEl.style && toEl.style && fromEl.style.cssText) {
  #|    toEl.style.cssText = fromEl.style.cssText;
  #|  }
  #|  if (fromEl.attributes) {
  #|    for (let i = 0; i < fromEl.attributes.length; i++) {
  #|      const a = fromEl.attributes[i];
  #|      if (!a || a.name === "class" || a.name === "style") continue;
  #|      if (!copyType && a.name === "type") continue;
  #|      try { toEl.setAttribute(a.name, a.value); } catch (_) {}
  #|    }
  #|  }
  #|  if ("value" in fromEl && "value" in toEl && typeof fromEl.value === "string") {
  #|    toEl.value = fromEl.value;
  #|  }
  #|  while (fromEl.firstChild) {
  #|    toEl.appendChild(fromEl.firstChild);
  #|  }
  #|  if (fromEl.parentNode) {
  #|    fromEl.parentNode.replaceChild(toEl, fromEl);
  #|  }
  #|}

///|
fn read_dom_input_value(el : @Dom.Element) -> String {
  let v = el.as_any().get_prop("value")
  if @JsRuntime.is_nullish(v) {
    ""
  } else {
    v.to_string()
  }
}

///|
fn attach_dom_ime_listeners(
  el : @Dom.Element,
  is_composing : () -> Bool,
  set_composing : (Bool) -> Unit,
  on_edit : (String) -> Unit,
) -> Array[@JsRuntime.Subscription] {
  [
    el.on("compositionstart", fn(_ev) { set_composing(true) }),
    el.on("compositionend", fn(_ev) {
      set_composing(false)
      on_edit(read_dom_input_value(el))
    }),
    el.on("blur", fn(_ev) { set_composing(false) }),
    el.on("input", fn(_ev) {
      if !is_composing() {
        on_edit(read_dom_input_value(el))
      }
    }),
  ]
}

///|
fn set_dom_input_value_preserving_selection(
  doc : @Dom.Document,
  el : @Dom.Element,
  next_val : String,
) -> Bool {
  let cur = read_dom_input_value(el)
  if cur == next_val {
    return false
  }
  let doc_any = doc.as_any()
  let active_any = doc_any.get_prop("activeElement")
  let el_any = el.as_any()
  let is_focused = !@JsRuntime.is_nullish(active_any) && active_any == el_any
  let mut sel_start : Int32 = -1
  let mut sel_end : Int32 = -1
  if is_focused {
    let ss = el_any.get_prop("selectionStart")
    let se = el_any.get_prop("selectionEnd")
    if !@JsRuntime.is_nullish(ss) && !@JsRuntime.is_nullish(se) {
      sel_start = @JsRuntime.from_any(ss)
      sel_end = @JsRuntime.from_any(se)
    }
  }
  el_any.set_prop("value", @JsRuntime.any(next_val))
  if is_focused && sel_start >= 0 && sel_end >= 0 {
    let max_len = next_val.length()
    let clamped_start = if sel_start > max_len { max_len } else { sel_start }
    let clamped_end = if sel_end > max_len { max_len } else { sel_end }
    if !@JsRuntime.is_nullish(el_any.get_prop("setSelectionRange")) {
      ignore(
        el_any.call("setSelectionRange", [
          @JsRuntime.any(clamped_start),
          @JsRuntime.any(clamped_end),
        ]),
      )
    }
  }
  true
}

///|
fn upsert_style_element(
  doc : @Dom.Document,
  id : String,
  css : String,
  tw_attr~ : Bool = false,
) -> Unit {
  let existing = doc.get_element_by_id(id) catch { _ => None }
  match existing {
    Some(el) => {
      el.set_text_content(css)
      return
    }
    None => ()
  }
  let style_el = doc.create_element("style") catch { _ => return }
  set_attr_safe(style_el, "id", id)
  if tw_attr {
    set_attr_safe(style_el, "data-uin-tw", "1")
  }
  style_el.set_text_content(css)
  let head_any = doc.as_any().get_prop("head")
  if !@JsRuntime.is_nullish(head_any) {
    ignore(head_any.call("appendChild", [style_el.as_any()]))
  } else {
    match doc.document_element() {
      Some(root_el) =>
        ignore(root_el.append_child(style_el.as_node())) catch {
          _ => ()
        }
      None => ()
    }
  }
}

///|
fn ensure_theme_stylesheet(
  doc : @Dom.Document,
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
) -> Unit {
  let existing = doc.get_element_by_id(DOM_STYLE_ELEMENT_ID) catch { _ => None }
  if existing is Some(_) {
    return
  }
  upsert_style_element(doc, DOM_STYLE_ELEMENT_ID, dom_theme_css(viewport_mode~))
}

///|
fn new_dom_node(
  kind : @UiHostCore.NativeKind,
  widget : DomWidgetKind,
) -> DomNode {
  {
    kind,
    widget,
    listener: None,
    subs: [],
    tracked_subs: [],
    item_subs: [],
    dismiss_subs: [],
    syncing: false,
    disposed: false,
    hidden: false,
    layout_display: "",
    hover_enabled: false,
    zoom_enabled: false,
    pan_enabled: false,
    pan_threshold: 10.0,
    pointer_down_active: false,
    down_x: 0.0,
    down_y: 0.0,
    suppress_next_click: false,
    input_enabled: false,
    input_wheel: Horizontal,
    input: None,
    tracked_states: 0U,
    title: "",
    symbol: "",
    selected: "",
    min_val: 0.0,
    max_val: 1.0,
    num_val: 0.0,
    indeterminate: false,
    menu_open: false,
    surface_class: None,
    role_class: None,
    color_class: None,
    variant_class: None,
    last_user_class: "",
    is_adopted: false,
    is_composing: false,
    testid: "",
    pre_hydration_val: None,
    pre_hydration_checked: None,
  }
}

///|
fn dom_surface_class(tok : @UiHostCore.SurfaceToken) -> String? {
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
fn dom_role_class(role : @UiHostCore.TextRole) -> String {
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
fn dom_color_class(color : @UiHostCore.ColorToken) -> String {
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
fn dom_variant_class(variant : String) -> String? {
  match variant {
    "accent" | "primary" | "suggested" => Some("uin-button-accent")
    "danger" | "destructive" => Some("uin-button-danger")
    "plain" | "ghost" | "flat" | "borderless" => Some("uin-button-plain")
    _ => None
  }
}

///|
fn dom_font_weight_css(w : @UiHostCore.FontWeight) -> String {
  match w {
    Regular => "400"
    Medium => "500"
    Semibold => "600"
    Bold => "700"
  }
}

///|
fn px(v : Double) -> String {
  "\{v}px"
}

///|
fn dom_grid_tracks_css(tracks : Array[@UiHostCore.GridTrack]) -> String {
  @UiHostCore.grid_tracks_to_css(tracks)
}

///|
fn dom_justify_css(j : @UiHostCore.Justify) -> String {
  match j {
    Start => "flex-start"
    Center => "center"
    End => "flex-end"
    SpaceBetween => "space-between"
    SpaceAround => "space-around"
    SpaceEvenly => "space-evenly"
  }
}

///|
fn dom_wrap_css(w : @UiHostCore.WrapMode) -> String {
  match w {
    NoWrap => "nowrap"
    Wrap => "wrap"
  }
}

///|
fn render_button_label(
  doc : @Dom.Document,
  btn : @Dom.Element,
  title : String,
  symbol : String,
) -> Unit {
  let glyph = if !symbol.is_empty() { sf_symbol_to_glyph(symbol) } else { "" }
  if !button_label_matches_js(btn.as_any(), glyph, title) {
    btn.set_text_content("")
    if !glyph.is_empty() {
      let icon_span = create_el_or_abort(doc, "span")
      icon_span.set_class_name("uin-icon")
      set_attr_safe(icon_span, "aria-hidden", "true")
      icon_span.set_text_content(glyph)
      ignore(btn.append_child(icon_span.as_node())) catch {
        _ => ()
      }
    }
    if !title.is_empty() {
      let lbl_span = create_el_or_abort(doc, "span")
      lbl_span.set_text_content(title)
      ignore(btn.append_child(lbl_span.as_node())) catch {
        _ => ()
      }
    }
  }
  if !title.is_empty() {
    set_attr_safe(btn, "aria-label", title)
  } else if !symbol.is_empty() {
    set_attr_safe(btn, "aria-label", symbol)
  }
}

///|
fn sync_dom_progress(node : DomNode, el : @Dom.Element) -> Unit {
  if node.indeterminate {
    remove_attr_safe(el, "value")
    remove_attr_safe(el, "aria-valuenow")
  } else {
    let span = node.max_val - node.min_val
    let max_attr = if span > 0.0 { span } else { 1.0 }
    let shifted = node.num_val - node.min_val
    let clamped = if shifted < 0.0 {
      0.0
    } else if shifted > max_attr {
      max_attr
    } else {
      shifted
    }
    set_attr_safe(el, "max", max_attr.to_string())
    set_attr_safe(el, "value", clamped.to_string())
    set_attr_safe(el, "aria-valuemin", node.min_val.to_string())
    set_attr_safe(el, "aria-valuemax", node.max_val.to_string())
    set_attr_safe(el, "aria-valuenow", node.num_val.to_string())
  }
}

///|
fn clear_dismiss_subs(node : DomNode) -> Unit {
  for sub in node.dismiss_subs {
    sub.cancel()
  }
  node.dismiss_subs.clear()
}

///|
fn install_outside_dismiss(
  doc : @Dom.Document,
  node : DomNode,
  wrap : @Dom.Element,
  on_dismiss : () -> Unit,
) -> Unit {
  clear_dismiss_subs(node)
  let sub_key = doc.on("keydown", fn(ev) {
    let key_any = @JsRuntime.any(ev).get_prop("key")
    if !@JsRuntime.is_nullish(key_any) && key_any.to_string() == "Escape" {
      on_dismiss()
    }
  })
  let sub_ptr = doc.on("pointerdown", fn(ev) {
    let target_any = @JsRuntime.any(ev).get_prop("target")
    if @JsRuntime.is_nullish(target_any) {
      return
    }
    let contained = wrap.as_any().call("contains", [target_any])
    if @JsRuntime.from_any(contained) == false {
      on_dismiss()
    }
  })
  node.dismiss_subs.push(sub_key)
  node.dismiss_subs.push(sub_ptr)
}

///|
/// Create a new `DomNativeSurface` bound to `doc` and `container`.
///
/// Injects the semantic `opraying/ui-native` CSS theme stylesheet once per
/// document and configures `container` as the root flex container.
pub fn DomNativeSurface::new(
  doc : @Dom.Document,
  container : @Dom.Element,
  css_native~ : Bool = false,
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
) -> DomNativeSurface {
  ensure_theme_stylesheet(doc, viewport_mode~)
  add_class(container, "uin-root")
  let root_node = new_dom_node(
    @UiHostCore.NativeKind::Root,
    DContainer(container),
  )
  let nodes : Map[Int32, DomNode] = Map([])
  nodes[0] = root_node
  let surface : DomNativeSurface = {
    doc,
    container,
    css_native,
    next_id: 1,
    nodes,
    testids: Map([]),
    custom_views: Map([]),
    motion_ops: None,
    device_hub: None,
    env_unsubs: [],
    adopt_el_override: None,
    hydrating: false,
    defer_button_label: false,
    staged_nodes: Map([]),
    closed: false,
  }
  surface.register_system_views()
  surface
}

///|
/// Create a CSS-Native `DomNativeSurface` that applies Tailwind utility classes
/// directly via DOM `classList` diffing instead of JS runtime style cascades.
pub fn DomNativeSurface::new_css_native(
  doc : @Dom.Document,
  container : @Dom.Element,
  css? : String,
  viewport_mode~ : @UiHostCore.WebViewportMode = Document,
) -> DomNativeSurface {
  let surface = DomNativeSurface::new(
    doc,
    container,
    css_native=true,
    viewport_mode~,
  )
  match css {
    Some(sheet) => surface.apply_css_stylesheet(sheet)
    None => ()
  }
  surface
}

///|
/// Idempotently install or update the compiled Tailwind / custom CSS stylesheet
/// in `<head>` (`#opraying-ui-native-tw-styles`).
pub fn DomNativeSurface::apply_css_stylesheet(
  self : DomNativeSurface,
  css : String,
) -> Unit {
  upsert_style_element(self.doc, DOM_TW_STYLE_ELEMENT_ID, css, tw_attr=true)
}

///|
/// Build a `@HostDriverCore.HostOps[Int32]` table for CSS-Native mode without binding
/// `apply_visuals` or `apply_layout`, enabling `moonc` DCE of Taffy & FabricStyle.
pub fn DomNativeSurface::host_ops_css_native(
  self : DomNativeSurface,
) -> @HostDriverCore.HostOps[Int32] {
  @HostDriverCore.HostOps::make(
    root_node=fn() { 0 },
    create_node=fn(kind) { self.create_node(kind) },
    insert_before=fn(parent, child, anchor) {
      self.insert_before(parent, child, anchor)
    },
    detach_node=fn(child) { self.detach_node(child) },
    destroy_node=fn(id) { self.destroy_node(id) },
    set_prop=fn(id, prop) { self.set_prop(id, prop) },
    set_listener=fn(id, cb) { self.set_listener(id, cb) },
    run_host_effect=fn(kind, target, arg) {
      self.run_host_effect(kind, target, arg)
    },
    set_window_title=fn(title) { self.doc.set_title(title) },
    schedule_flush=fn(flush_cb) {
      @JsRuntime.queue_microtask(
        @JsRuntime.from_fn0(fn() { if !self.closed { flush_cb() } }),
      )
    },
    schedule_frame=fn(frame_cb) { self.schedule_frame(frame_cb) },
    viewport_size=fn() { self.viewport_size() },
    custom_views=self.custom_views,
    motion?=self.motion_ops,
    surface=surface_slot.pack(self),
    engine_layout=false,
  )
}

///|
/// Attach a CSS-Native `UiHostSession[Int32]` into a browser DOM container
/// without bundling `@Taffy` or `@FabricStyle`.
pub fn mount_session_css_native(
  doc : @Dom.Document,
  container : @Dom.Element,
  device_hub? : @UiHostCore.HostDeviceHub,
  css? : String,
  setup? : (DomNativeSurface) -> Unit,
) -> (DomNativeSurface, @UiHost.UiHostSession[Int32]) {
  let surface = DomNativeSurface::new_css_native(doc, container, css?)
  match device_hub {
    Some(hub) => surface.attach_device_hub(hub)
    None => ()
  }
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new_css_native(
    surface.host_ops_css_native(),
    device?=device_hub,
  )
  (surface, session)
}

///|
/// Register a custom native view implementation (`define_view`) for
/// `NativeKind::Custom(name)`.
pub fn DomNativeSurface::define_view(
  self : DomNativeSurface,
  name : String,
  spec : @UiHostCore.HostCustomViewSpec[Int32],
) -> Unit {
  self.custom_views[name] = spec
}

///|
pub fn DomNativeSurface::has_custom_view(
  self : DomNativeSurface,
  name : String,
) -> Bool {
  self.custom_views.contains(name)
}

///|
pub fn DomNativeSurface::custom_view_names(
  self : DomNativeSurface,
) -> Array[String] {
  let names = self.custom_views.keys().collect()
  names.sort_by(String::lexical_compare)
  names
}

///|
pub impl @UiHostCore.NativeViewHost for DomNativeSurface with fn define_view(
  self,
  name,
  spec,
) {
  self.define_view(name, spec)
}

///|
pub impl @UiHostCore.NativeViewHost for DomNativeSurface with fn has_custom_view(
  self,
  name,
) {
  self.has_custom_view(name)
}

///|
pub impl @UiHostCore.NativeViewHost for DomNativeSurface with fn custom_view_names(
  self,
) {
  self.custom_view_names()
}

///|
/// Register an externally constructed `@Dom.Element` with `self` and return
/// its host node id (for use inside `HostCustomViewSpec::create` with `define_view`).
pub fn DomNativeSurface::register_view(
  self : DomNativeSurface,
  el : @Dom.Element,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  self.nodes[id] = new_dom_node(Custom("external"), DContainer(el))
  if self.hydrating {
    self.staged_nodes[id] = new_staged_dom_node(
      Custom("external"),
      custom_el=el,
    )
  }
  id
}

///|
/// Attach an optional compositor/WAAPI `MotionOps[Int32]` backend to `self`
/// (call inside `mount(..., setup=fn(surface) { ... })` before root mount).
pub fn DomNativeSurface::set_motion_ops(
  self : DomNativeSurface,
  ops : @HostDriverCore.HostMotionOps[Int32]?,
) -> Unit {
  self.motion_ops = ops
}

///|
extern "js" fn probe_browser_safe_area_js(
  doc : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(doc) => {
  #|  if (typeof globalThis.getComputedStyle !== "function" || !doc || !doc.body || typeof doc.createElement !== "function") {
  #|    return null;
  #|  }
  #|  try {
  #|    let probe = typeof doc.getElementById === "function" ? doc.getElementById("mbt-ui-native-safe-probe") : null;
  #|    if (!probe) {
  #|      probe = doc.createElement("div");
  #|      probe.setAttribute("id", "mbt-ui-native-safe-probe");
  #|      probe.className = "uin-safe-probe";
  #|      doc.body.appendChild(probe);
  #|    }
  #|    const cs = globalThis.getComputedStyle(probe);
  #|    if (!cs) return null;
  #|    const t = parseFloat(cs.paddingTop);
  #|    const r = parseFloat(cs.paddingRight);
  #|    const b = parseFloat(cs.paddingBottom);
  #|    const l = parseFloat(cs.paddingLeft);
  #|    if (!Number.isFinite(t) || !Number.isFinite(r) || !Number.isFinite(b) || !Number.isFinite(l)) {
  #|      return null;
  #|    }
  #|    return [Math.max(0, t), Math.max(0, r), Math.max(0, b), Math.max(0, l)];
  #|  } catch (_e) {
  #|    return null;
  #|  }
  #|}

///|
extern "js" fn subscribe_window_env_js(cb : () -> Unit) -> () -> Unit =
  #|(cb) => {
  #|  if (typeof globalThis.addEventListener !== "function") {
  #|    return () => {};
  #|  }
  #|  const handler = () => cb();
  #|  globalThis.addEventListener("resize", handler);
  #|  globalThis.addEventListener("orientationchange", handler);
  #|  return () => {
  #|    if (typeof globalThis.removeEventListener === "function") {
  #|      globalThis.removeEventListener("resize", handler);
  #|      globalThis.removeEventListener("orientationchange", handler);
  #|    }
  #|  };
  #|}

///|
/// Read the browser environment the hub mirrors:
/// `[dark, reduce_motion, high_contrast, rtl, hidden, focused]`. `dark` honors a
/// `data-uin-theme` override on `container` (see `set_theme`); `rtl` is the
/// container's computed `direction` (falling back to `<html dir>`).
extern "js" fn probe_browser_env_js(
  doc : @JsRuntime.Any,
  container : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(doc, container) => {
  #|  const mq = (q) => {
  #|    try {
  #|      return typeof globalThis.matchMedia === "function" && !!globalThis.matchMedia(q).matches;
  #|    } catch (_e) {
  #|      return false;
  #|    }
  #|  };
  #|  let theme = null;
  #|  try {
  #|    theme = container && typeof container.getAttribute === "function" ? container.getAttribute("data-uin-theme") : null;
  #|  } catch (_e) {}
  #|  const dark = theme === "dark" || (theme !== "light" && mq("(prefers-color-scheme: dark)"));
  #|  const reduce = mq("(prefers-reduced-motion: reduce)");
  #|  const contrast = mq("(prefers-contrast: more)") || mq("(forced-colors: active)");
  #|  let dir = "";
  #|  try {
  #|    if (container && typeof globalThis.getComputedStyle === "function") {
  #|      const cs = globalThis.getComputedStyle(container);
  #|      if (cs && typeof cs.direction === "string") dir = cs.direction;
  #|    }
  #|  } catch (_e) {}
  #|  if (!dir && doc) {
  #|    const root = doc.documentElement;
  #|    dir = (doc.dir || (root && root.dir) || "").toString();
  #|  }
  #|  const hidden = !!doc && (doc.hidden === true || doc.visibilityState === "hidden");
  #|  let focused = true;
  #|  try {
  #|    if (doc && typeof doc.hasFocus === "function") focused = !!doc.hasFocus();
  #|  } catch (_e) {}
  #|  return [dark, reduce, contrast, dir.toLowerCase() === "rtl", hidden, focused];
  #|}

///|
/// Subscribe `cb` to every browser signal `probe_browser_env_js` reads:
/// `matchMedia` changes (color scheme, reduced motion, contrast, forced colors),
/// `visibilitychange`, `pagehide` / `pageshow`, window `focus` / `blur`, and
/// `dir` / `lang` mutations on `<html>`. Returns the unsubscribe closure.
extern "js" fn subscribe_browser_env_js(
  doc : @JsRuntime.Any,
  cb : () -> Unit,
) -> () -> Unit =
  #|(doc, cb) => {
  #|  const offs = [];
  #|  const handler = () => cb();
  #|  if (typeof globalThis.matchMedia === "function") {
  #|    for (const q of ["(prefers-color-scheme: dark)", "(prefers-reduced-motion: reduce)", "(prefers-contrast: more)", "(forced-colors: active)"]) {
  #|      try {
  #|        const mql = globalThis.matchMedia(q);
  #|        if (mql && typeof mql.addEventListener === "function") {
  #|          mql.addEventListener("change", handler);
  #|          offs.push(() => mql.removeEventListener("change", handler));
  #|        } else if (mql && typeof mql.addListener === "function") {
  #|          mql.addListener(handler);
  #|          offs.push(() => mql.removeListener(handler));
  #|        }
  #|      } catch (_e) {}
  #|    }
  #|  }
  #|  if (doc && typeof doc.addEventListener === "function") {
  #|    doc.addEventListener("visibilitychange", handler);
  #|    offs.push(() => doc.removeEventListener("visibilitychange", handler));
  #|  }
  #|  if (typeof globalThis.addEventListener === "function") {
  #|    for (const t of ["pagehide", "pageshow", "focus", "blur"]) {
  #|      globalThis.addEventListener(t, handler);
  #|      offs.push(() => globalThis.removeEventListener(t, handler));
  #|    }
  #|  }
  #|  const root = doc ? doc.documentElement : null;
  #|  if (root && typeof globalThis.MutationObserver === "function") {
  #|    try {
  #|      const mo = new globalThis.MutationObserver(handler);
  #|      mo.observe(root, { attributes: true, attributeFilter: ["dir", "lang"] });
  #|      offs.push(() => mo.disconnect());
  #|    } catch (_e) {}
  #|  }
  #|  return () => {
  #|    for (const off of offs.splice(0)) {
  #|      try {
  #|        off();
  #|      } catch (_e) {}
  #|    }
  #|  };
  #|}

///|
/// Browser environment snapshot read by `probe_browser_env_js`.
priv struct DomEnvSnapshot {
  dark : Bool
  reduce_motion : Bool
  high_contrast : Bool
  rtl : Bool
  hidden : Bool
  focused : Bool
}

///|
/// Map a browser environment snapshot onto hub changes. A hidden page
/// (`visibilitychange` / `pagehide`) is `Background`; a visible page is
/// `Active` while its document has focus and `Inactive` otherwise.
fn dom_env_device_changes(
  env : DomEnvSnapshot,
  accessibility : @UiHostCore.AccessibilityState,
) -> Array[@UiHostCore.DeviceChange] {
  let app_state : @UiHostCore.AppLifecycleState = if env.hidden {
    Background
  } else if env.focused {
    Active
  } else {
    Inactive
  }
  [
    ColorScheme(if env.dark { Dark } else { Light }),
    Accessibility({
      ..accessibility,
      reduce_motion: env.reduce_motion,
      high_contrast: env.high_contrast,
    }),
    LayoutDirection(if env.rtl { Rtl } else { Ltr }),
    AppState(app_state),
    WindowActive(env.focused && !env.hidden),
  ]
}

///|
fn DomNativeSurface::read_env(self : DomNativeSurface) -> DomEnvSnapshot {
  let raw = probe_browser_env_js(self.doc.as_any(), self.container.as_any())
  let flag = fn(i : Int32) -> Bool {
    @JsRuntime.from_any(raw.get_prop(i.to_string()))
  }
  {
    dark: flag(0),
    reduce_motion: flag(1),
    high_contrast: flag(2),
    rtl: flag(3),
    hidden: flag(4),
    focused: flag(5),
  }
}

///|
extern "js" fn dom_pointer_event_coords_raw_js(
  ev : @JsRuntime.Any,
) -> @JsRuntime.Any =
  #|(ev) => {
  #|  const x = ev && typeof ev.clientX === "number" && Number.isFinite(ev.clientX) ? ev.clientX : 0;
  #|  const y = ev && typeof ev.clientY === "number" && Number.isFinite(ev.clientY) ? ev.clientY : 0;
  #|  const t = ev && typeof ev.timeStamp === "number" && Number.isFinite(ev.timeStamp) ? ev.timeStamp : 0;
  #|  return [x, y, t];
  #|}

///|
fn dom_pointer_event_coords_js(ev : @JsRuntime.Any) -> (Double, Double, Double) {
  let raw = dom_pointer_event_coords_raw_js(ev)
  let x : Double = @JsRuntime.from_any(raw.get_prop("0"))
  let y : Double = @JsRuntime.from_any(raw.get_prop("1"))
  let t : Double = @JsRuntime.from_any(raw.get_prop("2"))
  (x, y, t)
}

///|
extern "js" fn dom_wheel_zoom_raw_js(ev : @JsRuntime.Any) -> @JsRuntime.Any =
  #|(ev) => {
  #|  if (!ev || !(ev.ctrlKey || ev.metaKey)) return null;
  #|  if (typeof ev.preventDefault === "function") ev.preventDefault();
  #|  const dy = typeof ev.deltaY === "number" && Number.isFinite(ev.deltaY) ? ev.deltaY : 0;
  #|  const raw = -dy * 0.01;
  #|  const delta = Math.max(-0.5, Math.min(0.5, raw));
  #|  const x = typeof ev.clientX === "number" && Number.isFinite(ev.clientX) ? ev.clientX : 0;
  #|  const y = typeof ev.clientY === "number" && Number.isFinite(ev.clientY) ? ev.clientY : 0;
  #|  return [delta, x, y];
  #|}

///|
/// Attach a `@UiHostCore.HostDeviceHub` to this DOM surface so viewport dimensions,
/// browser CSS `env(safe-area-inset-*)` values, `prefers-color-scheme`,
/// `prefers-reduced-motion` / `prefers-contrast`, document direction, page
/// visibility (`AppState`), and window focus (`WindowActive`) stay synchronized.
pub fn DomNativeSurface::attach_device_hub(
  self : DomNativeSurface,
  hub : @UiHostCore.HostDeviceHub,
) -> Unit {
  self.device_hub = Some(hub)
  self.sync_device_hub()
  if self.env_unsubs.is_empty() {
    self.env_unsubs.push(
      subscribe_window_env_js(fn() {
        if !self.closed {
          self.sync_device_hub()
        }
      }),
    )
    self.env_unsubs.push(
      subscribe_browser_env_js(self.doc.as_any(), fn() {
        if !self.closed {
          self.sync_device_hub_env()
        }
      }),
    )
  }
}

///|
fn DomNativeSurface::sync_device_hub_env(self : DomNativeSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  hub.apply_all(
    dom_env_device_changes(self.read_env(), hub.state().accessibility),
  )
}

///|
fn DomNativeSurface::sync_device_hub(self : DomNativeSurface) -> Unit {
  guard self.device_hub is Some(hub) else { return }
  let (w, h, scale) = self.viewport_size()
  hub.set_dimensions({ width: w, height: h, scale, })
  let probed = probe_browser_safe_area_js(self.doc.as_any())
  if !@JsRuntime.is_nullish(probed) {
    let top : Double = @JsRuntime.from_any(probed.get_prop("0"))
    let right : Double = @JsRuntime.from_any(probed.get_prop("1"))
    let bottom : Double = @JsRuntime.from_any(probed.get_prop("2"))
    let left : Double = @JsRuntime.from_any(probed.get_prop("3"))
    hub.set_safe_area(@UiHostCore.Insets::make(top~, right~, bottom~, left~))
  }
  self.sync_device_hub_env()
}

///|
/// Return the `@Dom.Document` owning `self` (for custom view plugins such as `HostMotionDom::MotionHost`).
pub fn DomNativeSurface::document(self : DomNativeSurface) -> @Dom.Document {
  self.doc
}

///|
/// Return the root node handle (`0`).
pub fn DomNativeSurface::root_id(self : DomNativeSurface) -> Int32 {
  ignore(self)
  0
}

///|
/// Look up the live DOM `@Dom.Element` for a node handle.
pub fn DomNativeSurface::element_of(
  self : DomNativeSurface,
  id : Int32,
) -> @Dom.Element? {
  self.nodes.get(id).map(fn(n) { n.outer_el() })
}

///|
/// Look up a live node handle by its `testid` prop.
pub fn DomNativeSurface::node_by_testid(
  self : DomNativeSurface,
  testid : String,
) -> Int32? {
  self.testids.get(testid)
}

///|
/// Force the light (`Some(false)`) or dark (`Some(true)`) scheme on this
/// surface, or follow the browser (`None`); the same call as
/// `AppKitSurface::set_appearance`, `UIKitSurface::set_appearance` and
/// `GtkSurface::set_appearance`.
pub fn DomNativeSurface::set_appearance(
  self : DomNativeSurface,
  dark : Bool?,
) -> Unit {
  self.set_theme(
    match dark {
      Some(true) => "dark"
      Some(false) => "light"
      None => "system"
    },
  )
}

///|
pub fn DomNativeSurface::set_dark_mode(
  self : DomNativeSurface,
  dark : Bool,
) -> Unit {
  let theme = if dark { "dark" } else { "light" }
  set_attr_safe(self.container, "data-uin-theme", theme)
  set_attr_safe(self.container, "data-theme", theme)
  if dark {
    add_class(self.container, "dark")
  } else {
    remove_class(self.container, "dark")
  }
  match self.doc.document_element() {
    Some(root_el) => {
      set_attr_safe(root_el, "data-theme", theme)
      if dark {
        add_class(root_el, "dark")
      } else {
        remove_class(root_el, "dark")
      }
    }
    None => ()
  }
}

///|
/// Override the active CSS theme on this surface (`"light"`, `"dark"`, or `"system"`).
pub fn DomNativeSurface::set_theme(
  self : DomNativeSurface,
  theme : String,
) -> Unit {
  if theme == "light" || theme == "dark" {
    set_attr_safe(self.container, "data-uin-theme", theme)
    set_attr_safe(self.container, "data-theme", theme)
    if theme == "dark" {
      add_class(self.container, "dark")
    } else {
      remove_class(self.container, "dark")
    }
  } else {
    remove_attr_safe(self.container, "data-uin-theme")
    remove_attr_safe(self.container, "data-theme")
    remove_class(self.container, "dark")
  }
  self.sync_device_hub_env()
}

///|
/// Cancel all DOM event subscriptions owned by this surface.
pub fn DomNativeSurface::close(self : DomNativeSurface) -> Unit {
  if self.closed {
    return
  }
  self.closed = true
  for unsub in self.env_unsubs {
    unsub()
  }
  self.env_unsubs.clear()
  for _, node in self.nodes {
    node.disposed = true
    node.listener = None
    for sub in node.subs {
      sub.cancel()
    }
    node.subs.clear()
    for sub in node.tracked_subs {
      sub.cancel()
    }
    node.tracked_subs.clear()
    for sub in node.item_subs {
      sub.cancel()
    }
    node.item_subs.clear()
    clear_dismiss_subs(node)
  }
  self.nodes.clear()
  self.testids.clear()
}
