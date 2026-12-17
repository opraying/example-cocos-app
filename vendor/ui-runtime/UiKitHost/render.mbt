///|
/// Render dispatch (P4a): custom handlers, the typed pilots, then the
/// built-in catalog registry entries (P4c).

///|
/// Render bag for `inst`: its props, plus the host-structural header
/// props a `NavStack` derives from its active `NavScreen` child.
fn[Node] render_bag(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> @UiKitSpec.PropBag {
  let bag = props_to_bag(inst.props)
  guard inst.tag == "NavStack" else { return bag }
  let props = inst.props
  let (screen_count, active_opt) = nav_stack_active_screen(reg, inst)
  let active_props = match active_opt {
    Some(cid) =>
      match reg.instances.get(cid) {
        Some(sub) if sub.tag == "NavScreen" => Some(sub.props)
        _ => None
      }
    None => None
  }
  let header_hidden = if props.contains("header_hidden") {
    prop_bool(props, "header_hidden")
  } else {
    match active_props {
      Some(ap) => prop_bool(ap, "header_hidden")
      None => false
    }
  }
  let title = match prop_str_opt(props, "title") {
    Some(t) => t
    None =>
      match active_props {
        Some(ap) => prop_str(ap, "title")
        None => ""
      }
  }
  let subtitle = match prop_str_opt(props, "subtitle") {
    Some(s) => s
    None =>
      match active_props {
        Some(ap) => prop_str(ap, "subtitle")
        None => ""
      }
  }
  let can_back = if props.contains("can_back") {
    prop_bool(props, "can_back")
  } else {
    screen_count > 1
  }
  bag
  .set("header_hidden", Bool(header_hidden))
  .set("title", Str(title))
  .set("subtitle", Str(subtitle))
  .set("can_back", Bool(can_back))
}

///|
/// The registry entry for a built-in tag: the env registry first (apps may
/// install their own entries), then the host catalog.
fn[Node] catalog_entry(
  reg : UiKitHostRegistry[Node],
  tag : String,
) -> @UiKitAuthoring.RegistryEntry? {
  match reg.kit_env.env() {
    Some(env) =>
      match env.registry.get(tag) {
        Some(e) => Some(e)
        None => host_catalog().get(tag)
      }
    None => host_catalog().get(tag)
  }
}

///|
/// Apply a controlled-state change / command outcome to the instance and
/// re-render it (overlay slot visibility and navigation layout follow).
fn[Node] refresh_instance(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> Unit {
  sync_slot_visibility_for(reg, inst)
  sync_nav_instance(reg, inst)
  bump_instance(inst)
  sync_projected_slots(reg, inst)
}

///|
/// Table dispatch (P4a): custom handlers, then the three typed pilots, then
/// the catalog registry entry for the tag (prop-bag entries shared with the
/// MoonBit-native path).
fn[Node] render_kit_instance(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
  h : @Ui.ViewCtx[Unit],
) -> @Ui.ViewNode[Int32, @Ui.NoEnv] {
  match reg.custom_handlers.get(inst.tag) {
    Some(handler) => return (handler.render)(make_component_ctx(reg, inst))
    None => ()
  }
  let props = inst.props
  let id = inst.anchor_id
  let testid = prop_str_opt(props, "testid")
  match inst.tag {
    // Typed pilots (guest-only styling extras such as `class` /
    // `trailing` are not part of the component contract).
    "Button" =>
      @UiKitAuthoring.button(
        h,
        prop_str(
          props,
          "label",
          default=prop_str(props, "text", default="Button"),
        ),
        variant=prop_str(props, "variant", default="primary"),
        size=prop_str(props, "size", default="md"),
        disabled=prop_bool(props, "disabled"),
        on_press=fn(_) { reg.emit(id, "press", []) },
        testid=testid.unwrap_or(""),
      )
    "Switch" =>
      @UiKitAuthoring.switch(
        h,
        checked=inst_bool_sig(inst, "checked"),
        disabled=prop_bool(props, "disabled"),
        on_change=fn(next, _) {
          props.set("checked", Bool(next))
          reg.emit(id, "change", [Bool(next)])
          bump_instance(inst)
        },
        testid=testid.unwrap_or(""),
      )
    "Dialog" =>
      @UiKitAuthoring.dialog(
        h,
        h.el("ui:vstack").to_node(),
        open=inst_bool_sig(inst, "open"),
        on_close=fn(_) {
          props.set("open", Bool(false))
          reg.emit(id, "dismiss", [])
          sync_slot_visibility_for(reg, inst)
          bump_instance(inst)
        },
        testid=testid.unwrap_or(""),
      )
    tag =>
      match render_typed_instance(reg, inst, h, id, testid.unwrap_or("")) {
        Some(node) => node
        None =>
          match catalog_entry(reg, tag) {
            Some(entry) => {
              // No ambient theme (§3.7 v2): the env skin is the default; a
              // guest `design` prop names a builtin skin explicitly.
              let design = match prop_str_opt(props, "design") {
                Some(name) =>
                  match @UiKitSkinBuiltin.find_skin(name) {
                    Some(s) => Some(s.design())
                    None => None
                  }
                None => None
              }
              @UiKitAuthoring.mount_bag(
                h,
                entry,
                @UiKitAuthoring.BagProps::new(
                  render_bag(reg, inst),
                  design?,
                  slot_outlet=fn(slot_name, cls) {
                    inst.projected_slots[slot_name] = true
                    if cls.is_empty() {
                      inst.slot_classes.remove(slot_name)
                    } else {
                      inst.slot_classes[slot_name] = cls
                    }
                    let r : @Ui.ElemRef[Unit] = @Ui.elem_ref(
                      kit_slot_ref_name(inst.anchor_id, slot_name),
                    )
                    let vb = @Ui.ViewBuilder::make("ui:vstack")
                      .key("__kit_slot:\{slot_name}")
                      .ref_(r)
                    if cls.is_empty() {
                      Some(vb.to_node())
                    } else {
                      Some(vb.prop_str("class", cls).to_node())
                    }
                  },
                  has_slot_fn=fn(slot_name) {
                    inst.projected_slots[slot_name] = true
                    inst_has_slot_children(inst, slot_name)
                  },
                  slot_rev=inst.slot_rev,
                  emit=fn(ev, args) { reg.emit(id, ev, args.map(prop_to_host)) },
                  sync=fn(k, v) { props.set(k, prop_to_host(v)) },
                  refresh=fn() { refresh_instance(reg, inst) },
                ),
              )
            }
            None => @Ui.ViewNode::empty()
          }
      }
  }
}

///|
fn[Node] make_component_ctx(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> KitComponentContext {
  {
    id: inst.anchor_id,
    component_tag: inst.tag,
    props: inst.props,
    emit_fn: fn(ev, args) { reg.emit(inst.anchor_id, ev, args) },
    bump_fn: fn() { bump_instance(inst) },
    mark_projected: fn(slot_name, cls) {
      inst.projected_slots[slot_name] = true
      if cls.is_empty() {
        inst.slot_classes.remove(slot_name)
      } else {
        inst.slot_classes[slot_name] = cls
      }
    },
  }
}

///|
fn[Node] inst_bool_sig(
  inst : KitInstance[Node],
  key : String,
) -> @Reactive.Signal[Bool] {
  match inst.sigs.get(key) {
    Some(s) => s
    None => {
      let s = @Reactive.Signal::new(prop_bool(inst.props, key))
      inst.sigs.set(key, s)
      s
    }
  }
}
