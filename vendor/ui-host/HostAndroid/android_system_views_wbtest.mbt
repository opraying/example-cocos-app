///|
test "Android system views: pure prop mapping helpers (host-safe)" {
  // TYPE_CLASS_TEXT = 1, TYPE_TEXT_VARIATION_PASSWORD = 0x80,
  // TYPE_TEXT_FLAG_MULTI_LINE = 0x20000.
  assert_eq(android_text_input_type(secure=false, multiline=false), 0x1)
  assert_eq(android_text_input_type(secure=true, multiline=false), 0x81)
  assert_eq(android_text_input_type(secure=false, multiline=true), 0x20001)
  assert_eq(
    android_glass_argb("regular", dark=false),
    (0xBFF6F7F9 : UInt32).reinterpret_as_int(),
  )
  assert_eq(android_glass_argb("clear", dark=true), 0x591F232A)
  assert_eq(
    android_glass_argb("sheet", dark=false).reinterpret_as_uint() >> 24,
    0xE0U,
  )
  let ms = 1772719620000.0 // 2026-03-05T14:07Z
  assert_eq(android_date_label(ms, "date"), "2026-03-05")
  assert_eq(android_date_label(ms, "time"), "14:07")
  assert_eq(android_date_label(ms, "datetime"), "2026-03-05 14:07")
}
