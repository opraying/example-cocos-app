///|
test "Wave 5 UiDom wbtest: blocked DOM attributes, hash stripping, and safe router links" {
  assert_true(is_blocked_dom_attr("onClick", "alert(1)"))
  assert_true(is_blocked_dom_attr("ONERROR", "alert(1)"))
  assert_true(is_blocked_dom_attr("srcdoc", "<p>x</p>"))
  assert_true(is_blocked_dom_attr("HREF", " \tjavascript:alert(1)"))
  assert_true(is_blocked_dom_attr("src", "data:image/svg+xml,<svg/>"))
  assert_false(is_blocked_dom_attr("href", "/docs/getting-started"))
  assert_false(is_blocked_dom_attr("class", "text-slate-900"))

  assert_eq(strip_url_hash("/docs/intro#section-2"), "/docs/intro")
  assert_eq(strip_url_hash("/docs/intro?a=1#s"), "/docs/intro?a=1")
  assert_eq(strip_url_hash("/docs/intro"), "/docs/intro")

  assert_eq(same_origin_router_path("/docs/intro"), Some("/docs/intro"))
  assert_eq(same_origin_router_path("#sec"), None)
  assert_eq(same_origin_router_path("//evil.com/phish"), None)
  assert_eq(same_origin_router_path("/\\evil.com/phish"), None)
  assert_eq(same_origin_router_path("javascript:alert(1)"), None)
}
