/// - **Overlay**: raii-async — Pure-MoonBit `QueryStore` adapter and `QueryPersistence` for offline-resilient stale-while-revalidate query caching (`native + js`).

///|
priv struct QueryPersistenceOps {
  restore_json : (String, String) -> (Json, Int64)?
  drop_entry : (String, String) -> Unit
  flush : () -> Unit
  save_success : (String, String, Json, Int64, Bool) -> Unit
}

///|
/// Host-agnostic key-value persistence adapter used by `QueryPersistence` (e.g. memory,
/// browser `localStorage`, or native file/SQLite storage).
pub struct QueryStore {
  priv get_fn : (String) -> String?
  priv set_fn : (String, String) -> Unit
  priv remove_fn : (String) -> Unit
  priv keys_fn : () -> Array[String]
  priv load_persistence : (QueryStore, QueryPersistenceConfig) -> QueryPersistenceOps
}

///|
/// Construct a custom `QueryStore` backed by user-supplied storage callbacks.
pub fn QueryStore::make(
  get~ : (String) -> String?,
  set~ : (String, String) -> Unit,
  remove~ : (String) -> Unit,
  keys~ : () -> Array[String],
) -> QueryStore {
  {
    get_fn: get,
    set_fn: set,
    remove_fn: remove,
    keys_fn: keys,
    load_persistence: QueryPersistenceState::load_ops,
  }
}

///|
/// Construct an in-memory `QueryStore` (ideal for tests, SSR, and multi-session reload simulations).
pub fn QueryStore::memory() -> QueryStore {
  let data : Map[String, String] = Map([])
  {
    get_fn: fn(k) { data.get(k) },
    set_fn: fn(k, v) { data[k] = v },
    remove_fn: fn(k) { data.remove(k) },
    keys_fn: () => {
      let out : Array[String] = []
      for k, _ in data {
        out.push(k)
      }
      out
    },
    load_persistence: QueryPersistenceState::load_ops,
  }
}

///|
/// Read the persisted string value for `key`, if present.
pub fn QueryStore::get(self : QueryStore, key : String) -> String? {
  (self.get_fn)(key)
}

///|
/// Write `value` under `key`.
pub fn QueryStore::set(self : QueryStore, key : String, value : String) -> Unit {
  (self.set_fn)(key, value)
}

///|
/// Remove `key` from the store.
pub fn QueryStore::remove(self : QueryStore, key : String) -> Unit {
  (self.remove_fn)(key)
}

///|
/// List all keys currently stored in this `QueryStore`.
pub fn QueryStore::keys(self : QueryStore) -> Array[String] {
  (self.keys_fn)()
}

///|
/// Configuration for `QueryPersistence` (`prefix`, `max_age_ms`, `version`, and `batch_writes`).
#derive(Eq, Debug)
pub(all) struct QueryPersistenceConfig {
  prefix : String
  max_age_ms : Int64
  version : String?
  batch_writes : Bool
}

///|
/// Construct a `QueryPersistenceConfig` with default 24-hour `max_age_ms`.
/// When `batch_writes` is `true`, saves buffer until `RuntimeContext::flush_persisted_queries`,
/// app hide (`RuntimeContext::set_visible(false)`), or `MountedTree::dispose` (`#11212`).
pub fn QueryPersistenceConfig::make(
  prefix~ : String,
  max_age_ms~ : Int64 = 86_400_000L,
  version? : String,
  batch_writes~ : Bool = false,
) -> QueryPersistenceConfig {
  { prefix, max_age_ms, version, batch_writes, }
}

///|
priv struct PersistedEnvelope {
  version : String?
  value : Json
  timestamp : Int64
  saved_at : Int64
}

///|
fn encode_persisted_envelope(env : PersistedEnvelope) -> String {
  let obj : Map[String, Json] = Map([])
  match env.version {
    Some(v) => obj["version"] = Json::string(v)
    None => ()
  }
  obj["value"] = env.value
  obj["timestamp"] = Json::number(env.timestamp.to_double())
  obj["saved_at"] = Json::number(env.saved_at.to_double())
  Json::object(obj).stringify()
}

///|
fn decode_persisted_envelope(raw : String) -> PersistedEnvelope? {
  let parsed : Json? = Some(@json.parse(raw)) catch { _ => None }
  match parsed {
    Some(Object(obj)) => {
      let value = match obj.get("value") {
        Some(v) => v
        None => return None
      }
      let timestamp = match obj.get("timestamp") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return None
      }
      let saved_at = match obj.get("saved_at") {
        Some(Number(n, ..)) => n.to_int64()
        _ => return None
      }
      let version : String? = match obj.get("version") {
        Some(String(s)) => Some(s)
        Some(Null) | None => None
        _ => return None
      }
      Some({ version, value, timestamp, saved_at, })
    }
    _ => None
  }
}

///|
priv struct QueryPersistenceState {
  store : QueryStore
  config : QueryPersistenceConfig
  saved : Map[String, PersistedEnvelope]
  dirty : Map[String, PersistedEnvelope]
}

///|
fn persistence_storage_key(
  prefix : String,
  query_name : String,
  args_str : String,
) -> String {
  Json::array([
    Json::string(prefix),
    Json::string(query_name),
    Json::string(args_str),
  ]).stringify()
}

///|
fn persistence_prefix_start(prefix : String) -> String {
  let arr = Json::array([Json::string(prefix)]).stringify()
  // `["prefix"]` -> `["prefix",`
  arr.unsafe_substring(start=0, end=arr.length() - 1) + ","
}

///|
fn QueryPersistenceState::load(
  store : QueryStore,
  config : QueryPersistenceConfig,
) -> QueryPersistenceState {
  let saved : Map[String, PersistedEnvelope] = Map([])
  let start = persistence_prefix_start(config.prefix)
  let now = @async.now()
  for k in store.keys() {
    if !k.has_prefix(start) {
      continue
    }
    match store.get(k) {
      None => ()
      Some(raw) =>
        match decode_persisted_envelope(raw) {
          Some(env) if env.version == config.version &&
            now - env.saved_at <= config.max_age_ms => saved[k] = env
          _ => store.remove(k)
        }
    }
  }
  { store, config, saved, dirty: Map([]), }
}

///|
fn QueryPersistenceState::restore_json(
  self : QueryPersistenceState,
  query_name : String,
  args_str : String,
) -> (Json, Int64)? {
  let k = persistence_storage_key(self.config.prefix, query_name, args_str)
  match self.saved.get(k) {
    Some(env) => Some((env.value, env.timestamp))
    None => None
  }
}

///|
fn QueryPersistenceState::drop_entry(
  self : QueryPersistenceState,
  query_name : String,
  args_str : String,
) -> Unit {
  let k = persistence_storage_key(self.config.prefix, query_name, args_str)
  self.saved.remove(k)
  self.dirty.remove(k)
  self.store.remove(k)
}

///|
fn QueryPersistenceState::flush(self : QueryPersistenceState) -> Unit {
  if self.dirty.is_empty() {
    return
  }
  for k, env in self.dirty {
    self.store.set(k, encode_persisted_envelope(env))
  }
  self.dirty.clear()
}

///|
fn QueryPersistenceState::save_success(
  self : QueryPersistenceState,
  query_name : String,
  args_str : String,
  value : Json,
  timestamp : Int64,
  immediate : Bool,
) -> Unit {
  let k = persistence_storage_key(self.config.prefix, query_name, args_str)
  let env : PersistedEnvelope = {
    version: self.config.version,
    value,
    timestamp,
    saved_at: @async.now(),
  }
  self.saved[k] = env
  if !self.config.batch_writes || immediate {
    self.dirty.remove(k)
    self.store.set(k, encode_persisted_envelope(env))
  } else {
    self.dirty[k] = env
  }
}

///|
fn QueryPersistenceState::load_ops(
  store : QueryStore,
  config : QueryPersistenceConfig,
) -> QueryPersistenceOps {
  let state = QueryPersistenceState::load(store, config)
  {
    restore_json: fn(qname, args) { state.restore_json(qname, args) },
    drop_entry: fn(qname, args) { state.drop_entry(qname, args) },
    flush: fn() { state.flush() },
    save_success: fn(qname, args, val, ts, imm) {
      state.save_success(qname, args, val, ts, imm)
    },
  }
}

///|
/// Namespace for wiring `QueryPersistence` into `Layer`s (`QueryPersistence::to_layer`).
pub(all) struct QueryPersistence(Unit)

///|
/// Build a `Layer[NoEnv]` attaching `store` and `config` to persist `persist: true` query `Success` entries.
pub fn QueryPersistence::to_layer(
  store : QueryStore,
  config : QueryPersistenceConfig,
) -> Layer[NoEnv] {
  Layer::single(QueryPersistenceLayer(store, config))
}
