///|
fn DomNativeSurface::build_widget_for_kind(
  self : DomNativeSurface,
  kind : @UiHostCore.NativeKind,
) -> DomWidgetKind {
  match kind {
    Root | VStack =>
      DContainer(create_el_with_class(self.doc, "div", "uin-vstack"))
    HStack => DContainer(create_el_with_class(self.doc, "div", "uin-hstack"))
    ZStack => DContainer(create_el_with_class(self.doc, "div", "uin-zstack"))
    Grid => {
      let el = create_el_with_class(self.doc, "div", "uin-grid")
      set_style(el, "display", "grid")
      DContainer(el)
    }
    Scroll => DContainer(create_el_with_class(self.doc, "div", "uin-scroll"))
    Spacer => {
      let el = create_el_with_class(self.doc, "div", "uin-spacer")
      set_attr_safe(el, "aria-hidden", "true")
      DContainer(el)
    }
    Divider => {
      let el = create_el_with_class(self.doc, "hr", "uin-divider")
      set_attr_safe(el, "role", "separator")
      set_attr_safe(el, "aria-orientation", "horizontal")
      DDivider(el)
    }
    Popover => {
      let wrap = create_el_or_abort(self.doc, "div")
      wrap.set_class_name("uin-popover-wrap")
      let btn = create_el_or_abort(self.doc, "button")
      btn.set_class_name("uin-button uin-popover-trigger")
      set_attr_safe(btn, "type", "button")
      set_attr_safe(btn, "aria-haspopup", "dialog")
      set_attr_safe(btn, "aria-expanded", "false")
      let panel = create_el_or_abort(self.doc, "div")
      panel.set_class_name("uin-popover-panel")
      set_attr_safe(panel, "role", "dialog")
      set_attr_safe(panel, "hidden", "")
      ignore(wrap.append_child(btn.as_node())) catch {
        _ => ()
      }
      ignore(wrap.append_child(panel.as_node())) catch {
        _ => ()
      }
      DPopover(wrap, btn, panel)
    }
    Label => DText(create_el_with_class(self.doc, "span", "uin-label"))
    Paragraph => DText(create_el_with_class(self.doc, "p", "uin-paragraph"))
    Heading(level) => {
      let lvl = if level < 1 { 1 } else if level > 6 { 6 } else { level }
      DText(
        create_el_with_class(self.doc, "h\{lvl}", "uin-heading uin-h\{lvl}"),
      )
    }
    Link => DLink(create_el_with_class(self.doc, "a", "uin-link"))
    Form => DForm(create_el_with_class(self.doc, "form", "uin-form"))
    Landmark(lk) => {
      let tag = lk.tag()
      DContainer(
        create_el_with_class(
          self.doc,
          tag,
          "uin-vstack uin-landmark uin-landmark-" + tag,
        ),
      )
    }
    Icon => {
      let el = create_el_or_abort(self.doc, "span")
      el.set_class_name("uin-icon")
      set_attr_safe(el, "role", "img")
      DIcon(el)
    }
    Image => {
      let el = create_el_or_abort(self.doc, "img")
      el.set_class_name("uin-image")
      DIcon(el)
    }
    RefreshControl => {
      let el = create_el_or_abort(self.doc, "div")
      el.set_class_name("uin-refresh-control")
      DContainer(el)
    }
    Custom(_) => {
      let el = create_el_or_abort(self.doc, "div")
      el.set_class_name("uin-custom")
      DContainer(el)
    }
    Button => {
      let el = create_el_or_abort(self.doc, "button")
      el.set_class_name("uin-button")
      set_attr_safe(el, "type", "button")
      DButton(el)
    }
    RowButton => {
      let el = create_el_or_abort(self.doc, "button")
      el.set_class_name("uin-row-button")
      set_attr_safe(el, "type", "button")
      DRowButton(el)
    }
    Checkbox => {
      let lbl = create_el_or_abort(self.doc, "label")
      lbl.set_class_name("uin-checkbox")
      let inp = create_el_or_abort(self.doc, "input")
      set_attr_safe(inp, "type", "checkbox")
      let text = create_el_or_abort(self.doc, "span")
      ignore(lbl.append_child(inp.as_node())) catch {
        _ => ()
      }
      ignore(lbl.append_child(text.as_node())) catch {
        _ => ()
      }
      DCheckbox(lbl, inp, text)
    }
    Switch => {
      let lbl = create_el_or_abort(self.doc, "label")
      lbl.set_class_name("uin-switch")
      let inp = create_el_or_abort(self.doc, "input")
      set_attr_safe(inp, "type", "checkbox")
      set_attr_safe(inp, "role", "switch")
      let text = create_el_or_abort(self.doc, "span")
      ignore(lbl.append_child(inp.as_node())) catch {
        _ => ()
      }
      ignore(lbl.append_child(text.as_node())) catch {
        _ => ()
      }
      DSwitch(lbl, inp, text)
    }
    Segmented => {
      let el = create_el_or_abort(self.doc, "div")
      el.set_class_name("uin-segmented")
      set_attr_safe(el, "role", "radiogroup")
      DSegmented(el, [])
    }
    MenuButton => {
      let wrap = create_el_or_abort(self.doc, "div")
      wrap.set_class_name("uin-menu-wrap")
      let btn = create_el_or_abort(self.doc, "button")
      btn.set_class_name("uin-button uin-menu-trigger")
      set_attr_safe(btn, "type", "button")
      set_attr_safe(btn, "aria-haspopup", "menu")
      set_attr_safe(btn, "aria-expanded", "false")
      let popup = create_el_or_abort(self.doc, "div")
      popup.set_class_name("uin-menu-popup")
      set_attr_safe(popup, "role", "menu")
      set_attr_safe(popup, "hidden", "")
      ignore(wrap.append_child(btn.as_node())) catch {
        _ => ()
      }
      ignore(wrap.append_child(popup.as_node())) catch {
        _ => ()
      }
      DMenuButton(wrap, btn, popup)
    }
    SearchField => {
      let el = create_el_or_abort(self.doc, "input")
      el.set_class_name("uin-input uin-search-field")
      set_attr_safe(el, "type", "search")
      set_attr_safe(el, "role", "searchbox")
      DInput(el)
    }
    TextField => {
      let el = create_el_or_abort(self.doc, "input")
      el.set_class_name("uin-input uin-text-field")
      set_attr_safe(el, "type", "text")
      set_attr_safe(el, "role", "textbox")
      DInput(el)
    }
    Slider => {
      let el = create_el_or_abort(self.doc, "input")
      el.set_class_name("uin-slider")
      set_attr_safe(el, "type", "range")
      set_attr_safe(el, "min", "0")
      set_attr_safe(el, "max", "1")
      set_attr_safe(el, "step", "any")
      DSlider(el)
    }
    Progress => {
      let el = create_el_or_abort(self.doc, "progress")
      el.set_class_name("uin-progress")
      set_attr_safe(el, "max", "1")
      set_attr_safe(el, "value", "0")
      DProgress(el)
    }
  }
}

///|
fn DomNativeSurface::wire_widget_events(
  self : DomNativeSurface,
  node : DomNode,
) -> Unit {
  let kind = node.kind
  match node.widget {
    DContainer(el) =>
      if kind == Scroll {
        node.subs.push(
          el.on("scroll", fn(_ev) {
            let sx_any = el.as_any().get_prop("scrollLeft")
            let sy_any = el.as_any().get_prop("scrollTop")
            let sx : Double = if @JsRuntime.is_nullish(sx_any) {
              0.0
            } else {
              @JsRuntime.from_any(sx_any)
            }
            let sy : Double = if @JsRuntime.is_nullish(sy_any) {
              0.0
            } else {
              @JsRuntime.from_any(sy_any)
            }
            node.emit(Scroll(sx, sy))
          }),
        )
      }
    DButton(btn) | DRowButton(btn) =>
      node.subs.push(
        btn.on("click", fn(_ev) {
          if node.suppress_next_click {
            node.suppress_next_click = false
          } else {
            node.emit(Press)
          }
        }),
      )
    DLink(el) =>
      node.subs.push(
        el.on("click", fn(ev) {
          let ev_any = @JsRuntime.any(ev)
          let btn_any = ev_any.get_prop("button")
          let btn : Int32 = if @JsRuntime.is_nullish(btn_any) {
            0
          } else {
            @JsRuntime.from_any(btn_any)
          }
          let is_mod = dom_bool_prop_js(ev_any, "metaKey") ||
            dom_bool_prop_js(ev_any, "ctrlKey") ||
            dom_bool_prop_js(ev_any, "shiftKey") ||
            dom_bool_prop_js(ev_any, "altKey")
          let has_dl = el.has_attribute("download") catch { _ => false }
          let target_attr = el.get_attribute("target") catch { _ => None }
          let non_self_target = match target_attr {
            None => false
            Some(t) => !t.is_empty() && t.to_lower() != "_self"
          }
          if btn != 0 || is_mod || has_dl || non_self_target {
            return
          }
          if node.suppress_next_click {
            node.suppress_next_click = false
            ignore(ev_any.call("preventDefault", []))
            return
          }
          let href = (el.get_attribute("href") catch { _ => None }).unwrap_or(
            "",
          )
          if href.is_empty() || href == "#" {
            ignore(ev_any.call("preventDefault", []))
            if node.listener is Some(_) {
              node.emit(Press)
            }
            return
          }
          if node.listener is Some(_) {
            node.emit(Press)
          }
        }),
      )
    DForm(el) =>
      node.subs.push(
        el.on("submit", fn(ev) {
          ignore(@JsRuntime.any(ev).call("preventDefault", []))
          node.emit(Custom("submit", []))
        }),
      )
    DPopover(_, btn, _) =>
      node.subs.push(
        btn.on("click", fn(_ev) {
          if node.suppress_next_click {
            node.suppress_next_click = false
          } else {
            node.emit(Press)
          }
        }),
      )
    DCheckbox(_, inp, _) | DSwitch(_, inp, _) =>
      node.subs.push(
        inp.on("change", fn(_ev) {
          let checked : Bool = @JsRuntime.from_any(
            inp.as_any().get_prop("checked"),
          )
          node.emit(ChangeBool(checked))
        }),
      )
    DMenuButton(wrap, btn, popup) =>
      node.subs.push(
        btn.on("click", fn(_ev) {
          if node.disposed {
            return
          }
          node.menu_open = !node.menu_open
          if node.menu_open {
            remove_attr_safe(popup, "hidden")
            set_attr_safe(btn, "aria-expanded", "true")
            install_outside_dismiss(self.doc, node, wrap, fn() {
              node.menu_open = false
              set_attr_safe(popup, "hidden", "")
              set_attr_safe(btn, "aria-expanded", "false")
              clear_dismiss_subs(node)
            })
          } else {
            set_attr_safe(popup, "hidden", "")
            set_attr_safe(btn, "aria-expanded", "false")
            clear_dismiss_subs(node)
          }
        }),
      )
    DInput(inp) => {
      node.subs.push_iter(
        attach_dom_ime_listeners(
          inp,
          fn() { node.is_composing },
          fn(v) { node.is_composing = v },
          fn(v) { node.emit(Edit(v)) },
        ).iter(),
      )
      node.subs.push(inp.on("focus", fn(_ev) { node.emit(Focus(true)) }))
      node.subs.push(inp.on("blur", fn(_ev) { node.emit(Focus(false)) }))
      node.subs.push(
        inp.on("keydown", fn(ev) {
          let k_any = @JsRuntime.any(ev).get_prop("key")
          let k = if @JsRuntime.is_nullish(k_any) {
            ""
          } else {
            k_any.to_string()
          }
          if !k.is_empty() {
            node.emit(KeyDown(k))
          }
        }),
      )
    }
    DSlider(inp) =>
      node.subs.push(
        inp.on("input", fn(_ev) {
          let v_any = inp.as_any().get_prop("valueAsNumber")
          let v : Double = if @JsRuntime.is_nullish(v_any) {
            0.0
          } else {
            @JsRuntime.from_any(v_any)
          }
          node.emit(ChangeNum(v))
        }),
      )
    _ => ()
  }
}

///|
fn DomNativeSurface::materialize_node_with_id(
  self : DomNativeSurface,
  id : Int32,
  kind : @UiHostCore.NativeKind,
) -> DomNode {
  let widget = self.build_widget_for_kind(kind)
  let node = new_dom_node(kind, widget)
  self.wire_widget_events(node)
  self.nodes[id] = node
  node
}

///|
fn DomNativeSurface::create_node(
  self : DomNativeSurface,
  kind : @UiHostCore.NativeKind,
) -> Int32 {
  let id = self.next_id
  self.next_id += 1
  if self.hydrating {
    self.staged_nodes[id] = new_staged_dom_node(kind)
    return id
  }
  ignore(self.materialize_node_with_id(id, kind))
  id
}

///|
fn DomNativeSurface::insert_before(
  self : DomNativeSurface,
  parent_id : Int32,
  child_id : Int32,
  anchor : Int32?,
) -> Unit {
  if self.hydrating {
    guard self.staged_nodes.get(parent_id) is Some(parent) else { return }
    guard self.staged_nodes.get(child_id) is Some(child) else { return }
    self.detach_node(child_id)
    child.parent = Some(parent_id)
    match anchor {
      Some(aid) => {
        let mut inserted = false
        for i = 0; i < parent.children.length(); i = i + 1 {
          if parent.children[i] == aid {
            parent.children.insert(i, child_id)
            inserted = true
            break
          }
        }
        if !inserted {
          parent.children.push(child_id)
        }
      }
      None => parent.children.push(child_id)
    }
    return
  }
  let parent_host = match self.nodes.get(parent_id) {
    Some(p) => p.child_host_el()
    None => return
  }
  let child_el = match self.nodes.get(child_id) {
    Some(c) => c.outer_el()
    None => return
  }
  match anchor {
    Some(aid) =>
      match self.nodes.get(aid) {
        Some(a) =>
          dom_insert_before_js(
            parent_host.as_any(),
            child_el.as_any(),
            a.outer_el().as_any(),
          )
        None => dom_append_child_js(parent_host.as_any(), child_el.as_any())
      }
    None => dom_append_child_js(parent_host.as_any(), child_el.as_any())
  }
}

///|
fn DomNativeSurface::detach_node(
  self : DomNativeSurface,
  child_id : Int32,
) -> Unit {
  if self.hydrating {
    guard self.staged_nodes.get(child_id) is Some(child) else { return }
    match child.parent {
      Some(pid) => {
        match self.staged_nodes.get(pid) {
          Some(p) =>
            for i = 0; i < p.children.length(); i = i + 1 {
              if p.children[i] == child_id {
                ignore(p.children.remove(i))
                break
              }
            }
          None => ()
        }
        child.parent = None
      }
      None => ()
    }
    return
  }
  match self.nodes.get(child_id) {
    Some(node) => dom_remove_if_connected_js(node.outer_el().as_any())
    None => ()
  }
}

///|
fn DomNativeSurface::destroy_node(self : DomNativeSurface, id : Int32) -> Unit {
  if id == 0 {
    return
  }
  if self.hydrating {
    self.detach_node(id)
    self.staged_nodes.remove(id)
    self.nodes.remove(id)
    return
  }
  let node = match self.nodes.get(id) {
    Some(n) => n
    None => return
  }
  dom_remove_if_connected_js(node.outer_el().as_any())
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
  if !node.testid.is_empty() {
    match self.testids.get(node.testid) {
      Some(existing) if existing == id => self.testids.remove(node.testid)
      _ => ()
    }
  }
  self.nodes.remove(id)
}
