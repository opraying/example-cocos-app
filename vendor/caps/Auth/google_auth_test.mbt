///|
struct LegacySixMethodAuthDriver {
  supported : Bool
}

///|
impl @auth.AuthDriver for LegacySixMethodAuthDriver with fn is_supported(self) {
  self.supported
}

///|
impl @auth.AuthDriver for LegacySixMethodAuthDriver with fn start_oauth_session(
  _self,
  _spec,
  on_result,
) {
  on_result(Ok("legacy://cb"))
}

///|
impl @auth.AuthDriver for LegacySixMethodAuthDriver with fn sign_in_with_apple(
  _self,
  _req,
  on_result,
) {
  on_result(Err("legacy apple stub"))
}

///|
impl @auth.AuthDriver for LegacySixMethodAuthDriver with fn apple_credential_state(
  _self,
  _uid,
  on_result,
) {
  on_result(@auth.AppleCredentialState::NotFound)
}

///|
impl @auth.AuthDriver for LegacySixMethodAuthDriver with fn create_passkey(
  _self,
  _challenge,
  on_result,
) {
  on_result(Err("legacy passkey stub"))
}

///|
impl @auth.AuthDriver for LegacySixMethodAuthDriver with fn authenticate_passkey(
  _self,
  _challenge,
  on_result,
) {
  on_result(Err("legacy passkey stub"))
}

///|
test "legacy AuthDriver compiles without Google methods and returns honest defaults" {
  let drv : LegacySixMethodAuthDriver = { supported: true, }
  let host = @auth.AuthHost::new(drv)
  assert_true(host.is_supported())

  let req = @auth.GoogleSignInRequest::new(
    @auth.GoogleAuthClients::new(
      ios_client_id=Some("ios-123.apps.googleusercontent.com"),
    ),
  )
  let mut sign_in_res : @auth.GoogleAuthResult? = None
  host.sign_in_with_google(req, fn(r) { sign_in_res = Some(r) })
  assert_true(sign_in_res is Some(@auth.GoogleAuthResult::Unavailable(_)))

  let mut prompt_called = false
  let mut device_res : @auth.GoogleAuthResult? = None
  host.sign_in_google_device_code(req, fn(_p) { prompt_called = true }, fn(r) {
    device_res = Some(r)
  })
  assert_false(prompt_called)
  assert_true(device_res is Some(@auth.GoogleAuthResult::Unavailable(_)))

  assert_true(host.sign_out_google() is Err(_))
}

///|
test "build_google_oauth_url encodes PKCE, scopes, redirect_uri, nonce, and hd" {
  let pkce = @auth.PkcePair::from_verifier(
    "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk",
  )
  let url = @auth.build_google_oauth_url(
    "12345-abc.apps.googleusercontent.com",
    "com.example.app:/oauth2redirect",
    ["openid", "email", "https://www.googleapis.com/auth/drive.readonly"],
    pkce,
    "state+1&2=3",
    nonce=Some("nonce-xyz"),
    hosted_domain=Some("example.com"),
  )
  assert_true(url.has_prefix("https://accounts.google.com/o/oauth2/v2/auth?"))
  assert_true(url.contains("client_id=12345-abc.apps.googleusercontent.com"))
  assert_true(url.contains("redirect_uri=com.example.app%3A%2Foauth2redirect"))
  assert_true(url.contains("response_type=code"))
  assert_true(
    url.contains(
      "scope=openid%20email%20https%3A%2F%2Fwww.googleapis.com%2Fauth%2Fdrive.readonly",
    ),
  )
  assert_true(
    url.contains("code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"),
  )
  assert_true(url.contains("code_challenge_method=S256"))
  assert_true(url.contains("state=state%2B1%262%3D3"))
  assert_true(url.contains("&nonce=nonce-xyz"))
  assert_true(url.contains("&hd=example.com"))

  // Empty scopes default to openid email profile; omitted nonce/hd excluded
  let minimal = @auth.build_google_oauth_url(
    "desktop-client",
    "http://127.0.0.1:8080/cb",
    [],
    pkce,
    "st-0",
  )
  assert_true(minimal.contains("scope=openid%20email%20profile"))
  assert_false(minimal.contains("&nonce="))
  assert_false(minimal.contains("&hd="))
}

///|
test "MemoryAuthDriver and AuthHost Google Sign-In, device code, and sign-out" {
  let drv = @auth.MemoryAuthDriver::new()
  drv.set_google_profile(
    "google.uid.99",
    "grace@example.com",
    display_name=Some("Grace Hopper"),
    avatar_url=Some("https://example.com/grace.png"),
  )
  let host = @auth.AuthHost::new(drv)
  assert_false(drv.is_google_signed_in())

  // Missing client IDs -> Failed
  let empty_req = @auth.GoogleSignInRequest::new(@auth.GoogleAuthClients::new())
  let mut empty_res : @auth.GoogleAuthResult? = None
  host.sign_in_with_google(empty_req, fn(r) { empty_res = Some(r) })
  assert_true(empty_res is Some(@auth.GoogleAuthResult::Failed(_)))
  assert_eq(drv.google_sign_in_count(), 0)

  // Successful Google Sign-In
  let req = @auth.GoogleSignInRequest::new(
    @auth.GoogleAuthClients::new(
      ios_client_id=Some("ios-cid"),
      android_client_id=Some("android-cid"),
      web_client_id=Some("web-cid"),
      desktop_client_id=Some("desktop-cid"),
    ),
    nonce=Some("n-42"),
    hosted_domain=Some("example.com"),
  )
  let mut got_cred : @auth.GoogleUserCredential? = None
  host.sign_in_with_google(req, fn(r) {
    match r {
      @auth.GoogleAuthResult::SignedIn(c) => got_cred = Some(c)
      _ => ()
    }
  })
  match got_cred {
    Some(c) => {
      assert_eq(c.user_id, "google.uid.99")
      assert_eq(c.email, "grace@example.com")
      assert_eq(c.display_name, Some("Grace Hopper"))
      assert_eq(c.avatar_url, Some("https://example.com/grace.png"))
      assert_true(c.id_token.contains("n-42"))
      assert_true(c.access_token is Some(_))
      assert_true(c.server_auth_code is Some(_))
    }
    None => fail("expected GoogleUserCredential")
  }
  assert_true(drv.is_google_signed_in())
  assert_eq(drv.google_sign_in_count(), 1)
  assert_eq(drv.last_google_sign_in_request(), Some(req))

  // Sign out
  assert_eq(host.sign_out_google(), Ok(()))
  assert_false(drv.is_google_signed_in())
  assert_eq(drv.google_sign_out_count(), 1)

  // Device code flow
  let mut got_prompt : @auth.DeviceCodePrompt? = None
  let mut device_res : @auth.GoogleAuthResult? = None
  host.sign_in_google_device_code(req, fn(p) { got_prompt = Some(p) }, fn(r) {
    device_res = Some(r)
  })
  match got_prompt {
    Some(p) => {
      assert_true(p.user_code.has_prefix("CAPS-MEM-"))
      assert_eq(p.verification_uri, "https://www.google.com/device")
      assert_eq(p.expires_in_sec, 1800)
      assert_eq(p.interval_sec, 5)
    }
    None => fail("expected DeviceCodePrompt")
  }
  assert_true(device_res is Some(@auth.GoogleAuthResult::SignedIn(_)))
  assert_true(drv.is_google_signed_in())

  // Result override (Cancelled)
  drv.set_google_result_override(Some(@auth.GoogleAuthResult::Cancelled))
  let mut cancelled_res : @auth.GoogleAuthResult? = None
  host.sign_in_with_google(req, fn(r) { cancelled_res = Some(r) })
  assert_eq(cancelled_res, Some(@auth.GoogleAuthResult::Cancelled))

  // Unsupported driver returns Unavailable / Err honestly
  let unsupported = @auth.AuthHost::new(
    @auth.MemoryAuthDriver::new(supported=false),
  )
  let mut unsup_res : @auth.GoogleAuthResult? = None
  unsupported.sign_in_with_google(req, fn(r) { unsup_res = Some(r) })
  assert_true(unsup_res is Some(@auth.GoogleAuthResult::Unavailable(_)))
  assert_true(unsupported.sign_out_google() is Err(_))
}

///|
test "AuthHost::dispatch_op handles Google Sign-In, device code, OAuth URL, and errors" {
  let drv = @auth.MemoryAuthDriver::new()
  let host = @auth.AuthHost::new(drv)

  let sup = host.dispatch_op("isSupported", "{}")
  assert_true(sup.contains("\"ok\":true"))
  assert_true(sup.contains("\"supported\":true"))

  let sign_in = host.dispatch_op(
    "signInWithGoogle", "{\"clients\":{\"webClientId\":\"web-123\"},\"scopes\":[\"openid\",\"email\"],\"nonce\":\"abc\"}",
  )
  assert_true(sign_in.contains("\"ok\":true"))
  assert_true(sign_in.contains("\"status\":\"signed_in\""))
  assert_true(sign_in.contains("google.mem.user.001"))

  let dev_code = host.dispatch_op(
    "sign_in_google_device_code", "{\"desktop_client_id\":\"desk-999\"}",
  )
  assert_true(dev_code.contains("\"ok\":true"))
  assert_true(dev_code.contains("https://www.google.com/device"))
  assert_true(dev_code.contains("CAPS-MEM-"))

  let sign_out = host.dispatch_op("signOutGoogle", "{}")
  assert_true(sign_out.contains("\"ok\":true"))
  assert_false(drv.is_google_signed_in())

  let oauth_url = host.dispatch_op(
    "buildGoogleOAuthUrl", "{\"clientId\":\"cid-1\",\"redirectUri\":\"app://cb\",\"codeVerifier\":\"dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk\",\"state\":\"s1\",\"hostedDomain\":\"example.com\"}",
  )
  assert_true(oauth_url.contains("\"ok\":true"))
  assert_true(oauth_url.contains("accounts.google.com"))
  assert_true(oauth_url.contains("E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"))

  let bad = host.dispatch_op("unknown_auth_op", "{}")
  assert_true(bad.contains("\"ok\":false"))
  assert_true(bad.contains("unknown auth op"))
}
