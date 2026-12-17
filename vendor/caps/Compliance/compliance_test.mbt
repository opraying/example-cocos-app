///|
struct MinimalComplianceDriver {
  tag : Int32
}

///|
impl @compliance.ComplianceDriver for MinimalComplianceDriver

///|
test "ComplianceHost attestation, ATT transitions, and age signals" {
  let drv = @compliance.MemoryComplianceDriver::new(
    provider="apple-app-attest",
    key_id="key-abc",
    tracking_status=@compliance.TrackingAuthStatus::NotDetermined,
    prompt_result=@compliance.TrackingAuthStatus::Authorized,
    age_signal=@compliance.AgeSignalBracket::Age16To17,
    clock_ms=1710000000123L,
  )
  let host = @compliance.ComplianceHost::new(drv)

  // Empty nonce is rejected before calling driver
  assert_true(host.attest_device("") is Err(_))
  assert_true(host.attest_device("   ") is Err(_))
  assert_eq(drv.attestation_count(), 0)

  // Valid nonce produces deterministic AttestationToken
  match host.attest_device("nonce-xyz-99") {
    Ok(tok) => {
      assert_eq(tok.provider, "apple-app-attest")
      assert_eq(tok.key_id, "key-abc")
      assert_eq(tok.nonce, "nonce-xyz-99")
      assert_eq(tok.issued_at_ms, 1710000000123L)
      assert_true(tok.token_b64.contains("nonce-xyz-99"))
    }
    Err(e) => fail("unexpected attestation error: \{e}")
  }
  assert_eq(drv.attestation_count(), 1)

  // ATT transitions only once from NotDetermined
  assert_eq(
    host.tracking_status(),
    @compliance.TrackingAuthStatus::NotDetermined,
  )
  assert_false(host.is_tracking_authorized())
  assert_eq(
    host.request_tracking_auth(),
    @compliance.TrackingAuthStatus::Authorized,
  )
  assert_true(host.is_tracking_authorized())
  assert_eq(drv.tracking_prompt_count(), 1)

  // Subsequent prompt when already determined does not re-prompt or overwrite
  drv.set_prompt_result(@compliance.TrackingAuthStatus::Denied)
  assert_eq(
    host.request_tracking_auth(),
    @compliance.TrackingAuthStatus::Authorized,
  )
  assert_eq(drv.tracking_prompt_count(), 1)

  // Age signals cover all brackets and simulated errors
  assert_eq(
    host.request_age_signal(),
    Ok(@compliance.AgeSignalBracket::Age16To17),
  )
  drv.set_age_signal(@compliance.AgeSignalBracket::SupervisedAccount)
  assert_eq(
    host.request_age_signal(),
    Ok(@compliance.AgeSignalBracket::SupervisedAccount),
  )
  drv.set_age_signal_error(Some("region unsupported"))
  assert_eq(host.request_age_signal(), Err("region unsupported"))
  drv.set_age_signal_error(None)

  // Availability toggle and attestation error injection
  drv.set_attestation_error(Some("rate limited"))
  assert_eq(host.attest_device("n2"), Err("rate limited"))
  drv.set_attestation_error(None)
  drv.set_available(false)
  assert_true(host.attest_device("n3") is Err(_))
  assert_true(host.request_age_signal() is Err(_))
}

///|
test "ComplianceDriver default trait implementations and JSON op dispatch" {
  let minimal : MinimalComplianceDriver = { tag: 1, }
  let min_host = @compliance.ComplianceHost::new_dyn(minimal)
  assert_eq(minimal.tag, 1)
  assert_true(min_host.attest_device("nonce-1") is Err(_))
  assert_eq(
    min_host.tracking_status(),
    @compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    min_host.request_tracking_auth(),
    @compliance.TrackingAuthStatus::NotApplicable,
  )
  assert_eq(
    min_host.request_age_signal(),
    Ok(@compliance.AgeSignalBracket::Unknown),
  )

  let drv = @compliance.MemoryComplianceDriver::new(
    age_signal=@compliance.AgeSignalBracket::Under13,
  )
  let host = @compliance.ComplianceHost::new(drv)
  let att_res = host.dispatch_op(
    "{\"op\":\"attestDevice\",\"nonce\":\"abc123\"}",
  )
  assert_true(att_res.contains("\"ok\":true"))
  assert_true(att_res.contains("\"nonce\":\"abc123\""))

  let st_res = host.dispatch_op("{\"op\":\"trackingStatus\"}")
  assert_true(st_res.contains("\"not_determined\""))

  let req_res = host.dispatch_op("{\"op\":\"requestTrackingAuth\"}")
  assert_true(req_res.contains("\"authorized\""))

  let age_res = host.dispatch_op("{\"op\":\"requestAgeSignal\"}")
  assert_true(age_res.contains("\"under_13\""))

  let bad_res = host.dispatch_op("{\"op\":\"doesNotExist\"}")
  assert_true(bad_res.contains("\"ok\":false"))
}
