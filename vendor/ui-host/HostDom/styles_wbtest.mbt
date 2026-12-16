///|
test "sf_symbol_to_glyph matches known entries and CSS base layers match" {
  assert_eq(sf_symbol_to_glyph(""), "")
  assert_eq(sf_symbol_to_glyph("plus"), "+")
  assert_eq(sf_symbol_to_glyph("xmark.circle.fill"), "✕")
  assert_eq(sf_symbol_to_glyph("magnifyingglass"), "⌕")
  assert_eq(sf_symbol_to_glyph("unknown.symbol"), "•")
  let css = dom_theme_css()
  assert_true(css.contains("@media (prefers-color-scheme: dark)"))
  assert_true(css.contains("[data-uin-theme=\"dark\"]"))
  assert_true(css.contains(".uin-root"))
  let base_css = base_theme_css()
  assert_true(base_css.contains(".flex-row > .uin-row-button"))
  assert_true(base_css.contains(".grid > .uin-row-button"))
}
