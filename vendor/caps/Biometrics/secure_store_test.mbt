///|
test "BiometricsHost protected secret put, auth-gated get, delete, and policies" {
  let drv = @biometrics.MemoryBiometricsDriver::new(
    status=@biometrics.BiometricStatus::Available(
      @biometrics.BiometricKind::TouchId,
    ),
  )
  let host = @biometrics.BiometricsHost::new(drv)

  assert_eq(
    host.put_protected_secret(
      "api_token",
      "secret-xyz",
      policy=@biometrics.BiometricSecretPolicy::BiometryCurrentSet,
    ),
    Ok(()),
  )
  assert_eq(drv.protected_secret_count(), 1)
  assert_eq(drv.has_protected_secret("api_token"), true)

  // Reading a missing secret returns NotFound without prompting
  assert_eq(
    host.get_protected_secret("missing", "Read missing"),
    @biometrics.ProtectedSecretResult::NotFound,
  )
  assert_eq(drv.prompt_count(), 0)

  // Reading an existing secret triggers biometric auth check
  assert_eq(
    host.get_protected_secret("api_token", "Unlock API token"),
    @biometrics.ProtectedSecretResult::Value("secret-xyz"),
  )
  assert_eq(drv.prompt_count(), 1)

  // Cancelled auth blocks secret reveal
  drv.set_next_result(@biometrics.BiometricAuthResult::Cancelled)
  assert_eq(
    host.get_protected_secret("api_token", "Unlock API token"),
    @biometrics.ProtectedSecretResult::AuthCancelled,
  )
  assert_eq(drv.prompt_count(), 2)

  // Failed auth returns AuthFailed
  drv.set_next_result(@biometrics.BiometricAuthResult::Failed("lockout"))
  assert_eq(
    host.get_protected_secret("api_token", "Unlock API token"),
    @biometrics.ProtectedSecretResult::AuthFailed("lockout"),
  )

  // Unavailable hardware returns Unavailable
  drv.set_status(@biometrics.BiometricStatus::Unavailable("no enclave"))
  assert_eq(
    host.get_protected_secret("api_token", "Unlock API token"),
    @biometrics.ProtectedSecretResult::Unavailable("no enclave"),
  )

  // DevicePasscodeOrBiometry still works when NotEnrolled
  drv.set_status(@biometrics.BiometricStatus::NotEnrolled)
  drv.set_next_result(@biometrics.BiometricAuthResult::Authenticated)
  assert_true(
    host.put_protected_secret(
      "bio_only",
      "nope",
      policy=@biometrics.BiometricSecretPolicy::BiometryAny,
    )
    is Err(_),
  )
  assert_eq(
    host.put_protected_secret(
      "passcode_ok",
      "fallback-secret",
      policy=@biometrics.BiometricSecretPolicy::DevicePasscodeOrBiometry,
    ),
    Ok(()),
  )
  assert_eq(
    host.get_protected_secret("passcode_ok", "Enter passcode"),
    @biometrics.ProtectedSecretResult::Value("fallback-secret"),
  )

  // Delete secret
  assert_eq(host.delete_protected_secret("api_token"), true)
  assert_eq(host.delete_protected_secret("api_token"), false)
  assert_eq(
    host.get_protected_secret("api_token", "Should be gone"),
    @biometrics.ProtectedSecretResult::NotFound,
  )
}

///|
struct LegacyBiometricDriver {}

///|
impl @biometrics.BiometricDriver for LegacyBiometricDriver with fn availability(
  _self,
) {
  @biometrics.BiometricStatus::Available(@biometrics.BiometricKind::FaceId)
}

///|
impl @biometrics.BiometricDriver for LegacyBiometricDriver with fn authenticate(
  _self,
  _reason,
) {
  @biometrics.BiometricAuthResult::Authenticated
}

///|
test "Legacy BiometricDriver without secure-store overrides still compiles and falls back" {
  let host = @biometrics.BiometricsHost::new(LegacyBiometricDriver::{ })
  assert_eq(
    host.availability(),
    @biometrics.BiometricStatus::Available(@biometrics.BiometricKind::FaceId),
  )
  assert_eq(
    host.authenticate("Verify identity"),
    @biometrics.BiometricAuthResult::Authenticated,
  )
  assert_true(host.put_protected_secret("k", "v") is Err(_))
  assert_true(
    host.get_protected_secret("k", "Read k")
    is @biometrics.ProtectedSecretResult::Unavailable(_),
  )
  assert_eq(host.delete_protected_secret("k"), false)
}

///|
test "BiometricsHost::dispatch_op handles auth and protected secret ops" {
  let drv = @biometrics.MemoryBiometricsDriver::new(
    status=@biometrics.BiometricStatus::Available(
      @biometrics.BiometricKind::Fingerprint,
    ),
  )
  let host = @biometrics.BiometricsHost::new(drv)

  let avail = host.dispatch_op("availability", "{}")
  assert_true(avail.contains("\"ok\":true"))
  assert_true(avail.contains("\"kind\":\"fingerprint\""))

  let put_res = host.dispatch_op(
    "put_protected_secret", "{\"key\":\"vault_key\",\"value\":\"top-secret-42\",\"policy\":\"biometry_any\"}",
  )
  assert_true(put_res.contains("\"ok\":true"))
  assert_true(put_res.contains("\"policy\":\"biometry_any\""))

  let get_res = host.dispatch_op(
    "getProtectedSecret", "{\"key\":\"vault_key\",\"reason\":\"Open vault\"}",
  )
  assert_true(get_res.contains("\"status\":\"value\""))
  assert_true(get_res.contains("\"value\":\"top-secret-42\""))

  let del_res = host.dispatch_op(
    "delete_protected_secret", "{\"key\":\"vault_key\"}",
  )
  assert_true(del_res.contains("\"deleted\":true"))

  let bad = host.dispatch_op("unknown_op", "{}")
  assert_true(bad.contains("\"ok\":false"))
}
