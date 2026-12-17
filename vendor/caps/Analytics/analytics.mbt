///|
/// Zero-SDK portable Product Analytics capability with Firebase/GA4-strict
/// event validation, GA4 Measurement Protocol payload serialization, and
/// Consent Mode v2 (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Consent state for a Google Consent Mode v2 signal.
#derive(Eq, Debug)
pub(all) enum ConsentState {
  Granted
  Denied
}

///|
/// Returns the wire string name (`"granted"` or `"denied"`) for a `ConsentState`.
pub fn ConsentState::wire_name(self : ConsentState) -> String {
  match self {
    Granted => "granted"
    Denied => "denied"
  }
}

///|
/// Parses a wire string into a `ConsentState`.
pub fn ConsentState::from_wire_name(name : String) -> ConsentState? {
  match name {
    "granted" | "GRANTED" => Some(Granted)
    "denied" | "DENIED" => Some(Denied)
    _ => None
  }
}

///|
/// Google Consent Mode v2 configuration across the four standard consent types.
#derive(Eq, Debug)
pub(all) struct AnalyticsConsent {
  analytics_storage : ConsentState
  ad_storage : ConsentState
  ad_user_data : ConsentState
  ad_personalization : ConsentState
}

///|
/// Creates an `AnalyticsConsent` value (defaults to all `Denied` for privacy-by-default).
pub fn AnalyticsConsent::new(
  analytics_storage~ : ConsentState = Denied,
  ad_storage~ : ConsentState = Denied,
  ad_user_data~ : ConsentState = Denied,
  ad_personalization~ : ConsentState = Denied,
) -> AnalyticsConsent {
  { analytics_storage, ad_storage, ad_user_data, ad_personalization, }
}

///|
/// Returns an `AnalyticsConsent` with all four consent flags set to `Granted`.
pub fn AnalyticsConsent::all_granted() -> AnalyticsConsent {
  {
    analytics_storage: Granted,
    ad_storage: Granted,
    ad_user_data: Granted,
    ad_personalization: Granted,
  }
}

///|
/// Returns an `AnalyticsConsent` with all four consent flags set to `Denied`.
pub fn AnalyticsConsent::all_denied() -> AnalyticsConsent {
  {
    analytics_storage: Denied,
    ad_storage: Denied,
    ad_user_data: Denied,
    ad_personalization: Denied,
  }
}

///|
/// Serializes an `AnalyticsConsent` to JSON.
pub fn AnalyticsConsent::to_json(self : AnalyticsConsent) -> Json {
  Json::object(
    Map([
      ("analytics_storage", Json::string(self.analytics_storage.wire_name())),
      ("ad_storage", Json::string(self.ad_storage.wire_name())),
      ("ad_user_data", Json::string(self.ad_user_data.wire_name())),
      ("ad_personalization", Json::string(self.ad_personalization.wire_name())),
    ]),
  )
}

///|
/// Typed scalar parameter value for an analytics event.
#derive(Eq, Debug)
pub(all) enum AnalyticsParamValue {
  Str(String)
  Int(Int64)
  Float(Double)
  Bool(Bool)
}

///|
/// Serializes an `AnalyticsParamValue` to JSON.
pub fn AnalyticsParamValue::to_json(self : AnalyticsParamValue) -> Json {
  match self {
    Str(s) => Json::string(s)
    Int(i) => Json::number(i.to_double())
    Float(f) => Json::number(f)
    Bool(b) => Json::boolean(b)
  }
}

///|
/// E-commerce item payload attached to GA4 commerce events (e.g. `purchase`,
/// `add_to_cart`, `view_item`).
#derive(Eq, Debug)
pub(all) struct AnalyticsItem {
  item_id : String
  item_name : String
  item_category : String?
  price : Double?
  quantity : Int32
  currency : String?
}

///|
/// Creates an `AnalyticsItem`.
pub fn AnalyticsItem::new(
  item_id : String,
  item_name : String,
  item_category~ : String? = None,
  price~ : Double? = None,
  quantity~ : Int32 = 1,
  currency~ : String? = None,
) -> AnalyticsItem {
  { item_id, item_name, item_category, price, quantity, currency, }
}

///|
/// Serializes an `AnalyticsItem` to GA4 item JSON.
pub fn AnalyticsItem::to_json(self : AnalyticsItem) -> Json {
  let obj : Map[String, Json] = Map([
    ("item_id", Json::string(self.item_id)),
    ("item_name", Json::string(self.item_name)),
    ("quantity", Json::number(self.quantity.to_double())),
  ])
  match self.item_category {
    Some(c) => obj.set("item_category", Json::string(c))
    None => ()
  }
  match self.price {
    Some(p) => obj.set("price", Json::number(p))
    None => ()
  }
  match self.currency {
    Some(cur) => obj.set("currency", Json::string(cur))
    None => ()
  }
  Json::object(obj)
}

///|
/// Structured product analytics event.
#derive(Eq, Debug)
pub(all) struct AnalyticsEvent {
  name : String
  params : Array[(String, AnalyticsParamValue)]
  items : Array[AnalyticsItem]
  timestamp_ms : Int64
}

///|
/// Creates an `AnalyticsEvent`.
pub fn AnalyticsEvent::new(
  name : String,
  params~ : Array[(String, AnalyticsParamValue)] = [],
  items~ : Array[AnalyticsItem] = [],
  timestamp_ms~ : Int64 = 0L,
) -> AnalyticsEvent {
  { name, params, items, timestamp_ms, }
}

// ============================================================================
// Pure Firebase / GA4 Validation & Measurement Protocol Serialization
// ============================================================================

///|
fn is_ascii_letter(c : Char) -> Bool {
  (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z')
}

///|
fn is_ascii_ident_char(c : Char) -> Bool {
  is_ascii_letter(c) || (c >= '0' && c <= '9') || c == '_'
}

///|
fn char_count(s : String) -> Int32 {
  let mut n = 0
  for _c in s {
    n += 1
  }
  n
}

///|
fn validate_ga4_ident(
  kind : String,
  ident : String,
  max_len : Int32,
) -> Result[Unit, String] {
  let mut idx = 0
  for c in ident {
    if idx == 0 {
      if !is_ascii_letter(c) {
        return Err("\{kind} '\{ident}' must start with an ASCII letter")
      }
    } else if !is_ascii_ident_char(c) {
      return Err(
        "\{kind} '\{ident}' must contain only ASCII letters, digits, or '_'",
      )
    }
    idx += 1
  }
  if idx == 0 {
    return Err("\{kind} must not be empty")
  }
  if idx > max_len {
    return Err("\{kind} '\{ident}' exceeds maximum length of \{max_len}")
  }
  Ok(())
}

///|
/// Pure Firebase/GA4-strict validation for an `AnalyticsEvent`:
/// - Event name non-empty, `<= 40` chars, starts with ASCII letter, only
///   `[A-Za-z0-9_]`, and rejects reserved prefixes `firebase_`, `google_`, `ga_`.
/// - At most `25` params; param keys `<= 40` chars `[A-Za-z][A-Za-z0-9_]*`;
///   string param values `<= 100` chars; finite float values.
pub fn validate_analytics_event(ev : AnalyticsEvent) -> Result[Unit, String] {
  match validate_ga4_ident("event name", ev.name, 40) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let lower_name = ev.name.to_lower()
  if lower_name.has_prefix("firebase_") ||
    lower_name.has_prefix("google_") ||
    lower_name.has_prefix("ga_") {
    return Err("event name '\{ev.name}' uses a reserved GA4/Firebase prefix")
  }
  if ev.params.length() > 25 {
    return Err("event '\{ev.name}' exceeds maximum of 25 parameters")
  }
  for pair in ev.params {
    let key = pair.0
    let val = pair.1
    match validate_ga4_ident("param key", key, 40) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match val {
      Str(s) =>
        if char_count(s) > 100 {
          return Err(
            "string param '\{key}' exceeds maximum length of 100 characters",
          )
        }
      Float(f) =>
        if f.is_nan() || f.is_inf() {
          return Err("float param '\{key}' must be finite")
        }
      Int(_) | Bool(_) => ()
    }
  }
  Ok(())
}

///|
/// Pure GA4 Measurement Protocol (`/mp/collect`) JSON payload serializer.
pub fn build_ga4_mp_payload_json(
  client_id : String,
  user_id : String?,
  user_properties : Array[(String, String)],
  events : Array[AnalyticsEvent],
) -> String {
  let root : Map[String, Json] = Map([])
  root.set("client_id", Json::string(client_id))
  match user_id {
    Some(uid) if uid != "" => root.set("user_id", Json::string(uid))
    _ => ()
  }
  if !user_properties.is_empty() {
    let props_obj : Map[String, Json] = Map([])
    for pair in user_properties {
      props_obj.set(
        pair.0,
        Json::object(Map([("value", Json::string(pair.1))])),
      )
    }
    root.set("user_properties", Json::object(props_obj))
  }
  let events_json : Array[Json] = []
  for ev in events {
    let params_obj : Map[String, Json] = Map([])
    for pair in ev.params {
      params_obj.set(pair.0, pair.1.to_json())
    }
    if !ev.items.is_empty() {
      let items_arr : Array[Json] = []
      for item in ev.items {
        items_arr.push(item.to_json())
      }
      params_obj.set("items", Json::array(items_arr))
    }
    let ev_obj : Map[String, Json] = Map([
      ("name", Json::string(ev.name)),
      ("params", Json::object(params_obj)),
    ])
    events_json.push(Json::object(ev_obj))
  }
  root.set("events", Json::array(events_json))
  Json::object(root).stringify()
}

// ============================================================================
// AnalyticsDriver trait (defaulted), MemoryAnalyticsDriver, and AnalyticsHost
// ============================================================================

///|
/// Platform/transport backend trait for product analytics. Every method has an
/// honest safe default so drivers can implement a subset cleanly.
pub(open) trait AnalyticsDriver {
  fn log_event(Self, AnalyticsEvent) -> Result[Unit, String] = _
  fn set_user_id(Self, String?) -> Bool = _
  fn set_user_property(Self, String, String?) -> Bool = _
  fn set_default_param(Self, String, AnalyticsParamValue?) -> Bool = _
  fn set_enabled(Self, Bool) -> Bool = _
  fn is_enabled(Self) -> Bool = _
  fn set_consent(Self, AnalyticsConsent) -> Bool = _
  fn consent(Self) -> AnalyticsConsent = _
  fn app_instance_id(Self) -> String? = _
  fn reset(Self) -> Bool = _
  fn flush_ga4_payload(Self) -> Result[String, String] = _
}

///|
impl AnalyticsDriver with fn log_event(_self, _ev) {
  Err("analytics driver unsupported")
}

///|
impl AnalyticsDriver with fn set_user_id(_self, _user_id) {
  false
}

///|
impl AnalyticsDriver with fn set_user_property(_self, _name, _value) {
  false
}

///|
impl AnalyticsDriver with fn set_default_param(_self, _key, _value) {
  false
}

///|
impl AnalyticsDriver with fn set_enabled(_self, _enabled) {
  false
}

///|
impl AnalyticsDriver with fn is_enabled(_self) {
  false
}

///|
impl AnalyticsDriver with fn set_consent(_self, _consent) {
  false
}

///|
impl AnalyticsDriver with fn consent(_self) {
  AnalyticsConsent::all_denied()
}

///|
impl AnalyticsDriver with fn app_instance_id(_self) {
  None
}

///|
impl AnalyticsDriver with fn reset(_self) {
  false
}

///|
impl AnalyticsDriver with fn flush_ga4_payload(_self) {
  Err("analytics flush unsupported")
}

///|
/// Deterministic in-memory `AnalyticsDriver` for tests, offline buffering, and
/// headless GA4 Measurement Protocol payload generation.
pub struct MemoryAnalyticsDriver {
  priv mut instance_seq : Int32
  priv mut instance_id : String
  priv mut enabled : Bool
  priv mut consent_state : AnalyticsConsent
  priv mut current_user_id : String?
  priv user_props : Array[(String, String)]
  priv default_params : Array[(String, AnalyticsParamValue)]
  priv pending_events : Array[AnalyticsEvent]
  priv recorded_history : Array[AnalyticsEvent]
  priv mut suppressed_events : Int32
}

///|
/// Creates a `MemoryAnalyticsDriver` (enabled with `all_granted()` consent by
/// default; override `enabled` or `consent` for privacy-first test flows).
pub fn MemoryAnalyticsDriver::new(
  app_instance_id~ : String = "app-instance-1",
  enabled~ : Bool = true,
  consent~ : AnalyticsConsent = AnalyticsConsent::all_granted(),
) -> MemoryAnalyticsDriver {
  {
    instance_seq: 1,
    instance_id: app_instance_id,
    enabled,
    consent_state: consent,
    current_user_id: None,
    user_props: [],
    default_params: [],
    pending_events: [],
    recorded_history: [],
    suppressed_events: 0,
  }
}

///|
/// Returns a copy of all events queued since the last `flush_ga4_payload` or `reset`.
pub fn MemoryAnalyticsDriver::pending_events(
  self : MemoryAnalyticsDriver,
) -> Array[AnalyticsEvent] {
  self.pending_events.copy()
}

///|
/// Returns a copy of all events recorded by this driver (including flushed ones,
/// cleared on `reset`).
pub fn MemoryAnalyticsDriver::recorded_events(
  self : MemoryAnalyticsDriver,
) -> Array[AnalyticsEvent] {
  self.recorded_history.copy()
}

///|
/// Returns the number of valid events suppressed because collection was disabled
/// or `analytics_storage` consent was `Denied`.
pub fn MemoryAnalyticsDriver::suppressed_event_count(
  self : MemoryAnalyticsDriver,
) -> Int32 {
  self.suppressed_events
}

///|
/// Returns the currently configured user ID.
pub fn MemoryAnalyticsDriver::user_id(self : MemoryAnalyticsDriver) -> String? {
  self.current_user_id
}

///|
/// Returns a copy of currently configured `(name, value)` user properties.
pub fn MemoryAnalyticsDriver::user_properties(
  self : MemoryAnalyticsDriver,
) -> Array[(String, String)] {
  self.user_props.copy()
}

///|
/// Returns a copy of currently configured `(key, value)` default event parameters.
pub fn MemoryAnalyticsDriver::default_params(
  self : MemoryAnalyticsDriver,
) -> Array[(String, AnalyticsParamValue)] {
  self.default_params.copy()
}

///|
fn MemoryAnalyticsDriver::merge_default_params(
  self : MemoryAnalyticsDriver,
  ev : AnalyticsEvent,
) -> AnalyticsEvent {
  if self.default_params.is_empty() {
    return ev
  }
  let merged : Array[(String, AnalyticsParamValue)] = ev.params.copy()
  for def_pair in self.default_params {
    let mut exists = false
    for pair in merged {
      if pair.0 == def_pair.0 {
        exists = true
        break
      }
    }
    if !exists {
      merged.push(def_pair)
    }
  }
  { ..ev, params: merged, }
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn log_event(self, ev) {
  let enriched = self.merge_default_params(ev)
  match validate_analytics_event(enriched) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !self.enabled || self.consent_state.analytics_storage != Granted {
    self.suppressed_events += 1
    return Ok(())
  }
  self.pending_events.push(enriched)
  self.recorded_history.push(enriched)
  Ok(())
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn set_user_id(
  self,
  user_id,
) {
  self.current_user_id = match user_id {
    Some(s) if s.trim().to_owned() != "" => Some(s)
    _ => None
  }
  true
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn set_user_property(
  self,
  name,
  value,
) {
  let next : Array[(String, String)] = []
  for pair in self.user_props {
    if pair.0 != name {
      next.push(pair)
    }
  }
  match value {
    Some(v) => next.push((name, v))
    None => ()
  }
  self.user_props.clear()
  for pair in next {
    self.user_props.push(pair)
  }
  true
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn set_default_param(
  self,
  key,
  value,
) {
  let next : Array[(String, AnalyticsParamValue)] = []
  for pair in self.default_params {
    if pair.0 != key {
      next.push(pair)
    }
  }
  match value {
    Some(v) => next.push((key, v))
    None => ()
  }
  self.default_params.clear()
  for pair in next {
    self.default_params.push(pair)
  }
  true
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn set_enabled(
  self,
  enabled,
) {
  self.enabled = enabled
  true
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn is_enabled(self) {
  self.enabled
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn set_consent(
  self,
  consent,
) {
  self.consent_state = consent
  true
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn consent(self) {
  self.consent_state
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn app_instance_id(self) {
  Some(self.instance_id)
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn reset(self) {
  self.current_user_id = None
  self.user_props.clear()
  self.default_params.clear()
  self.pending_events.clear()
  self.recorded_history.clear()
  self.suppressed_events = 0
  self.instance_seq += 1
  self.instance_id = "app-instance-\{self.instance_seq}"
  true
}

///|
pub impl AnalyticsDriver for MemoryAnalyticsDriver with fn flush_ga4_payload(
  self,
) {
  let payload = build_ga4_mp_payload_json(
    self.instance_id,
    self.current_user_id,
    self.user_props,
    self.pending_events,
  )
  self.pending_events.clear()
  Ok(payload)
}

///|
/// High-level validating host facade and JSON op dispatcher over `&AnalyticsDriver`.
pub struct AnalyticsHost(&AnalyticsDriver)

///|
/// Wraps a concrete `AnalyticsDriver` implementation in an `AnalyticsHost`.
pub fn[D : AnalyticsDriver] AnalyticsHost::new(driver : D) -> AnalyticsHost {
  AnalyticsHost(driver)
}

///|
/// Wraps a trait object `&AnalyticsDriver` in an `AnalyticsHost`.
pub fn AnalyticsHost::new_dyn(driver : &AnalyticsDriver) -> AnalyticsHost {
  AnalyticsHost(driver)
}

///|
/// Validates and logs an `AnalyticsEvent`.
pub fn AnalyticsHost::log_event(
  self : AnalyticsHost,
  ev : AnalyticsEvent,
) -> Result[Unit, String] {
  match validate_analytics_event(ev) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.0.log_event(ev)
}

///|
/// Convenience helper that logs a GA4 `screen_view` event.
pub fn AnalyticsHost::log_screen(
  self : AnalyticsHost,
  screen_name : String,
  screen_class~ : String? = None,
  timestamp_ms~ : Int64 = 0L,
) -> Result[Unit, String] {
  if screen_name.trim().to_owned() == "" {
    return Err("screen_name must not be empty")
  }
  let params : Array[(String, AnalyticsParamValue)] = [
    ("screen_name", Str(screen_name)),
  ]
  match screen_class {
    Some(cls) if cls.trim().to_owned() != "" =>
      params.push(("screen_class", Str(cls)))
    _ => ()
  }
  self.log_event(AnalyticsEvent::new("screen_view", params~, timestamp_ms~))
}

///|
/// Sets or clears the current user identifier (`None` clears).
pub fn AnalyticsHost::set_user_id(
  self : AnalyticsHost,
  user_id : String?,
) -> Bool {
  self.0.set_user_id(user_id)
}

///|
/// Sets or clears a user property (`None` clears). Validates key and length.
pub fn AnalyticsHost::set_user_property(
  self : AnalyticsHost,
  name : String,
  value : String?,
) -> Bool {
  match validate_ga4_ident("user property", name, 40) {
    Err(_) => return false
    Ok(_) => ()
  }
  match value {
    Some(v) => if char_count(v) > 100 { return false }
    None => ()
  }
  self.0.set_user_property(name, value)
}

///|
/// Sets or clears a default parameter merged into subsequent events.
pub fn AnalyticsHost::set_default_param(
  self : AnalyticsHost,
  key : String,
  value : AnalyticsParamValue?,
) -> Bool {
  match validate_ga4_ident("default param key", key, 40) {
    Err(_) => return false
    Ok(_) => ()
  }
  match value {
    Some(Str(s)) => if char_count(s) > 100 { return false }
    Some(Float(f)) => if f.is_nan() || f.is_inf() { return false }
    _ => ()
  }
  self.0.set_default_param(key, value)
}

///|
/// Enables or disables analytics event collection.
pub fn AnalyticsHost::set_enabled(self : AnalyticsHost, enabled : Bool) -> Bool {
  self.0.set_enabled(enabled)
}

///|
/// Returns whether analytics event collection is currently enabled.
pub fn AnalyticsHost::is_enabled(self : AnalyticsHost) -> Bool {
  self.0.is_enabled()
}

///|
/// Updates Google Consent Mode v2 flags.
pub fn AnalyticsHost::set_consent(
  self : AnalyticsHost,
  consent : AnalyticsConsent,
) -> Bool {
  self.0.set_consent(consent)
}

///|
/// Returns the current Google Consent Mode v2 state.
pub fn AnalyticsHost::consent(self : AnalyticsHost) -> AnalyticsConsent {
  self.0.consent()
}

///|
/// Returns the app instance / client identifier, if available.
pub fn AnalyticsHost::app_instance_id(self : AnalyticsHost) -> String? {
  self.0.app_instance_id()
}

///|
/// Resets analytics user identity, properties, default params, and pending queue.
pub fn AnalyticsHost::reset(self : AnalyticsHost) -> Bool {
  self.0.reset()
}

///|
/// Flushes pending events into a GA4 Measurement Protocol JSON payload.
pub fn AnalyticsHost::flush_ga4_payload(
  self : AnalyticsHost,
) -> Result[String, String] {
  self.0.flush_ga4_payload()
}

// ============================================================================
// JSON RPC dispatcher
// ============================================================================

///|
fn analytics_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn analytics_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn parse_analytics_payload_obj(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  if payload_json.trim().to_owned() == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(payload_json) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
fn json_to_param_value(j : Json) -> Result[AnalyticsParamValue, String] {
  match j {
    String(s) => Ok(Str(s))
    True => Ok(Bool(true))
    False => Ok(Bool(false))
    Number(n, repr~) => {
      let is_int = match repr {
        Some(r) => !r.contains(".") && !r.contains("e") && !r.contains("E")
        None => n.floor() == n
      }
      if is_int {
        Ok(Int(n.to_int64()))
      } else {
        Ok(Float(n))
      }
    }
    _ => Err("analytics param value must be string, number, or boolean")
  }
}

///|
fn parse_items_json(j : Json) -> Result[Array[AnalyticsItem], String] {
  match j {
    Array(arr) => {
      let items : Array[AnalyticsItem] = []
      for el in arr {
        match el {
          Object(im) => {
            let item_id = match im.get("item_id") {
              Some(String(s)) => s
              _ => return Err("item requires string field 'item_id'")
            }
            let item_name = match im.get("item_name") {
              Some(String(s)) => s
              _ => return Err("item requires string field 'item_name'")
            }
            let item_category : String? = match im.get("item_category") {
              None | Some(Null) => None
              Some(String(s)) => Some(s)
              _ => return Err("item field 'item_category' must be string")
            }
            let price : Double? = match im.get("price") {
              None | Some(Null) => None
              Some(Number(n, ..)) => Some(n)
              _ => return Err("item field 'price' must be number")
            }
            let quantity : Int32 = match im.get("quantity") {
              None | Some(Null) => 1
              Some(Number(n, ..)) => n.to_int()
              _ => return Err("item field 'quantity' must be number")
            }
            let currency : String? = match im.get("currency") {
              None | Some(Null) => None
              Some(String(s)) => Some(s)
              _ => return Err("item field 'currency' must be string")
            }
            items.push({
              item_id,
              item_name,
              item_category,
              price,
              quantity,
              currency,
            })
          }
          _ => return Err("each item must be a JSON object")
        }
      }
      Ok(items)
    }
    _ => Err("field 'items' must be an array")
  }
}

///|
fn parse_consent_field(
  obj : Map[String, Json],
  key : String,
  fallback : ConsentState,
) -> Result[ConsentState, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(fallback)
    Some(String(s)) =>
      match ConsentState::from_wire_name(s) {
        Some(st) => Ok(st)
        None => Err("invalid consent state for '\{key}': \{s}")
      }
    _ => Err("field '\{key}' must be 'granted' or 'denied'")
  }
}

///|
/// Dispatches a JSON analytics RPC operation `(op, payload_json)` and returns
/// a structured JSON response (`{"ok": true, ...}` or `{"ok": false, "error": ...}`).
pub fn AnalyticsHost::dispatch_op(
  self : AnalyticsHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match parse_analytics_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return analytics_err_json(msg)
  }
  match op {
    "log_event" | "logEvent" => {
      let name = match obj.get("name") {
        Some(String(s)) => s
        _ => return analytics_err_json("missing string field 'name'")
      }
      let params : Array[(String, AnalyticsParamValue)] = []
      match obj.get("params") {
        None | Some(Null) => ()
        Some(Object(pm)) => {
          let mut parse_err : String? = None
          pm.each(fn(k, v) {
            if parse_err is None {
              match json_to_param_value(v) {
                Ok(pv) => params.push((k, pv))
                Err(e) => parse_err = Some(e)
              }
            }
          })
          match parse_err {
            Some(e) => return analytics_err_json(e)
            None => ()
          }
        }
        _ => return analytics_err_json("field 'params' must be a JSON object")
      }
      let items : Array[AnalyticsItem] = match obj.get("items") {
        None | Some(Null) => []
        Some(raw_items) =>
          match parse_items_json(raw_items) {
            Ok(list) => list
            Err(e) => return analytics_err_json(e)
          }
      }
      let timestamp_ms : Int64 = match obj.get("timestamp_ms") {
        None | Some(Null) => 0L
        Some(Number(n, ..)) => n.to_int64()
        _ => return analytics_err_json("field 'timestamp_ms' must be a number")
      }
      match
        self.log_event(
          AnalyticsEvent::new(name, params~, items~, timestamp_ms~),
        ) {
        Ok(_) => analytics_ok_json([])
        Err(msg) => analytics_err_json(msg)
      }
    }
    "log_screen" | "logScreen" => {
      let screen_name = match obj.get("screen_name") {
        Some(String(s)) => s
        _ => return analytics_err_json("missing string field 'screen_name'")
      }
      let screen_class : String? = match obj.get("screen_class") {
        None | Some(Null) => None
        Some(String(s)) => Some(s)
        _ =>
          return analytics_err_json(
            "field 'screen_class' must be a string or null",
          )
      }
      let timestamp_ms : Int64 = match obj.get("timestamp_ms") {
        None | Some(Null) => 0L
        Some(Number(n, ..)) => n.to_int64()
        _ => return analytics_err_json("field 'timestamp_ms' must be a number")
      }
      match self.log_screen(screen_name, screen_class~, timestamp_ms~) {
        Ok(_) => analytics_ok_json([])
        Err(msg) => analytics_err_json(msg)
      }
    }
    "set_user_id" | "setUserId" => {
      let uid : String? = match obj.get("user_id") {
        None | Some(Null) => None
        Some(String(s)) => Some(s)
        _ =>
          return analytics_err_json("field 'user_id' must be a string or null")
      }
      analytics_ok_json([("applied", Json::boolean(self.set_user_id(uid)))])
    }
    "set_user_property" | "setUserProperty" => {
      let name = match obj.get("name") {
        Some(String(s)) => s
        _ => return analytics_err_json("missing string field 'name'")
      }
      let value : String? = match obj.get("value") {
        None | Some(Null) => None
        Some(String(s)) => Some(s)
        _ => return analytics_err_json("field 'value' must be a string or null")
      }
      analytics_ok_json([
        ("applied", Json::boolean(self.set_user_property(name, value))),
      ])
    }
    "set_default_param" | "setDefaultParam" => {
      let key = match obj.get("key") {
        Some(String(s)) => s
        None =>
          match obj.get("name") {
            Some(String(s)) => s
            _ =>
              return analytics_err_json("missing string field 'key' or 'name'")
          }
        _ => return analytics_err_json("field 'key' must be a string")
      }
      let value : AnalyticsParamValue? = match obj.get("value") {
        None | Some(Null) => None
        Some(j) =>
          match json_to_param_value(j) {
            Ok(v) => Some(v)
            Err(e) => return analytics_err_json(e)
          }
      }
      analytics_ok_json([
        ("applied", Json::boolean(self.set_default_param(key, value))),
      ])
    }
    "set_enabled" | "setEnabled" => {
      let enabled = match obj.get("enabled") {
        Some(True) => true
        Some(False) => false
        _ => return analytics_err_json("missing boolean field 'enabled'")
      }
      let applied = self.set_enabled(enabled)
      analytics_ok_json([
        ("applied", Json::boolean(applied)),
        ("enabled", Json::boolean(self.is_enabled())),
      ])
    }
    "is_enabled" | "isEnabled" =>
      analytics_ok_json([("enabled", Json::boolean(self.is_enabled()))])
    "set_consent" | "setConsent" => {
      let cur = self.consent()
      let analytics_storage = match
        parse_consent_field(obj, "analytics_storage", cur.analytics_storage) {
        Ok(s) => s
        Err(e) => return analytics_err_json(e)
      }
      let ad_storage = match
        parse_consent_field(obj, "ad_storage", cur.ad_storage) {
        Ok(s) => s
        Err(e) => return analytics_err_json(e)
      }
      let ad_user_data = match
        parse_consent_field(obj, "ad_user_data", cur.ad_user_data) {
        Ok(s) => s
        Err(e) => return analytics_err_json(e)
      }
      let ad_personalization = match
        parse_consent_field(obj, "ad_personalization", cur.ad_personalization) {
        Ok(s) => s
        Err(e) => return analytics_err_json(e)
      }
      let next : AnalyticsConsent = {
        analytics_storage,
        ad_storage,
        ad_user_data,
        ad_personalization,
      }
      let applied = self.set_consent(next)
      analytics_ok_json([
        ("applied", Json::boolean(applied)),
        ("consent", self.consent().to_json()),
      ])
    }
    "consent" | "get_consent" | "getConsent" =>
      analytics_ok_json([("consent", self.consent().to_json())])
    "app_instance_id" | "appInstanceId" => {
      let id_json = match self.app_instance_id() {
        Some(id) => Json::string(id)
        None => Json::null()
      }
      analytics_ok_json([("app_instance_id", id_json)])
    }
    "reset" => analytics_ok_json([("reset", Json::boolean(self.reset()))])
    "flush_ga4_payload" | "flushGa4Payload" =>
      match self.flush_ga4_payload() {
        Ok(payload) =>
          analytics_ok_json([("payload_json", Json::string(payload))])
        Err(msg) => analytics_err_json(msg)
      }
    other => analytics_err_json("unknown analytics op: \{other}")
  }
}
