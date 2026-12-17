///|
test "js native_jailed_fs_backend rejects escapes and enforces quota" {
  let sb = @sandbox.FileSandbox::new(
    root_name="app",
    quota_bytes=Some(10L),
    backend=@sandbox.native_jailed_fs_backend("/tmp/ignored"),
  )
  sb.write_text("a.txt", "hello")
  assert_eq(sb.read_text("a.txt"), "hello")
  let esc : Result[String, @sandbox.SandboxError] = Ok(
    sb.read_text("../secret"),
  ) catch {
    e => Err(e)
  }
  assert_true(esc is Err(@sandbox.SandboxError::PathEscape(_)))
  let quota : Result[Unit, @sandbox.SandboxError] = Ok(
    sb.write_text("b.txt", "0123456789abcdef"),
  ) catch {
    e => Err(e)
  }
  assert_true(quota is Err(@sandbox.SandboxError::QuotaExceeded(_, _)))
}
