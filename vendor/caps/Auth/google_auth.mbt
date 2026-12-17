///|
/// Google Sign-In, OAuth 2.0 PKCE URL builder, and OAuth 2.0 Device Authorization
/// Grant (RFC 8628) capability contract (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Platform-scoped Google OAuth 2.0 client identifiers.
#derive(Eq, Debug)
pub(all) struct GoogleAuthClients {
  ios_client_id : String?
  android_client_id : String?
  web_client_id : String?
  desktop_client_id : String?
}

///|
/// Creates a `GoogleAuthClients` record with optional platform client IDs.
pub fn GoogleAuthClients::new(
  ios_client_id~ : String? = None,
  android_client_id~ : String? = None,
  web_client_id~ : String? = None,
  desktop_client_id~ : String? = None,
) -> GoogleAuthClients {
  { ios_client_id, android_client_id, web_client_id, desktop_client_id, }
}

///|
fn is_non_empty_opt(s : String?) -> Bool {
  match s {
    Some(v) => v.trim().to_owned() != ""
    None => false
  }
}

///|
/// Returns `true` if at least one non-empty Google client ID is configured.
pub fn GoogleAuthClients::has_any(self : GoogleAuthClients) -> Bool {
  is_non_empty_opt(self.ios_client_id) ||
  is_non_empty_opt(self.android_client_id) ||
  is_non_empty_opt(self.web_client_id) ||
  is_non_empty_opt(self.desktop_client_id)
}

///|
/// Parameters for initiating a Google Sign-In or device-code authorization flow.
#derive(Eq, Debug)
pub(all) struct GoogleSignInRequest {
  clients : GoogleAuthClients
  scopes : Array[String]
  nonce : String?
  hosted_domain : String?
}

///|
/// Creates a `GoogleSignInRequest` with default `openid`, `email`, and `profile` scopes.
pub fn GoogleSignInRequest::new(
  clients : GoogleAuthClients,
  scopes~ : Array[String] = ["openid", "email", "profile"],
  nonce~ : String? = None,
  hosted_domain~ : String? = None,
) -> GoogleSignInRequest {
  { clients, scopes, nonce, hosted_domain, }
}

///|
/// Authenticated Google user credential and tokens returned on successful sign-in.
#derive(Eq, Debug)
pub(all) struct GoogleUserCredential {
  user_id : String
  email : String
  display_name : String?
  avatar_url : String?
  id_token : String
  access_token : String?
  server_auth_code : String?
}

///|
/// User-facing prompt details for the OAuth 2.0 Device Authorization Grant
/// (RFC 8628) on TVs, CLIs, and constrained desktop/embedded devices.
#derive(Eq, Debug)
pub(all) struct DeviceCodePrompt {
  user_code : String
  verification_uri : String
  expires_in_sec : Int32
  interval_sec : Int32
}

///|
/// Outcome of a Google Sign-In or device-code authentication flow.
#derive(Eq, Debug)
pub(all) enum GoogleAuthResult {
  SignedIn(GoogleUserCredential)
  Cancelled
  Unavailable(String)
  Failed(String)
}

///|
let auth_uri_hex : FixedArray[Char] = [
  '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', 'A', 'B', 'C', 'D', 'E', 'F',
]

///|
fn auth_is_unreserved(b : Int32) -> Bool {
  (b >= 0x41 && b <= 0x5A) || // A-Z
  (b >= 0x61 && b <= 0x7A) || // a-z
  (b >= 0x30 && b <= 0x39) || // 0-9
  b == 0x2D || // -
  b == 0x2E || // .
  b == 0x5F || // _
  b == 0x7E // ~
}

///|
fn auth_pct_encode(s : String) -> String {
  let bytes = @utf8.encode(s)
  let buf = StringBuilder()
  for i = 0; i < bytes.length(); i = i + 1 {
    let b = bytes[i].to_int()
    if auth_is_unreserved(b) {
      buf.write_char(b.unsafe_to_char())
    } else {
      buf.write_char('%')
      buf.write_char(auth_uri_hex[(b >> 4) & 0xF])
      buf.write_char(auth_uri_hex[b & 0xF])
    }
  }
  buf.to_string()
}

///|
/// Builds a Google OAuth 2.0 authorization URL with RFC 7636 PKCE (`S256`) and
/// RFC 3986 percent-encoding suitable for iOS/macOS/Windows/Linux web-auth
/// sessions.
pub fn build_google_oauth_url(
  client_id : String,
  redirect_uri : String,
  scopes : Array[String],
  pkce : PkcePair,
  state : String,
  nonce~ : String? = None,
  hosted_domain~ : String? = None,
) -> String {
  let scope_buf = StringBuilder()
  let mut first_scope = true
  for raw in scopes {
    let s = raw.trim().to_owned()
    if s == "" {
      continue
    }
    if !first_scope {
      scope_buf.write_char(' ')
    }
    first_scope = false
    scope_buf.write_string(s)
  }
  let scope_str = if first_scope {
    "openid email profile"
  } else {
    scope_buf.to_string()
  }
  let buf = StringBuilder()
  buf.write_string("https://accounts.google.com/o/oauth2/v2/auth?client_id=")
  buf.write_string(auth_pct_encode(client_id))
  buf.write_string("&redirect_uri=")
  buf.write_string(auth_pct_encode(redirect_uri))
  buf.write_string("&response_type=code&scope=")
  buf.write_string(auth_pct_encode(scope_str))
  buf.write_string("&code_challenge=")
  buf.write_string(auth_pct_encode(pkce.challenge))
  buf.write_string("&code_challenge_method=")
  buf.write_string(auth_pct_encode(pkce.challenge_method))
  buf.write_string("&state=")
  buf.write_string(auth_pct_encode(state))
  match nonce {
    Some(n) if n != "" => {
      buf.write_string("&nonce=")
      buf.write_string(auth_pct_encode(n))
    }
    _ => ()
  }
  match hosted_domain {
    Some(hd) if hd != "" => {
      buf.write_string("&hd=")
      buf.write_string(auth_pct_encode(hd))
    }
    _ => ()
  }
  buf.to_string()
}

///|
impl AuthDriver with fn sign_in_with_google(_self, _req, on_result) {
  on_result(Unavailable("Google Sign-In unsupported on this platform"))
}

///|
impl AuthDriver with fn sign_in_google_device_code(
  _self,
  _req,
  _on_prompt,
  on_result,
) {
  on_result(Unavailable("Google device code flow unsupported on this platform"))
}

///|
impl AuthDriver with fn sign_out_google(_self) {
  Err("Google Sign-In unsupported on this platform")
}

///|
/// Configures the synthetic Google user profile returned by `MemoryAuthDriver`.
pub fn MemoryAuthDriver::set_google_profile(
  self : MemoryAuthDriver,
  user_id : String,
  email : String,
  display_name~ : String? = None,
  avatar_url~ : String? = None,
) -> Unit {
  self.google_user_id = user_id
  self.google_email = email
  self.google_display_name = display_name
  self.google_avatar_url = avatar_url
}

///|
/// Overrides the result returned by subsequent Google Sign-In / device-code calls.
pub fn MemoryAuthDriver::set_google_result_override(
  self : MemoryAuthDriver,
  res : GoogleAuthResult?,
) -> Unit {
  self.google_next_result_override = res
}

///|
/// Returns whether a Google session is currently signed in on `MemoryAuthDriver`.
pub fn MemoryAuthDriver::is_google_signed_in(self : MemoryAuthDriver) -> Bool {
  self.google_signed_in
}

///|
/// Returns the total number of Google Sign-In / device-code requests recorded.
pub fn MemoryAuthDriver::google_sign_in_count(self : MemoryAuthDriver) -> Int32 {
  self.google_sign_in_requests.length()
}

///|
/// Returns the most recent `GoogleSignInRequest` recorded by `MemoryAuthDriver`.
pub fn MemoryAuthDriver::last_google_sign_in_request(
  self : MemoryAuthDriver,
) -> GoogleSignInRequest? {
  let len = self.google_sign_in_requests.length()
  if len == 0 {
    None
  } else {
    Some(self.google_sign_in_requests[len - 1])
  }
}

///|
/// Returns the number of times `sign_out_google` succeeded on `MemoryAuthDriver`.
pub fn MemoryAuthDriver::google_sign_out_count(
  self : MemoryAuthDriver,
) -> Int32 {
  self.google_sign_out_count
}

///|
fn MemoryAuthDriver::build_google_credential(
  self : MemoryAuthDriver,
  req : GoogleSignInRequest,
  seq : Int32,
) -> GoogleUserCredential {
  let nonce_suffix = match req.nonce {
    Some(n) if n != "" => ".\{n}"
    _ => ""
  }
  let hd_suffix = match req.hosted_domain {
    Some(hd) if hd != "" => ".\{hd}"
    _ => ""
  }
  {
    user_id: self.google_user_id,
    email: self.google_email,
    display_name: self.google_display_name,
    avatar_url: self.google_avatar_url,
    id_token: "mem.google.id.\{seq}\{nonce_suffix}\{hd_suffix}",
    access_token: Some("mem-google-access-\{seq}"),
    server_auth_code: Some("mem-google-authcode-\{seq}"),
  }
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn sign_in_with_google(
  self,
  req,
  on_result,
) {
  if !self.supported {
    on_result(Unavailable("auth unsupported"))
    return
  }
  if !req.clients.has_any() {
    on_result(Failed("Google Sign-In requires at least one client_id"))
    return
  }
  self.google_sign_in_requests.push(req)
  match self.google_next_result_override {
    Some(override_res) => {
      if override_res is SignedIn(_) {
        self.google_signed_in = true
      }
      on_result(override_res)
    }
    None => {
      let seq = self.next_seq
      self.next_seq += 1
      let cred = self.build_google_credential(req, seq)
      self.google_signed_in = true
      on_result(SignedIn(cred))
    }
  }
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn sign_in_google_device_code(
  self,
  req,
  on_prompt,
  on_result,
) {
  if !self.supported {
    on_result(Unavailable("auth unsupported"))
    return
  }
  if !req.clients.has_any() {
    on_result(Failed("Google device code flow requires at least one client_id"))
    return
  }
  self.google_sign_in_requests.push(req)
  let seq = self.next_seq
  self.next_seq += 1
  on_prompt({
    user_code: "CAPS-MEM-\{seq}",
    verification_uri: "https://www.google.com/device",
    expires_in_sec: 1800,
    interval_sec: 5,
  })
  match self.google_next_result_override {
    Some(override_res) => {
      if override_res is SignedIn(_) {
        self.google_signed_in = true
      }
      on_result(override_res)
    }
    None => {
      let cred = self.build_google_credential(req, seq)
      self.google_signed_in = true
      on_result(SignedIn(cred))
    }
  }
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn sign_out_google(self) {
  if !self.supported {
    return Err("auth unsupported")
  }
  self.google_signed_in = false
  self.google_sign_out_count += 1
  Ok(())
}

///|
/// Initiates Google Sign-In via the underlying `AuthDriver`.
pub fn AuthHost::sign_in_with_google(
  self : AuthHost,
  req : GoogleSignInRequest,
  on_result : (GoogleAuthResult) -> Unit,
) -> Unit {
  self.driver.sign_in_with_google(req, on_result)
}

///|
/// Initiates the Google OAuth 2.0 Device Authorization Grant flow.
pub fn AuthHost::sign_in_google_device_code(
  self : AuthHost,
  req : GoogleSignInRequest,
  on_prompt : (DeviceCodePrompt) -> Unit,
  on_result : (GoogleAuthResult) -> Unit,
) -> Unit {
  self.driver.sign_in_google_device_code(req, on_prompt, on_result)
}

///|
/// Signs out the active Google session if supported by the driver.
pub fn AuthHost::sign_out_google(self : AuthHost) -> Result[Unit, String] {
  self.driver.sign_out_google()
}

///|
fn auth_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn auth_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn auth_parse_payload_obj(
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
fn auth_opt_string(
  obj : Map[String, Json],
  k1 : String,
  k2 : String,
) -> Result[String?, String] {
  let val = match obj.get(k1) {
    Some(v) => Some(v)
    None => obj.get(k2)
  }
  match val {
    None | Some(Null) => Ok(None)
    Some(String(s)) => Ok(Some(s))
    _ => Err("field '\{k1}' must be a string or null")
  }
}

///|
fn auth_string_array(
  obj : Map[String, Json],
  key : String,
) -> Result[Array[String], String] {
  match obj.get(key) {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[String] = []
      for item in items {
        match item {
          String(s) => out.push(s)
          _ => return Err("field '\{key}' entries must be strings")
        }
      }
      Ok(out)
    }
    _ => Err("field '\{key}' must be an array of strings")
  }
}

///|
fn auth_opt_json(v : String?) -> Json {
  match v {
    Some(s) => Json::string(s)
    None => Json::null()
  }
}

///|
fn auth_parse_google_request(
  obj : Map[String, Json],
) -> Result[GoogleSignInRequest, String] {
  let clients_src = match obj.get("clients") {
    Some(Object(cm)) => cm
    None | Some(Null) => obj
    _ => return Err("field 'clients' must be a JSON object")
  }
  let ios_client_id = match
    auth_opt_string(clients_src, "ios_client_id", "iosClientId") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let android_client_id = match
    auth_opt_string(clients_src, "android_client_id", "androidClientId") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let web_client_id = match
    auth_opt_string(clients_src, "web_client_id", "webClientId") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let desktop_client_id = match
    auth_opt_string(clients_src, "desktop_client_id", "desktopClientId") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let scopes = match auth_string_array(obj, "scopes") {
    Ok(v) => if v.length() == 0 { ["openid", "email", "profile"] } else { v }
    Err(e) => return Err(e)
  }
  let nonce = match auth_opt_string(obj, "nonce", "nonce") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let hosted_domain = match
    auth_opt_string(obj, "hosted_domain", "hostedDomain") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    clients: {
      ios_client_id,
      android_client_id,
      web_client_id,
      desktop_client_id,
    },
    scopes,
    nonce,
    hosted_domain,
  })
}

///|
fn google_cred_to_json(cred : GoogleUserCredential) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("user_id", Json::string(cred.user_id))
  m.set("email", Json::string(cred.email))
  m.set("display_name", auth_opt_json(cred.display_name))
  m.set("avatar_url", auth_opt_json(cred.avatar_url))
  m.set("id_token", Json::string(cred.id_token))
  m.set("access_token", auth_opt_json(cred.access_token))
  m.set("server_auth_code", auth_opt_json(cred.server_auth_code))
  Json::object(m)
}

///|
fn google_prompt_to_json(prompt : DeviceCodePrompt) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("user_code", Json::string(prompt.user_code))
  m.set("verification_uri", Json::string(prompt.verification_uri))
  m.set("expires_in_sec", Json::number(prompt.expires_in_sec.to_double()))
  m.set("interval_sec", Json::number(prompt.interval_sec.to_double()))
  Json::object(m)
}

///|
fn google_result_json(
  res : GoogleAuthResult,
  prompt : DeviceCodePrompt?,
) -> String {
  let obj : Map[String, Json] = Map([])
  match prompt {
    Some(p) => obj.set("prompt", google_prompt_to_json(p))
    None => ()
  }
  match res {
    SignedIn(cred) => {
      obj.set("ok", Json::boolean(true))
      obj.set("status", Json::string("signed_in"))
      obj.set("credential", google_cred_to_json(cred))
    }
    Cancelled => {
      obj.set("ok", Json::boolean(true))
      obj.set("status", Json::string("cancelled"))
    }
    Unavailable(msg) => {
      obj.set("ok", Json::boolean(false))
      obj.set("status", Json::string("unavailable"))
      obj.set("error", Json::string(msg))
    }
    Failed(msg) => {
      obj.set("ok", Json::boolean(false))
      obj.set("status", Json::string("failed"))
      obj.set("error", Json::string(msg))
    }
  }
  Json::object(obj).stringify()
}

///|
/// Dispatches a JSON authentication RPC operation `(op, payload_json)` and
/// returns a structured JSON response (`{"ok": true, ...}` or `{"ok": false, "error": ...}`).
pub fn AuthHost::dispatch_op(
  self : AuthHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match auth_parse_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return auth_err_json(msg)
  }
  match op {
    "is_supported" | "isSupported" =>
      auth_ok_json([("supported", Json::boolean(self.is_supported()))])
    "start_oauth_session" | "startOAuthSession" | "startOauthSession" => {
      let auth_url = match auth_opt_string(obj, "auth_url", "authUrl") {
        Ok(Some(s)) => s
        Ok(None) => return auth_err_json("missing string field 'auth_url'")
        Err(e) => return auth_err_json(e)
      }
      let callback_scheme = match
        auth_opt_string(obj, "callback_scheme", "callbackScheme") {
        Ok(Some(s)) => s
        Ok(None) =>
          return auth_err_json("missing string field 'callback_scheme'")
        Err(e) => return auth_err_json(e)
      }
      let ephemeral = match obj.get("ephemeral") {
        Some(True) => true
        _ => false
      }
      let mut out : Result[String, String]? = None
      self.start_oauth_session({ auth_url, callback_scheme, ephemeral, }, fn(
        r,
      ) {
        out = Some(r)
      })
      match out {
        Some(Ok(url)) => auth_ok_json([("callback_url", Json::string(url))])
        Some(Err(msg)) => auth_err_json(msg)
        None => auth_err_json("oauth session pending")
      }
    }
    "sign_in_with_apple" | "signInWithApple" => {
      let scopes = match auth_string_array(obj, "scopes") {
        Ok(v) => v
        Err(e) => return auth_err_json(e)
      }
      let nonce = match auth_opt_string(obj, "nonce", "nonce") {
        Ok(v) => v
        Err(e) => return auth_err_json(e)
      }
      let mut out : Result[AppleSignInCredential, String]? = None
      self.sign_in_with_apple({ scopes, nonce, }, fn(r) { out = Some(r) })
      match out {
        Some(Ok(cred)) => {
          let m : Map[String, Json] = Map([])
          m.set("user_id", Json::string(cred.user_id))
          m.set("email", auth_opt_json(cred.email))
          m.set("full_name", auth_opt_json(cred.full_name))
          m.set("identity_token", Json::string(cred.identity_token))
          m.set("authorization_code", Json::string(cred.authorization_code))
          auth_ok_json([("credential", Json::object(m))])
        }
        Some(Err(msg)) => auth_err_json(msg)
        None => auth_err_json("sign_in_with_apple pending")
      }
    }
    "apple_credential_state" | "appleCredentialState" => {
      let user_id = match auth_opt_string(obj, "user_id", "userId") {
        Ok(Some(s)) => s
        Ok(None) => return auth_err_json("missing string field 'user_id'")
        Err(e) => return auth_err_json(e)
      }
      let mut out : AppleCredentialState? = None
      self.apple_credential_state(user_id, fn(s) { out = Some(s) })
      let state_str = match out {
        Some(Authorized) => "authorized"
        Some(Revoked) => "revoked"
        Some(NotFound) | None => "not_found"
      }
      auth_ok_json([("state", Json::string(state_str))])
    }
    "sign_in_with_google" | "signInWithGoogle" => {
      let req = match auth_parse_google_request(obj) {
        Ok(r) => r
        Err(msg) => return auth_err_json(msg)
      }
      let mut out : GoogleAuthResult? = None
      self.sign_in_with_google(req, fn(r) { out = Some(r) })
      match out {
        Some(res) => google_result_json(res, None)
        None => auth_err_json("sign_in_with_google pending")
      }
    }
    "sign_in_google_device_code" | "signInGoogleDeviceCode" => {
      let req = match auth_parse_google_request(obj) {
        Ok(r) => r
        Err(msg) => return auth_err_json(msg)
      }
      let mut got_prompt : DeviceCodePrompt? = None
      let mut out : GoogleAuthResult? = None
      self.sign_in_google_device_code(req, fn(p) { got_prompt = Some(p) }, fn(
        r,
      ) {
        out = Some(r)
      })
      match out {
        Some(res) => google_result_json(res, got_prompt)
        None => auth_err_json("sign_in_google_device_code pending")
      }
    }
    "sign_out_google" | "signOutGoogle" =>
      match self.sign_out_google() {
        Ok(_) => auth_ok_json([])
        Err(msg) => auth_err_json(msg)
      }
    "build_google_oauth_url" | "buildGoogleOAuthUrl" | "buildGoogleOauthUrl" => {
      let client_id = match auth_opt_string(obj, "client_id", "clientId") {
        Ok(Some(s)) if s != "" => s
        Ok(_) => return auth_err_json("missing string field 'client_id'")
        Err(e) => return auth_err_json(e)
      }
      let redirect_uri = match
        auth_opt_string(obj, "redirect_uri", "redirectUri") {
        Ok(Some(s)) if s != "" => s
        Ok(_) => return auth_err_json("missing string field 'redirect_uri'")
        Err(e) => return auth_err_json(e)
      }
      let verifier = match
        auth_opt_string(obj, "code_verifier", "codeVerifier") {
        Ok(Some(s)) if s != "" => s
        Ok(_) => return auth_err_json("missing string field 'code_verifier'")
        Err(e) => return auth_err_json(e)
      }
      let state = match auth_opt_string(obj, "state", "state") {
        Ok(Some(s)) => s
        Ok(None) => return auth_err_json("missing string field 'state'")
        Err(e) => return auth_err_json(e)
      }
      let scopes = match auth_string_array(obj, "scopes") {
        Ok(v) => v
        Err(e) => return auth_err_json(e)
      }
      let nonce = match auth_opt_string(obj, "nonce", "nonce") {
        Ok(v) => v
        Err(e) => return auth_err_json(e)
      }
      let hosted_domain = match
        auth_opt_string(obj, "hosted_domain", "hostedDomain") {
        Ok(v) => v
        Err(e) => return auth_err_json(e)
      }
      let pkce = PkcePair::from_verifier(verifier)
      let url = build_google_oauth_url(
        client_id,
        redirect_uri,
        scopes,
        pkce,
        state,
        nonce~,
        hosted_domain~,
      )
      auth_ok_json([("url", Json::string(url))])
    }
    other => auth_err_json("unknown auth op: \{other}")
  }
}
