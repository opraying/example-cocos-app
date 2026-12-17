///|
/// Uniform ("prop bag") component entries (§4, P4c): the migration path for
/// the built-in catalog. A bag entry's props are a `@spec.PropBag` plus an
/// event sink and a state-sync sink; the same entry renders for the
/// MoonBit-native thin functions and for guest hosts (`UiKitHost`), so the
/// two paths share one implementation by construction.
///
/// * `emit(name, args)` reports a component event (`change`, `select`, …).
/// * `sync(key, value)` reports a controlled-state change the owner may
///   apply (guest hosts write it into the instance props and re-render;
///   MoonBit callers own the state and usually ignore it).

///|
/// Props of a bag entry. Equality is by `bag` (and `design` name); the
/// sinks are callbacks and excluded (§3.2).
pub(all) struct BagProps {
  bag : @spec.PropBag
  design : @tw.DesignSystemSpec?
  slots : Map[String, @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]]
  slot_outlet : ((String, String) -> @Ui.ViewNode[Silent, @Ui.NoEnv]?)?
  has_slot_fn : ((String) -> Bool)?
  slot_rev : Int32
  emit : (String, Array[@spec.PropValue]) -> Unit
  sync : (String, @spec.PropValue) -> Unit
  refresh : () -> Unit
}

///|
/// Build `BagProps` with no-op sinks and empty named slots by default.
pub fn BagProps::new(
  bag : @spec.PropBag,
  design? : @tw.DesignSystemSpec,
  slots~ : Map[String, @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]] = Map([]),
  slot_outlet? : (String, String) -> @Ui.ViewNode[Silent, @Ui.NoEnv]?,
  has_slot_fn? : (String) -> Bool,
  slot_rev~ : Int32 = 0,
  emit? : (String, Array[@spec.PropValue]) -> Unit,
  sync? : (String, @spec.PropValue) -> Unit,
  refresh? : () -> Unit,
) -> BagProps {
  {
    bag,
    design,
    slots,
    slot_outlet,
    has_slot_fn,
    slot_rev,
    emit: emit.unwrap_or(fn(_, _) { () }),
    sync: sync.unwrap_or(fn(_, _) { () }),
    refresh: refresh.unwrap_or(fn() { () }),
  }
}

///|
/// The one props key shared by every bag entry.
pub let bag_props_key : @Ui.SlotKey[BagProps] = @Ui.SlotKey::new()

///|
fn bag_props_eq(a : BagProps, b : BagProps) -> Bool {
  if !a.slots.is_empty() || !b.slots.is_empty() {
    return false
  }
  a.bag == b.bag &&
  a.slot_rev == b.slot_rev &&
  (match (a.design, b.design) {
    (None, None) => true
    (Some(x), Some(y)) => x.name == y.name
    _ => false
  }) &&
  (a.slot_outlet is Some(_)) == (b.slot_outlet is Some(_))
}

///|
/// Render context of a bag entry: the resolved design, palette, props and
/// the event / sync sinks (always the latest props' sinks).
pub struct BagCtx {
  env : KitEnv
  design : @tw.DesignSystemSpec
  props : @spec.PropBag
  priv props_of : () -> BagProps
}

///|
/// The current skin palette for the env appearance.
pub fn BagCtx::palette(self : BagCtx) -> @skin.SemanticPalette {
  self.env.palette()
}

///|
/// Whether the env is in dark appearance.
pub fn BagCtx::dark(self : BagCtx) -> Bool {
  self.env.dark.get()
}

///|
/// Report a component event to the owner.
pub fn BagCtx::emit(
  self : BagCtx,
  name : String,
  args : Array[@spec.PropValue],
) -> Unit {
  ((self.props_of)().emit)(name, args)
}

///|
/// Report a controlled-state change to the owner.
pub fn BagCtx::sync(
  self : BagCtx,
  key : String,
  value : @spec.PropValue,
) -> Unit {
  ((self.props_of)().sync)(key, value)
}

///|
/// Ask the owner to re-render after controlled-state changes (`sync`).
/// Live text edits (`Input` typing) sync without refreshing.
pub fn BagCtx::refresh(self : BagCtx) -> Unit {
  ((self.props_of)().refresh)()
}

///|
/// `sync` + `emit` + `refresh`: the usual controlled-change sequence.
pub fn BagCtx::commit(
  self : BagCtx,
  key : String,
  value : @spec.PropValue,
  event : String,
  args : Array[@spec.PropValue],
) -> Unit {
  self.sync(key, value)
  self.emit(event, args)
  self.refresh()
}

///|
/// String prop of the rendered bag.
pub fn BagCtx::str(
  self : BagCtx,
  key : String,
  default~ : String = "",
) -> String {
  self.props.str(key, default~)
}

///|
/// Boolean prop of the rendered bag.
pub fn BagCtx::bool(
  self : BagCtx,
  key : String,
  default~ : Bool = false,
) -> Bool {
  self.props.bool(key, default~)
}

///|
/// Numeric prop of the rendered bag.
pub fn BagCtx::num(
  self : BagCtx,
  key : String,
  default~ : Double = 0.0,
) -> Double {
  self.props.num(key, default~)
}

///|
/// Integer prop of the rendered bag (accepts numeric or numeric-string props).
pub fn BagCtx::int(self : BagCtx, key : String, default~ : Int32 = 0) -> Int32 {
  match self.props.num_opt(key) {
    Some(n) => n.to_int()
    None => default
  }
}

///|
/// Structured JSON prop of the rendered bag (parses `Str` JSON payloads or returns `Json` directly).
pub fn BagCtx::json(self : BagCtx, key : String) -> Json? {
  self.props.json(key)
}

///|
/// String-array prop decoded from a JSON array (empty when absent or invalid).
pub fn BagCtx::str_array(self : BagCtx, key : String) -> Array[String] {
  match self.props.json(key) {
    Some(Array(xs)) => {
      let out : Array[String] = []
      for item in xs {
        if item is String(s) {
          out.push(s)
        }
      }
      out
    }
    _ => []
  }
}

///|
/// Two-element string pair array decoded from a JSON array of `[a, b]` pairs.
pub fn BagCtx::pairs(self : BagCtx, key : String) -> Array[(String, String)] {
  match self.props.json(key) {
    Some(Array(rows)) => {
      let out : Array[(String, String)] = []
      for row in rows {
        match row {
          Array([String(a), String(b), ..]) => out.push((a, b))
          _ => ()
        }
      }
      out
    }
    _ => []
  }
}

///|
/// Non-empty string prop of the rendered bag.
pub fn BagCtx::text_opt(self : BagCtx, key : String) -> String? {
  bag_text_opt(self.props, key)
}

///|
/// The `testid` prop (non-empty) of the rendered bag.
pub fn BagCtx::testid(self : BagCtx) -> String? {
  bag_text_opt(self.props, "testid")
}

///|
/// The guest styling extra `class` prop.
pub fn BagCtx::extra_class(self : BagCtx) -> String {
  self.props.str("class")
}

///|
/// Resolve a named child slot across both Mode 3 (`BagProps.slots`) and
/// Mode 1/2 (`BagProps.slot_outlet`), forwarding optional container layout
/// `class` across Mode 3 wrappers and Mode 1/2 slot outlets/hosts.
pub fn BagCtx::slot(
  self : BagCtx,
  name : String,
  class~ : String = "",
) -> @Ui.ViewNode[Silent, @Ui.NoEnv]? {
  let p = (self.props_of)()
  match p.slots.get(name) {
    Some(n) => {
      let inner = content_slot(n)
      if class.is_empty() {
        Some(inner)
      } else {
        Some(
          @Ui.ViewBuilder::make("ui:vstack")
          .prop_str("class", class)
          .children([inner]),
        )
      }
    }
    None =>
      match p.slot_outlet {
        Some(f) => f(name, class)
        None => None
      }
  }
}

///|
/// Resolve a named child slot (with optional container `class`) or
/// `@Ui.ViewNode::empty()` when absent.
pub fn BagCtx::slot_or_empty(
  self : BagCtx,
  name : String,
  class~ : String = "",
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  self.slot(name, class~).unwrap_or(@Ui.ViewNode::empty())
}

///|
/// Whether the named child slot has attached content in Mode 3 (`BagProps.slots`)
/// or Mode 1/2 (`BagProps.has_slot_fn`).
pub fn BagCtx::has_slot(self : BagCtx, name : String) -> Bool {
  let p = (self.props_of)()
  if p.slots.contains(name) {
    return true
  }
  match p.has_slot_fn {
    Some(f) => f(name)
    None => false
  }
}

///|
/// Apply a command outcome to the owner: patches through `sync`, events
/// through `emit`, then `refresh` when anything was patched.
pub fn BagOutcome::apply_to(self : BagOutcome, props : BagProps) -> Unit {
  for p in self.patch {
    (props.sync)(p.0, p.1)
  }
  for e in self.events {
    (props.emit)(e.0, e.1)
  }
  if !self.patch.is_empty() {
    (props.refresh)()
  }
}

///|
/// An inert inner message for stateless renderers that need a `Msg` value
/// for a callback slot: it carries nothing and dispatching it is a no-op
/// (events leave through `emit`/`sync`, never through the message).
pub fn BagCtx::inert(_self : BagCtx) -> Silent {
  { fwd: None, }
}

///|
/// A bag render function.
pub type BagRender = (BagCtx) -> @Ui.ViewNode[Silent, @Ui.NoEnv]

///|
/// A component-command interpreter: `(tag, bag, action, arg)` to an outcome.
pub type BagCommandFn = (String, @spec.PropBag, String, String) -> Result[
  BagOutcome,
  BagCommandError,
]

///|
fn bag_setup(
  render : BagRender,
  spec : @spec.ComponentSpec,
  command : BagCommandFn,
) -> SetupFn[BagProps] {
  fn(_env, props_of, registrar) {
    bag_setups.val += 1
    registrar.register(bag_agent_hooks(spec.js_name, props_of, command))
    fn(_h, env2, _p) {
      bag_renders.val += 1
      let p = props_of()
      let design = match p.design {
        Some(d) => d
        None => env2.design()
      }
      render({ env: env2, design, props: p.bag, props_of, })
    }
  }
}

///|
/// Define a bag entry for `spec` with a Styled render (and optionally a
/// System render). `command` interprets agent actions (default:
/// `bag_command`, the built-in catalog interpreter); third-party
/// components supply their own for custom actions.
pub fn define_bag_component(
  spec : @spec.ComponentSpec,
  styled : BagRender,
  system? : BagRender,
  command? : BagCommandFn,
) -> ComponentDef[BagProps] {
  let command = command.unwrap_or(bag_command)
  let def = match system {
    Some(sys) =>
      define_component_with_key(
        spec,
        bag_setup(styled, spec, command),
        bag_props_key,
        impls=[Styled, System],
        props_eq=bag_props_eq,
        system_setup=bag_setup(sys, spec, command),
      )
    None =>
      define_component_with_key(
        spec,
        bag_setup(styled, spec, command),
        bag_props_key,
        props_eq=bag_props_eq,
      )
  }
  // Bag renders read callbacks through `BagCtx` at event time, so the
  // host may reuse its last view on equal props (P5).
  { ..def, cache_view: true, bag_command: Some(command), }
}

///|
fn json_arg_string(payload : Json) -> String {
  match payload {
    String(s) => s
    Number(n, ..) => n.to_string()
    True => "true"
    False => "false"
    Null => ""
    other => other.stringify()
  }
}

///|
fn bag_agent_hooks(
  tag : String,
  props_of : () -> BagProps,
  command : BagCommandFn,
) -> AgentHooks {
  AgentHooks::new(
    state=fn() {
      match props_of().bag.to_json() {
        Object(m) => m
        _ => Map([])
      }
    },
    invoke=fn(action, payload, _source) {
      let p = props_of()
      match command(tag, p.bag, action, json_arg_string(payload)) {
        Ok(out) => {
          out.apply_to(p)
          Ok(Json::string(out.result))
        }
        Err(BadCommandArgs(msg)) => InvalidAction(msg)
        Err(UnsupportedCommand(msg)) => InvalidAction(msg)
        Err(CommandDenied(msg)) => Denied(msg)
      }
    },
  )
}

///|
/// Mount a bag entry directly (thin-function helper). Unprovided trees use
/// the slot-default env; the binding comes from the env.
pub fn[PProps, Msg, R] mount_bag(
  h : @Ui.ViewCtx[PProps],
  entry : RegistryEntry,
  props : BagProps,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  mount_component(h, entry, bag_props_key, props, key?)
}

///|
/// Mount the bag entry registered as `name` in the env read off `h`
/// (the binding/registry of the nearest `kit_env_share`), falling back to
/// `fallback` (the static catalog entry) when the env registry does not
/// hold `name` or no env is provided. Used by the generated thin functions.
pub fn[PProps, Msg, R] mount_bag_named(
  h : @Ui.ViewCtx[PProps],
  name : String,
  fallback : RegistryEntry,
  props : BagProps,
  key? : String,
) -> @Ui.ViewNode[Msg, R] {
  let entry = match h.read_shared(kit_env_slot) {
    Some(env_ref) =>
      match env_ref.env() {
        Some(env) => env.registry.get(name).unwrap_or(fallback)
        None => fallback
      }
    None => fallback
  }
  mount_component(h, entry, bag_props_key, props, key?)
}

///|
/// Mount a bag entry with named Mode-3 content slots, packing each slot's
/// subtree via `pack_content` + `content_on_emit(ck)`.
pub fn[PProps, Msg, R] mount_bag_slots(
  h : @Ui.ViewCtx[PProps],
  entry : RegistryEntry,
  props : BagProps,
  slots : Array[(String, @Ui.ViewNode[Msg, R])],
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let ck : @Ui.SlotKey[Msg] = match content_key {
    Some(k) => k
    None => @Ui.SlotKey::new()
  }
  let packed : Map[String, @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv]] = Map([])
  props.slots.each(fn(k, v) { packed[k] = v })
  for pair in slots {
    packed[pair.0] = pack_content(pair.1, ck)
  }
  mount_component(
    h,
    entry,
    bag_props_key,
    { ..props, slots: packed, },
    key?,
    on_emit=content_on_emit(ck),
  )
}

///|
/// Mount the bag entry registered as `name` in the env (falling back to
/// `fallback`) together with named Mode-3 content slots.
pub fn[PProps, Msg, R] mount_bag_named_slots(
  h : @Ui.ViewCtx[PProps],
  name : String,
  fallback : RegistryEntry,
  props : BagProps,
  slots : Array[(String, @Ui.ViewNode[Msg, R])],
  key? : String,
  content_key? : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[Msg, R] {
  let entry = match h.read_shared(kit_env_slot) {
    Some(env_ref) =>
      match env_ref.env() {
        Some(env) => env.registry.get(name).unwrap_or(fallback)
        None => fallback
      }
    None => fallback
  }
  mount_bag_slots(h, entry, props, slots, key?, content_key?)
}

///|
/// Result of a component command on a bag: the textual result, the state
/// patches to apply and the events to report, in order.
pub(all) struct BagOutcome {
  result : String
  patch : Array[(String, @spec.PropValue)]
  events : Array[(String, Array[@spec.PropValue])]
}

///|
/// Component command failure.
#derive(Eq, Debug)
pub(all) enum BagCommandError {
  BadCommandArgs(String)
  UnsupportedCommand(String)
  CommandDenied(String)
}

///|
/// Non-empty string prop (empty strings count as absent).
pub fn bag_text_opt(bag : @spec.PropBag, key : String) -> String? {
  match bag.str_opt(key) {
    Some(s) if !s.is_empty() => Some(s)
    _ => None
  }
}

///|
/// `[(id, label)]` pairs from a structured prop: strings, `[id, label]`
/// tuples or `{id|value, label|title}` objects.
pub fn bag_pairs(bag : @spec.PropBag, key : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  guard bag.json(key) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      String(s) => out.push((s, s))
      Array([String(id), String(lbl), ..]) => out.push((id, lbl))
      Object(obj) => {
        let id = match obj.get("id") {
          Some(String(s)) => s
          _ =>
            match obj.get("value") {
              Some(String(s)) => s
              _ => ""
            }
        }
        let lbl = match obj.get("label") {
          Some(String(s)) => s
          _ =>
            match obj.get("title") {
              Some(String(s)) => s
              _ => id
            }
        }
        if !id.is_empty() || !lbl.is_empty() {
          out.push((id, lbl))
        }
      }
      _ => ()
    }
  }
  out
}

///|
/// String array from a structured prop.
pub fn bag_str_array(bag : @spec.PropBag, key : String) -> Array[String] {
  let out : Array[String] = []
  guard bag.json(key) is Some(Array(arr)) else { return out }
  for item in arr {
    match item {
      String(s) => out.push(s)
      _ => ()
    }
  }
  out
}

///|
/// JSON-encode a string array as a `Str` prop value.
pub fn encode_str_array(items : Array[String]) -> @spec.PropValue {
  Str(Json::array(items.map(Json::string)).stringify())
}

///|
/// Toggle `target` in `items`; returns the new list and whether it is now in.
pub fn toggle_in_array(
  items : Array[String],
  target : String,
) -> (Array[String], Bool) {
  let next : Array[String] = []
  let mut removed = false
  for item in items {
    if item == target {
      removed = true
    } else {
      next.push(item)
    }
  }
  if !removed {
    next.push(target)
  }
  (next, !removed)
}

///|
fn parse_bool_arg(raw : String) -> Bool? {
  match raw.trim().to_owned().to_lower() {
    "true" | "1" => Some(true)
    "false" | "0" => Some(false)
    _ => None
  }
}

///|
fn toggle_tree_row(
  bag : @spec.PropBag,
  row_id : String,
) -> (Bool, (String, @spec.PropValue)) {
  match bag.json("rows") {
    Some(Array(arr)) => {
      let mut found = false
      let mut now_expanded = true
      let updated : Array[Json] = Array(capacity=arr.length())
      for item in arr {
        match item {
          Object(obj) => {
            let id_match = match obj.get("id") {
              Some(String(s)) => s == row_id
              _ => false
            }
            if id_match {
              found = true
              let was_exp = match obj.get("expanded") {
                Some(True) => true
                _ => false
              }
              now_expanded = !was_exp
              let next_obj : Map[String, Json] = Map([])
              obj.each(fn(k, v) { next_obj.set(k, v) })
              next_obj.set("expanded", Json::boolean(now_expanded))
              updated.push(Json::object(next_obj))
            } else {
              updated.push(item)
            }
          }
          _ => updated.push(item)
        }
      }
      if found {
        return (now_expanded, ("rows", Str(Json::array(updated).stringify())))
      }
    }
    _ => ()
  }
  let (next_ids, now_expanded) = toggle_in_array(
    bag_str_array(bag, "expanded_ids"),
    row_id,
  )
  (now_expanded, ("expanded_ids", encode_str_array(next_ids)))
}

///|
/// The generic component command interpreter shared by guest hosts and
/// agent actions (§3.4 single channel). Pure: returns the patches/events
/// for the caller to apply. Host-structural commands (navigation stack /
/// split) are not handled here.
pub fn bag_command(
  tag : String,
  bag : @spec.PropBag,
  action : String,
  arg : String,
) -> Result[BagOutcome, BagCommandError] {
  let patch : Array[(String, @spec.PropValue)] = []
  let events : Array[(String, Array[@spec.PropValue])] = []
  fn done(result : String) -> Result[BagOutcome, BagCommandError] {
    Ok({ result, patch, events, })
  }
  match @spec.to_snake_case(action) {
    "open" => {
      patch.push(("open", Bool(true)))
      done("")
    }
    "close" => {
      patch.push(("open", Bool(false)))
      done("")
    }
    "dismiss" => {
      patch.push(("open", Bool(false)))
      events.push(("dismiss", []))
      done("")
    }
    "press" => {
      if !bag.bool("disabled") {
        events.push(("press", []))
      }
      done("")
    }
    "set_checked" => {
      guard parse_bool_arg(arg) is Some(next) else {
        return Err(
          BadCommandArgs("set_checked expects boolean arg, got: \{arg}"),
        )
      }
      patch.push(("checked", Bool(next)))
      events.push(("change", [Bool(next)]))
      done(next.to_string())
    }
    "clear" => {
      patch.push(("value", Str("")))
      if tag == "Combobox" || tag == "CommandPalette" {
        patch.push(("query", Str("")))
        events.push(("query", [Str("")]))
      } else {
        events.push(("input", [Str("")]))
      }
      done("")
    }
    "increment" | "decrement" as canon => {
      let min_v = bag.num("min", default=0.0)
      let max_v = bag.num("max", default=100.0)
      let lo = if min_v <= max_v { min_v } else { max_v }
      let hi = if min_v <= max_v { max_v } else { min_v }
      let cur = bag.num("value", default=bag.num("num_value", default=lo))
      let raw_step = bag.num("step", default=1.0)
      let step = if raw_step > 0.0 { raw_step } else { 1.0 }
      let delta = if canon == "increment" { step } else { -step }
      let next = (cur + delta).max(lo).min(hi)
      patch.push(("value", Num(next)))
      patch.push(("num_value", Num(next)))
      events.push(("change", [Num(next)]))
      done(next.to_string())
    }
    "toggle" =>
      if tag == "Switch" || tag == "Checkbox" {
        let next = !bag.bool("checked")
        patch.push(("checked", Bool(next)))
        events.push(("change", [Bool(next)]))
        done(next.to_string())
      } else if tag == "ToggleGroup" {
        let now_on = if bag.has("selected_ids") {
          let (next_ids, on) = toggle_in_array(
            bag_str_array(bag, "selected_ids"),
            arg,
          )
          patch.push(("selected_ids", encode_str_array(next_ids)))
          if on {
            patch.push(("active", Str(arg)))
            patch.push(("value", Str(arg)))
          } else if bag.str("active") == arg {
            patch.push(("active", Str("")))
            patch.push(("value", Str("")))
          }
          on
        } else {
          let cur = bag.str("active", default=bag.str("value"))
          let on = cur != arg
          let next_val = if on { arg } else { "" }
          patch.push(("active", Str(next_val)))
          patch.push(("value", Str(next_val)))
          on
        }
        events.push(("toggle", [Str(arg)]))
        done(now_on.to_string())
      } else if tag == "Accordion" {
        let now_open = if bag.has("open_ids") {
          let (next_ids, on) = toggle_in_array(
            bag_str_array(bag, "open_ids"),
            arg,
          )
          patch.push(("open_ids", encode_str_array(next_ids)))
          if on {
            patch.push(("active", Str(arg)))
          } else if bag.str("active") == arg {
            patch.push(("active", Str("")))
          }
          on
        } else {
          let on = bag.str("active") != arg
          patch.push(("active", Str(if on { arg } else { "" })))
          on
        }
        events.push(("toggle", [Str(arg)]))
        done(now_open.to_string())
      } else if tag == "Chip" {
        let next = !bag.bool("selected")
        patch.push(("selected", Bool(next)))
        events.push(("change", [Bool(next)]))
        done(next.to_string())
      } else if tag == "TreeView" {
        let (now_expanded, p) = toggle_tree_row(bag, arg)
        patch.push(p)
        events.push(("toggle", [Str(arg)]))
        done(now_expanded.to_string())
      } else {
        let next = !bag.bool("open")
        patch.push(("open", Bool(next)))
        done(next.to_string())
      }
    "select" => {
      if tag == "Tabs" || tag == "NavTabs" {
        patch.push(("active", Str(arg)))
      } else {
        patch.push(("value", Str(arg)))
        patch.push(("selected", Str(arg)))
        patch.push(("selected_id", Str(arg)))
        patch.push(("open", Bool(false)))
      }
      done(arg)
    }
    "set_value" =>
      if tag == "Combobox" || tag == "CommandPalette" {
        patch.push(("query", Str(arg)))
        patch.push(("value", Str(arg)))
        events.push(("query", [Str(arg)]))
        done(arg)
      } else if tag == "Slider" {
        guard @spec.PropBag::of([("v", Str(arg))]).num_opt("v") is Some(raw_v) else {
          return Err(
            BadCommandArgs("slider set_value expects numeric arg, got: \{arg}"),
          )
        }
        let min_v = bag.num("min", default=0.0)
        let max_v = bag.num("max", default=100.0)
        let lo = if min_v <= max_v { min_v } else { max_v }
        let hi = if min_v <= max_v { max_v } else { min_v }
        let clamped = raw_v.max(lo).min(hi)
        patch.push(("value", Num(clamped)))
        patch.push(("num_value", Num(clamped)))
        events.push(("change", [Num(clamped)]))
        done(clamped.to_string())
      } else {
        patch.push(("value", Str(arg)))
        if tag == "Input" || tag == "TextArea" {
          events.push(("input", [Str(arg)]))
        }
        done(arg)
      }
    _ =>
      Err(
        UnsupportedCommand("unsupported component command \{action} on \{tag}"),
      )
  }
}

///|
let bag_setups : Ref[Int32] = Ref(0)

///|
let bag_renders : Ref[Int32] = Ref(0)

///|
/// Process-wide count of bag-entry instance setups (one per mounted
/// instance; P5 performance baseline).
pub fn bag_setup_count() -> Int32 {
  bag_setups.val
}

///|
/// Process-wide count of bag-entry renders (P5 performance baseline: a
/// props change re-renders only the affected instance).
pub fn bag_render_count() -> Int32 {
  bag_renders.val
}
