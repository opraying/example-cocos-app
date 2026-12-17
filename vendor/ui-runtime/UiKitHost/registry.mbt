///|
/// Hosted `@UiKit` component event emitted for a guest-visible component node id.
#derive(Eq, Debug)
pub(all) struct KitHostEvent {
  node : Int32
  name : String
  args : Array[@UiHostCore.HostPropValue]
}

///|
/// Errors raised by `UiKitHostRegistry` operations.
#derive(Eq, Debug)
pub(all) enum KitHostError {
  UnknownTag(String)
  NotFound(String)
  BadArgs(String)
  UnsupportedAction(String)
}

///|
priv struct TypedSignals {
  str_sigs : Map[String, @Reactive.Signal[String]]
  int_sigs : Map[String, @Reactive.Signal[Int32]]
  num_sigs : Map[String, @Reactive.Signal[Double]]
  u32_sigs : Map[String, @Reactive.Signal[UInt32]]
  date_sigs : Map[String, @Reactive.Signal[@UiKitBehaviors.CalDate]]
  time_sigs : Map[String, @Reactive.Signal[@UiKitBehaviors.TimeOfDay]]
  str_arr_sigs : Map[String, @Reactive.Signal[Array[String]]]
  otp_states : Map[String, @UiKitBehaviors.OtpState]
  term_sigs : Map[String, @Reactive.Signal[Array[@UiKitBehaviors.TerminalLine]]]
}

///|
priv struct KitInstance[Node] {
  anchor_id : Int32
  render_host_id : Int32
  tag : String
  props : Map[String, @UiHostCore.HostPropValue]
  slot_hosts : Map[String, Int32]
  child_slots : Map[Int32, String]
  projected_slots : Map[String, Bool]
  slot_classes : Map[String, String]
  mut slot_rev : Int32
  mut rev : Int32
  mut mounted : @UiNativeReconciler.MountedNativeRoot[Node, Int32, Int32]?
  /// Guest-controlled bool props of authoring pilots (`checked`, `open`, `revealed`)
  /// mirrored into controlled Signals; synced from `props` on every bump.
  sigs : Map[String, @Reactive.Signal[Bool]]
  /// Cold typed-widget signal/state maps, allocated lazily only for typed_host components.
  mut typed : TypedSignals?
}

///|
/// Registry mounting stateful/styled `@UiKit` components (addressed by bare component name, e.g. `Button`) directly
/// inside a shared `@UiHost.UiHostSession[Node]`.
///
/// Component anchors are real kernel `VStack` nodes so tree operations, layout
/// audit, and DevTools treat them like native nodes while `@UiNativeReconciler`
/// renders the component interior inside a dedicated child subtree.
pub struct UiKitHostRegistry[Node] {
  session : @UiHost.UiHostSession[Node]
  priv instances : Map[Int32, KitInstance[Node]]
  priv custom_handlers : Map[String, KitComponentHandler]
  priv outbox : Array[KitHostEvent]
  priv dirty_ids : Array[Int32]
  priv dirty_set : Map[Int32, Bool]
  priv mut unhook_before_flush : (() -> Unit)?
  /// The `UiKitAuthoring` env shared into every instance (pilots
  /// `Button` / `Switch` / `Dialog` render through its registry).
  priv kit_env : @UiKitAuthoring.KitEnvRef
}

///|
pub fn[Node] UiKitHostRegistry::new(
  session : @UiHost.UiHostSession[Node],
) -> UiKitHostRegistry[Node] {
  let reg : UiKitHostRegistry[Node] = {
    session,
    instances: Map([]),
    custom_handlers: Map([]),
    outbox: [],
    dirty_ids: [],
    dirty_set: Map([]),
    unhook_before_flush: None,
    kit_env: @UiKitAuthoring.KitEnvRef::new(
      @UiKitAuthoring.KitEnv::new(
        @UiKitSkinCore.default_skin(),
        host_catalog_registry(),
        @UiKitSpec.AgentRegistry::new(),
      ),
    ),
  }
  reg.unhook_before_flush = Some(
    session.add_before_flush_hook(fn() { reg.flush_dirty() }),
  )
  reg
}

///|
/// The `UiKitAuthoring` env the pilot components (`Button`, `Switch`,
/// `Dialog`) render with; its `agents` registry carries their agent
/// snapshots.
pub fn[Node] UiKitHostRegistry::kit_env(
  self : UiKitHostRegistry[Node],
) -> @UiKitAuthoring.KitEnv? {
  self.kit_env.env()
}

///|
/// Replace the authoring env (design, binding policy, registry). Must be
/// called before the first instance is created (`KitEnvRef` identity is
/// what instances share).
pub fn[Node] UiKitHostRegistry::set_kit_env_before_mount(
  self : UiKitHostRegistry[Node],
  env : @UiKitAuthoring.KitEnv,
) -> Unit {
  self.kit_env.set_env_before_mount(Some(env))
}

///|
/// Register or override a component handler on this registry. `tag` is the
/// component's wire name: a built-in bare name (override) or a namespaced
/// third-party `<ns>:<Name>` (§3.5 rule 4). Bare non-built-in names and the
/// retired `kit:` prefix are rejected (`InvalidName`).
pub fn[Node] UiKitHostRegistry::register_component(
  self : UiKitHostRegistry[Node],
  tag : String,
  handler : KitComponentHandler,
) -> Result[Unit, @UiKitAuthoring.RegisterError] {
  match @UiKitAuthoring.validate_component_name(tag) {
    Ok(_) => {
      self.custom_handlers.set(tag, handler)
      Ok(())
    }
    Err(e) => Err(e)
  }
}

///|
fn[Node] UiKitHostRegistry::env_has_tag(
  self : UiKitHostRegistry[Node],
  tag : String,
) -> Bool {
  match self.kit_env.env() {
    Some(env) =>
      match env.registry.get(tag) {
        Some(entry) => entry.bag_command is Some(_)
        None => false
      }
    None => false
  }
}

///|
fn[Node] UiKitHostRegistry::component_specs_json(
  self : UiKitHostRegistry[Node],
) -> String {
  let builtin = @UiKitSpec.all_component_specs()
  let seen : Map[String, Bool] = Map([])
  let out : Array[Json] = []
  for spec in builtin {
    seen[spec.js_name] = true
    out.push(spec.to_json())
  }
  match self.kit_env.env() {
    Some(env) =>
      for entry in env.registry.entries() {
        if !seen.contains(entry.spec.js_name) {
          seen[entry.spec.js_name] = true
          out.push(entry.spec.to_json())
        }
      }
    None => ()
  }
  Json::array(out).stringify()
}

///|
/// Return whether `tag` is handled by a custom registration, `KitEnv.registry`,
/// or the built-in catalog.
pub fn[Node] UiKitHostRegistry::has_tag(
  self : UiKitHostRegistry[Node],
  tag : String,
) -> Bool {
  self.custom_handlers.contains(tag) ||
  self.env_has_tag(tag) ||
  host_catalog().contains(normalize_kit_tag(tag))
}

///|
fn normalize_kit_tag(tag : String) -> String {
  if tag == "Textarea" {
    "TextArea"
  } else {
    tag
  }
}

///|
let host_catalog_cache : Ref[@UiKitAuthoring.ComponentRegistry?] = Ref(None)

///|
/// The host's built-in catalog (P4c): `UiKitComponents` core entries plus the
/// `UiKitWidgets` entries. Every built-in tag is a registry entry.
fn host_catalog() -> @UiKitAuthoring.ComponentRegistry {
  match host_catalog_cache.val {
    Some(r) => r
    None => {
      let r = host_catalog_registry()
      host_catalog_cache.val = Some(r)
      r
    }
  }
}

///|
/// A fresh registry holding every built-in catalog entry (core + widgets).
pub fn host_catalog_registry() -> @UiKitAuthoring.ComponentRegistry {
  let r = @UiKitComponents.catalog_registry()
  @UiKitComponents.add_all(r, @UiKitWidgets.widget_bag_defs())
  r
}

///|
/// Canonical bare component-name tags supported by `UiKitHostRegistry`:
/// exactly the built-in catalog registry's names.
pub fn UiKitHostRegistry::supported_tags() -> Array[String] {
  host_catalog().names()
}

///|
let supported_kit_actions : Array[String] = [
  "cancel", "clear", "close", "collapse", "confirm", "decrement", "dismiss", "expand",
  "increment", "next", "next_month", "open", "open_menu", "pop", "pop_to_root", "press",
  "prev", "prev_month", "search", "select", "select_day", "set_checked", "set_value",
  "step_hour", "step_minute", "submit_command", "toggle", "toggle_sidebar", "toggle_trailing",
  "toggle_visibility",
]

///|
/// Canonical snake_case command actions supported by `UiKitHostRegistry::command`.
pub fn UiKitHostRegistry::supported_actions() -> Array[String] {
  supported_kit_actions.copy()
}

///|
fn is_overlay_kit_tag(tag : String) -> Bool {
  tag == "Dialog" ||
  tag == "AlertDialog" ||
  tag == "Sheet" ||
  tag == "Popover" ||
  tag == "HoverCard" ||
  tag == "Tooltip" ||
  tag == "Toast" ||
  tag == "ShortcutSheet"
}

///|
fn[Node] UiKitHostRegistry::emit(
  self : UiKitHostRegistry[Node],
  node : Int32,
  name : String,
  args : Array[@UiHostCore.HostPropValue],
) -> Unit {
  self.outbox.push({ node, name, args, })
}

///|
fn kit_slot_ref_name(anchor_id : Int32, slot_name : String) -> String {
  "__kit_slot:\{anchor_id}:\{slot_name}"
}

///|
fn[Node] inst_has_slot_children(
  inst : KitInstance[Node],
  slot_name : String,
) -> Bool {
  let mut found = false
  inst.child_slots.each(fn(_cid, s) { if s == slot_name { found = true } })
  found
}

///|
fn[Node] is_declared_bag_slot(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
  slot_name : String,
) -> Bool {
  if is_nav_tag(inst.tag) || reg.custom_handlers.contains(inst.tag) {
    return false
  }
  match catalog_entry(reg, inst.tag) {
    Some(entry) => {
      for s in entry.spec.slots {
        if s.name == slot_name {
          return true
        }
      }
      false
    }
    None => false
  }
}

///|
fn[Node] collect_nested_kit_ids(
  reg : UiKitHostRegistry[Node],
  root_id : Int32,
  self_id : Int32,
  out : Array[Int32],
) -> Unit {
  for cid in reg.session.children_of(root_id) {
    if cid != self_id && reg.instances.contains(cid) {
      if !out.contains(cid) {
        out.push(cid)
      }
    } else {
      collect_nested_kit_ids(reg, cid, self_id, out)
    }
  }
}

///|
fn[Node] sync_projected_slots(
  reg : UiKitHostRegistry[Node],
  inst : KitInstance[Node],
) -> Unit {
  guard inst.mounted is Some(mounted) else { return }
  for slot_name, sh_id in inst.slot_hosts {
    if reg.session.get_node(sh_id) is None {
      continue
    }
    match
      mounted.node_id_by_ref_name(kit_slot_ref_name(inst.anchor_id, slot_name)) {
      Some(outlet_id) => {
        inst.projected_slots[slot_name] = true
        match inst.slot_classes.get(slot_name) {
          Some(cls) if !cls.is_empty() => reg.session.set_class(sh_id, cls)
          _ => ()
        }
        if reg.session.parent_of(sh_id) != Some(outlet_id) {
          reg.session.insert_before(outlet_id, sh_id)
        }
      }
      None =>
        if inst.projected_slots.contains(slot_name) &&
          reg.session.parent_of(sh_id) is Some(_) {
          reg.session.detach_node(sh_id)
        }
    }
  }
}

///|
fn[Node] mark_dirty(reg : UiKitHostRegistry[Node], id : Int32) -> Unit {
  if !reg.dirty_set.contains(id) {
    reg.dirty_set[id] = true
    reg.dirty_ids.push(id)
  }
}

///|
fn[Node] flush_instance_if_dirty(
  reg : UiKitHostRegistry[Node],
  id : Int32,
) -> Unit {
  if reg.dirty_set.contains(id) {
    reg.dirty_set.remove(id)
    if reg.instances.get(id) is Some(inst) {
      bump_instance(inst)
      sync_projected_slots(reg, inst)
    }
  }
}

///|
/// Reconcile all instances marked dirty by batched `set_prop` / `unset_prop`
/// calls (automatically triggered before each `UiHostSession::flush()`).
pub fn[Node] UiKitHostRegistry::flush_dirty(
  self : UiKitHostRegistry[Node],
) -> Unit {
  if self.dirty_ids.is_empty() {
    return
  }
  let ids = self.dirty_ids.copy()
  self.dirty_ids.clear()
  self.dirty_set.clear()
  for id in ids {
    if self.instances.get(id) is Some(inst) {
      bump_instance(inst)
      sync_projected_slots(self, inst)
    }
  }
}

///|
fn[Node] bump_instance(inst : KitInstance[Node]) -> Unit {
  for key, sig in inst.sigs {
    ignore(sig.set(prop_bool(inst.props, key)))
  }
  sync_typed_instance_signals(inst)
  inst.rev += 1
  match inst.mounted {
    Some(m) => m.send(inst.rev)
    None => ()
  }
}

///|
/// Create a hosted `@UiKit` component instance for `tag` (`"<Name>"`)
/// returning its kernel anchor `VStack` node id.
pub fn[Node] UiKitHostRegistry::create(
  self : UiKitHostRegistry[Node],
  tag : String,
) -> Result[Int32, KitHostError] {
  let canonical = if self.custom_handlers.contains(tag) || self.env_has_tag(tag) {
    tag
  } else {
    normalize_kit_tag(tag)
  }
  if !self.custom_handlers.contains(canonical) &&
    !self.env_has_tag(canonical) &&
    !host_catalog().contains(canonical) {
    return Err(
      UnknownTag(
        if tag.has_prefix("kit:") {
          "unknown component: \{tag} (the kit: wire prefix is retired; use the bare name)"
        } else {
          "unknown component: \{tag}"
        },
      ),
    )
  }
  let anchor_live = self.session.create_host_node(
    @UiHostCore.NativeKind::VStack,
  )
  let render_live = self.session.create_host_node(
    @UiHostCore.NativeKind::VStack,
  )
  self.session.insert_before_nodes(anchor_live, render_live, None)
  let inst : KitInstance[Node] = {
    anchor_id: anchor_live.id,
    render_host_id: render_live.id,
    tag: canonical,
    props: Map([]),
    slot_hosts: Map([]),
    child_slots: Map([]),
    projected_slots: Map([]),
    slot_classes: Map([]),
    slot_rev: 0,
    rev: 0,
    mounted: None,
    sigs: Map([]),
    typed: None,
  }
  let comp : @Ui.UiComp[Unit, Int32, Int32, @Ui.NoEnv] = @Ui.UiComp::make(
    canonical,
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, next) { ctx.set(next) },
    shares=[@UiKitAuthoring.kit_env_share(fn(_) { Some(self.kit_env) })],
    view=fn(h, _rev) { render_kit_instance(self, inst, h) },
  )
  let mounted = @UiNativeReconciler.mount_into_session(
    self.session,
    render_live,
    comp,
    (),
    owns_session=false,
  )
  inst.mounted = Some(mounted)
  self.instances.set(anchor_live.id, inst)
  sync_nav_instance(self, inst)
  sync_projected_slots(self, inst)
  Ok(anchor_live.id)
}

///|
pub fn[Node] UiKitHostRegistry::is_component(
  self : UiKitHostRegistry[Node],
  id : Int32,
) -> Bool {
  self.instances.get(id) is Some(_)
}

///|
pub fn[Node] UiKitHostRegistry::set_prop(
  self : UiKitHostRegistry[Node],
  id : Int32,
  key : String,
  value : @UiHostCore.HostPropValue,
) -> Result[Unit, KitHostError] {
  guard self.instances.get(id) is Some(inst) else {
    return Err(NotFound("component \{id} not found"))
  }
  inst.props.set(key, value)
  sync_slot_visibility_for(self, inst)
  sync_nav_instance(self, inst)
  notify_parent_navigator(self, inst)
  mark_dirty(self, id)
  Ok(())
}

///|
pub fn[Node] UiKitHostRegistry::unset_prop(
  self : UiKitHostRegistry[Node],
  id : Int32,
  key : String,
) -> Result[Unit, KitHostError] {
  guard self.instances.get(id) is Some(inst) else {
    return Err(NotFound("component \{id} not found"))
  }
  inst.props.remove(key)
  sync_slot_visibility_for(self, inst)
  sync_nav_instance(self, inst)
  notify_parent_navigator(self, inst)
  mark_dirty(self, id)
  Ok(())
}

///|
/// Insert a guest-created child node into the named `slot` (`None` = `"default"`)
/// of component `comp_id`, preserved across component prop re-renders.
pub fn[Node] UiKitHostRegistry::insert_child(
  self : UiKitHostRegistry[Node],
  comp_id : Int32,
  child_id : Int32,
  slot : String?,
  before_id : Int32?,
) -> Result[Unit, KitHostError] {
  guard self.instances.get(comp_id) is Some(inst) else {
    return Err(NotFound("component \{comp_id} not found"))
  }
  if self.session.get_node(child_id) is None {
    return Err(NotFound("child \{child_id} not found"))
  }
  let fallback_slot = match self.custom_handlers.get(inst.tag) {
    Some(h) if !h.default_slot.is_empty() => h.default_slot
    _ => "default"
  }
  let slot_name = match slot {
    Some(s) if !s.is_empty() => s
    _ => fallback_slot
  }
  let slot_host_id = match inst.slot_hosts.get(slot_name) {
    Some(existing) => existing
    None => {
      let sh_id = self.session.create_node(@UiHostCore.NativeKind::VStack)
      self.session.set_prop(
        sh_id,
        @UiHostCore.HostProp::TestId("\{inst.tag}:\{slot_name}"),
      )
      self.session.set_portal_boundary(sh_id, true)
      if inst.projected_slots.contains(slot_name) ||
        is_declared_bag_slot(self, inst, slot_name) {
        inst.projected_slots[slot_name] = true
      } else {
        self.session.insert_before(inst.anchor_id, sh_id)
      }
      inst.slot_hosts.set(slot_name, sh_id)
      sync_slot_visibility_for(self, inst)
      sh_id
    }
  }
  let had_before = inst_has_slot_children(inst, slot_name)
  inst.child_slots.set(child_id, slot_name)
  match before_id {
    Some(b) => {
      if self.session.get_node(b) is None {
        return Err(NotFound("before node \{b} not found"))
      }
      self.session.insert_before(slot_host_id, child_id, before_id=b)
    }
    None => self.session.insert_before(slot_host_id, child_id)
  }
  if is_nav_tag(inst.tag) {
    sync_nav_instance(self, inst)
    bump_instance(inst)
  } else if !had_before {
    inst.slot_rev += 1
    bump_instance(inst)
  }
  sync_projected_slots(self, inst)
  Ok(())
}

///|
pub fn[Node] UiKitHostRegistry::remove_child(
  self : UiKitHostRegistry[Node],
  comp_id : Int32,
  child_id : Int32,
) -> Result[Unit, KitHostError] {
  guard self.instances.get(comp_id) is Some(inst) else {
    return Err(NotFound("component \{comp_id} not found"))
  }
  if self.session.get_node(child_id) is None {
    return Err(NotFound("child \{child_id} not found"))
  }
  let old_slot = inst.child_slots.get(child_id)
  inst.child_slots.remove(child_id)
  self.session.detach_node(child_id)
  let became_empty = match old_slot {
    Some(s) => !inst_has_slot_children(inst, s)
    None => false
  }
  if is_nav_tag(inst.tag) {
    sync_nav_instance(self, inst)
    bump_instance(inst)
  } else if became_empty {
    inst.slot_rev += 1
    bump_instance(inst)
  }
  sync_projected_slots(self, inst)
  Ok(())
}

///|
/// Execute a component method or metadata query (`"component_specs"`, `"open"`,
/// `"close"`, `"dismiss"`, `"press"`, `"toggle"`, `"set_checked"`, `"select"`,
/// `"set_value"`, `"clear"`, `"increment"`, `"decrement"`, `"pop"`,
/// `"pop_to_root"`, `"toggle_sidebar"`, `"toggle_trailing"`).
pub fn[Node] UiKitHostRegistry::command(
  self : UiKitHostRegistry[Node],
  id : Int32,
  name : String,
  arg : String,
) -> Result[String, KitHostError] {
  if name == "component_specs" {
    return Ok(self.component_specs_json())
  }
  flush_instance_if_dirty(self, id)
  guard self.instances.get(id) is Some(inst) else {
    return Err(NotFound("component \{id} not found"))
  }
  match self.custom_handlers.get(inst.tag) {
    Some(handler) =>
      match handler.command {
        Some(cmd_fn) => return cmd_fn(make_component_ctx(self, inst), name, arg)
        None =>
          match handler.command_value {
            Some(cmd_val_fn) =>
              return match
                cmd_val_fn(make_component_ctx(self, inst), name, Str(arg)) {
                Ok(Str(s)) => Ok(s)
                Ok(Num(n)) => Ok(n.to_string())
                Ok(Bool(b)) => Ok(b.to_string())
                Ok(Bytes(_)) =>
                  Err(
                    BadArgs(
                      "component command \{name}: bytes return is not supported by string command",
                    ),
                  )
                Err(e) => Err(e)
              }
            None => ()
          }
      }
    None => ()
  }
  let canon = @UiKitSpec.to_snake_case(name)
  match canon {
    // Host-structural navigation commands.
    "pop" if inst.tag == "NavStack" => {
      self.emit(id, "back", [])
      Ok("")
    }
    "pop_to_root" if inst.tag == "NavStack" => {
      self.emit(id, "pop_to_root", [])
      Ok("")
    }
    "toggle_sidebar" if inst.tag == "NavSplit" => {
      let next = !prop_bool(inst.props, "sidebar_open", default=true)
      inst.props.set("sidebar_open", Bool(next))
      sync_nav_instance(self, inst)
      self.emit(id, "sidebar_open_change", [Bool(next)])
      Ok(next.to_string())
    }
    "toggle_trailing" if inst.tag == "NavSplit" => {
      let next = !prop_bool(inst.props, "trailing_open", default=false)
      inst.props.set("trailing_open", Bool(next))
      sync_nav_instance(self, inst)
      self.emit(id, "trailing_open_change", [Bool(next)])
      Ok(next.to_string())
    }
    // Component commands: typed Batch 1-3 entries first, then bag_command.
    _ =>
      match typed_command(self, inst, canon, arg) {
        Some(res) => res
        None => {
          let cmd_fn = match catalog_entry(self, inst.tag) {
            Some(entry) =>
              match entry.bag_command {
                Some(f) => f
                None => @UiKitAuthoring.bag_command
              }
            None => @UiKitAuthoring.bag_command
          }
          match cmd_fn(inst.tag, props_to_bag(inst.props), canon, arg) {
            Ok(out) => {
              for p in out.patch {
                inst.props.set(p.0, prop_to_host(p.1))
              }
              for e in out.events {
                self.emit(id, e.0, e.1.map(prop_to_host))
              }
              if !out.patch.is_empty() {
                refresh_instance(self, inst)
              }
              Ok(out.result)
            }
            Err(BadCommandArgs(msg)) => Err(BadArgs(msg))
            Err(UnsupportedCommand(msg)) | Err(CommandDenied(msg)) =>
              Err(UnsupportedAction(msg))
          }
        }
      }
  }
}

///|
/// Invoke a component action with a typed `@UiHostCore.HostPropValue` argument
/// and return value (including `Bytes` pass-through when handled by a custom
/// `KitComponentHandler::command_value`).
pub fn[Node] UiKitHostRegistry::command_value(
  self : UiKitHostRegistry[Node],
  id : Int32,
  name : String,
  arg : @UiHostCore.HostPropValue,
) -> Result[@UiHostCore.HostPropValue, KitHostError] {
  if name == "component_specs" {
    return Ok(Str(self.component_specs_json()))
  }
  flush_instance_if_dirty(self, id)
  guard self.instances.get(id) is Some(inst) else {
    return Err(NotFound("component \{id} not found"))
  }
  match self.custom_handlers.get(inst.tag) {
    Some(handler) =>
      match handler.command_value {
        Some(cmd_val_fn) =>
          return cmd_val_fn(make_component_ctx(self, inst), name, arg)
        None => ()
      }
    None => ()
  }
  let text = match arg {
    Str(s) => s
    Num(n) => n.to_string()
    Bool(b) => b.to_string()
    Bytes(_) =>
      return Err(
        BadArgs("component command \{name}: bytes arguments are not supported"),
      )
  }
  match self.command(id, name, text) {
    Ok(s) => Ok(Str(s))
    Err(e) => Err(e)
  }
}

///|
pub fn[Node] UiKitHostRegistry::destroy(
  self : UiKitHostRegistry[Node],
  id : Int32,
) -> Unit {
  guard self.instances.get(id) is Some(inst) else { return }
  let nested : Array[Int32] = []
  for _, sh_id in inst.slot_hosts {
    if self.session.get_node(sh_id) is Some(_) {
      collect_nested_kit_ids(self, sh_id, id, nested)
    }
  }
  if self.session.get_node(inst.anchor_id) is Some(_) {
    collect_nested_kit_ids(self, inst.anchor_id, id, nested)
  }
  self.instances.remove(id)
  self.dirty_set.remove(id)
  for child_kit_id in nested {
    self.destroy(child_kit_id)
  }
  match inst.mounted {
    Some(m) => {
      m.dispose()
      inst.mounted = None
    }
    None => ()
  }
  for _, sh_id in inst.slot_hosts {
    if self.session.get_node(sh_id) is Some(_) {
      self.session.set_portal_boundary(sh_id, false)
      if self.session.parent_of(sh_id) is None {
        self.session.destroy_node(sh_id)
      }
    }
  }
  let _ = inst.render_host_id
  self.session.destroy_node(inst.anchor_id)
}

///|
pub fn[Node] UiKitHostRegistry::drain_events(
  self : UiKitHostRegistry[Node],
) -> Array[KitHostEvent] {
  let out = self.outbox.copy()
  self.outbox.clear()
  out
}

///|
pub fn[Node] UiKitHostRegistry::dispose(self : UiKitHostRegistry[Node]) -> Unit {
  match self.unhook_before_flush {
    Some(unhook) => {
      unhook()
      self.unhook_before_flush = None
    }
    None => ()
  }
  let ids : Array[Int32] = []
  self.instances.each(fn(id, _inst) { ids.push(id) })
  for id in ids {
    self.destroy(id)
  }
  self.dirty_ids.clear()
  self.dirty_set.clear()
  self.outbox.clear()
}
