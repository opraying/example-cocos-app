///|
/// Biometric-gated hardware secret storage extension (Apple Keychain
/// `SecAccessControl`, Android Keystore `setUserAuthenticationRequired`,
/// Windows Hello / DPAPI) built on backward-compatible defaulted methods of
/// `BiometricDriver`.

///|
/// Access control policy binding a stored secret to biometric / device auth.
#derive(Eq, Debug)
pub(all) enum BiometricSecretPolicy {
  BiometryCurrentSet
  BiometryAny
  DevicePasscodeOrBiometry
}

///|
/// Returns the canonical wire string name for a `BiometricSecretPolicy`.
pub fn BiometricSecretPolicy::wire_name(self : BiometricSecretPolicy) -> String {
  match self {
    BiometryCurrentSet => "biometry_current_set"
    BiometryAny => "biometry_any"
    DevicePasscodeOrBiometry => "device_passcode_or_biometry"
  }
}

///|
/// Parses a wire string into a `BiometricSecretPolicy`.
pub fn BiometricSecretPolicy::from_wire_name(
  name : String,
) -> BiometricSecretPolicy? {
  match name {
    "biometry_current_set" | "biometryCurrentSet" => Some(BiometryCurrentSet)
    "biometry_any" | "biometryAny" => Some(BiometryAny)
    "device_passcode_or_biometry" | "devicePasscodeOrBiometry" =>
      Some(DevicePasscodeOrBiometry)
    _ => None
  }
}

///|
/// Outcome of reading a biometric-protected secret.
#derive(Eq, Debug)
pub(all) enum ProtectedSecretResult {
  Value(String)
  NotFound
  AuthCancelled
  AuthFailed(String)
  Unavailable(String)
}

///|
/// Default `BiometricDriver` fallback: protected secret storage is unavailable.
impl BiometricDriver with fn put_protected_secret(_self, _key, _value, _policy) {
  Err("protected secret storage unavailable")
}

///|
/// Default `BiometricDriver` fallback: protected secret retrieval is unavailable.
impl BiometricDriver with fn get_protected_secret(_self, _key, _reason) {
  ProtectedSecretResult::Unavailable("protected secret storage unavailable")
}

///|
/// Default `BiometricDriver` fallback: returns `false` when storage is unavailable.
impl BiometricDriver with fn delete_protected_secret(_self, _key) {
  false
}

///|
/// Updates the simulated biometric hardware/enrollment status.
pub fn MemoryBiometricsDriver::set_status(
  self : MemoryBiometricsDriver,
  status : BiometricStatus,
) -> Unit {
  self.status = status
}

///|
/// Returns the number of protected secrets currently stored in memory.
pub fn MemoryBiometricsDriver::protected_secret_count(
  self : MemoryBiometricsDriver,
) -> Int32 {
  self.protected_secrets.length()
}

///|
/// Returns `true` if a protected secret exists under `key`.
pub fn MemoryBiometricsDriver::has_protected_secret(
  self : MemoryBiometricsDriver,
  key : String,
) -> Bool {
  self.protected_secrets.contains(key)
}

///|
pub impl BiometricDriver for MemoryBiometricsDriver with fn put_protected_secret(
  self,
  key,
  value,
  policy,
) {
  let clean_key = key.trim().to_owned()
  if clean_key == "" {
    return Err("secret key must not be empty")
  }
  match self.status {
    Unavailable(msg) => return Err(msg)
    NotEnrolled =>
      match policy {
        DevicePasscodeOrBiometry => ()
        BiometryCurrentSet | BiometryAny =>
          return Err("biometrics not enrolled")
      }
    Available(_) => ()
  }
  self.protected_secrets.set(clean_key, (value, policy))
  Ok(())
}

///|
pub impl BiometricDriver for MemoryBiometricsDriver with fn get_protected_secret(
  self,
  key,
  reason,
) {
  let clean_key = key.trim().to_owned()
  if clean_key == "" {
    return ProtectedSecretResult::NotFound
  }
  let (secret_value, policy) = match self.protected_secrets.get(clean_key) {
    Some(entry) => entry
    None => return ProtectedSecretResult::NotFound
  }
  match self.status {
    Unavailable(msg) => return ProtectedSecretResult::Unavailable(msg)
    NotEnrolled =>
      match policy {
        DevicePasscodeOrBiometry => {
          self.prompts.push(reason)
          match self.next_result {
            Authenticated => ProtectedSecretResult::Value(secret_value)
            Cancelled => ProtectedSecretResult::AuthCancelled
            Failed(msg) => ProtectedSecretResult::AuthFailed(msg)
          }
        }
        BiometryCurrentSet | BiometryAny => {
          self.prompts.push(reason)
          ProtectedSecretResult::AuthFailed("biometrics not enrolled")
        }
      }
    Available(_) =>
      match BiometricDriver::authenticate(self, reason) {
        Authenticated => ProtectedSecretResult::Value(secret_value)
        Cancelled => ProtectedSecretResult::AuthCancelled
        Failed(msg) => ProtectedSecretResult::AuthFailed(msg)
      }
  }
}

///|
pub impl BiometricDriver for MemoryBiometricsDriver with fn delete_protected_secret(
  self,
  key,
) {
  let clean_key = key.trim().to_owned()
  if clean_key == "" || !self.protected_secrets.contains(clean_key) {
    return false
  }
  self.protected_secrets.remove(clean_key)
  true
}

///|
/// Stores a secret gated by the given biometric access control policy.
pub fn BiometricsHost::put_protected_secret(
  self : BiometricsHost,
  key : String,
  value : String,
  policy~ : BiometricSecretPolicy = BiometryCurrentSet,
) -> Result[Unit, String] {
  if key.trim().to_owned() == "" {
    return Err("secret key must not be empty")
  }
  self.0.put_protected_secret(key, value, policy)
}

///|
/// Authenticates the user with `reason` and retrieves the protected secret for `key`.
pub fn BiometricsHost::get_protected_secret(
  self : BiometricsHost,
  key : String,
  reason : String,
) -> ProtectedSecretResult {
  if key.trim().to_owned() == "" {
    return ProtectedSecretResult::NotFound
  }
  if reason.trim().to_owned() == "" {
    return ProtectedSecretResult::AuthFailed(
      "authentication reason must not be empty",
    )
  }
  self.0.get_protected_secret(key, reason)
}

///|
/// Deletes a protected secret by `key`, returning `true` if it existed.
pub fn BiometricsHost::delete_protected_secret(
  self : BiometricsHost,
  key : String,
) -> Bool {
  if key.trim().to_owned() == "" {
    return false
  }
  self.0.delete_protected_secret(key)
}

///|
fn bio_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn bio_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn hex_nibble(code : Int32) -> Int32? {
  if code >= 0x30 && code <= 0x39 {
    Some(code - 0x30)
  } else if code >= 0x41 && code <= 0x46 {
    Some(code - 0x41 + 10)
  } else if code >= 0x61 && code <= 0x66 {
    Some(code - 0x61 + 10)
  } else {
    None
  }
}

///|
fn skip_ws(s : String, pos : Int32) -> Int32 {
  let len = s.length()
  let mut i = pos
  while i < len {
    let ch = s[i].to_int()
    if ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D {
      i += 1
    } else {
      break
    }
  }
  i
}

///|
fn parse_json_string(
  s : String,
  start : Int32,
) -> Result[(String, Int32), String] {
  let len = s.length()
  if start >= len || s[start].to_int() != 0x22 {
    return Err("expected JSON string")
  }
  let buf = StringBuilder()
  let mut i = start + 1
  while i < len {
    let code = s[i].to_int()
    if code == 0x22 {
      return Ok((buf.to_string(), i + 1))
    }
    if code == 0x5C {
      i += 1
      if i >= len {
        return Err("unterminated string escape")
      }
      let esc = s[i].to_int()
      match esc {
        0x22 => buf.write_char('"')
        0x5C => buf.write_char('\\')
        0x2F => buf.write_char('/')
        0x62 => buf.write_char('\b')
        0x66 => buf.write_char('\u000C')
        0x6E => buf.write_char('\n')
        0x72 => buf.write_char('\r')
        0x74 => buf.write_char('\t')
        0x75 => {
          if i + 4 >= len {
            return Err("truncated unicode escape")
          }
          let mut val = 0
          for k = 1; k <= 4; k = k + 1 {
            match hex_nibble(s[i + k].to_int()) {
              Some(n) => val = (val << 4) | n
              None => return Err("invalid unicode escape")
            }
          }
          buf.write_char(val.unsafe_to_char())
          i += 4
        }
        _ => return Err("unsupported escape sequence")
      }
      i += 1
    } else {
      buf.write_char(code.unsafe_to_char())
      i += 1
    }
  }
  Err("unterminated JSON string")
}

///|
fn skip_json_value(s : String, start : Int32) -> Result[Int32, String] {
  let len = s.length()
  let i = skip_ws(s, start)
  if i >= len {
    return Err("unexpected end of JSON")
  }
  let ch = s[i].to_int()
  if ch == 0x22 {
    match parse_json_string(s, i) {
      Ok((_, next)) => Ok(next)
      Err(msg) => Err(msg)
    }
  } else if ch == 0x7B || ch == 0x5B {
    let mut depth = 0
    let mut j = i
    while j < len {
      let c = s[j].to_int()
      if c == 0x22 {
        match parse_json_string(s, j) {
          Ok((_, next)) => {
            j = next
            continue
          }
          Err(msg) => return Err(msg)
        }
      }
      if c == 0x7B || c == 0x5B {
        depth += 1
      } else if c == 0x7D || c == 0x5D {
        depth -= 1
        if depth == 0 {
          return Ok(j + 1)
        }
      }
      j += 1
    }
    Err("unterminated composite JSON value")
  } else {
    let mut j = i
    while j < len {
      let c = s[j].to_int()
      if c == 0x2C ||
        c == 0x7D ||
        c == 0x5D ||
        c == 0x20 ||
        c == 0x09 ||
        c == 0x0A ||
        c == 0x0D {
        break
      }
      j += 1
    }
    if j == i {
      Err("invalid JSON value")
    } else {
      Ok(j)
    }
  }
}

///|
/// Zero-dependency flat JSON object parser extracting string fields cleanly.
fn parse_bio_payload_strings(
  payload_json : String,
) -> Result[Map[String, String], String] {
  let trimmed = payload_json.trim().to_owned()
  let out : Map[String, String] = Map([])
  if trimmed == "" {
    return Ok(out)
  }
  let len = trimmed.length()
  let mut i = skip_ws(trimmed, 0)
  if i >= len || trimmed[i].to_int() != 0x7B {
    return Err("payload must be a JSON object")
  }
  i = skip_ws(trimmed, i + 1)
  if i < len && trimmed[i].to_int() == 0x7D {
    let tail = skip_ws(trimmed, i + 1)
    if tail != len {
      return Err("unexpected trailing characters in JSON payload")
    }
    return Ok(out)
  }
  while i < len {
    let (key, after_key) = match parse_json_string(trimmed, i) {
      Ok(pair) => pair
      Err(msg) => return Err(msg)
    }
    i = skip_ws(trimmed, after_key)
    if i >= len || trimmed[i].to_int() != 0x3A {
      return Err("expected ':' after object key")
    }
    i = skip_ws(trimmed, i + 1)
    if i >= len {
      return Err("unexpected end of JSON after ':'")
    }
    if trimmed[i].to_int() == 0x22 {
      let (val, after_val) = match parse_json_string(trimmed, i) {
        Ok(pair) => pair
        Err(msg) => return Err(msg)
      }
      out.set(key, val)
      i = skip_ws(trimmed, after_val)
    } else {
      let next = match skip_json_value(trimmed, i) {
        Ok(pos) => pos
        Err(msg) => return Err(msg)
      }
      i = skip_ws(trimmed, next)
    }
    if i >= len {
      return Err("unterminated JSON object")
    }
    let sep = trimmed[i].to_int()
    if sep == 0x2C {
      i = skip_ws(trimmed, i + 1)
    } else if sep == 0x7D {
      let tail = skip_ws(trimmed, i + 1)
      if tail != len {
        return Err("unexpected trailing characters in JSON payload")
      }
      return Ok(out)
    } else {
      return Err("expected ',' or '}' in JSON object")
    }
  }
  Err("unterminated JSON object")
}

///|
fn biometric_kind_str(kind : BiometricKind) -> String {
  match kind {
    None => "none"
    TouchId => "touch_id"
    FaceId => "face_id"
    OpticId => "optic_id"
    Fingerprint => "fingerprint"
    WindowsHello => "windows_hello"
  }
}

///|
/// Dispatches a JSON biometrics / secure-store RPC operation `(op, payload_json)`.
///
/// Supported ops:
/// `availability`, `authenticate`, `put_protected_secret` / `putProtectedSecret`,
/// `get_protected_secret` / `getProtectedSecret`, `delete_protected_secret` /
/// `deleteProtectedSecret`.
pub fn BiometricsHost::dispatch_op(
  self : BiometricsHost,
  op : String,
  payload_json : String,
) -> String {
  let fields = match parse_bio_payload_strings(payload_json) {
    Ok(m) => m
    Err(msg) => return bio_err_json(msg)
  }
  match op {
    "availability" =>
      match self.availability() {
        Available(kind) =>
          bio_ok_json([
            ("status", Json::string("available")),
            ("kind", Json::string(biometric_kind_str(kind))),
          ])
        NotEnrolled => bio_ok_json([("status", Json::string("not_enrolled"))])
        Unavailable(msg) =>
          bio_ok_json([
            ("status", Json::string("unavailable")),
            ("reason", Json::string(msg)),
          ])
      }
    "authenticate" => {
      let reason = match fields.get("reason") {
        Some(r) => r
        None => return bio_err_json("missing string field 'reason'")
      }
      match self.authenticate(reason) {
        Authenticated =>
          bio_ok_json([("result", Json::string("authenticated"))])
        Cancelled => bio_ok_json([("result", Json::string("cancelled"))])
        Failed(msg) =>
          bio_ok_json([
            ("result", Json::string("failed")),
            ("reason", Json::string(msg)),
          ])
      }
    }
    "put_protected_secret" | "putProtectedSecret" => {
      let key = match fields.get("key") {
        Some(k) => k
        None => return bio_err_json("missing string field 'key'")
      }
      let value = match fields.get("value") {
        Some(v) => v
        None => return bio_err_json("missing string field 'value'")
      }
      let policy = match fields.get("policy") {
        None => BiometricSecretPolicy::BiometryCurrentSet
        Some(p) =>
          match BiometricSecretPolicy::from_wire_name(p) {
            Some(parsed) => parsed
            None => return bio_err_json("unknown biometric secret policy: \{p}")
          }
      }
      match self.put_protected_secret(key, value, policy~) {
        Ok(_) => bio_ok_json([("policy", Json::string(policy.wire_name()))])
        Err(msg) => bio_err_json(msg)
      }
    }
    "get_protected_secret" | "getProtectedSecret" => {
      let key = match fields.get("key") {
        Some(k) => k
        None => return bio_err_json("missing string field 'key'")
      }
      let reason = match fields.get("reason") {
        Some(r) => r
        None => return bio_err_json("missing string field 'reason'")
      }
      match self.get_protected_secret(key, reason) {
        Value(v) =>
          bio_ok_json([
            ("status", Json::string("value")),
            ("value", Json::string(v)),
          ])
        NotFound => bio_ok_json([("status", Json::string("not_found"))])
        AuthCancelled =>
          bio_ok_json([("status", Json::string("auth_cancelled"))])
        AuthFailed(msg) =>
          bio_ok_json([
            ("status", Json::string("auth_failed")),
            ("reason", Json::string(msg)),
          ])
        Unavailable(msg) =>
          bio_ok_json([
            ("status", Json::string("unavailable")),
            ("reason", Json::string(msg)),
          ])
      }
    }
    "delete_protected_secret" | "deleteProtectedSecret" => {
      let key = match fields.get("key") {
        Some(k) => k
        None => return bio_err_json("missing string field 'key'")
      }
      bio_ok_json([
        ("deleted", Json::boolean(self.delete_protected_secret(key))),
      ])
    }
    other => bio_err_json("unknown biometrics op: \{other}")
  }
}
