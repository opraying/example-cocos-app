///|
test "android_sf_symbol_glyphs is strictly sorted and resolves every entry" {
  for i in 1..<android_sf_symbol_glyphs.length() {
    assert_true(
      android_sf_symbol_glyphs[i - 1].0 < android_sf_symbol_glyphs[i].0,
    )
  }
  for item in android_sf_symbol_glyphs {
    assert_eq(sf_symbol_to_glyph(item.0[:]), item.1)
  }
  assert_eq(sf_symbol_to_glyph(""), "")
  assert_eq(sf_symbol_to_glyph("custom.symbol"), "custom.symbol")
}
