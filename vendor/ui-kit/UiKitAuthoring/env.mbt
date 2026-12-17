///|
/// Component-authoring environment (Component Authoring Spec §3.8):
/// `KitEnv` (design/dark/window signals + binding policy + registry + agents)
/// delivered to descendants through the module-level `kit_env_slot`
/// `SharedSlot`, plus the `Silent` erased message type (§4 N13).
///
/// This package is a kernel package: zero `ui-host` / `ui-native` imports,
/// zero FFI (AGENTS.md invariant).

///|
/// Erased inner message type for kit-internal trees. There is deliberately
/// no public constructor: component authors cannot fabricate a `Silent`
/// value to fire `.on(event, msg)` handlers. Kit-owned nodes carry
/// `fwd=None`; the content-slot bridge (`content_slot`) carries `Some(dyn)`.
pub struct Silent {
  priv fwd : @Ui.Dyn?
}

///|
/// Implementation binding (renderer realization) of a component (§3.5).
/// The component name does not change between realizations; only this
/// binding, carried in `KitEnv`, selects how it renders.
#derive(Eq, Debug)
pub(all) enum Realization {
  Styled
  System
}

///|
/// Canonical segment name (`"Styled"` / `"System"`), used in mount keys.
pub fn Realization::name(self : Realization) -> String {
  match self {
    Styled => "Styled"
    System => "System"
  }
}

///|
/// Registration / binding validation failures. All authoring validation is
/// reported through `Result` at construction time (spec §4 error channel);
/// rendering never panics on a validated env.
#derive(Eq, Debug)
pub(all) enum RegisterError {
  DuplicateName(String)
  InvalidName(String)
  UnknownComponent(String)
  MissingImpl(String, Realization)
  NoImplsDeclared(String)
  UnknownPartKey(String)
}

///|
/// Per-component implementation-binding policy: a default realization plus
/// per-component-name overrides (§3.8). Immutable value; derive a new policy
/// with `with_override` (typically inside an app `update`, storing the
/// result in the app model).
pub struct BindingPolicy {
  priv default_realization : Realization
  priv overrides : Map[String, Realization]
}

///|
/// A binding policy with the given default realization and no overrides.
pub fn BindingPolicy::new(
  default_realization~ : Realization = Styled,
  overrides~ : Map[String, Realization] = Map([]),
) -> BindingPolicy {
  { default_realization, overrides, }
}

///|
/// The all-`Styled` policy (the P1 default).
pub fn BindingPolicy::styled() -> BindingPolicy {
  BindingPolicy::new(default_realization=Styled)
}

///|
/// The all-`System` policy.
pub fn BindingPolicy::system() -> BindingPolicy {
  BindingPolicy::new(default_realization=System)
}

///|
/// Resolve the realization for component `name`: per-name override if
/// present, otherwise the policy default.
pub fn BindingPolicy::binding_of(
  self : BindingPolicy,
  name : String,
) -> Realization {
  self.overrides.get(name).unwrap_or(self.default_realization)
}

///|
/// Return a copy of this policy with `name` bound to `realization`.
pub fn BindingPolicy::with_override(
  self : BindingPolicy,
  name : String,
  realization : Realization,
) -> BindingPolicy {
  let overrides = self.overrides.copy()
  overrides[name] = realization
  { default_realization: self.default_realization, overrides, }
}

///|
/// The kit rendering environment (§3.8). Dynamic parts are `Signal`s so a
/// skin/dark change patches descendants without remounting; `binding`,
/// `registry` and `agents` are structural and change only by deriving a new
/// `KitEnv` (stored in the application model of the providing component).
pub(all) struct KitEnv {
  skin : @Reactive.Signal[@skin.Skin]
  dark : @Reactive.Signal[Bool]
  window_active : @Reactive.Signal[Bool]
  binding : BindingPolicy
  registry : ComponentRegistry
  agents : @spec.AgentRegistry
}

///|
/// Build a `KitEnv` from plain values, allocating fresh unowned signals for
/// `skin` / `dark` / `window_active` (skin equality is by skin name, so
/// re-setting the same-named skin does not notify). These three signals are
/// the only theme source: there is no ambient/global theme (§3.7 v2).
pub fn KitEnv::new(
  skin : @skin.Skin,
  registry : ComponentRegistry,
  agents : @spec.AgentRegistry,
  dark~ : Bool = false,
  window_active~ : Bool = true,
  binding~ : BindingPolicy = BindingPolicy::styled(),
) -> KitEnv {
  {
    skin: @Reactive.Signal::new_with(skin, same=fn(a, b) { a.name == b.name }),
    dark: @Reactive.Signal::new(dark),
    window_active: @Reactive.Signal::new(window_active),
    binding,
    registry,
    agents,
  }
}

///|
/// The composed design system of the current skin (tracked read).
pub fn KitEnv::design(self : KitEnv) -> @tw.DesignSystemSpec {
  self.skin.get().design()
}

///|
/// The composed design system of the current skin (untracked read).
pub fn KitEnv::design_peek(self : KitEnv) -> @tw.DesignSystemSpec {
  self.skin.peek().design()
}

///|
/// The current skin's semantic palette for the current appearance
/// (tracked read of `skin` and `dark`).
pub fn KitEnv::palette(self : KitEnv) -> @skin.SemanticPalette {
  self.skin.get().palette_for(self.dark.get())
}

///|
/// Resolve the realization bound for component `name` in this env.
pub fn KitEnv::binding_of(self : KitEnv, name : String) -> Realization {
  self.binding.binding_of(name)
}

///|
/// Derive an env with component `name` bound to `realization`, validating
/// against the registry: the component must exist and declare that impl.
/// Returns `Err` (never panics) when the binding cannot be satisfied (§3.5
/// coverage matrix: no silent fallback at render time).
pub fn KitEnv::with_binding(
  self : KitEnv,
  name : String,
  realization : Realization,
) -> Result[KitEnv, RegisterError] {
  match self.registry.get(name) {
    Some(entry) =>
      if entry.impls.has(realization) {
        Ok({ ..self, binding: self.binding.with_override(name, realization), })
      } else {
        Err(MissingImpl(name, realization))
      }
    None => Err(UnknownComponent(name))
  }
}

///|
/// Validate this env's whole binding policy against its registry: every
/// registered component must declare the realization its binding resolves
/// to (default or override). Call at root-env construction time.
pub fn KitEnv::validate_bindings(self : KitEnv) -> Result[Unit, RegisterError] {
  for entry in self.registry.entries() {
    let name = entry.spec.js_name
    let realization = self.binding_of(name)
    if !entry.impls.has(realization) {
      return Err(MissingImpl(name, realization))
    }
  }
  Ok(())
}

///|
/// Validate every registered slot's part key against this env's current
/// design system (§3.6): each `SlotSpec.part_key` must resolve to a
/// non-empty class list (the design's own parts map, falling back to the
/// Default base table exactly as rendering does). A misspelt key fails
/// here with `UnknownPartKey("<Component>.<slot>=<key>")` instead of
/// rendering silently unstyled. Pure check; reads the design untracked.
pub fn KitEnv::validate_parts(self : KitEnv) -> Result[Unit, RegisterError] {
  let design = self.design_peek()
  for entry in self.registry.entries() {
    for slot in entry.spec.slots {
      if !slot.unstyled && @skin.part_class(design, slot.part_key).is_empty() {
        return Err(
          UnknownPartKey(
            entry.spec.js_name + "." + slot.name + "=" + slot.part_key,
          ),
        )
      }
    }
  }
  Ok(())
}

///|
/// Root-env construction check (§3.5/§3.6/§4): `validate_bindings` then
/// `validate_parts`. Call once on the root env (and on any env derived
/// with a different design or registry); all failures are `Err`, never a
/// render-time panic.
pub fn KitEnv::validate(self : KitEnv) -> Result[Unit, RegisterError] {
  match self.validate_bindings() {
    Ok(_) => self.validate_parts()
    Err(e) => Err(e)
  }
}

///|
/// Upward message type of `kit_env_slot`. The kit env is read-only for
/// descendants in P1; the variant exists so the slot type is concrete.
#derive(Eq, Debug)
pub(all) enum KitInMsg {
  Noop
}

///|
/// Physical-identity wrapper around the (possibly absent) `KitEnv` stored in
/// an application model. Custom `Eq` (physical equality of the shared cell)
/// and `Show` keep `#derive(Eq, Show)` and model codecs working on models
/// that embed the env (§3.8, v7 review).
pub struct KitEnvRef {
  priv inner : Ref[KitEnv?]
}

///|
/// Wrap `env` in a shareable reference cell.
pub fn KitEnvRef::new(env : KitEnv) -> KitEnvRef {
  { inner: Ref(Some(env)), }
}

///|
/// An empty env reference (no provider value).
pub fn KitEnvRef::empty() -> KitEnvRef {
  { inner: Ref(None), }
}

///|
/// The currently wrapped env, if any.
pub fn KitEnvRef::env(self : KitEnvRef) -> KitEnv? {
  self.inner.val
}

///|
/// Replace the wrapped env in place (same `KitEnvRef` identity).
///
/// **Must be called before mount.** After mount, mutating the wrapped env
/// is invisible to descendants: the slot's `same=physical_equal` prunes
/// propagation because the `KitEnvRef` identity did not change. To change
/// the env of a mounted tree, derive a new env instead (e.g. store a new
/// `KitEnvRef` in the provider's model via `update`, or a derived
/// `KitEnv` via `KitEnv::with_binding` wrapped in a fresh `KitEnvRef`).
pub fn KitEnvRef::set_env_before_mount(self : KitEnvRef, env : KitEnv?) -> Unit {
  self.inner.val = env
}

///|
pub impl Eq for KitEnvRef with fn equal(self : KitEnvRef, other : KitEnvRef) -> Bool {
  physical_equal(self.inner, other.inner)
}

///|
pub impl Show for KitEnvRef with fn output(self : KitEnvRef, logger) {
  match self.inner.val {
    Some(_) => logger.write_string("KitEnvRef(Some)")
    None => logger.write_string("KitEnvRef(None)")
  }
}

///|
/// The one global kit-env slot. This MUST stay a module-level `pub let`:
/// `SharedSlot::make_with` allocates a fresh id per call, so a factory
/// function would give provider and readers different ids (§3.8).
pub let kit_env_slot : @Ui.SharedSlot[KitEnvRef?, KitInMsg] = @Ui.SharedSlot::make_with(
  "ui-kit/env",
  default=None,
  same=physical_equal,
)

///|
/// Bind `kit_env_slot` to a component's `Model` projection (§3.8). Attach
/// the result via `shares=[kit_env_share(...)]` on the application root
/// component (and on any subtree that overrides the env).
///
/// `project` must return a value already stored in the model (never build a
/// fresh `KitEnv` per call): the slot's `same=physical_equal` prunes
/// unchanged values, but a fresh wrapper per update would bump
/// `shared_rev` and invalidate the whole tree's render cache.
pub fn[Model, Msg] kit_env_share(
  project : (Model) -> KitEnvRef?,
) -> @Ui.SharedBinding[Model, Msg] {
  kit_env_slot.bind(project~)
}

///|
/// Bridge an erased content subtree into a kit-internal (`Silent`) tree:
/// every message the content emits is carried as `Silent { fwd: Some(dyn) }`
/// so the static host's view can re-emit it as `HostMsg::Forward` (§4 N13).
pub fn content_slot(
  content : @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv],
) -> @Ui.ViewNode[Silent, @Ui.NoEnv] {
  content.map(fn(d) { { fwd: Some(d), } })
}

///|
/// Pack an application content subtree for a content slot: map its messages
/// through `key`, then erase the phantom `R` via
/// `@Ui.ViewNode::forget_env` (published in `opraying/ui@0.5.5`; unsafe by
/// intent — only this erasure layer may call it). Pair with
/// `content_on_emit` using the same key. Correctness across parent
/// re-renders relies on `opraying/ui` refreshing a mounted child's
/// `on_emit` during reconciliation (latest closure wins on both the Child
/// and bound paths; spec gate ⑤).
///
/// Key choice: a fresh per-call key is correct for content whose
/// components are statically defined. Components created fresh on every
/// render (e.g. `UiKitReactive` `reactive_dyn` / `reactive_scoped`) are
/// retained with their mount-time emit chain, which keeps packing with the
/// key of the render that mounted them — so such content needs a stable,
/// module-level key shared by `pack_content` and `content_on_emit`
/// across renders (see `dialog`'s `content_key`).
pub fn[Msg, R] pack_content(
  content : @Ui.ViewNode[Msg, R],
  key : @Ui.SlotKey[Msg],
) -> @Ui.ViewNode[@Ui.Dyn, @Ui.NoEnv] {
  @Ui.ViewNode::forget_env(content).map(fn(m) { key.pack(m) })
}

///|
/// Build the `on_emit` clawback for content packed with `pack_content`
/// under the same per-call `SlotKey[Msg]`: unpacks the erased host event
/// back into the application's `Msg`.
pub fn[Msg] content_on_emit(key : @Ui.SlotKey[Msg]) -> (@Ui.Dyn) -> Msg? {
  fn(dyn_msg) { key.unpack(dyn_msg) }
}
