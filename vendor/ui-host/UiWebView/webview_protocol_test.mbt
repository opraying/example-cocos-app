///|
test "UiWebView protocol helpers validate URLs, escape JSON, and format info" {
  assert_eq(
    @UiWebView.validate_webview_url("  https://example.com/app "),
    Ok("https://example.com/app"),
  )
  assert_eq(
    @UiWebView.validate_webview_url("http://localhost:8765"),
    Ok("http://localhost:8765"),
  )
  assert_eq(@UiWebView.validate_webview_url("about:blank"), Ok("about:blank"))
  assert_eq(
    @UiWebView.validate_webview_url("data:text/html,<h1>Hi</h1>"),
    Ok("data:text/html,<h1>Hi</h1>"),
  )
  assert_true(@UiWebView.validate_webview_url("") is Err(_))
  assert_true(@UiWebView.validate_webview_url("JavaScript:alert(1)") is Err(_))
  assert_true(@UiWebView.validate_webview_url("vbscript:msgbox(1)") is Err(_))
  assert_true(@UiWebView.validate_webview_url("file:///etc/passwd") is Err(_))
  assert_true(@UiWebView.validate_webview_url("chrome://settings") is Err(_))
  assert_true(@UiWebView.validate_webview_url("ftp://example.com") is Err(_))

  assert_eq(@UiWebView.json_escape_str("a\"b\\c\nd"), "a\\\"b\\\\c\\nd")
  assert_eq(
    @UiWebView.webview_effective_size(0.0, 200.0, 400.0, 100.0),
    (400.0, 200.0),
  )

  let info = @UiWebView.webview_info_json(
    "appkit-webkit", 9, "https://example.com", "Demo \"Page\"", false, true, false,
    true, 640.0, 480.0,
  )
  assert_true(info.contains("\"backend\":\"appkit-webkit\""))
  assert_true(info.contains("\"nodeId\":9"))
  assert_true(info.contains("\"title\":\"Demo \\\"Page\\\"\""))
  assert_true(info.contains("\"canGoBack\":true"))
  assert_true(info.contains("\"canGoForward\":false"))

  let pinfo = @UiWebView.webview_plugin_info_json("testing-webview", 2)
  assert_true(pinfo.contains("\"view\":\"webview\""))
  assert_true(pinfo.contains("\"nodes\":2"))
}
