///|
test "Wave 5 HostDom wbtest: dangerous SVG image URL, semantic tag sanitize, cursor helper" {
  assert_true(@UiHostCore.is_dangerous_url("data:image/svg+xml,<svg/>"))
  assert_eq(@UiHostCore.sanitize_semantic_html_tag("PRE"), Some("pre"))
  assert_eq(@UiHostCore.sanitize_semantic_html_tag("script"), None)
  assert_eq(@FabricStyle.cursor_token_to_css("pointer"), Some("pointer"))
  assert_eq(@UiHostCore.grid_tracks_to_css([Fr(1.0), Px(200.0)]), "1fr 200px")
}
