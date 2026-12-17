///|
test "shared_sf_symbol_glyphs is strictly sorted and lookup matches" {
  for i in 1..<shared_sf_symbol_glyphs.length() {
    assert_true(shared_sf_symbol_glyphs[i - 1].0 < shared_sf_symbol_glyphs[i].0)
  }
  assert_eq(sf_symbol_to_glyph(""), "")
  assert_eq(sf_symbol_to_glyph("plus"), "+")
  assert_eq(sf_symbol_to_glyph("xmark.circle.fill"), "✕")
  assert_eq(sf_symbol_to_glyph("magnifyingglass"), "⌕")
  assert_eq(sf_symbol_to_glyph("unknown.symbol"), "•")
}
