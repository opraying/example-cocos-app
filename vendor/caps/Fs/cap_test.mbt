///|
test "fs_cap_mount serves VFS read/write, descriptors, numeric recursive flag, and async poll" {
  let mount = @sandbox.fs_cap_mount()
  let inst = mount.instance()
  assert_eq(inst.dispatch("mkdir", [Str("notes")]), Ok(Int(0)))
  assert_eq(
    inst.dispatch("write", [Str("notes/a.txt"), Str("hello-fs"), Number(0.0)]),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch("write", [
      Str("notes/b.bin"),
      Bytes(b"\x01\x02\x03"),
      Number(0.0),
    ]),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch("write", [Str("notes/bad.txt"), Undef, Number(0.0)]),
    Ok(Int(1)),
  )
  assert_eq(inst.dispatch("lastError", []), Ok(Str("malformed payload")))
  assert_eq(
    inst.dispatch("readBytes", [Str("notes/a.txt"), Number(0.0), Number(64.0)]),
    Ok(ExternalBytes(b"hello-fs")),
  )
  match inst.dispatch("read", [Str("notes/a.txt"), Number(0.0), Number(5.0)]) {
    Ok(Str(json)) =>
      assert_true(json.contains("\"size\":8") && json.contains("\"eof\":false"))
    _ => fail("expected read json")
  }
  let fd = match inst.dispatch("open", [Str("notes/a.txt"), Str("r")]) {
    Ok(Int(id)) => {
      assert_true(id > 0)
      id
    }
    _ => fail("expected fd")
  }
  assert_eq(inst.dispatch("close", [Number(fd.to_double())]), Ok(Int(0)))
  assert_eq(
    inst.dispatch("rename", [Str("notes/b.bin"), Str("notes/c.bin")]),
    Ok(Int(0)),
  )
  assert_eq(
    inst.dispatch("remove", [Str("notes/c.bin"), Number(0.0)]),
    Ok(Int(0)),
  )
  assert_true(inst.dispatch("statAsync", [Str("notes/a.txt")]) is Ok(Int(1)))
  assert_true(
    inst.dispatch("readAsync", [Str("notes/a.txt"), Number(0.0), Number(64.0)])
    is Ok(Int(2)),
  )
  assert_true(inst.has_pending())
  assert_true(inst.dispatch("poll", []) is Ok(ExternalBytes(_)))
  assert_true(inst.dispatch("poll", []) is Ok(ExternalBytes(_)))
  assert_false(inst.has_pending())
  assert_eq(inst.dispatch("poll", []), Ok(Undef))
  let erased = mount.erase()
  assert_eq((erased.dispatch)("mkdir", [Str("erased")]), Ok(Int(0)))
  assert_eq(
    (erased.dispatch)("write", [
      Str("erased/a.txt"),
      Str("hello-fs"),
      Number(0.0),
    ]),
    Ok(Int(0)),
  )
  let ord = erased.ops.search_by(fn(op) { op.name == "readInto" }).unwrap()
  assert_eq(erased.op_outputs()[ord], 2)
  let dest = FixedArray::make(5, b'\x00')
  let out_buf : @cap_table.OutputBuffer = {
    byte_length: fn() { Ok(dest.length()) },
    write: fn(data) {
      if data.length() > dest.length() {
        return Err("output buffer overflow")
      }
      for i = 0; i < data.length(); i = i + 1 {
        dest[i] = data[i]
      }
      Ok(data.length())
    },
  }
  assert_eq(
    (erased.dispatch_ordinal_with_output)(
      ord,
      [Str("erased/a.txt"), Number(0.0), Undef],
      Some(out_buf),
    ),
    Ok(Str("{\"n\":5,\"size\":8,\"eof\":false}")),
  )
  assert_eq(Bytes::from_array(dest), b"hello")
  assert_eq(
    (erased.dispatch_ordinal_with_output)(
      ord,
      [Str("erased/a.txt"), Number(5.0), Undef],
      Some(out_buf),
    ),
    Ok(Str("{\"n\":3,\"size\":8,\"eof\":true}")),
  )
  assert_eq(Bytes::from_array(dest[:3]), b"-fs")
  match
    (erased.dispatch_ordinal_with_output)(
      ord,
      [Str("erased/missing.txt"), Number(0.0), Undef],
      Some(out_buf),
    ) {
    Ok(Str(json)) => assert_true(json.contains("\"error\""))
    _ => fail("expected error json for missing file")
  }
  match
    (erased.dispatch_ordinal_with_output)(
      ord,
      [Str("erased/a.txt"), Number(-1.0), Undef],
      Some(out_buf),
    ) {
    Ok(Str(json)) => assert_true(json.contains("invalid offset"))
    _ => fail("expected invalid offset error json")
  }
  assert_eq(
    (erased.dispatch_ordinal_with_output)(
      ord,
      [Str("erased/a.txt"), Number(3000000000.0), Undef],
      Some(out_buf),
    ),
    Ok(Str("{\"n\":0,\"size\":8,\"eof\":true}")),
  )
  assert_eq(
    inst.dispatch("readBytes", [
      Str("notes/a.txt"),
      Number(5.0),
      Number(2147483647.0),
    ]),
    Ok(ExternalBytes(b"-fs")),
  )
  (erased.close)()
  inst.close()
}

///|
test "SessionFsHost::read_chunk clamps oversized read_at slices and computes overflow-free eof" {
  let ops = @sandbox.FsDiskOps::new(
    ensure_dir=fn(_) { true },
    read_all=fn(_) { Ok(b"") },
    read_at=Some(fn(_dp, _offset, _max) {
      Ok((b"0123456789abcdef", 9223372036854775807L))
    }),
    write_all=fn(_, _) { Ok(()) },
    stat=fn(_) { Some((false, 9223372036854775807L, 0L)) },
    remove=fn(_, _) { Ok(()) },
    rename=fn(_, _) { Ok(()) },
  )
  let host = @sandbox.SessionFsHost::new(None, Some("/sandbox"), Some(ops))
  match host.read_chunk("big.bin", 9223372036854775800L, 4) {
    Ok((slice, total, eof)) => {
      assert_eq(slice, b"0123")
      assert_eq(total, 9223372036854775807L)
      assert_false(eof)
    }
    Err(e) => fail("unexpected read_chunk error: \{e}")
  }
  match host.read_chunk("big.bin", 9223372036854775804L, 4) {
    Ok((slice, _total, eof)) => {
      assert_eq(slice, b"0123")
      assert_true(eof)
    }
    Err(e) => fail("unexpected eof read_chunk error: \{e}")
  }
}
