///|
test "PowerHost battery, thermal, and idle queries" {
  let drv = @power.MemoryPowerDriver::new(
    battery=@power.BatteryState::new(
      level=0.72,
      charging=false,
      low_power_mode=false,
    ),
    thermal=@power.ThermalState::Nominal,
    idle_seconds=12.5,
  )
  let host = @power.PowerHost::new(drv)
  assert_eq(host.battery(), {
    level: 0.72,
    charging: false,
    low_power_mode: false,
  })
  assert_false(host.is_low_power())
  assert_eq(host.thermal_state(), @power.ThermalState::Nominal)
  assert_eq(host.idle_seconds(), 12.5)

  drv.set_battery({ level: 0.15, charging: false, low_power_mode: true, })
  drv.set_thermal_state(@power.ThermalState::Serious)
  drv.set_idle_seconds(45.0)
  assert_true(host.is_low_power())
  assert_eq(host.battery().level, 0.15)
  assert_eq(host.thermal_state(), @power.ThermalState::Serious)
  assert_eq(host.idle_seconds(), 45.0)

  // Negative idle seconds are clamped to 0.0.
  drv.set_idle_seconds(-3.0)
  assert_eq(host.idle_seconds(), 0.0)
}

///|
test "PowerHost independent Display and System wake locks" {
  let drv = @power.MemoryPowerDriver::new()
  let host = @power.PowerHost::new_dyn(drv)
  assert_false(host.is_keep_awake(@power.WakeLockKind::Display))
  assert_false(host.is_keep_awake(@power.WakeLockKind::System))

  assert_true(host.set_keep_awake(@power.WakeLockKind::Display, true))
  assert_true(host.is_keep_awake(@power.WakeLockKind::Display))
  assert_false(host.is_keep_awake(@power.WakeLockKind::System))

  assert_true(host.set_keep_awake(@power.WakeLockKind::System, true))
  assert_true(host.is_keep_awake(@power.WakeLockKind::Display))
  assert_true(host.is_keep_awake(@power.WakeLockKind::System))

  assert_true(host.set_keep_awake(@power.WakeLockKind::Display, false))
  assert_false(host.is_keep_awake(@power.WakeLockKind::Display))
  assert_true(host.is_keep_awake(@power.WakeLockKind::System))
}

///|
test "PowerHost network status and lifecycle listeners" {
  let drv = @power.MemoryPowerDriver::new()
  let host = @power.PowerHost::new(drv)
  assert_true(host.is_online())
  assert_eq(host.network_status().kind, @power.NetworkKind::Wifi)

  let net_events : Array[@power.NetworkStatus] = []
  host.on_network_change(fn(s) { net_events.push(s) })
  let cellular : @power.NetworkStatus = {
    online: true,
    kind: @power.NetworkKind::Cellular,
    metered: true,
    constrained: true,
  }
  drv.set_network_status(cellular)
  drv.set_network_status({
    online: false,
    kind: @power.NetworkKind::Offline,
    metered: false,
    constrained: false,
  })
  assert_eq(net_events.length(), 2)
  assert_eq(net_events[0], cellular)
  assert_false(host.is_online())
  assert_eq(host.network_status().kind, @power.NetworkKind::Offline)

  let lifecycle_events : Array[@power.PowerLifecycleEvent] = []
  host.on_lifecycle(fn(ev) { lifecycle_events.push(ev) })
  drv.emit_lifecycle(@power.PowerLifecycleEvent::ScreenLocked)
  drv.emit_lifecycle(@power.PowerLifecycleEvent::Suspend)
  drv.emit_lifecycle(@power.PowerLifecycleEvent::Resume)
  drv.emit_lifecycle(@power.PowerLifecycleEvent::ScreenUnlocked)
  assert_eq(lifecycle_events, [
    @power.PowerLifecycleEvent::ScreenLocked,
    @power.PowerLifecycleEvent::Suspend,
    @power.PowerLifecycleEvent::Resume,
    @power.PowerLifecycleEvent::ScreenUnlocked,
  ])
}
