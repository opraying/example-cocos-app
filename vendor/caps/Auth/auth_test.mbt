///|
test "RFC 7636 Appendix B PKCE S256 test vector and PkcePair" {
  // RFC 7636 Appendix B official test vector:
  let verifier = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"
  let expected = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"
  assert_eq(@auth.pkce_s256_challenge(verifier), expected)

  let pair = @auth.PkcePair::from_verifier(verifier)
  assert_eq(pair.verifier, verifier)
  assert_eq(pair.challenge, expected)
  assert_eq(pair.challenge_method, "S256")
  assert_true(pair.verify(expected))
  assert_false(pair.verify("wrong"))

  // Verify base64url handles 1-byte and 2-byte remainders without '=' padding
  assert_eq(@auth.base64url_encode(b"\xfb\xff"), "-_8")
  assert_eq(@auth.base64url_encode(b"\xfb"), "-w")

  let entropy_pair = @auth.PkcePair::from_entropy(
    b"\x01\x02\x03\x04\x05\x06\x07\x08\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f\x20",
  )
  assert_eq(entropy_pair.verifier.length(), 43)
  assert_true(entropy_pair.verify(entropy_pair.challenge))
}

///|
test "AuthHost OAuth session, Sign in with Apple, and credential state" {
  let drv = @auth.MemoryAuthDriver::new(
    apple_user_id="apple.uid.42",
    apple_email=Some("dev@app.app"),
    apple_full_name=Some("Grace Hopper"),
  )
  let host = @auth.AuthHost::new(drv)
  assert_true(host.is_supported())

  // OAuth session with PKCE challenge
  let pkce = @auth.PkcePair::from_verifier(
    "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk",
  )
  let spec : @auth.OAuthSessionSpec = {
    auth_url: "https://auth.example.com/authorize?code_challenge=\{pkce.challenge}",
    callback_scheme: "exampleapp",
    ephemeral: true,
  }
  let mut callback_url = ""
  host.start_oauth_session(spec, fn(res) {
    match res {
      Ok(url) => callback_url = url
      Err(_) => ()
    }
  })
  assert_true(callback_url.has_prefix("exampleapp://callback?code="))
  assert_eq(drv.oauth_session_count(), 1)
  assert_eq(drv.last_oauth_session(), Some(spec))

  // Apple credential state before sign-in -> NotFound
  let mut state = @auth.AppleCredentialState::Authorized
  host.apple_credential_state("apple.uid.42", fn(s) { state = s })
  assert_eq(state, @auth.AppleCredentialState::NotFound)

  // Sign in with Apple
  let mut got_cred : @auth.AppleSignInCredential? = None
  host.sign_in_with_apple(
    { scopes: ["email", "full_name"], nonce: Some("nonce-123"), },
    fn(res) {
      match res {
        Ok(c) => got_cred = Some(c)
        Err(_) => ()
      }
    },
  )
  match got_cred {
    Some(c) => {
      assert_eq(c.user_id, "apple.uid.42")
      assert_eq(c.email, Some("dev@app.app"))
      assert_eq(c.full_name, Some("Grace Hopper"))
      assert_true(c.identity_token.contains("nonce-123"))
    }
    None => fail("expected Apple credential")
  }

  host.apple_credential_state("apple.uid.42", fn(s) { state = s })
  assert_eq(state, @auth.AppleCredentialState::Authorized)

  drv.set_apple_credential_state(
    "apple.uid.42",
    @auth.AppleCredentialState::Revoked,
  )
  host.apple_credential_state("apple.uid.42", fn(s) { state = s })
  assert_eq(state, @auth.AppleCredentialState::Revoked)
}

///|
test "AuthHost Passkey creation, authentication, and error handling" {
  let drv = @auth.MemoryAuthDriver::new()
  let host = @auth.AuthHost::new(drv)

  // Authenticate before registering -> error
  let mut auth_err = ""
  host.authenticate_passkey(
    {
      rp_id: "example.com",
      challenge_b64url: "Y2hhbGxlbmdlLTE",
      user_id: None,
      user_name: None,
    },
    fn(res) {
      match res {
        Err(e) => auth_err = e
        Ok(_) => ()
      }
    },
  )
  assert_true(auth_err.contains("no passkey registered"))

  // Create passkey
  let mut created : @auth.PasskeyAssertion? = None
  host.create_passkey(
    {
      rp_id: "example.com",
      challenge_b64url: "Y2hhbGxlbmdlLTI",
      user_id: Some("uid-1"),
      user_name: Some("ada@example.com"),
    },
    fn(res) {
      match res {
        Ok(a) => created = Some(a)
        Err(_) => ()
      }
    },
  )
  let created_id = match created {
    Some(a) => {
      assert_eq(a.rp_id, "example.com")
      assert_true(a.client_data_json.contains("webauthn.create"))
      assert_eq(a.authenticator_data.length(), 32)
      assert_eq(a.signature.length(), 32)
      a.credential_id
    }
    None => fail("expected created passkey")
  }

  // Authenticate passkey matches created credential_id
  let mut asserted : @auth.PasskeyAssertion? = None
  host.authenticate_passkey(
    {
      rp_id: "example.com",
      challenge_b64url: "Y2hhbGxlbmdlLTM",
      user_id: None,
      user_name: None,
    },
    fn(res) {
      match res {
        Ok(a) => asserted = Some(a)
        Err(_) => ()
      }
    },
  )
  match asserted {
    Some(a) => {
      assert_eq(a.credential_id, created_id)
      assert_true(a.client_data_json.contains("webauthn.get"))
    }
    None => fail("expected passkey assertion")
  }
}
