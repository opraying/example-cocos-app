/// - **Overlay**: raii-async — Browser DOM host with in-place keyed reconciliation, zero-destroy SSR hydration, SVG namespaces, top-layer popovers, and router interception over `opraying/js`.

///|
const SVG_NS : String = "http://www.w3.org/2000/svg"

///|
fn is_blocked_dom_attr(name : String, value : String) -> Bool {
  let lower = name.to_lower()
  if lower == "srcdoc" || lower.has_prefix("on") {
    return true
  }
  match lower {
    "href"
    | "src"
    | "action"
    | "formaction"
    | "xlink:href"
    | "poster"
    | "data" => @Ui.is_dangerous_url(value)
    _ => false
  }
}

///|
fn strip_url_hash(url : String) -> String {
  let chars = url.to_array()
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '#' {
      return url[:i].to_owned()
    }
  }
  url
}

///|
/// Typed error raised when mounting or hydrating a browser DOM container fails.
#derive(Eq, Debug)
pub(all) suberror UiHtmlMountError {
  ElementNotFound(String)
  InvalidHydrationJson(String)
  DomOperationFailed(String)
}

///|
pub impl Show for UiHtmlMountError with fn output(self, logger) {
  match self {
    ElementNotFound(id) => {
      logger.write_string("ElementNotFound(\"")
      logger.write_string(id)
      logger.write_string("\")")
    }
    InvalidHydrationJson(msg) => {
      logger.write_string("InvalidHydrationJson(\"")
      logger.write_string(msg)
      logger.write_string("\")")
    }
    DomOperationFailed(msg) => {
      logger.write_string("DomOperationFailed(\"")
      logger.write_string(msg)
      logger.write_string("\")")
    }
  }
}

///|
/// Handle to a live mounted browser root supporting manual dispatch, settling, and teardown.
pub struct MountedDomRoot[Model, Msg] {
  priv tree : @Ui.MountedTree[Model, Msg]
  priv dispose_all : () -> Unit
}

///|
/// Read the current root `Model` of the mounted browser app.
pub fn[Model, Msg] MountedDomRoot::model(
  self : MountedDomRoot[Model, Msg],
) -> Model {
  self.tree.model()
}

///|
/// Dispatch a typed `Msg` into the mounted browser app.
pub fn[Model, Msg] MountedDomRoot::send(
  self : MountedDomRoot[Model, Msg],
  msg : Msg,
) -> Unit {
  self.tree.send(msg)
}

///|
/// Per-root or shared hook registry mapping `ViewBuilder::mount_id(key)` to browser `@Dom.Element` mount callbacks.
pub struct DomMountHook {
  priv callbacks : Map[String, (@Dom.Element, @Reactive.Graph) -> Unit]
}

///|
/// Create an empty `DomMountHook` registry to pass to `mount_*` / `hydrate_*`.
pub fn DomMountHook::make() -> DomMountHook {
  { callbacks: Map([]), }
}

///|
/// Register a setup callback for `key` (`ViewBuilder::mount_id(key)`).
/// Inside `setup(el, graph)`, register teardown handlers via `graph.on_cleanup(...)`.
pub fn DomMountHook::register(
  self : DomMountHook,
  key : String,
  setup : (@Dom.Element, @Reactive.Graph) -> Unit,
) -> Unit {
  self.callbacks[key] = setup
}

///|
/// Remove a previously registered mount callback for `key`.
pub fn DomMountHook::unregister(self : DomMountHook, key : String) -> Unit {
  self.callbacks.remove(key)
}

///|
/// Attach an element-level mount callback (`on_mount`) directly via `self` to a `ViewBuilder`.
pub fn[Msg, R] DomMountHook::attach(
  self : DomMountHook,
  builder : @Ui.ViewBuilder[Msg, R],
  key : String,
  setup : (@Dom.Element, @Reactive.Graph) -> Unit,
) -> @Ui.ViewBuilder[Msg, R] {
  self.register(key, setup)
  builder.mount_id(key)
}

///|
let global_mount_hooks : DomMountHook = DomMountHook::make()

///|
/// Attach an element-level client-only `on_mount(el, graph)` escape hatch to a `ViewBuilder`.
/// Callbacks run post-commit once the element is connected and dispose via `graph.on_cleanup`.
pub fn[Msg, R] on_mount(
  builder : @Ui.ViewBuilder[Msg, R],
  key : String,
  setup : (@Dom.Element, @Reactive.Graph) -> Unit,
) -> @Ui.ViewBuilder[Msg, R] {
  global_mount_hooks.attach(builder, key, setup)
}

///|
/// Reconcile active subscriptions across the mounted browser app (`router_unsettled_sub` / `router_blocked_sub`).
pub fn[Model, Msg] MountedDomRoot::sync_subs(
  self : MountedDomRoot[Model, Msg],
) -> Unit {
  self.tree.sync_subs()
}

///|
/// Drain pending async commands and queries and flush any resulting DOM patches.
pub async fn[Model, Msg] MountedDomRoot::settle(
  self : MountedDomRoot[Model, Msg],
) -> Unit {
  self.tree.settle()
}

///|
/// Unmount the browser app, cancel all DOM event listeners and subscriptions, and dispose child components.
pub fn[Model, Msg] MountedDomRoot::dispose(
  self : MountedDomRoot[Model, Msg],
) -> Unit {
  (self.dispose_all)()
}

///|
priv enum FlatVNode {
  FText(String)
  FDynText(() -> String)
  FDeferred(path~ : String, children~ : Array[FlatVNode])
  FElement(
    tag~ : String,
    key~ : String?,
    ref_name~ : String?,
    attrs~ : Array[(String, String)],
    dyn_attrs~ : Array[(String, () -> String)],
    props~ : Array[(String, @Ui.PropValue)],
    events~ : Array[(String, @Ui.PreventDefault, (@Ui.DomEventPayload) -> Unit)],
    children~ : Array[FlatVNode],
  )
}

///|
priv struct LiveEventSlot {
  ev_name : String
  sub : @JsRuntime.Subscription
  pd_ref : Ref[@Ui.PreventDefault]
  cb_ref : Ref[(@Ui.DomEventPayload) -> Unit]
}

///|
priv struct LiveElemState {
  el : @Dom.Element
  tag : String
  key : String?
  attrs : Map[String, String]
  props : Map[String, @Ui.PropValue]
  mut event_slots : Array[LiveEventSlot]
  ime_subs : Array[@JsRuntime.Subscription]
  mut is_composing : Bool
  mut mount_key : String?
  mut pending_mount_key : String?
  mut mount_owner : @Reactive.Owner?
  mut escape_cb : ((@Ui.DomEventPayload) -> Unit)?
  mut dyn_owner : @Reactive.Owner?
  mut children : Array[LiveDom]
}

///|
priv struct LiveTextState {
  node : @Dom.Node
  mut text : String
  mut dyn_owner : @Reactive.Owner?
}

///|
priv enum LiveDom {
  LText(LiveTextState)
  LElement(LiveElemState)
}

///|
fn live_dom_node(live : LiveDom) -> @Dom.Node {
  match live {
    LText(ts) => ts.node
    LElement(es) => es.el.as_node()
  }
}

///|
fn dispose_opt_owner(owner : @Reactive.Owner?) -> Unit {
  match owner {
    Some(o) => o.dispose()
    None => ()
  }
}

///|
fn bind_dyn_text(
  graph : @Reactive.Graph,
  ts : LiveTextState,
  compute : () -> String,
) -> Unit {
  dispose_opt_owner(ts.dyn_owner)
  let (owner, _) = graph.root(fn() {
    ignore(
      graph.render_effect(fn() {
        let next = compute()
        if ts.text != next {
          ts.text = next
          ts.node.set_text_content(next)
        }
      }),
    )
  })
  ts.dyn_owner = Some(owner)
}

///|
fn raw_flatten_into(node : @Ui.RenderedNode, out : Array[FlatVNode]) -> Unit {
  match node {
    REmpty => ()
    RText(s) =>
      // Preserve text node boundaries (matches SSR `<!--$-->` adjacent text separation).
      if s != "" {
        out.push(FText(s))
      }
    RDynText(compute) => out.push(FDynText(compute))
    RFragment(items) =>
      for c in items {
        raw_flatten_into(c, out)
      }
    RElement(
      tag~,
      key~,
      ref_name~,
      attrs~,
      dyn_attrs~,
      props~,
      events~,
      children~,
    ) => {
      if tag == "!--" {
        let mut marker_data = ""
        for pair in attrs {
          if pair.0 == "data" {
            marker_data = pair.1
            break
          }
        }
        if marker_data != "$" {
          out.push(
            FElement(
              tag="!--",
              key~,
              ref_name=None,
              attrs=[("data", marker_data)],
              dyn_attrs=[],
              props=[],
              events=[],
              children=[],
            ),
          )
        }
        return
      }
      let flat_children = group_deferred_markers(raw_flatten_list(children))
      out.push(
        FElement(
          tag~,
          key~,
          ref_name~,
          attrs~,
          dyn_attrs~,
          props~,
          events~,
          children=flat_children,
        ),
      )
    }
  }
}

///|
fn raw_flatten_list(items : Array[@Ui.RenderedNode]) -> Array[FlatVNode] {
  let out : Array[FlatVNode] = []
  for c in items {
    raw_flatten_into(c, out)
  }
  out
}

///|
fn comment_marker_data(fv : FlatVNode) -> String? {
  match fv {
    FElement(tag="!--", attrs~, ..) => {
      for pair in attrs {
        if pair.0 == "data" {
          return Some(pair.1)
        }
      }
      None
    }
    _ => None
  }
}

///|
fn group_deferred_markers(items : Array[FlatVNode]) -> Array[FlatVNode] {
  let out : Array[FlatVNode] = []
  let len = items.length()
  let mut i = 0
  while i < len {
    let cur = items[i]
    match comment_marker_data(cur) {
      Some(d) if d.has_prefix("$d:") => {
        let path = d[3:].to_owned()
        let close_marker = "/$d:" + path
        let inner : Array[FlatVNode] = []
        let mut depth = 1
        let mut j = i + 1
        let mut found_close = false
        while j < len {
          match comment_marker_data(items[j]) {
            Some(d2) if d2 == d => depth += 1
            Some(d2) if d2 == close_marker => {
              depth -= 1
              if depth == 0 {
                found_close = true
                j += 1
                break
              }
            }
            _ => ()
          }
          inner.push(items[j])
          j += 1
        }
        if found_close {
          out.push(FDeferred(path~, children=group_deferred_markers(inner)))
          i = j
        } else {
          i += 1
        }
      }
      Some(d) if d.has_prefix("/$d:") => i += 1
      _ => {
        out.push(cur)
        i += 1
      }
    }
  }
  out
}

///|
fn strip_deferred(items : Array[FlatVNode]) -> Array[FlatVNode] {
  let out : Array[FlatVNode] = []
  for item in items {
    match item {
      FDeferred(children~, ..) =>
        for c in strip_deferred(children) {
          out.push(c)
        }
      FElement(tag="!--", ..) => ()
      _ => out.push(item)
    }
  }
  out
}

///|
fn flatten_root(node : @Ui.RenderedNode) -> Array[FlatVNode] {
  let raw : Array[FlatVNode] = []
  raw_flatten_into(node, raw)
  group_deferred_markers(raw)
}

///|
fn read_js_double(obj : @JsRuntime.Any, prop : String) -> Double {
  let v = obj.get_prop(prop)
  if !@JsRuntime.is_nullish(v) && @JsRuntime.js_typeof(v) == "number" {
    v.cast()
  } else {
    0.0
  }
}

///|
fn read_js_int32(obj : @JsRuntime.Any, prop : String) -> Int32 {
  let v = obj.get_prop(prop)
  if !@JsRuntime.is_nullish(v) && @JsRuntime.js_typeof(v) == "number" {
    v.cast()
  } else {
    0
  }
}

///|
fn read_js_opt_int32(obj : @JsRuntime.Any, prop : String) -> Int32? {
  if @JsRuntime.is_nullish(obj) {
    return None
  }
  let v = obj.get_prop(prop)
  if !@JsRuntime.is_nullish(v) && @JsRuntime.js_typeof(v) == "number" {
    Some(v.cast())
  } else {
    None
  }
}

///|
fn read_js_bool(obj : @JsRuntime.Any, prop : String) -> Bool {
  if @JsRuntime.is_nullish(obj) {
    return false
  }
  let v = obj.get_prop(prop)
  if !@JsRuntime.is_nullish(v) && @JsRuntime.js_typeof(v) == "boolean" {
    v.cast()
  } else {
    false
  }
}

///|
fn read_js_string(obj : @JsRuntime.Any, prop : String) -> String {
  if @JsRuntime.is_nullish(obj) {
    return ""
  }
  let v = obj.get_prop(prop)
  if @JsRuntime.is_nullish(v) {
    ""
  } else {
    v.to_string()
  }
}

///|
fn extract_event_payload_from_target(
  ev_any : @JsRuntime.Any,
  target_any : @JsRuntime.Any,
  force_non_composing : Bool,
) -> @Ui.DomEventPayload {
  let key = read_js_string(ev_any, "key")
  let value = read_js_string(target_any, "value")
  let checked = read_js_bool(target_any, "checked")
  let client_x = read_js_double(ev_any, "clientX")
  let client_y = read_js_double(ev_any, "clientY")
  let button = read_js_int32(ev_any, "button")
  let delta_y = read_js_double(ev_any, "deltaY")
  let ctrl_key = read_js_bool(ev_any, "ctrlKey")
  let meta_key = read_js_bool(ev_any, "metaKey")
  let shift_key = read_js_bool(ev_any, "shiftKey")
  let alt_key = read_js_bool(ev_any, "altKey")
  let is_composing = if force_non_composing {
    false
  } else {
    read_js_bool(ev_any, "isComposing")
  }
  let selection_start = read_js_opt_int32(target_any, "selectionStart")
  let selection_end = read_js_opt_int32(target_any, "selectionEnd")
  let clipboard_text = {
    let clip = ev_any.get_prop("clipboardData")
    if @JsRuntime.is_nullish(clip) {
      ""
    } else {
      let data = clip.call_method("getData", [@JsRuntime.any("text/plain")]) catch {
        _ => @JsRuntime.undefined()
      }
      if @JsRuntime.is_nullish(data) {
        ""
      } else {
        data.to_string()
      }
    }
  }
  let detail_json : Json? = {
    let detail_any = ev_any.get_prop("detail")
    if @JsRuntime.is_nullish(detail_any) ||
      @JsRuntime.js_typeof(detail_any) == "undefined" {
      None
    } else {
      try {
        let s = @JsRuntime.json_stringify(detail_any)
        Some(@UiHtml.parse_hydration_state(s))
      } catch {
        _ => None
      }
    }
  }
  @Ui.DomEventPayload::make(
    value~,
    checked~,
    key~,
    client_x~,
    client_y~,
    button~,
    delta_y~,
    ctrl_key~,
    meta_key~,
    shift_key~,
    alt_key~,
    is_composing~,
    selection_start?,
    selection_end?,
    clipboard_text~,
    detail_json?,
  )
}

///|
fn extract_event_payload(ev : @Event.Event) -> @Ui.DomEventPayload {
  let ev_any = @JsRuntime.any(ev)
  let target_any = match ev.target() {
    Some(t) => @JsRuntime.any(t)
    None => @JsRuntime.undefined()
  }
  extract_event_payload_from_target(ev_any, target_any, false)
}

///|
fn hide_popover_if_open(el : @Dom.Element) -> Unit {
  let is_open = el.matches(":popover-open") catch { _ => false }
  if is_open {
    let el_any = el.as_any()
    if !@JsRuntime.is_nullish(el_any.get_prop("hidePopover")) {
      ignore(
        el_any.call("hidePopover", FixedArray::make(0, @JsRuntime.undefined())),
      )
    }
  }
}

///|
fn show_popover_if_needed(
  el : @Dom.Element,
  attrs : Map[String, String],
) -> Unit {
  if attrs.get("popover") == Some("manual") &&
    attrs.get("data-state") == Some("open") {
    let is_open = el.matches(":popover-open") catch { _ => false }
    let has_open_attr = el.has_attribute("open") catch { _ => false }
    if !is_open && !has_open_attr {
      let el_any = el.as_any()
      if !@JsRuntime.is_nullish(el_any.get_prop("showPopover")) {
        ignore(
          el_any.call(
            "showPopover",
            FixedArray::make(0, @JsRuntime.undefined()),
          ),
        )
      }
    }
  }
}

///|
fn props_has_key(props : Array[(String, @Ui.PropValue)], key : String) -> Bool {
  for pair in props {
    if pair.0 == key {
      return true
    }
  }
  false
}

///|
fn dispose_live(live : LiveDom, remove_from_parent : Bool) -> Unit {
  match live {
    LText(ts) => {
      dispose_opt_owner(ts.dyn_owner)
      ts.dyn_owner = None
      if remove_from_parent {
        match ts.node.parent_node() {
          Some(p) => ignore(p.remove_child(ts.node)) catch { _ => () }
          None => ()
        }
      }
    }
    LElement(es) => {
      dispose_opt_owner(es.dyn_owner)
      es.dyn_owner = None
      dispose_opt_owner(es.mount_owner)
      es.mount_owner = None
      es.mount_key = None
      es.pending_mount_key = None
      for c in es.children {
        dispose_live(c, false)
      }
      es.children = []
      for slot in es.event_slots {
        slot.sub.cancel()
      }
      es.event_slots.clear()
      for sub in es.ime_subs {
        sub.cancel()
      }
      es.ime_subs.clear()
      es.escape_cb = None
      hide_popover_if_open(es.el)
      if remove_from_parent {
        match es.el.parent_node() {
          Some(p) => ignore(p.remove_child(es.el.as_node())) catch { _ => () }
          None => ()
        }
      }
    }
  }
}

///|
fn sync_element_data(
  graph : @Reactive.Graph,
  doc : @Dom.Document,
  es : LiveElemState,
  ref_name : String?,
  attrs : Array[(String, String)],
  dyn_attrs : Array[(String, () -> String)],
  props : Array[(String, @Ui.PropValue)],
  events : Array[(String, @Ui.PreventDefault, (@Ui.DomEventPayload) -> Unit)],
  refs : Map[String, @Dom.Element],
  open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)],
  pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)],
  from_hydration : Bool,
) -> Unit {
  dispose_opt_owner(es.dyn_owner)
  es.dyn_owner = None
  match ref_name {
    Some(rname) => refs[rname] = es.el
    None => ()
  }
  // 1. Diff attributes (never clobber unchanged attributes).
  let next_attrs : Map[String, String] = Map([])
  for pair in attrs {
    if !is_blocked_dom_attr(pair.0, pair.1) {
      next_attrs[pair.0] = pair.1
    }
  }
  let dyn_names : Map[String, Bool] = Map([])
  for pair in dyn_attrs {
    if !pair.0.to_lower().has_prefix("on") && pair.0.to_lower() != "srcdoc" {
      dyn_names[pair.0] = true
    }
  }
  let removed_attrs : Array[String] = []
  for k, _ in es.attrs {
    if !next_attrs.contains(k) && !dyn_names.contains(k) {
      removed_attrs.push(k)
    }
  }
  for k in removed_attrs {
    es.el.remove_attribute(k) catch {
      _ => ()
    }
    es.attrs.remove(k)
  }
  for k, v in next_attrs {
    let changed = match es.attrs.get(k) {
      Some(prev_v) => prev_v != v
      None => true
    }
    if changed {
      if from_hydration {
        let cur = es.el.get_attribute(k) catch { _ => None }
        if cur != Some(v) {
          es.el.set_attribute(k, v) catch {
            _ => ()
          }
        }
      } else {
        es.el.set_attribute(k, v) catch {
          _ => ()
        }
      }
      es.attrs[k] = v
    }
  }
  // 1b. Bind fine-grained reactive attributes via per-element render_effect owner.
  if !dyn_attrs.is_empty() {
    let (owner, _) = graph.root(fn() {
      for pair in dyn_attrs {
        let name = pair.0
        let compute = pair.1
        let el = es.el
        let attrs_cache = es.attrs
        ignore(
          graph.render_effect(fn() {
            let val = compute()
            if is_blocked_dom_attr(name, val) {
              el.remove_attribute(name) catch {
                _ => ()
              }
              attrs_cache.remove(name)
              return
            }
            let changed = match attrs_cache.get(name) {
              Some(prev_v) => prev_v != val
              None => true
            }
            if changed {
              let cur = el.get_attribute(name) catch { _ => None }
              if cur != Some(val) {
                el.set_attribute(name, val) catch {
                  _ => ()
                }
              }
              attrs_cache[name] = val
            }
          }),
        )
      }
    })
    es.dyn_owner = Some(owner)
  }
  // 2. Pre-hydration user input preservation (`#11549`) + DOM properties + IME/selection safety.
  let el_any = es.el.as_any()
  let tag_lower = es.tag.to_lower()
  let mut has_input_ev = false
  let mut has_change_ev = false
  for ev_entry in events {
    if ev_entry.0 == "input" {
      has_input_ev = true
    } else if ev_entry.0 == "change" {
      has_change_ev = true
    }
  }
  let mut preserve_pre_value = false
  let mut preserve_pre_checked = false
  let mut live_pre_value = ""
  if from_hydration {
    if tag_lower == "input" {
      let itype = match next_attrs.get("type") {
        Some(t) => t.to_lower()
        None => "text"
      }
      if itype == "checkbox" || itype == "radio" {
        let cur_b = read_js_bool(el_any, "checked")
        let def_b = read_js_bool(el_any, "defaultChecked")
        if cur_b != def_b {
          preserve_pre_checked = true
          pre_hydration_edits.push((es.el, has_input_ev, true))
        }
      } else {
        let cur_s = read_js_string(el_any, "value")
        let def_s = read_js_string(el_any, "defaultValue")
        if cur_s != def_s {
          preserve_pre_value = true
          live_pre_value = cur_s
          pre_hydration_edits.push((es.el, true, has_change_ev))
        }
      }
    } else if tag_lower == "textarea" {
      let cur_s = read_js_string(el_any, "value")
      let def_s = read_js_string(el_any, "defaultValue")
      if cur_s != def_s {
        preserve_pre_value = true
        live_pre_value = cur_s
        pre_hydration_edits.push((es.el, true, has_change_ev))
      }
    } else if tag_lower == "select" {
      let opts = el_any.get_prop("options")
      if !@JsRuntime.is_nullish(opts) {
        let len = read_js_int32(opts, "length")
        let mut modified = false
        for i = 0; i < len; i = i + 1 {
          let opt = opts.get_index(i)
          if read_js_bool(opt, "selected") !=
            read_js_bool(opt, "defaultSelected") {
            modified = true
            break
          }
        }
        if modified {
          preserve_pre_value = true
          live_pre_value = read_js_string(el_any, "value")
          pre_hydration_edits.push((es.el, has_input_ev, true))
        }
      }
    }
  }
  let mut pending_mount_key : String? = None
  let next_props : Map[String, @Ui.PropValue] = Map([])
  for pair in props {
    next_props[pair.0] = pair.1
    match pair.1 {
      Str(s) =>
        if pair.0 == "__mbt_mount_id" {
          pending_mount_key = Some(s)
        } else if pair.0 == "__mbt_raw_html" {
          if !from_hydration && es.props.get("__mbt_raw_html") != Some(pair.1) {
            es.el.set_inner_html(s)
          }
        } else if pair.0 == "value" {
          if preserve_pre_value {
            next_props["value"] = @Ui.PropValue::Str(live_pre_value)
          } else if !es.is_composing {
            let cur_str = read_js_string(el_any, "value")
            if cur_str != s {
              let is_focused = if tag_lower == "input" ||
                tag_lower == "textarea" {
                match doc.active_element() {
                  Some(ae) =>
                    ae.as_node().is_same_node(es.el.as_node()) catch {
                      _ => false
                    }
                  None => false
                }
              } else {
                false
              }
              let sel_start = if is_focused {
                read_js_opt_int32(el_any, "selectionStart")
              } else {
                None
              }
              let sel_end = if is_focused {
                read_js_opt_int32(el_any, "selectionEnd")
              } else {
                None
              }
              el_any.set_prop_safe("value", @JsRuntime.any(s))
              if is_focused {
                match (sel_start, sel_end) {
                  (Some(ss), Some(se)) =>
                    ignore(
                      el_any.call_method("setSelectionRange", [
                        @JsRuntime.any(ss),
                        @JsRuntime.any(se),
                      ]) catch {
                        _ => @JsRuntime.undefined()
                      },
                    )
                  _ => ()
                }
              }
            }
          }
        } else if es.props.get(pair.0) != Some(pair.1) {
          el_any.set_prop_safe(pair.0, @JsRuntime.any(s))
        }
      Bool(b) =>
        if pair.0 == "checked" {
          if !preserve_pre_checked {
            let cur_b = read_js_bool(el_any, "checked")
            if cur_b != b {
              el_any.set_prop_safe("checked", @JsRuntime.any(b))
            }
          }
        } else if es.props.get(pair.0) != Some(pair.1) {
          el_any.set_prop_safe(pair.0, @JsRuntime.any(b))
        }
      Num(n) =>
        if es.props.get(pair.0) != Some(pair.1) {
          el_any.set_prop_safe(pair.0, @JsRuntime.any(n))
        }
      Bytes(_) => ()
    }
  }
  es.pending_mount_key = pending_mount_key
  es.props.clear()
  for k, v in next_props {
    es.props[k] = v
  }
  // 3. Diff element-local event listeners in-place cleanly.
  es.escape_cb = None
  if !(events.is_empty() && es.event_slots.is_empty()) {
    let target = es.el.as_event_target()
    let used : Array[Bool] = Array::make(es.event_slots.length(), false)
    let next_slots : Array[LiveEventSlot] = Array(capacity=events.length())
    for ev_entry in events {
      let ev_name = ev_entry.0
      let pd = ev_entry.1
      let cb = ev_entry.2
      if ev_name == "keydown" && next_attrs.get("popover") == Some("manual") {
        es.escape_cb = Some(cb)
      }
      let mut matched_idx = -1
      for i = 0; i < es.event_slots.length(); i = i + 1 {
        if !used[i] && es.event_slots[i].ev_name == ev_name {
          matched_idx = i
          break
        }
      }
      if matched_idx >= 0 {
        used[matched_idx] = true
        let slot = es.event_slots[matched_idx]
        slot.pd_ref.val = pd
        slot.cb_ref.val = cb
        next_slots.push(slot)
      } else {
        let pd_ref : Ref[@Ui.PreventDefault] = Ref(pd)
        let cb_ref : Ref[(@Ui.DomEventPayload) -> Unit] = Ref(cb)
        let sub = target.on(ev_name, fn(raw_ev) {
          let cur_pd = pd_ref.val
          if cur_pd == Always {
            raw_ev.prevent_default() catch {
              _ => ()
            }
          }
          let payload = extract_event_payload(raw_ev)
          (cb_ref.val)(payload)
          if cur_pd == WhenHandled && payload.is_default_prevented() {
            raw_ev.prevent_default() catch {
              _ => ()
            }
          }
          if payload.is_propagation_stopped() {
            raw_ev.stop_propagation() catch {
              _ => ()
            }
          }
        })
        next_slots.push({ ev_name, sub, pd_ref, cb_ref, })
      }
    }
    for i = 0; i < es.event_slots.length(); i = i + 1 {
      if !used[i] {
        es.event_slots[i].sub.cancel()
      }
    }
    es.event_slots = next_slots
  }
  // 3b. Attach IME compositionstart/compositionend guards once on text entry elements.
  if (tag_lower == "input" || tag_lower == "textarea") &&
    es.ime_subs.is_empty() &&
    (has_input_ev || next_props.contains("value")) {
    let target = es.el.as_event_target()
    let s1 = target.on("compositionstart", fn(_) { es.is_composing = true })
    let s2 = target.on("compositionend", fn(raw_ev) {
      es.is_composing = false
      let ev_any = @JsRuntime.any(raw_ev)
      let t_any = es.el.as_any()
      let payload = extract_event_payload_from_target(ev_any, t_any, true)
      for slot in es.event_slots {
        if slot.ev_name == "input" {
          (slot.cb_ref.val)(payload)
          break
        }
      }
      // If controlled model rejected/normalized the value back without re-dirtying, enforce expected value.
      match es.props.get("value") {
        Some(@Ui.PropValue::Str(expected)) => {
          let cur = read_js_string(t_any, "value")
          if cur != expected {
            t_any.set_prop_safe("value", @JsRuntime.any(expected))
          }
        }
        _ => ()
      }
    })
    let s3 = target.on("blur", fn(_) { es.is_composing = false })
    es.ime_subs.push(s1)
    es.ime_subs.push(s2)
    es.ime_subs.push(s3)
  }
  match es.escape_cb {
    Some(cb) if next_attrs.get("data-state") == Some("open") =>
      open_popovers.push((es.el, cb))
    _ => ()
  }
}

///|
fn append_created_live(
  graph : @Reactive.Graph,
  doc : @Dom.Document,
  fv : FlatVNode,
  in_svg : Bool,
  refs : Map[String, @Dom.Element],
  open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)],
  pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)],
  out : Array[LiveDom],
) -> Unit {
  match fv {
    FDeferred(children~, ..) =>
      for c in strip_deferred(children) {
        append_created_live(
          graph, doc, c, in_svg, refs, open_popovers, pre_hydration_edits, out,
        )
      }
    _ =>
      out.push(
        create_live_node(
          graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
        ),
      )
  }
}

///|
fn create_live_node(
  graph : @Reactive.Graph,
  doc : @Dom.Document,
  fv : FlatVNode,
  in_svg : Bool,
  refs : Map[String, @Dom.Element],
  open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)],
  pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)],
) -> LiveDom {
  match fv {
    FText(s) => {
      let tn = doc.create_text_node(s) catch {
        err => abort("create_text_node failed: " + err.to_string())
      }
      LText({ node: tn.as_node(), text: s, dyn_owner: None, })
    }
    FDynText(compute) => {
      let tn = doc.create_text_node("") catch {
        err => abort("create_text_node failed: " + err.to_string())
      }
      let ts : LiveTextState = {
        node: tn.as_node(),
        text: "",
        dyn_owner: None,
      }
      bind_dyn_text(graph, ts, compute)
      LText(ts)
    }
    FDeferred(children~, ..) => {
      // Callers normally strip FDeferred before single-node creation; defensive fallback wraps in fragment-like empty text if empty.
      let flat = strip_deferred(children)
      if flat.is_empty() {
        create_live_node(
          graph,
          doc,
          FText(""),
          in_svg,
          refs,
          open_popovers,
          pre_hydration_edits,
        )
      } else {
        create_live_node(
          graph,
          doc,
          flat[0],
          in_svg,
          refs,
          open_popovers,
          pre_hydration_edits,
        )
      }
    }
    FElement(
      tag~,
      key~,
      ref_name~,
      attrs~,
      dyn_attrs~,
      props~,
      events~,
      children~,
    ) => {
      let tag_lower = tag.to_lower()
      let elem_svg = in_svg || tag_lower == "svg"
      let child_svg = if elem_svg &&
        (
          tag_lower == "foreignobject" ||
          tag_lower == "desc" ||
          tag_lower == "title"
        ) {
        false
      } else {
        elem_svg
      }
      let el = if elem_svg {
        doc.create_element_ns(SVG_NS, tag) catch {
          err => abort("create_element_ns failed: " + err.to_string())
        }
      } else {
        doc.create_element(tag) catch {
          err => abort("create_element failed: " + err.to_string())
        }
      }
      let es : LiveElemState = {
        el,
        tag,
        key,
        attrs: Map([]),
        props: Map([]),
        event_slots: [],
        ime_subs: [],
        is_composing: false,
        mount_key: None,
        pending_mount_key: None,
        mount_owner: None,
        escape_cb: None,
        dyn_owner: None,
        children: [],
      }
      sync_element_data(
        graph, doc, es, ref_name, attrs, dyn_attrs, props, events, refs, open_popovers,
        pre_hydration_edits, false,
      )
      if !props_has_key(props, "__mbt_raw_html") {
        let flat_children = strip_deferred(children)
        let child_lives : Array[LiveDom] = Array(
          capacity=flat_children.length(),
        )
        for c in flat_children {
          let cl = create_live_node(
            graph, doc, c, child_svg, refs, open_popovers, pre_hydration_edits,
          )
          ignore(el.append_child(live_dom_node(cl))) catch {
            _ => ()
          }
          child_lives.push(cl)
        }
        es.children = child_lives
      }
      LElement(es)
    }
  }
}

///|
fn sync_connected_popovers(nodes : ArrayView[LiveDom]) -> Unit {
  for n in nodes {
    match n {
      LText(_) => ()
      LElement(es) => {
        show_popover_if_needed(es.el, es.attrs)
        sync_connected_popovers(es.children)
      }
    }
  }
}

///|
fn sync_connected_mounts(
  graph : @Reactive.Graph,
  nodes : ArrayView[LiveDom],
  mount_hooks : DomMountHook?,
) -> Unit {
  for n in nodes {
    match n {
      LText(_) => ()
      LElement(es) => {
        if es.mount_key != es.pending_mount_key {
          dispose_opt_owner(es.mount_owner)
          es.mount_owner = None
          es.mount_key = es.pending_mount_key
          match es.pending_mount_key {
            Some(k) => {
              let setup_opt = match mount_hooks {
                Some(h) =>
                  match h.callbacks.get(k) {
                    Some(cb) => Some(cb)
                    None => global_mount_hooks.callbacks.get(k)
                  }
                None => global_mount_hooks.callbacks.get(k)
              }
              match setup_opt {
                Some(setup) => {
                  let (owner, _) = graph.root(fn() { setup(es.el, graph) })
                  es.mount_owner = Some(owner)
                }
                None => ()
              }
            }
            None => ()
          }
        }
        sync_connected_mounts(graph, es.children, mount_hooks)
      }
    }
  }
}

///|
fn patch_element(
  graph : @Reactive.Graph,
  doc : @Dom.Document,
  es : LiveElemState,
  fv : FlatVNode,
  in_svg : Bool,
  refs : Map[String, @Dom.Element],
  open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)],
  pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)],
) -> Unit {
  match fv {
    FElement(
      tag~,
      ref_name~,
      attrs~,
      dyn_attrs~,
      props~,
      events~,
      children~,
      ..
    ) => {
      let tag_lower = tag.to_lower()
      let elem_svg = in_svg || tag_lower == "svg"
      let child_svg = if elem_svg &&
        (
          tag_lower == "foreignobject" ||
          tag_lower == "desc" ||
          tag_lower == "title"
        ) {
        false
      } else {
        elem_svg
      }
      sync_element_data(
        graph, doc, es, ref_name, attrs, dyn_attrs, props, events, refs, open_popovers,
        pre_hydration_edits, false,
      )
      if props_has_key(props, "__mbt_raw_html") ||
        (
          tag_lower == "textarea" &&
          props_has_key(props, "value") &&
          children.is_empty()
        ) {
        ()
      } else {
        es.children = reconcile_children(
          graph,
          doc,
          es.el.as_node(),
          es.children,
          children,
          child_svg,
          refs,
          open_popovers,
          pre_hydration_edits,
        )
      }
    }
    FText(_) | FDynText(_) | FDeferred(..) => ()
  }
}

///|
fn reconcile_children(
  graph : @Reactive.Graph,
  doc : @Dom.Document,
  parent : @Dom.Node,
  prev : Array[LiveDom],
  next : Array[FlatVNode],
  in_svg : Bool,
  refs : Map[String, @Dom.Element],
  open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)],
  pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)],
) -> Array[LiveDom] {
  let next_flat = strip_deferred(next)
  let prev_len = prev.length()
  let used : Array[Bool] = Array::make(prev_len, false)
  let keyed_prev : Map[String, Int32] = Map([])
  for i, p in prev {
    match p {
      LElement(es) =>
        match es.key {
          Some(k) => keyed_prev[es.tag + "\u{0}" + k] = i
          None => ()
        }
      LText(_) => ()
    }
  }
  let next_live : Array[LiveDom] = Array(capacity=next_flat.length())
  for i, fv in next_flat {
    match fv {
      FElement(tag~, key=Some(k), ..) => {
        let lookup = tag + "\u{0}" + k
        match keyed_prev.get(lookup) {
          Some(pidx) if !used[pidx] =>
            match prev[pidx] {
              LElement(es) => {
                used[pidx] = true
                patch_element(
                  graph, doc, es, fv, in_svg, refs, open_popovers, pre_hydration_edits,
                )
                next_live.push(LElement(es))
              }
              LText(_) =>
                next_live.push(
                  create_live_node(
                    graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
                  ),
                )
            }
          _ =>
            next_live.push(
              create_live_node(
                graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
              ),
            )
        }
      }
      FElement(tag~, key=None, ..) =>
        if i < prev_len && !used[i] {
          match prev[i] {
            LElement(es) if es.tag == tag && es.key is None => {
              used[i] = true
              patch_element(
                graph, doc, es, fv, in_svg, refs, open_popovers, pre_hydration_edits,
              )
              next_live.push(LElement(es))
            }
            _ =>
              next_live.push(
                create_live_node(
                  graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
                ),
              )
          }
        } else {
          next_live.push(
            create_live_node(
              graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
            ),
          )
        }
      FText(s) =>
        if i < prev_len && !used[i] {
          match prev[i] {
            LText(ts) => {
              used[i] = true
              dispose_opt_owner(ts.dyn_owner)
              ts.dyn_owner = None
              if ts.text != s {
                ts.text = s
                ts.node.set_text_content(s)
              }
              next_live.push(LText(ts))
            }
            LElement(_) =>
              next_live.push(
                create_live_node(
                  graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
                ),
              )
          }
        } else {
          next_live.push(
            create_live_node(
              graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
            ),
          )
        }
      FDynText(compute) =>
        if i < prev_len && !used[i] {
          match prev[i] {
            LText(ts) => {
              used[i] = true
              bind_dyn_text(graph, ts, compute)
              next_live.push(LText(ts))
            }
            LElement(_) =>
              next_live.push(
                create_live_node(
                  graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
                ),
              )
          }
        } else {
          next_live.push(
            create_live_node(
              graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
            ),
          )
        }
      FDeferred(..) => ()
    }
  }
  // Remove all unused old nodes first (cancelling listeners & hiding popovers).
  for i, p in prev {
    if !used[i] {
      dispose_live(p, true)
    }
  }
  // Sync DOM order backwards, never touching already-in-place nodes so focus is preserved.
  let mut next_sib : @Dom.Node? = None
  let mut j = next_live.length() - 1
  while j >= 0 {
    let dom_n = live_dom_node(next_live[j])
    let already_in_place = match
      (dom_n.parent_node(), dom_n.next_sibling(), next_sib) {
      (Some(p), Some(actual_next), Some(expected_next)) =>
        (p.is_same_node(parent) && actual_next.is_same_node(expected_next)) catch {
          _ => false
        }
      (Some(p), None, None) => p.is_same_node(parent) catch { _ => false }
      _ => false
    }
    if !already_in_place {
      match next_sib {
        Some(sib) => ignore(parent.insert_before(dom_n, sib)) catch { _ => () }
        None => ignore(parent.append_child(dom_n)) catch { _ => () }
      }
    }
    next_sib = Some(dom_n)
    j -= 1
  }
  next_live
}

///|
fn is_whitespace_text(n : @Dom.Node) -> Bool {
  if n.node_type() != 3 {
    return false
  }
  match n.text_content() {
    Some(s) => s.trim().to_owned() == ""
    None => true
  }
}

///|
fn is_text_separator_comment(n : @Dom.Node) -> Bool {
  n.node_type() == 8 && n.text_content() == Some("$")
}

///|
fn is_deferred_start_comment(n : @Dom.Node, path : String) -> Bool {
  n.node_type() == 8 && n.text_content() == Some("$d:" + path)
}

///|
fn is_deferred_end_comment(n : @Dom.Node, path : String) -> Bool {
  n.node_type() == 8 && n.text_content() == Some("/$d:" + path)
}

///|
fn hydrate_children(
  graph : @Reactive.Graph,
  doc : @Dom.Document,
  parent : @Dom.Node,
  expected : Array[FlatVNode],
  in_svg : Bool,
  refs : Map[String, @Dom.Element],
  open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)],
  pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)],
) -> Array[LiveDom] {
  let result : Array[LiveDom] = Array(capacity=expected.length())
  let mut cursor : @Dom.Node? = parent.first_child()
  for fv in expected {
    match fv {
      FDeferred(path~, children~) => {
        while true {
          match cursor {
            Some(c) if is_whitespace_text(c) || is_text_separator_comment(c) => {
              let next_c = c.next_sibling()
              ignore(parent.remove_child(c)) catch {
                _ => ()
              }
              cursor = next_c
            }
            _ => break
          }
        }
        match cursor {
          Some(c) if is_deferred_start_comment(c, path) => {
            let mut walk : @Dom.Node? = Some(c)
            let mut depth = 0
            while true {
              match walk {
                Some(w) => {
                  let next_w = w.next_sibling()
                  let is_start = is_deferred_start_comment(w, path)
                  let is_end = is_deferred_end_comment(w, path)
                  ignore(parent.remove_child(w)) catch {
                    _ => ()
                  }
                  if is_start {
                    depth += 1
                  } else if is_end {
                    depth -= 1
                    if depth <= 0 {
                      cursor = next_w
                      break
                    }
                  }
                  walk = next_w
                }
                None => {
                  cursor = None
                  break
                }
              }
            }
          }
          _ => ()
        }
        let created_list : Array[LiveDom] = []
        append_created_live(
          graph,
          doc,
          FDeferred(path~, children~),
          in_svg,
          refs,
          open_popovers,
          pre_hydration_edits,
          created_list,
        )
        for created in created_list {
          match cursor {
            Some(c) =>
              ignore(parent.insert_before(live_dom_node(created), c)) catch {
                _ => ()
              }
            None =>
              ignore(parent.append_child(live_dom_node(created))) catch {
                _ => ()
              }
          }
          result.push(created)
        }
      }
      FElement(
        tag~,
        key~,
        ref_name~,
        attrs~,
        dyn_attrs~,
        props~,
        events~,
        children~,
      ) => {
        // Skip indentation/newline whitespace text nodes & `<!--$-->` separators between SSR nodes.
        while true {
          match cursor {
            Some(c) if is_whitespace_text(c) || is_text_separator_comment(c) => {
              let next_c = c.next_sibling()
              ignore(parent.remove_child(c)) catch {
                _ => ()
              }
              cursor = next_c
            }
            _ => break
          }
        }
        let tag_lower = tag.to_lower()
        let elem_svg = in_svg || tag_lower == "svg"
        let child_svg = if elem_svg &&
          (
            tag_lower == "foreignobject" ||
            tag_lower == "desc" ||
            tag_lower == "title"
          ) {
          false
        } else {
          elem_svg
        }
        let adopted : LiveDom? = match cursor {
          Some(c) if c.node_type() == 1 => {
            let el : @Dom.Element = c.as_any().cast()
            if el.tag_name().to_lower() == tag_lower {
              cursor = c.next_sibling()
              let es : LiveElemState = {
                el,
                tag,
                key,
                attrs: Map([]),
                props: Map([]),
                event_slots: [],
                ime_subs: [],
                is_composing: false,
                mount_key: None,
                pending_mount_key: None,
                mount_owner: None,
                escape_cb: None,
                dyn_owner: None,
                children: [],
              }
              let edits_before = pre_hydration_edits.length()
              sync_element_data(
                graph, doc, es, ref_name, attrs, dyn_attrs, props, events, refs,
                open_popovers, pre_hydration_edits, true,
              )
              let had_pre_edit = pre_hydration_edits.length() > edits_before
              if props_has_key(props, "__mbt_raw_html") ||
                (
                  tag_lower == "textarea" &&
                  (props_has_key(props, "value") || had_pre_edit) &&
                  children.is_empty()
                ) {
                es.children = []
              } else {
                es.children = hydrate_children(
                  graph,
                  doc,
                  el.as_node(),
                  children,
                  child_svg,
                  refs,
                  open_popovers,
                  pre_hydration_edits,
                )
              }
              Some(LElement(es))
            } else {
              None
            }
          }
          _ => None
        }
        match adopted {
          Some(live) => result.push(live)
          None => {
            let created = create_live_node(
              graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
            )
            match cursor {
              Some(c) =>
                ignore(parent.insert_before(live_dom_node(created), c)) catch {
                  _ => ()
                }
              None =>
                ignore(parent.append_child(live_dom_node(created))) catch {
                  _ => ()
                }
            }
            result.push(created)
          }
        }
      }
      FText(s) => {
        while true {
          match cursor {
            Some(c) if is_text_separator_comment(c) => {
              let next_c = c.next_sibling()
              ignore(parent.remove_child(c)) catch {
                _ => ()
              }
              cursor = next_c
            }
            _ => break
          }
        }
        let adopted : LiveDom? = match cursor {
          Some(c) if c.node_type() == 3 => {
            cursor = c.next_sibling()
            let cur = c.text_content().unwrap_or("")
            if cur != s {
              c.set_text_content(s)
            }
            Some(LText({ node: c, text: s, dyn_owner: None, }))
          }
          _ => None
        }
        match adopted {
          Some(live) => result.push(live)
          None => {
            let created = create_live_node(
              graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
            )
            match cursor {
              Some(c) =>
                ignore(parent.insert_before(live_dom_node(created), c)) catch {
                  _ => ()
                }
              None =>
                ignore(parent.append_child(live_dom_node(created))) catch {
                  _ => ()
                }
            }
            result.push(created)
          }
        }
      }
      FDynText(compute) => {
        while true {
          match cursor {
            Some(c) if is_text_separator_comment(c) => {
              let next_c = c.next_sibling()
              ignore(parent.remove_child(c)) catch {
                _ => ()
              }
              cursor = next_c
            }
            _ => break
          }
        }
        let adopted : LiveDom? = match cursor {
          Some(c) if c.node_type() == 3 => {
            cursor = c.next_sibling()
            let cur = c.text_content().unwrap_or("")
            let ts : LiveTextState = { node: c, text: cur, dyn_owner: None, }
            bind_dyn_text(graph, ts, compute)
            Some(LText(ts))
          }
          _ => None
        }
        match adopted {
          Some(live) => result.push(live)
          None => {
            let created = create_live_node(
              graph, doc, fv, in_svg, refs, open_popovers, pre_hydration_edits,
            )
            match cursor {
              Some(c) =>
                ignore(parent.insert_before(live_dom_node(created), c)) catch {
                  _ => ()
                }
              None =>
                ignore(parent.append_child(live_dom_node(created))) catch {
                  _ => ()
                }
            }
            result.push(created)
          }
        }
      }
    }
  }
  // Remove any trailing unexpected DOM nodes left in SSR container.
  while true {
    match cursor {
      Some(extra) => {
        let next_c = extra.next_sibling()
        ignore(parent.remove_child(extra)) catch {
          _ => ()
        }
        cursor = next_c
      }
      None => break
    }
  }
  result
}

///|
fn non_empty_attr(el : @Dom.Element, name : String) -> String? {
  let v = el.get_attribute(name) catch { _ => None }
  match v {
    Some(s) if s != "" => Some(s)
    _ => None
  }
}

///|
fn sync_opt_attr(el : @Dom.Element, name : String, val : String?) -> Unit {
  match val {
    Some(v) =>
      if (el.get_attribute(name) catch { _ => None }) != Some(v) {
        el.set_attribute(name, v) catch {
          _ => ()
        }
      }
    None =>
      if (el.has_attribute(name) catch { _ => false }) {
        el.remove_attribute(name) catch {
          _ => ()
        }
      }
  }
}

///|
priv struct HeadSyncState {
  doc : @Dom.Document
  mut adopted : Bool
  owned_tags : Map[String, @Dom.Element]
  mut orig_title : String?
  mut orig_html_lang : String?
  mut orig_html_dir : String?
  mut has_html_lang : Bool
  mut has_html_dir : Bool
  owned_html_classes : Map[String, Bool]
  owned_body_classes : Map[String, Bool]
  owned_html_data : Map[String, Bool]
  owned_body_data : Map[String, Bool]
}

///|
fn HeadSyncState::new(doc : @Dom.Document) -> HeadSyncState {
  {
    doc,
    adopted: false,
    owned_tags: Map([]),
    orig_title: None,
    orig_html_lang: None,
    orig_html_dir: None,
    has_html_lang: false,
    has_html_dir: false,
    owned_html_classes: Map([]),
    owned_body_classes: Map([]),
    owned_html_data: Map([]),
    owned_body_data: Map([]),
  }
}

///|
fn HeadSyncState::head_element(self : HeadSyncState) -> @Dom.Element? {
  let head_any = self.doc.as_any().get_prop("head")
  if @JsRuntime.is_nullish(head_any) {
    self.doc.query_selector("head") catch {
      _ => None
    }
  } else {
    @Dom.Element::cast(head_any)
  }
}

///|
fn HeadSyncState::body_element(self : HeadSyncState) -> @Dom.Element? {
  match self.doc.body() {
    Some(b) => @Dom.Element::cast(b)
    None => None
  }
}

///|
fn HeadSyncState::adopt_ssr_head(self : HeadSyncState) -> Unit {
  if self.adopted {
    return
  }
  self.adopted = true
  let list = self.doc.query_selector_all("head [data-mbt-head]") catch {
    _ => return
  }
  let n = list.length()
  for i = 0; i < n; i = i + 1 {
    match list.item(i) {
      Some(node) =>
        match @Dom.Element::cast(node.as_any()) {
          Some(el) => {
            let tag = el.tag_name().to_lower()
            let key_opt = non_empty_attr(el, "data-mbt-head")
            let id_opt : String? = match tag {
              "meta" => {
                let m : @Ui.ResolvedMeta = {
                  key: key_opt,
                  name: non_empty_attr(el, "name"),
                  property: non_empty_attr(el, "property"),
                  content: (el.get_attribute("content") catch { _ => None }).unwrap_or(
                    "",
                  ),
                }
                Some(@Ui.head_meta_identity(m))
              }
              "link" => {
                let l : @Ui.ResolvedLink = {
                  key: key_opt,
                  rel: (el.get_attribute("rel") catch { _ => None }).unwrap_or(
                    "",
                  ),
                  href: (el.get_attribute("href") catch { _ => None }).unwrap_or(
                    "",
                  ),
                  as_: non_empty_attr(el, "as"),
                  type_: non_empty_attr(el, "type"),
                  media: non_empty_attr(el, "media"),
                  crossorigin: non_empty_attr(el, "crossorigin"),
                  sizes: non_empty_attr(el, "sizes"),
                  hreflang: non_empty_attr(el, "hreflang"),
                }
                Some(@Ui.head_link_identity(l))
              }
              "style" => {
                let s : @Ui.ResolvedStyle = {
                  key: key_opt,
                  css: el.as_node().text_content().unwrap_or(""),
                }
                Some(@Ui.head_style_identity(s))
              }
              "script" => {
                let j : @Ui.ResolvedJsonLd = {
                  key: key_opt,
                  json: el.as_node().text_content().unwrap_or(""),
                }
                Some(@Ui.head_json_ld_identity(j))
              }
              _ => None
            }
            match id_opt {
              Some(id) =>
                if !self.owned_tags.contains(id) {
                  self.owned_tags[id] = el
                }
              None => ()
            }
          }
          None => ()
        }
      None => ()
    }
  }
}

///|
fn sync_class_tokens(
  el : @Dom.Element,
  owned : Map[String, Bool],
  next : Array[String],
) -> Unit {
  let cl = el.class_list()
  let next_map : Map[String, Bool] = Map([])
  for tok in next {
    if tok != "" {
      next_map[tok] = true
    }
  }
  let removed : Array[String] = []
  for tok, _ in owned {
    if !next_map.contains(tok) {
      removed.push(tok)
    }
  }
  for tok in removed {
    ignore(cl.remove([tok])) catch {
      _ => ()
    }
    owned.remove(tok)
  }
  for tok, _ in next_map {
    if !owned.contains(tok) {
      ignore(cl.add([tok])) catch {
        _ => ()
      }
      owned[tok] = true
    }
  }
}

///|
fn sync_data_attrs(
  el : @Dom.Element,
  owned : Map[String, Bool],
  next : Map[String, String],
) -> Unit {
  let removed : Array[String] = []
  for k, _ in owned {
    if !next.contains(k) {
      removed.push(k)
    }
  }
  for k in removed {
    el.remove_attribute(k) catch {
      _ => ()
    }
    owned.remove(k)
  }
  for k, v in next {
    if @Ui.is_safe_data_attr_name(k) {
      sync_opt_attr(el, k, Some(v))
      owned[k] = true
    }
  }
}

///|
fn HeadSyncState::sync(
  self : HeadSyncState,
  resolved : @Ui.ResolvedHead,
) -> Unit {
  self.adopt_ssr_head()
  // 1. Title
  match resolved.title {
    Some(t) => {
      if self.orig_title is None {
        self.orig_title = Some(self.doc.title())
      }
      if self.doc.title() != t {
        self.doc.set_title(t)
      }
    }
    None =>
      match self.orig_title {
        Some(orig) => {
          if self.doc.title() != orig {
            self.doc.set_title(orig)
          }
          self.orig_title = None
        }
        None => ()
      }
  }
  // 2. <head> child tags (<meta>, <link>, <style>, JSON-LD)
  match self.head_element() {
    Some(head_el) => {
      let next_ids : Map[String, Bool] = Map([])
      for m in resolved.meta {
        let id = @Ui.head_meta_identity(m)
        next_ids[id] = true
        let el = match self.owned_tags.get(id) {
          Some(existing) => existing
          None => {
            let created = self.doc.create_element("meta") catch {
              _ => continue
            }
            created.set_attribute("data-mbt-head", m.key.unwrap_or("")) catch {
              _ => ()
            }
            ignore(head_el.append_child(created.as_node())) catch {
              _ => ()
            }
            self.owned_tags[id] = created
            created
          }
        }
        sync_opt_attr(el, "name", m.name)
        sync_opt_attr(el, "property", m.property)
        sync_opt_attr(el, "content", Some(m.content))
      }
      for l in resolved.links {
        if @Ui.is_dangerous_url(l.href) {
          continue
        }
        let id = @Ui.head_link_identity(l)
        next_ids[id] = true
        let el = match self.owned_tags.get(id) {
          Some(existing) => existing
          None => {
            let created = self.doc.create_element("link") catch {
              _ => continue
            }
            created.set_attribute("data-mbt-head", l.key.unwrap_or("")) catch {
              _ => ()
            }
            ignore(head_el.append_child(created.as_node())) catch {
              _ => ()
            }
            self.owned_tags[id] = created
            created
          }
        }
        sync_opt_attr(el, "rel", Some(l.rel))
        sync_opt_attr(el, "href", Some(l.href))
        sync_opt_attr(el, "as", l.as_)
        sync_opt_attr(el, "type", l.type_)
        sync_opt_attr(el, "media", l.media)
        sync_opt_attr(el, "crossorigin", l.crossorigin)
        sync_opt_attr(el, "sizes", l.sizes)
        sync_opt_attr(el, "hreflang", l.hreflang)
      }
      for s in resolved.styles {
        let safe_css = @Ui.sanitize_head_style(s.css)
        let id = @Ui.head_style_identity(s)
        next_ids[id] = true
        let el = match self.owned_tags.get(id) {
          Some(existing) => existing
          None => {
            let created = self.doc.create_element("style") catch {
              _ => continue
            }
            created.set_attribute("data-mbt-head", s.key.unwrap_or("")) catch {
              _ => ()
            }
            ignore(head_el.append_child(created.as_node())) catch {
              _ => ()
            }
            self.owned_tags[id] = created
            created
          }
        }
        if el.as_node().text_content() != Some(safe_css) {
          el.as_node().set_text_content(safe_css)
        }
      }
      for j in resolved.json_ld {
        let id = @Ui.head_json_ld_identity(j)
        next_ids[id] = true
        let el = match self.owned_tags.get(id) {
          Some(existing) => existing
          None => {
            let created = self.doc.create_element("script") catch {
              _ => continue
            }
            created.set_attribute("type", "application/ld+json") catch {
              _ => ()
            }
            created.set_attribute("data-mbt-head", j.key.unwrap_or("")) catch {
              _ => ()
            }
            ignore(head_el.append_child(created.as_node())) catch {
              _ => ()
            }
            self.owned_tags[id] = created
            created
          }
        }
        if el.as_node().text_content() != Some(j.json) {
          el.as_node().set_text_content(j.json)
        }
      }
      let stale : Array[String] = []
      for id, _ in self.owned_tags {
        if !next_ids.contains(id) {
          stale.push(id)
        }
      }
      for id in stale {
        match self.owned_tags.get(id) {
          Some(el) => {
            match el.as_node().parent_node() {
              Some(p) => ignore(p.remove_child(el.as_node())) catch { _ => () }
              None => ()
            }
            self.owned_tags.remove(id)
          }
          None => ()
        }
      }
    }
    None => ()
  }
  // 3. <html> attributes (lang, dir, framework-owned class tokens, data-*)
  match self.doc.document_element() {
    Some(html_el) => {
      match resolved.html_lang {
        Some(l) => {
          if !self.has_html_lang {
            self.has_html_lang = true
            self.orig_html_lang = html_el.get_attribute("lang") catch {
              _ => None
            }
          }
          sync_opt_attr(html_el, "lang", Some(l))
        }
        None =>
          if self.has_html_lang {
            sync_opt_attr(html_el, "lang", self.orig_html_lang)
            self.has_html_lang = false
            self.orig_html_lang = None
          }
      }
      match resolved.html_dir {
        Some(d) => {
          if !self.has_html_dir {
            self.has_html_dir = true
            self.orig_html_dir = html_el.get_attribute("dir") catch {
              _ => None
            }
          }
          sync_opt_attr(html_el, "dir", Some(d))
        }
        None =>
          if self.has_html_dir {
            sync_opt_attr(html_el, "dir", self.orig_html_dir)
            self.has_html_dir = false
            self.orig_html_dir = None
          }
      }
      sync_class_tokens(html_el, self.owned_html_classes, resolved.html_class)
      sync_data_attrs(html_el, self.owned_html_data, resolved.html_data)
    }
    None => ()
  }
  // 4. <body> attributes (framework-owned class tokens, data-*)
  match self.body_element() {
    Some(body_el) => {
      sync_class_tokens(body_el, self.owned_body_classes, resolved.body_class)
      sync_data_attrs(body_el, self.owned_body_data, resolved.body_data)
    }
    None => ()
  }
}

///|
fn HeadSyncState::dispose(self : HeadSyncState) -> Unit {
  self.sync(@Ui.ResolvedHead::empty())
  self.owned_tags.clear()
}

///|
fn scroll_to_url_hash(doc : @Dom.Document, url : String) -> Bool {
  let bytes = url.to_array()
  let mut hash_pos = -1
  for i = 0; i < bytes.length(); i = i + 1 {
    if bytes[i] == '#' {
      hash_pos = i
      break
    }
  }
  if hash_pos < 0 || hash_pos + 1 >= url.length() {
    return false
  }
  let frag = url[hash_pos + 1:].to_owned()
  if frag == "" {
    return false
  }
  let target : @Dom.Element? = match
    (doc.get_element_by_id(frag) catch { _ => None }) {
    Some(el) => Some(el)
    None => None
  }
  match target {
    Some(el) => {
      ignore(
        el
        .as_any()
        .call("scrollIntoView", FixedArray::make(0, @JsRuntime.undefined())),
      )
      true
    }
    None => false
  }
}

///|
fn same_origin_router_path(href : String) -> String? {
  if href == "" || href.has_prefix("#") || @Ui.is_dangerous_url(href) {
    return None
  }
  try {
    let loc = @Window.location()
    let origin = loc.origin()
    if origin != "" && origin != "null" {
      let url_ctor = @JsRuntime.global_this()["URL"]
      if !@JsRuntime.is_nullish(url_ctor) {
        let resolved = @JsRuntime.try_sync(fn() {
          @JsRuntime.js_new(url_ctor, [
            @JsRuntime.any(href),
            @JsRuntime.any(loc.href()),
          ])
        })
        let res_origin = resolved["origin"].to_string()
        if res_origin == origin {
          let pathname = resolved["pathname"].to_string()
          let search = resolved["search"].to_string()
          let hash = resolved["hash"].to_string()
          let full = pathname + search + hash
          return Some(if full == "" { "/" } else { full })
        }
        return None
      }
    }
  } catch {
    _ => ()
  }
  if href.has_prefix("/") && !href.has_prefix("//") && !href.has_prefix("/\\") {
    return Some(href)
  }
  None
}

///|
/// Decode an optional hydration JSON string into `Json?`, raising `InvalidHydrationJson` on malformed JSON.
pub fn decode_hydration_json(raw : String?) -> Json? raise UiHtmlMountError {
  match raw {
    None => None
    Some(text) => {
      let trimmed = text.trim().to_owned()
      if trimmed == "" {
        None
      } else {
        Some(@UiHtml.parse_hydration_state(trimmed)) catch {
          err => raise InvalidHydrationJson(err.to_string())
        }
      }
    }
  }
}

///|
/// Read the current browser path (`pathname + search + hash`) from `window.location`.
pub fn current_browser_url() -> String {
  try {
    let loc = @Window.location()
    loc.pathname() + loc.search() + loc.hash()
  } catch {
    _ => "/"
  }
}

///|
/// Mount `comp` inside an existing `@Dom.Element`, optionally seeding SSR `hydrated_state`.
/// When `hydrate` is `true` and `container` already contains SSR markup, existing DOM nodes are adopted in place.
/// `restore` controls history state restore (`#11209`, defaults to `true`), `sync_head` controls `<head>` sync,
/// and `scroll` controls browser scroll restoration & `#hash` scrolling.
pub fn[Props, Model, Msg] mount_in_element(
  doc : @Dom.Document,
  container : @Dom.Element,
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  hydrated_state? : Json,
  hydrate~ : Bool = false,
  intercept_links~ : Bool = true,
  restore~ : Bool = true,
  sync_head~ : Bool = true,
  scroll~ : Bool = true,
  mount_hooks? : DomMountHook,
) -> MountedDomRoot[Model, Msg] {
  let rt = @Ui.RuntimeContext::new(
    initial_url=current_browser_url(),
    hydrated_state?,
    restore~,
  )
  let refs : Map[String, @Dom.Element] = Map([])
  let live_children : Ref[Array[LiveDom]] = Ref([])
  let open_popovers : Array[(@Dom.Element, (@Ui.DomEventPayload) -> Unit)] = []
  let pre_hydration_edits : Array[(@Dom.Element, Bool, Bool)] = []
  let head_sync = HeadSyncState::new(doc)
  let pending_push_scroll : Ref[String?] = Ref(None)
  let scroll_gen : Ref[Int32] = Ref(0)
  let active_raf_id : Ref[Int32?] = Ref(None)
  let cancel_scroll_restore = fn() {
    scroll_gen.val += 1
    match active_raf_id.val {
      Some(rid) => {
        @JsRuntime.cancel_animation_frame(rid)
        active_raf_id.val = None
      }
      None => ()
    }
  }
  let apply_scroll_for_push = fn(next_url : String) {
    if !scroll {
      return
    }
    cancel_scroll_restore()
    if !scroll_to_url_hash(doc, next_url) {
      @Window.window().scroll_to_double(0.0, 0.0) catch {
        _ => ()
      }
    }
  }
  let did_initial_mount = Ref(false)
  let flushing = Ref(false)
  let needs_reflush = Ref(false)
  let graph = rt.graph()
  let tree = @Ui.MountedTree::mount(comp, props, rt)
  let flush_dom = () => {
    if flushing.val {
      needs_reflush.val = true
      return
    }
    flushing.val = true
    while true {
      needs_reflush.val = false
      refs.clear()
      open_popovers.clear()
      let flat = flatten_root(tree.render())
      if !did_initial_mount.val {
        did_initial_mount.val = true
        let has_existing = container.first_child() is Some(_)
        if hydrate && has_existing {
          live_children.val = hydrate_children(
            graph,
            doc,
            container.as_node(),
            flat,
            false,
            refs,
            open_popovers,
            pre_hydration_edits,
          )
        } else {
          // Clear any fallback placeholder nodes on a fresh non-hydrated mount.
          while true {
            match container.first_child() {
              Some(ch) =>
                ignore(container.remove_child(ch)) catch {
                  _ => break
                }
              None => break
            }
          }
          live_children.val = reconcile_children(
            graph,
            doc,
            container.as_node(),
            [],
            flat,
            false,
            refs,
            open_popovers,
            pre_hydration_edits,
          )
        }
      } else {
        live_children.val = reconcile_children(
          graph,
          doc,
          container.as_node(),
          live_children.val,
          flat,
          false,
          refs,
          open_popovers,
          pre_hydration_edits,
        )
      }
      sync_connected_popovers(live_children.val)
      sync_connected_mounts(graph, live_children.val, mount_hooks)
      if sync_head {
        head_sync.sync(tree.resolved_head())
      }
      if !needs_reflush.val {
        break
      }
    }
    flushing.val = false
    tree.sync_subs()
    match pending_push_scroll.val {
      Some(next_url) => {
        pending_push_scroll.val = None
        apply_scroll_for_push(next_url)
      }
      None => ()
    }
    if !pre_hydration_edits.is_empty() {
      let pending = pre_hydration_edits.copy()
      pre_hydration_edits.clear()
      for edit in pending {
        let el = edit.0
        if edit.1 {
          try {
            let ev = @Event.Event::new("input", bubbles=true)
            ignore(el.dispatch_event(ev))
          } catch {
            _ => ()
          }
        }
        if edit.2 {
          try {
            let ev = @Event.Event::new("change", bubbles=true)
            ignore(el.dispatch_event(ev))
          } catch {
            _ => ()
          }
        }
      }
    }
  }
  // Browser scroll restoration & 200ms replaceState throttling state.
  let prev_scroll_restoration : Ref[@Window.ScrollRestoration?] = Ref(None)
  let scroll_positions : Map[String, (Double, Double)] = Map([])
  let next_scroll_id : Ref[Int32] = Ref(1)
  let pending_replace_url : Ref[String?] = Ref(None)
  let replace_timer_id : Ref[Int32?] = Ref(None)
  let beforeunload_sub : Ref[@JsRuntime.Subscription?] = Ref(None)
  let last_non_hash_url : Ref[String] = Ref(
    strip_url_hash(current_browser_url()),
  )
  let ensure_scroll_key = fn() -> String {
    try {
      let hist = @Window.history()
      let st = hist.state()
      let existing = read_js_string(st, "__mbtScrollId")
      if existing != "" {
        return existing
      }
      let key = "mbt_s_" + next_scroll_id.val.to_string()
      next_scroll_id.val += 1
      let next_st = if @JsRuntime.is_nullish(st) || !@JsRuntime.is_object(st) {
        @JsRuntime.new_object()
      } else {
        @JsRuntime.object_assign(@JsRuntime.new_object(), st)
      }
      next_st.set_prop_safe("__mbtScrollId", @JsRuntime.any(key))
      hist.replace_state(next_st, "")
      key
    } catch {
      _ => ""
    }
  }
  let make_fresh_scroll_state = fn() -> @JsRuntime.Any {
    let key = "mbt_s_" + next_scroll_id.val.to_string()
    next_scroll_id.val += 1
    let st = @JsRuntime.new_object()
    st.set_prop_safe("__mbtScrollId", @JsRuntime.any(key))
    st
  }
  let save_current_scroll = fn() {
    if !scroll {
      return
    }
    try {
      let k = ensure_scroll_key()
      if k != "" {
        let win = @Window.window()
        scroll_positions[k] = (win.scroll_x(), win.scroll_y())
      }
    } catch {
      _ => ()
    }
  }
  let restore_scroll_for_popstate = fn() {
    if !scroll {
      return
    }
    cancel_scroll_restore()
    let my_gen = scroll_gen.val
    try {
      let hist = @Window.history()
      let k = read_js_string(hist.state(), "__mbtScrollId")
      let (tx, ty) = match scroll_positions.get(k) {
        Some(pos) => pos
        None => (0.0, 0.0)
      }
      let win = @Window.window()
      win.scroll_to_double(tx, ty)
      let retry = fn() {
        if scroll_gen.val == my_gen {
          let cur_y = win.scroll_y()
          let cur_x = win.scroll_x()
          if (cur_y - ty).abs() > 2.0 || (cur_x - tx).abs() > 2.0 {
            win.scroll_to_double(tx, ty) catch {
              _ => ()
            }
          }
        }
      }
      let rid = @JsRuntime.request_animation_frame(fn(_) {
        active_raf_id.val = None
        retry()
      })
      active_raf_id.val = Some(rid)
      // Web fonts clamp retry (`#11639`): retry once document.fonts.ready settles.
      let fonts = doc.as_any().get_prop("fonts")
      if !@JsRuntime.is_nullish(fonts) {
        let ready = fonts.get_prop("ready")
        if !@JsRuntime.is_nullish(ready) {
          ignore(
            ready.call_method("then", [
              @JsRuntime.from_fn1(fn(_ : @JsRuntime.Any) { retry() }),
            ]) catch {
              _ => @JsRuntime.undefined()
            },
          )
        }
      }
    } catch {
      _ => ()
    }
  }
  let apply_replace_url = fn(url : String) {
    last_non_hash_url.val = strip_url_hash(url)
    try {
      let hist = @Window.history()
      let cur_state = hist.state()
      hist.replace_state(cur_state, "", url~)
    } catch {
      _ => ()
    }
  }
  let cancel_replace_timer = fn() {
    match replace_timer_id.val {
      Some(tid) => {
        @JsRuntime.clear_timeout(tid)
        replace_timer_id.val = None
      }
      None => ()
    }
  }
  let flush_pending_replace = fn() {
    cancel_replace_timer()
    match pending_replace_url.val {
      Some(url) => {
        pending_replace_url.val = None
        apply_replace_url(url)
      }
      None => ()
    }
  }
  let schedule_throttled_replace = fn(url : String) {
    match replace_timer_id.val {
      Some(_) => pending_replace_url.val = Some(url)
      None => {
        apply_replace_url(url)
        pending_replace_url.val = None
        let tid = @JsRuntime.set_timeout(
          fn() {
            replace_timer_id.val = None
            match pending_replace_url.val {
              Some(tail_url) => {
                pending_replace_url.val = None
                apply_replace_url(tail_url)
              }
              None => ()
            }
          },
          200,
        )
        replace_timer_id.val = Some(tid)
      }
    }
  }
  let sync_beforeunload = fn(blocked : Bool) {
    if blocked {
      if beforeunload_sub.val is None {
        try {
          let win = @Window.window()
          let et : @Event.EventTarget = @JsRuntime.any(win).cast()
          let sub = et.on("beforeunload", fn(raw_ev) {
            raw_ev.prevent_default() catch {
              _ => ()
            }
            @JsRuntime.any(raw_ev).set_prop_safe(
              "returnValue",
              @JsRuntime.any(""),
            )
          })
          beforeunload_sub.val = Some(sub)
        } catch {
          _ => ()
        }
      }
    } else {
      match beforeunload_sub.val {
        Some(sub) => {
          sub.cancel()
          beforeunload_sub.val = None
        }
        None => ()
      }
    }
  }
  rt.set_on_blocked_change(sync_beforeunload)
  sync_beforeunload(rt.is_router_blocked())
  if scroll {
    try {
      let hist = @Window.history()
      prev_scroll_restoration.val = Some(hist.scroll_restoration())
      hist.set_scroll_restoration(@Window.ScrollRestoration::Manual)
      ignore(ensure_scroll_key())
    } catch {
      _ => ()
    }
  }
  rt.set_host_effect_handler(fn(kind, target, arg) {
    match kind {
      "focus" =>
        match refs.get(target) {
          Some(el) => {
            ignore(
              el
              .as_any()
              .call("focus", FixedArray::make(0, @JsRuntime.undefined())),
            )
            "true"
          }
          None => "false"
        }
      "blur" =>
        match refs.get(target) {
          Some(el) => {
            ignore(
              el
              .as_any()
              .call("blur", FixedArray::make(0, @JsRuntime.undefined())),
            )
            "true"
          }
          None => "false"
        }
      "measure" =>
        match refs.get(target) {
          Some(el) =>
            try {
              let r : @Geometry.DOMRect = el.get_bounding_client_rect()
              "\{r.x()},\{r.y()},\{r.width()},\{r.height()}"
            } catch {
              _ => "none"
            }
          None => "none"
        }
      "router_push" =>
        try {
          flush_pending_replace()
          save_current_scroll()
          let hist = @Window.history()
          let next_st = if scroll {
            make_fresh_scroll_state()
          } else {
            @JsRuntime.undefined()
          }
          hist.push_state(next_st, "", url=arg)
          last_non_hash_url.val = strip_url_hash(arg)
          pending_push_scroll.val = Some(arg)
          "navigated"
        } catch {
          _ => "blocked"
        }
      "router_replace" =>
        try {
          cancel_replace_timer()
          pending_replace_url.val = None
          let hist = @Window.history()
          hist.replace_state(hist.state(), "", url=arg)
          last_non_hash_url.val = strip_url_hash(arg)
          "navigated"
        } catch {
          _ => "blocked"
        }
      "router_patch_search_replace" => {
        schedule_throttled_replace(arg)
        "navigated"
      }
      "router_back" =>
        try {
          flush_pending_replace()
          save_current_scroll()
          @Window.history().back()
          "navigated"
        } catch {
          _ => "blocked"
        }
      "router_forward" =>
        try {
          flush_pending_replace()
          save_current_scroll()
          @Window.history().forward()
          "navigated"
        } catch {
          _ => "blocked"
        }
      _ => ""
    }
  })
  let extra_subs : Array[@JsRuntime.Subscription] = []
  // 1. Browser History popstate + scroll + pagehide listeners.
  try {
    let win = @Window.window()
    let et : @Event.EventTarget = @JsRuntime.any(win).cast()
    extra_subs.push(
      et.on("popstate", fn(_) {
        flush_pending_replace()
        let next_url = current_browser_url()
        let next_base = strip_url_hash(next_url)
        let prev_base = last_non_hash_url.val
        last_non_hash_url.val = next_base
        rt.notify_url(next_url)
        if next_base != prev_base {
          restore_scroll_for_popstate()
        }
      }),
    )
    if scroll {
      extra_subs.push(et.on("wheel", fn(_) { cancel_scroll_restore() }))
      extra_subs.push(et.on("touchstart", fn(_) { cancel_scroll_restore() }))
      extra_subs.push(et.on("scroll", fn(_) { save_current_scroll() }))
    }
    extra_subs.push(
      et.on("pagehide", fn(_) {
        flush_pending_replace()
        save_current_scroll()
      }),
    )
  } catch {
    _ => ()
  }
  // 2. Document-level Escape key routing for open top-layer popovers when focus is outside the dialog.
  let doc_et : @Event.EventTarget = doc.as_any().cast()
  // 2b. Flush persisted queries when the document becomes hidden (`#11212`).
  extra_subs.push(
    doc_et.on("visibilitychange", fn(_) {
      let state_any = doc.as_any().get_prop("visibilityState")
      let is_hidden = !@JsRuntime.is_nullish(state_any) &&
        state_any.to_string() == "hidden"
      rt.set_visible(!is_hidden)
    }),
  )
  extra_subs.push(
    doc_et.on("keydown", fn(raw_ev) {
      if open_popovers.is_empty() {
        return
      }
      let payload = extract_event_payload(raw_ev)
      if payload.key() != "Escape" {
        return
      }
      let (top_el, cb) = open_popovers[open_popovers.length() - 1]
      let already_inside = match raw_ev.target() {
        Some(t) => {
          let tn : @Dom.Node = @JsRuntime.any(t).cast()
          top_el.contains(tn) catch {
            _ => false
          }
        }
        None => false
      }
      if !already_inside {
        raw_ev.prevent_default() catch {
          _ => ()
        }
        cb(payload)
      }
    }),
  )
  // 3. Same-origin <a href="..."> click interception for BrowserRouter.
  if intercept_links {
    extra_subs.push(
      container
      .as_event_target()
      .on("click", fn(raw_ev) {
        let ev_any = @JsRuntime.any(raw_ev)
        let prevented : Bool = if @JsRuntime.is_nullish(
            ev_any.get_prop("defaultPrevented"),
          ) {
          false
        } else {
          ev_any.get_prop("defaultPrevented").cast()
        }
        if prevented {
          return
        }
        let btn_any = ev_any.get_prop("button")
        let btn : Int32 = if @JsRuntime.is_nullish(btn_any) {
          0
        } else {
          btn_any.cast()
        }
        if btn != 0 {
          return
        }
        for mod_key in ["metaKey", "ctrlKey", "shiftKey", "altKey"] {
          let m_any = ev_any.get_prop(mod_key)
          if !@JsRuntime.is_nullish(m_any) {
            let pressed : Bool = m_any.cast()
            if pressed {
              return
            }
          }
        }
        let target_el : @Dom.Element? = match raw_ev.target() {
          Some(t) => {
            let tn : @Dom.Node = @JsRuntime.any(t).cast()
            if tn.node_type() == 1 {
              Some(tn.as_any().cast())
            } else {
              match tn.parent_node() {
                Some(pn) if pn.node_type() == 1 => Some(pn.as_any().cast())
                _ => None
              }
            }
          }
          None => None
        }
        match target_el {
          Some(el) => {
            let anchor = el.closest("a[href]") catch { _ => None }
            match anchor {
              Some(a) => {
                let has_download = a.has_attribute("download") catch {
                  _ => false
                }
                let has_no_router = a.has_attribute("data-no-router") catch {
                  _ => false
                }
                let target_attr = a.get_attribute("target") catch { _ => None }
                let target_blocks_router = match target_attr {
                  None => false
                  Some(t) => t != "" && t.to_lower() != "_self"
                }
                if has_download || has_no_router || target_blocks_router {
                  return
                }
                let href = (a.get_attribute("href") catch { _ => None }).unwrap_or(
                  "",
                )
                if @Ui.is_dangerous_url(href) {
                  raw_ev.prevent_default() catch {
                    _ => ()
                  }
                  return
                }
                match same_origin_router_path(href) {
                  Some(next_path) => {
                    raw_ev.prevent_default() catch {
                      _ => ()
                    }
                    if rt.check_router_blocked("push", next_path) {
                      return
                    }
                    flush_pending_replace()
                    save_current_scroll()
                    let next_st = if scroll {
                      make_fresh_scroll_state()
                    } else {
                      @JsRuntime.undefined()
                    }
                    @Window.history().push_state(next_st, "", url=next_path) catch {
                      _ => ()
                    }
                    rt.notify_url(next_path)
                    apply_scroll_for_push(next_path)
                  }
                  None => ()
                }
              }
              None => ()
            }
          }
          None => ()
        }
      }),
    )
  }
  rt.set_on_dirty(flush_dom)
  flush_dom()
  {
    tree,
    dispose_all: () => {
      flush_pending_replace()
      cancel_scroll_restore()
      match prev_scroll_restoration.val {
        Some(prev_sr) =>
          @Window.history().set_scroll_restoration(prev_sr) catch {
            _ => ()
          }
        None => ()
      }
      match beforeunload_sub.val {
        Some(s) => {
          s.cancel()
          beforeunload_sub.val = None
        }
        None => ()
      }
      for s in extra_subs {
        s.cancel()
      }
      extra_subs.clear()
      for live in live_children.val {
        dispose_live(live, true)
      }
      live_children.val = []
      open_popovers.clear()
      refs.clear()
      if sync_head {
        head_sync.dispose()
      }
      tree.dispose()
    },
  }
}

///|
/// Mount `comp` into the DOM element with `id` on `doc`.
pub fn[Props, Model, Msg] mount_by_id(
  doc : @Dom.Document,
  id : String,
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  intercept_links~ : Bool = true,
  restore~ : Bool = true,
  sync_head~ : Bool = true,
  scroll~ : Bool = true,
  mount_hooks? : DomMountHook,
) -> MountedDomRoot[Model, Msg] raise UiHtmlMountError {
  let el = doc.get_element_by_id(id) catch {
    err => raise DomOperationFailed(err.to_string())
  }
  match el {
    Some(container) =>
      mount_in_element(
        doc,
        container,
        comp,
        props,
        hydrate=false,
        intercept_links~,
        restore~,
        sync_head~,
        scroll~,
        mount_hooks?,
      )
    None => raise ElementNotFound(id)
  }
}

///|
/// Hydrate `comp` into the DOM element with `id` using the SSR JSON payload in `script_id`,
/// adopting existing SSR DOM nodes in place with zero client refetches for hydrated `"~query"` entries.
pub fn[Props, Model, Msg] hydrate_by_id(
  doc : @Dom.Document,
  id : String,
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  script_id~ : String = @UiHtml.HYDRATION_SCRIPT_ID,
  intercept_links~ : Bool = true,
  restore~ : Bool = true,
  sync_head~ : Bool = true,
  scroll~ : Bool = true,
  mount_hooks? : DomMountHook,
) -> MountedDomRoot[Model, Msg] raise UiHtmlMountError {
  let el = doc.get_element_by_id(id) catch {
    err => raise DomOperationFailed(err.to_string())
  }
  let container = match el {
    Some(c) => c
    None => raise ElementNotFound(id)
  }
  let raw_json : String? = try {
    match doc.get_element_by_id(script_id) {
      Some(s_el) => s_el.as_node().text_content()
      None => None
    }
  } catch {
    _ => None
  }
  let hydrated = decode_hydration_json(raw_json)
  match hydrated {
    Some(state) =>
      mount_in_element(
        doc,
        container,
        comp,
        props,
        hydrated_state=state,
        hydrate=true,
        intercept_links~,
        restore~,
        sync_head~,
        scroll~,
        mount_hooks?,
      )
    None =>
      mount_in_element(
        doc,
        container,
        comp,
        props,
        hydrate=true,
        intercept_links~,
        restore~,
        sync_head~,
        scroll~,
        mount_hooks?,
      )
  }
}

///|
/// Hydrate `comp` when an SSR hydration script exists, or fall back cleanly to `mount_by_id`.
pub fn[Props, Model, Msg] hydrate_or_mount_by_id(
  doc : @Dom.Document,
  id : String,
  comp : @Ui.UiComp[Props, Model, Msg, @Ui.NoEnv],
  props : Props,
  script_id~ : String = @UiHtml.HYDRATION_SCRIPT_ID,
  intercept_links~ : Bool = true,
  restore~ : Bool = true,
  sync_head~ : Bool = true,
  scroll~ : Bool = true,
  mount_hooks? : DomMountHook,
) -> MountedDomRoot[Model, Msg] raise UiHtmlMountError {
  let el = doc.get_element_by_id(id) catch {
    err => raise DomOperationFailed(err.to_string())
  }
  let container = match el {
    Some(c) => c
    None => raise ElementNotFound(id)
  }
  let raw_json : String? = try {
    match doc.get_element_by_id(script_id) {
      Some(s_el) => s_el.as_node().text_content()
      None => None
    }
  } catch {
    _ => None
  }
  let decoded : Json? = decode_hydration_json(raw_json) catch { _ => None }
  match decoded {
    Some(state) =>
      mount_in_element(
        doc,
        container,
        comp,
        props,
        hydrated_state=state,
        hydrate=true,
        intercept_links~,
        restore~,
        sync_head~,
        scroll~,
        mount_hooks?,
      )
    None => {
      let has_ssr_marker = match container.first_child() {
        Some(ch) =>
          ch.node_type() == 8 ||
          (container.has_attribute("data-ssr") catch { _ => false }) ||
          (doc.query_selector("head [data-mbt-head]") catch { _ => None })
          is Some(_)
        None => false
      }
      mount_in_element(
        doc,
        container,
        comp,
        props,
        hydrate=has_ssr_marker,
        intercept_links~,
        restore~,
        sync_head~,
        scroll~,
        mount_hooks?,
      )
    }
  }
}
