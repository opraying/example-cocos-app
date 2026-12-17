///|
/// Portable authentication capability contract (`supported_targets = "native+js"`, zero C stubs):
/// RFC 7636 PKCE (`S256`), OAuth 2.0 web authentication sessions (`ASWebAuthenticationSession` /
/// Custom Tabs / WebAuthBroker), Sign in with Apple (`ASAuthorizationAppleIDProvider`), and
/// FIDO2 / WebAuthn Passkeys (`ASAuthorizationPlatformPublicKeyCredentialProvider` /
/// Android Credential Manager / WebAuthn).

///|
let b64url_alphabet : FixedArray[Char] = [
  'A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P',
  'Q', 'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', 'a', 'b', 'c', 'd', 'e', 'f',
  'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 's', 't', 'u', 'v',
  'w', 'x', 'y', 'z', '0', '1', '2', '3', '4', '5', '6', '7', '8', '9', '-', '_',
]

///|
/// RFC 4648 Section 5 unpadded base64url encoder.
pub fn base64url_encode(data : Bytes) -> String {
  let len = data.length()
  let buf = StringBuilder()
  let mut i = 0
  while i + 3 <= len {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    let b2 = data[i + 2].to_int()
    let n = (b0 << 16) | (b1 << 8) | b2
    buf.write_char(b64url_alphabet[(n >> 18) & 0x3F])
    buf.write_char(b64url_alphabet[(n >> 12) & 0x3F])
    buf.write_char(b64url_alphabet[(n >> 6) & 0x3F])
    buf.write_char(b64url_alphabet[n & 0x3F])
    i += 3
  }
  let rem = len - i
  if rem == 1 {
    let b0 = data[i].to_int()
    buf.write_char(b64url_alphabet[(b0 >> 2) & 0x3F])
    buf.write_char(b64url_alphabet[(b0 << 4) & 0x3F])
  } else if rem == 2 {
    let b0 = data[i].to_int()
    let b1 = data[i + 1].to_int()
    let n = (b0 << 8) | b1
    buf.write_char(b64url_alphabet[(n >> 10) & 0x3F])
    buf.write_char(b64url_alphabet[(n >> 4) & 0x3F])
    buf.write_char(b64url_alphabet[(n << 2) & 0x3F])
  }
  buf.to_string()
}

///|
/// Computes the RFC 7636 PKCE `S256` code challenge:
/// `BASE64URL-ENCODE(SHA256(ASCII(code_verifier)))` without `=` padding.
pub fn pkce_s256_challenge(verifier : String) -> String {
  let digest = @crypto.sha256_bytes(@utf8.encode(verifier))
  base64url_encode(digest)
}

///|
#derive(Eq, Debug)
pub(all) struct PkcePair {
  verifier : String
  challenge : String
  challenge_method : String
}

///|
pub fn PkcePair::from_verifier(verifier : String) -> PkcePair {
  {
    verifier,
    challenge: pkce_s256_challenge(verifier),
    challenge_method: "S256",
  }
}

///|
pub fn PkcePair::from_entropy(entropy : Bytes) -> PkcePair {
  let verifier = base64url_encode(entropy)
  PkcePair::from_verifier(verifier)
}

///|
pub fn PkcePair::verify(self : PkcePair, expected_challenge : String) -> Bool {
  pkce_s256_challenge(self.verifier) == expected_challenge
}

///|
#derive(Eq, Debug)
pub(all) struct OAuthSessionSpec {
  auth_url : String
  callback_scheme : String
  ephemeral : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct AppleSignInRequest {
  scopes : Array[String]
  nonce : String?
}

///|
#derive(Eq, Debug)
pub(all) struct AppleSignInCredential {
  user_id : String
  email : String?
  full_name : String?
  identity_token : String
  authorization_code : String
}

///|
#derive(Eq, Debug)
pub(all) enum AppleCredentialState {
  Authorized
  Revoked
  NotFound
}

///|
#derive(Eq, Debug)
pub(all) struct PasskeyChallenge {
  rp_id : String
  challenge_b64url : String
  user_id : String?
  user_name : String?
}

///|
#derive(Eq, Debug)
pub(all) struct PasskeyAssertion {
  credential_id : String
  rp_id : String
  client_data_json : String
  authenticator_data : Bytes
  signature : Bytes
}

///|
pub(open) trait AuthDriver {
  fn is_supported(Self) -> Bool
  fn start_oauth_session(
    Self,
    OAuthSessionSpec,
    (Result[String, String]) -> Unit,
  ) -> Unit
  fn sign_in_with_apple(
    Self,
    AppleSignInRequest,
    (Result[AppleSignInCredential, String]) -> Unit,
  ) -> Unit
  fn apple_credential_state(Self, String, (AppleCredentialState) -> Unit) -> Unit
  fn create_passkey(
    Self,
    PasskeyChallenge,
    (Result[PasskeyAssertion, String]) -> Unit,
  ) -> Unit
  fn authenticate_passkey(
    Self,
    PasskeyChallenge,
    (Result[PasskeyAssertion, String]) -> Unit,
  ) -> Unit
  fn sign_in_with_google(Self, GoogleSignInRequest, (GoogleAuthResult) -> Unit) -> Unit = _
  fn sign_in_google_device_code(
    Self,
    GoogleSignInRequest,
    (DeviceCodePrompt) -> Unit,
    (GoogleAuthResult) -> Unit,
  ) -> Unit = _
  fn sign_out_google(Self) -> Result[Unit, String] = _
}

///|
pub struct MemoryAuthDriver {
  priv supported : Bool
  priv mut oauth_callback_override : String?
  priv oauth_sessions : Array[OAuthSessionSpec]
  priv apple_states : Map[String, AppleCredentialState]
  priv apple_user_id : String
  priv apple_email : String?
  priv apple_full_name : String?
  priv mut next_seq : Int32
  priv passkeys : Map[String, String]
  priv mut google_user_id : String
  priv mut google_email : String
  priv mut google_display_name : String?
  priv mut google_avatar_url : String?
  priv mut google_next_result_override : GoogleAuthResult?
  priv mut google_signed_in : Bool
  priv google_sign_in_requests : Array[GoogleSignInRequest]
  priv mut google_sign_out_count : Int32
}

///|
pub fn MemoryAuthDriver::new(
  supported~ : Bool = true,
  apple_user_id~ : String = "apple.mem.user.001",
  apple_email~ : String? = Some("user@example.com"),
  apple_full_name~ : String? = Some("Ada Lovelace"),
) -> MemoryAuthDriver {
  {
    supported,
    oauth_callback_override: None,
    oauth_sessions: [],
    apple_states: Map([]),
    apple_user_id,
    apple_email,
    apple_full_name,
    next_seq: 1,
    passkeys: Map([]),
    google_user_id: "google.mem.user.001",
    google_email: "google.user@example.com",
    google_display_name: Some("Ada Lovelace"),
    google_avatar_url: Some("https://lh3.googleusercontent.com/a/mem-avatar"),
    google_next_result_override: None,
    google_signed_in: false,
    google_sign_in_requests: [],
    google_sign_out_count: 0,
  }
}

///|
pub fn MemoryAuthDriver::set_oauth_callback(
  self : MemoryAuthDriver,
  callback_url : String?,
) -> Unit {
  self.oauth_callback_override = callback_url
}

///|
pub fn MemoryAuthDriver::set_apple_credential_state(
  self : MemoryAuthDriver,
  user_id : String,
  state : AppleCredentialState,
) -> Unit {
  self.apple_states.set(user_id, state)
}

///|
pub fn MemoryAuthDriver::oauth_session_count(self : MemoryAuthDriver) -> Int32 {
  self.oauth_sessions.length()
}

///|
pub fn MemoryAuthDriver::last_oauth_session(
  self : MemoryAuthDriver,
) -> OAuthSessionSpec? {
  let len = self.oauth_sessions.length()
  if len == 0 {
    None
  } else {
    Some(self.oauth_sessions[len - 1])
  }
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn start_oauth_session(
  self,
  spec,
  on_result,
) {
  if !self.supported {
    on_result(Err("auth unsupported"))
    return
  }
  if spec.auth_url == "" || spec.callback_scheme == "" {
    on_result(Err("invalid oauth session spec"))
    return
  }
  self.oauth_sessions.push(spec)
  let seq = self.next_seq
  self.next_seq += 1
  let callback = match self.oauth_callback_override {
    Some(url) => url
    None => "\{spec.callback_scheme}://callback?code=mem-oauth-code-\{seq}"
  }
  on_result(Ok(callback))
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn sign_in_with_apple(
  self,
  req,
  on_result,
) {
  if !self.supported {
    on_result(Err("auth unsupported"))
    return
  }
  let seq = self.next_seq
  self.next_seq += 1
  let has_email = req.scopes.contains("email")
  let has_name = req.scopes.contains("full_name") || req.scopes.contains("name")
  let nonce_suffix = match req.nonce {
    Some(n) => ".\{n}"
    None => ""
  }
  let cred : AppleSignInCredential = {
    user_id: self.apple_user_id,
    email: if has_email {
      self.apple_email
    } else {
      None
    },
    full_name: if has_name {
      self.apple_full_name
    } else {
      None
    },
    identity_token: "mem.apple.jwt.\{seq}\{nonce_suffix}",
    authorization_code: "mem-apple-code-\{seq}",
  }
  self.apple_states.set(self.apple_user_id, Authorized)
  on_result(Ok(cred))
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn apple_credential_state(
  self,
  user_id,
  on_result,
) {
  on_result(self.apple_states.get(user_id).unwrap_or(NotFound))
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn create_passkey(
  self,
  challenge,
  on_result,
) {
  if !self.supported {
    on_result(Err("auth unsupported"))
    return
  }
  if challenge.rp_id == "" || challenge.challenge_b64url == "" {
    on_result(Err("invalid passkey challenge"))
    return
  }
  let seq = self.next_seq
  self.next_seq += 1
  let cred_id = "mem-passkey-\{challenge.rp_id}-\{seq}"
  self.passkeys.set(challenge.rp_id, cred_id)
  let client_data_json = "{\"type\":\"webauthn.create\",\"challenge\":\"\{challenge.challenge_b64url}\",\"origin\":\"https://\{challenge.rp_id}\"}"
  let auth_data = @crypto.sha256_bytes(@utf8.encode(challenge.rp_id))
  let sig = @crypto.sha256_bytes(
    @utf8.encode("\{cred_id}:\{challenge.challenge_b64url}"),
  )
  on_result(
    Ok({
      credential_id: cred_id,
      rp_id: challenge.rp_id,
      client_data_json,
      authenticator_data: auth_data,
      signature: sig,
    }),
  )
}

///|
pub impl AuthDriver for MemoryAuthDriver with fn authenticate_passkey(
  self,
  challenge,
  on_result,
) {
  if !self.supported {
    on_result(Err("auth unsupported"))
    return
  }
  match self.passkeys.get(challenge.rp_id) {
    None =>
      on_result(Err("no passkey registered for rp_id: \{challenge.rp_id}"))
    Some(cred_id) => {
      let client_data_json = "{\"type\":\"webauthn.get\",\"challenge\":\"\{challenge.challenge_b64url}\",\"origin\":\"https://\{challenge.rp_id}\"}"
      let auth_data = @crypto.sha256_bytes(@utf8.encode(challenge.rp_id))
      let sig = @crypto.sha256_bytes(
        @utf8.encode("\{cred_id}:\{challenge.challenge_b64url}"),
      )
      on_result(
        Ok({
          credential_id: cred_id,
          rp_id: challenge.rp_id,
          client_data_json,
          authenticator_data: auth_data,
          signature: sig,
        }),
      )
    }
  }
}

///|
pub struct AuthHost {
  priv driver : &AuthDriver
}

///|
pub fn[D : AuthDriver] AuthHost::new(driver : D) -> AuthHost {
  { driver, }
}

///|
pub fn AuthHost::new_dyn(driver : &AuthDriver) -> AuthHost {
  { driver, }
}

///|
pub fn AuthHost::is_supported(self : AuthHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn AuthHost::start_oauth_session(
  self : AuthHost,
  spec : OAuthSessionSpec,
  on_result : (Result[String, String]) -> Unit,
) -> Unit {
  self.driver.start_oauth_session(spec, on_result)
}

///|
pub fn AuthHost::sign_in_with_apple(
  self : AuthHost,
  req : AppleSignInRequest,
  on_result : (Result[AppleSignInCredential, String]) -> Unit,
) -> Unit {
  self.driver.sign_in_with_apple(req, on_result)
}

///|
pub fn AuthHost::apple_credential_state(
  self : AuthHost,
  user_id : String,
  on_result : (AppleCredentialState) -> Unit,
) -> Unit {
  self.driver.apple_credential_state(user_id, on_result)
}

///|
pub fn AuthHost::create_passkey(
  self : AuthHost,
  challenge : PasskeyChallenge,
  on_result : (Result[PasskeyAssertion, String]) -> Unit,
) -> Unit {
  self.driver.create_passkey(challenge, on_result)
}

///|
pub fn AuthHost::authenticate_passkey(
  self : AuthHost,
  challenge : PasskeyChallenge,
  on_result : (Result[PasskeyAssertion, String]) -> Unit,
) -> Unit {
  self.driver.authenticate_passkey(challenge, on_result)
}
