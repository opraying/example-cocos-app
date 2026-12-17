///|
test "date_wire_fields / date_from_wire_fields round-trip in UTC" {
  // 2026-03-05T14:07Z
  let ms = 1772719620000.0
  assert_eq(@UiHostCore.date_wire_fields(ms), (2026, 3, 5, 14, 7))
  assert_eq(@UiHostCore.date_from_wire_fields(2026, 3, 5, 14, 7), Some(ms))
  assert_eq(@UiHostCore.date_wire_fields(0.0), (1970, 1, 1, 0, 0))
  // Pre-epoch values floor to the previous day.
  assert_eq(@UiHostCore.date_wire_fields(-60000.0), (1969, 12, 31, 23, 59))
  assert_eq(
    @UiHostCore.date_from_wire_fields(1969, 12, 31, 23, 59),
    Some(-60000.0),
  )
  assert_eq(@UiHostCore.date_from_wire_fields(2026, 2, 30, 0, 0), None)
  assert_eq(
    @UiHostCore.date_from_wire_fields(2028, 2, 29, 0, 0) is Some(_),
    true,
  )
  assert_eq(@UiHostCore.date_from_wire_fields(2026, 13, 1, 0, 0), None)
  assert_eq(@UiHostCore.date_from_wire_fields(2026, 1, 1, 24, 0), None)
  // Agrees with the ISO wire helpers.
  assert_eq(@UiHostCore.format_date_wire(ms, "datetime"), "2026-03-05T14:07")
}

///|
test "stepper index helpers map doubles onto integer positions" {
  assert_eq(@UiHostCore.stepper_max_index(0.0, 100.0, 1.0), 100)
  assert_eq(@UiHostCore.stepper_max_index(0.0, 1.0, 0.25), 4)
  assert_eq(@UiHostCore.stepper_max_index(0.0, 1.0, 0.3), 3)
  assert_eq(@UiHostCore.stepper_max_index(5.0, 5.0, 1.0), 0)
  assert_eq(@UiHostCore.stepper_max_index(0.0, 10.0, 0.0), 0)
  assert_eq(@UiHostCore.stepper_max_index(0.0, 1.0e12, 1.0), 1000000)
  assert_eq(@UiHostCore.stepper_value_at(3, 0.0, 1.0, 0.1), 0.3)
  assert_eq(@UiHostCore.stepper_value_at(5, 10.0, 20.0, 5.0), 20.0)
  assert_eq(@UiHostCore.stepper_value_at(-1, 10.0, 20.0, 5.0), 10.0)
  assert_eq(@UiHostCore.stepper_index_of(0.3, 0.0, 1.0, 0.1), 3)
  assert_eq(@UiHostCore.stepper_index_of(-4.0, 0.0, 1.0, 0.1), 0)
  assert_eq(@UiHostCore.stepper_index_of(99.0, 0.0, 1.0, 0.1), 10)
  assert_eq(@UiHostCore.stepper_index_of(0.0 / 0.0, 0.0, 1.0, 0.1), 0)
  assert_eq(@UiHostCore.format_stepper_wire(3.0), "3")
  assert_eq(@UiHostCore.format_stepper_wire(0.25), "0.25")
}

///|
test "hex color channel helpers" {
  assert_eq(@UiHostCore.hex_color_channels("#0A84FF"), Some((10, 132, 255)))
  assert_eq(@UiHostCore.hex_color_channels("f00"), Some((255, 0, 0)))
  assert_eq(@UiHostCore.hex_color_channels("nope"), None)
  assert_eq(@UiHostCore.hex_color_from_channels(10, 132, 255), "#0a84ff")
  assert_eq(@UiHostCore.hex_color_from_channels(300, -5, 16), "#ff0010")
}
