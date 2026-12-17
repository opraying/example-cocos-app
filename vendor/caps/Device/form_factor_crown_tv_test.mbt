///|
test "DeviceFormFactor wire string conversion covers all variants" {
  let pairs : Array[(@device.DeviceFormFactor, String)] = [
    (@device.DeviceFormFactor::Phone, "phone"),
    (@device.DeviceFormFactor::Tablet, "tablet"),
    (@device.DeviceFormFactor::Desktop, "desktop"),
    (@device.DeviceFormFactor::Watch, "watch"),
    (@device.DeviceFormFactor::Tv, "tv"),
    (@device.DeviceFormFactor::Car, "car"),
    (@device.DeviceFormFactor::Headset, "headset"),
    (@device.DeviceFormFactor::Web, "web"),
  ]
  for pair in pairs {
    assert_eq(pair.0.wire_name(), pair.1)
    assert_eq(pair.0.to_string(), pair.1)
    assert_eq(@device.DeviceFormFactor::from_wire_name(pair.1), Some(pair.0))
  }
  assert_eq(@device.DeviceFormFactor::from_wire_name("unknown"), None)
}

///|
test "compute_round_watch_safe_insets inscribed-square math and clamping" {
  let insets = @device.compute_round_watch_safe_insets(450.0, 450.0)
  assert_eq(insets.is_round_display, true)
  // 450 * (1 - sqrt(0.5)) / 2 = 65.900974233...
  assert_true((insets.top - 65.900974).abs() < 0.001)
  assert_true((insets.right - 65.900974).abs() < 0.001)
  assert_true((insets.bottom - 65.900974).abs() < 0.001)
  assert_true((insets.left - 65.900974).abs() < 0.001)

  // Non-square dimensions scale per axis
  let oval = @device.compute_round_watch_safe_insets(400.0, 500.0)
  assert_eq(oval.is_round_display, true)
  assert_eq(oval.left, oval.right)
  assert_eq(oval.top, oval.bottom)
  assert_true(oval.top > oval.left)

  // Negative and zero dimensions clamp safely to 0.0
  let clamped = @device.compute_round_watch_safe_insets(-100.0, 0.0)
  assert_eq(
    clamped,
    @device.SafeAreaInsets::new(
      top=0.0,
      right=0.0,
      bottom=0.0,
      left=0.0,
      is_round_display=true,
    ),
  )
}

///|
test "compute_burn_in_pixel_offset is deterministic and strictly bounded" {
  // Invalid/zero max_px yields (0.0, 0.0)
  assert_eq(@device.compute_burn_in_pixel_offset(5, 0.0), (0.0, 0.0))
  assert_eq(@device.compute_burn_in_pixel_offset(5, -4.0), (0.0, 0.0))

  let max_px = 6.0
  let mut saw_nonzero = false
  for tick in -30..<60 {
    let (dx, dy) = @device.compute_burn_in_pixel_offset(tick, max_px)
    assert_true(dx >= -max_px && dx <= max_px)
    assert_true(dy >= -max_px && dy <= max_px)
    if dx != 0.0 || dy != 0.0 {
      saw_nonzero = true
    }
    // Deterministic for the same tick
    assert_eq(@device.compute_burn_in_pixel_offset(tick, max_px), (dx, dy))
  }
  assert_true(saw_nonzero)
}

///|
test "MemoryDeviceDriver form factor, safe area insets, rotary crown, and ambient callbacks" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  assert_eq(host.form_factor(), @device.DeviceFormFactor::Desktop)
  assert_eq(host.safe_area_insets(), @device.SafeAreaInsets::zero())
  assert_eq(host.ambient_state(), @device.AmbientDisplayState::inactive())

  // Switch to round Watch configuration
  drv.set_form_factor(@device.DeviceFormFactor::Watch)
  let watch_insets = @device.compute_round_watch_safe_insets(450.0, 450.0)
  drv.set_safe_area_insets(watch_insets)
  assert_eq(host.form_factor(), @device.DeviceFormFactor::Watch)
  assert_eq(host.safe_area_insets(), watch_insets)

  // Rotary crown callbacks & unsubscribe
  let crown_events : Array[@device.RotaryCrownEvent] = []
  let crown_sub = host.on_rotary_crown(fn(ev) { crown_events.push(ev) })
  assert_true(crown_sub > 0)
  assert_eq(drv.rotary_crown_listener_count(), 1)

  let ev1 = @device.RotaryCrownEvent::new(
    1.5,
    velocity=12.0,
    timestamp_ms=1700000010000L,
  )
  drv.emit_rotary_crown(ev1)
  assert_eq(crown_events, [ev1])

  host.off_rotary_crown(crown_sub)
  assert_eq(drv.rotary_crown_listener_count(), 0)
  drv.emit_rotary_crown(@device.RotaryCrownEvent::new(-0.5))
  assert_eq(crown_events.length(), 1)

  // Ambient display transitions & unsubscribe
  let ambient_log : Array[@device.AmbientDisplayState] = []
  let amb_sub = host.on_ambient_change(fn(st) { ambient_log.push(st) })
  assert_true(amb_sub > 0)
  assert_eq(drv.ambient_listener_count(), 1)

  let (ox, oy) = @device.compute_burn_in_pixel_offset(3, 4.0)
  let amb_on = @device.AmbientDisplayState::new(
    active=true,
    low_bit_ambient=true,
    burn_in_protection=true,
    burn_in_offset_x=ox,
    burn_in_offset_y=oy,
  )
  drv.set_ambient_state(amb_on)
  assert_eq(host.ambient_state(), amb_on)
  assert_eq(ambient_log, [amb_on])

  host.off_ambient_change(amb_sub)
  assert_eq(drv.ambient_listener_count(), 0)
  drv.set_ambient_state(@device.AmbientDisplayState::inactive())
  assert_eq(host.ambient_state(), @device.AmbientDisplayState::inactive())
  assert_eq(ambient_log.length(), 1)
}

///|
struct LegacyCrownTvDeviceDriver {}

///|
impl @device.DeviceDriver for LegacyCrownTvDeviceDriver

///|
test "Legacy DeviceDriver implementors keep honest form_factor, safe_area, crown, and ambient defaults" {
  let host = @device.DeviceHost::new(LegacyCrownTvDeviceDriver::{ })

  assert_eq(host.form_factor(), @device.DeviceFormFactor::Desktop)
  assert_eq(host.safe_area_insets(), @device.SafeAreaInsets::zero())
  assert_eq(host.ambient_state(), @device.AmbientDisplayState::inactive())
  assert_eq(host.on_rotary_crown(fn(_ev) { () }), -1)
  host.off_rotary_crown(1)
  host.off_rotary_crown(-1)
  assert_eq(host.on_ambient_change(fn(_st) { () }), -1)
  host.off_ambient_change(1)
  host.off_ambient_change(-1)
}

///|
test "DeviceHost::dispatch_op form_factor, safe_area_insets, and ambient_state roundtrip" {
  let drv = @device.MemoryDeviceDriver::new()
  let host = @device.DeviceHost::new(drv)

  drv.set_form_factor(@device.DeviceFormFactor::Tv)
  let r_ff = host.dispatch_op("form_factor", "{}")
  assert_true(r_ff.contains("\"ok\":true"))
  assert_true(r_ff.contains("\"form_factor\":\"tv\""))

  drv.set_safe_area_insets(
    @device.SafeAreaInsets::new(
      top=27.0,
      right=48.0,
      bottom=27.0,
      left=48.0,
      is_round_display=false,
    ),
  )
  let r_insets = host.dispatch_op("safe_area_insets", "{}")
  assert_true(r_insets.contains("\"ok\":true"))
  assert_true(r_insets.contains("\"top\":27"))
  assert_true(r_insets.contains("\"right\":48"))
  assert_true(r_insets.contains("\"is_round_display\":false"))

  drv.set_ambient_state(
    @device.AmbientDisplayState::new(
      active=true,
      low_bit_ambient=false,
      burn_in_protection=true,
      burn_in_offset_x=2.0,
      burn_in_offset_y=-2.0,
    ),
  )
  let r_amb = host.dispatch_op("ambient_state", "{}")
  assert_true(r_amb.contains("\"ok\":true"))
  assert_true(r_amb.contains("\"active\":true"))
  assert_true(r_amb.contains("\"burn_in_protection\":true"))
  assert_true(r_amb.contains("\"burn_in_offset_x\":2"))
  assert_true(r_amb.contains("\"burn_in_offset_y\":-2"))
}
