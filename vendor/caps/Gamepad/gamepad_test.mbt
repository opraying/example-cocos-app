///|
test "apply_deadzone filters inner noise and rescales smoothly" {
  assert_eq(@gamepad.apply_deadzone(0.0), 0.0)
  assert_eq(@gamepad.apply_deadzone(0.11), 0.0)
  assert_eq(@gamepad.apply_deadzone(0.12), 0.0)
  assert_eq(@gamepad.apply_deadzone(-0.12), 0.0)
  assert_eq(@gamepad.apply_deadzone(1.0), 1.0)
  assert_eq(@gamepad.apply_deadzone(-1.0), -1.0)
  assert_eq(@gamepad.apply_deadzone(1.5), 1.0)
  assert_eq(@gamepad.apply_deadzone(-2.0), -1.0)
  // (0.56 - 0.12) / (1.0 - 0.12) = 0.44 / 0.88 = 0.5
  let mid = @gamepad.apply_deadzone(0.56)
  assert_true(mid > 0.499999 && mid < 0.500001)
  let neg_mid = @gamepad.apply_deadzone(-0.56)
  assert_true(neg_mid < -0.499999 && neg_mid > -0.500001)
  // Edge deadzone values
  assert_eq(@gamepad.apply_deadzone(0.25, deadzone=0.0), 0.25)
  assert_eq(@gamepad.apply_deadzone(0.9, deadzone=1.0), 0.0)
}

///|
test "detect_gamepad_family classifies Xbox, PlayStation, Nintendo, and Generic" {
  assert_eq(
    @gamepad.detect_gamepad_family("Xbox Wireless Controller"),
    @gamepad.GamepadFamily::Xbox,
  )
  assert_eq(
    @gamepad.detect_gamepad_family("XInput Compatible Gamepad"),
    @gamepad.GamepadFamily::Xbox,
  )
  assert_eq(
    @gamepad.detect_gamepad_family("DualSense Wireless Controller"),
    @gamepad.GamepadFamily::PlayStation,
  )
  assert_eq(
    @gamepad.detect_gamepad_family("Sony DUALSHOCK 4"),
    @gamepad.GamepadFamily::PlayStation,
  )
  assert_eq(
    @gamepad.detect_gamepad_family("Nintendo Switch Pro Controller"),
    @gamepad.GamepadFamily::Nintendo,
  )
  assert_eq(
    @gamepad.detect_gamepad_family("Joy-Con (L/R)"),
    @gamepad.GamepadFamily::Nintendo,
  )
  assert_eq(
    @gamepad.detect_gamepad_family("8BitDo USB Arcade Stick"),
    @gamepad.GamepadFamily::Generic,
  )
}

///|
test "GamepadHost polling, button/axis helpers, rumble lifecycle, and disconnect" {
  let drv = @gamepad.MemoryGamepadDriver::new()
  let _ = drv.connect_pad(
    1,
    "pad-1",
    "DualSense Wireless Controller",
    buttons=[1.0, 0.0, 0.75],
    axes=[0.08, -0.56],
  )
  let _ = drv.connect_pad(
    0,
    "pad-0",
    "Xbox Series X Controller",
    buttons=[0.0, 1.0],
    axes=[1.0, 0.0],
  )
  let host = @gamepad.GamepadHost::new(drv)
  assert_true(host.is_supported())

  let pads = host.poll_pads()
  assert_eq(pads.length(), 2)
  // Sorted by index
  assert_eq(pads[0].index, 0)
  assert_eq(pads[0].family, @gamepad.GamepadFamily::Xbox)
  assert_eq(pads[1].index, 1)
  assert_eq(pads[1].family, @gamepad.GamepadFamily::PlayStation)

  assert_true(pads[1].is_pressed(0))
  assert_false(pads[1].is_pressed(1))
  assert_true(pads[1].is_pressed(2))
  assert_eq(pads[1].button(99), 0.0)
  assert_eq(pads[1].axis(0), 0.0)
  let ay = pads[1].axis(1)
  assert_true(ay < -0.499999 && ay > -0.500001)

  // Rumble clamps frequencies and rejects zero duration
  assert_false(
    host.rumble(1, { low_freq: 0.5, high_freq: 0.5, duration_ms: 0, }),
  )
  assert_true(
    host.rumble(1, { low_freq: 1.4, high_freq: -0.2, duration_ms: 250, }),
  )
  assert_eq(
    drv.active_rumble(1),
    Some({ low_freq: 1.0, high_freq: 0.0, duration_ms: 250, }),
  )
  assert_eq(drv.rumble_history().length(), 1)
  assert_true(host.stop_rumble(1))
  assert_eq(drv.active_rumble(1), None)

  // Disconnecting excludes from connected_pads and prevents rumble
  assert_true(drv.disconnect_pad(1))
  assert_eq(host.connected_pads().length(), 1)
  assert_false(
    host.rumble(1, { low_freq: 0.5, high_freq: 0.5, duration_ms: 100, }),
  )
  assert_true(host.pad(0) is Some(_))
  assert_true(host.pad(5) is None)

  let unsupported = @gamepad.GamepadHost::new_dyn(
    @gamepad.MemoryGamepadDriver::new(supported=false),
  )
  assert_false(unsupported.is_supported())
  assert_eq(unsupported.poll_pads().length(), 0)
  assert_false(
    unsupported.rumble(0, { low_freq: 0.5, high_freq: 0.5, duration_ms: 100, }),
  )
}
