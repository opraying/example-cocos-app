///|
#borrow(path_b)
extern "C" fn c_test_mkdir(path_b : Bytes) -> Int32 = "caps_test_mkdir"

///|
#borrow(target_b, link_b)
extern "C" fn c_test_symlink(target_b : Bytes, link_b : Bytes) -> Int32 = "caps_test_symlink"

///|
#borrow(path_b)
extern "C" fn c_test_rmdir_rf(path_b : Bytes) -> Int32 = "caps_test_rmdir_rf"

///|
#borrow(path_b)
extern "C" fn c_test_realpath(path_b : Bytes) -> Bytes = "caps_test_realpath"

///|
fn test_cstr(s : String) -> Bytes {
  let raw = @utf8.encode(s)
  Bytes::makei(raw.length() + 1, fn(i) {
    if i < raw.length() {
      raw[i]
    } else {
      b'\x00'
    }
  })
}

///|
test "native_jailed_fs_backend blocks symlinks and enforces quota" {
  let raw_root = "/tmp/caps_sandbox_jail_test"
  let raw_outside = "/tmp/caps_sandbox_outside_test"
  ignore(c_test_rmdir_rf(test_cstr(raw_root)))
  ignore(c_test_rmdir_rf(test_cstr(raw_outside)))
  assert_eq(c_test_mkdir(test_cstr(raw_root)), 0)
  assert_eq(c_test_mkdir(test_cstr(raw_outside)), 0)
  let root = @utf8.decode_lossy(c_test_realpath(test_cstr(raw_root)))
  let outside = @utf8.decode_lossy(c_test_realpath(test_cstr(raw_outside)))

  let out_sb = @sandbox.FileSandbox::new(
    root_name="app",
    backend=@sandbox.native_jailed_fs_backend(outside),
  )
  out_sb.write_text("secret.txt", "TOP_SECRET")

  let sb = @sandbox.FileSandbox::new(
    root_name="app",
    quota_bytes=Some(16L),
    backend=@sandbox.native_jailed_fs_backend(root),
  )
  sb.write_text("hello.txt", "world")
  assert_eq(sb.read_text("hello.txt"), "world")
  assert_eq(sb.exists("hello.txt"), true)
  assert_eq(sb.list_dir(), ["hello.txt"])

  // Quota enforcement
  let quota_res : Result[Unit, @sandbox.SandboxError] = Ok(
    sb.write_text("big.txt", "0123456789abcdef0123"),
  ) catch {
    e => Err(e)
  }
  assert_true(quota_res is Err(@sandbox.SandboxError::QuotaExceeded(_, _)))

  // Symlink directory traversal inside sandbox must fail with PathEscape
  assert_eq(
    c_test_symlink(
      test_cstr(outside + "/app"),
      test_cstr(root + "/app/escape_dir"),
    ),
    0,
  )
  let esc_dir_res : Result[String, @sandbox.SandboxError] = Ok(
    sb.read_text("escape_dir/secret.txt"),
  ) catch {
    e => Err(e)
  }
  assert_true(esc_dir_res is Err(@sandbox.SandboxError::PathEscape(_)))

  // Symlink file escape inside sandbox must fail with PathEscape
  assert_eq(
    c_test_symlink(
      test_cstr(outside + "/app/secret.txt"),
      test_cstr(root + "/app/escape_file.txt"),
    ),
    0,
  )
  let esc_file_res : Result[String, @sandbox.SandboxError] = Ok(
    sb.read_text("escape_file.txt"),
  ) catch {
    e => Err(e)
  }
  assert_true(esc_file_res is Err(@sandbox.SandboxError::PathEscape(_)))

  sb.remove("hello.txt")
  assert_eq(sb.exists("hello.txt"), false)

  // Embedded NUL byte and empty path must raise PathEscape (never IoFailed/-ENOMEM)
  let nul_res : Result[String, @sandbox.SandboxError] = Ok(
    sb.read_text("sub\u0000evil.txt"),
  ) catch {
    e => Err(e)
  }
  assert_true(nul_res is Err(@sandbox.SandboxError::PathEscape(_)))
  let empty_res : Result[Unit, @sandbox.SandboxError] = Ok(
    sb.write_text("", "bad"),
  ) catch {
    e => Err(e)
  }
  assert_true(empty_res is Err(@sandbox.SandboxError::PathEscape(_)))

  ignore(c_test_rmdir_rf(test_cstr(root)))
  ignore(c_test_rmdir_rf(test_cstr(outside)))
}
