///|
test "winui3 input: key names, buttons, modifiers and wheel deltas" {
  assert_eq(winui3_key_name(0x25, 0), "ArrowLeft")
  assert_eq(winui3_key_name(0x20, 0x20), " ")
  assert_eq(winui3_key_name(0x71, 0), "F2")
  assert_eq(winui3_key_name(0xBB, 0x3D), "=")
  assert_eq(winui3_key_name(0x6B, 0x2B), "+")
  assert_eq(winui3_key_name(0xE5, 0), "")
  assert_eq(winui3_input_button(1), 0)
  assert_eq(winui3_input_button(2), 1)
  assert_eq(winui3_input_button(4), 2)
  let m = winui3_input_mods(2 | 8)
  assert_true(m.control && m.meta && !m.shift && !m.alt)
  // One notch away from the user scrolls up: content moves down.
  assert_eq(winui3_wheel_deltas(120, false), (0.0, 48.0))
  assert_eq(winui3_wheel_deltas(-240, false), (0.0, -96.0))
  // Tilting right scrolls right: content moves left.
  assert_eq(winui3_wheel_deltas(120, true), (-48.0, 0.0))
}

///|
test "canvas backdrop: nearest opaque fill, translucent layers blended" {
  assert_eq(winui3_backdrop([], (0x20, 0x20, 0x20)), 0xFF202020U)
  assert_eq(
    winui3_backdrop(
      [None, Some((0, 0, 0, 0)), Some((255, 0x2B, 0x2B, 0x2B))],
      (0x20, 0x20, 0x20),
    ),
    0xFF2B2B2BU,
  )
  // 50 % white over black
  assert_eq(
    winui3_backdrop(
      [Some((128, 255, 255, 255)), Some((255, 0, 0, 0))],
      (9, 9, 9),
    ),
    0xFF808080U,
  )
  // farther opaque fills are hidden by the nearest one
  assert_eq(
    winui3_backdrop([Some((255, 1, 2, 3)), Some((255, 9, 9, 9))], (0, 0, 0)),
    0xFF010203U,
  )
}
