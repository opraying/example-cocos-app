///|
struct MinimalHealthDriver {
  tag : Int32
}

///|
impl @health.HealthDriver for MinimalHealthDriver

///|
test "HealthHost permissions, sample storage, querying, and validation" {
  let drv = @health.MemoryHealthDriver::new(enforce_permissions=true)
  let host = @health.HealthHost::new(drv)
  assert_true(host.is_available())

  // Enforced permissions block writes and reads until granted
  let s_steps = @health.HealthSample::new(
    @health.Steps,
    4200.0,
    1000L,
    2000L,
    source_name=Some("Apple Watch"),
  )
  assert_eq(s_steps.unit, "count")
  assert_true(host.write_sample(s_steps) is Err(_))
  assert_true(host.query_samples(@health.Steps, 0L, 5000L) is Err(_))

  // Empty metric list is rejected
  assert_true(host.request_permissions([], @health.Read) is Err(_))

  // Denied permission flow
  drv.set_auto_grant_permissions(false)
  assert_eq(
    host.request_permissions([@health.Steps], @health.ReadWrite),
    Ok(false),
  )
  assert_false(drv.has_permission(@health.Steps, @health.Read))

  // Grant Read only for HeartRateBpm, ReadWrite for Steps
  drv.set_auto_grant_permissions(true)
  assert_eq(
    host.request_permissions([@health.Steps], @health.ReadWrite),
    Ok(true),
  )
  assert_eq(
    host.request_permissions([@health.HeartRateBpm], @health.Read),
    Ok(true),
  )
  assert_true(drv.has_permission(@health.Steps, @health.ReadWrite))
  assert_true(drv.has_permission(@health.HeartRateBpm, @health.Read))
  assert_false(drv.has_permission(@health.HeartRateBpm, @health.Write))

  // Write HeartRateBpm fails under Read-only grant
  assert_true(
    host.write_sample(
      @health.HealthSample::new(@health.HeartRateBpm, 72.0, 1000L, 1000L),
    )
    is Err(_),
  )

  // Write multiple Steps samples and verify validation & sorting
  let saved1 = match host.write_sample(s_steps) {
    Ok(s) => s
    Err(e) => fail("unexpected write_sample error: \{e}")
  }
  assert_true(saved1.id != "")
  let saved2 = match
    host.write_sample(
      @health.HealthSample::new(
        id="steps-early",
        @health.Steps,
        800.0,
        500L,
        900L,
      ),
    ) {
    Ok(s) => s
    Err(e) => fail("unexpected write_sample error: \{e}")
  }
  assert_eq(saved2.id, "steps-early")
  assert_eq(drv.sample_count(), 2)

  // Invalid values and inverted time windows are rejected
  assert_true(
    host.write_sample(
      @health.HealthSample::new(@health.Steps, 0.0 / 0.0, 100L, 200L),
    )
    is Err(_),
  )
  assert_true(
    host.write_sample(
      @health.HealthSample::new(@health.Steps, 1.0 / 0.0, 100L, 200L),
    )
    is Err(_),
  )
  assert_true(
    host.write_sample(
      @health.HealthSample::new(@health.Steps, 10.0, 300L, 200L),
    )
    is Err(_),
  )
  assert_true(host.query_samples(@health.Steps, 5000L, 1000L) is Err(_))

  // Query returns samples sorted by start_ms and filtered by window
  match host.query_samples(@health.Steps, 0L, 3000L) {
    Ok(samples) => {
      assert_eq(samples.length(), 2)
      assert_eq(samples[0].id, "steps-early")
      assert_eq(samples[1].id, saved1.id)
    }
    Err(e) => fail("unexpected query_samples error: \{e}")
  }
  match host.query_samples(@health.Steps, 1500L, 2500L) {
    Ok(samples) => {
      assert_eq(samples.length(), 1)
      assert_eq(samples[0].value, 4200.0)
    }
    Err(e) => fail("unexpected query_samples error: \{e}")
  }

  // Revoke permissions blocks subsequent read
  drv.revoke_permissions()
  assert_true(host.query_samples(@health.Steps, 0L, 3000L) is Err(_))
}

///|
test "HealthHost live step, motion activity, and barometer watch streams" {
  let drv = @health.MemoryHealthDriver::new()
  let host = @health.HealthHost::new(drv)

  let step_events : Array[@health.StepWindowSample] = []
  let activity_events : Array[@health.MotionActivityKind] = []
  let pressure_events : Array[@health.BarometerSample] = []

  let w_steps = match host.watch_steps(fn(s) { step_events.push(s) }) {
    Ok(id) => id
    Err(e) => fail("unexpected watch_steps error: \{e}")
  }
  let w_act = match host.watch_activity(fn(a) { activity_events.push(a) }) {
    Ok(id) => id
    Err(e) => fail("unexpected watch_activity error: \{e}")
  }
  let w_baro = match host.watch_pressure(fn(p) { pressure_events.push(p) }) {
    Ok(id) => id
    Err(e) => fail("unexpected watch_pressure error: \{e}")
  }
  assert_eq(drv.active_watch_count(), 3)

  let s1 = @health.StepWindowSample::new(
    1250L,
    distance_m=Some(912.5),
    floors_ascended=Some(3),
    10000L,
    16000L,
    gap=false,
  )
  let s2 = @health.StepWindowSample::new(1300L, 16000L, 22000L, gap=true)
  assert_eq(drv.emit_steps(s1), 1)
  assert_eq(drv.emit_steps(s2), 1)
  assert_eq(step_events.length(), 2)
  assert_eq(step_events[0], s1)
  assert_true(step_events[1].gap)
  assert_eq(drv.latest_steps(), Some(s2))

  let acts = [
    @health.Stationary,
    @health.Walking,
    @health.Running,
    @health.Automotive,
    @health.Cycling,
    @health.Unknown,
  ]
  for act in acts {
    assert_eq(drv.emit_activity(act), 1)
  }
  assert_eq(activity_events, acts)
  assert_eq(drv.latest_activity(), Some(@health.Unknown))

  let p1 = @health.BarometerSample::new(
    101325.0,
    relative_altitude_m=Some(12.4),
    30000L,
  )
  assert_eq(drv.emit_pressure(p1), 1)
  assert_eq(pressure_events, [p1])
  assert_eq(drv.latest_pressure(), Some(p1))

  // Stop watches selectively and verify deliveries cease
  assert_true(host.stop_watch(w_steps))
  assert_false(host.stop_watch(w_steps))
  assert_eq(drv.active_watch_count(), 2)
  assert_eq(drv.emit_steps(s1), 0)
  assert_eq(step_events.length(), 2)

  assert_true(host.stop_watch(w_act))
  assert_true(host.stop_watch(w_baro))
  assert_false(host.stop_watch(9999L))
  assert_eq(drv.active_watch_count(), 0)

  // Unavailable driver rejects watch registration
  drv.set_available(false)
  assert_false(host.is_available())
  assert_true(host.watch_steps(fn(_) { () }) is Err(_))
  assert_true(host.watch_activity(fn(_) { () }) is Err(_))
  assert_true(host.watch_pressure(fn(_) { () }) is Err(_))
}

///|
test "HealthDriver defaults, enum/JSON roundtrips, and HealthHost::dispatch_op" {
  let minimal : MinimalHealthDriver = { tag: 9, }
  let min_host = @health.HealthHost::new_dyn(minimal)
  assert_eq(minimal.tag, 9)
  assert_false(min_host.is_available())
  assert_true(
    min_host.request_permissions([@health.Steps], @health.Read) is Err(_),
  )
  assert_true(min_host.query_samples(@health.Steps, 0L, 100L) is Err(_))
  assert_true(
    min_host.write_sample(
      @health.HealthSample::new(@health.Steps, 10.0, 0L, 10L),
    )
    is Err(_),
  )
  assert_true(min_host.watch_steps(fn(_) { () }) is Err(_))
  assert_true(min_host.watch_activity(fn(_) { () }) is Err(_))
  assert_true(min_host.watch_pressure(fn(_) { () }) is Err(_))
  assert_false(min_host.stop_watch(1L))

  // All 9 HealthMetricKind wire names & default units roundtrip
  let all_metrics = [
    @health.Steps,
    @health.DistanceMeters,
    @health.ActiveCaloriesKcal,
    @health.HeartRateBpm,
    @health.SleepMinutes,
    @health.FloorsClimbed,
    @health.BodyMassKg,
    @health.BloodOxygenPct,
    @health.Workout,
  ]
  for k in all_metrics {
    assert_eq(@health.HealthMetricKind::from_wire_name(k.wire_name()), Some(k))
    assert_true(k.default_unit() != "")
  }
  for m in [@health.Read, @health.Write, @health.ReadWrite] {
    assert_eq(
      @health.HealthPermissionMode::from_wire_name(m.wire_name()),
      Some(m),
    )
  }
  for
    a in [
      @health.Stationary,
      @health.Walking,
      @health.Running,
      @health.Automotive,
      @health.Cycling,
      @health.Unknown,
    ] {
    assert_eq(
      @health.MotionActivityKind::from_wire_name(a.wire_name()),
      Some(a),
    )
  }

  // Struct JSON roundtrips
  let sample = @health.HealthSample::new(
    id="hr-1",
    @health.HeartRateBpm,
    68.5,
    1000L,
    1000L,
    source_name=Some("Sensor"),
  )
  assert_eq(@health.HealthSample::from_json(sample.to_json()), Ok(sample))

  let step_win = @health.StepWindowSample::new(
    555L,
    distance_m=Some(410.0),
    floors_ascended=Some(2),
    100L,
    200L,
    gap=true,
  )
  assert_eq(
    @health.StepWindowSample::from_json(step_win.to_json()),
    Ok(step_win),
  )

  let baro = @health.BarometerSample::new(
    100850.5,
    relative_altitude_m=Some(-4.2),
    300L,
  )
  assert_eq(@health.BarometerSample::from_json(baro.to_json()), Ok(baro))

  // dispatch_op end-to-end
  let drv = @health.MemoryHealthDriver::new(enforce_permissions=true)
  let host = @health.HealthHost::new(drv)

  let avail = host.dispatch_op("is_available", "")
  assert_true(avail.contains("\"available\":true"))

  let perm = host.dispatch_op(
    "request_permissions", "{\"kinds\":[\"blood_oxygen_pct\",\"body_mass_kg\"],\"mode\":\"read_write\"}",
  )
  assert_true(perm.contains("\"granted\":true"))

  let wr = host.dispatch_op(
    "writeSample", "{\"id\":\"spo2-1\",\"kind\":\"blood_oxygen_pct\",\"value\":98.5,\"start_ms\":1000,\"end_ms\":1000}",
  )
  assert_true(wr.contains("\"ok\":true"))
  assert_true(wr.contains("\"unit\":\"%\""))

  let qr = host.dispatch_op(
    "query_samples", "{\"kind\":\"blood_oxygen_pct\",\"start_ms\":500,\"end_ms\":1500}",
  )
  assert_true(qr.contains("\"spo2-1\""))

  let ws = host.dispatch_op("watch_steps", "{}")
  assert_true(ws.contains("\"watch_id\":1"))
  let wa = host.dispatch_op("watchActivity", "")
  assert_true(wa.contains("\"watch_id\":2"))
  let wp = host.dispatch_op("watch_pressure", "{}")
  assert_true(wp.contains("\"watch_id\":3"))
  assert_eq(drv.active_watch_count(), 3)

  let sw = host.dispatch_op("stop_watch", "{\"watch_id\":2}")
  assert_true(sw.contains("\"stopped\":true"))
  assert_eq(drv.active_watch_count(), 2)

  // Error paths
  assert_true(host.dispatch_op("nope", "{}").contains("\"ok\":false"))
  assert_true(
    host
    .dispatch_op(
      "query_samples", "{\"kind\":\"bad\",\"start_ms\":0,\"end_ms\":1}",
    )
    .contains("\"ok\":false"),
  )
  assert_true(
    host.dispatch_op("request_permissions", "{bad").contains("\"ok\":false"),
  )
  assert_true(host.dispatch_op("stop_watch", "{}").contains("\"ok\":false"))
}
