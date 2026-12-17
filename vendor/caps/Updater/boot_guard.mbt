///|
/// OTA anti-brick boot guard and monotonic anti-replay metadata (`native+js`, 0 C stubs).
///
/// Tracks pending/active/previous OTA bundle versions and monotonic counters in a
/// pure JSON document (`boot_meta.json`). On each launch `begin_ota_boot` increments
/// the consecutive unconfirmed boot counter; if it exceeds `max_attempts` (default 2),
/// the pending OTA is automatically rolled back to the bundled app payload. Once the
/// guest renders healthy frames or signals readiness, `mark_ota_boot_healthy` promotes
/// the pending OTA to confirmed active and resets the attempt counter to 0.

///|
pub const OTA_DEFAULT_MAX_ATTEMPTS : Int32 = 2

///|
const MAX_SAFE_JSON_UINT64 : UInt64 = 9007199254740991UL

///|
/// Persisted OTA boot-guard state stored as JSON (e.g. `app-ota/boot_meta.json`).
#derive(Eq, Debug)
pub(all) struct OtaBootMeta {
  active_version : String
  active_counter : UInt64
  pending_version : String?
  pending_counter : UInt64?
  previous_version : String?
  previous_counter : UInt64?
  unconfirmed_attempts : Int32
  max_attempts : Int32
  bundle_path : String
  last_rollback_reason : String?
}

///|
/// Boot decision returned by `begin_ota_boot`.
#derive(Eq, Debug)
pub(all) enum OtaBootDecision {
  LoadOta(String)
  RollbackToBundled(String)
  UseBundled
}

///|
/// Constructs an `OtaBootMeta` with sensible defaults (`max_attempts = 2`).
pub fn OtaBootMeta::new(
  active_version~ : String = "",
  active_counter~ : UInt64 = 0UL,
  pending_version~ : String? = None,
  pending_counter~ : UInt64? = None,
  previous_version~ : String? = None,
  previous_counter~ : UInt64? = None,
  unconfirmed_attempts~ : Int32 = 0,
  max_attempts~ : Int32 = OTA_DEFAULT_MAX_ATTEMPTS,
  bundle_path~ : String = "",
  last_rollback_reason~ : String? = None,
) -> OtaBootMeta {
  {
    active_version,
    active_counter,
    pending_version,
    pending_counter,
    previous_version,
    previous_counter,
    unconfirmed_attempts: if unconfirmed_attempts < 0 {
      0
    } else {
      unconfirmed_attempts
    },
    max_attempts: if max_attempts <= 0 {
      OTA_DEFAULT_MAX_ATTEMPTS
    } else {
      max_attempts
    },
    bundle_path,
    last_rollback_reason,
  }
}

///|
/// Default empty `OtaBootMeta` (no active or pending OTA, `max_attempts = 2`).
pub fn OtaBootMeta::default() -> OtaBootMeta {
  OtaBootMeta::new()
}

///|
/// Validates monotonic OTA anti-replay progression.
/// Rejects downgrades and replays where `candidate_counter <= current_counter`.
pub fn validate_ota_monotonic(
  current_counter : UInt64,
  candidate_counter : UInt64,
) -> Bool {
  candidate_counter > current_counter
}

///|
fn encode_u64_json(v : UInt64) -> Json {
  if v <= MAX_SAFE_JSON_UINT64 {
    Json::number(v.to_double())
  } else {
    Json::string(v.to_string())
  }
}

///|
fn encode_opt_string_json(v : String?) -> Json {
  match v {
    Some(s) => Json::string(s)
    None => Json::null()
  }
}

///|
fn encode_opt_u64_json(v : UInt64?) -> Json {
  match v {
    Some(n) => encode_u64_json(n)
    None => Json::null()
  }
}

///|
fn parse_u64_decimal(s : String) -> UInt64? {
  let trimmed = s.trim(chars=" \t\r\n").to_owned()
  if trimmed.length() == 0 {
    return None
  }
  let mut acc = 0UL
  let max_div10 = 1844674407370955161UL
  let max_mod10 = 5UL
  for c in trimmed {
    let cp = c.to_int()
    if cp < '0'.to_int() || cp > '9'.to_int() {
      return None
    }
    let digit = (cp - '0'.to_int()).to_uint64()
    if acc > max_div10 || (acc == max_div10 && digit > max_mod10) {
      return None
    }
    acc = acc * 10UL + digit
  }
  Some(acc)
}

///|
fn parse_json_u64_field(
  obj : Map[String, Json],
  key : String,
  default_val : UInt64,
) -> UInt64 raise UpdaterError {
  match obj.get(key) {
    None | Some(Null) => default_val
    Some(Number(n, ..)) =>
      if n < 0.0 || n != n || n.is_inf() {
        raise ManifestError("field '\{key}' must be a non-negative integer")
      } else {
        n.to_uint64()
      }
    Some(String(s)) =>
      match parse_u64_decimal(s) {
        Some(v) => v
        None => raise ManifestError("field '\{key}' has invalid uint64 string")
      }
    Some(_) =>
      raise ManifestError("field '\{key}' must be a non-negative integer")
  }
}

///|
fn parse_json_opt_u64_field(
  obj : Map[String, Json],
  key : String,
) -> UInt64? raise UpdaterError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(Number(n, ..)) =>
      if n < 0.0 || n != n || n.is_inf() {
        raise ManifestError("field '\{key}' must be a non-negative integer")
      } else {
        Some(n.to_uint64())
      }
    Some(String(s)) =>
      match parse_u64_decimal(s) {
        Some(v) => Some(v)
        None => raise ManifestError("field '\{key}' has invalid uint64 string")
      }
    Some(_) =>
      raise ManifestError("field '\{key}' must be a non-negative integer")
  }
}

///|
fn parse_json_str_or_default(
  obj : Map[String, Json],
  key : String,
  default_val : String,
) -> String raise UpdaterError {
  match obj.get(key) {
    None | Some(Null) => default_val
    Some(String(s)) => s
    Some(_) => raise ManifestError("field '\{key}' must be a string")
  }
}

///|
fn parse_json_i32_or_default(
  obj : Map[String, Json],
  key : String,
  default_val : Int32,
) -> Int32 raise UpdaterError {
  match obj.get(key) {
    None | Some(Null) => default_val
    Some(Number(n, ..)) =>
      if n < 0.0 || n != n || n.is_inf() {
        raise ManifestError("field '\{key}' must be a non-negative integer")
      } else {
        n.to_int()
      }
    Some(_) =>
      raise ManifestError("field '\{key}' must be a non-negative integer")
  }
}

///|
/// Serializes `OtaBootMeta` to a `Json` object.
pub fn OtaBootMeta::to_json(self : OtaBootMeta) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set("active_version", Json::string(self.active_version))
  obj.set("active_counter", encode_u64_json(self.active_counter))
  obj.set("pending_version", encode_opt_string_json(self.pending_version))
  obj.set("pending_counter", encode_opt_u64_json(self.pending_counter))
  obj.set("previous_version", encode_opt_string_json(self.previous_version))
  obj.set("previous_counter", encode_opt_u64_json(self.previous_counter))
  obj.set(
    "unconfirmed_attempts",
    Json::number(self.unconfirmed_attempts.to_double()),
  )
  obj.set("max_attempts", Json::number(self.max_attempts.to_double()))
  obj.set("bundle_path", Json::string(self.bundle_path))
  obj.set(
    "last_rollback_reason",
    encode_opt_string_json(self.last_rollback_reason),
  )
  Json::object(obj)
}

///|
/// Serializes `OtaBootMeta` to a JSON string.
pub fn OtaBootMeta::to_json_string(self : OtaBootMeta) -> String {
  self.to_json().stringify()
}

///|
/// Decodes `OtaBootMeta` from a parsed `Json` object.
pub fn OtaBootMeta::from_json(raw : Json) -> OtaBootMeta raise UpdaterError {
  let obj = match raw {
    Object(m) => m
    _ => raise ManifestError("OTA boot metadata must be a JSON object")
  }
  let active_version = parse_json_str_or_default(obj, "active_version", "")
  let active_counter = parse_json_u64_field(obj, "active_counter", 0UL)
  let pending_version = json_opt_string(obj, "pending_version")
  let pending_counter = parse_json_opt_u64_field(obj, "pending_counter")
  let previous_version = json_opt_string(obj, "previous_version")
  let previous_counter = parse_json_opt_u64_field(obj, "previous_counter")
  let unconfirmed_attempts = parse_json_i32_or_default(
    obj, "unconfirmed_attempts", 0,
  )
  let raw_max_attempts = parse_json_i32_or_default(
    obj,
    "max_attempts",
    OTA_DEFAULT_MAX_ATTEMPTS,
  )
  let max_attempts = if raw_max_attempts <= 0 {
    OTA_DEFAULT_MAX_ATTEMPTS
  } else {
    raw_max_attempts
  }
  let bundle_path = parse_json_str_or_default(obj, "bundle_path", "")
  let last_rollback_reason = json_opt_string(obj, "last_rollback_reason")
  {
    active_version,
    active_counter,
    pending_version,
    pending_counter,
    previous_version,
    previous_counter,
    unconfirmed_attempts,
    max_attempts,
    bundle_path,
    last_rollback_reason,
  }
}

///|
/// Decodes `OtaBootMeta` from a JSON string.
pub fn OtaBootMeta::from_json_string(
  raw : String,
) -> OtaBootMeta raise UpdaterError {
  let parsed = @json.parse(raw) catch {
    err => raise ManifestError("invalid OTA boot metadata JSON: \{err}")
  }
  OtaBootMeta::from_json(parsed)
}

///|
/// Stages a candidate OTA update into `meta_json` after enforcing monotonic
/// anti-replay validation against both `active_counter` and any `pending_counter`.
/// Returns updated JSON on success or an error reason if rejected.
pub fn stage_ota_boot(
  meta_json : String,
  candidate_version : String,
  candidate_counter : UInt64,
  bundle_path : String,
  max_attempts~ : Int32 = OTA_DEFAULT_MAX_ATTEMPTS,
) -> Result[String, String] {
  if candidate_version.length() == 0 {
    return Err("candidate_version must not be empty")
  }
  if bundle_path.length() == 0 {
    return Err("bundle_path must not be empty")
  }
  let base = if meta_json.trim(chars=" \t\r\n").length() == 0 {
    OtaBootMeta::default()
  } else {
    OtaBootMeta::from_json_string(meta_json) catch {
      _ => OtaBootMeta::default()
    }
  }
  let current_high_water = match base.pending_counter {
    Some(pc) if pc > base.active_counter => pc
    _ => base.active_counter
  }
  if !validate_ota_monotonic(current_high_water, candidate_counter) {
    return Err(
      "OTA monotonic anti-replay rejected: candidate_counter \{candidate_counter} <= current_counter \{current_high_water}",
    )
  }
  let resolved_max = if max_attempts <= 0 {
    if base.max_attempts > 0 {
      base.max_attempts
    } else {
      OTA_DEFAULT_MAX_ATTEMPTS
    }
  } else {
    max_attempts
  }
  let next : OtaBootMeta = {
    ..base,
    pending_version: Some(candidate_version),
    pending_counter: Some(candidate_counter),
    unconfirmed_attempts: 0,
    max_attempts: resolved_max,
    bundle_path,
    last_rollback_reason: None,
  }
  Ok(next.to_json_string())
}

///|
/// Evaluates `meta_json` on application startup and returns the boot decision
/// along with the updated `boot_meta.json` string to persist atomically.
///
/// - Empty JSON -> `(UseBundled, default_json)`.
/// - Corrupt JSON -> `(RollbackToBundled(reason), reset_json)` so a corrupted
///   metadata file never bricks startup.
/// - Pending OTA present -> increments `unconfirmed_attempts`; if
///   `attempts > max_attempts` (default 2), resets pending state and returns
///   `(RollbackToBundled(reason), reset_json)`; otherwise returns
///   `(LoadOta(path), updated_json)`.
/// - Confirmed active OTA present (no pending OTA, non-empty `active_version`
///   and bundle path) -> `(LoadOta(path), meta_json)`.
/// - Otherwise -> `(UseBundled, meta_json)`.
pub fn begin_ota_boot(
  meta_json : String,
  ota_bundle_path : String,
) -> (OtaBootDecision, String) {
  let trimmed = meta_json.trim(chars=" \t\r\n").to_owned()
  if trimmed.length() == 0 {
    return (UseBundled, OtaBootMeta::default().to_json_string())
  }
  let meta = OtaBootMeta::from_json_string(trimmed) catch {
    err => {
      let reason = "corrupt OTA boot metadata: \{err}"
      let reset = OtaBootMeta::new(last_rollback_reason=Some(reason))
      return (RollbackToBundled(reason), reset.to_json_string())
    }
  }
  let max_attempts = if meta.max_attempts <= 0 {
    OTA_DEFAULT_MAX_ATTEMPTS
  } else {
    meta.max_attempts
  }
  let resolved_path = if meta.bundle_path.length() > 0 {
    meta.bundle_path
  } else {
    ota_bundle_path
  }
  match meta.pending_version {
    Some(pending_ver) if pending_ver.length() > 0 => {
      // Reject non-monotonic pending counter if present.
      match meta.pending_counter {
        Some(pc) if !validate_ota_monotonic(meta.active_counter, pc) => {
          let reason = "OTA monotonic counter replay/downgrade rejected: \{pc} <= \{meta.active_counter}"
          let rolled_back : OtaBootMeta = {
            ..meta,
            active_version: "",
            pending_version: None,
            pending_counter: None,
            previous_version: Some(pending_ver),
            previous_counter: Some(pc),
            unconfirmed_attempts: 0,
            max_attempts,
            bundle_path: "",
            last_rollback_reason: Some(reason),
          }
          return (RollbackToBundled(reason), rolled_back.to_json_string())
        }
        _ => ()
      }
      if resolved_path.length() == 0 {
        let reason = "pending OTA '\{pending_ver}' has empty bundle path"
        let rolled_back : OtaBootMeta = {
          ..meta,
          active_version: "",
          pending_version: None,
          pending_counter: None,
          previous_version: Some(pending_ver),
          previous_counter: meta.pending_counter,
          unconfirmed_attempts: 0,
          max_attempts,
          bundle_path: "",
          last_rollback_reason: Some(reason),
        }
        return (RollbackToBundled(reason), rolled_back.to_json_string())
      }
      let next_attempts = meta.unconfirmed_attempts + 1
      if next_attempts > max_attempts {
        let reason = "OTA '\{pending_ver}' exceeded max unconfirmed boot attempts (\{max_attempts})"
        let rolled_back : OtaBootMeta = {
          ..meta,
          active_version: "",
          pending_version: None,
          pending_counter: None,
          previous_version: Some(pending_ver),
          previous_counter: meta.pending_counter,
          unconfirmed_attempts: 0,
          max_attempts,
          bundle_path: "",
          last_rollback_reason: Some(reason),
        }
        return (RollbackToBundled(reason), rolled_back.to_json_string())
      }
      let next_meta : OtaBootMeta = {
        ..meta,
        unconfirmed_attempts: next_attempts,
        max_attempts,
        bundle_path: resolved_path,
      }
      (LoadOta(resolved_path), next_meta.to_json_string())
    }
    _ =>
      if meta.active_version.length() > 0 && resolved_path.length() > 0 {
        let stable : OtaBootMeta = {
          ..meta,
          pending_version: None,
          pending_counter: None,
          unconfirmed_attempts: 0,
          max_attempts,
          bundle_path: resolved_path,
        }
        (LoadOta(resolved_path), stable.to_json_string())
      } else {
        let clean : OtaBootMeta = {
          ..meta,
          pending_version: None,
          pending_counter: None,
          unconfirmed_attempts: 0,
          max_attempts,
        }
        (UseBundled, clean.to_json_string())
      }
  }
}

///|
/// Marks the currently booted OTA healthy: promotes any pending OTA version &
/// monotonic counter to confirmed active, records the prior active version in
/// `previous_*`, resets `unconfirmed_attempts` to 0, and clears rollback reason.
/// Resilient to empty or corrupt JSON (returns clean default JSON).
pub fn mark_ota_boot_healthy(meta_json : String) -> String {
  let trimmed = meta_json.trim(chars=" \t\r\n").to_owned()
  if trimmed.length() == 0 {
    return OtaBootMeta::default().to_json_string()
  }
  let meta = OtaBootMeta::from_json_string(trimmed) catch {
    _ => return OtaBootMeta::default().to_json_string()
  }
  let max_attempts = if meta.max_attempts <= 0 {
    OTA_DEFAULT_MAX_ATTEMPTS
  } else {
    meta.max_attempts
  }
  match meta.pending_version {
    Some(pending_ver) if pending_ver.length() > 0 => {
      let prev_ver = if meta.active_version.length() > 0 {
        Some(meta.active_version)
      } else {
        meta.previous_version
      }
      let prev_counter = if meta.active_version.length() > 0 {
        Some(meta.active_counter)
      } else {
        meta.previous_counter
      }
      let promoted_counter = match meta.pending_counter {
        Some(pc) if pc > meta.active_counter => pc
        _ => meta.active_counter
      }
      let confirmed : OtaBootMeta = {
        ..meta,
        active_version: pending_ver,
        active_counter: promoted_counter,
        pending_version: None,
        pending_counter: None,
        previous_version: prev_ver,
        previous_counter: prev_counter,
        unconfirmed_attempts: 0,
        max_attempts,
        last_rollback_reason: None,
      }
      confirmed.to_json_string()
    }
    _ => {
      let confirmed : OtaBootMeta = {
        ..meta,
        pending_version: None,
        pending_counter: None,
        unconfirmed_attempts: 0,
        max_attempts,
      }
      confirmed.to_json_string()
    }
  }
}
