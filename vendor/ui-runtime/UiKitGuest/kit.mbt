///|
/// `ComponentHost` backed by `@UiKitHost.UiKitHostRegistry`.
pub struct KitComponentHost[Node] {
  registry : @UiKitHost.UiKitHostRegistry[Node]
}

///|
pub fn[Node] KitComponentHost::new(
  session : @UiHost.UiHostSession[Node],
) -> KitComponentHost[Node] {
  { registry: @UiKitHost.UiKitHostRegistry::new(session), }
}

///|
/// Options for installing `UiKitHostRegistry` onto a `@HostGuestUi.HostGuestUi`.
pub(all) struct GuestKitOptions {
  kit_env : @UiKitAuthoring.KitEnv?
  custom_handlers : Array[(String, @UiKitHost.KitComponentHandler)]
}

///|
pub fn GuestKitOptions::new(
  kit_env? : @UiKitAuthoring.KitEnv,
  custom_handlers~ : Array[(String, @UiKitHost.KitComponentHandler)] = [],
) -> GuestKitOptions {
  { kit_env, custom_handlers, }
}

///|
/// Create the kit host for `ui`'s session; component-name tags (`Button`,
/// `acme:Counter`, …) route through it.
pub fn[Node] install(
  ui : @HostGuestUi.HostGuestUi[Node],
) -> KitComponentHost[Node] {
  let host = KitComponentHost::new(ui.session())
  ui.set_component_host(host)
  host
}

///|
/// Create and configure the kit host with custom `KitEnv` and custom
/// `KitComponentHandler`s, failing cleanly if any handler tag is invalid.
pub fn[Node] try_install_with_options(
  ui : @HostGuestUi.HostGuestUi[Node],
  options : GuestKitOptions,
) -> Result[KitComponentHost[Node], @UiKitAuthoring.RegisterError] {
  let host = KitComponentHost::new(ui.session())
  match options.kit_env {
    Some(env) => host.registry.set_kit_env_before_mount(env)
    None => ()
  }
  for entry in options.custom_handlers {
    match host.registry.register_component(entry.0, entry.1) {
      Ok(_) => ()
      Err(e) => {
        host.dispose()
        return Err(e)
      }
    }
  }
  ui.set_component_host(host)
  Ok(host)
}

///|
fn register_error_message(err : @UiKitAuthoring.RegisterError) -> String {
  match err {
    DuplicateName(name) => "duplicate component \{name}"
    InvalidName(name) => "invalid component name \{name}"
    UnknownComponent(name) => "unknown component \{name}"
    MissingImpl(name, r) => "missing \{r.name()} impl for \{name}"
    NoImplsDeclared(name) => "no impls declared for \{name}"
    UnknownPartKey(key) => "unknown part key \{key}"
  }
}

///|
/// Create and configure the kit host with custom `KitEnv` (including shared
/// `<ns>:<Name>` `ComponentDef` entries) and custom `KitComponentHandler`s.
pub fn[Node] install_with_options(
  ui : @HostGuestUi.HostGuestUi[Node],
  options : GuestKitOptions,
) -> KitComponentHost[Node] {
  let host = KitComponentHost::new(ui.session())
  match options.kit_env {
    Some(env) => host.registry.set_kit_env_before_mount(env)
    None => ()
  }
  for entry in options.custom_handlers {
    match host.registry.register_component(entry.0, entry.1) {
      Ok(_) => ()
      Err(e) => {
        let msg = register_error_message(e)
        println(
          "[ui-kit-guest] install_with_options: failed to register custom handler \"\{entry.0}\": \{msg}",
        )
      }
    }
  }
  ui.set_component_host(host)
  host
}

///|
/// `GuestSession::boot(components=...)` installer: route component-name tags
/// through ui-native's registry; the returned closure disposes it.
pub fn[Node] components(ui : @HostGuestUi.HostGuestUi[Node]) -> () -> Unit {
  let host = install(ui)
  fn() { host.dispose() }
}

///|
/// Parametric `GuestSession::boot(components=...)` installer using `options`.
pub fn[Node] components_with(
  options : GuestKitOptions,
) -> (@HostGuestUi.HostGuestUi[Node]) -> () -> Unit {
  fn(ui) {
    let host = install_with_options(ui, options)
    fn() { host.dispose() }
  }
}

///|
/// Parametric `GuestSession::boot` installer returning `Err` cleanly if any
/// custom handler registration fails.
pub fn[Node] try_components_with(
  options : GuestKitOptions,
) -> (@HostGuestUi.HostGuestUi[Node]) -> Result[
  () -> Unit,
  @UiKitAuthoring.RegisterError,
] {
  fn(ui) {
    match try_install_with_options(ui, options) {
      Ok(host) => Ok(fn() { host.dispose() })
      Err(e) => Err(e)
    }
  }
}

///|
pub fn[Node] KitComponentHost::dispose(self : KitComponentHost[Node]) -> Unit {
  self.registry.dispose()
}

///|
/// Built-in component names the guest may mount (`Button`, …).
pub fn supported_tags() -> Array[String] {
  @UiKitHost.UiKitHostRegistry::supported_tags()
}

///|
fn lift(e : @UiKitHost.KitHostError) -> @HostValue.HostError {
  match e {
    UnknownTag(t) =>
      @HostValue.HostError::bad_args("unknown component tag: \{t}")
    NotFound(m) => @HostValue.HostError::not_found(m)
    BadArgs(m) => @HostValue.HostError::bad_args(m)
    UnsupportedAction(m) => @HostValue.HostError::unsupported_op(m)
  }
}

///|
fn[T] lift_result(
  r : Result[T, @UiKitHost.KitHostError],
) -> Result[T, @HostValue.HostError] {
  match r {
    Ok(v) => Ok(v)
    Err(e) => Err(lift(e))
  }
}

///|
fn to_prop(v : @HostValue.HostArg) -> @UiHostCore.HostPropValue? {
  match v {
    Str(s) => Some(Str(s))
    Number(n) => Some(Num(n))
    Bool(b) => Some(Bool(b))
    Bytes(b) => Some(Bytes(b))
    Undef | Null => None
  }
}

///|
fn to_arg(v : @UiHostCore.HostPropValue) -> @HostValue.HostArg {
  match v {
    Str(s) => Str(s)
    Num(n) => Number(n)
    Bool(b) => Bool(b)
    Bytes(b) => Bytes(b)
  }
}

///|
fn to_ret(v : @UiHostCore.HostPropValue) -> @HostValue.HostRet {
  match v {
    Str(s) => Str(s)
    Num(n) => Number(n)
    Bool(b) => Bool(b)
    Bytes(b) => Bytes(b)
  }
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn create(
  self,
  tag,
) {
  lift_result(self.registry.create(tag))
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn is_component(
  self,
  id,
) {
  self.registry.is_component(id)
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn set_prop(
  self,
  id,
  key,
  value,
) {
  match value {
    Undef | Null => lift_result(self.registry.unset_prop(id, key))
    _ =>
      match to_prop(value) {
        Some(v) => lift_result(self.registry.set_prop(id, key, v))
        None =>
          Err(@HostValue.HostError::bad_args("component prop \{key}: bytes"))
      }
  }
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn unset_prop(
  self,
  id,
  key,
) {
  lift_result(self.registry.unset_prop(id, key))
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn insert(
  self,
  comp,
  child,
  slot,
  before,
) {
  lift_result(self.registry.insert_child(comp, child, slot, before))
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn remove(
  self,
  comp,
  child,
) {
  lift_result(self.registry.remove_child(comp, child))
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn command(
  self,
  id,
  name,
  arg,
) {
  let prop_arg : @UiHostCore.HostPropValue = match arg {
    Str(s) => Str(s)
    Number(n) => Num(n)
    Bool(b) => Bool(b)
    Bytes(b) => Bytes(b)
    Undef | Null => Str("")
  }
  match self.registry.command_value(id, name, prop_arg) {
    Ok(v) => Ok(to_ret(v))
    Err(e) => Err(lift(e))
  }
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn destroy(
  self,
  id,
) {
  self.registry.destroy(id)
}

///|
pub impl[Node] @ui_core_guest.ComponentHost for KitComponentHost[Node] with fn drain_events(
  self,
) {
  self.registry
  .drain_events()
  .map(fn(e) { { node: e.node, name: e.name, args: e.args.map(to_arg), } })
}
