///|
/// Unit tests for OTA anti-brick boot guard and monotonic anti-replay (`native+js`).

///|
test "OtaBootMeta JSON round-trip preserves all fields including large UInt64" {
  let meta = @updater.OtaBootMeta::new(
    active_version="1.2.0",
    active_counter=42UL,
    pending_version=Some("1.3.0"),
    pending_counter=Some(18446744073709551615UL),
    previous_version=Some("1.1.0"),
    previous_counter=Some(41UL),
    unconfirmed_attempts=1,
    max_attempts=3,
    bundle_path="/data/app/app-ota/current.jsbundle",
    last_rollback_reason=Some("previous attempt timed out"),
  )
  let encoded = meta.to_json_string()
  let decoded = @updater.OtaBootMeta::from_json_string(encoded)
  assert_eq(decoded, meta)
}

///|
test "validate_ota_monotonic strictly rejects downgrades and replays" {
  assert_true(@updater.validate_ota_monotonic(0UL, 1UL))
  assert_true(@updater.validate_ota_monotonic(10UL, 11UL))
  assert_true(@updater.validate_ota_monotonic(100UL, 18446744073709551615UL))
  // Replay (equal counter) rejected
  assert_false(@updater.validate_ota_monotonic(0UL, 0UL))
  assert_false(@updater.validate_ota_monotonic(7UL, 7UL))
  // Downgrade (lower counter) rejected
  assert_false(@updater.validate_ota_monotonic(7UL, 6UL))
  assert_false(@updater.validate_ota_monotonic(18446744073709551615UL, 1UL))
}

///|
test "begin_ota_boot empty metadata uses bundled" {
  let (decision, updated_json) = @updater.begin_ota_boot(
    "", "/data/ota/current.jsbundle",
  )
  assert_eq(decision, @updater.OtaBootDecision::UseBundled)
  let meta = @updater.OtaBootMeta::from_json_string(updated_json)
  assert_eq(meta.active_version, "")
  assert_eq(meta.pending_version, None)
  assert_eq(meta.unconfirmed_attempts, 0)
  assert_eq(meta.max_attempts, 2)
}

///|
test "begin_ota_boot normal pending boot and healthy promotion" {
  let path = "/data/ota/current.jsbundle"
  let staged_res = @updater.stage_ota_boot("", "2.0.0", 1UL, path)
  let staged_json = match staged_res {
    Ok(s) => s
    Err(e) => fail("expected stage_ota_boot Ok, got Err: \{e}")
  }

  // Launch 1: pending OTA loaded, unconfirmed_attempts incremented to 1.
  let (d1, m1_json) = @updater.begin_ota_boot(staged_json, path)
  assert_eq(d1, @updater.OtaBootDecision::LoadOta(path))
  let m1 = @updater.OtaBootMeta::from_json_string(m1_json)
  assert_eq(m1.unconfirmed_attempts, 1)
  assert_eq(m1.pending_version, Some("2.0.0"))
  assert_eq(m1.active_version, "")

  // Guest renders healthy frames -> promote pending to confirmed active.
  let healthy_json = @updater.mark_ota_boot_healthy(m1_json)
  let m_healthy = @updater.OtaBootMeta::from_json_string(healthy_json)
  assert_eq(m_healthy.active_version, "2.0.0")
  assert_eq(m_healthy.active_counter, 1UL)
  assert_eq(m_healthy.pending_version, None)
  assert_eq(m_healthy.pending_counter, None)
  assert_eq(m_healthy.unconfirmed_attempts, 0)
  assert_eq(m_healthy.last_rollback_reason, None)

  // Subsequent launch of confirmed active OTA loads it with 0 unconfirmed attempts.
  let (d2, m2_json) = @updater.begin_ota_boot(healthy_json, path)
  assert_eq(d2, @updater.OtaBootDecision::LoadOta(path))
  let m2 = @updater.OtaBootMeta::from_json_string(m2_json)
  assert_eq(m2.unconfirmed_attempts, 0)
  assert_eq(m2.active_version, "2.0.0")

  // Stage a second update (v2.1.0, counter 2) and confirm promotion records previous_*.
  let staged2 = match @updater.stage_ota_boot(m2_json, "2.1.0", 2UL, path) {
    Ok(s) => s
    Err(e) => fail("expected second stage Ok, got Err: \{e}")
  }
  let (d3, m3_json) = @updater.begin_ota_boot(staged2, path)
  assert_eq(d3, @updater.OtaBootDecision::LoadOta(path))
  let healthy2 = @updater.mark_ota_boot_healthy(m3_json)
  let m_h2 = @updater.OtaBootMeta::from_json_string(healthy2)
  assert_eq(m_h2.active_version, "2.1.0")
  assert_eq(m_h2.active_counter, 2UL)
  assert_eq(m_h2.previous_version, Some("2.0.0"))
  assert_eq(m_h2.previous_counter, Some(1UL))
}

///|
test "begin_ota_boot crash-loop rollback after exceeding default 2 attempts" {
  let path = "/data/ota/current.jsbundle"
  let staged = match @updater.stage_ota_boot("", "3.0.0-bad", 5UL, path) {
    Ok(s) => s
    Err(e) => fail("stage failed: \{e}")
  }

  // Attempt 1 crashes before mark_ota_boot_healthy.
  let (d1, j1) = @updater.begin_ota_boot(staged, path)
  assert_eq(d1, @updater.OtaBootDecision::LoadOta(path))
  assert_eq(@updater.OtaBootMeta::from_json_string(j1).unconfirmed_attempts, 1)

  // Attempt 2 crashes before mark_ota_boot_healthy.
  let (d2, j2) = @updater.begin_ota_boot(j1, path)
  assert_eq(d2, @updater.OtaBootDecision::LoadOta(path))
  assert_eq(@updater.OtaBootMeta::from_json_string(j2).unconfirmed_attempts, 2)

  // Attempt 3 (> max_attempts=2) triggers automatic rollback to bundled.
  let (d3, j3) = @updater.begin_ota_boot(j2, path)
  match d3 {
    @updater.OtaBootDecision::RollbackToBundled(reason) =>
      assert_true(reason.contains("3.0.0-bad"))
    _ => fail("expected RollbackToBundled")
  }
  let m3 = @updater.OtaBootMeta::from_json_string(j3)
  assert_eq(m3.pending_version, None)
  assert_eq(m3.pending_counter, None)
  assert_eq(m3.unconfirmed_attempts, 0)
  assert_eq(m3.bundle_path, "")
  assert_eq(m3.previous_version, Some("3.0.0-bad"))
  assert_true(m3.last_rollback_reason is Some(_))

  // Launch 4 after rollback cleanly uses bundled.
  let (d4, _) = @updater.begin_ota_boot(j3, path)
  assert_eq(d4, @updater.OtaBootDecision::UseBundled)
}

///|
test "monotonic anti-replay rejects staging and booting replayed or downgraded OTA" {
  let path = "/data/ota/current.jsbundle"
  let active = @updater.OtaBootMeta::new(
    active_version="2.0.0",
    active_counter=10UL,
    bundle_path=path,
  ).to_json_string()

  // Replay (counter == 10) rejected by stage_ota_boot.
  assert_true(@updater.stage_ota_boot(active, "2.0.0", 10UL, path) is Err(_))
  // Downgrade (counter == 9) rejected by stage_ota_boot.
  assert_true(@updater.stage_ota_boot(active, "1.9.0", 9UL, path) is Err(_))

  // Tampered metadata with pending_counter <= active_counter is also rejected by begin_ota_boot.
  let tampered = @updater.OtaBootMeta::new(
    active_version="2.0.0",
    active_counter=10UL,
    pending_version=Some("1.9.0"),
    pending_counter=Some(9UL),
    bundle_path=path,
  ).to_json_string()
  let (decision, reset_json) = @updater.begin_ota_boot(tampered, path)
  match decision {
    @updater.OtaBootDecision::RollbackToBundled(reason) =>
      assert_true(reason.contains("monotonic"))
    _ => fail("expected monotonic RollbackToBundled")
  }
  let reset_meta = @updater.OtaBootMeta::from_json_string(reset_json)
  assert_eq(reset_meta.pending_version, None)
  assert_eq(reset_meta.active_counter, 10UL)
}

///|
test "corrupt JSON resilience on begin_ota_boot and mark_ota_boot_healthy" {
  let path = "/data/ota/current.jsbundle"
  for
    bad in [
      "{not valid json", "[]", "\"string\"", "12345", "{\"active_counter\": -5}",
    ] {
    let (decision, healed_json) = @updater.begin_ota_boot(bad, path)
    match decision {
      @updater.OtaBootDecision::RollbackToBundled(reason) =>
        assert_true(reason.contains("corrupt"))
      _ => fail("expected RollbackToBundled for '\{bad}'")
    }
    // Healed JSON is valid and subsequent boot uses bundled cleanly.
    let healed = @updater.OtaBootMeta::from_json_string(healed_json)
    assert_eq(healed.pending_version, None)
    assert_eq(healed.unconfirmed_attempts, 0)
    let (next_decision, _) = @updater.begin_ota_boot(healed_json, path)
    assert_eq(next_decision, @updater.OtaBootDecision::UseBundled)

    // mark_ota_boot_healthy also recovers cleanly from corrupt JSON.
    let healthy_healed = @updater.mark_ota_boot_healthy(bad)
    let parsed_healthy = @updater.OtaBootMeta::from_json_string(healthy_healed)
    assert_eq(parsed_healthy.unconfirmed_attempts, 0)
  }
}
