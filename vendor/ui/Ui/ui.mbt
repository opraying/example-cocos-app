/// - **Overlay**: stdlib-traits — Core environment phantom types (`NoEnv`, `Provided`, `Layer`), JSON `Codec`, `AsyncResult`, and `PubSub`.

///|
/// Return the current `opraying/ui` SDK version string.
pub fn version() -> String {
  "0.6.1"
}

///|
/// Marker phantom type representing a component or command with no unmet service requirements.
pub struct NoEnv(Unit)

///|
/// Construct the `NoEnv` unit witness.
pub fn NoEnv::new() -> NoEnv {
  NoEnv(())
}

///|
/// Marker phantom type representing a provided capability tag `S`.
pub struct Provided[S] {
  priv tag : S?
}

///|
/// Construct a phantom `Provided[S]` witness.
pub fn[S] Provided::new() -> Provided[S] {
  { tag: None, }
}

///|
/// Check whether the phantom witness carries no runtime payload (always `true`).
pub fn[S] Provided::is_phantom(self : Provided[S]) -> Bool {
  self.tag is None
}

///|
/// Internal command execution outcome returned by registered service handlers.
pub(all) enum ServiceOutcome {
  Ok(Dyn)
  Err(Dyn)
}

///|
/// Internal handler kind supporting synchronous, `@async`, and push-stream handlers
/// (and leaving a clean seam for a future native Effect runner).
pub(all) enum HandlerRunner {
  Sync((Dyn) -> ServiceOutcome)
  Async(async (Dyn) -> ServiceOutcome)
  Stream((Dyn, (ServiceOutcome) -> Unit) -> () -> Unit)
}

///|
/// Internal layer entry binding a `CmdService`, `QueryKey`, `Feature`, `QueryPersistence`, or scoped `QueryCache`.
pub(all) enum LayerEntry {
  CmdHandler(Int32, HandlerRunner)
  QueryHandler(Int32, HandlerRunner)
  FeatureHandler(Int32, FeatureMounter)
  SubHandler(Int32, (Dyn, (Dyn) -> Unit) -> () -> Unit)
  QueryPersistenceLayer(QueryStore, QueryPersistenceConfig)
  ScopedQueryCache
}

///|
/// Composable service layer providing `CmdService` and `QueryKey` implementations (`ROut`).
pub struct Layer[ROut] {
  priv entries : Array[LayerEntry]
  priv phantom : ROut?
}

///|
/// Create an empty `Layer[NoEnv]` providing no services.
pub fn Layer::empty() -> Layer[NoEnv] {
  { entries: [], phantom: None, }
}

///|
/// Construct a `Layer[ROut]` from a single internal entry.
pub fn[ROut] Layer::single(entry : LayerEntry) -> Layer[ROut] {
  { entries: [entry], phantom: None, }
}

///|
/// Merge two layers that provide the same capability type `R`.
pub fn[R] Layer::merge(self : Layer[R], other : Layer[R]) -> Layer[R] {
  let combined = self.entries.copy()
  for e in other.entries {
    combined.push(e)
  }
  { entries: combined, phantom: self.phantom, }
}

///|
/// Merge two layers with a witness combiner `combine` producing the combined capability type `ROut`.
/// Mirrors `opraying/effect` `Layer::merge2`.
pub fn[R1, R2, ROut] Layer::merge2(
  self : Layer[R1],
  other : Layer[R2],
  _combine : (R1, R2) -> ROut,
) -> Layer[ROut] {
  let combined = self.entries.copy()
  for e in other.entries {
    combined.push(e)
  }
  let _ = self.phantom
  let _ = other.phantom
  { entries: combined, phantom: None, }
}

///|
/// Read the registered entries of this `Layer` (used internally by runtime hosts).
pub fn[ROut] Layer::entries(self : Layer[ROut]) -> Array[LayerEntry] {
  let _ = self.phantom
  self.entries
}

///|
/// Lightweight JSON serialization codec for SSR dehydration/hydration of `Props`, `Model`, or `Query` values.
/// Mirrors `@Ui.AnySchema::from(@Ui.schema_from_json())` without runtime Schema ASTs.
pub struct Codec[T] {
  priv encode_fn : (T) -> Json
  priv decode_fn : (Json) -> T raise @json.JsonDecodeError
}

///|
/// Derive a `Codec[T]` from MoonBit's compiler-derived `ToJson + @json.FromJson` traits.
pub fn[T : ToJson + @json.FromJson] Codec::json() -> Codec[T] {
  {
    encode_fn: fn(v) { ToJson::to_json(v) },
    decode_fn: fn(j) raise @json.JsonDecodeError { @json.from_json(j) },
  }
}

///|
/// Encode `value` to `Json`.
pub fn[T] Codec::encode(self : Codec[T], value : T) -> Json {
  (self.encode_fn)(value)
}

///|
/// Decode `json` into `T`, raising `@json.JsonDecodeError` on mismatch.
pub fn[T] Codec::decode(
  self : Codec[T],
  json : Json,
) -> T raise @json.JsonDecodeError {
  (self.decode_fn)(json)
}

///|
/// Pattern-matchable view of an asynchronous query result (mirrors `@Atom.AsyncResult`).
#derive(Eq, Debug)
pub(all) enum AsyncResultView[A, E] {
  Initial
  Loading(previous~ : A?)
  Success(A)
  Failure(E, previous~ : A?)
}

///|
/// Asynchronous query state container matching `@Atom.AsyncResult[A, E]`.
#derive(Eq, Debug)
pub struct AsyncResult[A, E] {
  priv state : AsyncResultView[A, E]
  priv waiting : Bool
}

///|
/// Construct an idle `Initial` `AsyncResult`.
pub fn[A, E] AsyncResult::initial(waiting~ : Bool = false) -> AsyncResult[A, E] {
  { state: Initial, waiting, }
}

///|
/// Construct a `Loading` `AsyncResult`, optionally retaining a stale `previous` value.
pub fn[A, E] AsyncResult::loading(previous? : A) -> AsyncResult[A, E] {
  { state: Loading(previous~), waiting: true, }
}

///|
/// Construct a settled `Success(value)` `AsyncResult`.
pub fn[A, E] AsyncResult::success(value : A) -> AsyncResult[A, E] {
  { state: Success(value), waiting: false, }
}

///|
/// Construct a settled `Failure(err, previous~)` `AsyncResult`.
pub fn[A, E] AsyncResult::failure(err : E, previous? : A) -> AsyncResult[A, E] {
  { state: Failure(err, previous~), waiting: false, }
}

///|
/// Project into the pattern-matchable `AsyncResultView[A, E]`.
pub fn[A, E] AsyncResult::view(
  self : AsyncResult[A, E],
) -> AsyncResultView[A, E] {
  self.state
}

///|
/// Return the latest available `A` value (either `Success` or stale `previous`).
pub fn[A, E] AsyncResult::value(self : AsyncResult[A, E]) -> A? {
  match self.state {
    Initial => None
    Loading(previous~) => previous
    Success(v) => Some(v)
    Failure(_, previous~) => previous
  }
}

///|
/// Return the failure error `E` if in `Failure` state.
pub fn[A, E] AsyncResult::error_option(self : AsyncResult[A, E]) -> E? {
  match self.state {
    Failure(e, ..) => Some(e)
    _ => None
  }
}

///|
/// Return whether a fetch is currently in flight.
pub fn[A, E] AsyncResult::is_waiting(self : AsyncResult[A, E]) -> Bool {
  self.waiting
}

///|
/// Pure-MoonBit broadcast hub (`native + js`) replacing `@State.PubSub` for server/store pushes.
pub struct PubSub[A] {
  priv listeners : Array[(Int32, (A) -> Unit)]
  priv queues : Array[(Int32, @aqueue.Queue[A])]
}

///|
/// Create an unbounded broadcast `PubSub[A]`.
pub fn[A] PubSub::unbounded() -> PubSub[A] {
  { listeners: [], queues: [], }
}

///|
/// Publish `value` to all active synchronous and async subscribers without suspending.
pub fn[A] PubSub::publish(self : PubSub[A], value : A) -> Bool {
  let snapshot = self.listeners.copy()
  for entry in snapshot {
    (entry.1)(value)
  }
  let qsnap = self.queues.copy()
  for entry in qsnap {
    ignore(entry.1.try_put(value)) catch {
      _ => ()
    }
  }
  true
}

///|
/// Subscribe synchronously to published values; returns an unsubscribe closure.
pub fn[A] PubSub::subscribe_sync(
  self : PubSub[A],
  on_value : (A) -> Unit,
) -> () -> Unit {
  let sid = alloc_id()
  self.listeners.push((sid, on_value))
  () => {
    let kept : Array[(Int32, (A) -> Unit)] = []
    for entry in self.listeners {
      if entry.0 != sid {
        kept.push(entry)
      }
    }
    self.listeners.clear()
    for entry in kept {
      self.listeners.push(entry)
    }
  }
}

///|
/// Subscribe as an async `@aqueue.Queue[A]` stream; returns `(queue, unsubscribe)`.
pub fn[A] PubSub::subscribe_queue(
  self : PubSub[A],
) -> (@aqueue.Queue[A], () -> Unit) {
  let q : @aqueue.Queue[A] = @aqueue.Queue(kind=Unbounded)
  let sid = alloc_id()
  self.queues.push((sid, q))
  let unsub = () => {
    let kept : Array[(Int32, @aqueue.Queue[A])] = []
    for entry in self.queues {
      if entry.0 != sid {
        kept.push(entry)
      }
    }
    self.queues.clear()
    for entry in kept {
      self.queues.push(entry)
    }
  }
  (q, unsub)
}
