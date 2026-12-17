///|
test "CapError codes, messages, Show formatting, and PermissionPolicy" {
  let cases : Array[(@CapError.CapError, String, String)] = [
    (
      Unsupported("no biometric hardware"),
      "unsupported",
      "no biometric hardware",
    ),
    (PermissionDenied("camera denied"), "permission_denied", "camera denied"),
    (Cancelled("user cancelled"), "cancelled", "user cancelled"),
    (InvalidArgument("empty key"), "invalid_argument", "empty key"),
    (QuotaExceeded("disk full"), "quota_exceeded", "disk full"),
    (NotFound("missing item"), "not_found", "missing item"),
    (Timeout("request timed out"), "timeout", "request timed out"),
    (Io("read failure"), "io", "read failure"),
  ]
  for entry in cases {
    let (err, code, msg) = entry
    assert_eq(err.domain(), "caps")
    assert_eq(err.code(), code)
    assert_eq(err.message(), msg)
    assert_eq(err.to_string(), "\{code}: \{msg}")
    assert_eq(err.is_unavailable(), code == "unsupported")
    assert_eq(err.is_cancelled(), code == "cancelled")
    assert_eq(err.is_timeout(), code == "timeout")
    assert_eq(err.is_permission_denied(), code == "permission_denied")
  }
  let p1 : @CapError.PermissionPolicy = CheckOnly
  let p2 : @CapError.PermissionPolicy = PromptIfNeeded
  let p3 : @CapError.PermissionPolicy = PromptOrGuide
  assert_not_eq(p1, p2)
  assert_not_eq(p2, p3)
}
