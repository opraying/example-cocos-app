///|
/// Static entry host + component registry (Component Authoring Spec §4
/// N3/N6/N9/N11/N12). One non-generic `UiEmitComp` host is created per
/// registered component and reused for every instance; per-instance setup
/// runs once in `init` under an instance-owned `default_graph` root.
///
/// Host `Props` is erased to `@Ui.Dyn` carrying a `HostProps` box (via the
/// module-level `host_props_key` below), which is what makes the render
/// function receive the real runtime `h : ViewCtx[@Ui.Dyn]` exactly as spec'd.
/// HostModel carries fields beyond the spec's five (`latest_props`,
/// `rev_sig`, `agent_id`/`agent_registered`/`agent_target`, `latest_env`):
/// the spec fields are all present; the extras provide latest-callback
/// reads (props_eq excludes callbacks), first-view effect tracking, agent
/// unregistration (guarded by the exact `AgentTarget` this instance
/// registered, stored in `agent_target`), and re-tracking onto a swapped
/// env's Signals.

///|
/// Agent-facing behavior of one component instance, registered by the
/// component's setup (which owns the instance's internal signals) through
/// `AgentRegistrar`. The static host registers it with the env's
/// `AgentRegistry` on first view (§4 duty 4): `state` feeds the snapshot's
/// state map, `invoke` routes `act()` onto the same callback channel user
/// interaction uses (spec §3.4 single channel).
pub struct AgentHooks {
  priv state : () -> Map[String, Json]
  priv invoke : (String, Json, @spec.ActionSource) -> @spec.AgentActionResult
}

///|
/// Bundle the snapshot-state builder and the action invoker of an instance.
pub fn AgentHooks::new(
  state~ : () -> Map[String, Json],
  invoke~ : (String, Json, @spec.ActionSource) -> @spec.AgentActionResult,
) -> AgentHooks {
  { state, invoke, }
}

///|
/// Registration sink handed to a setup function: the setup calls
/// `register` once with the instance's `AgentHooks`. The registrar wraps
/// the per-instance cell the host model keeps, so hooks registered during
/// `init` are visible to the first-view agent registration.
pub struct AgentRegistrar {
  priv hooks : Ref[AgentHooks?]
}

///|
/// An empty registrar cell.
pub fn AgentRegistrar::new() -> AgentRegistrar {
  { hooks: Ref(None), }
}

///|
/// Register the instance's agent hooks (last registration wins).
pub fn AgentRegistrar::register(
  self : AgentRegistrar,
  hooks : AgentHooks,
) -> Unit {
  self.hooks.val = Some(hooks)
}

///|
/// Typed author setup: runs once per instance (inside the instance owner),
/// reads current props through `props_of`, registers agent hooks through
/// `registrar`, and returns the render function.
pub type SetupFn[Props] = (KitEnv, () -> Props, AgentRegistrar) -> (
  @Ui.ViewCtx[@Ui.Dyn],
  KitEnv,
  Props,
) -> @Ui.ViewNode[Silent, @Ui.NoEnv]

///|
/// Type-erased setup stored in registry entries. Returns the erased
/// render function plus the agent-hooks cell the setup registered into.
pub type ErasedSetupFn = (KitEnv, () -> @Ui.Dyn, AgentRegistrar) -> (
  ErasedRenderFn,
  Ref[AgentHooks?],
)

///|
/// Erased render function stored in the host model.
pub type ErasedRenderFn = (@Ui.ViewCtx[@Ui.Dyn], KitEnv, @Ui.Dyn) -> @Ui.ViewNode[
  Silent,
  @Ui.NoEnv,
]

///|
/// Props transported into a host instance: the env resolved by the thin
/// mount function plus the component's own props, packed (`@Ui.Dyn`).
pub(all) struct HostProps {
  env : KitEnv
  props_dyn : @Ui.Dyn
}

///|
/// Module-level key packing `HostProps` into the host's `@Ui.Dyn` props.
let host_props_key : @Ui.SlotKey[HostProps] = @Ui.SlotKey::new()

///|
/// Host messages: `Tick` requests a re-render (Signal effect fired);
/// `Forward(dyn)` re-emits a content-slot payload to the parent (§4 N11).
pub enum HostMsg {
  Tick
  Forward(@Ui.Dyn)
}

///|
/// Per-instance host state. `props_sig` carries the current erased props
/// with `same=` set to the component's `props_eq`; `latest_h` is the most
/// recent real `ViewCtx` (set by every `view`) used by the Signal effect
/// to re-run the render function for dependency tracking.
pub struct HostModel {
  priv tick : Int32
  priv props_sig : @Reactive.Signal[@Ui.Dyn]
  priv render_fn : ErasedRenderFn
  priv owner : @Reactive.Owner
  priv latest_h : Ref[@Ui.ViewCtx[@Ui.Dyn]?]
  priv latest_props : Ref[@Ui.Dyn]
  priv rev_sig : @Reactive.Signal[Int32]
  priv agent_id : Ref[String]
  priv agent_registered : Ref[Bool]
  priv agent_target : Ref[@spec.AgentTarget?]
  priv agent_hooks : Ref[AgentHooks?]
  priv latest_env : Ref[KitEnv]
  /// Last view output with the tick it was rendered at (P5): a parent
  /// re-render with equal props, the same env and no pending Tick reuses
  /// it instead of re-running the render.
  priv cached_view : Ref[(Int32, @Ui.ViewNode[HostMsg, @Ui.NoEnv])?]
  priv in_view_sync : Ref[Bool]
  priv suppress_rev : Ref[Int32]
  priv latest_host_dyn : Ref[@Ui.Dyn]
  priv effect_node : Ref[@Ui.ViewNode[Silent, @Ui.NoEnv]?]
}

///|
/// Declared implementations of a component, erased. System impls are
/// injected by peripheral packages later (P1 registers `Styled` only);
/// a struct (rather than `Map[Realization, _]`) keeps the two slots
/// explicit.
pub struct ImplSet {
  priv styled : ErasedSetupFn?
  priv system : ErasedSetupFn?
}

///|
/// Build an impl set from the available erased setups.
pub fn ImplSet::make(
  styled : ErasedSetupFn?,
  system : ErasedSetupFn?,
) -> ImplSet {
  { styled, system, }
}

///|
/// Whether impl `realization` is available.
pub fn ImplSet::has(self : ImplSet, realization : Realization) -> Bool {
  match realization {
    Styled => self.styled is Some(_)
    System => self.system is Some(_)
  }
}

///|
/// The erased setup for `realization`, if available.
pub fn ImplSet::get(
  self : ImplSet,
  realization : Realization,
) -> ErasedSetupFn? {
  match realization {
    Styled => self.styled
    System => self.system
  }
}

///|
/// Declared realizations, in `[Styled, System]` order.
pub fn ImplSet::declared(self : ImplSet) -> Array[Realization] {
  let out : Array[Realization] = []
  if self.styled is Some(_) {
    out.push(Styled)
  }
  if self.system is Some(_) {
    out.push(System)
  }
  out
}

///|
/// Non-generic registry entry (§4): spec + the one static host + impls.
/// `props_key` deliberately does not live here (it is not type-erased);
/// it stays in `ComponentDef` and is passed to `mount_component`.
pub(all) struct RegistryEntry {
  spec : @spec.ComponentSpec
  host : @Ui.UiEmitComp[@Ui.Dyn, HostModel, HostMsg, @Ui.Dyn, @Ui.NoEnv]
  impls : ImplSet
  bag_command : BagCommandFn?
}

///|
/// A pure component definition value (`define_component` result).
/// `define_component` has no registry side effects; `props_key` is created
/// here and stored in the def (P1: a module-level `pub let` per component
/// is codegen's job later; `Switch` already uses one shared key).
pub struct ComponentDef[Props] {
  priv spec : @spec.ComponentSpec
  priv setup_fn : SetupFn[Props]
  priv system_setup_fn : SetupFn[Props]?
  priv impls_declared : Array[Realization]
  priv props_eq : (Props, Props) -> Bool
  priv props_key : @Ui.SlotKey[Props]
  /// Reuse the last view output on equal props (only sound when the
  /// render's event handlers read the latest props at event time, as
  /// prop-bag entries do through `BagCtx`).
  priv cache_view : Bool
  priv bag_command : BagCommandFn?
}

///|
/// The component spec this def was declared with.
pub fn[Props] ComponentDef::spec(
  self : ComponentDef[Props],
) -> @spec.ComponentSpec {
  self.spec
}

///|
/// The `SlotKey[Props]` packing this component's props (used by the thin
/// mount function and by `ComponentRegistry::add` erasure).
pub fn[Props] ComponentDef::props_key(
  self : ComponentDef[Props],
) -> @Ui.SlotKey[Props] {
  self.props_key
}

///|
/// Realizations the author declared (P1: the given setup registers as the
/// `Styled` impl when `Styled` is declared).
pub fn[Props] ComponentDef::declared_impls(
  self : ComponentDef[Props],
) -> Array[Realization] {
  self.impls_declared.copy()
}

///|
/// Declare a component (spec §4): a pure value bundling spec + setup +
/// declared realizations + props equality. `props_eq` should compare
/// config fields with `==`, `Signal` fields with `physical_equal`, and
/// exclude callback fields (closures cannot derive `Eq`); the default is
/// "never equal" (re-render on every props push). That default is a safe
/// fallback for hand-written pilots only: production components must have
/// codegen supply a real `props_eq` (config `Eq`, `Signal` fields
/// `physical_equal`, callbacks excluded) — a never-equal `props_eq` in a
/// shipped component re-renders the host on every parent push.
pub fn[Props] define_component(
  spec : @spec.ComponentSpec,
  setup : SetupFn[Props],
  impls~ : Array[Realization] = [Styled],
  props_eq~ : (Props, Props) -> Bool = fn(_, _) { false },
  system_setup? : SetupFn[Props],
  cache_view~ : Bool = false,
) -> ComponentDef[Props] {
  {
    spec,
    setup_fn: setup,
    system_setup_fn: system_setup,
    impls_declared: impls.copy(),
    props_eq,
    props_key: @Ui.SlotKey::new(),
    cache_view,
    bag_command: None,
  }
}

///|
/// Declare a component with a caller-supplied `props_key` (module-level
/// `pub let` per component, the codegen shape). The thin mount function
/// must pack props with this same key. The `props_eq` default is
/// "never equal" (see `define_component`): production components must
/// have codegen supply a real `props_eq`.
pub fn[Props] define_component_with_key(
  spec : @spec.ComponentSpec,
  setup : SetupFn[Props],
  props_key : @Ui.SlotKey[Props],
  impls~ : Array[Realization] = [Styled],
  props_eq~ : (Props, Props) -> Bool = fn(_, _) { false },
  system_setup? : SetupFn[Props],
  cache_view~ : Bool = false,
) -> ComponentDef[Props] {
  {
    spec,
    setup_fn: setup,
    system_setup_fn: system_setup,
    impls_declared: impls.copy(),
    props_eq,
    props_key,
    cache_view,
    bag_command: None,
  }
}

///|
/// Erase a typed setup into the registry's `ErasedSetupFn`, unpacking
/// props @Ui.Dyns through `props_key` on both entry routes.
fn[Props] erase_setup(
  setup : SetupFn[Props],
  props_key : @Ui.SlotKey[Props],
) -> ErasedSetupFn {
  fn(env, props_of_dyn, registrar) {
    let props_of = fn() -> Props {
      match props_key.unpack(props_of_dyn()) {
        Some(p) => p
        None =>
          abort("UiKitAuthoring: props unpack failed (props_key mismatch)")
      }
    }
    let render = setup(env, props_of, registrar)
    let erased = fn(h, env2, props_dyn) {
      match props_key.unpack(props_dyn) {
        Some(p) => render(h, env2, p)
        None =>
          abort("UiKitAuthoring: props unpack failed (props_key mismatch)")
      }
    }
    (erased, registrar.hooks)
  }
}

///|
/// Length of the `|<Realization>` needle starting at `i` in `chars`, or
/// 0 when there is none. A needle counts only as a segment suffix:
/// optionally `#<digits>`, optionally the closing `]`, then `/` or end
/// of input. So `Switch[|Styled]`, `Switch[|Styled#2]` and
/// `Switch[my-key|Styled]` match, while a user key merely containing
/// `|Styled` earlier (`Switch[|Styled-x]`, `Switch[a|Styled|b]`) does
/// not.
fn realization_suffix_len_at(chars : Array[Char], i : Int32) -> Int32 {
  for name in ["Styled", "System"] {
    let needle = ("|" + name).to_array()
    if i + needle.length() > chars.length() {
      continue
    }
    let mut matches = true
    for j in 0..<needle.length() {
      if chars[i + j] != needle[j] {
        matches = false
        break
      }
    }
    if !matches {
      continue
    }
    let mut k = i + needle.length()
    let mut ok = true
    if k < chars.length() && chars[k] == '#' {
      k += 1
      let digit_start = k
      while k < chars.length() && chars[k] >= '0' && chars[k] <= '9' {
        k += 1
      }
      if k == digit_start {
        ok = false
      }
    }
    if ok && k < chars.length() && chars[k] == ']' {
      k += 1
    }
    if ok && (k == chars.length() || chars[k] == '/') {
      return needle.length()
    }
  }
  0
}

///|
/// Whether the path segment starting at `start` in `chars` names a
/// component registered in `registry`. The segment name is the text
/// from `start` up to the first `[` (every component segment is
/// `Name[key]`) or `/` (a bracket-less segment such as the `root`
/// prefix), so a user key containing `[` cannot fake a name: only the
/// part before the first `[` is compared.
fn segment_is_registered(
  chars : Array[Char],
  start : Int32,
  registry : ComponentRegistry,
) -> Bool {
  let sb = StringBuilder()
  let mut j = start
  while j < chars.length() && chars[j] != '[' && chars[j] != '/' {
    sb.write_char(chars[j])
    j += 1
  }
  registry.contains(sb.to_string())
}

///|
/// Remove the exact `|Styled` / `|System` mount-key suffix from every
/// `/`-separated path segment whose component name is registered in
/// `registry`, so ancestor and descendant ids stay
/// hierarchy-consistent across binding switches:
/// `…/Dialog[|Styled]/Switch[|Styled]` → `…/Dialog[]/Switch[]`
/// (`Dialog` is a registered host, so its segment strips too).
/// Segments belonging to components that are NOT in the registry are
/// copied untouched — only this package's `mount_component` appends
/// `|<Realization>` to a mount key, and only for registered hosts.
/// That gating is what keeps a non-kit wrapper whose user key merely
/// ENDS with the literal text `|System` (e.g. `Wrap[x|System]`)
/// distinct from a sibling `Wrap[x]` (I4): stripping every segment
/// would collapse both to `Wrap[x]` and one agent registration would
/// overwrite the other. A positional `#n` suffix reconciliation
/// appends to a duplicate sibling's effective key is preserved
/// (`Switch[|Styled#2]` → `Switch[#2]`), as is any explicit user key
/// preceding the realization (`Switch[my-key|Styled]` →
/// `Switch[my-key]`); the `#<digits>` boundary conditions live in
/// `realization_suffix_len_at`.
fn strip_registered_segment_realizations(
  input : String,
  registry : ComponentRegistry,
) -> String {
  let chars = input.to_array()
  let sb = StringBuilder()
  let mut i = 0
  // The current segment is "registered" when its component name (the
  // text before `[`) is in the registry; recomputed at each `/`
  // boundary that is outside a `[...]` key (a user key containing `/`
  // must not start a phantom segment).
  let mut seg_registered = segment_is_registered(chars, 0, registry)
  let mut in_key = false
  while i < chars.length() {
    let c = chars[i]
    if c == '[' {
      in_key = true
      sb.write_char(c)
      i += 1
    } else if c == ']' {
      in_key = false
      sb.write_char(c)
      i += 1
    } else if c == '/' && !in_key {
      sb.write_char(c)
      i += 1
      seg_registered = segment_is_registered(chars, i, registry)
    } else {
      let skip = if seg_registered {
        realization_suffix_len_at(chars, i)
      } else {
        0
      }
      if skip > 0 {
        i += skip
      } else {
        sb.write_char(c)
        i += 1
      }
    }
  }
  sb.to_string()
}

///|
/// Derive the agent instance id from the host's instance path (`h.id("")`),
/// dropping the trailing `-` separator and — from every segment whose
/// component is registered in `registry` — the `|<Realization>`
/// mount-key suffix this package inserted (so the id is stable across
/// binding switches, §4 duty 4, and a nested component's id matches
/// its parent's shape: `…/Dialog[]/Switch[]`). Segments of
/// non-registered components keep their user keys verbatim, including
/// a trailing `|Styled`/`|System`-looking suffix (I4).
/// The `#n` positional suffix reconciliation appends to duplicate
/// unkeyed siblings is preserved: two unkeyed `Switch`es derive
/// `…/Switch[]` and `…/Switch[#2]`, never the same id.
///
/// Membership is checked against the registry of the env the instance
/// registers under (its own env at first view). An ancestor host whose
/// component name is missing from that registry — possible only when a
/// subtree overrides the env with a registry that does not register the
/// ancestor's component — keeps its `|<Realization>` segment, so ids
/// under such an override are shaped differently from ids outside it.
/// The builtin registries register every builtin component, so this does
/// not arise with them.
fn derive_agent_id(
  h : @Ui.ViewCtx[@Ui.Dyn],
  registry : ComponentRegistry,
) -> String {
  let raw = h.id("")
  let chars = raw.to_array()
  let mut end = chars.length()
  if end > 0 && chars[end - 1] == '-' {
    end -= 1
  }
  let sb = StringBuilder()
  for i in 0..<end {
    sb.write_char(chars[i])
  }
  strip_registered_segment_realizations(sb.to_string(), registry)
}

///|
/// Whether `new_env` differs physically from `old_env` in any way the
/// host's Signal effect or agent registration cares about: the `design` /
/// `dark` / `window_active` Signals (render reads them), the agents
/// registry (registration target), or the component registry. Field-wise
/// `physical_equal` is used (not whole-struct identity) so a derived env
/// that only swaps one Signal is detected, while re-reading the same env
/// through the slot is not a change. A binding-policy change needs no
/// detection here: it changes the mount key's realization segment and
/// remounts the instance (§3.5).
fn kit_env_changed(old_env : KitEnv, new_env : KitEnv) -> Bool {
  !physical_equal(old_env.skin, new_env.skin) ||
  !physical_equal(old_env.dark, new_env.dark) ||
  !physical_equal(old_env.window_active, new_env.window_active) ||
  !physical_equal(old_env.agents, new_env.agents) ||
  !physical_equal(old_env.registry, new_env.registry)
}

///|
/// Build the `AgentTarget` registered for one host instance: `state` feeds
/// the snapshot state map, `invoke` delegates to the instance's registered
/// hooks after validating the action name against the spec (the host
/// validates; the setup owns behavior).
fn make_agent_target(
  spec : @spec.ComponentSpec,
  agent_id : String,
  hooks_ref : Ref[AgentHooks?],
) -> @spec.AgentTarget {
  @spec.AgentTarget::new(
    snapshot=fn() {
      let state = match hooks_ref.val {
        Some(hooks) => (hooks.state)()
        None => Map([])
      }
      {
        id: agent_id,
        component: spec.js_name,
        role: spec.meta.role,
        label: "",
        disabled: match state.get("disabled") {
          Some(true) => true
          _ => false
        },
        state,
        actions: spec.action_names(),
      }
    },
    invoke=fn(action, payload, source) {
      if spec.action_spec(action) is None {
        @spec.AgentActionResult::InvalidAction(
          "unknown action " + action + " for " + spec.js_name,
        )
      } else {
        match hooks_ref.val {
          Some(hooks) => (hooks.invoke)(action, payload, source)
          None =>
            @spec.AgentActionResult::InvalidAction(
              spec.js_name + " registers no agent hooks for action " + action,
            )
        }
      }
    },
  )
}

///|
/// Create the one static host component for a def. Called once per
/// `ComponentRegistry::add`; every instance of the component mounts this
/// same host value. Each call allocates a fresh `UiEmitComp` (fresh
/// props slot), which — together with the explicit
/// `remount_on_props_mismatch=true` opt-in below (`opraying/ui@0.5.7`) —
/// lets the reconciler detect a fresh-registry host reconciled under
/// the same name+key: the old instance cannot unpack props packed by
/// the new host, so the reconciler disposes it and remounts (see
/// `mount_component`). The opt-in is required in 0.5.7: without it the
/// default retains the stale instance and silently drops the new props.
fn[Props] make_host(
  spec : @spec.ComponentSpec,
  impls : ImplSet,
  props_key : @Ui.SlotKey[Props],
  props_eq : (Props, Props) -> Bool,
  cache_view : Bool,
) -> @Ui.UiEmitComp[@Ui.Dyn, HostModel, HostMsg, @Ui.Dyn, @Ui.NoEnv] {
  let erased_eq = fn(a : @Ui.Dyn, b : @Ui.Dyn) -> Bool {
    match (props_key.unpack(a), props_key.unpack(b)) {
      (Some(x), Some(y)) => props_eq(x, y)
      _ => false
    }
  }
  let host_spec = spec
  let host_impls = impls
  let host = @Ui.UiEmitComp::make(
    spec.js_name,
    remount_on_props_mismatch=true,
    init=fn(ctx) {
      let hp = match host_props_key.unpack(ctx.props()) {
        Some(v) => v
        None => abort("UiKitAuthoring: HostProps unpack failed in host init")
      }
      let env = hp.env
      let realization = env.binding_of(host_spec.js_name)
      let setup_erased = match host_impls.get(realization) {
        Some(s) => s
        None =>
          abort(
            "UiKitAuthoring: no " +
            realization.name() +
            " impl for " +
            host_spec.js_name +
            " (validate the KitEnv binding at construction)",
          )
      }
      let latest_props : Ref[@Ui.Dyn] = Ref(hp.props_dyn)
      let props_sig_cell : Ref[@Reactive.Signal[@Ui.Dyn]?] = Ref(None)
      let rev_sig_cell : Ref[@Reactive.Signal[Int32]?] = Ref(None)
      let graph = @Reactive.Graph::default_graph()
      let (owner, setup_result) = graph.root(fn() {
        props_sig_cell.val = Some(
          graph.signal_with(hp.props_dyn, same=erased_eq),
        )
        rev_sig_cell.val = Some(graph.signal(0))
        let (render, hooks_ref) = setup_erased(
          env,
          fn() { latest_props.val },
          AgentRegistrar::new(),
        )
        (render, hooks_ref)
      })
      let (render_fn, agent_hooks) = setup_result
      let model : HostModel = {
        tick: 0,
        props_sig: props_sig_cell.val.unwrap(),
        render_fn,
        owner,
        latest_h: Ref(None),
        latest_props,
        rev_sig: rev_sig_cell.val.unwrap(),
        agent_id: Ref(""),
        agent_registered: Ref(false),
        agent_target: Ref(None),
        agent_hooks,
        latest_env: Ref(env),
        cached_view: Ref(None),
        in_view_sync: Ref(false),
        suppress_rev: Ref(-1),
        latest_host_dyn: Ref(hp.props_dyn),
        effect_node: Ref(None),
      }
      ctx.set(model)
    },
    update=fn(ctx, msg) {
      match msg {
        Tick => {
          let m = ctx.model()
          ctx.set({ ..m, tick: m.tick + 1, })
        }
        Forward(d) => ctx.emit(d)
      }
    },
    subscriptions=fn(model, _props_dyn) {
      // The effect and its cleanup must read the CURRENT env from the
      // model cell, never a value captured from the props at subscription
      // creation time: reconciliation keeps this subscription by key
      // across prop updates, so a captured env would keep tracking (and
      // unregistering from) the first env forever after an env swap.
      // `view` keeps `latest_env` current and bumps `rev_sig` on a
      // physical env change, which re-runs this effect and re-tracks
      // dependencies against the new env's Signals.
      [
        @Ui.SubItem::make_sync("kit-host-effect", fn(emit) {
          let effect_owner = @Reactive.create_effect(fn() {
            ignore(model.props_sig.get())
            let r = model.rev_sig.get()
            match model.latest_h.val {
              Some(h) => {
                let env = model.latest_env.val
                let rendered = (model.render_fn)(h, env, model.latest_props.val)
                model.effect_node.val = Some(rendered)
                let suppressed = model.in_view_sync.val ||
                  r == model.suppress_rev.val
                if r == model.suppress_rev.val {
                  model.suppress_rev.val = -1
                }
                if !suppressed {
                  @Reactive.Graph::default_graph().unowned(fn() {
                    emit(HostMsg::Tick)
                  })
                }
              }
              None => ()
            }
          })
          fn() {
            effect_owner.dispose()
            if model.agent_registered.val {
              // Guarded by the exact target this instance registered:
              // a stale instance's cleanup must not delete a newer
              // instance's registration under the same id.
              match model.agent_target.val {
                Some(t) =>
                  model.latest_env.val.agents.unregister_if(
                    model.agent_id.val,
                    t,
                  )
                None =>
                  model.latest_env.val.agents.unregister(model.agent_id.val)
              }
              model.agent_registered.val = false
            }
            model.owner.dispose()
          }
        }),
      ]
    },
    view=fn(h, model) {
      let first_view = model.latest_h.val is None
      let hp = match host_props_key.unpack(h.props()) {
        Some(v) => v
        None => abort("UiKitAuthoring: HostProps unpack failed in view")
      }
      let old_env = model.latest_env.val
      let env_changed = kit_env_changed(old_env, hp.env)
      let agents_changed = !physical_equal(old_env.agents, hp.env.agents)
      let props_same = cache_view &&
        erased_eq(model.latest_props.val, hp.props_dyn)
      let same_host_dyn = physical_equal(model.latest_host_dyn.val, h.props())
      model.latest_h.val = Some(h)
      model.latest_env.val = hp.env
      model.latest_host_dyn.val = h.props()
      // Always keep the latest props: callbacks are excluded from props_eq
      // and must be the newest ones (N7).
      model.latest_props.val = hp.props_dyn
      if !first_view && !env_changed && (props_same || same_host_dyn) {
        if props_same {
          match model.cached_view.val {
            Some((t, node)) if t == model.tick => return node
            _ => ()
          }
        }
        let node = match model.effect_node.val {
          Some(n) => {
            model.effect_node.val = None
            n
          }
          None => (model.render_fn)(h, hp.env, model.latest_props.val)
        }
        let mapped = node.map(fn(s : Silent) -> HostMsg {
          match s.fwd {
            Some(d) => Forward(d)
            None => Tick
          }
        })
        model.cached_view.val = Some((model.tick, mapped))
        return mapped
      }
      if first_view {
        let agent_id = derive_agent_id(h, hp.env.registry)
        let target = make_agent_target(host_spec, agent_id, model.agent_hooks)
        model.agent_id.val = agent_id
        model.agent_target.val = Some(target)
        model.agent_registered.val = true
        hp.env.agents.register(agent_id, target)
      } else if env_changed && model.agent_registered.val && agents_changed {
        // Route through unregister_if with the exact recorded target
        // (re-registering that same target in the new registry), so
        // migration cannot delete a newer registration under this id.
        match model.agent_target.val {
          Some(t) => {
            old_env.agents.unregister_if(model.agent_id.val, t)
            hp.env.agents.register(model.agent_id.val, t)
          }
          None => {
            let t = make_agent_target(
              host_spec,
              model.agent_id.val,
              model.agent_hooks,
            )
            model.agent_target.val = Some(t)
            old_env.agents.unregister(model.agent_id.val)
            hp.env.agents.register(model.agent_id.val, t)
          }
        }
      }
      let next_rev = model.rev_sig.peek() + 1
      model.effect_node.val = None
      model.suppress_rev.val = next_rev
      model.in_view_sync.val = true
      @Reactive.batch(fn() {
        ignore(model.props_sig.set(hp.props_dyn))
        ignore(model.rev_sig.set(next_rev))
      })
      model.in_view_sync.val = false
      let node = match model.effect_node.val {
        Some(n) => {
          model.effect_node.val = None
          n
        }
        None => (model.render_fn)(h, hp.env, model.latest_props.val)
      }
      let mapped = node.map(fn(s : Silent) -> HostMsg {
        match s.fwd {
          Some(d) => Forward(d)
          None => Tick
        }
      })
      model.cached_view.val = Some((model.tick, mapped))
      mapped
    },
  )
  host
}

///|
fn is_pascal_ident(s : StringView) -> Bool {
  if s.length() == 0 || !(s[0] >= 'A' && s[0] <= 'Z') {
    return false
  }
  for c in s {
    if !((c >= 'A' && c <= 'Z') ||
      (c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9')) {
      return false
    }
  }
  true
}

///|
fn is_namespace_ident(s : StringView) -> Bool {
  if s.length() == 0 || !(s[0] >= 'a' && s[0] <= 'z') {
    return false
  }
  for c in s {
    if !((c >= 'a' && c <= 'z') ||
      (c >= '0' && c <= '9') ||
      c == '-' ||
      c == '_') {
      return false
    }
  }
  true
}

///|
/// Split a component name into `(namespace, local PascalCase name)`;
/// built-in bare names have namespace `""`.
fn split_component_name(name : String) -> (String, String) {
  match name.find(":") {
    Some(i) =>
      (
        name.clamped_view(end=i).to_owned(),
        name.clamped_view(start=i + 1).to_owned(),
      )
    None => ("", name)
  }
}

///|
/// Naming rules (§3.5 rule 4). Bare PascalCase names are reserved for the
/// built-in catalog (`@UiKitSpec.find_component_spec`); every other
/// component must be namespaced `<ns>:<Name>` (`ns` lowercase
/// `[a-z][a-z0-9_-]*`, `Name` PascalCase). `kit:` is rejected: it is the
/// retired wire prefix, not a namespace (§3.5 rule 1).
pub fn validate_component_name(name : String) -> Result[Unit, RegisterError] {
  let (ns, base) = split_component_name(name)
  if !is_pascal_ident(base) {
    return Err(InvalidName(name))
  }
  if ns.is_empty() {
    if @spec.find_component_spec(base) is None {
      return Err(InvalidName(name))
    }
  } else if ns == "kit" || ns == "ui" || !is_namespace_ident(ns) {
    return Err(InvalidName(name))
  }
  Ok(())
}

///|
/// The MoonBit thin-function name of component `name` (§3.5 naming map):
/// `(namespace, snake_case(local))`, e.g. `"DatePicker"` -> `("",
/// "date_picker")`, `"acme:CounterCard"` -> `("acme", "counter_card")`.
/// The function lives in the namespace owner's package; the registry
/// guarantees the map is injective per namespace (`add` rejects a second
/// name mapping to the same function).
pub fn component_fn_name(name : String) -> (String, String) {
  let (ns, base) = split_component_name(name)
  (ns, @spec.to_snake_case(base))
}

///|
/// Instance-level component registry (§5.1): an explicit value created by
/// the application and carried inside `KitEnv` — never a global.
pub struct ComponentRegistry {
  priv entries : Map[String, RegistryEntry]
  priv order : Array[String]
  priv fn_names : Map[String, Bool]
}

///|
/// An empty registry.
pub fn ComponentRegistry::new() -> ComponentRegistry {
  { entries: Map([]), order: [], fn_names: Map([]), }
}

///|
/// Register `def`: validates (non-empty unique bare name, declared impls,
/// slot part keys declared) and creates the component's one static host.
/// The given setup is registered as the `Styled` impl when `Styled` is
/// among the declared impls; `system_setup` (when supplied and `System`
/// is declared) registers as the `System` impl. A declared-but-unavailable
/// realization fails later at `KitEnv` binding validation, as spec'd.
pub fn[Props] ComponentRegistry::add(
  self : ComponentRegistry,
  def : ComponentDef[Props],
) -> Result[Unit, RegisterError] {
  let name = def.spec.js_name
  if validate_component_name(name) is Err(e) {
    return Err(e)
  }
  if self.entries.contains(name) {
    return Err(DuplicateName(name))
  }
  let (ns, fn_name) = component_fn_name(name)
  let fn_key = ns + "\u{0000}" + fn_name
  if self.fn_names.contains(fn_key) {
    return Err(DuplicateName(name + " (function name " + fn_name + ")"))
  }
  if def.impls_declared.is_empty() {
    return Err(NoImplsDeclared(name))
  }
  for slot in def.spec.slots {
    if !slot.unstyled && slot.part_key.is_empty() {
      return Err(UnknownPartKey(slot.name))
    }
  }
  let impls = ImplSet::make(
    if def.impls_declared.contains(Styled) {
      Some(erase_setup(def.setup_fn, def.props_key))
    } else {
      None
    },
    match def.system_setup_fn {
      Some(setup) if def.impls_declared.contains(System) =>
        Some(erase_setup(setup, def.props_key))
      _ => None
    },
  )
  let host = make_host(
    def.spec,
    impls,
    def.props_key,
    def.props_eq,
    def.cache_view,
  )
  self.entries[name] = {
    spec: def.spec,
    host,
    impls,
    bag_command: def.bag_command,
  }
  self.order.push(name)
  self.fn_names[fn_key] = true
  Ok(())
}

///|
/// Mount the registered entry `name` from the `KitEnv` read off `h`, or a
/// diagnostic node naming what is missing (no env provider, empty provider,
/// component not registered). Shared by the built-in thin functions.
fn[PProps, Props, Msg, R] mount_builtin(
  h : @Ui.ViewCtx[PProps],
  name : String,
  props_key : @Ui.SlotKey[Props],
  props : Props,
  key? : String,
  on_emit? : (@Ui.Dyn) -> Msg?,
) -> @Ui.ViewNode[Msg, R] {
  let cannot_render = name + " cannot render"
  match h.read_shared(kit_env_slot) {
    Some(env_ref) =>
      match env_ref.env() {
        Some(env) =>
          match env.registry.get(name) {
            Some(entry) =>
              mount_component(h, entry, props_key, props, key?, on_emit?)
            None =>
              diagnostic_node(
                h,
                "UiKitAuthoring: " +
                name +
                " not registered in KitEnv.registry; " +
                cannot_render,
              )
          }
        None =>
          diagnostic_node(
            h,
            "UiKitAuthoring: KitEnv provider present but empty; " +
            cannot_render,
          )
      }
    None =>
      match default_kit_env().registry.get(name) {
        Some(entry) =>
          mount_component(h, entry, props_key, props, key?, on_emit?)
        None =>
          diagnostic_node(
            h,
            "UiKitAuthoring: " +
            name +
            " not in the default registry; " +
            cannot_render,
          )
      }
  }
}

///|
/// Reverse naming map: the registered component whose thin function is
/// `fn_name` in namespace `ns` (`""` for built-ins).
pub fn ComponentRegistry::find_by_fn_name(
  self : ComponentRegistry,
  fn_name : String,
  ns~ : String = "",
) -> RegistryEntry? {
  for name in self.order {
    if component_fn_name(name) == (ns, fn_name) {
      return self.entries.get(name)
    }
  }
  None
}

///|
/// Look up a registered entry by bare component name.
pub fn ComponentRegistry::get(
  self : ComponentRegistry,
  name : String,
) -> RegistryEntry? {
  self.entries.get(name)
}

///|
/// Whether a component with this bare name is registered.
pub fn ComponentRegistry::contains(
  self : ComponentRegistry,
  name : String,
) -> Bool {
  self.entries.contains(name)
}

///|
/// All entries, in registration order.
pub fn ComponentRegistry::entries(
  self : ComponentRegistry,
) -> Array[RegistryEntry] {
  let out : Array[RegistryEntry] = []
  for name in self.order {
    match self.entries.get(name) {
      Some(e) => out.push(e)
      None => ()
    }
  }
  out
}

///|
/// All registered specs, in registration order.
pub fn ComponentRegistry::specs(
  self : ComponentRegistry,
) -> Array[@spec.ComponentSpec] {
  self.entries().map(fn(e) { e.spec })
}

///|
/// Registered bare component names, in registration order.
pub fn ComponentRegistry::names(self : ComponentRegistry) -> Array[String] {
  self.order.copy()
}

///|
/// Visible diagnostic node for a mount that cannot proceed (missing
/// `KitEnv` provider, or a binding with no declared impl). This is the
/// only rendering-time fallback branch in the spec (§3.8).
fn[PProps, Msg, R] diagnostic_node(
  h : @Ui.ViewCtx[PProps],
  message : String,
) -> @Ui.ViewNode[Msg, R] {
  let _ = h
  let b : @Ui.ViewBuilder[Msg, R] = slot_el(
    "ui:label",
    "kit-diagnostic",
    "",
    role="alert",
  ).attr("data-kit-diagnostic", "true")
  b.text_child(message)
}

///|
/// Thin mount function (§4): reads the `KitEnv` from `h`, selects the
/// realization by binding policy, and mounts the entry's static host via
/// `child_on(...).relax()` so any application `Msg`/`R` works. The mount
/// key is exactly `"<key>|<Realization>"`; switching the binding therefore
/// remounts (instance state is lost — spec §3.5). Mounting through a
/// different registry's entry needs no key segment: that entry's host is a
/// distinct `UiEmitComp` value with a fresh props slot, so props packed by
/// the new host cannot unpack in the old instance, and — because the
/// host opts in with `remount_on_props_mismatch=true`
/// (`opraying/ui@0.5.7`, per-component opt-in; the default retains the
/// instance) — the reconciler disposes the stale instance and remounts
/// fresh on both the `Child` and bound paths instead of silently
/// dropping prop updates. (The inner
/// `HostProps`/`props_key` unpacks are module-level shared and would
/// succeed across registries — the remount trigger is the outer
/// per-host props slot, verified by the fresh-registry test.)
/// Without a content slot, emitted host events are dropped
/// (`on_emit` defaults to `fn(_) { None }`); content components pass
/// `content_on_emit(key)` for the same per-call key used to pack content.
/// Relies on `opraying/ui@0.5.7` refreshing `on_emit` on update (latest
/// wins) — see `pack_content`.
///
/// Codegen/internal use: generated thin mount functions are the intended
/// callers. `props_key` and `entry` must come from the same
/// `ComponentDef` (the key the def was registered with and the registry
/// entry created from that def); mixing them makes props unpack fail and
/// the host `init` aborts.
pub fn[PProps, Props, Msg, R] mount_component(
  h : @Ui.ViewCtx[PProps],
  entry : RegistryEntry,
  props_key : @Ui.SlotKey[Props],
  props : Props,
  key? : String,
  on_emit? : (@Ui.Dyn) -> Msg?,
) -> @Ui.ViewNode[Msg, R] {
  let env = match h.read_shared(kit_env_slot) {
    Some(env_ref) =>
      match env_ref.env() {
        Some(env) => env
        None =>
          return diagnostic_node(
            h,
            "UiKitAuthoring: KitEnv provider present but empty; " +
            entry.spec.js_name +
            " cannot render",
          )
      }
    // No provider: the slot default is the Default base env (§3.7 v2),
    // so an unprovided tree still renders styled.
    None => default_kit_env()
  }
  let name = entry.spec.js_name
  let realization = env.binding_of(name)
  if !entry.impls.has(realization) {
    diagnostic_node(
      h,
      "UiKitAuthoring: no " + realization.name() + " impl for " + name,
    )
  } else {
    let mount_key = key.unwrap_or("") + "|" + realization.name()
    let emit_fn = on_emit.unwrap_or(fn(_) { None })
    h
    .child_on(
      entry.host,
      host_props_key.pack({ env, props_dyn: props_key.pack(props), }),
      on_emit=emit_fn,
      key=mount_key,
    )
    .relax()
  }
}
