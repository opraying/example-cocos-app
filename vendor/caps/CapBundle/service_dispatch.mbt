///|
/// Unified JSON service dispatcher for `NativeCapBundle`.
///
/// `dispatch_service_op(service, op, payload_json)` is the single entry point
/// the Hermes `__hostEcosystemDispatch` extension plugs into. Hosts that already
/// expose `dispatch_op` are routed directly; the remaining mounted hosts get thin
/// JSON adapters (`status` / `is_available` plus core queries) below.
/// Unknown services answer `{"ok":false,"error":"unknown_service"}` and unknown
/// ops on adapter-backed services answer `{"ok":false,"error":"unknown_op"}`.

///|
fn service_err_json(code : String) -> String {
  Json::object({ "ok": Json::boolean(false), "error": Json::string(code) }).stringify()
}

///|
fn service_ok_json(fields : Array[(String, Json)]) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(true))
  for f in fields {
    m.set(f.0, f.1)
  }
  Json::object(m).stringify()
}

///|
fn service_status_json(available : Bool) -> String {
  service_ok_json([
    ("available", Json::boolean(available)),
    ("supported", Json::boolean(available)),
  ])
}

///|
fn service_payload_object(payload_json : String) -> Map[String, Json]? {
  if payload_json == "" {
    return Some(Map([]))
  }
  match (@json.parse(payload_json) catch { _ => return None }) {
    Object(m) => Some(m)
    Null => Some(Map([]))
    _ => None
  }
}

///|
fn service_str_field(obj : Map[String, Json], key : String) -> String? {
  match obj.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn service_str_any(obj : Map[String, Json], keys : Array[String]) -> String? {
  for k in keys {
    if service_str_field(obj, k) is Some(s) {
      return Some(s)
    }
  }
  None
}

///|
fn service_bool_any(
  obj : Map[String, Json],
  keys : Array[String],
  default : Bool,
) -> Bool {
  for k in keys {
    match obj.get(k) {
      Some(True) => return true
      Some(False) => return false
      _ => ()
    }
  }
  default
}

///|
fn service_num_any(obj : Map[String, Json], keys : Array[String]) -> Double? {
  for k in keys {
    match obj.get(k) {
      Some(Number(n, ..)) => return Some(n)
      _ => ()
    }
  }
  None
}

///|
fn service_str_array_any(
  obj : Map[String, Json],
  keys : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  for k in keys {
    match obj.get(k) {
      Some(Array(items)) => {
        for item in items {
          if item is String(s) {
            out.push(s)
          }
        }
        return out
      }
      _ => ()
    }
  }
  out
}

///|
fn service_parse_bytes_json(v : Json) -> Bytes? {
  match v {
    Array(items) => {
      let arr : Array[Byte] = []
      for item in items {
        match item {
          Number(n, ..) => {
            if n.is_nan() ||
              n.is_inf() ||
              n < 0.0 ||
              n > 255.0 ||
              n != n.floor() {
              return None
            }
            arr.push(n.to_int().to_byte())
          }
          _ => return None
        }
      }
      Some(Bytes::from_array(arr))
    }
    String(s) => Some(@utf8.encode(s))
    _ => None
  }
}

///|
fn service_bytes_any(obj : Map[String, Json], keys : Array[String]) -> Bytes? {
  for k in keys {
    match obj.get(k) {
      Some(v) => return service_parse_bytes_json(v)
      None => ()
    }
  }
  None
}

///|
fn service_bytes_to_json(data : Bytes) -> Json {
  let arr : Array[Json] = []
  for i = 0; i < data.length(); i = i + 1 {
    arr.push(Json::number(data[i].to_int().to_double()))
  }
  Json::array(arr)
}

///|
/// Merges `op` into the JSON-object payload for hosts whose `dispatch_op`
/// takes a single `{"op": ..., ...}` request document.
fn service_single_request(op : String, payload_json : String) -> String? {
  match service_payload_object(payload_json) {
    Some(m) => {
      m.set("op", Json::string(op))
      Some(Json::object(m).stringify())
    }
    None => None
  }
}

///|
fn service_is_status_op(op : String) -> Bool {
  op == "status" ||
  op == "is_available" ||
  op == "isAvailable" ||
  op == "is_supported" ||
  op == "isSupported"
}

///|
/// Adapter for hosts with a boolean availability query and no extra ops.
fn service_simple_status(op : String, available : Bool) -> String {
  if service_is_status_op(op) {
    service_status_json(available)
  } else {
    service_err_json("unknown_op")
  }
}

///|
fn NativeCapBundle::dispatch_single(
  op : String,
  payload_json : String,
  f : (String) -> String,
) -> String {
  match service_single_request(op, payload_json) {
    Some(req) => f(req)
    None => service_err_json("invalid_json")
  }
}

///|
/// Names of every service routable through `dispatch_service_op`
/// (all 33 `ECOSYSTEM_SERVICES` from `guest/core/ecosystem.mbt` plus `"biometrics"`).
pub fn NativeCapBundle::service_names() -> Array[String] {
  [
    "diagnostics", "compliance", "extensions", "recorder", "pim", "health", "device",
    "print_pdf", "gameservices", "webrtc", "maps", "biometrics", "iap", "push", "location",
    "auth", "bluetooth", "nfc", "power", "background", "speech", "now_playing", "vision",
    "gamepad", "cloud_sync", "launcher", "photos", "imageedit", "analytics", "recent_docs",
    "share", "companion",
  ]
}

///|
/// Per-session state for deferred async service calls (`pollResult`) and
/// streaming event queues (`drainEvents`).
pub struct ServiceDispatchState {
  async_results : Map[String, (String, String)]
  async_order : Array[String]
  stream_events : Map[String, Array[String]]
  stream_dropped : Map[String, Int32]
  next_req_id : Ref[Int32]
  wake : () -> Unit
}

///|
pub fn ServiceDispatchState::new(
  wake~ : () -> Unit = fn() { () },
) -> ServiceDispatchState {
  {
    async_results: Map([]),
    async_order: [],
    stream_events: Map([]),
    stream_dropped: Map([]),
    next_req_id: { val: 1, },
    wake,
  }
}

///|
/// Routes `(service, op, payload_json)` using an explicit `ServiceDispatchState`
/// and optional `allowlist` enforcement, returning its JSON response.
pub fn NativeCapBundle::dispatch_service_op_with_state(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  service : String,
  op : String,
  payload_json : String,
  allowlist? : Array[String],
) -> String {
  if allowlist is Some(allowed) {
    if service == "poll_result" || service == "pollResult" {
      if !allowed.contains("ecosystem.*") {
        return service_err_json("permission_denied")
      }
    } else if !is_ecosystem_service_allowed(allowed, service) {
      return service_err_json("permission_denied")
    }
  }
  service_normalize_unknown_op(
    self.dispatch_service_op_raw(state, service, op, payload_json),
  )
}

///|
/// Routes `(service, op, payload_json)` to the mounted capability host and
/// returns its JSON response using the bundle's default `ServiceDispatchState`.
pub fn NativeCapBundle::dispatch_service_op(
  self : NativeCapBundle,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  let state : ServiceDispatchState = {
    ..self.service_state,
    wake: self.core.wake_fn,
  }
  self.dispatch_service_op_with_state(state, service, op, payload_json)
}

///|
/// Rewrites host-specific "unknown <svc> op: x" failures into the uniform
/// `{"ok":false,"error":"unknown_op"}` envelope.
fn service_normalize_unknown_op(resp : String) -> String {
  if !resp.contains("unknown") && !resp.contains("Unknown") {
    return resp
  }
  match (@json.parse(resp) catch { _ => return resp }) {
    Object(m) =>
      match m.get("ok") {
        Some(False) => {
          let text = StringBuilder()
          for key in ["error", "code", "message"] {
            match m.get(key) {
              Some(String(s)) => text.write_string(s + " ")
              _ => ()
            }
          }
          let t = text.to_string()
          if t.contains("UnknownOp") ||
            t.contains("unknown_op") ||
            (t.contains("unknown ") && t.contains(" op")) ||
            (t.contains("Unknown ") && t.contains(" op")) {
            service_err_json("unknown_op")
          } else {
            resp
          }
        }
        _ => resp
      }
    _ => resp
  }
}

///|
const SERVICE_ASYNC_QUEUE_LIMIT : Int32 = 256

///|
const SERVICE_STREAM_QUEUE_LIMIT : Int32 = 256

///|
fn set_async_service_entry(
  state : ServiceDispatchState,
  req_id : String,
  service : String,
  value : String,
) -> Unit {
  if !state.async_results.contains(req_id) {
    state.async_order.push(req_id)
  }
  state.async_results[req_id] = (service, value)
  while state.async_order.length() > SERVICE_ASYNC_QUEUE_LIMIT {
    let oldest = state.async_order.remove(0)
    state.async_results.remove(oldest)
  }
}

///|
/// Runs an async driver operation that takes a `(String) -> Unit` JSON completion
/// callback. If the driver completes synchronously inline during `initiate`,
/// returns that JSON directly; otherwise tracks a bounded pending request and
/// returns `{"ok":true,"pending":true,"requestId":"req_N"}` immediately.
fn run_async_service_op(
  state : ServiceDispatchState,
  service : String,
  initiate : ((String) -> Unit) -> Unit,
) -> String {
  let id_num = state.next_req_id.val
  state.next_req_id.val = id_num + 1
  let req_id = "req_\{id_num}"
  let inline_done : Ref[Bool] = { val: false, }
  let inline_result : Ref[String] = { val: "", }
  let in_initiate : Ref[Bool] = { val: true, }
  let done = fn(json : String) {
    if in_initiate.val {
      inline_done.val = true
      inline_result.val = json
    } else {
      set_async_service_entry(state, req_id, service, json)
      (state.wake)()
    }
  }
  initiate(done)
  in_initiate.val = false
  if inline_done.val {
    inline_result.val
  } else {
    set_async_service_entry(state, req_id, service, "")
    service_ok_json([
      ("pending", Json::boolean(true)),
      ("requestId", Json::string(req_id)),
    ])
  }
}

///|
fn dispatch_poll_result(
  state : ServiceDispatchState,
  service : String,
  payload_json : String,
) -> String {
  match service_payload_object(payload_json) {
    None => service_err_json("invalid_json")
    Some(m) =>
      match service_str_any(m, ["requestId", "request_id"]) {
        None => service_err_json("unknown_request")
        Some(req_id) =>
          match state.async_results.get(req_id) {
            None => service_err_json("unknown_request")
            Some((owner_service, result_json)) =>
              if service != "" && owner_service != service {
                service_err_json("unknown_request")
              } else if result_json == "" {
                service_ok_json([("pending", Json::boolean(true))])
              } else {
                state.async_results.remove(req_id)
                for i = 0; i < state.async_order.length(); i = i + 1 {
                  if state.async_order[i] == req_id {
                    ignore(state.async_order.remove(i))
                    break
                  }
                }
                result_json
              }
          }
      }
  }
}

///|
fn push_service_stream_event(
  state : ServiceDispatchState,
  service : String,
  event_json : Json,
) -> Unit {
  let q = match state.stream_events.get(service) {
    Some(arr) => arr
    None => {
      let arr : Array[String] = []
      state.stream_events[service] = arr
      arr
    }
  }
  if q.length() >= SERVICE_STREAM_QUEUE_LIMIT {
    ignore(q.remove(0))
    let prev_dropped = state.stream_dropped.get(service).unwrap_or(0)
    state.stream_dropped[service] = prev_dropped + 1
  }
  q.push(event_json.stringify())
  (state.wake)()
}

///|
fn drain_service_events(
  state : ServiceDispatchState,
  service : String,
) -> String {
  let events : Array[Json] = match state.stream_events.get(service) {
    Some(q) => {
      let out : Array[Json] = []
      for s in q {
        let j = @json.parse(s) catch { _ => Json::string(s) }
        out.push(j)
      }
      q.clear()
      out
    }
    None => []
  }
  let dropped = state.stream_dropped.get(service).unwrap_or(0)
  state.stream_dropped[service] = 0
  service_ok_json([
    ("events", Json::array(events)),
    ("dropped", Json::number(dropped.to_double())),
  ])
}

///|
fn NativeCapBundle::dispatch_service_op_raw(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  service : String,
  op : String,
  payload_json : String,
) -> String {
  if service == "poll_result" || service == "pollResult" {
    return dispatch_poll_result(state, "", payload_json)
  }
  match service {
    // --- hosts with `dispatch_op(op, payload)` ---
    "pim" => self.pim_host().dispatch_op(op, payload_json)
    "health" => self.health_host().dispatch_op(op, payload_json)
    "device" => self.device_host().dispatch_op(op, payload_json)
    "biometrics" => self.biometrics_host().dispatch_op(op, payload_json)
    "companion" => self.companion_host().dispatch_op(op, payload_json)
    "photos" => {
      let h = self.photos_host()
      if service_is_status_op(op) {
        let st = h.access_status()
        let avail = st != @caps_photos.PhotoAccessStatus::Unsupported
        service_ok_json([
          ("available", Json::boolean(avail)),
          ("supported", Json::boolean(avail)),
          ("status", Json::string(st.wire_name())),
        ])
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "imageedit" => {
      let h = self.imageedit_host()
      if service_is_status_op(op) {
        service_status_json(h.is_native_codec_available())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "analytics" => {
      let h = self.analytics_host()
      if service_is_status_op(op) {
        let enabled = h.is_enabled()
        service_ok_json([
          ("available", Json::boolean(enabled)),
          ("supported", Json::boolean(enabled)),
          ("enabled", Json::boolean(enabled)),
        ])
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "recent_docs" | "recentDocs" => {
      let h = self.recent_docs_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "share" => {
      let h = self.share_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    "auth" => {
      let h = self.auth_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else {
        h.dispatch_op(op, payload_json)
      }
    }
    // --- hosts with single-request `dispatch_op(req_json)` ---
    "diagnostics" => {
      let h = self.diagnostics_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "compliance" => {
      let h = self.compliance_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "extensions" => {
      let h = self.extensions_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "recorder" => {
      let h = self.recorder_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "print_pdf" => {
      let h = self.print_pdf_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "gameservices" => {
      let h = self.gameservices_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    "webrtc" => {
      let h = self.webrtc_host()
      let eff = if op == "status" || op == "is_available" {
        "isAvailable"
      } else {
        op
      }
      // WebRTC validates `peerId` before the op name, so reject unknown ops here.
      match eff {
        "isAvailable"
        | "createPeer"
        | "createOffer"
        | "createAnswer"
        | "setRemoteDescription"
        | "addIceCandidate"
        | "openDataChannel"
        | "sendData"
        | "setMediaEnabled"
        | "peerState"
        | "dataChannelState"
        | "closePeer" =>
          NativeCapBundle::dispatch_single(eff, payload_json, fn(r) {
            h.dispatch_op(r)
          })
        _ => service_err_json("unknown_op")
      }
    }
    "maps" => {
      let h = self.maps_host()
      NativeCapBundle::dispatch_single(op, payload_json, fn(r) {
        h.dispatch_op(r)
      })
    }
    // --- thin adapters for hosts without `dispatch_op` ---
    "iap" => self.dispatch_iap_op(state, op, payload_json)
    "location" => self.dispatch_location_op(state, op, payload_json)
    "nfc" => self.dispatch_nfc_op(state, op, payload_json)
    "now_playing" =>
      service_simple_status(op, self.now_playing_host().is_supported())
    "vision" => service_simple_status(op, self.vision_host().is_supported())
    "bluetooth" => self.dispatch_bluetooth_op(state, op, payload_json)
    "push" => {
      let h = self.push_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "list_pending" {
        service_ok_json([
          (
            "count",
            Json::number(h.list_pending_scheduled().length().to_double()),
          ),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    "power" => {
      let h = self.power_host()
      if service_is_status_op(op) {
        service_ok_json([
          ("available", Json::boolean(true)),
          ("online", Json::boolean(h.is_online())),
          ("lowPower", Json::boolean(h.is_low_power())),
        ])
      } else if op == "is_online" {
        service_ok_json([("online", Json::boolean(h.is_online()))])
      } else if op == "is_low_power" {
        service_ok_json([("lowPower", Json::boolean(h.is_low_power()))])
      } else if op == "idle_seconds" {
        service_ok_json([("idleSeconds", Json::number(h.idle_seconds()))])
      } else {
        service_err_json("unknown_op")
      }
    }
    "background" => {
      let h = self.background_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "list_transfers" {
        service_ok_json([
          ("count", Json::number(h.list_transfers().length().to_double())),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    "speech" => self.dispatch_speech_op(state, op, payload_json)
    "gamepad" => {
      let h = self.gamepad_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "poll_pads" || op == "connected_pads" {
        let n = if op == "poll_pads" {
          h.poll_pads().length()
        } else {
          h.connected_pads().length()
        }
        service_ok_json([("count", Json::number(n.to_double()))])
      } else {
        service_err_json("unknown_op")
      }
    }
    "cloud_sync" => {
      let h = self.cloud_sync_host()
      if service_is_status_op(op) {
        service_status_json(h.is_cloud_available())
      } else if op == "kv_keys" {
        let keys : Array[Json] = []
        for k in h.kv_keys() {
          keys.push(Json::string(k))
        }
        service_ok_json([("keys", Json::array(keys))])
      } else if op == "kv_get" || op == "kv_set" {
        match service_payload_object(payload_json) {
          None => service_err_json("invalid_json")
          Some(m) =>
            match service_str_field(m, "key") {
              None => service_err_json("missing_key")
              Some(k) =>
                if op == "kv_get" {
                  match h.kv_get(k) {
                    Some(v) =>
                      service_ok_json([
                        ("found", Json::boolean(true)),
                        ("value", Json::string(v)),
                      ])
                    None => service_ok_json([("found", Json::boolean(false))])
                  }
                } else {
                  match service_str_field(m, "value") {
                    None => service_err_json("missing_value")
                    Some(v) =>
                      service_ok_json([
                        ("stored", Json::boolean(h.kv_set(k, v))),
                      ])
                  }
                }
            }
        }
      } else {
        service_err_json("unknown_op")
      }
    }
    "launcher" => {
      let h = self.launcher_host()
      if service_is_status_op(op) {
        service_status_json(h.is_supported())
      } else if op == "list_installed_apps" {
        service_ok_json([
          ("count", Json::number(h.list_installed_apps().length().to_double())),
        ])
      } else {
        service_err_json("unknown_op")
      }
    }
    _ => service_err_json("unknown_service")
  }
}

///|
fn iap_kind_from_str(s : String) -> @caps_iap.IapProductKind? {
  match s.to_lower() {
    "consumable" => Some(@caps_iap.IapProductKind::Consumable)
    "non_consumable" | "nonconsumable" | "non-consumable" =>
      Some(@caps_iap.IapProductKind::NonConsumable)
    "subscription" => Some(@caps_iap.IapProductKind::Subscription)
    _ => None
  }
}

///|
fn iap_kind_name(kind : @caps_iap.IapProductKind) -> String {
  match kind {
    Consumable => "consumable"
    NonConsumable => "non_consumable"
    Subscription => "subscription"
  }
}

///|
fn iap_purchase_to_json(p : @caps_iap.IapPurchase) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("productId", Json::string(p.product_id))
  m.set("purchaseToken", Json::string(p.purchase_token))
  m.set(
    "orderId",
    match p.order_id {
      Some(oid) => Json::string(oid)
      None => Json::null()
    },
  )
  m.set("acknowledged", Json::boolean(p.acknowledged))
  match p.state {
    Purchased => m.set("state", Json::string("purchased"))
    Pending => m.set("state", Json::string("pending"))
    Cancelled => m.set("state", Json::string("cancelled"))
    Failed(err) => {
      m.set("state", Json::string("failed"))
      m.set("error", Json::string(err))
    }
  }
  Json::object(m)
}

///|
fn wallet_network_from_str(s : String) -> @caps_iap.WalletNetwork {
  match s.to_lower() {
    "visa" => Visa
    "mastercard" => MasterCard
    "amex" => Amex
    "discover" => Discover
    "unionpay" => UnionPay
    "jcb" => Jcb
    _ => Custom(s)
  }
}

///|
fn NativeCapBundle::dispatch_iap_op(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  op : String,
  payload_json : String,
) -> String {
  let h = self.iap_host()
  if service_is_status_op(op) {
    return service_status_json(h.is_available())
  }
  match op {
    "poll_result" | "pollResult" =>
      dispatch_poll_result(state, "iap", payload_json)
    "query_products" | "queryProducts" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let ids = service_str_array_any(m, [
            "ids", "productIds", "product_ids",
          ])
          let kind = match service_str_field(m, "kind") {
            Some(ks) =>
              match iap_kind_from_str(ks) {
                Some(k) => k
                None => return service_err_json("invalid_kind")
              }
            None => @caps_iap.IapProductKind::Consumable
          }
          run_async_service_op(state, "iap", fn(done) {
            h.query_products(ids, kind, fn(res) {
              let json = match res {
                Ok(products) => {
                  let arr : Array[Json] = []
                  for p in products {
                    arr.push(
                      Json::object({
                        "id": Json::string(p.id),
                        "title": Json::string(p.title),
                        "description": Json::string(p.description),
                        "formattedPrice": Json::string(p.formatted_price),
                        "priceMicros": Json::number(p.price_micros.to_double()),
                        "currencyCode": Json::string(p.currency_code),
                        "kind": Json::string(iap_kind_name(p.kind)),
                      }),
                    )
                  }
                  service_ok_json([("products", Json::array(arr))])
                }
                Err(e) => service_err_json(e)
              }
              done(json)
            })
          })
        }
      }
    "launch_purchase" | "launchPurchase" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_str_any(m, ["productId", "product_id", "id"]) {
            None => service_err_json("missing_product_id")
            Some(pid) =>
              run_async_service_op(state, "iap", fn(done) {
                h.launch_purchase(pid, fn(p) {
                  done(service_ok_json([("purchase", iap_purchase_to_json(p))]))
                })
              })
          }
      }
    "acknowledge_purchase" | "acknowledgePurchase" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            service_str_any(m, ["purchaseToken", "purchase_token", "token"]) {
            None => service_err_json("missing_purchase_token")
            Some(tok) =>
              run_async_service_op(state, "iap", fn(done) {
                h.acknowledge_purchase(tok, fn(res) {
                  let json = match res {
                    Ok(_) => service_ok_json([])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
          }
      }
    "restore_purchases" | "restorePurchases" =>
      run_async_service_op(state, "iap", fn(done) {
        h.restore_purchases(fn(res) {
          let json = match res {
            Ok(list) =>
              service_ok_json([
                ("purchases", Json::array(list.map(iap_purchase_to_json))),
              ])
            Err(e) => service_err_json(e)
          }
          done(json)
        })
      })
    "can_use_wallet_pay" | "canUseWalletPay" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let nets = service_str_array_any(m, [
            "networks", "supportedNetworks", "supported_networks",
          ]).map(wallet_network_from_str)
          service_ok_json([
            ("supported", Json::boolean(h.can_use_wallet_pay(nets))),
          ])
        }
      }
    "present_wallet_pay" | "presentWalletPay" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let merchant_id = service_str_any(m, ["merchantId", "merchant_id"]).unwrap_or(
            "",
          )
          let country_code = service_str_any(m, ["countryCode", "country_code"]).unwrap_or(
            "",
          )
          let currency_code = service_str_any(m, [
            "currencyCode", "currency_code",
          ]).unwrap_or("")
          let supported_networks = service_str_array_any(m, [
            "supportedNetworks", "supported_networks", "networks",
          ]).map(wallet_network_from_str)
          let line_items : Array[@caps_iap.WalletLineItem] = []
          let raw_items = match m.get("lineItems") {
            Some(v) => Some(v)
            None => m.get("line_items")
          }
          if raw_items is Some(Array(items)) {
            for item in items {
              if item is Object(im) {
                let label = service_str_field(im, "label").unwrap_or("")
                let amount_minor = service_num_any(im, [
                    "amountMinor", "amount_minor",
                  ])
                  .unwrap_or(0.0)
                  .to_int64()
                let is_pending = service_bool_any(
                  im,
                  ["isPending", "is_pending"],
                  false,
                )
                line_items.push({ label, amount_minor, is_pending, })
              }
            }
          }
          let req : @caps_iap.WalletPayRequest = {
            merchant_id,
            country_code,
            currency_code,
            supported_networks,
            line_items,
            required_billing_contact: service_bool_any(
              m,
              ["requiredBillingContact", "required_billing_contact"],
              false,
            ),
            required_shipping_contact: service_bool_any(
              m,
              ["requiredShippingContact", "required_shipping_contact"],
              false,
            ),
          }
          match h.present_wallet_pay(req) {
            Authorized(token_json~, network~, transaction_id~) =>
              service_ok_json([
                ("status", Json::string("authorized")),
                ("tokenJson", Json::string(token_json)),
                ("network", Json::string(network)),
                ("transactionId", Json::string(transaction_id)),
              ])
            Cancelled =>
              service_ok_json([("status", Json::string("cancelled"))])
            Unavailable(reason) => service_err_json(reason)
            Failed(reason) => service_err_json(reason)
          }
        }
      }
    _ => service_err_json("unknown_op")
  }
}

///|
fn parse_location_request(
  m : Map[String, Json],
) -> @caps_location.LocationRequest {
  let precision = match service_str_field(m, "precision") {
    Some(s) if s.to_lower() == "approximate" =>
      @caps_location.LocationPrecision::Approximate
    _ => @caps_location.LocationPrecision::Precise
  }
  let background = service_bool_any(m, ["background"], false)
  let distance_filter_m = service_num_any(m, [
    "distanceFilterM", "distance_filter_m",
  ]).unwrap_or(0.0)
  @caps_location.LocationRequest::new(
    precision~,
    background~,
    distance_filter_m~,
  )
}

///|
fn coordinates_to_json(c : @caps_location.Coordinates) -> Json {
  Json::object({
    "lat": Json::number(c.lat),
    "lon": Json::number(c.lon),
    "altitude": Json::number(c.altitude),
    "accuracyM": Json::number(c.accuracy_m),
    "speedMps": Json::number(c.speed_mps),
    "headingDeg": Json::number(c.heading_deg),
    "timestampMs": Json::number(c.timestamp_ms.to_double()),
  })
}

///|
fn NativeCapBundle::dispatch_location_op(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  op : String,
  payload_json : String,
) -> String {
  let h = self.location_host()
  if service_is_status_op(op) {
    return service_status_json(h.is_supported())
  }
  match op {
    "poll_result" | "pollResult" =>
      dispatch_poll_result(state, "location", payload_json)
    "drain_events" | "drainEvents" => drain_service_events(state, "location")
    "locate" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let req = parse_location_request(m)
          run_async_service_op(state, "location", fn(done) {
            h.locate(req, fn(res) {
              let json = match res {
                Ok(coords) =>
                  service_ok_json([("coordinates", coordinates_to_json(coords))])
                Err(e) => service_err_json(e)
              }
              done(json)
            })
          })
        }
      }
    "start_watch" | "startWatch" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let req = parse_location_request(m)
          let watch_id = h.start_watch(req, fn(coords) {
            push_service_stream_event(
              state,
              "location",
              Json::object({
                "type": Json::string("location"),
                "coordinates": coordinates_to_json(coords),
              }),
            )
          })
          if watch_id < 0 {
            service_err_json("location_watch_failed")
          } else {
            service_ok_json([("watchId", Json::number(watch_id.to_double()))])
          }
        }
      }
    "stop_watch" | "stopWatch" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_num_any(m, ["watchId", "watch_id"]) {
            None => service_err_json("missing_watch_id")
            Some(n) => {
              h.stop_watch(n.to_int())
              service_ok_json([])
            }
          }
      }
    "add_geofence" | "addGeofence" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            (
              service_str_any(m, ["id", "regionId", "region_id"]),
              service_num_any(m, ["lat"]),
              service_num_any(m, ["lon"]),
              service_num_any(m, ["radiusM", "radius_m"]),
            ) {
            (Some(id), Some(lat), Some(lon), Some(radius_m)) =>
              service_ok_json([
                (
                  "added",
                  Json::boolean(h.add_geofence({ id, lat, lon, radius_m, })),
                ),
              ])
            _ => service_err_json("missing_geofence_fields")
          }
      }
    "remove_geofence" | "removeGeofence" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_str_any(m, ["id", "regionId", "region_id"]) {
            None => service_err_json("missing_geofence_id")
            Some(id) =>
              service_ok_json([
                ("removed", Json::boolean(h.remove_geofence(id))),
              ])
          }
      }
    "reverse_geocode" | "reverseGeocode" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match (service_num_any(m, ["lat"]), service_num_any(m, ["lon"])) {
            (Some(lat), Some(lon)) =>
              run_async_service_op(state, "location", fn(done) {
                h.reverse_geocode(lat, lon, fn(res) {
                  let json = match res {
                    Ok(place) =>
                      service_ok_json([
                        (
                          "place",
                          Json::object({
                            "name": Json::string(place.name),
                            "locality": Json::string(place.locality),
                            "region": Json::string(place.region),
                            "country": Json::string(place.country),
                            "postalCode": Json::string(place.postal_code),
                          }),
                        ),
                      ])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
            _ => service_err_json("missing_coordinates")
          }
      }
    _ => service_err_json("unknown_op")
  }
}

///|
fn ble_peripheral_to_json(p : @caps_bluetooth.BlePeripheral) -> Json {
  Json::object({
    "id": Json::string(p.id),
    "name": Json::string(p.name),
    "rssi": Json::number(p.rssi.to_double()),
    "serviceUuids": Json::array(p.service_uuids.map(fn(u) { Json::string(u) })),
    "connectable": Json::boolean(p.connectable),
  })
}

///|
fn NativeCapBundle::dispatch_bluetooth_op(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  op : String,
  payload_json : String,
) -> String {
  let h = self.ble_host()
  if service_is_status_op(op) || op == "is_powered_on" || op == "isPoweredOn" {
    let on = h.is_powered_on()
    return service_ok_json([
      ("available", Json::boolean(on)),
      ("supported", Json::boolean(on)),
      ("poweredOn", Json::boolean(on)),
    ])
  }
  match op {
    "poll_result" | "pollResult" =>
      dispatch_poll_result(state, "bluetooth", payload_json)
    "drain_events" | "drainEvents" => drain_service_events(state, "bluetooth")
    "start_scan" | "startScan" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let uuids = service_str_array_any(m, ["serviceUuids", "service_uuids"])
          let found : Array[Json] = []
          let in_start : Ref[Bool] = { val: true, }
          let started = h.start_scan(uuids, fn(p) {
            let pj = ble_peripheral_to_json(p)
            if in_start.val {
              found.push(pj)
            }
            push_service_stream_event(
              state,
              "bluetooth",
              Json::object({ "type": Json::string("scan"), "peripheral": pj }),
            )
          })
          in_start.val = false
          service_ok_json([
            ("started", Json::boolean(started)),
            ("peripherals", Json::array(found)),
          ])
        }
      }
    "stop_scan" | "stopScan" => {
      h.stop_scan()
      service_ok_json([])
    }
    "connect" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_str_any(m, ["peripheralId", "peripheral_id", "id"]) {
            None => service_err_json("missing_peripheral_id")
            Some(pid) =>
              run_async_service_op(state, "bluetooth", fn(done) {
                h.connect(pid, fn(res) {
                  let json = match res {
                    Ok(_) => service_ok_json([])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
          }
      }
    "disconnect" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_str_any(m, ["peripheralId", "peripheral_id", "id"]) {
            None => service_err_json("missing_peripheral_id")
            Some(pid) => {
              h.disconnect(pid)
              service_ok_json([])
            }
          }
      }
    "read_characteristic" | "readCharacteristic" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            (
              service_str_any(m, ["peripheralId", "peripheral_id", "id"]),
              service_str_any(m, ["serviceUuid", "service_uuid"]),
              service_str_any(m, [
                "characteristicUuid", "characteristic_uuid", "charUuid", "char_uuid",
              ]),
            ) {
            (Some(pid), Some(sid), Some(cid)) =>
              run_async_service_op(state, "bluetooth", fn(done) {
                h.read_characteristic(pid, sid, cid, fn(res) {
                  let json = match res {
                    Ok(data) =>
                      service_ok_json([("bytes", service_bytes_to_json(data))])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
            _ => service_err_json("missing_characteristic_fields")
          }
      }
    "write_characteristic" | "writeCharacteristic" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            (
              service_str_any(m, ["peripheralId", "peripheral_id", "id"]),
              service_str_any(m, ["serviceUuid", "service_uuid"]),
              service_str_any(m, [
                "characteristicUuid", "characteristic_uuid", "charUuid", "char_uuid",
              ]),
              service_bytes_any(m, ["value", "bytes", "data"]),
            ) {
            (Some(pid), Some(sid), Some(cid), Some(data)) => {
              let mode = match service_str_field(m, "mode") {
                Some(s) if s.to_lower() == "without_response" ||
                  s.to_lower() == "withoutresponse" =>
                  @caps_bluetooth.BleWriteMode::WithoutResponse
                _ => @caps_bluetooth.BleWriteMode::WithResponse
              }
              run_async_service_op(state, "bluetooth", fn(done) {
                h.write_characteristic(pid, sid, cid, data, mode, fn(res) {
                  let json = match res {
                    Ok(_) => service_ok_json([])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
            }
            _ => service_err_json("missing_characteristic_fields")
          }
      }
    "subscribe_characteristic" | "subscribeCharacteristic" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            (
              service_str_any(m, ["peripheralId", "peripheral_id", "id"]),
              service_str_any(m, ["serviceUuid", "service_uuid"]),
              service_str_any(m, [
                "characteristicUuid", "characteristic_uuid", "charUuid", "char_uuid",
              ]),
            ) {
            (Some(pid), Some(sid), Some(cid)) =>
              service_ok_json([
                (
                  "subscribed",
                  Json::boolean(
                    h.subscribe_characteristic(pid, sid, cid, fn(data) {
                      push_service_stream_event(
                        state,
                        "bluetooth",
                        Json::object({
                          "type": Json::string("characteristic"),
                          "peripheralId": Json::string(pid),
                          "serviceUuid": Json::string(sid),
                          "characteristicUuid": Json::string(cid),
                          "bytes": service_bytes_to_json(data),
                        }),
                      )
                    }),
                  ),
                ),
              ])
            _ => service_err_json("missing_characteristic_fields")
          }
      }
    "unsubscribe_characteristic" | "unsubscribeCharacteristic" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            (
              service_str_any(m, ["peripheralId", "peripheral_id", "id"]),
              service_str_any(m, ["serviceUuid", "service_uuid"]),
              service_str_any(m, [
                "characteristicUuid", "characteristic_uuid", "charUuid", "char_uuid",
              ]),
            ) {
            (Some(pid), Some(sid), Some(cid)) => {
              h.unsubscribe_characteristic(pid, sid, cid)
              service_ok_json([])
            }
            _ => service_err_json("missing_characteristic_fields")
          }
      }
    "start_advertising" | "startAdvertising" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let local_name = service_str_any(m, ["localName", "local_name"]).unwrap_or(
            "",
          )
          let svcs : Array[@caps_bluetooth.BleServiceSpec] = []
          if m.get("services") is Some(Array(raw_svcs)) {
            for rs in raw_svcs {
              if rs is Object(sm) {
                let uuid = service_str_field(sm, "uuid").unwrap_or("")
                let chars : Array[@caps_bluetooth.BleCharacteristicSpec] = []
                if sm.get("characteristics") is Some(Array(raw_chars)) {
                  for rc in raw_chars {
                    if rc is Object(cm) {
                      let cuuid = service_str_field(cm, "uuid").unwrap_or("")
                      let props = service_num_any(cm, ["properties"])
                        .unwrap_or(@caps_bluetooth.BLE_PROP_READ.to_double())
                        .to_int()
                      let val = service_bytes_any(cm, ["value", "bytes"]).unwrap_or(
                        b"",
                      )
                      chars.push({ uuid: cuuid, properties: props, value: val, })
                    }
                  }
                }
                svcs.push({ uuid, characteristics: chars, })
              }
            }
          }
          service_ok_json([
            (
              "advertising",
              Json::boolean(h.start_advertising(local_name, svcs)),
            ),
          ])
        }
      }
    "stop_advertising" | "stopAdvertising" => {
      h.stop_advertising()
      service_ok_json([])
    }
    _ => service_err_json("unknown_op")
  }
}

///|
fn parse_ndef_record(v : Json) -> @caps_nfc.NdefRecordKind? {
  match v {
    Object(m) =>
      match service_str_any(m, ["kind", "type"]) {
        Some("empty") => Some(Empty)
        Some("text") => {
          let lang = service_str_field(m, "lang").unwrap_or("en")
          let text = service_str_field(m, "text").unwrap_or("")
          Some(Text(lang, text))
        }
        Some("uri") =>
          match service_str_field(m, "uri") {
            Some(uri) => Some(Uri(uri))
            None => None
          }
        Some("mime") =>
          match
            (
              service_str_any(m, ["mimeType", "mime_type"]),
              service_bytes_any(m, ["data", "bytes"]),
            ) {
            (Some(mime), Some(data)) => Some(Mime(mime, data))
            _ => None
          }
        Some("external") =>
          match
            (
              service_str_any(m, ["extType", "ext_type"]),
              service_bytes_any(m, ["data", "bytes"]),
            ) {
            (Some(ext), Some(data)) => Some(External(ext, data))
            _ => None
          }
        _ => None
      }
    _ => None
  }
}

///|
fn ndef_record_to_json(rec : @caps_nfc.NdefRecordKind) -> Json {
  match rec {
    Empty => Json::object({ "kind": Json::string("empty") })
    Text(lang, text) =>
      Json::object({
        "kind": Json::string("text"),
        "lang": Json::string(lang),
        "text": Json::string(text),
      })
    Uri(uri) =>
      Json::object({ "kind": Json::string("uri"), "uri": Json::string(uri) })
    Mime(mime_type, data) =>
      Json::object({
        "kind": Json::string("mime"),
        "mimeType": Json::string(mime_type),
        "data": service_bytes_to_json(data),
      })
    External(ext_type, data) =>
      Json::object({
        "kind": Json::string("external"),
        "extType": Json::string(ext_type),
        "data": service_bytes_to_json(data),
      })
  }
}

///|
fn nfc_tag_to_json(tag : @caps_nfc.NfcTag) -> Json {
  Json::object({
    "type": Json::string("tag"),
    "uidHex": Json::string(tag.uid_hex),
    "techs": Json::array(tag.techs.map(fn(t) { Json::string(t) })),
    "records": Json::array(tag.records.map(ndef_record_to_json)),
    "writable": Json::boolean(tag.writable),
    "maxBytes": Json::number(tag.max_bytes.to_double()),
  })
}

///|
fn NativeCapBundle::dispatch_nfc_op(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  op : String,
  payload_json : String,
) -> String {
  let h = self.nfc_host()
  if service_is_status_op(op) {
    return service_status_json(h.is_available())
  }
  match op {
    "poll_result" | "pollResult" =>
      dispatch_poll_result(state, "nfc", payload_json)
    "drain_events" | "drainEvents" => drain_service_events(state, "nfc")
    "start_session" | "startSession" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let alert = service_str_any(m, ["alertMessage", "alert_message"]).unwrap_or(
            "",
          )
          service_ok_json([
            (
              "started",
              Json::boolean(
                h.start_session(alert, fn(tag) {
                  push_service_stream_event(state, "nfc", nfc_tag_to_json(tag))
                }),
              ),
            ),
          ])
        }
      }
    "stop_session" | "stopSession" => {
      h.stop_session()
      service_ok_json([])
    }
    "write_ndef" | "writeNdef" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_str_any(m, ["uidHex", "uid_hex", "uid"]) {
            None => service_err_json("missing_uid_hex")
            Some(uid_hex) => {
              let records : Array[@caps_nfc.NdefRecordKind] = []
              if m.get("records") is Some(Array(raw_recs)) {
                for r in raw_recs {
                  match parse_ndef_record(r) {
                    Some(rec) => records.push(rec)
                    None => return service_err_json("invalid_ndef_record")
                  }
                }
              }
              run_async_service_op(state, "nfc", fn(done) {
                h.write_ndef(uid_hex, records, fn(res) {
                  let json = match res {
                    Ok(_) => service_ok_json([])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
            }
          }
      }
    "transceive_apdu" | "transceiveApdu" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match
            (
              service_str_any(m, ["uidHex", "uid_hex", "uid"]),
              service_bytes_any(m, ["apdu", "bytes", "data"]),
            ) {
            (Some(uid_hex), Some(apdu)) =>
              run_async_service_op(state, "nfc", fn(done) {
                h.transceive_apdu(uid_hex, apdu, fn(res) {
                  let json = match res {
                    Ok(resp) =>
                      service_ok_json([
                        ("response", service_bytes_to_json(resp)),
                      ])
                    Err(e) => service_err_json(e)
                  }
                  done(json)
                })
              })
            _ => service_err_json("missing_apdu_fields")
          }
      }
    _ => service_err_json("unknown_op")
  }
}

///|
fn tts_voice_to_json(v : @caps_speech.TtsVoice) -> Json {
  Json::object({
    "id": Json::string(v.id),
    "name": Json::string(v.name),
    "locale": Json::string(v.locale),
  })
}

///|
fn NativeCapBundle::dispatch_speech_op(
  self : NativeCapBundle,
  state : ServiceDispatchState,
  op : String,
  payload_json : String,
) -> String {
  let h = self.speech_host()
  if service_is_status_op(op) {
    let stt = h.is_stt_available()
    let tts = h.is_tts_available()
    return service_ok_json([
      ("available", Json::boolean(stt || tts)),
      ("stt", Json::boolean(stt)),
      ("tts", Json::boolean(tts)),
    ])
  }
  match op {
    "drain_events" | "drainEvents" => drain_service_events(state, "speech")
    "voices" | "voices_for_locale" | "voicesForLocale" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let list = match service_str_field(m, "locale") {
            Some(loc) if loc != "" => h.voices_for_locale(loc)
            _ => h.voices()
          }
          service_ok_json([
            ("count", Json::number(list.length().to_double())),
            ("voices", Json::array(list.map(tts_voice_to_json))),
          ])
        }
      }
    "start_stt" | "startStt" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) => {
          let locale = service_str_field(m, "locale").unwrap_or("en-US")
          let interim_results = service_bool_any(
            m,
            ["interimResults", "interim_results"],
            true,
          )
          let on_device_only = service_bool_any(
            m,
            ["onDeviceOnly", "on_device_only"],
            false,
          )
          let opts = @caps_speech.SttOptions::new(
            locale~,
            interim_results~,
            on_device_only~,
          )
          match
            h.start_stt(opts, fn(t) {
              push_service_stream_event(
                state,
                "speech",
                Json::object({
                  "type": Json::string("transcript"),
                  "text": Json::string(t.text),
                  "isFinal": Json::boolean(t.is_final),
                  "confidence": Json::number(t.confidence),
                }),
              )
            }) {
            Ok(_) => service_ok_json([])
            Err(e) => service_err_json(e)
          }
        }
      }
    "stop_stt" | "stopStt" => {
      h.stop_stt()
      service_ok_json([])
    }
    "speak" =>
      match service_payload_object(payload_json) {
        None => service_err_json("invalid_json")
        Some(m) =>
          match service_str_field(m, "text") {
            None => service_err_json("missing_text")
            Some(text) => {
              let locale = service_str_field(m, "locale").unwrap_or("en-US")
              let voice_id = service_str_any(m, ["voiceId", "voice_id"])
              let rate = service_num_any(m, ["rate"]).unwrap_or(1.0)
              let pitch = service_num_any(m, ["pitch"]).unwrap_or(1.0)
              let volume = service_num_any(m, ["volume"]).unwrap_or(1.0)
              let spec = @caps_speech.TtsSpeakSpec::new(
                text,
                locale~,
                voice_id~,
                rate~,
                pitch~,
                volume~,
              )
              match h.speak(spec) {
                Ok(_) => service_ok_json([])
                Err(e) => service_err_json(e)
              }
            }
          }
      }
    "stop_speaking" | "stopSpeaking" => {
      h.stop_speaking()
      service_ok_json([])
    }
    _ => service_err_json("unknown_op")
  }
}
