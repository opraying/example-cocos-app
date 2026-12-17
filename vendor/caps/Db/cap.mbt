///|
fn pack_db_input_blobs(
  args : Array[@HostValue.HostArg],
  start : Int32,
) -> Result[Bytes, String] {
  let blobs : Array[Bytes] = []
  let mut i = start
  while i < args.length() {
    match args[i] {
      Bytes(b) => {
        if b.length() > 1048576 {
          return Err("db blob exceeds 1MiB")
        }
        blobs.push(b)
      }
      _ => return Err("db blob parameter must be bytes")
    }
    i = i + 1
  }
  if blobs.is_empty() {
    return Ok(b"")
  }
  let mut total = 0
  for b in blobs {
    total = total + 4 + b.length()
  }
  let arr : Array[Byte] = Array::make(total, b'\x00')
  let mut o = 0
  for b in blobs {
    let n = b.length()
    arr[o] = n.land(0xff).to_byte()
    arr[o + 1] = (n >> 8).land(0xff).to_byte()
    arr[o + 2] = (n >> 16).land(0xff).to_byte()
    arr[o + 3] = (n >> 24).land(0xff).to_byte()
    o = o + 4
    for j in 0..<n {
      arr[o + j] = b[j]
    }
    o = o + n
  }
  Ok(Bytes::from_array(arr[:]))
}

///|
/// Capability contract of `db` (session-isolated SQLite handles, cursors,
/// streaming blobs, and async completion queue).
pub fn db_cap_table() -> @cap_table.CapTable[DbSessionHost] {
  @cap_table.CapTable::new(
    "db",
    doc="Session-scoped SQLite database handles, streaming cursors, and async completion packets.",
    [
      @cap_table.OpSpec::new("setKey", args=[("key", Str)], ret=Void, fn(
        h,
        args,
      ) {
        h.set_key(@HostValue.arg_str(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new("open", args=[("name", Str)], ret=Int, fn(
        h,
        args,
      ) {
        Ok(Int(h.open(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new("close", args=[("handle", Int)], ret=Void, fn(
        h,
        args,
      ) {
        h.close(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new(
        "exec",
        args=[("handle", Int), ("sql", Str)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.exec(@cap_table.arg_int(args, 0), @HostValue.arg_str(args, 1)),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "query",
        args=[("handle", Int), ("sql", Str), ("paramsJson", Opt(Str))],
        variadic_tail=Some(Bytes),
        ret=Str,
        fn(h, args) {
          match pack_db_input_blobs(args, 3) {
            Err(e) => Err(@HostValue.HostError::bad_args(e))
            Ok(blobs) =>
              Ok(
                Str(
                  h.query_with_blobs(
                    @cap_table.arg_int(args, 0),
                    @HostValue.arg_str(args, 1),
                    @cap_table.arg_opt_str(args, 2).unwrap_or(""),
                    blobs,
                  ),
                ),
              )
          }
        },
      ),
      @cap_table.OpSpec::new("lastError", args=[("handle", Int)], ret=Str, fn(
        h,
        args,
      ) {
        Ok(Str(h.last_error(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "cursorOpen",
        args=[("handle", Int), ("sql", Str), ("paramsJson", Opt(Str))],
        variadic_tail=Some(Bytes),
        ret=Int,
        fn(h, args) {
          match pack_db_input_blobs(args, 3) {
            Err(e) => Err(@HostValue.HostError::bad_args(e))
            Ok(blobs) =>
              Ok(
                Int(
                  h.cursor_open_with_blobs(
                    @cap_table.arg_int(args, 0),
                    @HostValue.arg_str(args, 1),
                    @cap_table.arg_opt_str(args, 2).unwrap_or(""),
                    blobs,
                  ),
                ),
              )
          }
        },
      ),
      @cap_table.OpSpec::new("cursorNext", args=[("cursor", Int)], ret=Str, fn(
        h,
        args,
      ) {
        Ok(Str(h.cursor_next(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new("cursorClose", args=[("cursor", Int)], ret=Void, fn(
        h,
        args,
      ) {
        h.cursor_close(@cap_table.arg_int(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new(
        "takeBlobBytes",
        args=[("handle", Int), ("blobId", Int)],
        ret=Bytes,
        fn(h, args) {
          match
            h.take_blob_bytes(
              @cap_table.arg_int(args, 0),
              @cap_table.arg_int(args, 1),
            ) {
            Some(b) => Ok(ExternalBytes(b))
            None =>
              Err(
                @HostValue.HostError::internal("db result blob transfer failed"),
              )
          }
        },
      ),
      @cap_table.OpSpec::new(
        "submit",
        args=[
          ("op", Int),
          ("handle", Int),
          ("cursor", Int),
          ("sql", Str),
          ("paramsJson", Opt(Str)),
        ],
        variadic_tail=Some(Bytes),
        ret=Int,
        fn(h, args) {
          match pack_db_input_blobs(args, 5) {
            Err(e) => Err(@HostValue.HostError::bad_args(e))
            Ok(blobs) =>
              Ok(
                Int(
                  h.submit(
                    @cap_table.arg_int(args, 0),
                    @cap_table.arg_int(args, 1),
                    @cap_table.arg_int(args, 2),
                    @HostValue.arg_str(args, 3),
                    @cap_table.arg_opt_str(args, 4).unwrap_or(""),
                    blobs~,
                  ),
                ),
              )
          }
        },
      ),
      @cap_table.OpSpec::new("poll", ret=Opt(Bytes), fn(h, _args) {
        match h.poll() {
          Some(pkt) => Ok(ExternalBytes(pkt))
          None => Ok(Undef)
        }
      }),
      @cap_table.OpSpec::new("cancel", args=[("jobId", Int)], ret=Bool, fn(
        h,
        args,
      ) {
        Ok(Bool(h.cancel(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new("completionWake", ret=Bool, fn(h, _args) {
        Ok(Bool(h.completion_driven()))
      }),
    ],
  )
}

///|
/// Package the `db` capability for `CapSession::mount` or Hermes
/// `extension_of`. Defaults to `MemorySqliteDriver` when `driver` is `None`.
pub fn db_cap_mount(
  driver~ : &SqliteDriver? = None,
  data_dir~ : String? = None,
  ensure_dir~ : ((String) -> Unit)? = None,
) -> @cap_mount.CapMount[DbSessionHost] {
  @cap_mount.CapMount::new(
    db_cap_table(),
    make_host=fn() {
      let drv : &SqliteDriver = match driver {
        Some(d) => d
        None => MemorySqliteDriver::new()
      }
      DbSessionHost::new(drv, dir=data_dir, ensure_dir~)
    },
    has_pending=fn(db) { db.ready() },
    on_reload=Keep,
    destroy=fn(db) { db.close_all() },
  )
}
