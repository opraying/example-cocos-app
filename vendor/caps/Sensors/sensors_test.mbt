///|
test "SensorHost lifecycle, all 8 sensor kinds, batching, permissions, and errors" {
  let noop_host = @sensors.SensorHost::new(@sensors.NoopSensorDriver::new())
  for k in @sensors.all_sensor_kinds() {
    assert_false(noop_host.is_supported(k))
    assert_eq(noop_host.request_permission(k), @sensors.Unavailable)
  }
  let noop_err = try {
    noop_host.start(@sensors.Accelerometer)
    false
  } catch {
    @sensors.Unsupported(@sensors.Accelerometer) => true
    _ => false
  }
  assert_true(noop_err)

  let sim = @sensors.MemorySensorDriver::new(enable_all=true)
  sim.configure({
    kind: @sensors.Barometer,
    supported: true,
    permission: @sensors.NotDetermined,
    min_delay_ms: 100,
    max_rate_hz: 20.0,
    vendor: "sim-baro",
  })
  let host = @sensors.SensorHost::new(sim)

  // Permission workflow
  assert_eq(
    host.availability(@sensors.Barometer).permission,
    @sensors.NotDetermined,
  )
  let denied_start = try {
    host.start(
      @sensors.Barometer,
      config=@sensors.SamplingConfig::new(rate_hz=10.0),
    )
    false
  } catch {
    @sensors.PermissionDenied(@sensors.Barometer) => true
    _ => false
  }
  assert_true(denied_start)
  assert_eq(host.request_permission(@sensors.Barometer), @sensors.Granted)

  // Invalid sampling rate (> max_rate_hz or <= 0)
  let bad_cfg = try {
    host.start(
      @sensors.Barometer,
      config=@sensors.SamplingConfig::new(rate_hz=0.0),
    )
    false
  } catch {
    @sensors.InvalidConfig(_) => true
    _ => false
  }
  assert_true(bad_cfg)

  let too_fast = try {
    host.start(
      @sensors.Barometer,
      config=@sensors.SamplingConfig::new(rate_hz=50.0),
    )
    false
  } catch {
    @sensors.InvalidConfig(_) => true
    _ => false
  }
  assert_true(too_fast)

  // Batching + subscriptions across all 8 sensor kinds
  let received : Array[@sensors.SensorSample] = []
  let sub_id = host.subscribe(@sensors.Accelerometer, fn(batch) {
    for s in batch {
      received.push(s)
    }
  })

  host.start(
    @sensors.Accelerometer,
    config=@sensors.SamplingConfig::new(
      rate_hz=100.0,
      max_batch_delay_ms=20,
      batch_size=2,
    ),
  )
  sim.push_sample(
    @sensors.default_simulated_sample(@sensors.Accelerometer, timestamp_ms=10L),
  )
  sim.push_sample(
    @sensors.default_simulated_sample(@sensors.Accelerometer, timestamp_ms=20L),
  )
  sim.push_sample(
    @sensors.default_simulated_sample(@sensors.Accelerometer, timestamp_ms=30L),
  )

  let b1 = host.poll_kind(@sensors.Accelerometer)
  assert_eq(b1.length(), 2)
  assert_eq(received.length(), 2)
  let b2 = host.poll_kind(@sensors.Accelerometer)
  assert_eq(b2.length(), 1)
  assert_true(host.latest(@sensors.Accelerometer) is Some(_))
  assert_true(host.unsubscribe(sub_id))

  // Remaining kinds start/poll cleanly
  for
    k in [
      @sensors.Gyroscope,
      @sensors.Magnetometer,
      @sensors.Barometer,
      @sensors.AmbientLight,
      @sensors.Orientation,
      @sensors.Proximity,
      @sensors.Pedometer,
    ] {
    host.start(k, config=@sensors.SamplingConfig::new(rate_hz=10.0))
    sim.push_sample(@sensors.default_simulated_sample(k, timestamp_ms=50L))
  }
  let all = host.poll_all()
  assert_eq(all.length(), 7)
  assert_true(all[0].to_json().stringify().contains("timestampMs"))

  // Duplicate start raises AlreadyActive
  let dup = try {
    host.start(@sensors.Gyroscope)
    false
  } catch {
    @sensors.AlreadyActive(@sensors.Gyroscope) => true
    _ => false
  }
  assert_true(dup)

  assert_eq(host.stop_all(), 8)
  assert_eq(host.active_kinds().length(), 0)
  assert_eq(sim.active_count(), 0)
  assert_eq(
    @sensors.SensorKind::from_wire_name("compass"),
    Some(@sensors.Orientation),
  )
  assert_eq(
    @sensors.SensorKind::from_wire_name("step_count"),
    Some(@sensors.Pedometer),
  )
}
