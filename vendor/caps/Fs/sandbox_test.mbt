///|
fn[T] expect_sb_err(
  f : () -> T raise @sandbox.SandboxError,
  pred : (@sandbox.SandboxError) -> Bool,
) -> Bool {
  try {
    ignore(f())
    false
  } catch {
    e => pred(e)
  }
}

///|
test "FileSandbox guards PathEscape, ReadOnly, UnmountedGrant, Quota, and round-trips IO" {
  let sb = @sandbox.FileSandbox::new(
    root_name="workspace",
    mode=@sandbox.ReadWrite,
    quota_bytes=Some(16L),
    allowed_prefixes=["notes", "exports"],
  )
  sb.write_text("notes/hello.txt", "app!")
  assert_eq(sb.read_text("notes/./hello.txt"), "app!")
  assert_eq(sb.exists("notes/hello.txt"), true)
  assert_eq(sb.list_dir(dir="notes"), ["notes/hello.txt"])

  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { sb.read_text("../secret.txt") },
      fn(e) { e is @sandbox.PathEscape(_) },
    ),
  )
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { sb.read_text("/etc/passwd") },
      fn(e) { e is @sandbox.PathEscape(_) },
    ),
  )
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { sb.read_text("C:\\foo") },
      fn(e) { e is @sandbox.PathEscape(_) },
    ),
  )
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { sb.read_text("private/key.txt") },
      fn(e) { e is @sandbox.UnmountedGrant(_) },
    ),
  )
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError {
        sb.write_text("notes/big.txt", "01234567890123456789")
      },
      fn(e) { e is @sandbox.QuotaExceeded(_, _) },
    ),
  )

  let ro = @sandbox.FileSandbox::new(
    root_name="readonly",
    mode=@sandbox.ReadOnly,
  )
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { ro.write_text("a.txt", "nope") },
      fn(e) { e is @sandbox.AccessDenied(_) },
    ),
  )
  assert_true(
    expect_sb_err(fn() raise @sandbox.SandboxError { ro.remove("a.txt") }, fn(
      e,
    ) {
      e is @sandbox.AccessDenied(_)
    }),
  )
}

///|
test "Section 2 policy JSON hydrates FileSandbox array & map contracts" {
  let json_arr = "{\"version\":1,\"mounts\":[{\"name\":\"appData\",\"read\":true,\"write\":true,\"quotaBytes\":128,\"allowedPrefixes\":[\"notes\",\"cache\"]},{\"name\":\"bundleRo\",\"read\":true,\"write\":false}]}"
  let sandboxes = @sandbox.hydrate_policy_sandboxes(json_arr)
  let app_sb = sandboxes.get("appData").unwrap()
  app_sb.write_text("notes/a.txt", "hello")
  assert_eq(app_sb.read_text("notes/a.txt"), "hello")
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError {
        app_sb.write_text("secrets/k.txt", "x")
      },
      fn(e) { e is @sandbox.UnmountedGrant(_) },
    ),
  )
  let ro_sb = sandboxes.get("bundleRo").unwrap()
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { ro_sb.write_text("a.txt", "x") },
      fn(e) { e is @sandbox.AccessDenied(_) },
    ),
  )

  let json_map = "{\"mounts\":{\"drop\":{\"read\":false,\"write\":true,\"quotaBytes\":4}}}"
  let map_boxes = @sandbox.hydrate_policy_sandboxes(json_map)
  let drop_sb = map_boxes.get("drop").unwrap()
  drop_sb.write_text("in.txt", "abcd")
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError { drop_sb.read_text("in.txt") },
      fn(e) { e is @sandbox.AccessDenied(_) },
    ),
  )

  let specs = @sandbox.parse_policy_specs(json_arr)
  let round_trip = @sandbox.parse_policy_specs(
    @sandbox.encode_policy_specs_json(specs),
  )
  assert_eq(round_trip.length(), 2)
  assert_true(round_trip[0] == specs[0])

  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError {
        ignore(
          @sandbox.parse_policy_specs(
            "{\"mounts\":[{\"name\":\"bad\",\"read\":false,\"write\":false}]}",
          ),
        )
      },
      fn(e) { e is @sandbox.AccessDenied(_) },
    ),
  )
  assert_true(
    expect_sb_err(
      fn() raise @sandbox.SandboxError {
        ignore(
          @sandbox.parse_policy_specs(
            "{\"mounts\":[{\"name\":\"app\",\"read\":true,\"write\":false,\"allowedPrefixes\":[\"../escape\"]}]}",
          ),
        )
      },
      fn(e) { e is @sandbox.PathEscape(_) },
    ),
  )
}

///|
test "FsMode Sandboxed vs Direct vs Memory and direct_fs_backend" {
  let mem_host = @sandbox.SessionFsHost::new(None, None, None)
  assert_eq(mem_host.mode, @sandbox.FsMode::Memory)
  assert_true(mem_host.normalize_path("/etc/passwd") is Err(_))

  let store : Map[String, Bytes] = Map([])
  let read_all_calls = Ref(0)
  let mock_disk : @sandbox.FsDiskOps = {
    ensure_dir: fn(_) { true },
    read_all: fn(p) {
      read_all_calls.val += 1
      match store.get(p) {
        Some(b) => Ok(b)
        None => Err("not found")
      }
    },
    read_at: None,
    write_all: fn(p, b) {
      store.set(p, b)
      Ok(())
    },
    stat: fn(p) {
      match store.get(p) {
        Some(b) => Some((false, b.length().to_int64(), 0L))
        None => None
      }
    },
    list: Some(fn(_) { Ok([("a.txt", false)]) }),
    remove: fn(p, _) {
      store.remove(p)
      Ok(())
    },
    rename: fn(s, d) {
      match store.get(s) {
        Some(b) => {
          store.remove(s)
          store.set(d, b)
          Ok(())
        }
        None => Err("not found")
      }
    },
  }
  let direct_host = @sandbox.SessionFsHost::new_direct(mock_disk)
  assert_eq(direct_host.mode, @sandbox.FsMode::Direct)
  assert_eq(
    direct_host.normalize_path("/abs/path/a.txt"),
    Ok("/abs/path/a.txt"),
  )
  assert_eq(direct_host.write("/abs/path/a.txt", b"hello", 0), 0)
  match direct_host.read_chunk("/abs/path/a.txt", 0L, 16) {
    Ok((data, total, eof)) => {
      assert_eq(data, b"hello")
      assert_eq(total, 5L)
      assert_true(eof)
    }
    Err(e) => fail(e)
  }
  let zero_base = read_all_calls.val
  assert_eq(
    direct_host.read_chunk("/abs/path/a.txt", 0L, 0),
    Ok((b"", 5L, false)),
  )
  assert_eq(read_all_calls.val, zero_base)
  let paged_disk : @sandbox.FsDiskOps = {
    ..mock_disk,
    read_at: Some(fn(p, off, max) {
      let full = store.get(p).unwrap()
      let s = off.to_int()
      let e = if s + max > full.length() { full.length() } else { s + max }
      Ok((full[s:e].to_owned(), full.length().to_int64()))
    }),
  }
  let paged_host = @sandbox.SessionFsHost::new_direct(paged_disk)
  assert_eq(
    paged_host.read_chunk("/abs/path/a.txt", 1L, 3),
    Ok((b"ell", 5L, false)),
  )
  assert_eq(read_all_calls.val, zero_base)

  let backend = @sandbox.direct_fs_backend(mock_disk)
  assert_true((backend.exists)("/abs/path/a.txt"))
  assert_eq((backend.stat_bytes)("/abs/path/a.txt"), 5L)
  assert_eq((backend.read_bytes)("/abs/path/a.txt"), b"hello")
}
