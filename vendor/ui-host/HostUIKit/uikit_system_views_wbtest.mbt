///|
test "UIKit system views: pure prop mapping helpers (host-safe)" {
  assert_eq(uikit_rgb_to_hex(0.0, 0.5176, 1.0), "#0084ff")
  assert_eq(uikit_rgb_to_hex(1.2, -0.1, 0.0), "#ff0000")
  assert_eq(uikit_hex_to_rgb("#FF0000"), Some((1.0, 0.0, 0.0)))
  assert_eq(uikit_hex_to_rgb("0f0"), Some((0.0, 1.0, 0.0)))
  assert_eq(uikit_hex_to_rgb("nope"), None)
  match uikit_hex_to_rgb("#0a84ff") {
    Some((r, g, b)) => assert_eq(uikit_rgb_to_hex(r, g, b), "#0a84ff")
    None => fail("expected rgb")
  }
  assert_eq(uikit_system_font_size("mini"), 12.0)
  assert_eq(uikit_system_font_size("regular"), 17.0)
  assert_eq(uikit_date_picker_mode("time"), @UIKit.UIDatePickerMode::time())
  assert_eq(
    uikit_date_picker_mode("datetime"),
    @UIKit.UIDatePickerMode::date_and_time(),
  )
  assert_eq(uikit_date_picker_mode("date"), @UIKit.UIDatePickerMode::date())
  assert_eq(
    uikit_blur_style_for_material("clear"),
    @UIKit.UIBlurEffectStyle::system_ultra_thin_material(),
  )
  assert_eq(
    uikit_blur_style_for_material("regular"),
    @UIKit.UIBlurEffectStyle::system_material(),
  )
}
