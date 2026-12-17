///|
fn decode_fs_write_payload(
  args : Array[@HostValue.HostArg],
  idx : Int32,
) -> Result[Bytes, String] {
  match args.get(idx) {
    Some(Bytes(b)) => Ok(b)
    Some(Str(s)) => {
      let parsed = Some(@json.parse(s)) catch { _ => None }
      match parsed {
        Some(String(decoded)) => Ok(@utf8.encode(decoded))
        _ => Ok(@utf8.encode(s))
      }
    }
    _ => Err("malformed payload")
  }
}

///|
fn arg_bool_or_false(args : Array[@HostValue.HostArg], idx : Int32) -> Bool {
  match args.get(idx) {
    Some(Bool(b)) => b
    Some(Number(n)) => n != 0.0
    _ => false
  }
}

///|
/// Capability contract of `fs` (sandboxed VFS/native-disk file operations,
/// file descriptors, and async packet completion queue).
pub fn fs_cap_table() -> @cap_table.CapTable[SessionFsHost] {
  @cap_table.CapTable::new(
    "fs",
    doc="Session-isolated sandboxed filesystem, descriptor table, and async I/O queue.",
    [
      @cap_table.OpSpec::new(
        "read",
        args=[("path", Str), ("offset", Opt(Int53)), ("maxBytes", Opt(Int))],
        ret=Str,
        fn(h, args) {
          let p = @HostValue.arg_str(args, 0)
          let off = @cap_table.arg_int64(args, 1)
          let max = @cap_table.arg_int(args, 2)
          match h.read_chunk(p, off, max) {
            Ok((slice, total, eof)) =>
              Ok(
                Str(
                  "{\"data\":{\"$b64\":" +
                  fs_json_quote(fs_b64_encode(slice)) +
                  "},\"size\":\{total},\"eof\":\{eof}}",
                ),
              )
            Err(e) => Ok(Str("{\"error\":" + fs_json_quote(e) + "}"))
          }
        },
      ),
      @cap_table.OpSpec::new(
        "readBytes",
        args=[("path", Str), ("offset", Opt(Int53)), ("maxBytes", Opt(Int))],
        ret=Bytes,
        fn(h, args) {
          let p = @HostValue.arg_str(args, 0)
          let off = @cap_table.arg_int64(args, 1)
          let max = @cap_table.arg_int(args, 2)
          match h.read_chunk(p, off, max) {
            Ok((slice, _, _)) => Ok(ExternalBytes(slice))
            Err(e) => Err(@HostValue.HostError::internal(e))
          }
        },
      ),
      @cap_table.OpSpec::new(
        "write",
        args=[("path", Str), ("data", Opt(BytesOrStr)), ("mode", Opt(Int))],
        ret=Int,
        fn(h, args) {
          match decode_fs_write_payload(args, 1) {
            Err(e) => {
              h.last_error = e
              Ok(Int(1))
            }
            Ok(b) =>
              Ok(
                Int(
                  h.write(
                    @HostValue.arg_str(args, 0),
                    b,
                    @cap_table.arg_int(args, 2),
                  ),
                ),
              )
          }
        },
      ),
      @cap_table.OpSpec::new("stat", args=[("path", Str)], ret=Str, fn(
        h,
        args,
      ) {
        Ok(Str(h.stat_json(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "list",
        args=[("path", Str), ("limit", Opt(Int))],
        ret=Str,
        fn(h, args) {
          Ok(
            Str(
              h.list_json(
                @HostValue.arg_str(args, 0),
                @cap_table.arg_int(args, 1),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("mkdir", args=[("path", Str)], ret=Int, fn(
        h,
        args,
      ) {
        Ok(Int(h.mkdir(@HostValue.arg_str(args, 0))))
      }),
      @cap_table.OpSpec::new(
        "remove",
        args=[("path", Str), ("recursive", Opt(Bool))],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.remove(@HostValue.arg_str(args, 0), arg_bool_or_false(args, 1)),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "rename",
        args=[("from", Str), ("to", Str)],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.rename(@HostValue.arg_str(args, 0), @HostValue.arg_str(args, 1)),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("usage", ret=Str, fn(h, _args) {
        Ok(Str(h.usage_json()))
      }),
      @cap_table.OpSpec::new("lastError", ret=Str, fn(h, _args) {
        Ok(Str(h.last_error))
      }),
      @cap_table.OpSpec::new(
        "open",
        args=[("path", Str), ("mode", Opt(Str))],
        ret=Int,
        fn(h, args) {
          Ok(
            Int(
              h.open_fd(
                @HostValue.arg_str(args, 0),
                @cap_table.arg_opt_str(args, 1).unwrap_or(""),
              ),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new("close", args=[("fd", Int)], ret=Int, fn(h, args) {
        Ok(Int(h.close_fd(@cap_table.arg_int(args, 0))))
      }),
      @cap_table.OpSpec::new("asyncBackend", ret=Str, fn(_h, _args) {
        Ok(Str("native-disk"))
      }),
      @cap_table.OpSpec::new("completionWake", ret=Bool, fn(_h, _args) {
        Ok(Bool(true))
      }),
      @cap_table.OpSpec::new("cancelAsync", args=[("id", Opt(Int))], ret=Bool, fn(
        _h,
        _args,
      ) {
        Ok(Bool(false))
      }),
      @cap_table.OpSpec::new(
        "readAllAsync",
        args=[("path", Opt(Str)), ("maxBytes", Opt(Int))],
        ret=Int,
        fn(h, _args) {
          h.last_error = "readAll async unsupported"
          Ok(Int(0))
        },
      ),
      @cap_table.OpSpec::new(
        "readAsync",
        args=[("path", Str), ("offset", Opt(Int53)), ("maxBytes", Opt(Int))],
        ret=Int,
        fn(h, args) {
          let id = h.next_id
          h.next_id = id + 1
          let p = @HostValue.arg_str(args, 0)
          let off = @cap_table.arg_int64(args, 1)
          let max = @cap_table.arg_int(args, 2)
          match h.read_chunk(p, off, max) {
            Ok((slice, _tot, eof)) => {
              let meta = "{\"id\":\{id},\"op\":\"read\",\"ok\":true,\"data\":{\"$raw\":0,\"$n\":\{slice.length()}},\"eof\":\{eof}}"
              h.push_packet(meta, [slice])
            }
            Err(e) =>
              h.push_packet(
                "{\"id\":\{id},\"op\":\"read\",\"ok\":false,\"error\":" +
                fs_json_quote(e) +
                "}",
                [],
              )
          }
          Ok(Int(id))
        },
      ),
      @cap_table.OpSpec::new(
        "writeAsync",
        args=[("path", Str), ("data", Opt(BytesOrStr)), ("mode", Opt(Int))],
        ret=Int,
        fn(h, args) {
          let id = h.next_id
          h.next_id = id + 1
          match decode_fs_write_payload(args, 1) {
            Err(e) => {
              h.last_error = e
              h.push_packet(
                "{\"id\":\{id},\"op\":\"write\",\"ok\":false,\"error\":" +
                fs_json_quote(e) +
                "}",
                [],
              )
            }
            Ok(b) => {
              let rc = h.write(
                @HostValue.arg_str(args, 0),
                b,
                @cap_table.arg_int(args, 2),
              )
              if rc == 0 {
                h.push_packet(
                  "{\"id\":\{id},\"op\":\"write\",\"ok\":true,\"value\":null}",
                  [],
                )
              } else {
                h.push_packet(
                  "{\"id\":\{id},\"op\":\"write\",\"ok\":false,\"error\":" +
                  fs_json_quote(h.last_error) +
                  "}",
                  [],
                )
              }
            }
          }
          Ok(Int(id))
        },
      ),
      @cap_table.OpSpec::new("statAsync", args=[("path", Str)], ret=Int, fn(
        h,
        args,
      ) {
        let id = h.next_id
        h.next_id = id + 1
        let st = h.stat_json(@HostValue.arg_str(args, 0))
        if st.contains("\"error\"") {
          h.push_packet(
            "{\"id\":\{id},\"op\":\"stat\",\"ok\":false,\"error\":\"not found\"}",
            [],
          )
        } else {
          h.push_packet(
            "{\"id\":\{id},\"op\":\"stat\",\"ok\":true,\"value\":\{st}}",
            [],
          )
        }
        Ok(Int(id))
      }),
      @cap_table.OpSpec::new(
        "listAsync",
        args=[("path", Str), ("limit", Opt(Int))],
        ret=Int,
        fn(h, args) {
          let id = h.next_id
          h.next_id = id + 1
          let ls = h.list_json(
            @HostValue.arg_str(args, 0),
            @cap_table.arg_int(args, 1),
          )
          if ls.contains("\"error\"") {
            h.push_packet(
              "{\"id\":\{id},\"op\":\"list\",\"ok\":false,\"error\":\"not found\"}",
              [],
            )
          } else {
            h.push_packet(
              "{\"id\":\{id},\"op\":\"list\",\"ok\":true,\"value\":\{ls}}",
              [],
            )
          }
          Ok(Int(id))
        },
      ),
      @cap_table.OpSpec::new("mkdirAsync", args=[("path", Str)], ret=Int, fn(
        h,
        args,
      ) {
        let id = h.next_id
        h.next_id = id + 1
        if h.mkdir(@HostValue.arg_str(args, 0)) == 0 {
          h.push_packet(
            "{\"id\":\{id},\"op\":\"mkdir\",\"ok\":true,\"value\":null}",
            [],
          )
        } else {
          h.push_packet(
            "{\"id\":\{id},\"op\":\"mkdir\",\"ok\":false,\"error\":" +
            fs_json_quote(h.last_error) +
            "}",
            [],
          )
        }
        Ok(Int(id))
      }),
      @cap_table.OpSpec::new(
        "removeAsync",
        args=[("path", Str), ("recursive", Opt(Bool))],
        ret=Int,
        fn(h, args) {
          let id = h.next_id
          h.next_id = id + 1
          if h.remove(@HostValue.arg_str(args, 0), arg_bool_or_false(args, 1)) ==
            0 {
            h.push_packet(
              "{\"id\":\{id},\"op\":\"remove\",\"ok\":true,\"value\":null}",
              [],
            )
          } else {
            h.push_packet(
              "{\"id\":\{id},\"op\":\"remove\",\"ok\":false,\"error\":" +
              fs_json_quote(h.last_error) +
              "}",
              [],
            )
          }
          Ok(Int(id))
        },
      ),
      @cap_table.OpSpec::new(
        "renameAsync",
        args=[("from", Str), ("to", Str)],
        ret=Int,
        fn(h, args) {
          let id = h.next_id
          h.next_id = id + 1
          if h.rename(@HostValue.arg_str(args, 0), @HostValue.arg_str(args, 1)) ==
            0 {
            h.push_packet(
              "{\"id\":\{id},\"op\":\"rename\",\"ok\":true,\"value\":null}",
              [],
            )
          } else {
            h.push_packet(
              "{\"id\":\{id},\"op\":\"rename\",\"ok\":false,\"error\":" +
              fs_json_quote(h.last_error) +
              "}",
              [],
            )
          }
          Ok(Int(id))
        },
      ),
      @cap_table.OpSpec::new("usageAsync", ret=Int, fn(h, _args) {
        let id = h.next_id
        h.next_id = id + 1
        let u = h.usage_json()
        h.push_packet(
          "{\"id\":\{id},\"op\":\"stat\",\"ok\":true,\"value\":\{u}}",
          [],
        )
        Ok(Int(id))
      }),
      @cap_table.OpSpec::new("poll", ret=Opt(Bytes), fn(h, _args) {
        match h.poll_packet() {
          Some(pkt) => Ok(ExternalBytes(pkt))
          None => Ok(Undef)
        }
      }),
      @cap_table.OpSpec::new(
        "readInto",
        args=[("path", Str), ("offset", Opt(Int53)), ("dest", Bytes)],
        ret=Str,
        doc="Read a chunk of `path` starting at non-negative byte `offset` into mutable `dest`.",
        output_arg=2,
        fn(h, args) {
          let p = @HostValue.arg_str(args, 0)
          let off = @cap_table.arg_int64(args, 1)
          match @cap_table.active_output_buffer() {
            Some(out) => {
              let cap = match (out.byte_length)() {
                Ok(n) => if n < 0 { 0 } else { n }
                Err(e) =>
                  return Err(
                    @HostValue.HostError::bad_args(
                      "fs.readInto: argument 3 (dest) \{e}",
                    ),
                  )
              }
              match h.read_chunk(p, off, cap) {
                Ok((slice, total, eof)) =>
                  match (out.write)(slice) {
                    Ok(written) =>
                      Ok(
                        Str(
                          "{\"n\":\{written},\"size\":\{total},\"eof\":\{eof}}",
                        ),
                      )
                    Err(e) =>
                      Err(
                        @HostValue.HostError::bad_args(
                          "fs.readInto: argument 3 (dest) \{e}",
                        ),
                      )
                  }
                Err(e) => Ok(Str("{\"error\":" + fs_json_quote(e) + "}"))
              }
            }
            None => Ok(Str("{\"error\":\"output buffer unavailable\"}"))
          }
        },
      ),
    ],
  )
}

///|
/// Package the `fs` capability for `CapSession::mount` or Hermes `extension_of`.
pub fn fs_cap_mount(
  data_dir~ : String? = None,
  fs_root~ : String? = None,
  fs_disk~ : FsDiskOps? = None,
) -> @cap_mount.CapMount[SessionFsHost] {
  @cap_mount.CapMount::new(
    fs_cap_table(),
    make_host=fn() { SessionFsHost::new(data_dir, fs_root, fs_disk) },
    has_pending=fn(h) { h.ready() },
    on_reload=Keep,
    destroy=fn(_) { () },
  )
}
