///|
test "android canvas argb packs unit channels" {
  assert_eq(android_canvas_argb(1.0, 0.0, 0.0, 1.0), 0xFFFF0000)
  assert_eq(android_canvas_argb(0.0, 0.0, 1.0, 0.5), 0x800000FF)
  assert_eq(android_canvas_argb(2.0, -1.0, 0.0, 0.0), 0x00FF0000)
}

///|
test "android canvas arc sweep follows Canvas 2D" {
  let pi = ANDROID_CANVAS_PI
  assert_eq(android_canvas_arc_sweep(0.0, pi, false), 180.0)
  assert_eq(android_canvas_arc_sweep(0.0, pi, true), -180.0)
  // Wraps a clockwise sweep that ends before it starts.
  assert_eq(android_canvas_arc_sweep(pi, pi * 0.5, false), 270.0)
  // A full turn or more is a full circle.
  assert_eq(android_canvas_arc_sweep(0.0, pi * 3.0, false), 360.0)
}

///|
test "android key names match DOM KeyboardEvent.key" {
  assert_eq(android_key_name(21, 0), "ArrowLeft")
  assert_eq(android_key_name(66, 0), "Enter")
  assert_eq(android_key_name(67, 0), "Backspace")
  assert_eq(android_key_name(131, 0), "F1")
  assert_eq(android_key_name(142, 0), "F12")
  assert_eq(android_key_name(29, 'a'.to_int()), "a")
  assert_eq(android_key_name(81, '+'.to_int()), "+")
  assert_eq(android_key_name(0, 0), "")
}

///|
test "android wheel deltas and modifiers" {
  // Wheel away from the user scrolls content down; tilt right moves it left.
  assert_eq(android_wheel_deltas(0.0, 1.0), (-0.0, ANDROID_WHEEL_NOTCH))
  assert_eq(android_wheel_deltas(1.0, 0.0), (-ANDROID_WHEEL_NOTCH, 0.0))
  let m = android_input_mods(
    @AndroidView.KeyEvent_META_SHIFT_ON | @AndroidView.KeyEvent_META_CTRL_ON,
  )
  assert_true(m.shift && m.control && !m.alt && !m.meta)
}
