///|
fn dom_warn_js(msg : String) -> Unit {
  let con = @JsRuntime.global_this().get_prop("console")
  if !@JsRuntime.is_nullish(con) {
    let w = con.get_prop("warn")
    if !@JsRuntime.is_nullish(w) {
      ignore(con.call("warn", [@JsRuntime.any(msg)]))
    }
  }
}

///|
extern "js" fn dom_child_elements_raw_js(
  parent : @JsRuntime.Any,
) -> FixedArray[@Dom.Element] =
  #|(parent) => {
  #|  const out = [];
  #|  if (!parent || !parent.childNodes) return out;
  #|  const list = parent.childNodes;
  #|  for (let i = 0; i < list.length; i++) {
  #|    const child = list[i];
  #|    if (child && child.nodeType === 1) out.push(child);
  #|  }
  #|  return out;
  #|}

///|
extern "js" fn dom_tag_lower_js(el : @JsRuntime.Any) -> String =
  #|(el) => (el && el.tagName ? String(el.tagName).toLowerCase() : "")

///|
fn expected_ssr_tag(
  kind : @UiHostCore.NativeKind,
  props : Array[@UiHostCore.HostProp],
) -> String {
  for p in props {
    match p {
      CustomProp("__html_tag", Str(raw)) =>
        match @UiHostCore.sanitize_semantic_html_tag(raw) {
          Some(tag) => return tag
          None => ()
        }
      _ => ()
    }
  }
  match kind {
    Root | VStack | HStack | ZStack | Grid | Scroll | Spacer | RefreshControl =>
      "div"
    Divider => "hr"
    Popover | Segmented | MenuButton => "div"
    Label | Icon => "span"
    Paragraph => "p"
    Heading(lvl) => {
      let clamped = if lvl < 1 { 1 } else if lvl > 6 { 6 } else { lvl }
      "h\{clamped}"
    }
    Image => "img"
    Button | RowButton => "button"
    Link => "a"
    Form => "form"
    Landmark(lk) => lk.tag()
    Checkbox | Switch => "label"
    SearchField | Slider => "input"
    TextField => {
      let mut is_multiline = false
      for p in props {
        match p {
          CustomProp("__multiline", Bool(true)) => is_multiline = true
          _ => ()
        }
      }
      if is_multiline {
        "textarea"
      } else {
        "input"
      }
    }
    Progress => "progress"
    Custom("canvas") => "canvas"
    Custom("text_area") => "textarea"
    Custom(_) => "div"
  }
}

///|
fn DomNativeSurface::adopt_widget_from_el(
  self : DomNativeSurface,
  el : @Dom.Element,
  kind : @UiHostCore.NativeKind,
) -> DomWidgetKind {
  match kind {
    Divider => DDivider(el)
    Popover => {
      let kids = dom_child_elements_raw_js(el.as_any())
      let btn = if kids.length() >= 1 {
        kids[0]
      } else {
        let b = create_el_or_abort(self.doc, "button")
        b.set_class_name("uin-button uin-popover-trigger")
        ignore(el.append_child(b.as_node())) catch {
          _ => ()
        }
        b
      }
      let panel = if kids.length() >= 2 {
        kids[1]
      } else {
        let p = create_el_or_abort(self.doc, "div")
        p.set_class_name("uin-popover-panel")
        ignore(el.append_child(p.as_node())) catch {
          _ => ()
        }
        p
      }
      DPopover(el, btn, panel)
    }
    Label | Paragraph | Heading(_) => DText(el)
    Icon | Image => DIcon(el)
    Button => DButton(el)
    RowButton => DRowButton(el)
    Link => DLink(el)
    Form => DForm(el)
    Checkbox => {
      let kids = dom_child_elements_raw_js(el.as_any())
      let inp = if kids.length() >= 1 {
        kids[0]
      } else {
        let i = create_el_or_abort(self.doc, "input")
        set_attr_safe(i, "type", "checkbox")
        ignore(el.append_child(i.as_node())) catch {
          _ => ()
        }
        i
      }
      let span = if kids.length() >= 2 {
        kids[1]
      } else {
        let s = create_el_or_abort(self.doc, "span")
        ignore(el.append_child(s.as_node())) catch {
          _ => ()
        }
        s
      }
      DCheckbox(el, inp, span)
    }
    Switch => {
      let kids = dom_child_elements_raw_js(el.as_any())
      let inp = if kids.length() >= 1 {
        kids[0]
      } else {
        let i = create_el_or_abort(self.doc, "input")
        set_attr_safe(i, "type", "checkbox")
        set_attr_safe(i, "role", "switch")
        ignore(el.append_child(i.as_node())) catch {
          _ => ()
        }
        i
      }
      let span = if kids.length() >= 2 {
        kids[1]
      } else {
        let s = create_el_or_abort(self.doc, "span")
        ignore(el.append_child(s.as_node())) catch {
          _ => ()
        }
        s
      }
      DSwitch(el, inp, span)
    }
    Segmented => DSegmented(el, [])
    MenuButton => {
      let kids = dom_child_elements_raw_js(el.as_any())
      let btn = if kids.length() >= 1 {
        kids[0]
      } else {
        let b = create_el_or_abort(self.doc, "button")
        b.set_class_name("uin-button uin-menu-trigger")
        ignore(el.append_child(b.as_node())) catch {
          _ => ()
        }
        b
      }
      let popup = if kids.length() >= 2 {
        kids[1]
      } else {
        let p = create_el_or_abort(self.doc, "div")
        p.set_class_name("uin-menu-popup")
        set_attr_safe(p, "hidden", "")
        ignore(el.append_child(p.as_node())) catch {
          _ => ()
        }
        p
      }
      DMenuButton(el, btn, popup)
    }
    TextField | SearchField => DInput(el)
    Slider => DSlider(el)
    Progress => DProgress(el)
    _ => DContainer(el)
  }
}

///|
fn DomNativeSurface::replay_staged_props(
  self : DomNativeSurface,
  id : Int32,
  props : Array[@UiHostCore.HostProp],
) -> Unit {
  let prev_defer = self.defer_button_label
  self.defer_button_label = true
  let mut saw_btn_label = false
  for prop in props {
    match prop {
      Title(_) | Symbol(_) => saw_btn_label = true
      _ => ()
    }
    self.set_prop(id, prop)
  }
  self.defer_button_label = prev_defer
  if saw_btn_label {
    match self.nodes.get(id) {
      Some(node) =>
        match node.widget {
          DButton(btn) | DPopover(_, btn, _) | DMenuButton(_, btn, _) =>
            render_button_label(self.doc, btn, node.title, node.symbol)
          _ => ()
        }
      None => ()
    }
  }
}

///|
fn DomNativeSurface::materialize_fresh_subtree(
  self : DomNativeSurface,
  id : Int32,
) -> @Dom.Element? {
  guard self.staged_nodes.get(id) is Some(st) else { return Option::None }
  let outer_el = match st.custom_el {
    Some(cel) => cel
    None => self.materialize_node_with_id(id, st.kind).outer_el()
  }
  match self.nodes.get(id) {
    Some(node) => node.listener = st.listener
    None => ()
  }
  self.replay_staged_props(id, st.props)
  let child_host = match self.nodes.get(id) {
    Some(node) => node.child_host_el()
    None => outer_el
  }
  for cid in st.children {
    match self.materialize_fresh_subtree(cid) {
      Some(cel) =>
        ignore(child_host.append_child(cel.as_node())) catch {
          _ => ()
        }
      None => ()
    }
  }
  Some(outer_el)
}

///|
fn DomNativeSurface::hydrate_children_into(
  self : DomNativeSurface,
  parent_host : @Dom.Element,
  staged_children : Array[Int32],
) -> Unit {
  let dom_kids = dom_child_elements_raw_js(parent_host.as_any())
  let mut cursor = 0
  for cid in staged_children {
    guard self.staged_nodes.get(cid) is Some(st) else { continue }
    let existing_opt = if cursor < dom_kids.length() {
      Some(dom_kids[cursor])
    } else {
      Option::None
    }
    let matched = match (existing_opt, st.custom_el) {
      (Some(dom_el), Some(cel)) =>
        dom_el.as_any() == cel.as_any() ||
        dom_tag_lower_js(dom_el.as_any()) == dom_tag_lower_js(cel.as_any())
      (Some(dom_el), None) =>
        dom_tag_lower_js(dom_el.as_any()) == expected_ssr_tag(st.kind, st.props)
      _ => false
    }
    if matched {
      let dom_el = existing_opt.unwrap()
      cursor += 1
      match st.custom_el {
        Some(cel) => {
          if dom_el.as_any() != cel.as_any() {
            if dom_tag_lower_js(cel.as_any()) == "textarea" {
              let pre_val = dom_str_prop_js(dom_el.as_any(), "value")
              let def_val = dom_str_prop_js(dom_el.as_any(), "defaultValue")
              if pre_val != def_val {
                cel.as_any().set_prop("value", @JsRuntime.any(pre_val))
              }
            }
            ignore(
              parent_host
              .as_any()
              .call("replaceChild", [cel.as_any(), dom_el.as_any()]),
            )
          }
          match self.nodes.get(cid) {
            Some(node) => node.listener = st.listener
            None => ()
          }
        }
        None => {
          let widget = self.adopt_widget_from_el(dom_el, st.kind)
          let node = new_dom_node(st.kind, widget)
          node.is_adopted = true
          match widget {
            DInput(inp) => {
              let cur = dom_str_prop_js(inp.as_any(), "value")
              let def = dom_str_prop_js(inp.as_any(), "defaultValue")
              if cur != def {
                node.pre_hydration_val = Some(cur)
              }
            }
            DCheckbox(_, inp, _) | DSwitch(_, inp, _) => {
              let cur = dom_bool_prop_js(inp.as_any(), "checked")
              let def = dom_bool_prop_js(inp.as_any(), "defaultChecked")
              if cur != def {
                node.pre_hydration_checked = Some(cur)
              }
            }
            _ => ()
          }
          self.wire_widget_events(node)
          node.listener = st.listener
          self.nodes[cid] = node
        }
      }
      self.replay_staged_props(cid, st.props)
      match self.nodes.get(cid) {
        Some(node) => {
          match node.pre_hydration_val {
            Some(pv) => {
              node.pre_hydration_val = None
              node.emit(Edit(pv))
            }
            None => ()
          }
          match node.pre_hydration_checked {
            Some(pc) => {
              node.pre_hydration_checked = None
              node.emit(ChangeBool(pc))
            }
            None => ()
          }
        }
        None => ()
      }
      let next_host = match self.nodes.get(cid) {
        Some(node) => node.child_host_el()
        None => dom_el
      }
      if !st.children.is_empty() {
        self.hydrate_children_into(next_host, st.children)
      }
    } else {
      dom_warn_js(
        "[HostDom::hydrate] DOM mismatch for \{st.kind}; replacing subtree",
      )
      match self.materialize_fresh_subtree(cid) {
        Some(fresh_el) =>
          match existing_opt {
            Some(stale_el) => {
              cursor += 1
              ignore(
                parent_host
                .as_any()
                .call("replaceChild", [fresh_el.as_any(), stale_el.as_any()]),
              )
            }
            None =>
              ignore(parent_host.append_child(fresh_el.as_node())) catch {
                _ => ()
              }
          }
        None => ()
      }
    }
  }
  while cursor < dom_kids.length() {
    dom_kids[cursor].remove() catch {
      _ => ()
    }
    cursor += 1
  }
}

///|
/// Hydrate pre-rendered SSR DOM children inside `self.container` while running
/// `render_fn` against this surface: preserves existing DOM element identities
/// (`===`), wires DOM event listeners, syncs controlled props/classes, and
/// gracefully replaces any mismatched subtrees.
pub fn DomNativeSurface::hydrate(
  self : DomNativeSurface,
  render_fn : () -> Unit,
) -> Unit {
  self.staged_nodes.clear()
  self.staged_nodes[0] = new_staged_dom_node(@UiHostCore.NativeKind::Root)
  self.hydrating = true
  render_fn()
  self.hydrating = false
  let root_children = match self.staged_nodes.get(0) {
    Some(root_st) => root_st.children.copy()
    None => []
  }
  self.hydrate_children_into(self.container, root_children)
  self.staged_nodes.clear()
}

///|
/// Hydrate a CSS-Native `UiHostSession[Int32]` onto pre-rendered SSR HTML inside
/// `container` without importing `@Taffy` or `@FabricStyle`.
pub fn hydrate_session_css_native(
  doc : @Dom.Document,
  container : @Dom.Element,
  render_fn : (DomNativeSurface, @UiHost.UiHostSession[Int32]) -> Unit,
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
  surface.hydrate(fn() {
    render_fn(surface, session)
    session.flush()
  })
  (surface, session)
}

///|
/// Styled-mode counterpart of `hydrate_session_css_native`.
pub fn hydrate_session(
  doc : @Dom.Document,
  container : @Dom.Element,
  render_fn : (DomNativeSurface, @UiHost.UiHostSession[Int32]) -> Unit,
  device_hub? : @UiHostCore.HostDeviceHub,
  design? : @TailwindTokens.DesignSystemSpec,
  setup? : (DomNativeSurface) -> Unit,
) -> (DomNativeSurface, @UiHost.UiHostSession[Int32]) {
  let surface = DomNativeSurface::new(doc, container)
  match device_hub {
    Some(hub) => surface.attach_device_hub(hub)
    None => ()
  }
  match setup {
    Some(f) => f(surface)
    None => ()
  }
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
    device?=device_hub,
    design?,
  )
  surface.hydrate(fn() {
    render_fn(surface, session)
    session.flush()
  })
  (surface, session)
}
