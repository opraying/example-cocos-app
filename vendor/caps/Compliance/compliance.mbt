///|
/// Portable Store Compliance capability covering Device Attestation
/// (`DCAppAttestService` / Play Integrity), App Tracking Transparency
/// (`ATTrackingManager`), and Age Signal brackets (`DeclaredAgeRange` /
/// Play Age Signals / supervised account classification).
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Cryptographic device/app attestation token bound to a caller-supplied nonce.
#derive(Eq, Debug)
pub(all) struct AttestationToken {
  provider : String
  key_id : String
  token_b64 : String
  nonce : String
  issued_at_ms : Int64
}

///|
/// App Tracking Transparency (ATT) authorization state.
#derive(Eq, Debug)
pub(all) enum TrackingAuthStatus {
  NotDetermined
  Restricted
  Denied
  Authorized
  NotApplicable
}

///|
/// Store-reported or OS-declared user age bracket for compliance gating.
#derive(Eq, Debug)
pub(all) enum AgeSignalBracket {
  Unknown
  Under13
  Age13To15
  Age16To17
  Adult18Plus
  SupervisedAccount
}

///|
/// Platform driver contract for device attestation, ATT, and age signals.
pub(open) trait ComplianceDriver {
  fn attest_device(Self, String) -> Result[AttestationToken, String] = _
  fn tracking_status(Self) -> TrackingAuthStatus = _
  fn request_tracking_auth(Self) -> TrackingAuthStatus = _
  fn request_age_signal(Self) -> Result[AgeSignalBracket, String] = _
}

///|
impl ComplianceDriver with fn attest_device(_self, _nonce) {
  Err("device attestation unavailable")
}

///|
impl ComplianceDriver with fn tracking_status(_self) {
  TrackingAuthStatus::NotApplicable
}

///|
impl ComplianceDriver with fn request_tracking_auth(self) {
  self.tracking_status()
}

///|
impl ComplianceDriver with fn request_age_signal(_self) {
  Ok(AgeSignalBracket::Unknown)
}

///|
/// Deterministic in-memory `ComplianceDriver` for tests and headless environments.
pub struct MemoryComplianceDriver {
  priv mut available : Bool
  priv provider : String
  priv key_id : String
  priv mut tracking : TrackingAuthStatus
  priv mut prompt_result : TrackingAuthStatus
  priv mut age_signal : AgeSignalBracket
  priv mut attestation_error : String?
  priv mut age_signal_error : String?
  priv mut clock_ms : Int64
  priv mut attestation_seq : Int32
  priv mut prompt_count : Int32
}

///|
/// Creates a `MemoryComplianceDriver` with configurable defaults.
pub fn MemoryComplianceDriver::new(
  available~ : Bool = true,
  provider~ : String = "memory-attest",
  key_id~ : String = "mem-key-001",
  tracking_status~ : TrackingAuthStatus = NotDetermined,
  prompt_result~ : TrackingAuthStatus = Authorized,
  age_signal~ : AgeSignalBracket = Adult18Plus,
  clock_ms~ : Int64 = 1700000000000L,
) -> MemoryComplianceDriver {
  {
    available,
    provider,
    key_id,
    tracking: tracking_status,
    prompt_result,
    age_signal,
    attestation_error: None,
    age_signal_error: None,
    clock_ms,
    attestation_seq: 0,
    prompt_count: 0,
  }
}

///|
/// Toggles whether compliance services are available.
pub fn MemoryComplianceDriver::set_available(
  self : MemoryComplianceDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Sets the simulated current ATT tracking authorization status.
pub fn MemoryComplianceDriver::set_tracking_status(
  self : MemoryComplianceDriver,
  status : TrackingAuthStatus,
) -> Unit {
  self.tracking = status
}

///|
/// Configures the status returned when `request_tracking_auth` transitions out of `NotDetermined`.
pub fn MemoryComplianceDriver::set_prompt_result(
  self : MemoryComplianceDriver,
  status : TrackingAuthStatus,
) -> Unit {
  self.prompt_result = status
}

///|
/// Sets the simulated age signal bracket.
pub fn MemoryComplianceDriver::set_age_signal(
  self : MemoryComplianceDriver,
  bracket : AgeSignalBracket,
) -> Unit {
  self.age_signal = bracket
}

///|
/// Configures an optional simulated error for `attest_device`.
pub fn MemoryComplianceDriver::set_attestation_error(
  self : MemoryComplianceDriver,
  err : String?,
) -> Unit {
  self.attestation_error = err
}

///|
/// Configures an optional simulated error for `request_age_signal`.
pub fn MemoryComplianceDriver::set_age_signal_error(
  self : MemoryComplianceDriver,
  err : String?,
) -> Unit {
  self.age_signal_error = err
}

///|
/// Updates the simulated wall-clock timestamp in milliseconds.
pub fn MemoryComplianceDriver::set_clock_ms(
  self : MemoryComplianceDriver,
  now_ms : Int64,
) -> Unit {
  self.clock_ms = now_ms
}

///|
/// Returns the number of attestation tokens issued so far.
pub fn MemoryComplianceDriver::attestation_count(
  self : MemoryComplianceDriver,
) -> Int32 {
  self.attestation_seq
}

///|
/// Returns how many times `request_tracking_auth` actually prompted from `NotDetermined`.
pub fn MemoryComplianceDriver::tracking_prompt_count(
  self : MemoryComplianceDriver,
) -> Int32 {
  self.prompt_count
}

///|
pub impl ComplianceDriver for MemoryComplianceDriver with fn attest_device(
  self,
  nonce,
) {
  if nonce.trim().to_owned() == "" {
    return Err("attestation nonce must not be empty")
  }
  if !self.available {
    return Err("device attestation unavailable")
  }
  match self.attestation_error {
    Some(msg) => return Err(msg)
    None => ()
  }
  self.attestation_seq += 1
  let seq = self.attestation_seq
  Ok({
    provider: self.provider,
    key_id: self.key_id,
    token_b64: "mem_attest_\{seq}_\{nonce}",
    nonce,
    issued_at_ms: self.clock_ms,
  })
}

///|
pub impl ComplianceDriver for MemoryComplianceDriver with fn tracking_status(
  self,
) {
  self.tracking
}

///|
pub impl ComplianceDriver for MemoryComplianceDriver with fn request_tracking_auth(
  self,
) {
  match self.tracking {
    NotDetermined => {
      self.prompt_count += 1
      self.tracking = self.prompt_result
      self.tracking
    }
    other => other
  }
}

///|
pub impl ComplianceDriver for MemoryComplianceDriver with fn request_age_signal(
  self,
) {
  if !self.available {
    return Err("age signal service unavailable")
  }
  match self.age_signal_error {
    Some(msg) => Err(msg)
    None => Ok(self.age_signal)
  }
}

///|
/// High-level portable host facade over any `ComplianceDriver`.
pub struct ComplianceHost(&ComplianceDriver)

///|
/// Wraps a concrete `ComplianceDriver` implementation in a `ComplianceHost`.
pub fn[D : ComplianceDriver] ComplianceHost::new(driver : D) -> ComplianceHost {
  ComplianceHost(driver)
}

///|
/// Wraps a trait object `&ComplianceDriver` in a `ComplianceHost`.
pub fn ComplianceHost::new_dyn(driver : &ComplianceDriver) -> ComplianceHost {
  ComplianceHost(driver)
}

///|
/// Requests a cryptographic device attestation token bound to `nonce`.
pub fn ComplianceHost::attest_device(
  self : ComplianceHost,
  nonce : String,
) -> Result[AttestationToken, String] {
  if nonce.trim().to_owned() == "" {
    return Err("attestation nonce must not be empty")
  }
  self.0.attest_device(nonce)
}

///|
/// Returns the current App Tracking Transparency authorization status.
pub fn ComplianceHost::tracking_status(
  self : ComplianceHost,
) -> TrackingAuthStatus {
  self.0.tracking_status()
}

///|
/// Requests App Tracking Transparency authorization if undetermined.
pub fn ComplianceHost::request_tracking_auth(
  self : ComplianceHost,
) -> TrackingAuthStatus {
  self.0.request_tracking_auth()
}

///|
/// Requests the user's store-declared age signal bracket.
pub fn ComplianceHost::request_age_signal(
  self : ComplianceHost,
) -> Result[AgeSignalBracket, String] {
  self.0.request_age_signal()
}

///|
/// Convenience predicate returning `true` when tracking is explicitly authorized.
pub fn ComplianceHost::is_tracking_authorized(self : ComplianceHost) -> Bool {
  self.0.tracking_status() == TrackingAuthStatus::Authorized
}

///|
fn tracking_status_str(status : TrackingAuthStatus) -> String {
  match status {
    NotDetermined => "not_determined"
    Restricted => "restricted"
    Denied => "denied"
    Authorized => "authorized"
    NotApplicable => "not_applicable"
  }
}

///|
fn age_bracket_str(bracket : AgeSignalBracket) -> String {
  match bracket {
    Unknown => "unknown"
    Under13 => "under_13"
    Age13To15 => "age_13_to_15"
    Age16To17 => "age_16_to_17"
    Adult18Plus => "adult_18_plus"
    SupervisedAccount => "supervised_account"
  }
}

///|
fn err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
/// Dispatches a JSON compliance operation against this host.
///
/// Supported ops: `"attestDevice"`, `"trackingStatus"`, `"requestTrackingAuth"`,
/// and `"requestAgeSignal"`.
pub fn ComplianceHost::dispatch_op(
  self : ComplianceHost,
  req_json : String,
) -> String {
  let parsed = @json.parse(req_json) catch {
    err => return err_json("invalid json: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return err_json("request must be a JSON object")
  }
  let op = match obj.get("op") {
    Some(String(s)) => s
    _ => return err_json("missing string field 'op'")
  }
  match op {
    "attestDevice" => {
      let nonce = match obj.get("nonce") {
        Some(String(s)) => s
        _ => return err_json("missing string field 'nonce'")
      }
      match self.attest_device(nonce) {
        Ok(tok) => {
          let t : Map[String, Json] = Map([])
          t.set("provider", Json::string(tok.provider))
          t.set("key_id", Json::string(tok.key_id))
          t.set("token_b64", Json::string(tok.token_b64))
          t.set("nonce", Json::string(tok.nonce))
          t.set("issued_at_ms", Json::number(tok.issued_at_ms.to_double()))
          let res : Map[String, Json] = Map([])
          res.set("ok", Json::boolean(true))
          res.set("token", Json::object(t))
          Json::object(res).stringify()
        }
        Err(msg) => err_json(msg)
      }
    }
    "trackingStatus" => {
      let res : Map[String, Json] = Map([])
      res.set("ok", Json::boolean(true))
      res.set(
        "status",
        Json::string(tracking_status_str(self.tracking_status())),
      )
      Json::object(res).stringify()
    }
    "requestTrackingAuth" => {
      let res : Map[String, Json] = Map([])
      res.set("ok", Json::boolean(true))
      res.set(
        "status",
        Json::string(tracking_status_str(self.request_tracking_auth())),
      )
      Json::object(res).stringify()
    }
    "requestAgeSignal" =>
      match self.request_age_signal() {
        Ok(bracket) => {
          let res : Map[String, Json] = Map([])
          res.set("ok", Json::boolean(true))
          res.set("bracket", Json::string(age_bracket_str(bracket)))
          Json::object(res).stringify()
        }
        Err(msg) => err_json(msg)
      }
    other => err_json("unknown compliance op: \{other}")
  }
}
