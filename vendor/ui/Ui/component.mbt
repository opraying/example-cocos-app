/// - **Overlay**: higher-order — Fractal Elm-Architecture components (`UiComp`, `UiEmitComp`, `UpdateStep`, `EmitStep`) and the host-agnostic `RuntimeHost` / `MountedTree` engine.

///|
/// Initialization context passed to `UiComp`'s `init` callback.
pub struct InitCtx[Props, Model, Msg, R] {
  priv props_val : Props
  priv phantom_m : Model?
  priv phantom_msg : Msg?
  priv phantom_r : R?
}

///|
/// Read the initial props inside `init`.
pub fn[Props, Model, Msg, R] InitCtx::props(
  self : InitCtx[Props, Model, Msg, R],
) -> Props {
  let _ = self.phantom_m
  let _ = self.phantom_msg
  let _ = self.phantom_r
  self.props_val
}

///|
/// Produce an initial `UpdateStep` carrying `model`.
pub fn[Props, Model, Msg, R] InitCtx::set(
  self : InitCtx[Props, Model, Msg, R],
  model : Model,
) -> UpdateStep[Model, Msg, R] {
  ignore(self)
  { model: Some(model), cmds: [], phantom: None, }
}

///|
/// Update context passed to `UiComp`'s `update` callback.
pub struct UpdateCtx[Props, Model, Msg, R] {
  priv props_val : Props
  priv model_val : Model
  priv queries_map : Map[String, Dyn]
  priv phantom_msg : Msg?
  priv phantom_r : R?
}

///|
/// Read the current `Model` inside `update`.
pub fn[Props, Model, Msg, R] UpdateCtx::model(
  self : UpdateCtx[Props, Model, Msg, R],
) -> Model {
  let _ = self.phantom_msg
  let _ = self.phantom_r
  self.model_val
}

///|
/// Read the current `Props` inside `update`.
pub fn[Props, Model, Msg, R] UpdateCtx::props(
  self : UpdateCtx[Props, Model, Msg, R],
) -> Props {
  self.props_val
}

///|
/// Read a declarative `QuerySlot`'s current `AsyncResult[A, E]` inside `update`.
pub fn[Props, Model, Msg, R, A, E] UpdateCtx::query_result(
  self : UpdateCtx[Props, Model, Msg, R],
  slot : QuerySlot[Props, Model, A, E],
) -> AsyncResult[A, E] {
  match self.queries_map.get(slot.slot_name) {
    Some(d) =>
      match slot.result_slot.unpack(d) {
        Some(r) => r
        None => AsyncResult::initial()
      }
    None => AsyncResult::initial()
  }
}

///|
/// Transition to a new `Model` without issuing any Commands.
pub fn[Props, Model, Msg, R] UpdateCtx::set(
  self : UpdateCtx[Props, Model, Msg, R],
  model : Model,
) -> UpdateStep[Model, Msg, R] {
  ignore(self)
  { model: Some(model), cmds: [], phantom: None, }
}

///|
/// Keep the current `Model` unchanged and schedule one or more Commands.
pub fn[Props, Model, Msg, R] UpdateCtx::run(
  self : UpdateCtx[Props, Model, Msg, R],
  commands : ArrayView[IssuedCmd[Msg, R]],
) -> UpdateStep[Model, Msg, R] {
  let cmds : Array[IssuedCmd[Msg, R]] = Array(capacity=commands.length())
  for c in commands {
    cmds.push(c)
  }
  { model: Some(self.model_val), cmds, phantom: None, }
}

///|
/// Keep the current `Model` unchanged and schedule a single Command.
pub fn[Props, Model, Msg, R] UpdateCtx::run_one(
  self : UpdateCtx[Props, Model, Msg, R],
  command : IssuedCmd[Msg, R],
) -> UpdateStep[Model, Msg, R] {
  { model: Some(self.model_val), cmds: [command], phantom: None, }
}

///|
/// Immutable state transition result returned by `UiComp` `init` or `update`.
pub struct UpdateStep[Model, Msg, R] {
  priv model : Model?
  priv cmds : Array[IssuedCmd[Msg, R]]
  priv phantom : R?
}

///|
/// Replace the `Model` on an existing `UpdateStep`.
pub fn[Model, Msg, R] UpdateStep::set(
  self : UpdateStep[Model, Msg, R],
  model : Model,
) -> UpdateStep[Model, Msg, R] {
  { model: Some(model), cmds: self.cmds, phantom: self.phantom, }
}

///|
/// Attach one or more `IssuedCmd`s to run after this transition commits.
pub fn[Model, Msg, R] UpdateStep::run(
  self : UpdateStep[Model, Msg, R],
  commands : ArrayView[IssuedCmd[Msg, R]],
) -> UpdateStep[Model, Msg, R] {
  let cmds = self.cmds.copy()
  for c in commands {
    cmds.push(c)
  }
  { model: self.model, cmds, phantom: self.phantom, }
}

///|
/// Attach a single `IssuedCmd` to this transition step.
pub fn[Model, Msg, R] UpdateStep::run_one(
  self : UpdateStep[Model, Msg, R],
  command : IssuedCmd[Msg, R],
) -> UpdateStep[Model, Msg, R] {
  let cmds = self.cmds.copy()
  cmds.push(command)
  { model: self.model, cmds, phantom: self.phantom, }
}

///|
/// Initialization context passed to an event-emitting `UiEmitComp`.
pub struct EmitInitCtx[Props, Model, Msg, Ev, R] {
  priv props_val : Props
  priv phantom_m : Model?
  priv phantom_msg : Msg?
  priv phantom_ev : Ev?
  priv phantom_r : R?
}

///|
/// Read initial props inside `UiEmitComp`'s `init`.
pub fn[Props, Model, Msg, Ev, R] EmitInitCtx::props(
  self : EmitInitCtx[Props, Model, Msg, Ev, R],
) -> Props {
  let _ = self.phantom_m
  let _ = self.phantom_msg
  let _ = self.phantom_ev
  let _ = self.phantom_r
  self.props_val
}

///|
/// Produce an initial `EmitStep` carrying `model`.
pub fn[Props, Model, Msg, Ev, R] EmitInitCtx::set(
  self : EmitInitCtx[Props, Model, Msg, Ev, R],
  model : Model,
) -> EmitStep[Model, Msg, Ev, R] {
  ignore(self)
  { model: Some(model), cmds: [], events: [], phantom: None, }
}

///|
/// Update context passed to an event-emitting `UiEmitComp`.
pub struct EmitUpdateCtx[Props, Model, Msg, Ev, R] {
  priv props_val : Props
  priv model_val : Model
  priv queries_map : Map[String, Dyn]
  priv phantom_msg : Msg?
  priv phantom_ev : Ev?
  priv phantom_r : R?
}

///|
/// Read the current `Model` inside `UiEmitComp::update`.
pub fn[Props, Model, Msg, Ev, R] EmitUpdateCtx::model(
  self : EmitUpdateCtx[Props, Model, Msg, Ev, R],
) -> Model {
  let _ = self.phantom_msg
  let _ = self.phantom_ev
  let _ = self.phantom_r
  self.model_val
}

///|
/// Read the current `Props` inside `UiEmitComp::update`.
pub fn[Props, Model, Msg, Ev, R] EmitUpdateCtx::props(
  self : EmitUpdateCtx[Props, Model, Msg, Ev, R],
) -> Props {
  self.props_val
}

///|
/// Read a declarative `QuerySlot` inside `EmitUpdateCtx`.
pub fn[Props, Model, Msg, Ev, R, A, E] EmitUpdateCtx::query_result(
  self : EmitUpdateCtx[Props, Model, Msg, Ev, R],
  slot : QuerySlot[Props, Model, A, E],
) -> AsyncResult[A, E] {
  match self.queries_map.get(slot.slot_name) {
    Some(d) =>
      match slot.result_slot.unpack(d) {
        Some(r) => r
        None => AsyncResult::initial()
      }
    None => AsyncResult::initial()
  }
}

///|
/// Transition to a new `Model` in `UiEmitComp`.
pub fn[Props, Model, Msg, Ev, R] EmitUpdateCtx::set(
  self : EmitUpdateCtx[Props, Model, Msg, Ev, R],
  model : Model,
) -> EmitStep[Model, Msg, Ev, R] {
  ignore(self)
  { model: Some(model), cmds: [], events: [], phantom: None, }
}

///|
/// Keep `Model` unchanged and emit `ev` to the parent component.
pub fn[Props, Model, Msg, Ev, R] EmitUpdateCtx::emit(
  self : EmitUpdateCtx[Props, Model, Msg, Ev, R],
  ev : Ev,
) -> EmitStep[Model, Msg, Ev, R] {
  { model: Some(self.model_val), cmds: [], events: [ev], phantom: None, }
}

///|
/// Keep `Model` unchanged and schedule `commands`.
pub fn[Props, Model, Msg, Ev, R] EmitUpdateCtx::run(
  self : EmitUpdateCtx[Props, Model, Msg, Ev, R],
  commands : ArrayView[IssuedCmd[Msg, R]],
) -> EmitStep[Model, Msg, Ev, R] {
  let cmds : Array[IssuedCmd[Msg, R]] = Array(capacity=commands.length())
  for c in commands {
    cmds.push(c)
  }
  { model: Some(self.model_val), cmds, events: [], phantom: None, }
}

///|
/// Immutable state transition result returned by `UiEmitComp` `init` or `update`.
pub struct EmitStep[Model, Msg, Ev, R] {
  priv model : Model?
  priv cmds : Array[IssuedCmd[Msg, R]]
  priv events : Array[Ev]
  priv phantom : R?
}

///|
/// Update the `Model` on an `EmitStep`.
pub fn[Model, Msg, Ev, R] EmitStep::set(
  self : EmitStep[Model, Msg, Ev, R],
  model : Model,
) -> EmitStep[Model, Msg, Ev, R] {
  {
    model: Some(model),
    cmds: self.cmds,
    events: self.events,
    phantom: self.phantom,
  }
}

///|
/// Append an event `ev` to emit upward to the parent.
pub fn[Model, Msg, Ev, R] EmitStep::emit(
  self : EmitStep[Model, Msg, Ev, R],
  ev : Ev,
) -> EmitStep[Model, Msg, Ev, R] {
  let events = self.events.copy()
  events.push(ev)
  { model: self.model, cmds: self.cmds, events, phantom: self.phantom, }
}

///|
/// Append `commands` to this `EmitStep`.
pub fn[Model, Msg, Ev, R] EmitStep::run(
  self : EmitStep[Model, Msg, Ev, R],
  commands : ArrayView[IssuedCmd[Msg, R]],
) -> EmitStep[Model, Msg, Ev, R] {
  let cmds = self.cmds.copy()
  for c in commands {
    cmds.push(c)
  }
  { model: self.model, cmds, events: self.events, phantom: self.phantom, }
}

///|
/// Append a single `command` to this `EmitStep`.
pub fn[Model, Msg, Ev, R] EmitStep::run_one(
  self : EmitStep[Model, Msg, Ev, R],
  command : IssuedCmd[Msg, R],
) -> EmitStep[Model, Msg, Ev, R] {
  let cmds = self.cmds.copy()
  cmds.push(command)
  { model: self.model, cmds, events: self.events, phantom: self.phantom, }
}

///|
/// Recorded component lifecycle / message log entry for deterministic debugging and assertions.
#derive(Eq, Debug)
pub(all) struct MessageLogEntry {
  path : String
  kind : String
  detail : String
}

///|
/// A compiled pure-MoonBit UI component (`Props`, `Model`, `Msg`, `R`).
pub struct UiComp[Props, Model, Msg, R] {
  priv name : String
  priv init_fn : (InitCtx[Props, Model, Msg, R]) -> UpdateStep[Model, Msg, R]
  priv update_fn : (UpdateCtx[Props, Model, Msg, R], Msg) -> UpdateStep[
    Model,
    Msg,
    R,
  ]
  priv view_fn : (ViewCtx[Props], Model) -> ViewNode[Msg, R]
  priv subs_fn : ((Model, Props) -> Array[SubItem[Msg, R]])?
  priv head_fn : ((Model, Props) -> Array[HeadEntry])?
  priv head_with_reads_fn : ((Model, Props, SharedReads) -> Array[HeadEntry])?
  priv queries : Array[CompQuery[Props, Model]]
  priv shares : Array[SharedBinding[Model, Msg]]
  priv children : Array[CompChild[Props, Model, Msg, R]]
  priv providers : Array[ProviderEntry[Props, Model, R]]
  priv props_eq : ((Props, Props) -> Bool)?
  priv model_codec : Codec[Model]?
  priv props_codec : Codec[Props]?
  priv layers : Array[(LayerEntry, Bool)]
  priv props_slot : SlotKey[Props]
  priv model_slot : SlotKey[Model]
  priv msg_slot : SlotKey[Msg]
  priv remount_on_props_mismatch : Bool
  priv phantom : R?
}

///|
/// Construct a `UiComp[Props, Model, Msg, R]`.
pub fn[Props, Model, Msg, R] UiComp::make(
  name : String,
  init~ : (InitCtx[Props, Model, Msg, R]) -> UpdateStep[Model, Msg, R],
  update~ : (UpdateCtx[Props, Model, Msg, R], Msg) -> UpdateStep[Model, Msg, R],
  view~ : (ViewCtx[Props], Model) -> ViewNode[Msg, R],
  subscriptions? : (Model, Props) -> Array[SubItem[Msg, R]],
  head? : (Model, Props) -> Array[HeadEntry],
  head_with_reads? : (Model, Props, SharedReads) -> Array[HeadEntry],
  queries? : ArrayView[CompQuery[Props, Model]],
  shares? : ArrayView[SharedBinding[Model, Msg]],
  children? : ArrayView[CompChild[Props, Model, Msg, R]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : Codec[Model],
  props_codec? : Codec[Props],
  // Opt-in (default `false`): when a different component definition
  // reconciles under the same comp_name+key and this instance's props
  // cannot be unpacked (probe: `ChildInstance::accepts_props`), dispose
  // this instance and remount fresh. The opt-in may come from EITHER
  // side — this instance's flag or the new spec's flag (carried from the
  // new comp on the Child/bound spec) — and is consulted only on probe
  // rejection. With no opt-in, the existing instance is retained with
  // BOTH its old props and its mount-time emit handler untouched —
  // required by the create-component-per-render pattern
  // (`reactive_dyn`/`reactive_scoped`), where every fresh comp carries a
  // new `props_slot` and opt-in would remount on every parent render.
  remount_on_props_mismatch~ : Bool = false,
) -> UiComp[Props, Model, Msg, R] {
  let qs : Array[CompQuery[Props, Model]] = []
  match queries {
    Some(list) =>
      for q in list {
        qs.push(q)
      }
    None => ()
  }
  let sh : Array[SharedBinding[Model, Msg]] = []
  match shares {
    Some(list) =>
      for s in list {
        sh.push(s)
      }
    None => ()
  }
  let ch : Array[CompChild[Props, Model, Msg, R]] = []
  match children {
    Some(list) =>
      for c in list {
        ch.push(c)
      }
    None => ()
  }
  {
    name,
    init_fn: init,
    update_fn: update,
    view_fn: view,
    subs_fn: subscriptions,
    head_fn: head,
    head_with_reads_fn: head_with_reads,
    queries: qs,
    shares: sh,
    children: ch,
    providers: [],
    props_eq,
    model_codec,
    props_codec,
    layers: [],
    props_slot: SlotKey::new(),
    model_slot: SlotKey::new(),
    msg_slot: SlotKey::new(),
    remount_on_props_mismatch,
    phantom: None,
  }
}

///|
/// Attach headless shared-state provider components to this host component (`Component.withProviders`, `#11390`).
/// Providers start in order before the host renders; earlier providers are visible to later providers,
/// to the host itself, and to all descendants. Reapplying `with_providers` prepends outer providers first.
pub fn[Props, Model, Msg, R] UiComp::with_providers(
  self : UiComp[Props, Model, Msg, R],
  providers : ArrayView[ProviderEntry[Props, Model, R]],
) -> UiComp[Props, Model, Msg, R] {
  let combined : Array[ProviderEntry[Props, Model, R]] = Array(
    capacity=providers.length() + self.providers.length(),
  )
  let seen : Map[String, Bool] = Map([])
  for p in providers {
    if seen.contains(p.name) {
      abort("UiComp::with_providers: two providers are named " + p.name)
    }
    seen[p.name] = true
    combined.push(p)
  }
  for p in self.providers {
    if seen.contains(p.name) {
      abort("UiComp::with_providers: two providers are named " + p.name)
    }
    seen[p.name] = true
    combined.push(p)
  }
  { ..self, providers: combined, }
}

///|
/// Discharge `UiComp`'s service requirement `R` with a matching `Layer[R]`, yielding `NoEnv`.
/// Set `server=false` to skip providing these services during SSR (deferring dependent subtrees to client).
pub fn[Props, Model, Msg, R] UiComp::provide(
  self : UiComp[Props, Model, Msg, R],
  layer : Layer[R],
  server~ : Bool = true,
) -> UiComp[Props, Model, Msg, NoEnv] {
  let merged = self.layers.copy()
  for e in layer.entries() {
    merged.push((e, server))
  }
  let orig_init = self.init_fn
  let orig_update = self.update_fn
  let orig_view = self.view_fn
  let orig_subs = self.subs_fn
  let orig_head = self.head_fn
  let orig_head_reads = self.head_with_reads_fn
  let _ = self.phantom
  {
    name: self.name,
    init_fn: fn(ctx) {
      let step = orig_init({
        props_val: ctx.props_val,
        phantom_m: None,
        phantom_msg: None,
        phantom_r: None,
      })
      {
        model: step.model,
        cmds: step.cmds.map(fn(c) {
          {
            payload: c.payload,
            skip_on_restore_flag: c.skip_on_restore_flag,
            skip_on_server_flag: c.skip_on_server_flag,
            phantom: None,
          }
        }),
        phantom: None,
      }
    },
    update_fn: fn(ctx, msg) {
      let step = orig_update(
        {
          props_val: ctx.props_val,
          model_val: ctx.model_val,
          queries_map: ctx.queries_map,
          phantom_msg: None,
          phantom_r: None,
        },
        msg,
      )
      {
        model: step.model,
        cmds: step.cmds.map(fn(c) {
          {
            payload: c.payload,
            skip_on_restore_flag: c.skip_on_restore_flag,
            skip_on_server_flag: c.skip_on_server_flag,
            phantom: None,
          }
        }),
        phantom: None,
      }
    },
    view_fn: fn(h, m) {
      let vn = orig_view(h, m)
      { raw: vn.raw, phantom: None, }
    },
    subs_fn: match orig_subs {
      Some(sf) =>
        Some(fn(m, p) {
          sf(m, p).map(fn(s) { { key: s.key, kind: s.kind, phantom: None, } })
        })
      None => None
    },
    head_fn: orig_head,
    head_with_reads_fn: orig_head_reads,
    queries: self.queries,
    shares: self.shares,
    children: self.children.map(fn(c) {
      { name: c.name, eval: c.eval, phantom: None, }
    }),
    providers: self.providers.map(fn(p) {
      { name: p.name, mount_provider: p.mount_provider, phantom: None, }
    }),
    props_eq: self.props_eq,
    model_codec: self.model_codec,
    props_codec: self.props_codec,
    layers: merged,
    props_slot: self.props_slot,
    model_slot: self.model_slot,
    msg_slot: self.msg_slot,
    remount_on_props_mismatch: self.remount_on_props_mismatch,
    phantom: None,
  }
}

///|
/// Attach a `BoundQuery` fetcher to this `UiComp` without changing its service requirement `R`.
pub fn[Props, Model, Msg, R, Args, A, E] UiComp::provide_query(
  self : UiComp[Props, Model, Msg, R],
  query : BoundQuery[Args, A, E],
) -> UiComp[Props, Model, Msg, R] {
  let merged = self.layers.copy()
  for e in query.to_layer().entries() {
    merged.push((e, true))
  }
  { ..self, layers: merged, }
}

///|
/// Encode `props` with this component's `props_codec`, if configured (`HtmlServer.includeProps`).
pub fn[Props, Model, Msg, R] UiComp::encode_props(
  self : UiComp[Props, Model, Msg, R],
  props : Props,
) -> Json? {
  match self.props_codec {
    Some(codec) => Some(codec.encode(props))
    None => None
  }
}

///|
/// Return the component name.
pub fn[Props, Model, Msg, R] UiComp::name(
  self : UiComp[Props, Model, Msg, R],
) -> String {
  self.name
}

///|
/// Run `init` synchronously (used by `UiTesting::StoryCursor`).
pub fn[Props, Model, Msg, R] UiComp::run_init(
  self : UiComp[Props, Model, Msg, R],
  props : Props,
) -> (Model, Array[IssuedCmd[Msg, R]]) {
  let step = (self.init_fn)({
    props_val: props,
    phantom_m: None,
    phantom_msg: None,
    phantom_r: None,
  })
  match step.model {
    Some(m) => (m, step.cmds)
    None => abort("UiComp::init must call ctx.set(model)")
  }
}

///|
/// Run `update` synchronously (used by `UiTesting::StoryCursor`).
pub fn[Props, Model, Msg, R] UiComp::run_update(
  self : UiComp[Props, Model, Msg, R],
  props : Props,
  model : Model,
  msg : Msg,
  queries_map : Map[String, Dyn],
) -> (Model, Array[IssuedCmd[Msg, R]]) {
  let step = (self.update_fn)(
    {
      props_val: props,
      model_val: model,
      queries_map,
      phantom_msg: None,
      phantom_r: None,
    },
    msg,
  )
  (step.model.unwrap_or(model), step.cmds)
}

///|
/// Render `view` synchronously with `props`, `model`, and query results map.
pub fn[Props, Model, Msg, R] UiComp::run_view(
  self : UiComp[Props, Model, Msg, R],
  props : Props,
  model : Model,
  queries_map : Map[String, Dyn],
  instance_path~ : String = "root",
) -> ViewNode[Msg, R] {
  let h : ViewCtx[Props] = {
    props_val: props,
    instance_path,
    queries_map,
    running_cmds: Map([]),
    shared_env: Map([]),
  }
  (self.view_fn)(h, model)
}

///|
fn[Props, Model, Msg, R] UiComp::run_view_internal(
  self : UiComp[Props, Model, Msg, R],
  props : Props,
  model : Model,
  queries_map : Map[String, Dyn],
  shared_env : Map[Int32, SharedProviderEntry],
  instance_path~ : String = "root",
) -> ViewNode[Msg, R] {
  let h : ViewCtx[Props] = {
    props_val: props,
    instance_path,
    queries_map,
    running_cmds: Map([]),
    shared_env,
  }
  (self.view_fn)(h, model)
}

///|
/// Event-emitting component (`Props`, `Model`, `Msg`, `Ev`, `R`) composed via `ViewCtx::child_on`.
pub struct UiEmitComp[Props, Model, Msg, Ev, R] {
  priv name : String
  priv init_fn : (EmitInitCtx[Props, Model, Msg, Ev, R]) -> EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ]
  priv update_fn : (EmitUpdateCtx[Props, Model, Msg, Ev, R], Msg) -> EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ]
  priv view_fn : (ViewCtx[Props], Model) -> ViewNode[Msg, R]
  priv subs_fn : ((Model, Props) -> Array[SubItem[Msg, R]])?
  priv head_fn : ((Model, Props) -> Array[HeadEntry])?
  priv head_with_reads_fn : ((Model, Props, SharedReads) -> Array[HeadEntry])?
  priv queries : Array[CompQuery[Props, Model]]
  priv shares : Array[SharedBinding[Model, Msg]]
  priv children : Array[CompChild[Props, Model, Msg, R]]
  priv props_eq : ((Props, Props) -> Bool)?
  priv model_codec : Codec[Model]?
  priv layers : Array[(LayerEntry, Bool)]
  priv props_slot : SlotKey[Props]
  priv ev_slot : SlotKey[Ev]
  priv remount_on_props_mismatch : Bool
  priv phantom : R?
}

///|
/// Construct a `UiEmitComp[Props, Model, Msg, Ev, R]`.
pub fn[Props, Model, Msg, Ev, R] UiEmitComp::make(
  name : String,
  init~ : (EmitInitCtx[Props, Model, Msg, Ev, R]) -> EmitStep[Model, Msg, Ev, R],
  update~ : (EmitUpdateCtx[Props, Model, Msg, Ev, R], Msg) -> EmitStep[
    Model,
    Msg,
    Ev,
    R,
  ],
  view~ : (ViewCtx[Props], Model) -> ViewNode[Msg, R],
  subscriptions? : (Model, Props) -> Array[SubItem[Msg, R]],
  head? : (Model, Props) -> Array[HeadEntry],
  head_with_reads? : (Model, Props, SharedReads) -> Array[HeadEntry],
  queries? : ArrayView[CompQuery[Props, Model]],
  shares? : ArrayView[SharedBinding[Model, Msg]],
  children? : ArrayView[CompChild[Props, Model, Msg, R]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : Codec[Model],
  // Opt-in (default `false`): when a different component definition
  // reconciles under the same comp_name+key and this instance's props
  // cannot be unpacked (probe: `ChildInstance::accepts_props`), dispose
  // this instance and remount fresh. The opt-in may come from EITHER
  // side — this instance's flag or the new spec's flag (carried from the
  // new comp on the Child/bound spec) — and is consulted only on probe
  // rejection. With no opt-in, the existing instance is retained with
  // BOTH its old props and its mount-time emit handler untouched —
  // required by the create-component-per-render pattern
  // (`reactive_dyn`/`reactive_scoped`), where every fresh comp carries a
  // new `props_slot` and opt-in would remount on every parent render.
  remount_on_props_mismatch~ : Bool = false,
) -> UiEmitComp[Props, Model, Msg, Ev, R] {
  let qs : Array[CompQuery[Props, Model]] = []
  match queries {
    Some(list) =>
      for q in list {
        qs.push(q)
      }
    None => ()
  }
  let sh : Array[SharedBinding[Model, Msg]] = []
  match shares {
    Some(list) =>
      for s in list {
        sh.push(s)
      }
    None => ()
  }
  let ch : Array[CompChild[Props, Model, Msg, R]] = []
  match children {
    Some(list) =>
      for c in list {
        ch.push(c)
      }
    None => ()
  }
  {
    name,
    init_fn: init,
    update_fn: update,
    view_fn: view,
    subs_fn: subscriptions,
    head_fn: head,
    head_with_reads_fn: head_with_reads,
    queries: qs,
    shares: sh,
    children: ch,
    props_eq,
    model_codec,
    layers: [],
    props_slot: SlotKey::new(),
    ev_slot: SlotKey::new(),
    remount_on_props_mismatch,
    phantom: None,
  }
}

///|
/// Attach a `BoundQuery` fetcher to this `UiEmitComp`.
pub fn[Props, Model, Msg, Ev, R, Args, A, E] UiEmitComp::provide_query(
  self : UiEmitComp[Props, Model, Msg, Ev, R],
  query : BoundQuery[Args, A, E],
) -> UiEmitComp[Props, Model, Msg, Ev, R] {
  let merged = self.layers.copy()
  for e in query.to_layer().entries() {
    merged.push((e, true))
  }
  { ..self, layers: merged, }
}

///|
/// Discharge `UiEmitComp`'s service requirement `R` with `layer`.
pub fn[Props, Model, Msg, Ev, R] UiEmitComp::provide(
  self : UiEmitComp[Props, Model, Msg, Ev, R],
  layer : Layer[R],
  server~ : Bool = true,
) -> UiEmitComp[Props, Model, Msg, Ev, NoEnv] {
  let merged = self.layers.copy()
  for e in layer.entries() {
    merged.push((e, server))
  }
  let orig_init = self.init_fn
  let orig_update = self.update_fn
  let orig_view = self.view_fn
  let orig_subs = self.subs_fn
  let orig_head = self.head_fn
  let orig_head_reads = self.head_with_reads_fn
  let _ = self.phantom
  {
    name: self.name,
    init_fn: fn(ctx) {
      let step = orig_init({
        props_val: ctx.props_val,
        phantom_m: None,
        phantom_msg: None,
        phantom_ev: None,
        phantom_r: None,
      })
      {
        model: step.model,
        cmds: step.cmds.map(fn(c) {
          {
            payload: c.payload,
            skip_on_restore_flag: c.skip_on_restore_flag,
            skip_on_server_flag: c.skip_on_server_flag,
            phantom: None,
          }
        }),
        events: step.events,
        phantom: None,
      }
    },
    update_fn: fn(ctx, msg) {
      let step = orig_update(
        {
          props_val: ctx.props_val,
          model_val: ctx.model_val,
          queries_map: ctx.queries_map,
          phantom_msg: None,
          phantom_ev: None,
          phantom_r: None,
        },
        msg,
      )
      {
        model: step.model,
        cmds: step.cmds.map(fn(c) {
          {
            payload: c.payload,
            skip_on_restore_flag: c.skip_on_restore_flag,
            skip_on_server_flag: c.skip_on_server_flag,
            phantom: None,
          }
        }),
        events: step.events,
        phantom: None,
      }
    },
    view_fn: fn(h, m) {
      let vn = orig_view(h, m)
      { raw: vn.raw, phantom: None, }
    },
    subs_fn: match orig_subs {
      Some(sf) =>
        Some(fn(m, p) {
          sf(m, p).map(fn(s) { { key: s.key, kind: s.kind, phantom: None, } })
        })
      None => None
    },
    head_fn: orig_head,
    head_with_reads_fn: orig_head_reads,
    queries: self.queries,
    shares: self.shares,
    children: self.children.map(fn(c) {
      { name: c.name, eval: c.eval, phantom: None, }
    }),
    props_eq: self.props_eq,
    model_codec: self.model_codec,
    layers: merged,
    props_slot: self.props_slot,
    ev_slot: self.ev_slot,
    remount_on_props_mismatch: self.remount_on_props_mismatch,
    phantom: None,
  }
}

///|
/// Render a child `UiComp` inside the parent view (`key?` disambiguates siblings/lists).
pub fn[Props, Msg, CProps, CModel, CMsg, CR] ViewCtx::child(
  self : ViewCtx[Props],
  comp : UiComp[CProps, CModel, CMsg, CR],
  props : CProps,
  key~ : String = "",
) -> ViewNode[Msg, CR] {
  ignore(self)
  let mount_fn = fn(
    p_dyn : Dyn,
    _emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    effective_key : String,
  ) -> ChildInstance {
    mount_comp_instance(
      comp,
      p_dyn,
      None,
      rt,
      parent_path + "/" + comp.name + "[" + effective_key + "]",
    )
  }
  {
    raw: Child({
      comp_name: comp.name,
      key,
      props_dyn: comp.props_slot.pack(props),
      mount_fn,
      remount_on_props_mismatch: comp.remount_on_props_mismatch,
      on_emit: fn(_) { None },
    }),
    phantom: None,
  }
}

///|
/// Render an event-emitting child `UiEmitComp` inside the parent view, mapping `Ev -> Msg?`.
///
/// The `key?` parameter identifies the child instance among siblings:
/// repeated (`comp`, `key`) pairs receive `#n`-suffixed effective keys (see
/// `effective_child_key`), so `#` is reserved — do not use `#` in explicit
/// keys, or a key such as `"k#2"` may be silently renamed `"k#2#2"` when an
/// auto-suffixed duplicate already occupies `"k#2"` in the same pass.
pub fn[Props, Msg, CProps, CModel, CMsg, CEv, CR] ViewCtx::child_on(
  self : ViewCtx[Props],
  comp : UiEmitComp[CProps, CModel, CMsg, CEv, CR],
  props : CProps,
  on_emit~ : (CEv) -> Msg?,
  key~ : String = "",
) -> ViewNode[Msg, CR] {
  ignore(self)
  let ev_slot = comp.ev_slot
  let mount_fn = fn(
    p_dyn : Dyn,
    emit_up : (Dyn) -> Unit,
    rt : RuntimeContext,
    parent_path : String,
    effective_key : String,
  ) -> ChildInstance {
    mount_emit_instance(
      comp,
      p_dyn,
      emit_up,
      rt,
      parent_path + "/" + comp.name + "[" + effective_key + "]",
    )
  }
  {
    raw: Child({
      comp_name: comp.name,
      key,
      props_dyn: comp.props_slot.pack(props),
      mount_fn,
      remount_on_props_mismatch: comp.remount_on_props_mismatch,
      on_emit: fn(d) {
        match ev_slot.unpack(d) {
          Some(ev) => on_emit(ev)
          None => None
        }
      },
    }),
    phantom: None,
  }
}

// ---------------------------------------------------------------------------
// Host-Agnostic Runtime Engine (shared by UiHtml SSR, UiTesting, and UiDom)
// ---------------------------------------------------------------------------

///|
/// Flattened concrete rendered node with bound event callbacks ready for SSR, `TestHost`, or `UiDom`.
pub enum RenderedNode {
  REmpty
  RText(String)
  RDynText(() -> String)
  RFragment(Array[RenderedNode])
  RElement(
    tag~ : String,
    key~ : String?,
    ref_name~ : String?,
    attrs~ : Array[(String, String)],
    dyn_attrs~ : Array[(String, () -> String)],
    props~ : Array[(String, PropValue)],
    events~ : Array[(String, PreventDefault, (DomEventPayload) -> Unit)],
    children~ : Array[RenderedNode],
  )
}

///|
/// Slow-phase timing report delivered by `RuntimeContext::set_on_slow_phase`.
#derive(Eq, Debug)
pub(all) struct PhaseTiming {
  path : String
  phase : String
  duration_ms : Int64
}

///|
/// Type-erased handle to a mounted child component instance.
pub struct ChildInstance {
  // Returns `false` when `props_dyn` cannot be unpacked into this
  // instance's props type (a different component definition reconciled
  // under the same name+key). Reconciliation disposes this instance and
  // remounts fresh with the new props ONLY when remount was opted in on
  // either side (`remount_on_props_mismatch` carried from the component
  // definition at mount, or the new spec's flag); otherwise the instance
  // is retained with BOTH its old props and mount-time emit handler
  // unchanged, so components created fresh per render (each with a new
  // `props_slot`) stay stable.
  priv update_props : (Dyn) -> Bool
  // Probe-only unpack test: `true` iff `props_dyn` unpacks into this
  // instance's props type. No state change. Reconciliation probes this
  // FIRST, before deciding whether to install a new emit handler: on
  // `false` with no remount opt-in, NEITHER props nor emit are touched,
  // because the new wrapper unpacks events with the NEW comp's
  // `ev_slot` while a retained instance packs with the OLD comp's —
  // installing it would silently drop every event it emits (B4).
  priv accepts_props : (Dyn) -> Bool
  priv remount_on_props_mismatch : Bool
  // Replace the emit-up handler captured at mount; reconciliation calls this
  // on every re-render so events reach the latest `on_emit` closure, not the
  // mount-time one. No-op for non-emitting instances.
  priv update_emit_fn : ((Dyn) -> Unit) -> Unit
  priv render_fn : () -> RenderedNode
  priv park_fn : () -> Unit
  priv unpark_fn : () -> Unit
  priv dispose_fn : () -> Unit
  priv sync_queries_fn : () -> Unit
  priv sync_subs_fn : () -> Unit
  priv export_models_fn : (Map[String, Json]) -> Unit
  priv restore_models_fn : (Map[String, Json]) -> Unit
  priv collect_head_fn : () -> HeadTreeNode
}

///|
priv struct QueryCacheEntry {
  result_dyn : Dyn
  fetched_at_ms : Int64
  mut stale : Bool
  in_flight : Bool
  mut ok_json : Json?
}

///|
priv struct QueryCacheState {
  entries : Map[String, QueryCacheEntry]
  query_ids : Map[String, Int32]
  reactivity_keys : Map[String, Array[String]]
  stream_subs : Map[String, () -> Unit]
  mut rev : Int32
}

///|
fn QueryCacheState::new() -> QueryCacheState {
  {
    entries: Map([]),
    query_ids: Map([]),
    reactivity_keys: Map([]),
    stream_subs: Map([]),
    rev: 0,
  }
}

///|
fn QueryCacheState::dispose(self : QueryCacheState) -> Unit {
  for _, stop in self.stream_subs {
    stop()
  }
  self.stream_subs.clear()
  self.entries.clear()
  self.query_ids.clear()
  self.reactivity_keys.clear()
}

///|
fn QueryCacheState::invalidate_targets(
  self : QueryCacheState,
  targets : ArrayView[QueryTarget],
) -> Unit {
  for t in targets {
    match t {
      AllEntries(qid) =>
        for cache_key, entry in self.entries {
          if self.query_ids.get(cache_key) == Some(qid) {
            entry.stale = true
            self.rev += 1
          }
        }
      SingleEntry(qid, args_key) => {
        let prefix = qid.to_string() + ":" + args_key
        match self.entries.get(prefix) {
          Some(entry) => {
            entry.stale = true
            self.rev += 1
          }
          None => ()
        }
      }
      ReactivityKey(rkey) =>
        for cache_key, tags in self.reactivity_keys {
          if tags.contains(rkey) {
            match self.entries.get(cache_key) {
              Some(entry) => {
                entry.stale = true
                self.rev += 1
              }
              None => ()
            }
          }
        }
    }
  }
}

///|
const MAX_RUNTIME_LOG_ENTRIES : Int32 = 512

///|
priv struct ServiceScope {
  parent : ServiceScope?
  cmd_handlers : Map[Int32, HandlerRunner]
  query_handlers : Map[Int32, HandlerRunner]
  feature_handlers : Map[Int32, FeatureMounter]
  sub_handlers : Map[Int32, (Dyn, (Dyn) -> Unit) -> () -> Unit]
  mut persistence : QueryPersistenceOps?
}

///|
fn ServiceScope::new(parent? : ServiceScope) -> ServiceScope {
  {
    parent,
    cmd_handlers: Map([]),
    query_handlers: Map([]),
    feature_handlers: Map([]),
    sub_handlers: Map([]),
    persistence: None,
  }
}

///|
fn ServiceScope::get_cmd(self : ServiceScope, id : Int32) -> HandlerRunner? {
  let mut cur : ServiceScope? = Some(self)
  while cur is Some(scope) {
    if scope.cmd_handlers.get(id) is Some(h) {
      return Some(h)
    }
    cur = scope.parent
  }
  None
}

///|
fn ServiceScope::get_query(self : ServiceScope, id : Int32) -> HandlerRunner? {
  let mut cur : ServiceScope? = Some(self)
  while cur is Some(scope) {
    if scope.query_handlers.get(id) is Some(h) {
      return Some(h)
    }
    cur = scope.parent
  }
  None
}

///|
fn ServiceScope::get_feature(
  self : ServiceScope,
  id : Int32,
) -> FeatureMounter? {
  let mut cur : ServiceScope? = Some(self)
  while cur is Some(scope) {
    if scope.feature_handlers.get(id) is Some(h) {
      return Some(h)
    }
    cur = scope.parent
  }
  None
}

///|
fn ServiceScope::get_sub(
  self : ServiceScope,
  id : Int32,
) -> ((Dyn, (Dyn) -> Unit) -> () -> Unit)? {
  let mut cur : ServiceScope? = Some(self)
  while cur is Some(scope) {
    if scope.sub_handlers.get(id) is Some(h) {
      return Some(h)
    }
    cur = scope.parent
  }
  None
}

///|
fn ServiceScope::get_persistence(self : ServiceScope) -> QueryPersistenceOps? {
  let mut cur : ServiceScope? = Some(self)
  while cur is Some(scope) {
    if scope.persistence is Some(p) {
      return Some(p)
    }
    cur = scope.parent
  }
  None
}

///|
/// Shared runtime context hosting the reactive `Graph`, service registry, SWR `QueryCache`,
/// pending async tasks, router URL state, `SharedSlot` providers, `Feature` handlers,
/// `QueryPersistence`, slow-phase profiler, and `MessageLog`.
pub struct RuntimeContext {
  priv graph : Graph
  priv root_services : ServiceScope
  priv mut current_services : ServiceScope
  priv persistences : Array[QueryPersistenceOps]
  priv root_cache : QueryCacheState
  priv mut current_cache : QueryCacheState
  priv hydrated_queries : Map[String, Json]
  priv hydrated_models : Map[String, Json]
  priv is_server_flag : Bool
  priv root_key_opt : String?
  priv hydrated_static : Bool
  priv deferred_paths : Array[String]
  priv hydrated_deferred : Map[String, Bool]
  priv ssr_failures : Array[(String, String, String)]
  priv pending_async : Array[async () -> Unit]
  priv active_switch_gen : Map[String, Int32]
  priv active_running : Map[String, Bool]
  priv router_listeners : Map[Int32, (String) -> Unit]
  priv router_blockers : Map[Int32, (BlockedAttempt) -> Unit]
  priv settled_listeners : Map[Int32, (SettledNav) -> Unit]
  priv lifecycle_listeners : Map[Int32, (MessageLogEntry) -> Unit]
  priv mut nav_index : Int32
  priv mut last_settled : SettledNav
  priv mut unsettled_holds : Int32
  priv mut pending_settled : SettledNav?
  priv mut on_blocked_change : ((Bool) -> Unit)?
  priv restore_flag : Bool
  priv history_snapshots : Map[Int32, Json]
  priv mut visible_flag : Bool
  priv root_shared : Map[Int32, SharedProviderEntry]
  priv mut current_shared : Map[Int32, SharedProviderEntry]
  priv mut shared_rev : Int32
  priv mut current_url : String
  priv mut host_effect_handler : ((String, String, String) -> String)?
  priv mut on_dirty : (() -> Unit)?
  priv mut slow_phase_threshold_ms : Int64
  priv mut on_slow_phase : ((PhaseTiming) -> Unit)?
  priv log : Array[MessageLogEntry]
  priv mut log_head : Int32
}

///|
/// Create a fresh `RuntimeContext`, optionally seeded with hydrated JSON state from SSR
/// and history `restore` flag (`#11209`, defaults to `true`).
pub fn RuntimeContext::new(
  initial_url~ : String = "/",
  hydrated_state? : Json,
  restore~ : Bool = true,
  is_server~ : Bool = false,
  root_key? : String,
) -> RuntimeContext {
  let hydrated_queries : Map[String, Json] = Map([])
  let hydrated_models : Map[String, Json] = Map([])
  let hydrated_deferred : Map[String, Bool] = Map([])
  let mut hydrated_static = false
  let mut resolved_key = root_key
  match hydrated_state {
    Some(Object(root_obj)) => {
      match root_obj.get("~query") {
        Some(Object(qobj)) =>
          for k, v in qobj {
            hydrated_queries[k] = v
          }
        _ => ()
      }
      match root_obj.get("models") {
        Some(Object(mobj)) =>
          for k, v in mobj {
            hydrated_models[k] = v
          }
        _ => ()
      }
      match root_obj.get("~static") {
        Some(True) => hydrated_static = true
        _ => ()
      }
      if resolved_key is None {
        match root_obj.get("~key") {
          Some(String(k)) => resolved_key = Some(k)
          _ => ()
        }
      }
      match root_obj.get("~deferred") {
        Some(Array(items)) =>
          for item in items {
            match item {
              String(p) => hydrated_deferred[p] = true
              _ => ()
            }
          }
        _ => ()
      }
    }
    _ => ()
  }
  let root_cache = QueryCacheState::new()
  let root_services = ServiceScope::new()
  {
    graph: Graph::new(),
    root_services,
    current_services: root_services,
    persistences: [],
    root_cache,
    current_cache: root_cache,
    hydrated_queries,
    hydrated_models,
    is_server_flag: is_server,
    root_key_opt: resolved_key,
    hydrated_static,
    deferred_paths: [],
    hydrated_deferred,
    ssr_failures: [],
    pending_async: [],
    active_switch_gen: Map([]),
    active_running: Map([]),
    router_listeners: Map([]),
    router_blockers: Map([]),
    settled_listeners: Map([]),
    lifecycle_listeners: Map([]),
    nav_index: 0,
    last_settled: {
      url: initial_url,
      from: "",
      index: 0,
      quiet: false,
      scroll: true,
    },
    unsettled_holds: 0,
    pending_settled: None,
    on_blocked_change: None,
    restore_flag: restore,
    history_snapshots: Map([]),
    visible_flag: true,
    root_shared: Map([]),
    current_shared: Map([]),
    shared_rev: 0,
    current_url: initial_url,
    host_effect_handler: None,
    on_dirty: None,
    slow_phase_threshold_ms: 16L,
    on_slow_phase: None,
    log: [],
    log_head: 0,
  }
}

///|
/// Register a `Layer`'s handlers into this `RuntimeContext`.
pub fn RuntimeContext::register_entries(
  self : RuntimeContext,
  entries : ArrayView[LayerEntry],
) -> Unit {
  for e in entries {
    match e {
      CmdHandler(id, runner) => self.root_services.cmd_handlers[id] = runner
      QueryHandler(id, runner) => self.root_services.query_handlers[id] = runner
      FeatureHandler(id, mounter) =>
        self.root_services.feature_handlers[id] = mounter
      SubHandler(id, starter) => self.root_services.sub_handlers[id] = starter
      QueryPersistenceLayer(store, config) =>
        self.set_persistence(store, config)
      ScopedQueryCache => ()
    }
  }
}

///|
fn RuntimeContext::scope_layers(
  self : RuntimeContext,
  entries : ArrayView[(LayerEntry, Bool)],
) -> (ServiceScope, Bool) {
  if entries.is_empty() {
    return (self.current_services, false)
  }
  let scoped = ServiceScope::new(parent=self.current_services)
  let mut wants_scoped_cache = false
  for pair in entries {
    let e = pair.0
    let entry_server = pair.1
    if self.is_server_flag && !entry_server {
      continue
    }
    match e {
      CmdHandler(id, runner) => scoped.cmd_handlers[id] = runner
      QueryHandler(id, runner) => scoped.query_handlers[id] = runner
      FeatureHandler(id, mounter) => scoped.feature_handlers[id] = mounter
      SubHandler(id, starter) => scoped.sub_handlers[id] = starter
      QueryPersistenceLayer(store, config) => {
        let ops = (store.load_persistence)(store, config)
        scoped.persistence = Some(ops)
        self.persistences.push(ops)
      }
      ScopedQueryCache => wants_scoped_cache = true
    }
  }
  (scoped, wants_scoped_cache)
}

///|
/// Attach a `QueryStore` and `QueryPersistenceConfig` to restore/save `persist: true` queries.
pub fn RuntimeContext::set_persistence(
  self : RuntimeContext,
  store : QueryStore,
  config : QueryPersistenceConfig,
) -> Unit {
  let ops = (store.load_persistence)(store, config)
  self.root_services.persistence = Some(ops)
  self.persistences.push(ops)
}

///|
/// Flush any batched dirty persisted query writes immediately to the backing `QueryStore` (`#11212`).
pub fn RuntimeContext::flush_persisted_queries(self : RuntimeContext) -> Unit {
  for ps in self.persistences {
    (ps.flush)()
  }
}

///|
/// Update whether the host app is currently visible; transitioning to hidden (`false`)
/// immediately flushes any buffered persisted query writes (`#11212`).
pub fn RuntimeContext::set_visible(
  self : RuntimeContext,
  visible : Bool,
) -> Unit {
  let was = self.visible_flag
  self.visible_flag = visible
  if was && !visible {
    self.flush_persisted_queries()
  }
}

///|
/// Return whether the host app is currently visible.
pub fn RuntimeContext::is_visible(self : RuntimeContext) -> Bool {
  self.visible_flag
}

///|
/// Return whether router history state restore is enabled (`#11209`).
pub fn RuntimeContext::restore_enabled(self : RuntimeContext) -> Bool {
  self.restore_flag
}

///|
/// Save a history state snapshot for the current navigation index when `restore` is enabled (`#11209`).
pub fn RuntimeContext::save_history_snapshot(
  self : RuntimeContext,
  snapshot : Json,
) -> Unit {
  if self.restore_flag {
    self.history_snapshots[self.nav_index] = snapshot
  }
}

///|
/// Read a previously saved history state snapshot for `index`, if `restore` is enabled (`#11209`).
pub fn RuntimeContext::history_snapshot(
  self : RuntimeContext,
  index : Int32,
) -> Json? {
  if self.restore_flag {
    self.history_snapshots.get(index)
  } else {
    None
  }
}

///|
/// Return the current navigation entry index.
pub fn RuntimeContext::nav_index(self : RuntimeContext) -> Int32 {
  self.nav_index
}

///|
/// Invalidate every cached query tagged with `reactivity_key` on the root query cache.
pub fn RuntimeContext::invalidate_reactivity_key(
  self : RuntimeContext,
  reactivity_key : String,
) -> Unit {
  self.root_cache.invalidate_targets([ReactivityKey(reactivity_key)])
}

///|
/// Register a slow-phase profiler callback invoked when `init`, `update`, or `render`
/// meets or exceeds `threshold_ms` milliseconds.
pub fn RuntimeContext::set_on_slow_phase(
  self : RuntimeContext,
  threshold_ms~ : Int64 = 16L,
  cb : (PhaseTiming) -> Unit,
) -> Unit {
  self.slow_phase_threshold_ms = threshold_ms
  self.on_slow_phase = Some(cb)
}

///|
/// Register a listener invoked whenever a `MessageLogEntry` is recorded; returns an unsubscribe closure.
pub fn RuntimeContext::add_lifecycle_listener(
  self : RuntimeContext,
  cb : (MessageLogEntry) -> Unit,
) -> () -> Unit {
  let lid = alloc_id()
  self.lifecycle_listeners[lid] = cb
  () => self.lifecycle_listeners.remove(lid)
}

///|
fn RuntimeContext::report_phase(
  self : RuntimeContext,
  path : String,
  phase : String,
  start_ms : Int64,
) -> Unit {
  match self.on_slow_phase {
    Some(cb) => {
      let elapsed = @async.now() - start_ms
      let dur = if elapsed < 0L { 0L } else { elapsed }
      if dur >= self.slow_phase_threshold_ms {
        cb({ path, phase, duration_ms: dur, })
      }
    }
    None => ()
  }
}

///|
/// Set an imperative dirty callback invoked whenever any model or query updates.
pub fn RuntimeContext::set_on_dirty(
  self : RuntimeContext,
  cb : () -> Unit,
) -> Unit {
  self.on_dirty = Some(cb)
}

///|
/// Set a host effect callback handling DOM focus/blur/measure or browser router navigation.
pub fn RuntimeContext::set_host_effect_handler(
  self : RuntimeContext,
  cb : (String, String, String) -> String,
) -> Unit {
  self.host_effect_handler = Some(cb)
}

///|
/// Register a callback invoked when router blocking state transitions between empty and active (`beforeunload`).
pub fn RuntimeContext::set_on_blocked_change(
  self : RuntimeContext,
  cb : (Bool) -> Unit,
) -> Unit {
  self.on_blocked_change = Some(cb)
  if !self.router_blockers.is_empty() {
    cb(true)
  }
}

///|
/// Return `true` when one or more `router_blocked_sub` holds are active.
pub fn RuntimeContext::is_router_blocked(self : RuntimeContext) -> Bool {
  !self.router_blockers.is_empty()
}

///|
/// Check whether navigation (`kind`, `url`) is blocked by active `router_blocked_sub` holds,
/// notifying every active blocker callback if blocked.
pub fn RuntimeContext::check_router_blocked(
  self : RuntimeContext,
  kind : String,
  url : String,
) -> Bool {
  if self.router_blockers.is_empty() {
    return false
  }
  let att : BlockedAttempt = { kind, url, }
  let b_snap : Array[(BlockedAttempt) -> Unit] = []
  for _, cb in self.router_blockers {
    b_snap.push(cb)
  }
  for cb in b_snap {
    cb(att)
  }
  true
}

///|
fn url_pathname(url : String) -> String {
  let mut end = url.length()
  match url.find("?") {
    Some(i) if i < end => end = i
    _ => ()
  }
  match url.find("#") {
    Some(i) if i < end => end = i
    _ => ()
  }
  url[:end].to_owned()
}

///|
fn RuntimeContext::emit_settled(
  self : RuntimeContext,
  settled : SettledNav,
) -> Unit {
  if self.unsettled_holds > 0 {
    self.pending_settled = Some(settled)
    return
  }
  self.last_settled = settled
  self.pending_settled = None
  let s_snap : Array[(SettledNav) -> Unit] = []
  for _, cb in self.settled_listeners {
    s_snap.push(cb)
  }
  for cb in s_snap {
    cb(settled)
  }
}

///|
fn RuntimeContext::release_unsettled_hold(self : RuntimeContext) -> Unit {
  if self.unsettled_holds > 0 {
    self.unsettled_holds -= 1
  }
  if self.unsettled_holds == 0 {
    match self.pending_settled {
      Some(nav) => {
        self.pending_settled = None
        self.emit_settled(nav)
        self.mark_dirty()
      }
      None => ()
    }
  }
}

///|
/// Notify all subscribed router listeners that the URL changed (push / popstate).
pub fn RuntimeContext::notify_url(self : RuntimeContext, url : String) -> Unit {
  let prev = self.current_url
  self.current_url = url
  self.nav_index = self.nav_index + 1
  let settled : SettledNav = {
    url,
    from: prev,
    index: self.nav_index,
    quiet: false,
    scroll: true,
  }
  let snap : Array[(String) -> Unit] = []
  for _, cb in self.router_listeners {
    snap.push(cb)
  }
  for cb in snap {
    cb(url)
  }
  self.emit_settled(settled)
  self.mark_dirty()
}

///|
/// Rewrite the current entry URL via replace (`#11228`), with explicit `scroll` policy.
/// Same-pathname replaces rewrite `current_url` in place without bumping `nav_index`
/// and settle quietly (`quiet: true`).
pub fn RuntimeContext::notify_replace_with_scroll(
  self : RuntimeContext,
  url : String,
  scroll~ : Bool = false,
) -> Unit {
  let prev = self.current_url
  if url == prev {
    return
  }
  let same_path = url_pathname(url) == url_pathname(prev)
  self.current_url = url
  if !same_path {
    self.nav_index = self.nav_index + 1
  }
  let settled : SettledNav = {
    url,
    from: prev,
    index: self.nav_index,
    quiet: same_path,
    scroll: if same_path {
      scroll
    } else {
      true
    },
  }
  let snap : Array[(String) -> Unit] = []
  for _, cb in self.router_listeners {
    snap.push(cb)
  }
  for cb in snap {
    cb(url)
  }
  self.emit_settled(settled)
  self.mark_dirty()
}

///|
/// Rewrite the current entry URL via replace (`#11228`).
/// Same-pathname replaces rewrite `current_url` in place without bumping `nav_index`
/// and settle quietly (`quiet: true, scroll: false`).
pub fn RuntimeContext::notify_replace(
  self : RuntimeContext,
  url : String,
) -> Unit {
  self.notify_replace_with_scroll(url, scroll=false)
}

///|
/// Return the current URL tracked by this runtime.
pub fn RuntimeContext::current_url(self : RuntimeContext) -> String {
  self.current_url
}

///|
/// Return the number of recorded `MessageLog` entries.
pub fn RuntimeContext::log_count(self : RuntimeContext) -> Int32 {
  self.log.length()
}

///|
/// Return a snapshot copy of all recorded `MessageLog` entries.
pub fn RuntimeContext::log_entries(
  self : RuntimeContext,
) -> Array[MessageLogEntry] {
  let n = self.log.length()
  if self.log_head == 0 || n == 0 {
    return self.log.copy()
  }
  let out : Array[MessageLogEntry] = Array(capacity=n)
  for i = self.log_head; i < n; i = i + 1 {
    out.push(self.log[i])
  }
  for i = 0; i < self.log_head; i = i + 1 {
    out.push(self.log[i])
  }
  out
}

///|
/// Return the reactive `Graph` owned by this `RuntimeContext`.
pub fn RuntimeContext::graph(self : RuntimeContext) -> Graph {
  self.graph
}

///|
fn RuntimeContext::mark_dirty(self : RuntimeContext) -> Unit {
  match self.on_dirty {
    Some(cb) => cb()
    None => ()
  }
}

///|
fn RuntimeContext::record(
  self : RuntimeContext,
  path : String,
  kind : String,
  detail : String,
) -> Unit {
  let entry : MessageLogEntry = { path, kind, detail, }
  if self.log.length() < MAX_RUNTIME_LOG_ENTRIES {
    self.log.push(entry)
  } else {
    self.log[self.log_head] = entry
    self.log_head = (self.log_head + 1) % MAX_RUNTIME_LOG_ENTRIES
  }
  if !self.lifecycle_listeners.is_empty() {
    let snap : Array[(MessageLogEntry) -> Unit] = []
    for _, cb in self.lifecycle_listeners {
      snap.push(cb)
    }
    for cb in snap {
      cb(entry)
    }
  }
}

///|
/// Return `true` when running inside server-side rendering (`is_server=true`).
pub fn RuntimeContext::is_server(self : RuntimeContext) -> Bool {
  self.is_server_flag
}

///|
/// Return the root component instance path (`"root"` or `"/<comp_name>[<key>]"`).
pub fn RuntimeContext::root_path(
  self : RuntimeContext,
  comp_name : String,
) -> String {
  match self.root_key_opt {
    Some(k) => "/" + comp_name + "[" + k + "]"
    None => "root"
  }
}

///|
fn RuntimeContext::record_deferred_path(
  self : RuntimeContext,
  path : String,
) -> Unit {
  if !self.deferred_paths.contains(path) {
    self.deferred_paths.push(path)
  }
}

///|
/// Record a failure encountered during SSR (`Renderer.ServerFailure`).
pub fn RuntimeContext::record_ssr_failure(
  self : RuntimeContext,
  path : String,
  phase : String,
  message : String,
) -> Unit {
  self.ssr_failures.push((path, phase, message))
}

///|
/// Return all recorded SSR failures as `(path, phase, message)` tuples.
pub fn RuntimeContext::ssr_failures(
  self : RuntimeContext,
) -> Array[(String, String, String)] {
  self.ssr_failures.copy()
}

///|
/// Drain all queued async commands and query fetches on `moonbitlang/core/async` until quiescent.
pub async fn RuntimeContext::drain_async(
  self : RuntimeContext,
  sync_all : () -> Unit,
  budget~ : Int32 = 256,
) -> Unit {
  let mut steps = 0
  while steps < budget {
    sync_all()
    if self.pending_async.is_empty() {
      break
    }
    steps += 1
    let batch = self.pending_async.copy()
    self.pending_async.clear()
    @async.with_task_group(g => {
      for task in batch {
        g.spawn_bg(() => task())
      }
    })
  }
  sync_all()
}

///|
/// Drain queued async tasks up to `budget_ms` wall-clock deadline (`budget_ms=0` takes an immediate snapshot).
/// Returns `true` when quiescent, or `false` when the budget elapsed with tasks still in flight.
pub async fn RuntimeContext::drain_async_with_budget(
  self : RuntimeContext,
  sync_all : () -> Unit,
  budget_ms~ : Int32 = 500,
  max_steps~ : Int32 = 256,
) -> Bool {
  sync_all()
  if self.pending_async.is_empty() {
    return true
  }
  if budget_ms <= 0 {
    return false
  }
  let deadline = @async.now() + budget_ms.to_int64()
  let mut steps = 0
  while steps < max_steps {
    sync_all()
    if self.pending_async.is_empty() {
      return true
    }
    let rem = deadline - @async.now()
    if rem <= 0L {
      return false
    }
    let wait_ms : Int32 = if rem > 2_147_483_647L {
      2_147_483_647
    } else {
      rem.to_int()
    }
    steps += 1
    let batch = self.pending_async.copy()
    self.pending_async.clear()
    let completed = @async.with_timeout_opt(wait_ms, () => {
      @async.with_task_group(g => {
        for task in batch {
          g.spawn_bg(() => task())
        }
      })
    })
    match completed {
      Some(_) => ()
      None => {
        sync_all()
        return false
      }
    }
  }
  sync_all()
  self.pending_async.is_empty()
}

///|
/// Return whether any async command or query tasks are still queued on this runtime.
pub fn RuntimeContext::has_pending_async(self : RuntimeContext) -> Bool {
  !self.pending_async.is_empty()
}

///|
/// Export dehydrated JSON state (`models` + `"~query"`) for SSR.
pub fn RuntimeContext::export_state_json(
  self : RuntimeContext,
  root_model_json : Json?,
) -> Json {
  let mmap : Map[String, Json] = Map([])
  match root_model_json {
    Some(mj) => mmap["root"] = mj
    None => ()
  }
  self.export_state_json_with_models(mmap)
}

///|
/// Export dehydrated JSON state (`models` keyed by instance path + `"~query"`) for SSR.
pub fn RuntimeContext::export_state_json_with_models(
  self : RuntimeContext,
  models : Map[String, Json],
) -> Json {
  self.export_state_json_with_options(models)
}

///|
/// Export dehydrated JSON state with optional `"~static"`, `"~key"`, `"~deferred"`, and `"~props"`.
pub fn RuntimeContext::export_state_json_with_options(
  self : RuntimeContext,
  models : Map[String, Json],
  is_static~ : Bool = false,
  props_json? : Json,
) -> Json {
  let qmap : Map[String, Json] = Map([])
  for k, j in self.hydrated_queries {
    qmap[k] = j
  }
  let root : Map[String, Json] = Map([])
  root["models"] = Json::object(models)
  root["~query"] = Json::object(qmap)
  if is_static {
    root["~static"] = Json::boolean(true)
  }
  match self.root_key_opt {
    Some(k) => root["~key"] = Json::string(k)
    None => ()
  }
  if !self.deferred_paths.is_empty() {
    root["~deferred"] = Json::array(self.deferred_paths.map(Json::string))
  }
  match props_json {
    Some(pj) => root["~props"] = pj
    None => ()
  }
  Json::object(root)
}

///|
fn[Props, Model] eval_comp_queries(
  rt : RuntimeContext,
  comp_path : String,
  services : ServiceScope,
  cache : QueryCacheState,
  queries : ArrayView[CompQuery[Props, Model]],
  props : Props,
  model : Model,
  shared_env : Map[Int32, SharedProviderEntry],
  out_map : Map[String, Dyn],
) -> Unit {
  out_map.clear()
  let reads : SharedReads = { env: shared_env, }
  for q in queries {
    match (q.args_fn)(props, model, reads) {
      None => ()
      Some((args_str, args_dyn)) => {
        if rt.is_server_flag && !q.server {
          out_map[q.slot_name] = (q.pack_initial)()
          continue
        }
        let cache_key = q.query_id.to_string() + ":" + args_str
        let wire_key = q.query_name + ":" + args_str
        cache.query_ids[cache_key] = q.query_id
        if !q.reactivity_keys.is_empty() {
          cache.reactivity_keys[cache_key] = q.reactivity_keys
        }
        // Check hydrated SSR cache first (zero client refetch unless `~static` and non-Infinity staleTime!).
        if !cache.entries.contains(cache_key) {
          match rt.hydrated_queries.get(wire_key) {
            Some(hj) =>
              match q.decode_value {
                Some(dec) =>
                  match dec(hj) {
                    Some(ok_dyn) => {
                      let hydrate_stale = rt.hydrated_static &&
                        q.stale_time_ms >= 0L &&
                        q.stale_time_ms < 9223372036854775807L
                      cache.entries[cache_key] = {
                        result_dyn: (q.pack_success)(ok_dyn),
                        fetched_at_ms: @async.now(),
                        stale: hydrate_stale,
                        in_flight: false,
                        ok_json: Some(hj),
                      }
                      rt.hydrated_queries.remove(wire_key)
                    }
                    None => ()
                  }
                None => ()
              }
            None => ()
          }
        }
        // Check QueryPersistence next when not hydrated: restore persisted Success as stale!
        let active_persistence = services.get_persistence()
        if !cache.entries.contains(cache_key) && q.persist {
          match (active_persistence, q.decode_value) {
            (Some(ps), Some(dec)) =>
              match (ps.restore_json)(q.query_name, args_str) {
                Some((pj, ts)) =>
                  match dec(pj) {
                    Some(ok_dyn) =>
                      cache.entries[cache_key] = {
                        result_dyn: (q.pack_success)(ok_dyn),
                        fetched_at_ms: ts,
                        stale: true,
                        in_flight: false,
                        ok_json: Some(pj),
                      }
                    None => (ps.drop_entry)(q.query_name, args_str)
                  }
                None => ()
              }
            _ => ()
          }
        }
        let needs_fetch = match cache.entries.get(cache_key) {
          None => true
          Some(entry) =>
            if entry.in_flight {
              false
            } else if entry.stale {
              true
            } else if q.stale_time_ms > 0L &&
              @async.now() - entry.fetched_at_ms > q.stale_time_ms {
              true
            } else {
              false
            }
        }
        if needs_fetch {
          let prev_dyn : Dyn? = match cache.entries.get(cache_key) {
            Some(e) => Some(e.result_dyn)
            None => None
          }
          match services.get_query(q.query_id) {
            Some(Sync(run_sync)) => {
              let outcome = run_sync(args_dyn)
              let now = @async.now()
              let (res_dyn, ok_json) = match outcome {
                Ok(ok_dyn) => {
                  let j : Json? = match q.encode_value {
                    Some(enc) => enc(ok_dyn)
                    None => None
                  }
                  if q.persist {
                    match (active_persistence, j) {
                      (Some(ps), Some(val_json)) =>
                        (ps.save_success)(
                          q.query_name,
                          args_str,
                          val_json,
                          now,
                          !rt.visible_flag,
                        )
                      _ => ()
                    }
                  }
                  ((q.pack_success)(ok_dyn), j)
                }
                Err(err_dyn) => {
                  if rt.is_server_flag {
                    rt.record_ssr_failure(
                      comp_path,
                      "query",
                      "Query '" + q.query_name + "' failed during SSR",
                    )
                  }
                  ((q.pack_failure)(err_dyn, prev_dyn), None)
                }
              }
              cache.entries[cache_key] = {
                result_dyn: res_dyn,
                fetched_at_ms: now,
                stale: false,
                in_flight: false,
                ok_json,
              }
              if ok_json is Some(j) {
                rt.hydrated_queries[wire_key] = j
              }
            }
            Some(Async(run_async)) => {
              let loading_entry : QueryCacheEntry = {
                result_dyn: (q.pack_loading)(prev_dyn),
                fetched_at_ms: 0L,
                stale: false,
                in_flight: true,
                ok_json: None,
              }
              cache.entries[cache_key] = loading_entry
              rt.pending_async.push(() => {
                let outcome = run_async(args_dyn)
                let now = @async.now()
                let (res_dyn, ok_json) = match outcome {
                  Ok(ok_dyn) => {
                    let j : Json? = match q.encode_value {
                      Some(enc) => enc(ok_dyn)
                      None => None
                    }
                    if q.persist {
                      match (active_persistence, j) {
                        (Some(ps), Some(val_json)) =>
                          (ps.save_success)(
                            q.query_name,
                            args_str,
                            val_json,
                            now,
                            !rt.visible_flag,
                          )
                        _ => ()
                      }
                    }
                    ((q.pack_success)(ok_dyn), j)
                  }
                  Err(err_dyn) => {
                    if rt.is_server_flag {
                      rt.record_ssr_failure(
                        comp_path,
                        "query",
                        "Query '" + q.query_name + "' failed during SSR",
                      )
                    }
                    ((q.pack_failure)(err_dyn, prev_dyn), None)
                  }
                }
                cache.entries[cache_key] = {
                  result_dyn: res_dyn,
                  fetched_at_ms: now,
                  stale: false,
                  in_flight: false,
                  ok_json,
                }
                if ok_json is Some(j) {
                  rt.hydrated_queries[wire_key] = j
                }
                cache.rev += 1
                rt.mark_dirty()
              })
            }
            Some(Stream(start_stream)) =>
              if rt.is_server_flag {
                cache.entries[cache_key] = {
                  result_dyn: (q.pack_initial)(),
                  fetched_at_ms: 0L,
                  stale: false,
                  in_flight: false,
                  ok_json: None,
                }
              } else {
                match cache.stream_subs.get(cache_key) {
                  Some(stop_prev) => {
                    stop_prev()
                    cache.stream_subs.remove(cache_key)
                  }
                  None => ()
                }
                if !cache.entries.contains(cache_key) {
                  cache.entries[cache_key] = {
                    result_dyn: (q.pack_loading)(prev_dyn),
                    fetched_at_ms: 0L,
                    stale: false,
                    in_flight: true,
                    ok_json: None,
                  }
                } else {
                  match cache.entries.get(cache_key) {
                    Some(e) => e.stale = false
                    None => ()
                  }
                }
                let stop = start_stream(args_dyn, fn(outcome) {
                  let now = @async.now()
                  let cur_prev : Dyn? = match cache.entries.get(cache_key) {
                    Some(e) => Some(e.result_dyn)
                    None => None
                  }
                  let (res_dyn, ok_json) = match outcome {
                    Ok(ok_dyn) => {
                      let j : Json? = match q.encode_value {
                        Some(enc) => enc(ok_dyn)
                        None => None
                      }
                      if q.persist {
                        match (active_persistence, j) {
                          (Some(ps), Some(val_json)) =>
                            (ps.save_success)(
                              q.query_name,
                              args_str,
                              val_json,
                              now,
                              !rt.visible_flag,
                            )
                          _ => ()
                        }
                      }
                      ((q.pack_success)(ok_dyn), j)
                    }
                    Err(err_dyn) => ((q.pack_failure)(err_dyn, cur_prev), None)
                  }
                  cache.entries[cache_key] = {
                    result_dyn: res_dyn,
                    fetched_at_ms: now,
                    stale: false,
                    in_flight: false,
                    ok_json,
                  }
                  if ok_json is Some(j) {
                    rt.hydrated_queries[wire_key] = j
                  }
                  cache.rev += 1
                  rt.mark_dirty()
                })
                cache.stream_subs[cache_key] = stop
              }
            None =>
              if !cache.entries.contains(cache_key) {
                cache.entries[cache_key] = {
                  result_dyn: (q.pack_initial)(),
                  fetched_at_ms: 0L,
                  stale: false,
                  in_flight: false,
                  ok_json: None,
                }
              }
          }
        }
        match cache.entries.get(cache_key) {
          Some(entry) => {
            out_map[q.slot_name] = entry.result_dyn
            // Keep wire_key JSON synced for SSR export.
            if entry.ok_json is None {
              match (q.extract_ok_dyn)(entry.result_dyn) {
                Some(ok_dyn) =>
                  match q.encode_value {
                    Some(enc) => entry.ok_json = enc(ok_dyn)
                    None => ()
                  }
                None => ()
              }
            }
            match entry.ok_json {
              Some(j) => rt.hydrated_queries[wire_key] = j
              None => ()
            }
          }
          None => ()
        }
      }
    }
  }
}

///|
fn[Msg, R] run_issued_cmds(
  rt : RuntimeContext,
  services : ServiceScope,
  cache : QueryCacheState,
  path : String,
  cmds : ArrayView[IssuedCmd[Msg, R]],
  dispatch : (Msg) -> Unit,
  shared_env : Map[Int32, SharedProviderEntry],
) -> Unit {
  for cmd in cmds {
    if cmd.skip_on_server_flag && rt.is_server_flag {
      continue
    }
    match cmd.payload {
      InlineSync(name~, run~, ..) => {
        rt.record(path, "cmd", name)
        dispatch(run())
      }
      InlineAsync(name~, group_key~, mode~, run~) => {
        rt.record(path, "cmd", name)
        let run_key = path + ":" + group_key
        let gen = rt.active_switch_gen.get(run_key).unwrap_or(0) + 1
        rt.active_switch_gen[run_key] = gen
        rt.active_running[run_key] = true
        rt.pending_async.push(() => {
          let msg = run()
          rt.active_running[run_key] = false
          if mode != Switch || rt.active_switch_gen.get(run_key) == Some(gen) {
            dispatch(msg)
          }
        })
      }
      ServiceCall(
        service_id~,
        name~,
        group_key~,
        mode~,
        args_dyn~,
        on_success~,
        on_failure~,
        invalidates~,
        optimistic~,
      ) => {
        rt.record(path, "service", name)
        // Apply optimistic cache patches before execution, storing snapshots for rollback.
        let rollbacks : Array[(String, QueryCacheEntry?)] = []
        for p in optimistic {
          let ckey = p.query_id.to_string() + ":" + p.entry_key
          let prev = cache.entries.get(ckey)
          rollbacks.push((ckey, prev))
          let prev_dyn : Dyn? = match prev {
            Some(e) => Some(e.result_dyn)
            None => None
          }
          cache.entries[ckey] = {
            result_dyn: (p.apply_fn)(prev_dyn),
            fetched_at_ms: @async.now(),
            stale: false,
            in_flight: false,
            ok_json: None,
          }
          cache.rev += 1
        }
        let finish = fn(outcome : ServiceOutcome) {
          match outcome {
            Ok(ok_dyn) => {
              cache.invalidate_targets(invalidates)
              match on_success(ok_dyn) {
                Some(m) => dispatch(m)
                None => ()
              }
            }
            Err(err_dyn) => {
              for rb in rollbacks {
                match rb.1 {
                  Some(old_entry) => cache.entries[rb.0] = old_entry
                  None => cache.entries.remove(rb.0)
                }
              }
              cache.rev += 1
              match on_failure(err_dyn) {
                Some(m) => dispatch(m)
                None => ()
              }
            }
          }
        }
        match services.get_cmd(service_id) {
          Some(Sync(run_sync)) => finish(run_sync(args_dyn))
          Some(Async(run_async)) => {
            let run_key = path + ":" + group_key
            let gen = rt.active_switch_gen.get(run_key).unwrap_or(0) + 1
            rt.active_switch_gen[run_key] = gen
            rt.active_running[run_key] = true
            rt.pending_async.push(() => {
              let outcome = run_async(args_dyn)
              rt.active_running[run_key] = false
              if mode != Switch ||
                rt.active_switch_gen.get(run_key) == Some(gen) {
                finish(outcome)
              }
            })
          }
          Some(Stream(_)) | None => ()
        }
      }
      HostEffect(kind~, target~, arg~, on_done~) => {
        if rt.is_server_flag {
          continue
        }
        rt.record(path, "host", kind)
        let res = match kind {
          "router_push" | "router_replace" =>
            if is_dangerous_url(arg) {
              "blocked"
            } else {
              let att_kind = if kind == "router_push" {
                "push"
              } else {
                "replace"
              }
              if rt.check_router_blocked(att_kind, arg) {
                "blocked"
              } else {
                let r = match rt.host_effect_handler {
                  Some(h) => h(kind, target, arg)
                  None => "navigated"
                }
                if kind == "router_replace" {
                  rt.notify_replace(arg)
                } else {
                  rt.notify_url(arg)
                }
                r
              }
            }
          "router_back" | "router_forward" => {
            let att_kind = if kind == "router_back" {
              "back"
            } else {
              "forward"
            }
            if rt.check_router_blocked(att_kind, rt.current_url) {
              "blocked"
            } else {
              match rt.host_effect_handler {
                Some(h) => h(kind, target, arg)
                None => "navigated"
              }
            }
          }
          "router_patch_search" =>
            if target != "" &&
              url_pathname(rt.current_url) != url_pathname(target) {
              "stale"
            } else {
              let parsed_opt : Json? = Some(@json.parse(arg)) catch {
                _ => None
              }
              let pairs : Array[(String, String?)] = []
              let mut history_mode = "replace"
              let mut scroll_flag = false
              match parsed_opt {
                Some(Object(obj)) => {
                  match obj.get("history") {
                    Some(String(hm)) => history_mode = hm
                    _ => ()
                  }
                  match obj.get("scroll") {
                    Some(True) => scroll_flag = true
                    _ => ()
                  }
                  match obj.get("pairs") {
                    Some(Array(items)) =>
                      for item in items {
                        match item {
                          Array([String(k), String(v)]) =>
                            pairs.push((k, Some(v)))
                          Array([String(k), Null]) => pairs.push((k, None))
                          _ => ()
                        }
                      }
                    _ => ()
                  }
                }
                _ => ()
              }
              let next_url = apply_search_patch(rt.current_url, pairs)
              if rt.check_router_blocked(history_mode, next_url) {
                "blocked"
              } else {
                let host_kind = if history_mode == "push" {
                  "router_push"
                } else {
                  "router_patch_search_replace"
                }
                let host_target = if scroll_flag { "scroll" } else { "" }
                let r = match rt.host_effect_handler {
                  Some(h) => h(host_kind, host_target, next_url)
                  None => "navigated"
                }
                if history_mode == "push" {
                  rt.notify_url(next_url)
                } else {
                  rt.notify_replace_with_scroll(next_url, scroll=scroll_flag)
                }
                r
              }
            }
          _ =>
            match rt.host_effect_handler {
              Some(h) => h(kind, target, arg)
              None => "true"
            }
        }
        match on_done(res) {
          Some(m) => dispatch(m)
          None => ()
        }
      }
      SharedSend(slot_id~, slot_name~, msg_dyn~) => {
        rt.record(path, "shared", slot_name)
        match shared_env.get(slot_id) {
          Some(entry) => (entry.send_up)(msg_dyn)
          None => ()
        }
      }
    }
  }
}

///|
fn[Msg, R] reconcile_subs(
  rt : RuntimeContext,
  services : ServiceScope,
  active : Map[String, () -> Unit],
  desired : ArrayView[SubItem[Msg, R]],
  dispatch : (Msg) -> Unit,
) -> Unit {
  if rt.is_server_flag {
    return
  }
  let desired_keys : Map[String, Bool] = Map([])
  // Register unsettled holds first so a sibling RouterSettledSub in the same pass defers initial settlement (#11261).
  for sub in desired {
    if sub.kind is RouterUnsettledSub {
      desired_keys[sub.key] = true
      if !active.contains(sub.key) {
        rt.unsettled_holds += 1
        let released = Ref(false)
        active[sub.key] = () => {
          if !released.val {
            released.val = true
            rt.release_unsettled_hold()
          }
        }
      }
    }
  }
  for sub in desired {
    desired_keys[sub.key] = true
    if !active.contains(sub.key) {
      match sub.kind {
        SyncSub(start) => {
          let unsub = start(dispatch)
          active[sub.key] = unsub
        }
        AsyncSub(run) => {
          let cancelled = Ref(false)
          rt.pending_async.push(() => {
            run(fn(m) { if !cancelled.val { dispatch(m) } })
          })
          active[sub.key] = () => cancelled.val = true
        }
        ServiceSub(svc_id, raw_args, decode) =>
          match services.get_sub(svc_id) {
            Some(start) => {
              let unsub = start(raw_args, fn(raw_ev) {
                match decode(raw_ev) {
                  Some(m) => dispatch(m)
                  None => ()
                }
              })
              active[sub.key] = unsub
            }
            None => ()
          }
        RouterSub(on_url) => {
          let rid = alloc_id()
          rt.router_listeners[rid] = fn(url) {
            match on_url(url) {
              Some(m) => dispatch(m)
              None => ()
            }
          }
          active[sub.key] = () => rt.router_listeners.remove(rid)
        }
        RouterBlockedSub(on_blocked) => {
          let bid = alloc_id()
          let was_empty = rt.router_blockers.is_empty()
          rt.router_blockers[bid] = fn(att) {
            match on_blocked(att) {
              Some(m) => dispatch(m)
              None => ()
            }
          }
          if was_empty {
            match rt.on_blocked_change {
              Some(cb) => cb(true)
              None => ()
            }
          }
          let released = Ref(false)
          active[sub.key] = () => {
            if !released.val {
              released.val = true
              rt.router_blockers.remove(bid)
              if rt.router_blockers.is_empty() {
                match rt.on_blocked_change {
                  Some(cb) => cb(false)
                  None => ()
                }
              }
            }
          }
        }
        RouterSettledSub(on_settled) => {
          let sid = alloc_id()
          rt.settled_listeners[sid] = fn(nav) { dispatch(on_settled(nav)) }
          active[sub.key] = () => rt.settled_listeners.remove(sid)
          // Replay latest settled navigation immediately unless a Router.unsettled hold is active (#11261).
          if rt.unsettled_holds > 0 {
            if rt.pending_settled is None {
              rt.pending_settled = Some(rt.last_settled)
            }
          } else {
            dispatch(on_settled(rt.last_settled))
          }
        }
        RouterUnsettledSub => ()
      }
    }
  }
  let to_remove : Array[String] = []
  for k, _ in active {
    if !desired_keys.contains(k) {
      to_remove.push(k)
    }
  }
  for k in to_remove {
    match active.get(k) {
      Some(stop) => stop()
      None => ()
    }
    active.remove(k)
  }
}

///|
priv struct BoundLiveEntry {
  instance_key : String
  inst : ChildInstance
  mut parked : Bool
  mut placed : Bool
}

///|
/// Build the emit-up wrapper handed to a `child_on`/`child` instance: maps the
/// child's erased event through the *current* `on_emit` and dispatches into
/// the parent. Shared by first mount and by reconciliation updates of an
/// existing instance (see `ChildInstance::update_emit_fn`).
fn[Msg] make_child_emit_up(
  on_emit : (Dyn) -> Msg?,
  dispatch : (Msg) -> Unit,
) -> (Dyn) -> Unit {
  fn(ev_dyn) {
    match on_emit(ev_dyn) {
      Some(parent_msg) => dispatch(parent_msg)
      None => ()
    }
  }
}

///|
/// Bound-child variant of `make_child_emit_up`: emissions raised while a
/// child is still mounting (synchronously inside `init`) are buffered into
/// `deferred_msgs` instead of dispatching re-entrantly, then flushed by
/// `sync_bound_children` once the instance is stored in `bound_map`.
fn[Msg] make_bound_emit_up(
  on_emit : (Dyn) -> Msg?,
  mounting : Ref[Bool],
  deferred_msgs : Array[Msg],
  dispatch : (Msg) -> Unit,
) -> (Dyn) -> Unit {
  fn(ev_dyn) {
    match on_emit(ev_dyn) {
      Some(parent_msg) =>
        if mounting.val {
          deferred_msgs.push(parent_msg)
        } else {
          dispatch(parent_msg)
        }
      None => ()
    }
  }
}

///|
/// Effective key for one `Child` within a single parent render pass.
/// Convention (positional identity): the first occurrence of
/// (`comp_name`, `key`) keeps `key` unchanged; the nth repeat (n >= 2) gets
/// `#n` appended to the key (`""` -> `"#2"`, `"k"` -> `"k#2"`), skipping any
/// suffix already taken by an explicit key earlier in the same pass.
///
/// `#` is reserved in explicit keys: the `#n` suffix space belongs to this
/// auto-suffixing, so an explicit key literally containing `#` may be
/// silently renamed — e.g. after a duplicate `"k"` has taken `"k#2"`, a
/// later explicit `"k#2"` in the same pass is renamed `"k#2#2"`. Do not use
/// `#` in declared child keys. The
/// effective key is used both as the reconciliation map key and (via
/// `ChildMount::mount_fn`) inside the child's `instance_path`, so duplicate
/// siblings get distinct instances, paths, and `h.id()`s. No assert/abort:
/// duplicates are valid (e.g. repeated unkeyed children) and simply receive
/// positional identities. Note the trade-off: inserting/reordering siblings
/// shifts later duplicates' positional identities (and their state).
fn effective_child_key(
  comp_name : String,
  key : String,
  seen_keys : Map[String, Bool],
) -> (String, String) {
  let mut eff_key = key
  let mut ckey = comp_name + "[" + eff_key + "]"
  let mut n = 1
  while seen_keys.contains(ckey) {
    n += 1
    eff_key = key + "#" + n.to_string()
    ckey = comp_name + "[" + eff_key + "]"
  }
  (eff_key, ckey)
}

///|
/// What probe-first reconciliation may do with an existing child instance
/// when a new spec for the same identity arrives (shared by the Child path
/// in `render_vnode_with_children` and the bound-child path in
/// `sync_bound_children`):
///
/// - `Refresh`: the instance accepts the new props — install the new
///   emit wrapper FIRST, then update props (latest closure wins, and a
///   synchronous emission during the props sync reaches it).
/// - `Remount`: the instance rejects the new props AND remount was opted
///   in on either side (retained instance's flag OR the new spec's flag,
///   carried from the new comp at construction) — dispose and remount
///   fresh with the new props/emit.
/// - `Retain`: the instance rejects the new props and neither side opted
///   in — touch NEITHER props NOR emit. Installing the new wrapper here
///   is B4: it unpacks events with the NEW comp's fresh `ev_slot`, while
///   the retained instance emits packed with the OLD comp's `ev_slot`,
///   so every event would silently fail to unpack and be dropped. This
///   is the common create-component-per-render case (`reactive_dyn` /
///   `reactive_scoped` mint a new comp — new `props_slot` AND `ev_slot` —
///   on every parent render), so retained instances keep their
///   mount-time props and emit handler exactly as before 0.5.5.
priv enum ChildReconcileAction {
  Refresh
  Remount
  Retain
}

///|
fn child_reconcile_action(
  inst : ChildInstance,
  spec_remount_on_props_mismatch : Bool,
  props_dyn : Dyn,
) -> ChildReconcileAction {
  if (inst.accepts_props)(props_dyn) {
    Refresh
  } else if inst.remount_on_props_mismatch || spec_remount_on_props_mismatch {
    Remount
  } else {
    Retain
  }
}

///|
fn bound_lookup_key(slot_name : String, item_key : String?) -> String {
  match item_key {
    None => "s:" + slot_name
    Some(k) => "m:" + slot_name + "\u{0}" + k
  }
}

///|
fn[Props, Model, Msg, R] sync_bound_children(
  rt : RuntimeContext,
  parent_path : String,
  decls : ArrayView[CompChild[Props, Model, Msg, R]],
  model : Model,
  props : Props,
  dispatch : (Msg) -> Unit,
  bound_map : Map[String, BoundLiveEntry],
  shared_env : Map[Int32, SharedProviderEntry],
  cache : QueryCacheState,
  services : ServiceScope,
) -> Unit {
  if decls.is_empty() && bound_map.is_empty() {
    return
  }
  let prev_shared = rt.current_shared
  let prev_cache = rt.current_cache
  let prev_services = rt.current_services
  rt.current_shared = shared_env
  rt.current_cache = cache
  rt.current_services = services
  let desired : Map[String, Bool] = Map([])
  // Buffer emissions triggered synchronously during child `init` until `bound_map[lkey]` is stored,
  // preventing re-entrant double-mounts when a bound child emits during init (#11276).
  let mounting = Ref(true)
  let deferred_msgs : Array[Msg] = []
  // Duplicate-key auto-suffixing (see `effective_child_key`) is intentionally
  // NOT applied on this path: `BoundPlace` lookup is by (slot_name, item_key)
  // with no positional occurrence at the `place(...)` site, so a suffixed
  // instance would be unreachable. Repeated specs for one slot/key reconcile
  // onto the single live instance (latest props/`on_emit` win), and
  // `bind_child_many` keys are expected to be unique per slot.
  for decl in decls {
    let specs = (decl.eval)(model, props)
    for spec in specs {
      let lkey = bound_lookup_key(spec.slot_name, spec.item_key)
      desired[lkey] = true
      // Path segment appended to the reconciling `parent_path` by the
      // bound `mount_fn` (see `BoundChildSpec`): `"~slot[key]"`, or
      // `"~slot"` when neither item nor instance key is present.
      let bound_segment = match spec.item_key {
        Some(k) => "~" + spec.slot_name + "[" + k + "]"
        None =>
          if spec.instance_key != "" {
            "~" + spec.slot_name + "[" + spec.instance_key + "]"
          } else {
            "~" + spec.slot_name
          }
      }
      match bound_map.get(lkey) {
        Some(existing) if existing.instance_key == spec.instance_key => {
          // Probe FIRST (see `child_reconcile_action`): only an instance
          // that accepts the new props gets the emit refresh (same wrapper
          // construction as creation, preserving deferred-while-mounting)
          // before the props update, so a synchronous emission during the
          // props sync reaches the latest `on_emit`. On rejection with no
          // opt-in on either side, neither emit nor props are touched — the
          // retained instance keeps emitting through its mount-time wrapper,
          // whose `ev_slot` matches the slot it packs events with (B4).
          let emit_up = make_bound_emit_up(
            spec.on_emit,
            mounting,
            deferred_msgs,
            dispatch,
          )
          match
            child_reconcile_action(
              existing.inst,
              spec.remount_on_props_mismatch,
              spec.props_dyn,
            ) {
            Refresh => {
              (existing.inst.update_emit_fn)(emit_up)
              ignore((existing.inst.update_props)(spec.props_dyn))
            }
            Retain => ()
            Remount => {
              // Props-probe rejection with opt-in on either side: a
              // different component definition reconciled under the same
              // slot/key. Dispose the stale instance and remount fresh
              // (init emissions stay deferred via `emit_up`).
              (existing.inst.dispose_fn)()
              let inst = (spec.mount_fn)(
                spec.props_dyn,
                emit_up,
                rt,
                parent_path,
                bound_segment,
              )
              bound_map[lkey] = {
                instance_key: spec.instance_key,
                inst,
                parked: false,
                placed: false,
              }
            }
          }
        }
        old_opt => {
          match old_opt {
            Some(old) => (old.inst.dispose_fn)()
            None => ()
          }
          let inst = (spec.mount_fn)(
            spec.props_dyn,
            make_bound_emit_up(spec.on_emit, mounting, deferred_msgs, dispatch),
            rt,
            parent_path,
            bound_segment,
          )
          bound_map[lkey] = {
            instance_key: spec.instance_key,
            inst,
            parked: false,
            placed: false,
          }
        }
      }
    }
  }
  let removed : Array[String] = []
  for k, _ in bound_map {
    if !desired.contains(k) {
      removed.push(k)
    }
  }
  for k in removed {
    match bound_map.get(k) {
      Some(entry) => (entry.inst.dispose_fn)()
      None => ()
    }
    bound_map.remove(k)
  }
  rt.current_shared = prev_shared
  rt.current_cache = prev_cache
  rt.current_services = prev_services
  mounting.val = false
  for msg in deferred_msgs {
    dispatch(msg)
  }
}

///|
fn reset_bound_placements(bound_map : Map[String, BoundLiveEntry]) -> Unit {
  for _, entry in bound_map {
    entry.placed = false
  }
}

///|
fn finalize_bound_placements(bound_map : Map[String, BoundLiveEntry]) -> Unit {
  for _, entry in bound_map {
    if !entry.placed && !entry.parked {
      (entry.inst.park_fn)()
      entry.parked = true
    }
  }
}

///|
let empty_rendered_dyn_attrs : Array[(String, () -> String)] = []

///|
let empty_rendered_props : Array[(String, PropValue)] = []

///|
let empty_bound_events : Array[
  (String, PreventDefault, (DomEventPayload) -> Unit),
] = []

///|
let empty_rendered_children : Array[RenderedNode] = []

///|
let empty_rfragment : RenderedNode = RFragment(empty_rendered_children)

///|
fn ensure_seen_keys(r : Ref[Map[String, Bool]?]) -> Map[String, Bool] {
  match r.val {
    Some(m) => m
    None => {
      let m : Map[String, Bool] = Map([])
      r.val = Some(m)
      m
    }
  }
}

///|
fn make_comment_marker_node(text : String) -> RenderedNode {
  RElement(
    tag="!--",
    key=None,
    ref_name=None,
    attrs=[("data", text)],
    dyn_attrs=empty_rendered_dyn_attrs,
    props=empty_rendered_props,
    events=empty_bound_events,
    children=empty_rendered_children,
  )
}

///|
fn[Msg] render_vnode_with_children(
  rt : RuntimeContext,
  // Instance path of the component whose view produced `node`: the
  // reconciling parent handed to `ChildMount::mount_fn`. Threaded
  // unchanged through elements/fragments/bound fallbacks — only a
  // component instance boundary (a child's own `render_fn`) changes it.
  parent_path : String,
  node : VNode[Msg],
  dispatch : (Msg) -> Unit,
  children_map : Map[String, ChildInstance],
  bound_map : Map[String, BoundLiveEntry],
  seen_keys : Ref[Map[String, Bool]?],
  shared_env : Map[Int32, SharedProviderEntry],
  cache : QueryCacheState,
  services : ServiceScope,
) -> RenderedNode {
  match node {
    Empty => REmpty
    Text(s) => RText(s)
    DynText(g) => RDynText(g)
    Fragment(items) => {
      if items.is_empty() {
        return empty_rfragment
      }
      let out : Array[RenderedNode] = Array(capacity=items.length())
      for item in items {
        out.push(
          render_vnode_with_children(
            rt, parent_path, item, dispatch, children_map, bound_map, seen_keys,
            shared_env, cache, services,
          ),
        )
      }
      RFragment(out)
    }
    Element(
      tag~,
      key~,
      ref_name~,
      attrs~,
      dyn_attrs~,
      props~,
      events~,
      children~,
    ) => {
      let bound_events : Array[
        (String, PreventDefault, (DomEventPayload) -> Unit),
      ] = if events.is_empty() {
        empty_bound_events
      } else {
        let out_ev : Array[(String, PreventDefault, (DomEventPayload) -> Unit)] = Array(
          capacity=events.length(),
        )
        for ev in events {
          let handler = ev.handler
          let pd = ev.prevent_default
          out_ev.push(
            (
              ev.event,
              pd,
              fn(payload) {
                if pd == Always {
                  payload.mark_default_prevented()
                }
                match handler(payload) {
                  Some(m) => {
                    if pd == WhenHandled {
                      payload.mark_default_prevented()
                    }
                    dispatch(m)
                  }
                  None => ()
                }
              },
            ),
          )
        }
        out_ev
      }
      let out_children : Array[RenderedNode] = if children.is_empty() {
        empty_rendered_children
      } else {
        let arr : Array[RenderedNode] = Array(capacity=children.length())
        for c in children {
          arr.push(
            render_vnode_with_children(
              rt, parent_path, c, dispatch, children_map, bound_map, seen_keys, shared_env,
              cache, services,
            ),
          )
        }
        arr
      }
      RElement(
        tag~,
        key~,
        ref_name~,
        attrs~,
        dyn_attrs~,
        props~,
        events=bound_events,
        children=out_children,
      )
    }
    Child(cm) => {
      // Positional de-duplication: repeated (comp_name, key) within this
      // parent pass get `#n`-suffixed effective keys (see
      // `effective_child_key`), propagated into `instance_path` via mount_fn.
      let sk = ensure_seen_keys(seen_keys)
      let (eff_key, ckey) = effective_child_key(cm.comp_name, cm.key, sk)
      sk[ckey] = true
      let prev_shared = rt.current_shared
      let prev_cache = rt.current_cache
      let prev_services = rt.current_services
      rt.current_shared = shared_env
      rt.current_cache = cache
      rt.current_services = services
      let inst = match children_map.get(ckey) {
        Some(existing) => {
          // Probe FIRST (see `child_reconcile_action`): only an instance
          // that accepts the new props gets the emit refresh (same wrapper
          // construction as creation) before the props update, so a
          // synchronous emission during the props sync reaches the newest
          // `on_emit` closure. On rejection with no opt-in on either side,
          // neither emit nor props are touched — the retained instance
          // keeps emitting through its mount-time wrapper, whose
          // `ev_slot` matches the slot it packs events with (B4).
          let emit_up = make_child_emit_up(cm.on_emit, dispatch)
          match
            child_reconcile_action(
              existing,
              cm.remount_on_props_mismatch,
              cm.props_dyn,
            ) {
            Refresh => {
              (existing.update_emit_fn)(emit_up)
              ignore((existing.update_props)(cm.props_dyn))
              existing
            }
            Retain => existing
            Remount => {
              // Props-probe rejection with opt-in on either side: a
              // different component definition reconciled under the same
              // comp_name+key. Dispose the stale instance and remount
              // fresh with the new props.
              (existing.dispose_fn)()
              let created = (cm.mount_fn)(
                cm.props_dyn,
                emit_up,
                rt,
                parent_path,
                eff_key,
              )
              children_map[ckey] = created
              created
            }
          }
        }
        None => {
          let created = (cm.mount_fn)(
            cm.props_dyn,
            make_child_emit_up(cm.on_emit, dispatch),
            rt,
            parent_path,
            eff_key,
          )
          children_map[ckey] = created
          created
        }
      }
      let out = (inst.render_fn)()
      rt.current_shared = prev_shared
      rt.current_cache = prev_cache
      rt.current_services = prev_services
      out
    }
    BoundPlace(slot_name~, item_key~, fallback~) => {
      let lkey = bound_lookup_key(slot_name, item_key)
      match bound_map.get(lkey) {
        Some(entry) => {
          entry.placed = true
          if entry.parked {
            (entry.inst.unpark_fn)()
            entry.parked = false
          }
          let prev_shared = rt.current_shared
          let prev_cache = rt.current_cache
          let prev_services = rt.current_services
          rt.current_shared = shared_env
          rt.current_cache = cache
          rt.current_services = services
          let out = (entry.inst.render_fn)()
          rt.current_shared = prev_shared
          rt.current_cache = prev_cache
          rt.current_services = prev_services
          out
        }
        None =>
          match fallback {
            Some(fb) =>
              render_vnode_with_children(
                rt, parent_path, fb, dispatch, children_map, bound_map, seen_keys,
                shared_env, cache, services,
              )
            None => REmpty
          }
      }
    }
    ClientOnly(key~, fallback~, child~) => {
      let sk = ensure_seen_keys(seen_keys)
      let (_, ckey) = effective_child_key("~client_only", key, sk)
      sk[ckey] = true
      let dpath = parent_path + "/" + ckey
      if rt.is_server_flag {
        rt.record_deferred_path(dpath)
        let fb_rendered = render_vnode_with_children(
          rt, parent_path, fallback, dispatch, children_map, bound_map, seen_keys,
          shared_env, cache, services,
        )
        RFragment([
          make_comment_marker_node("$d:" + dpath),
          fb_rendered,
          make_comment_marker_node("/$d:" + dpath),
        ])
      } else {
        let child_rendered = render_vnode_with_children(
          rt, parent_path, child, dispatch, children_map, bound_map, seen_keys, shared_env,
          cache, services,
        )
        if rt.hydrated_deferred.contains(dpath) {
          rt.hydrated_deferred.remove(dpath)
          RFragment([
            make_comment_marker_node("$d:" + dpath),
            child_rendered,
            make_comment_marker_node("/$d:" + dpath),
          ])
        } else {
          child_rendered
        }
      }
    }
  }
}

///|
fn prune_unseen_children(
  children_map : Map[String, ChildInstance],
  seen_keys_ref : Ref[Map[String, Bool]?],
) -> Unit {
  if children_map.is_empty() {
    return
  }
  match seen_keys_ref.val {
    None => {
      for _, inst in children_map {
        (inst.dispose_fn)()
      }
      children_map.clear()
    }
    Some(seen_keys) => {
      let mut dropped : Array[String]? = None
      for k, _ in children_map {
        if !seen_keys.contains(k) {
          match dropped {
            Some(arr) => arr.push(k)
            None => dropped = Some([k])
          }
        }
      }
      match dropped {
        Some(arr) =>
          for k in arr {
            match children_map.get(k) {
              Some(inst) => (inst.dispose_fn)()
              None => ()
            }
            children_map.remove(k)
          }
        None => ()
      }
    }
  }
}

///|
fn[Model, Msg] init_shared_providers(
  rt : RuntimeContext,
  base_shared : Map[Int32, SharedProviderEntry],
  shares : ArrayView[SharedBinding[Model, Msg]],
  init_model : Model,
  dispatch : (Msg) -> Unit,
) -> (Map[Int32, SharedProviderEntry], Array[(Model) -> Unit]) {
  let env : Map[Int32, SharedProviderEntry] = Map([])
  for k, v in base_shared {
    env[k] = v
  }
  let syncs : Array[(Model) -> Unit] = []
  for b in shares {
    let (entry, sync_fn) = (b.init_provider)(rt, init_model, dispatch)
    env[b.slot_id] = entry
    syncs.push(sync_fn)
  }
  (env, syncs)
}

///|
fn[Props, Model, R] mount_hosted_providers(
  rt : RuntimeContext,
  host_path : String,
  base_shared : Map[Int32, SharedProviderEntry],
  providers : ArrayView[ProviderEntry[Props, Model, R]],
  host_props : Props,
  host_model : Model,
  cache : QueryCacheState,
  services : ServiceScope,
) -> (
  Map[Int32, SharedProviderEntry],
  Array[ChildInstance],
  Array[(Props, Model) -> Unit],
) {
  let mut env : Map[Int32, SharedProviderEntry] = Map([])
  for k, v in base_shared {
    env[k] = v
  }
  let instances : Array[ChildInstance] = []
  let updaters : Array[(Props, Model) -> Unit] = []
  if providers.is_empty() {
    return (env, instances, updaters)
  }
  let prev_cache = rt.current_cache
  let prev_services = rt.current_services
  rt.current_cache = cache
  rt.current_services = services
  for p in providers {
    let (inst, next_env, updater) = (p.mount_provider)(
      host_props, host_model, rt, host_path, env,
    )
    env = next_env
    instances.push(inst)
    updaters.push(updater)
  }
  rt.current_cache = prev_cache
  rt.current_services = prev_services
  (env, instances, updaters)
}

///|
fn[Props, Model, Msg, R] mount_comp_instance(
  comp : UiComp[Props, Model, Msg, R],
  props_dyn : Dyn,
  emit_up : ((Dyn) -> Unit)?,
  rt : RuntimeContext,
  path : String,
) -> ChildInstance {
  mount_comp_instance_with_shared(comp, props_dyn, emit_up, rt, path).0
}

///|
fn[Msg] make_queued_dispatcher(
  disposed : Ref[Bool],
  handle_one : (Msg) -> Unit,
) -> (Msg) -> Unit {
  let in_dispatch : Ref[Bool] = { val: false, }
  let pending_msgs : Array[Msg?] = []
  fn(first_msg) {
    if disposed.val {
      return
    }
    pending_msgs.push(Some(first_msg))
    if in_dispatch.val {
      return
    }
    in_dispatch.val = true
    defer {
      in_dispatch.val = false
      pending_msgs.clear()
    }
    let mut head = 0
    while head < pending_msgs.length() && !disposed.val {
      let slot = pending_msgs[head]
      pending_msgs[head] = None
      head += 1
      match slot {
        Some(msg) => handle_one(msg)
        None => ()
      }
    }
  }
}

///|
fn[Props, Model, Msg, R] mount_comp_instance_with_shared(
  comp : UiComp[Props, Model, Msg, R],
  props_dyn : Dyn,
  _emit_up : ((Dyn) -> Unit)?,
  rt : RuntimeContext,
  path : String,
) -> (ChildInstance, Map[Int32, SharedProviderEntry]) {
  let (my_services, owns_cache) = rt.scope_layers(comp.layers)
  let my_cache = if owns_cache {
    QueryCacheState::new()
  } else {
    rt.current_cache
  }
  let init_props = match comp.props_slot.unpack(props_dyn) {
    Some(p) => p
    None => abort("mount_comp_instance props type mismatch")
  }
  let props_ref : Ref[Props] = Ref(init_props)
  let queries_map : Map[String, Dyn] = Map([])
  let children_map : Map[String, ChildInstance] = Map([])
  let bound_map : Map[String, BoundLiveEntry] = Map([])
  let active_subs : Map[String, () -> Unit] = Map([])
  let dispatch_ref : Ref[(Msg) -> Unit] = Ref(fn(_) { () })
  let dirty : Ref[Bool] = Ref(true)
  let last_shared_rev : Ref[Int32] = Ref(-1)
  let last_query_rev : Ref[Int32] = Ref(-1)
  let cached_render : Ref[RenderedNode?] = Ref(None)
  let hydrated_m : Model? = match
    (rt.hydrated_models.get(path), comp.model_codec) {
    (Some(j), Some(codec)) => Some(codec.decode(j)) catch { _ => None }
    _ => None
  }
  let (
    comp_owner,
    (
      init_cmds,
      model_sig,
      my_shared,
      share_syncs,
      provider_insts,
      provider_updaters,
    ),
  ) = rt.graph.root(fn() {
    let (init_model, init_cmds) = match hydrated_m {
      Some(m) => (m, [])
      None => comp.run_init(init_props)
    }
    let model_sig : Signal[Model] = rt.graph.signal_with(init_model, same=(_, _) => {
      false
    })
    let (after_providers, provider_insts, provider_updaters) = mount_hosted_providers(
      rt,
      path,
      rt.current_shared,
      comp.providers,
      init_props,
      init_model,
      my_cache,
      my_services,
    )
    let (my_shared, share_syncs) = init_shared_providers(
      rt,
      after_providers,
      comp.shares,
      init_model,
      fn(m) { (dispatch_ref.val)(m) },
    )
    (
      init_cmds, model_sig, my_shared, share_syncs, provider_insts, provider_updaters,
    )
  })
  let sync_bound = () => {
    sync_bound_children(
      rt,
      path,
      comp.children,
      model_sig.peek(),
      props_ref.val,
      fn(m) { (dispatch_ref.val)(m) },
      bound_map,
      my_shared,
      my_cache,
      my_services,
    )
  }
  let sync_queries = () => {
    for pinst in provider_insts {
      (pinst.sync_queries_fn)()
    }
    eval_comp_queries(
      rt,
      path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    for _, child in children_map {
      (child.sync_queries_fn)()
    }
    for _, bentry in bound_map {
      (bentry.inst.sync_queries_fn)()
    }
  }
  let sync_self_queries = () => {
    for pinst in provider_insts {
      (pinst.sync_queries_fn)()
    }
    eval_comp_queries(
      rt,
      path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    for _, bentry in bound_map {
      if !bentry.placed {
        (bentry.inst.sync_queries_fn)()
      }
    }
  }
  let sync_subs = () => {
    for pinst in provider_insts {
      (pinst.sync_subs_fn)()
    }
    match comp.subs_fn {
      Some(sf) =>
        reconcile_subs(
          rt,
          my_services,
          active_subs,
          sf(model_sig.peek(), props_ref.val),
          fn(m) { (dispatch_ref.val)(m) },
        )
      None => ()
    }
    for _, child in children_map {
      (child.sync_subs_fn)()
    }
    for _, bentry in bound_map {
      (bentry.inst.sync_subs_fn)()
    }
  }
  let child_disposed : Ref[Bool] = { val: false, }
  let synced_after_props : Ref[Bool] = Ref(false)
  let synced_shared_rev : Ref[Int32] = Ref(-1)
  let synced_query_rev : Ref[Int32] = Ref(-1)
  dispatch_ref.val = make_queued_dispatcher(child_disposed, fn(msg) {
    rt.record(path, "msg", comp.name)
    dirty.val = true
    synced_after_props.val = false
    eval_comp_queries(
      rt,
      path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    let (next_model, cmds) = comp.run_update(
      props_ref.val,
      model_sig.peek(),
      msg,
      queries_map,
    )
    ignore(model_sig.set(next_model))
    for upd in provider_updaters {
      upd(props_ref.val, next_model)
    }
    for sf in share_syncs {
      sf(next_model)
    }
    sync_bound()
    sync_queries()
    sync_subs()
    rt.mark_dirty()
    run_issued_cmds(
      rt,
      my_services,
      my_cache,
      path,
      cmds,
      fn(m) { (dispatch_ref.val)(m) },
      my_shared,
    )
  })
  sync_bound()
  sync_queries()
  sync_subs()
  run_issued_cmds(
    rt,
    my_services,
    my_cache,
    path,
    init_cmds,
    fn(m) { (dispatch_ref.val)(m) },
    my_shared,
  )
  let inst : ChildInstance = {
    remount_on_props_mismatch: comp.remount_on_props_mismatch,
    accepts_props: fn(next_p_dyn) {
      match comp.props_slot.unpack(next_p_dyn) {
        Some(_) => true
        None => false
      }
    },
    // Non-emitting component: emit-handler updates are a no-op.
    update_emit_fn: fn(_) { () },
    update_props: fn(next_p_dyn) {
      match comp.props_slot.unpack(next_p_dyn) {
        Some(p) => {
          let unchanged = match comp.props_eq {
            Some(eq) => eq(props_ref.val, p)
            None => false
          }
          props_ref.val = p
          if !unchanged {
            dirty.val = true
            for upd in provider_updaters {
              upd(p, model_sig.peek())
            }
            sync_bound()
            sync_self_queries()
            sync_subs()
            synced_after_props.val = true
            synced_shared_rev.val = rt.shared_rev
            synced_query_rev.val = my_cache.rev
          }
          true
        }
        // Different props definition under the same name+key: signal
        // unpack failure via `false` (the reconciler normally probes with
        // `accepts_props` first). Remounts only when either this instance
        // or the new spec opted in (`remount_on_props_mismatch`); otherwise
        // the instance is retained with its old props AND mount-time emit
        // handler both untouched.
        None => false
      }
    },
    render_fn: () => {
      match (comp.props_eq, cached_render.val) {
        (Some(_), Some(cached)) if !dirty.val &&
          last_shared_rev.val == rt.shared_rev &&
          last_query_rev.val == my_cache.rev => return cached
        _ => ()
      }
      let t0 = if rt.on_slow_phase is Some(_) { @async.now() } else { 0L }
      if synced_after_props.val &&
        synced_shared_rev.val == rt.shared_rev &&
        synced_query_rev.val == my_cache.rev {
        synced_after_props.val = false
      } else {
        synced_after_props.val = false
        sync_bound()
        sync_self_queries()
      }
      let vn = comp.run_view_internal(
        props_ref.val,
        model_sig.peek(),
        queries_map,
        my_shared,
        instance_path=path,
      )
      if !bound_map.is_empty() {
        reset_bound_placements(bound_map)
      }
      let seen : Ref[Map[String, Bool]?] = { val: None, }
      let rendered = render_vnode_with_children(
        rt,
        path,
        vn.raw,
        fn(m) { (dispatch_ref.val)(m) },
        children_map,
        bound_map,
        seen,
        my_shared,
        my_cache,
        my_services,
      )
      if !children_map.is_empty() {
        prune_unseen_children(children_map, seen)
      }
      if !bound_map.is_empty() {
        finalize_bound_placements(bound_map)
      }
      dirty.val = false
      last_shared_rev.val = rt.shared_rev
      last_query_rev.val = my_cache.rev
      cached_render.val = Some(rendered)
      rt.report_phase(path, "render", t0)
      rendered
    },
    park_fn: () => {
      comp_owner.park()
      for _, c in children_map {
        (c.park_fn)()
      }
      for _, bentry in bound_map {
        if bentry.placed && !bentry.parked {
          (bentry.inst.park_fn)()
        }
      }
    },
    unpark_fn: () => {
      comp_owner.unpark()
      for _, c in children_map {
        (c.unpark_fn)()
      }
      for _, bentry in bound_map {
        if bentry.placed && !bentry.parked {
          (bentry.inst.unpark_fn)()
        }
      }
    },
    dispose_fn: () => {
      child_disposed.val = true
      for _, stop in active_subs {
        stop()
      }
      active_subs.clear()
      for _, c in children_map {
        (c.dispose_fn)()
      }
      children_map.clear()
      for _, bentry in bound_map {
        (bentry.inst.dispose_fn)()
      }
      bound_map.clear()
      for pinst in provider_insts {
        (pinst.dispose_fn)()
      }
      if owns_cache {
        my_cache.dispose()
      }
      comp_owner.dispose()
    },
    sync_queries_fn: sync_queries,
    sync_subs_fn: sync_subs,
    export_models_fn: fn(out_models) {
      for pinst in provider_insts {
        (pinst.export_models_fn)(out_models)
      }
      match comp.model_codec {
        Some(codec) => out_models[path] = codec.encode(model_sig.peek())
        None => ()
      }
      for _, c in children_map {
        (c.export_models_fn)(out_models)
      }
      for _, bentry in bound_map {
        (bentry.inst.export_models_fn)(out_models)
      }
    },
    restore_models_fn: fn(models_map) {
      for pinst in provider_insts {
        (pinst.restore_models_fn)(models_map)
      }
      match (comp.model_codec, models_map.get(path)) {
        (Some(codec), Some(j)) => {
          let decoded : Model? = Some(codec.decode(j)) catch { _ => None }
          match decoded {
            Some(m) => {
              ignore(model_sig.set(m))
              for sf in share_syncs {
                sf(m)
              }
              dirty.val = true
            }
            None => ()
          }
        }
        _ => ()
      }
      for _, c in children_map {
        (c.restore_models_fn)(models_map)
      }
      for _, bentry in bound_map {
        (bentry.inst.restore_models_fn)(models_map)
      }
    },
    collect_head_fn: () => {
      let entries : Array[HeadEntry] = []
      match comp.head_fn {
        Some(hf) =>
          for e in hf(model_sig.peek(), props_ref.val) {
            entries.push(e)
          }
        None => ()
      }
      match comp.head_with_reads_fn {
        Some(hwr) => {
          let reads : SharedReads = { env: my_shared, }
          for e in hwr(model_sig.peek(), props_ref.val, reads) {
            entries.push(e)
          }
        }
        None => ()
      }
      let children : Array[HeadTreeNode] = []
      for pinst in provider_insts {
        children.push((pinst.collect_head_fn)())
      }
      for _, c in children_map {
        children.push((c.collect_head_fn)())
      }
      for _, bentry in bound_map {
        if bentry.placed {
          children.push((bentry.inst.collect_head_fn)())
        }
      }
      { path, entries, children, }
    },
  }
  (inst, my_shared)
}

///|
fn[Props, Model, Msg, Ev, R] mount_emit_instance(
  comp : UiEmitComp[Props, Model, Msg, Ev, R],
  props_dyn : Dyn,
  emit_up : (Dyn) -> Unit,
  rt : RuntimeContext,
  path : String,
) -> ChildInstance {
  let (my_services, owns_cache) = rt.scope_layers(comp.layers)
  let my_cache = if owns_cache {
    QueryCacheState::new()
  } else {
    rt.current_cache
  }
  let init_props = match comp.props_slot.unpack(props_dyn) {
    Some(p) => p
    None => abort("mount_emit_instance props type mismatch")
  }
  // Emit handler indirection: reconciliation replaces this cell on every
  // re-render (`update_emit_fn` below), so events emitted after mount reach
  // the parent's latest `on_emit` closure instead of the mount-time one.
  let emit_ref : Ref[(Dyn) -> Unit] = Ref(emit_up)
  let props_ref : Ref[Props] = Ref(init_props)
  let queries_map : Map[String, Dyn] = Map([])
  let children_map : Map[String, ChildInstance] = Map([])
  let bound_map : Map[String, BoundLiveEntry] = Map([])
  let active_subs : Map[String, () -> Unit] = Map([])
  let dispatch_ref : Ref[(Msg) -> Unit] = Ref(fn(_) { () })
  let dirty : Ref[Bool] = Ref(true)
  let last_shared_rev : Ref[Int32] = Ref(-1)
  let last_query_rev : Ref[Int32] = Ref(-1)
  let cached_render : Ref[RenderedNode?] = Ref(None)
  let hydrated_m : Model? = match
    (rt.hydrated_models.get(path), comp.model_codec) {
    (Some(j), Some(codec)) => Some(codec.decode(j)) catch { _ => None }
    _ => None
  }
  let (comp_owner, (init_cmds, init_events, model_sig, my_shared, share_syncs)) = rt.graph.root(fn() {
      let (init_model, init_cmds, init_events) = match hydrated_m {
        Some(m) => (m, [], [])
        None => {
          let init_step = (comp.init_fn)({
            props_val: init_props,
            phantom_m: None,
            phantom_msg: None,
            phantom_ev: None,
            phantom_r: None,
          })
          let m = match init_step.model {
            Some(m) => m
            None => abort("UiEmitComp::init must call ctx.set(model)")
          }
          (m, init_step.cmds, init_step.events)
        }
      }
      let model_sig : Signal[Model] = rt.graph.signal_with(init_model, same=(
        _,
        _,
      ) => false)
      let (my_shared, share_syncs) = init_shared_providers(
        rt,
        rt.current_shared,
        comp.shares,
        init_model,
        fn(m) { (dispatch_ref.val)(m) },
      )
      (init_cmds, init_events, model_sig, my_shared, share_syncs)
    },
  )
  let sync_bound = () => {
    sync_bound_children(
      rt,
      path,
      comp.children,
      model_sig.peek(),
      props_ref.val,
      fn(m) { (dispatch_ref.val)(m) },
      bound_map,
      my_shared,
      my_cache,
      my_services,
    )
  }
  let sync_queries = () => {
    eval_comp_queries(
      rt,
      path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    for _, child in children_map {
      (child.sync_queries_fn)()
    }
    for _, bentry in bound_map {
      (bentry.inst.sync_queries_fn)()
    }
  }
  let sync_self_queries = () => {
    eval_comp_queries(
      rt,
      path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    for _, bentry in bound_map {
      if !bentry.placed {
        (bentry.inst.sync_queries_fn)()
      }
    }
  }
  let sync_subs = () => {
    match comp.subs_fn {
      Some(sf) =>
        reconcile_subs(
          rt,
          my_services,
          active_subs,
          sf(model_sig.peek(), props_ref.val),
          fn(m) { (dispatch_ref.val)(m) },
        )
      None => ()
    }
    for _, child in children_map {
      (child.sync_subs_fn)()
    }
    for _, bentry in bound_map {
      (bentry.inst.sync_subs_fn)()
    }
  }
  let child_disposed : Ref[Bool] = { val: false, }
  let synced_after_props : Ref[Bool] = Ref(false)
  let synced_shared_rev : Ref[Int32] = Ref(-1)
  let synced_query_rev : Ref[Int32] = Ref(-1)
  dispatch_ref.val = make_queued_dispatcher(child_disposed, fn(msg) {
    rt.record(path, "msg", comp.name)
    dirty.val = true
    synced_after_props.val = false
    eval_comp_queries(
      rt,
      path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    let step = (comp.update_fn)(
      {
        props_val: props_ref.val,
        model_val: model_sig.peek(),
        queries_map,
        phantom_msg: None,
        phantom_ev: None,
        phantom_r: None,
      },
      msg,
    )
    match step.model {
      Some(next) => {
        ignore(model_sig.set(next))
        for sf in share_syncs {
          sf(next)
        }
      }
      None => ()
    }
    sync_bound()
    sync_queries()
    sync_subs()
    for ev in step.events {
      (emit_ref.val)(comp.ev_slot.pack(ev))
    }
    rt.mark_dirty()
    run_issued_cmds(
      rt,
      my_services,
      my_cache,
      path,
      step.cmds,
      fn(m) { (dispatch_ref.val)(m) },
      my_shared,
    )
  })
  sync_bound()
  sync_queries()
  sync_subs()
  for ev in init_events {
    (emit_ref.val)(comp.ev_slot.pack(ev))
  }
  run_issued_cmds(
    rt,
    my_services,
    my_cache,
    path,
    init_cmds,
    fn(m) { (dispatch_ref.val)(m) },
    my_shared,
  )
  {
    remount_on_props_mismatch: comp.remount_on_props_mismatch,
    accepts_props: fn(next_p_dyn) {
      match comp.props_slot.unpack(next_p_dyn) {
        Some(_) => true
        None => false
      }
    },
    update_emit_fn: fn(next_emit_up) { emit_ref.val = next_emit_up },
    update_props: fn(next_p_dyn) {
      match comp.props_slot.unpack(next_p_dyn) {
        Some(p) => {
          let unchanged = match comp.props_eq {
            Some(eq) => eq(props_ref.val, p)
            None => false
          }
          props_ref.val = p
          if !unchanged {
            dirty.val = true
            sync_bound()
            sync_self_queries()
            sync_subs()
            synced_after_props.val = true
            synced_shared_rev.val = rt.shared_rev
            synced_query_rev.val = my_cache.rev
          }
          true
        }
        // Different props definition under the same name+key: signal
        // unpack failure via `false` (the reconciler normally probes with
        // `accepts_props` first). Remounts only when either this instance
        // or the new spec opted in (`remount_on_props_mismatch`); otherwise
        // the instance is retained with its old props AND mount-time emit
        // handler both untouched.
        None => false
      }
    },
    render_fn: () => {
      match (comp.props_eq, cached_render.val) {
        (Some(_), Some(cached)) if !dirty.val &&
          last_shared_rev.val == rt.shared_rev &&
          last_query_rev.val == my_cache.rev => return cached
        _ => ()
      }
      let t0 = if rt.on_slow_phase is Some(_) { @async.now() } else { 0L }
      if synced_after_props.val &&
        synced_shared_rev.val == rt.shared_rev &&
        synced_query_rev.val == my_cache.rev {
        synced_after_props.val = false
      } else {
        synced_after_props.val = false
        sync_bound()
        sync_self_queries()
      }
      let h : ViewCtx[Props] = {
        props_val: props_ref.val,
        instance_path: path,
        queries_map,
        running_cmds: Map([]),
        shared_env: my_shared,
      }
      let vn = (comp.view_fn)(h, model_sig.peek())
      if !bound_map.is_empty() {
        reset_bound_placements(bound_map)
      }
      let seen : Ref[Map[String, Bool]?] = { val: None, }
      let rendered = render_vnode_with_children(
        rt,
        path,
        vn.raw,
        fn(m) { (dispatch_ref.val)(m) },
        children_map,
        bound_map,
        seen,
        my_shared,
        my_cache,
        my_services,
      )
      if !children_map.is_empty() {
        prune_unseen_children(children_map, seen)
      }
      if !bound_map.is_empty() {
        finalize_bound_placements(bound_map)
      }
      dirty.val = false
      last_shared_rev.val = rt.shared_rev
      last_query_rev.val = my_cache.rev
      cached_render.val = Some(rendered)
      rt.report_phase(path, "render", t0)
      rendered
    },
    park_fn: () => {
      comp_owner.park()
      for _, c in children_map {
        (c.park_fn)()
      }
      for _, bentry in bound_map {
        if bentry.placed && !bentry.parked {
          (bentry.inst.park_fn)()
        }
      }
    },
    unpark_fn: () => {
      comp_owner.unpark()
      for _, c in children_map {
        (c.unpark_fn)()
      }
      for _, bentry in bound_map {
        if bentry.placed && !bentry.parked {
          (bentry.inst.unpark_fn)()
        }
      }
    },
    dispose_fn: () => {
      child_disposed.val = true
      for _, stop in active_subs {
        stop()
      }
      active_subs.clear()
      for _, c in children_map {
        (c.dispose_fn)()
      }
      children_map.clear()
      for _, bentry in bound_map {
        (bentry.inst.dispose_fn)()
      }
      bound_map.clear()
      if owns_cache {
        my_cache.dispose()
      }
      comp_owner.dispose()
    },
    sync_queries_fn: sync_queries,
    sync_subs_fn: sync_subs,
    export_models_fn: fn(out_models) {
      match comp.model_codec {
        Some(codec) => out_models[path] = codec.encode(model_sig.peek())
        None => ()
      }
      for _, c in children_map {
        (c.export_models_fn)(out_models)
      }
      for _, bentry in bound_map {
        (bentry.inst.export_models_fn)(out_models)
      }
    },
    restore_models_fn: fn(models_map) {
      match (comp.model_codec, models_map.get(path)) {
        (Some(codec), Some(j)) => {
          let decoded : Model? = Some(codec.decode(j)) catch { _ => None }
          match decoded {
            Some(m) => {
              ignore(model_sig.set(m))
              for sf in share_syncs {
                sf(m)
              }
              dirty.val = true
            }
            None => ()
          }
        }
        _ => ()
      }
      for _, c in children_map {
        (c.restore_models_fn)(models_map)
      }
      for _, bentry in bound_map {
        (bentry.inst.restore_models_fn)(models_map)
      }
    },
    collect_head_fn: () => {
      let entries : Array[HeadEntry] = []
      match comp.head_fn {
        Some(hf) =>
          for e in hf(model_sig.peek(), props_ref.val) {
            entries.push(e)
          }
        None => ()
      }
      match comp.head_with_reads_fn {
        Some(hwr) => {
          let reads : SharedReads = { env: my_shared, }
          for e in hwr(model_sig.peek(), props_ref.val, reads) {
            entries.push(e)
          }
        }
        None => ()
      }
      let children : Array[HeadTreeNode] = []
      for _, c in children_map {
        children.push((c.collect_head_fn)())
      }
      for _, bentry in bound_map {
        if bentry.placed {
          children.push((bentry.inst.collect_head_fn)())
        }
      }
      { path, entries, children, }
    },
  }
}

///|
/// Mounted root component tree shared across `UiHtml` SSR, `UiTesting` `TestHost`, and `UiDom`.
pub struct MountedTree[Model, Msg] {
  priv rt : RuntimeContext
  priv get_model : () -> Model
  priv send_msg : (Msg) -> Unit
  priv set_props_dyn : (Dyn) -> Unit
  priv render_fn : () -> RenderedNode
  priv sync_all_fn : () -> Unit
  priv sync_subs_fn : () -> Unit
  priv dispose_fn : () -> Unit
  priv export_state_fn : () -> Json
  priv export_state_with_opts_fn : (Bool, Json?) -> Json
  priv restore_state_fn : (Json) -> Bool
  priv resolve_head_fn : () -> ResolvedHead
}

///|
/// Mount a requirement-free `UiComp[Props, Model, Msg, NoEnv]` onto `rt` with initial `props`.
pub fn[Props, Model, Msg] MountedTree::mount(
  comp : UiComp[Props, Model, Msg, NoEnv],
  props : Props,
  rt : RuntimeContext,
) -> MountedTree[Model, Msg] {
  let root_path = rt.root_path(comp.name)
  let (my_services, owns_cache) = rt.scope_layers(comp.layers)
  let my_cache = if owns_cache { QueryCacheState::new() } else { rt.root_cache }
  let props_ref : Ref[Props] = Ref(props)
  let queries_map : Map[String, Dyn] = Map([])
  let children_map : Map[String, ChildInstance] = Map([])
  let bound_map : Map[String, BoundLiveEntry] = Map([])
  let active_subs : Map[String, () -> Unit] = Map([])
  let dispatch_ref : Ref[(Msg) -> Unit] = Ref(fn(_) { () })
  let hydrated_m : Model? = match
    (rt.hydrated_models.get(root_path), comp.model_codec) {
    (Some(j), Some(codec)) => Some(codec.decode(j)) catch { _ => None }
    _ => None
  }
  let init_t0 = if rt.on_slow_phase is Some(_) { @async.now() } else { 0L }
  let (
    root_owner,
    (
      init_cmds,
      model_sig,
      my_shared,
      share_syncs,
      provider_insts,
      provider_updaters,
    ),
  ) = rt.graph.root(fn() {
    let (init_model, init_cmds) = match hydrated_m {
      Some(m) => (m, [])
      None => comp.run_init(props)
    }
    let model_sig : Signal[Model] = rt.graph.signal_with(init_model, same=(_, _) => {
      false
    })
    let (after_providers, provider_insts, provider_updaters) = mount_hosted_providers(
      rt,
      root_path,
      rt.root_shared,
      comp.providers,
      props,
      init_model,
      my_cache,
      my_services,
    )
    let (my_shared, share_syncs) = init_shared_providers(
      rt,
      after_providers,
      comp.shares,
      init_model,
      fn(m) { (dispatch_ref.val)(m) },
    )
    (
      init_cmds, model_sig, my_shared, share_syncs, provider_insts, provider_updaters,
    )
  })
  rt.report_phase(root_path, "init", init_t0)
  let sync_bound = () => {
    sync_bound_children(
      rt,
      root_path,
      comp.children,
      model_sig.peek(),
      props_ref.val,
      fn(m) { (dispatch_ref.val)(m) },
      bound_map,
      my_shared,
      my_cache,
      my_services,
    )
  }
  let sync_queries = () => {
    for pinst in provider_insts {
      (pinst.sync_queries_fn)()
    }
    eval_comp_queries(
      rt,
      root_path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    for _, child in children_map {
      (child.sync_queries_fn)()
    }
    for _, bentry in bound_map {
      (bentry.inst.sync_queries_fn)()
    }
  }
  let sync_self_queries = () => {
    for pinst in provider_insts {
      (pinst.sync_queries_fn)()
    }
    eval_comp_queries(
      rt,
      root_path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    for _, bentry in bound_map {
      if !bentry.placed {
        (bentry.inst.sync_queries_fn)()
      }
    }
  }
  let sync_subs = () => {
    for pinst in provider_insts {
      (pinst.sync_subs_fn)()
    }
    match comp.subs_fn {
      Some(sf) =>
        reconcile_subs(
          rt,
          my_services,
          active_subs,
          sf(model_sig.peek(), props_ref.val),
          fn(m) { (dispatch_ref.val)(m) },
        )
      None => ()
    }
    for _, child in children_map {
      (child.sync_subs_fn)()
    }
    for _, bentry in bound_map {
      (bentry.inst.sync_subs_fn)()
    }
  }
  let root_disposed : Ref[Bool] = { val: false, }
  dispatch_ref.val = make_queued_dispatcher(root_disposed, fn(msg) {
    let upd_t0 = if rt.on_slow_phase is Some(_) { @async.now() } else { 0L }
    eval_comp_queries(
      rt,
      root_path,
      my_services,
      my_cache,
      comp.queries,
      props_ref.val,
      model_sig.peek(),
      my_shared,
      queries_map,
    )
    let (next_model, cmds) = comp.run_update(
      props_ref.val,
      model_sig.peek(),
      msg,
      queries_map,
    )
    ignore(model_sig.set(next_model))
    for upd in provider_updaters {
      upd(props_ref.val, next_model)
    }
    for sf in share_syncs {
      sf(next_model)
    }
    sync_bound()
    sync_queries()
    sync_subs()
    rt.report_phase(root_path, "update", upd_t0)
    rt.record(root_path, "msg", comp.name)
    rt.mark_dirty()
    run_issued_cmds(
      rt,
      my_services,
      my_cache,
      root_path,
      cmds,
      fn(m) { (dispatch_ref.val)(m) },
      my_shared,
    )
  })
  sync_bound()
  sync_queries()
  sync_subs()
  run_issued_cmds(
    rt,
    my_services,
    my_cache,
    root_path,
    init_cmds,
    fn(m) { (dispatch_ref.val)(m) },
    my_shared,
  )
  let render_fn = () => {
    let ren_t0 = if rt.on_slow_phase is Some(_) { @async.now() } else { 0L }
    sync_bound()
    sync_self_queries()
    let vn = comp.run_view_internal(
      props_ref.val,
      model_sig.peek(),
      queries_map,
      my_shared,
      instance_path=root_path,
    )
    if !bound_map.is_empty() {
      reset_bound_placements(bound_map)
    }
    let seen : Ref[Map[String, Bool]?] = { val: None, }
    let rendered = render_vnode_with_children(
      rt,
      root_path,
      vn.raw,
      fn(m) { (dispatch_ref.val)(m) },
      children_map,
      bound_map,
      seen,
      my_shared,
      my_cache,
      my_services,
    )
    if !children_map.is_empty() {
      prune_unseen_children(children_map, seen)
    }
    if !bound_map.is_empty() {
      finalize_bound_placements(bound_map)
    }
    rt.report_phase(root_path, "render", ren_t0)
    rendered
  }
  {
    rt,
    get_model: () => model_sig.peek(),
    send_msg: fn(m) { (dispatch_ref.val)(m) },
    set_props_dyn: fn(next_p_dyn) {
      match comp.props_slot.unpack(next_p_dyn) {
        Some(next_p) => {
          let unchanged = match comp.props_eq {
            Some(eq) => eq(props_ref.val, next_p)
            None => false
          }
          props_ref.val = next_p
          if !unchanged {
            for upd in provider_updaters {
              upd(next_p, model_sig.peek())
            }
            sync_bound()
            sync_queries()
            sync_subs()
            rt.mark_dirty()
          }
        }
        None => ()
      }
    },
    render_fn,
    sync_all_fn: () => {
      sync_bound()
      sync_queries()
      sync_subs()
    },
    sync_subs_fn: sync_subs,
    dispose_fn: () => {
      root_disposed.val = true
      for _, stop in active_subs {
        stop()
      }
      active_subs.clear()
      for _, c in children_map {
        (c.dispose_fn)()
      }
      children_map.clear()
      for _, bentry in bound_map {
        (bentry.inst.dispose_fn)()
      }
      bound_map.clear()
      for pinst in provider_insts {
        (pinst.dispose_fn)()
      }
      my_cache.dispose()
      if owns_cache {
        rt.root_cache.dispose()
      }
      rt.flush_persisted_queries()
      root_owner.dispose()
    },
    export_state_fn: () => {
      let all_models : Map[String, Json] = Map([])
      for pinst in provider_insts {
        (pinst.export_models_fn)(all_models)
      }
      match comp.model_codec {
        Some(codec) => all_models[root_path] = codec.encode(model_sig.peek())
        None => ()
      }
      for _, c in children_map {
        (c.export_models_fn)(all_models)
      }
      for _, bentry in bound_map {
        (bentry.inst.export_models_fn)(all_models)
      }
      rt.export_state_json_with_models(all_models)
    },
    export_state_with_opts_fn: fn(is_static, props_json) {
      let all_models : Map[String, Json] = Map([])
      for pinst in provider_insts {
        (pinst.export_models_fn)(all_models)
      }
      match comp.model_codec {
        Some(codec) => all_models[root_path] = codec.encode(model_sig.peek())
        None => ()
      }
      for _, c in children_map {
        (c.export_models_fn)(all_models)
      }
      for _, bentry in bound_map {
        (bentry.inst.export_models_fn)(all_models)
      }
      rt.export_state_json_with_options(all_models, is_static~, props_json?)
    },
    restore_state_fn: fn(snapshot) {
      match snapshot {
        Object(root_obj) =>
          match root_obj.get("models") {
            Some(Object(models_map)) => {
              let mut restored = false
              for pinst in provider_insts {
                (pinst.restore_models_fn)(models_map)
              }
              match (comp.model_codec, models_map.get(root_path)) {
                (Some(codec), Some(j)) => {
                  let decoded : Model? = Some(codec.decode(j)) catch {
                    _ => None
                  }
                  match decoded {
                    Some(m) => {
                      ignore(model_sig.set(m))
                      for sf in share_syncs {
                        sf(m)
                      }
                      restored = true
                    }
                    None => ()
                  }
                }
                _ => ()
              }
              for _, c in children_map {
                (c.restore_models_fn)(models_map)
              }
              for _, bentry in bound_map {
                (bentry.inst.restore_models_fn)(models_map)
              }
              if restored {
                sync_bound()
                sync_queries()
                sync_subs()
                rt.mark_dirty()
              }
              restored
            }
            _ => false
          }
        _ => false
      }
    },
    resolve_head_fn: () => {
      let entries : Array[HeadEntry] = []
      match comp.head_fn {
        Some(hf) =>
          for e in hf(model_sig.peek(), props_ref.val) {
            entries.push(e)
          }
        None => ()
      }
      match comp.head_with_reads_fn {
        Some(hwr) => {
          let reads : SharedReads = { env: my_shared, }
          for e in hwr(model_sig.peek(), props_ref.val, reads) {
            entries.push(e)
          }
        }
        None => ()
      }
      let children : Array[HeadTreeNode] = []
      for pinst in provider_insts {
        children.push((pinst.collect_head_fn)())
      }
      for _, c in children_map {
        children.push((c.collect_head_fn)())
      }
      for _, bentry in bound_map {
        if bentry.placed {
          children.push((bentry.inst.collect_head_fn)())
        }
      }
      merge_head_tree({ path: root_path, entries, children, })
    },
  }
}

///|
/// Update the root component's `Props` in place without remounting or losing model/child state.
pub fn[Props, Model, Msg] MountedTree::set_props(
  self : MountedTree[Model, Msg],
  comp : UiComp[Props, Model, Msg, NoEnv],
  props : Props,
) -> Unit {
  (self.set_props_dyn)(comp.props_slot.pack(props))
}

///|
/// Restore root and mounted child models from a JSON state snapshot produced by `export_state_json`.
/// Returns `true` when the root model was decoded and restored via its `Codec[Model]`.
pub fn[Model, Msg] MountedTree::restore_state_json(
  self : MountedTree[Model, Msg],
  snapshot : Json,
) -> Bool {
  (self.restore_state_fn)(snapshot)
}

///|
/// Read the current root `Model`.
pub fn[Model, Msg] MountedTree::model(self : MountedTree[Model, Msg]) -> Model {
  (self.get_model)()
}

///|
/// Dispatch a typed `Msg` to the root component.
pub fn[Model, Msg] MountedTree::send(
  self : MountedTree[Model, Msg],
  msg : Msg,
) -> Unit {
  (self.send_msg)(msg)
}

///|
/// Render the current `RenderedNode` tree.
pub fn[Model, Msg] MountedTree::render(
  self : MountedTree[Model, Msg],
) -> RenderedNode {
  (self.render_fn)()
}

///|
/// Drain all scheduled async commands and queries on `moonbitlang/core/async`.
pub async fn[Model, Msg] MountedTree::settle(
  self : MountedTree[Model, Msg],
  budget~ : Int32 = 256,
) -> Unit {
  self.rt.drain_async(self.sync_all_fn, budget~)
}

///|
/// Drain scheduled async tasks up to `budget_ms` wall-clock deadline (`budget_ms=0` takes an immediate snapshot).
/// Interleaves `render()` between async rounds so newly revealed child queries also settle within the budget.
pub async fn[Model, Msg] MountedTree::settle_with_budget(
  self : MountedTree[Model, Msg],
  budget_ms~ : Int32 = 500,
  max_steps~ : Int32 = 256,
) -> Bool {
  ignore(self.render())
  (self.sync_all_fn)()
  if !self.rt.has_pending_async() {
    return true
  }
  if budget_ms <= 0 {
    return false
  }
  let deadline = @async.now() + budget_ms.to_int64()
  let mut steps = 0
  while steps < max_steps {
    ignore(self.render())
    (self.sync_all_fn)()
    if !self.rt.has_pending_async() {
      return true
    }
    let rem64 = deadline - @async.now()
    if rem64 <= 0L {
      return false
    }
    let rem : Int32 = if rem64 > 2_147_483_647L {
      2_147_483_647
    } else {
      rem64.to_int()
    }
    steps += 1
    let settled_step = self.rt.drain_async_with_budget(
      self.sync_all_fn,
      budget_ms=rem,
      max_steps=1,
    )
    if !settled_step {
      return false
    }
  }
  ignore(self.render())
  (self.sync_all_fn)()
  !self.rt.has_pending_async()
}

///|
/// Reconcile active subscriptions across the mounted component tree.
pub fn[Model, Msg] MountedTree::sync_subs(
  self : MountedTree[Model, Msg],
) -> Unit {
  (self.sync_subs_fn)()
}

///|
/// Export dehydrated JSON state (`models` + `"~query"`) for SSR.
pub fn[Model, Msg] MountedTree::export_state_json(
  self : MountedTree[Model, Msg],
) -> Json {
  (self.export_state_fn)()
}

///|
/// Export dehydrated JSON state with optional `"~static"`, `"~key"`, `"~deferred"`, and `"~props"`.
pub fn[Model, Msg] MountedTree::export_state_json_with_options(
  self : MountedTree[Model, Msg],
  is_static~ : Bool = false,
  props_json? : Json,
) -> Json {
  (self.export_state_with_opts_fn)(is_static, props_json)
}

///|
/// Dispose all active subscriptions and child component trees.
pub fn[Model, Msg] MountedTree::dispose(self : MountedTree[Model, Msg]) -> Unit {
  (self.dispose_fn)()
}

///|
/// Fold and return the active component tree's `ResolvedHead` (`Head.merge` / `HtmlHead.merge`).
pub fn[Model, Msg] MountedTree::resolved_head(
  self : MountedTree[Model, Msg],
) -> ResolvedHead {
  (self.resolve_head_fn)()
}

///|
/// Access the underlying `RuntimeContext`.
pub fn[Model, Msg] MountedTree::runtime(
  self : MountedTree[Model, Msg],
) -> RuntimeContext {
  self.rt
}

///|
/// Host-neutral component logic without a view (`effect/ui/Component.Definition.logic` `#713`).
/// Test directly with `to_comp()` in `Story`, or attach any host view (Web `UiHtml` or Native `UiNative`) via `with_view`.
pub struct CompLogic[Props, Model, Msg, R] {
  priv name : String
  priv init : (InitCtx[Props, Model, Msg, R]) -> UpdateStep[Model, Msg, R]
  priv update : (UpdateCtx[Props, Model, Msg, R], Msg) -> UpdateStep[
    Model,
    Msg,
    R,
  ]
  priv subscriptions : ((Model, Props) -> Array[SubItem[Msg, R]])?
  priv head : ((Model, Props) -> Array[HeadEntry])?
  priv head_with_reads : ((Model, Props, SharedReads) -> Array[HeadEntry])?
  priv queries : Array[CompQuery[Props, Model]]?
  priv shares : Array[SharedBinding[Model, Msg]]?
  priv children : Array[CompChild[Props, Model, Msg, R]]?
  priv props_eq : ((Props, Props) -> Bool)?
  priv model_codec : Codec[Model]?
}

///|
/// Define host-neutral component logic (`CompLogic`) reusable across Web and Native hosts.
pub fn[Props, Model, Msg, R] CompLogic::make(
  name : String,
  init~ : (InitCtx[Props, Model, Msg, R]) -> UpdateStep[Model, Msg, R],
  update~ : (UpdateCtx[Props, Model, Msg, R], Msg) -> UpdateStep[Model, Msg, R],
  subscriptions? : (Model, Props) -> Array[SubItem[Msg, R]],
  head? : (Model, Props) -> Array[HeadEntry],
  head_with_reads? : (Model, Props, SharedReads) -> Array[HeadEntry],
  queries? : ArrayView[CompQuery[Props, Model]],
  shares? : ArrayView[SharedBinding[Model, Msg]],
  children? : ArrayView[CompChild[Props, Model, Msg, R]],
  props_eq? : (Props, Props) -> Bool,
  model_codec? : Codec[Model],
) -> CompLogic[Props, Model, Msg, R] {
  {
    name,
    init,
    update,
    subscriptions,
    head,
    head_with_reads,
    queries: queries.map(fn(xs) { xs.to_owned() }),
    shares: shares.map(fn(xs) { xs.to_owned() }),
    children: children.map(fn(xs) { xs.to_owned() }),
    props_eq,
    model_codec,
  }
}

///|
/// Attach a host-specific `view` function to this `CompLogic`, producing a mountable `UiComp`.
pub fn[Props, Model, Msg, R] CompLogic::with_view(
  self : CompLogic[Props, Model, Msg, R],
  view : (ViewCtx[Props], Model) -> ViewNode[Msg, R],
) -> UiComp[Props, Model, Msg, R] {
  UiComp::make(
    self.name,
    init=self.init,
    update=self.update,
    view~,
    subscriptions?=self.subscriptions,
    head?=self.head,
    head_with_reads?=self.head_with_reads,
    queries?=self.queries.map(fn(xs) { xs[:] }),
    shares?=self.shares.map(fn(xs) { xs[:] }),
    children?=self.children.map(fn(xs) { xs[:] }),
    props_eq?=self.props_eq,
    model_codec?=self.model_codec,
  )
}

///|
/// Convert this `CompLogic` into a headless `UiComp` with an empty view (ideal for `Story` testing).
pub fn[Props, Model, Msg, R] CompLogic::to_comp(
  self : CompLogic[Props, Model, Msg, R],
) -> UiComp[Props, Model, Msg, R] {
  self.with_view(fn(_h, _m) { ViewNode::empty() })
}
