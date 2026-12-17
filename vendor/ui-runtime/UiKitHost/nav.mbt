///|
/// Host-structural navigation (NavStack / NavScreen / NavTabs / NavSplit
/// anchors and screen visibility) and overlay slot visibility.

///|
fn merge_nav_class(base : String, extra : String) -> String {
  if extra.is_empty() {
    base
  } else {
    "\{base} \{extra}"
  }
}

///|
fn[Node] find_screen_key(
  reg : UiKitHostRegistry[Node],
  node_id : Int32,
) -> String? {
  match reg.instances.get(node_id) {
    Some(sub) if sub.tag == "NavScreen" =>
      match prop_str_opt(sub.props, "screen_key") {
        Some(k) => Some(k)
        None => reg.session.node_testid_of(node_id)
      }
    _ => reg.session.node_testid_of(node_id)
  }
}

///|
fn[Node] nav_stack_active_screen(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> (Int32, Int32?) {
  guard inst.slot_hosts.get("default") is Some(sh_id) else { return (0, None) }
  let children = reg.session.children_of(sh_id)
  let count = children.length()
  if count == 0 {
    return (0, None)
  }
  match prop_str_opt(inst.props, "active_key") {
    Some(key) => {
      for cid in children {
        if find_screen_key(reg, cid) == Some(key) {
          return (count, Some(cid))
        }
      }
      (count, Some(children[count - 1]))
    }
    None => (count, Some(children[count - 1]))
  }
}

///|
fn is_nav_tag(tag : String) -> Bool {
  tag == "NavStack" ||
  tag == "NavScreen" ||
  tag == "NavTabs" ||
  tag == "NavSplit"
}

///|
fn[Node] parent_navigator_instance(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> KitInstance[Node]? {
  match reg.session.parent_of(inst.anchor_id) {
    Some(sh_id) =>
      match reg.session.parent_of(sh_id) {
        Some(parent_id) =>
          match reg.instances.get(parent_id) {
            Some(pinst) if pinst.tag == "NavStack" || pinst.tag == "NavTabs" =>
              Some(pinst)
            _ => None
          }
        None => None
      }
    None => None
  }
}

///|
fn[Node] ensure_nav_anchor_order(
  session : @UiHost.UiHostSession[Node],
  anchor_id : Int32,
  desired : Array[Int32],
) -> Unit {
  if desired.length() < 2 {
    return
  }
  let cur = session.children_of(anchor_id)
  let filtered : Array[Int32] = []
  for id in cur {
    if desired.contains(id) {
      filtered.push(id)
    }
  }
  let mut matches = filtered.length() == desired.length()
  if matches {
    for i in 0..<desired.length() {
      if filtered[i] != desired[i] {
        matches = false
        break
      }
    }
  }
  if !matches {
    for id in desired {
      session.insert_before(anchor_id, id)
    }
  }
}

///|
fn[Node] sync_nav_instance(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> Unit {
  if !is_nav_tag(inst.tag) {
    return
  }
  match prop_str_opt(inst.props, "testid") {
    Some(tid) =>
      reg.session.set_prop(inst.anchor_id, @UiHostCore.HostProp::TestId(tid))
    None => ()
  }
  let extra = prop_str(inst.props, "class")
  match inst.tag {
    "NavStack" => {
      reg.session.set_class(
        inst.anchor_id,
        merge_nav_class("w-full h-full flex-col", extra),
      )
      let (_, active_opt) = nav_stack_active_screen(reg, inst)
      let header_hidden = if inst.props.contains("header_hidden") {
        prop_bool(inst.props, "header_hidden")
      } else {
        match active_opt {
          Some(cid) =>
            match reg.instances.get(cid) {
              Some(sub) if sub.tag == "NavScreen" =>
                prop_bool(sub.props, "header_hidden")
              _ => false
            }
          None => false
        }
      }
      reg.session.set_class(
        inst.render_host_id,
        if header_hidden {
          "hidden"
        } else {
          "w-full shrink-0 flex-col"
        },
      )
      match inst.slot_hosts.get("default") {
        Some(sh_id) => {
          reg.session.set_class(sh_id, "w-full flex-1 min-h-0 flex-col")
          for cid in reg.session.children_of(sh_id) {
            reg.session.set_class(
              cid,
              if Some(cid) == active_opt {
                "w-full flex-1 min-h-0 flex-col"
              } else {
                "hidden"
              },
            )
          }
        }
        None => ()
      }
    }
    "NavScreen" => {
      reg.session.set_class(inst.render_host_id, "hidden")
      match inst.slot_hosts.get("default") {
        Some(sh_id) =>
          reg.session.set_class(sh_id, "w-full flex-1 min-h-0 flex-col")
        None => ()
      }
      if parent_navigator_instance(reg, inst) is None {
        let active = match inst.props.get("active") {
          Some(Bool(false)) => false
          _ => true
        }
        reg.session.set_class(
          inst.anchor_id,
          if active {
            merge_nav_class("w-full flex-1 min-h-0 flex-col", extra)
          } else {
            "hidden"
          },
        )
      }
    }
    "NavTabs" => {
      let placement = prop_str(inst.props, "placement", default="top")
      reg.session.set_class(
        inst.anchor_id,
        merge_nav_class("w-full h-full flex-col", extra),
      )
      reg.session.set_class(inst.render_host_id, "w-full shrink-0 flex-col")
      match inst.slot_hosts.get("default") {
        Some(sh_id) => {
          reg.session.set_class(sh_id, "w-full flex-1 min-h-0 flex-col")
          if placement == "bottom" {
            ensure_nav_anchor_order(reg.session, inst.anchor_id, [
              sh_id,
              inst.render_host_id,
            ])
          } else {
            ensure_nav_anchor_order(reg.session, inst.anchor_id, [
              inst.render_host_id,
              sh_id,
            ])
          }
          let children = reg.session.children_of(sh_id)
          if !children.is_empty() {
            let active = prop_str(inst.props, "active")
            let pairs = prop_json_pairs(inst.props, "items")
            let mut active_cid : Int32? = None
            if !active.is_empty() {
              for i, cid in children {
                let by_key = find_screen_key(reg, cid) == Some(active)
                let by_pair = i < pairs.length() && pairs[i].0 == active
                let by_idx = i.to_string() == active
                if by_key || by_pair || by_idx {
                  active_cid = Some(cid)
                  break
                }
              }
            } else {
              active_cid = Some(children[0])
            }
            for cid in children {
              reg.session.set_class(
                cid,
                if Some(cid) == active_cid {
                  "w-full flex-1 min-h-0 flex-col"
                } else {
                  "hidden"
                },
              )
            }
          }
        }
        None => ()
      }
    }
    "NavSplit" => {
      reg.session.set_class(
        inst.anchor_id,
        merge_nav_class("w-full h-full flex-row", extra),
      )
      reg.session.set_class(inst.render_host_id, "hidden")
      let order : Array[Int32] = []
      for slot_name in ["sidebar", "default", "trailing"] {
        match inst.slot_hosts.get(slot_name) {
          Some(sh_id) => order.push(sh_id)
          None => ()
        }
      }
      ensure_nav_anchor_order(reg.session, inst.anchor_id, order)
      match inst.slot_hosts.get("sidebar") {
        Some(sh_id) =>
          if prop_bool(inst.props, "sidebar_open", default=true) {
            reg.session.set_class(
              sh_id, "h-full shrink-0 flex-col border-r border-border bg-panel",
            )
            reg.session.set_prop(
              sh_id,
              @UiHostCore.HostProp::Width(
                prop_num(inst.props, "sidebar_width", default=240.0),
              ),
            )
          } else {
            reg.session.set_class(sh_id, "hidden")
          }
        None => ()
      }
      match inst.slot_hosts.get("default") {
        Some(sh_id) =>
          reg.session.set_class(sh_id, "h-full flex-1 min-w-0 flex-col")
        None => ()
      }
      match inst.slot_hosts.get("trailing") {
        Some(sh_id) =>
          if prop_bool(inst.props, "trailing_open", default=false) {
            reg.session.set_class(
              sh_id, "h-full shrink-0 flex-col border-l border-border bg-panel",
            )
            reg.session.set_prop(
              sh_id,
              @UiHostCore.HostProp::Width(
                prop_num(inst.props, "trailing_width", default=280.0),
              ),
            )
          } else {
            reg.session.set_class(sh_id, "hidden")
          }
        None => ()
      }
    }
    _ => ()
  }
}

///|
fn[Node] notify_parent_navigator(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> Unit {
  if inst.tag != "NavScreen" {
    return
  }
  match parent_navigator_instance(reg, inst) {
    Some(pinst) => {
      sync_nav_instance(reg, pinst)
      bump_instance(pinst)
    }
    None => ()
  }
}

///|
fn[Node] is_overlay_for_registry(
  reg : UiKitHostRegistry[Node],
  tag : String,
) -> Bool {
  match reg.custom_handlers.get(tag) {
    Some(h) => h.is_overlay
    None =>
      if is_overlay_kit_tag(tag) {
        true
      } else {
        match catalog_entry(reg, tag) {
          Some(entry) =>
            match entry.spec.meta.role {
              "dialog" | "alertdialog" | "tooltip" | "menu" => true
              _ => false
            }
          None => false
        }
      }
  }
}

///|
fn[Node] sync_slot_visibility_for(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> Unit {
  if !is_overlay_for_registry(reg, inst.tag) {
    return
  }
  let def_open = inst.tag == "Tooltip" || inst.tag == "Toast"
  let vis_cls = if prop_bool(inst.props, "open", default=def_open) {
    "flex-col"
  } else {
    "hidden"
  }
  for slot_name, sh_id in inst.slot_hosts {
    if inst.projected_slots.contains(slot_name) {
      continue
    }
    reg.session.set_class(sh_id, vis_cls)
  }
}
