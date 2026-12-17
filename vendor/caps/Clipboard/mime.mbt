///|
/// MIME types `readType` / `writeType` accept.
pub fn allowed_types() -> Array[String] {
  ["text/plain", "text/html", "image/png"]
}

///|
pub fn mime_allowed(mime : String) -> Bool {
  for t in allowed_types() {
    if t == mime {
      return true
    }
  }
  false
}

///|
pub fn default_pasted_name() -> String {
  "image.png"
}

///|
pub fn default_pasted_type() -> String {
  "image/png"
}
