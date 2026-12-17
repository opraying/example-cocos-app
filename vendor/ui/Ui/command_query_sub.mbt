/// - **Overlay**: raii-async — Typed Commands (`CmdDef`/`CmdService`/`CmdMode`), declarative SWR Queries (`QueryKey`/`BoundQuery`/`QuerySlot`/`CompQuery`), and keyed Subscriptions (`SubItem`).

///|
/// Concurrency policy for Commands sharing the same group key.
#derive(Eq, Debug)
pub(all) enum CmdMode {
  Concurrent
  Switch
  Queue
}

///|
pub impl Show for CmdMode with fn output(self, logger) {
  let label = match self {
    Concurrent => "concurrent"
    Switch => "switch"
    Queue => "queue"
  }
  logger.write_string(label)
}

///|
/// Target of a query cache invalidation triggered when a `CmdService` succeeds.
#derive(Eq, Debug)
pub(all) enum QueryTarget {
  AllEntries(Int32)
  SingleEntry(Int32, String)
  ReactivityKey(String)
}

///|
/// Construct a `QueryTarget` invalidating every query tagged with `key`.
pub fn QueryTarget::reactivity_key(key : String) -> QueryTarget {
  ReactivityKey(key)
}

///|
/// Optimistic cache patch applied before a `CmdService` runs and rolled back on failure.
pub struct QueryPatch {
  priv query_id : Int32
  priv entry_key : String
  priv apply_fn : (Dyn?) -> Dyn
}

///|
/// Construct a `QueryPatch` targeting `(query_id, entry_key)`.
pub fn QueryPatch::new(
  query_id : Int32,
  entry_key : String,
  apply_fn : (Dyn?) -> Dyn,
) -> QueryPatch {
  { query_id, entry_key, apply_fn, }
}

///|
/// Read the query id targeted by this optimistic patch.
pub fn QueryPatch::query_id(self : QueryPatch) -> Int32 {
  self.query_id
}

///|
/// Read the serialized entry key targeted by this optimistic patch.
pub fn QueryPatch::entry_key(self : QueryPatch) -> String {
  self.entry_key
}

///|
/// Apply the optimistic transformation to the previous cached value.
pub fn QueryPatch::apply(self : QueryPatch, prev : Dyn?) -> Dyn {
  (self.apply_fn)(prev)
}

///|
/// Internal command payload executed by the runtime (or inspected by `StoryCursor`).
pub enum CmdPayload[Msg] {
  InlineSync(
    name~ : String,
    group_key~ : String,
    mode~ : CmdMode,
    run~ : () -> Msg,
  )
  InlineAsync(
    name~ : String,
    group_key~ : String,
    mode~ : CmdMode,
    run~ : async () -> Msg,
  )
  ServiceCall(
    service_id~ : Int32,
    name~ : String,
    group_key~ : String,
    mode~ : CmdMode,
    args_dyn~ : Dyn,
    on_success~ : (Dyn) -> Msg?,
    on_failure~ : (Dyn) -> Msg?,
    invalidates~ : Array[QueryTarget],
    optimistic~ : Array[QueryPatch],
  )
  HostEffect(
    kind~ : String,
    target~ : String,
    arg~ : String,
    on_done~ : (String) -> Msg?,
  )
  SharedSend(slot_id~ : Int32, slot_name~ : String, msg_dyn~ : Dyn)
}

///|
/// An issued Command instance ready to be scheduled by `UpdateCtx::run` / `UpdateStep::run_one`.
pub struct IssuedCmd[Msg, R] {
  priv payload : CmdPayload[Msg]
  priv skip_on_restore_flag : Bool
  priv skip_on_server_flag : Bool
  priv phantom : R?
}

///|
/// Mark an issued command so history restore skips it when replaying `init` (`Command.skipOnRestore`).
pub fn[Msg, R] IssuedCmd::skip_on_restore(
  self : IssuedCmd[Msg, R],
) -> IssuedCmd[Msg, R] {
  {
    payload: self.payload,
    skip_on_restore_flag: true,
    skip_on_server_flag: self.skip_on_server_flag,
    phantom: self.phantom,
  }
}

///|
/// Return `true` when this issued command is marked `skipOnRestore`.
pub fn[Msg, R] IssuedCmd::is_skip_on_restore(self : IssuedCmd[Msg, R]) -> Bool {
  self.skip_on_restore_flag
}

///|
/// Mark an issued command so server-side rendering explicitly skips it (`Command.skipOnServer`, `#11661`).
pub fn[Msg, R] IssuedCmd::skip_on_server(
  self : IssuedCmd[Msg, R],
) -> IssuedCmd[Msg, R] {
  {
    payload: self.payload,
    skip_on_restore_flag: self.skip_on_restore_flag,
    skip_on_server_flag: true,
    phantom: self.phantom,
  }
}

///|
/// Return `true` when this issued command is marked `skipOnServer`.
pub fn[Msg, R] IssuedCmd::is_skip_on_server(self : IssuedCmd[Msg, R]) -> Bool {
  self.skip_on_server_flag
}

///|
/// Construct a host-level effect command (used by `UiHtml` focus/blur/measure and `Ui` router commands).
pub fn[Msg, R] IssuedCmd::host_effect(
  kind~ : String,
  target~ : String = "",
  arg~ : String = "",
  on_done~ : (String) -> Msg? = fn(_) { None },
) -> IssuedCmd[Msg, R] {
  {
    payload: HostEffect(kind~, target~, arg~, on_done~),
    skip_on_restore_flag: false,
    skip_on_server_flag: false,
    phantom: None,
  }
}

///|
/// Inspect the internal `CmdPayload[Msg]` (used by `UiTesting` and runtime hosts).
pub fn[Msg, R] IssuedCmd::payload(self : IssuedCmd[Msg, R]) -> CmdPayload[Msg] {
  let _ = self.phantom
  self.payload
}

///|
/// Widen a requirement-free `IssuedCmd[Msg, NoEnv]` into `IssuedCmd[Msg, R]`.
pub fn[Msg, R] IssuedCmd::relax(
  self : IssuedCmd[Msg, NoEnv],
) -> IssuedCmd[Msg, R] {
  let _ = self.phantom
  {
    payload: self.payload,
    skip_on_restore_flag: self.skip_on_restore_flag,
    skip_on_server_flag: self.skip_on_server_flag,
    phantom: None,
  }
}

///|
/// Transform the message produced by this command.
pub fn[A, B, R] IssuedCmd::map(
  self : IssuedCmd[A, R],
  f : (A) -> B,
) -> IssuedCmd[B, R] {
  let mapped : CmdPayload[B] = match self.payload {
    InlineSync(name~, group_key~, mode~, run~) =>
      InlineSync(name~, group_key~, mode~, run=() => f(run()))
    InlineAsync(name~, group_key~, mode~, run~) =>
      InlineAsync(name~, group_key~, mode~, run=() => f(run()))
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
    ) =>
      ServiceCall(
        service_id~,
        name~,
        group_key~,
        mode~,
        args_dyn~,
        on_success=fn(d) {
          match on_success(d) {
            Some(a) => Some(f(a))
            None => None
          }
        },
        on_failure=fn(d) {
          match on_failure(d) {
            Some(a) => Some(f(a))
            None => None
          }
        },
        invalidates~,
        optimistic~,
      )
    HostEffect(kind~, target~, arg~, on_done~) =>
      HostEffect(kind~, target~, arg~, on_done=fn(s) {
        match on_done(s) {
          Some(a) => Some(f(a))
          None => None
        }
      })
    SharedSend(slot_id~, slot_name~, msg_dyn~) =>
      SharedSend(slot_id~, slot_name~, msg_dyn~)
  }
  {
    payload: mapped,
    skip_on_restore_flag: self.skip_on_restore_flag,
    skip_on_server_flag: self.skip_on_server_flag,
    phantom: self.phantom,
  }
}

///|
/// Create a command that immediately emits `msg`.
pub fn[Msg, R] cmd_succeed(msg : Msg) -> IssuedCmd[Msg, R] {
  {
    payload: InlineSync(name="succeed", group_key="succeed", mode=Concurrent, run=fn() {
      msg
    }),
    skip_on_restore_flag: false,
    skip_on_server_flag: false,
    phantom: None,
  }
}

///|
/// Reusable inline Command definition created with `CmdDef::make` or `CmdDef::make_sync`.
pub struct CmdDef[Args, A, R] {
  priv name : String
  priv mode : CmdMode
  priv async_run : (async (Args) -> A)?
  priv sync_run : ((Args) -> A)?
  priv phantom : R?
}

///|
/// Define an async Command whose body runs on `moonbitlang/core/async` with cancellation support.
pub fn[Args, A, R] CmdDef::make(
  name : String,
  run : async (Args) -> A,
  mode~ : CmdMode = Concurrent,
) -> CmdDef[Args, A, R] {
  { name, mode, async_run: Some(run), sync_run: None, phantom: None, }
}

///|
/// Define a synchronous Command whose body runs directly without async overhead.
pub fn[Args, A, R] CmdDef::make_sync(
  name : String,
  run : (Args) -> A,
  mode~ : CmdMode = Concurrent,
) -> CmdDef[Args, A, R] {
  { name, mode, async_run: None, sync_run: Some(run), phantom: None, }
}

///|
/// Issue this `CmdDef` with `args` and optional `group_key`.
pub fn[Args, A, R] CmdDef::issue(
  self : CmdDef[Args, A, R],
  args : Args,
  group_key? : String,
) -> IssuedCmd[A, R] {
  let gk = group_key.unwrap_or(self.name)
  match self.async_run {
    Some(f) =>
      {
        payload: InlineAsync(name=self.name, group_key=gk, mode=self.mode, run=() => {
          f(args)
        }),
        skip_on_restore_flag: false,
        skip_on_server_flag: false,
        phantom: self.phantom,
      }
    None =>
      match self.sync_run {
        Some(f) =>
          {
            payload: InlineSync(name=self.name, group_key=gk, mode=self.mode, run=() => {
              f(args)
            }),
            skip_on_restore_flag: false,
            skip_on_server_flag: false,
            phantom: self.phantom,
          }
        None => abort("CmdDef missing runner")
      }
  }
}

///|
/// Return the command name.
pub fn[Args, A, R] CmdDef::name(self : CmdDef[Args, A, R]) -> String {
  self.name
}

///|
/// Return whether this `CmdDef` is currently running in `ViewCtx`.
pub fn[Props, Args, A, R] ViewCtx::is_running(
  self : ViewCtx[Props],
  cmd : CmdDef[Args, A, R],
  group_key? : String,
) -> Bool {
  self.is_running_key(cmd.name, group_key?)
}

///|
/// Decoupled Command Service declaration separating signature, concurrency mode, invalidation,
/// and optimistic patches from concrete implementation (`to_layer` / `to_layer_sync`).
pub struct CmdService[Args, A, E, R] {
  priv id : Int32
  priv key : String
  priv mode : CmdMode
  priv args_slot : SlotKey[Args]
  priv ok_slot : SlotKey[A]
  priv err_slot : SlotKey[E]
  priv invalidates : ((Args) -> Array[QueryTarget])?
  priv reactivity_keys : ((Args) -> Array[String])?
  priv optimistic : ((Args) -> Array[QueryPatch])?
  priv phantom : R?
}

///|
/// Declare a typed `CmdService[Args, A, E, R]`.
pub fn[Args, A, E, R] CmdService::make(
  key : String,
  mode~ : CmdMode = Concurrent,
  invalidates? : (Args) -> Array[QueryTarget],
  reactivity_keys? : (Args) -> Array[String],
  optimistic? : (Args) -> Array[QueryPatch],
) -> CmdService[Args, A, E, R] {
  {
    id: alloc_id(),
    key,
    mode,
    args_slot: SlotKey::new(),
    ok_slot: SlotKey::new(),
    err_slot: SlotKey::new(),
    invalidates,
    reactivity_keys,
    optimistic,
    phantom: None,
  }
}

///|
/// Return the unique numeric service identifier of this `CmdService`.
pub fn[Args, A, E, R] CmdService::id(self : CmdService[Args, A, E, R]) -> Int32 {
  self.id
}

///|
/// Return the descriptive key name of this `CmdService`.
pub fn[Args, A, E, R] CmdService::key(
  self : CmdService[Args, A, E, R],
) -> String {
  self.key
}

///|
/// Pack a success result `value` for deterministic `StoryCursor::resolve_service`.
pub fn[Args, A, E, R] CmdService::pack_ok(
  self : CmdService[Args, A, E, R],
  value : A,
) -> Dyn {
  self.ok_slot.pack(value)
}

///|
/// Pack a failure error `err` for deterministic `StoryCursor::fail_service`.
pub fn[Args, A, E, R] CmdService::pack_err(
  self : CmdService[Args, A, E, R],
  err : E,
) -> Dyn {
  self.err_slot.pack(err)
}

///|
/// Issue this `CmdService` with `args`, exhaustively mapping success and failure into `Msg`.
pub fn[Args, A, E, R, Msg] CmdService::issue_match(
  self : CmdService[Args, A, E, R],
  args : Args,
  on_success~ : (A) -> Msg,
  on_failure~ : (E) -> Msg,
  group_key? : String,
) -> IssuedCmd[Msg, R] {
  let ok_slot = self.ok_slot
  let err_slot = self.err_slot
  let inv : Array[QueryTarget] = match self.invalidates {
    Some(f) => f(args)
    None => []
  }
  match self.reactivity_keys {
    Some(rf) =>
      for rk in rf(args) {
        inv.push(ReactivityKey(rk))
      }
    None => ()
  }
  let opt = match self.optimistic {
    Some(f) => f(args)
    None => []
  }
  {
    payload: ServiceCall(
      service_id=self.id,
      name=self.key,
      group_key=group_key.unwrap_or(self.key),
      mode=self.mode,
      args_dyn=self.args_slot.pack(args),
      on_success=fn(d) {
        match ok_slot.unpack(d) {
          Some(v) => Some(on_success(v))
          None => None
        }
      },
      on_failure=fn(d) {
        match err_slot.unpack(d) {
          Some(e) => Some(on_failure(e))
          None => None
        }
      },
      invalidates=inv,
      optimistic=opt,
    ),
    skip_on_restore_flag: false,
    skip_on_server_flag: false,
    phantom: self.phantom,
  }
}

///|
/// Attach an async implementation `async (Args) -> A raise E` as a `Layer[R]`.
pub fn[Args, A, E : Error, R] CmdService::to_layer(
  self : CmdService[Args, A, E, R],
  handler : async (Args) -> A raise E,
) -> Layer[R] {
  let args_slot = self.args_slot
  let ok_slot = self.ok_slot
  let err_slot = self.err_slot
  let _ = self.phantom
  Layer::single(
    CmdHandler(
      self.id,
      Async(d => {
        match args_slot.unpack(d) {
          Some(args) =>
            try {
              let v = handler(args)
              Ok(ok_slot.pack(v))
            } catch {
              e => Err(err_slot.pack(e))
            }
          None => abort("CmdService::to_layer args type mismatch")
        }
      }),
    ),
  )
}

///|
/// Attach a synchronous implementation `(Args) -> A raise E` as a `Layer[R]`.
pub fn[Args, A, E : Error, R] CmdService::to_layer_sync(
  self : CmdService[Args, A, E, R],
  handler : (Args) -> A raise E,
) -> Layer[R] {
  let args_slot = self.args_slot
  let ok_slot = self.ok_slot
  let err_slot = self.err_slot
  let _ = self.phantom
  Layer::single(
    CmdHandler(
      self.id,
      Sync(fn(d) {
        match args_slot.unpack(d) {
          Some(args) =>
            try {
              let v = handler(args)
              Ok(ok_slot.pack(v))
            } catch {
              e => Err(err_slot.pack(e))
            }
          None => abort("CmdService::to_layer_sync args type mismatch")
        }
      }),
    ),
  )
}

///|
/// Create a `Layer[NoEnv]` providing an isolated query cache scoped to the component subtree (`#11229`).
pub fn query_cache_layer() -> Layer[NoEnv] {
  Layer::single(ScopedQueryCache)
}

///|
/// Sentinel `stale_time_ms` value indicating a Query never becomes stale on static SSR hydration (`"Infinity"`).
pub const STALE_TIME_INFINITY : Int64 = -1L

///|
/// Internal descriptor for a declarative component query slot evaluated against `(Props, Model, SharedReads)`.
pub struct CompQuery[Props, Model] {
  slot_name : String
  query_id : Int32
  query_name : String
  stale_time_ms : Int64
  persist : Bool
  server : Bool
  reactivity_keys : Array[String]
  args_fn : (Props, Model, SharedReads) -> (String, Dyn)?
  encode_value : ((Dyn) -> Json?)?
  decode_value : ((Json) -> Dyn?)?
  pack_initial : () -> Dyn
  pack_loading : (Dyn?) -> Dyn
  pack_success : (Dyn) -> Dyn
  pack_failure : (Dyn, Dyn?) -> Dyn
  extract_ok_dyn : (Dyn) -> Dyn?
}

///|
/// Shared Query key backed by `Ui`'s SWR reactive cache (`QueryKey::make`).
pub struct QueryKey[Args, A, E] {
  priv id : Int32
  priv name : String
  priv stale_time_ms : Int64
  priv persist : Bool
  priv server : Bool
  priv reactivity_keys : Array[String]
  priv args_slot : SlotKey[Args]
  priv ok_slot : SlotKey[A]
  priv err_slot : SlotKey[E]
  priv result_slot : SlotKey[AsyncResult[A, E]]
  priv encode_args : (Args) -> String
  priv value_codec : Codec[A]?
}

///|
/// Create a `QueryKey[Args, A, E]` whose `Args` are serialized via `ToJson` as cache keys.
/// Set `server=false` to skip fetching during SSR and defer to client hydration (`#11630`).
pub fn[Args : ToJson, A, E] QueryKey::make(
  name : String,
  stale_time_ms~ : Int64 = 0L,
  value_codec? : Codec[A],
  persist~ : Bool = false,
  server~ : Bool = true,
  reactivity_keys~ : ArrayView[String] = [],
) -> QueryKey[Args, A, E] {
  {
    id: alloc_id(),
    name,
    stale_time_ms,
    persist,
    server,
    reactivity_keys: reactivity_keys.to_owned(),
    args_slot: SlotKey::new(),
    ok_slot: SlotKey::new(),
    err_slot: SlotKey::new(),
    result_slot: SlotKey::new(),
    encode_args: fn(a) { ToJson::to_json(a).stringify() },
    value_codec,
  }
}

///|
/// Return the unique query id.
pub fn[Args, A, E] QueryKey::id(self : QueryKey[Args, A, E]) -> Int32 {
  self.id
}

///|
/// Return the query name.
pub fn[Args, A, E] QueryKey::name(self : QueryKey[Args, A, E]) -> String {
  self.name
}

///|
/// Invalidate all entries of this query when a `CmdService` succeeds.
pub fn[Args, A, E] QueryKey::target(self : QueryKey[Args, A, E]) -> QueryTarget {
  AllEntries(self.id)
}

///|
/// Invalidate a single `(self, args)` entry when a `CmdService` succeeds.
pub fn[Args, A, E] QueryKey::entry(
  self : QueryKey[Args, A, E],
  args : Args,
) -> QueryTarget {
  SingleEntry(self.id, (self.encode_args)(args))
}

///|
/// Build an optimistic `QueryPatch` updating `(self, args)` with `transform`.
pub fn[Args, A, E] QueryKey::patch(
  self : QueryKey[Args, A, E],
  args : Args,
  transform : (A?) -> A,
) -> QueryPatch {
  let result_slot = self.result_slot
  QueryPatch::new(self.id, (self.encode_args)(args), fn(prev_opt) {
    let prev_val : A? = match prev_opt {
      Some(d) =>
        match result_slot.unpack(d) {
          Some(r) => r.value()
          None => None
        }
      None => None
    }
    result_slot.pack(AsyncResult::success(transform(prev_val)))
  })
}

///|
/// Attach an async fetcher `async (Args) -> A raise E` as a `Layer[NoEnv]`.
pub fn[Args, A, E : Error] QueryKey::to_layer(
  self : QueryKey[Args, A, E],
  fetcher : async (Args) -> A raise E,
) -> Layer[NoEnv] {
  let args_slot = self.args_slot
  let ok_slot = self.ok_slot
  let err_slot = self.err_slot
  Layer::single(
    QueryHandler(
      self.id,
      Async(d => {
        match args_slot.unpack(d) {
          Some(args) =>
            try {
              let v = fetcher(args)
              Ok(ok_slot.pack(v))
            } catch {
              e => Err(err_slot.pack(e))
            }
          None => abort("QueryKey::to_layer args type mismatch")
        }
      }),
    ),
  )
}

///|
/// Attach a synchronous fetcher `(Args) -> A raise E` as a `Layer[NoEnv]`.
pub fn[Args, A, E : Error] QueryKey::to_layer_sync(
  self : QueryKey[Args, A, E],
  fetcher : (Args) -> A raise E,
) -> Layer[NoEnv] {
  let args_slot = self.args_slot
  let ok_slot = self.ok_slot
  let err_slot = self.err_slot
  Layer::single(
    QueryHandler(
      self.id,
      Sync(fn(d) {
        match args_slot.unpack(d) {
          Some(args) =>
            try {
              let v = fetcher(args)
              Ok(ok_slot.pack(v))
            } catch {
              e => Err(err_slot.pack(e))
            }
          None => abort("QueryKey::to_layer_sync args type mismatch")
        }
      }),
    ),
  )
}

///|
/// Attach a push-stream producer `(Args, (A) -> Unit) -> () -> Unit` as a `Layer[NoEnv]`,
/// delivering live updates straight into the SWR query cache.
pub fn[Args, A, E] QueryKey::to_stream_layer(
  self : QueryKey[Args, A, E],
  subscribe : (Args, (A) -> Unit) -> () -> Unit,
  initial? : A,
) -> Layer[NoEnv] {
  let args_slot = self.args_slot
  let ok_slot = self.ok_slot
  Layer::single(
    QueryHandler(
      self.id,
      Stream(fn(d, emit) {
        match args_slot.unpack(d) {
          Some(args) => {
            match initial {
              Some(v) => emit(Ok(ok_slot.pack(v)))
              None => ()
            }
            subscribe(args, fn(v) { emit(Ok(ok_slot.pack(v))) })
          }
          None => abort("QueryKey::to_stream_layer args type mismatch")
        }
      }),
    ),
  )
}

///|
/// Pack an `AsyncResult[A, E]` for deterministic `StoryCursor::set_query`.
pub fn[Args, A, E] QueryKey::pack_result(
  self : QueryKey[Args, A, E],
  res : AsyncResult[A, E],
) -> Dyn {
  self.result_slot.pack(res)
}

///|
/// Bind this `QueryKey` to a component slot name (`QuerySlot`) with an argument selector.
pub fn[Args, A, E, Props, Model] QueryKey::slot(
  self : QueryKey[Args, A, E],
  slot_name : String,
  select_args : (Props, Model) -> Args?,
) -> QuerySlot[Props, Model, A, E] {
  self.slot_with_reads(slot_name, fn(p, m, _reads) { select_args(p, m) })
}

///|
/// Bind this `QueryKey` to a component slot name (`QuerySlot`) with an argument selector that can read
/// ancestor `SharedSlot` values via `SharedReads` (`#11288`).
pub fn[Args, A, E, Props, Model] QueryKey::slot_with_reads(
  self : QueryKey[Args, A, E],
  slot_name : String,
  select_args : (Props, Model, SharedReads) -> Args?,
) -> QuerySlot[Props, Model, A, E] {
  let args_slot = self.args_slot
  let ok_slot = self.ok_slot
  let err_slot = self.err_slot
  let result_slot = self.result_slot
  let encode_args = self.encode_args
  let codec_opt = self.value_codec
  let encode_value : ((Dyn) -> Json?)? = match codec_opt {
    Some(codec) =>
      Some(fn(d) {
        match ok_slot.unpack(d) {
          Some(v) => Some(codec.encode(v))
          None => None
        }
      })
    None => None
  }
  let decode_value : ((Json) -> Dyn?)? = match codec_opt {
    Some(codec) =>
      Some(fn(j) {
        try {
          let v = codec.decode(j)
          Some(ok_slot.pack(v))
        } catch {
          _ => None
        }
      })
    None => None
  }
  let comp_q : CompQuery[Props, Model] = {
    slot_name,
    query_id: self.id,
    query_name: self.name,
    stale_time_ms: self.stale_time_ms,
    persist: self.persist,
    server: self.server,
    reactivity_keys: self.reactivity_keys,
    args_fn: fn(p, m, reads) {
      match select_args(p, m, reads) {
        Some(a) => Some((encode_args(a), args_slot.pack(a)))
        None => None
      }
    },
    encode_value,
    decode_value,
    pack_initial: fn() { result_slot.pack(AsyncResult::initial()) },
    pack_loading: fn(prev_opt) {
      let prev_val : A? = match prev_opt {
        Some(d) =>
          match result_slot.unpack(d) {
            Some(r) => r.value()
            None => None
          }
        None => None
      }
      match prev_val {
        Some(v) => result_slot.pack(AsyncResult::loading(previous=v))
        None => result_slot.pack(AsyncResult::loading())
      }
    },
    pack_success: fn(ok_dyn) {
      match ok_slot.unpack(ok_dyn) {
        Some(v) => result_slot.pack(AsyncResult::success(v))
        None => result_slot.pack(AsyncResult::initial())
      }
    },
    pack_failure: fn(err_dyn, prev_opt) {
      let prev_val : A? = match prev_opt {
        Some(d) =>
          match result_slot.unpack(d) {
            Some(r) => r.value()
            None => None
          }
        None => None
      }
      match err_slot.unpack(err_dyn) {
        Some(e) =>
          match prev_val {
            Some(v) => result_slot.pack(AsyncResult::failure(e, previous=v))
            None => result_slot.pack(AsyncResult::failure(e))
          }
        None => result_slot.pack(AsyncResult::initial())
      }
    },
    extract_ok_dyn: fn(res_dyn) {
      match result_slot.unpack(res_dyn) {
        Some(r) =>
          match r.view() {
            Success(v) => Some(ok_slot.pack(v))
            _ => None
          }
        None => None
      }
    },
  }
  { slot_name, result_slot, comp_q, }
}

///|
/// A `QueryKey` bundled with its own fetcher (`BoundQuery::make`), mirroring `opraying/effect-ui`.
pub struct BoundQuery[Args, A, E] {
  priv key : QueryKey[Args, A, E]
  priv layer : Layer[NoEnv]
}

///|
/// Define a `BoundQuery` with an async fetcher `async (Args) -> A raise E`.
pub fn[Args : ToJson, A, E : Error] BoundQuery::make(
  name : String,
  fetcher : async (Args) -> A raise E,
  stale_time_ms~ : Int64 = 0L,
  value_codec? : Codec[A],
  persist~ : Bool = false,
  server~ : Bool = true,
  reactivity_keys~ : ArrayView[String] = [],
) -> BoundQuery[Args, A, E] {
  let key : QueryKey[Args, A, E] = QueryKey::make(
    name,
    stale_time_ms~,
    value_codec?,
    persist~,
    server~,
    reactivity_keys~,
  )
  let layer = key.to_layer(fetcher)
  { key, layer, }
}

///|
/// Define a `BoundQuery` with a synchronous fetcher `(Args) -> A raise E`.
pub fn[Args : ToJson, A, E : Error] BoundQuery::make_sync(
  name : String,
  fetcher : (Args) -> A raise E,
  stale_time_ms~ : Int64 = 0L,
  value_codec? : Codec[A],
  persist~ : Bool = false,
  server~ : Bool = true,
  reactivity_keys~ : ArrayView[String] = [],
) -> BoundQuery[Args, A, E] {
  let key : QueryKey[Args, A, E] = QueryKey::make(
    name,
    stale_time_ms~,
    value_codec?,
    persist~,
    server~,
    reactivity_keys~,
  )
  let layer = key.to_layer_sync(fetcher)
  { key, layer, }
}

///|
/// Define a live stream-backed `BoundQuery` driven by a push subscriber `(Args, (A) -> Unit) -> () -> Unit`.
pub fn[Args : ToJson, A, E] BoundQuery::make_stream(
  name : String,
  subscribe : (Args, (A) -> Unit) -> () -> Unit,
  initial? : A,
  value_codec? : Codec[A],
  persist~ : Bool = false,
  server~ : Bool = true,
  reactivity_keys~ : ArrayView[String] = [],
) -> BoundQuery[Args, A, E] {
  let key : QueryKey[Args, A, E] = QueryKey::make(
    name,
    value_codec?,
    persist~,
    server~,
    reactivity_keys~,
  )
  let layer = key.to_stream_layer(subscribe, initial?)
  { key, layer, }
}

///|
/// Define a live `BoundQuery` driven by a `PubSub[A]` broadcast channel.
pub fn[Args : ToJson, A, E] BoundQuery::from_pubsub(
  name : String,
  pubsub : PubSub[A],
  initial? : A,
  value_codec? : Codec[A],
  persist~ : Bool = false,
  server~ : Bool = true,
  reactivity_keys~ : ArrayView[String] = [],
) -> BoundQuery[Args, A, E] {
  BoundQuery::make_stream(
    name,
    fn(_args, emit) { pubsub.subscribe_sync(emit) },
    initial?,
    value_codec?,
    persist~,
    server~,
    reactivity_keys~,
  )
}

///|
/// Return the underlying `QueryKey[Args, A, E]`.
pub fn[Args, A, E] BoundQuery::key(
  self : BoundQuery[Args, A, E],
) -> QueryKey[Args, A, E] {
  self.key
}

///|
/// Return the `Layer[NoEnv]` providing this query's fetcher.
pub fn[Args, A, E] BoundQuery::to_layer(
  self : BoundQuery[Args, A, E],
) -> Layer[NoEnv] {
  self.layer
}

///|
/// Invalidate all cached entries of this `BoundQuery`.
pub fn[Args, A, E] BoundQuery::target(
  self : BoundQuery[Args, A, E],
) -> QueryTarget {
  self.key.target()
}

///|
/// Invalidate a single cached entry of this `BoundQuery`.
pub fn[Args, A, E] BoundQuery::entry(
  self : BoundQuery[Args, A, E],
  args : Args,
) -> QueryTarget {
  self.key.entry(args)
}

///|
/// Build an optimistic `QueryPatch` for `(self, args)`.
pub fn[Args, A, E] BoundQuery::patch(
  self : BoundQuery[Args, A, E],
  args : Args,
  transform : (A?) -> A,
) -> QueryPatch {
  self.key.patch(args, transform)
}

///|
/// Bind this `BoundQuery` into a typed component `QuerySlot`.
pub fn[Args, A, E, Props, Model] BoundQuery::slot(
  self : BoundQuery[Args, A, E],
  slot_name : String,
  select_args : (Props, Model) -> Args?,
) -> QuerySlot[Props, Model, A, E] {
  self.key.slot(slot_name, select_args)
}

///|
/// Bind this `BoundQuery` into a typed component `QuerySlot` whose argument selector
/// can read ancestor `SharedSlot` values via `SharedReads` (`#11288`).
pub fn[Args, A, E, Props, Model] BoundQuery::slot_with_reads(
  self : BoundQuery[Args, A, E],
  slot_name : String,
  select_args : (Props, Model, SharedReads) -> Args?,
) -> QuerySlot[Props, Model, A, E] {
  self.key.slot_with_reads(slot_name, select_args)
}

///|
/// Strongly-typed handle pairing a `CompQuery` declaration with typed reads from `ViewCtx`.
pub struct QuerySlot[Props, Model, A, E] {
  priv slot_name : String
  priv result_slot : SlotKey[AsyncResult[A, E]]
  priv comp_q : CompQuery[Props, Model]
}

///|
/// Produce the `CompQuery[Props, Model]` entry to pass into a component's `queries=[...]` list.
pub fn[Props, Model, A, E] QuerySlot::decl(
  self : QuerySlot[Props, Model, A, E],
) -> CompQuery[Props, Model] {
  self.comp_q
}

///|
/// Read the current `AsyncResult[A, E]` of this slot inside `view(h, model)`.
pub fn[Props, Model, A, E] QuerySlot::read(
  self : QuerySlot[Props, Model, A, E],
  h : ViewCtx[Props],
) -> AsyncResult[A, E] {
  match h.read_query_dyn(self.slot_name) {
    Some(d) =>
      match self.result_slot.unpack(d) {
        Some(r) => r
        None => AsyncResult::initial()
      }
    None => AsyncResult::initial()
  }
}

///|
/// Return the slot name.
pub fn[Props, Model, A, E] QuerySlot::name(
  self : QuerySlot[Props, Model, A, E],
) -> String {
  self.slot_name
}

///|
/// Information about a navigation attempt intercepted by `router_blocked_on_sub`.
#derive(Eq, Debug)
pub(all) struct BlockedAttempt {
  kind : String
  url : String
}

///|
/// A settled navigation event emitted by `router_settled_sub` (`Router.Settled`).
#derive(Eq, Debug)
pub(all) struct SettledNav {
  url : String
  from : String
  index : Int32
  quiet : Bool
  scroll : Bool
}

///|
/// Internal subscription runner kind.
pub enum SubKind[Msg] {
  SyncSub(((Msg) -> Unit) -> () -> Unit)
  AsyncSub(async ((Msg) -> Unit) -> Unit)
  ServiceSub(Int32, Dyn, (Dyn) -> Msg?)
  RouterSub((String) -> Msg?)
  RouterBlockedSub((BlockedAttempt) -> Msg?)
  RouterSettledSub((SettledNav) -> Msg)
  RouterUnsettledSub
}

///|
/// Keyed subscription returned from a component's `subscriptions` callback.
pub struct SubItem[Msg, R] {
  priv key : String
  priv kind : SubKind[Msg]
  priv phantom : R?
}

///|
/// Create a keyed async subscription whose task runs until the key disappears or the component unmounts.
pub fn[Msg, R] SubItem::make(
  key : String,
  run : async ((Msg) -> Unit) -> Unit,
) -> SubItem[Msg, R] {
  { key, kind: AsyncSub(run), phantom: None, }
}

///|
/// Create a keyed synchronous subscription returning a teardown closure.
pub fn[Msg, R] SubItem::make_sync(
  key : String,
  subscribe : ((Msg) -> Unit) -> () -> Unit,
) -> SubItem[Msg, R] {
  { key, kind: SyncSub(subscribe), phantom: None, }
}

///|
/// Subscribe to a `PubSub[A]` broadcast hub, mapping each published value into `Msg`.
pub fn[A, Msg, R] SubItem::from_pubsub(
  key : String,
  hub : PubSub[A],
  to_msg : (A) -> Msg,
) -> SubItem[Msg, R] {
  {
    key,
    kind: SyncSub(fn(emit) { hub.subscribe_sync(fn(v) { emit(to_msg(v)) }) }),
    phantom: None,
  }
}

///|
/// Subscribe to a reactive `Signal[A]`, emitting `to_msg(next)` on each change.
pub fn[A, Msg, R] SubItem::from_signal(
  key : String,
  sig : Signal[A],
  to_msg : (A) -> Msg,
) -> SubItem[Msg, R] {
  {
    key,
    kind: SyncSub(fn(emit) { sig.subscribe(fn(v) { emit(to_msg(v)) }) }),
    phantom: None,
  }
}

///|
/// Create a router URL change subscription (used internally by `TypedRoutes`).
pub fn[Msg, R] SubItem::router(
  key : String,
  on_url : (String) -> Msg?,
) -> SubItem[Msg, R] {
  { key, kind: RouterSub(on_url), phantom: None, }
}

///|
/// Return the reconciliation key of this subscription.
pub fn[Msg, R] SubItem::key(self : SubItem[Msg, R]) -> String {
  let _ = self.phantom
  self.key
}

///|
/// Read the internal `SubKind[Msg]` (used by runtime hosts).
pub fn[Msg, R] SubItem::kind(self : SubItem[Msg, R]) -> SubKind[Msg] {
  self.kind
}

///|
/// Map messages produced by this subscription through `f`.
pub fn[A, B, R] SubItem::map(
  self : SubItem[A, R],
  f : (A) -> B,
) -> SubItem[B, R] {
  let mapped : SubKind[B] = match self.kind {
    SyncSub(sub) => SyncSub(fn(emit) { sub(fn(a) { emit(f(a)) }) })
    AsyncSub(run) => AsyncSub(emit => run(fn(a) { emit(f(a)) }))
    ServiceSub(id, args, decode) =>
      ServiceSub(id, args, fn(raw) {
        match decode(raw) {
          Some(a) => Some(f(a))
          None => None
        }
      })
    RouterSub(on_url) =>
      RouterSub(fn(url) {
        match on_url(url) {
          Some(a) => Some(f(a))
          None => None
        }
      })
    RouterBlockedSub(on_blocked) =>
      RouterBlockedSub(fn(att) {
        match on_blocked(att) {
          Some(a) => Some(f(a))
          None => None
        }
      })
    RouterSettledSub(on_settled) =>
      RouterSettledSub(fn(nav) { f(on_settled(nav)) })
    RouterUnsettledSub => RouterUnsettledSub
  }
  { key: self.key, kind: mapped, phantom: self.phantom, }
}

///|
/// Decoupled Subscription Service declaration for Layer-injected event streams
/// (`subscribe` inside components, `to_layer` at the window/app composition root).
pub struct SubService[Args, A, R] {
  priv id : Int32
  priv key : String
  priv args_slot : SlotKey[Args]
  priv event_slot : SlotKey[A]
  priv phantom : R?
}

///|
/// Declare a typed `SubService[Args, A, R]`.
pub fn[Args, A, R] SubService::make(key : String) -> SubService[Args, A, R] {
  {
    id: alloc_id(),
    key,
    args_slot: SlotKey::new(),
    event_slot: SlotKey::new(),
    phantom: None,
  }
}

///|
/// Return the unique numeric identifier of this `SubService`.
pub fn[Args, A, R] SubService::id(self : SubService[Args, A, R]) -> Int32 {
  let _ = self.phantom
  self.id
}

///|
/// Return the descriptive key name of this `SubService`.
pub fn[Args, A, R] SubService::key(self : SubService[Args, A, R]) -> String {
  self.key
}

///|
/// Declare a keyed subscription consuming `self` inside a component's
/// `subscriptions` callback.
pub fn[Args, A, R, Msg] SubService::subscribe(
  self : SubService[Args, A, R],
  args : Args,
  on_event : (A) -> Msg,
  key? : String,
) -> SubItem[Msg, R] {
  let event_slot = self.event_slot
  let sub_key = match key {
    Some(k) => k
    None => self.key
  }
  {
    key: sub_key,
    kind: ServiceSub(self.id, self.args_slot.pack(args), fn(raw) {
      match event_slot.unpack(raw) {
        Some(ev) => Some(on_event(ev))
        None => None
      }
    }),
    phantom: None,
  }
}

///|
/// Provide a concrete stream implementation for `self` inside a `Layer[R]`.
pub fn[Args, A, R] SubService::to_layer(
  self : SubService[Args, A, R],
  start : (Args, (A) -> Unit) -> () -> Unit,
) -> Layer[R] {
  let args_slot = self.args_slot
  let event_slot = self.event_slot
  Layer::single(
    SubHandler(self.id, fn(raw_args, emit) {
      match args_slot.unpack(raw_args) {
        Some(args) => start(args, fn(ev) { emit(event_slot.pack(ev)) })
        None => fn() { () }
      }
    }),
  )
}
