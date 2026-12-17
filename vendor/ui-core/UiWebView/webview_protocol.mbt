///|
/// Shared UIHost WebView extensibility protocol (`ui:custom:webview`) & helpers.

///|
pub const WEBVIEW_VIEW_NAME : String = "webview"

///|
pub const WEBVIEW_OP_PREFIX : String = "webview:"

///|
pub fn webview_effective_size(
  layout_w : Double,
  layout_h : Double,
  prop_w : Double,
  prop_h : Double,
) -> (Double, Double) {
  let w = if layout_w > 0.0 { layout_w } else { prop_w }
  let h = if layout_h > 0.0 { layout_h } else { prop_h }
  (if w > 0.0 { w } else { 0.0 }, if h > 0.0 { h } else { 0.0 })
}

///|
pub fn validate_webview_url(raw : String) -> Result[String, String] {
  let trimmed = raw.trim().to_owned()
  if trimmed.is_empty() {
    return Err("blocked or invalid webview url: empty url")
  }
  let lower = trimmed.to_lower()
  if lower.has_prefix("javascript:") ||
    lower.has_prefix("vbscript:") ||
    lower.has_prefix("file:") ||
    lower.has_prefix("chrome:") {
    return Err("blocked or invalid webview url: \{trimmed}")
  }
  if lower.has_prefix("https://") ||
    lower.has_prefix("http://") ||
    lower.has_prefix("about:") ||
    lower.has_prefix("data:") {
    return Ok(trimmed)
  }
  Err("blocked or invalid webview url: \{trimmed}")
}

///|
pub fn json_escape_str(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '\\' => sb.write_string("\\\\")
      '"' => sb.write_string("\\\"")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
pub fn webview_info_json(
  backend : String,
  node_id : Int32,
  url : String,
  title : String,
  loading : Bool,
  can_go_back : Bool,
  can_go_forward : Bool,
  allow_js : Bool,
  width : Double,
  height : Double,
) -> String {
  let b = json_escape_str(backend)
  let u = json_escape_str(url)
  let t = json_escape_str(title)
  "{\"backend\":\"\{b}\",\"nodeId\":\{node_id},\"url\":\"\{u}\",\"title\":\"\{t}\",\"loading\":\{loading},\"canGoBack\":\{can_go_back},\"canGoForward\":\{can_go_forward},\"allowJs\":\{allow_js},\"width\":\{width},\"height\":\{height}}"
}

///|
pub fn webview_plugin_info_json(backend : String, nodes : Int32) -> String {
  let b = json_escape_str(backend)
  "{\"backend\":\"\{b}\",\"view\":\"\{WEBVIEW_VIEW_NAME}\",\"nodes\":\{nodes}}"
}
