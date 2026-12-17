///|
fn read_f64_le(bytes : Bytes, off : Int32) -> Double {
  let lo = bytes[off].to_uint64() |
    (bytes[off + 1].to_uint64() << 8) |
    (bytes[off + 2].to_uint64() << 16) |
    (bytes[off + 3].to_uint64() << 24)
  let hi = bytes[off + 4].to_uint64() |
    (bytes[off + 5].to_uint64() << 8) |
    (bytes[off + 6].to_uint64() << 16) |
    (bytes[off + 7].to_uint64() << 24)
  (lo | (hi << 32)).reinterpret_as_double()
}

///|
/// Execute a packed Float64Array audio command stream in a single JSI crossing:
/// - op 1: connectNode(ctx, src, dst, src_out, dst_in)         [6 doubles]
/// - op 2: disconnectNode(ctx, src, dst, src_out, dst_in)      [6 doubles]
/// - op 3: setNodePropNum(ctx, node, str_idx, value)           [5 doubles]
/// - op 4: paramSchedule(ctx, node, str_idx, kind, v, t, tc)   [8 doubles]
/// - op 5: startNode(ctx, node, when, offset, duration)        [6 doubles]
/// - op 6: stopNode(ctx, node, when)                           [4 doubles]
pub fn execute_audio_command_batch(
  audio_host : &AudioGraphDriver,
  stream : Bytes,
  strings_json : String,
) -> Int32 {
  let count = stream.length() / 8
  if count <= 0 {
    return 0
  }
  let strings : Array[String] = []
  if strings_json != "" {
    let parsed : Json? = Some(@json.parse(strings_json)) catch { _ => None }
    match parsed {
      Some(Array(items)) =>
        for item in items {
          match item {
            String(s) => strings.push(s)
            _ => strings.push("")
          }
        }
      _ => ()
    }
  }
  let str_at = fn(idx : Int32) -> String {
    if idx >= 0 && idx < strings.length() {
      strings[idx]
    } else {
      ""
    }
  }
  let mut i = 0
  let mut applied = 0
  while i < count {
    let op = read_f64_le(stream, i * 8).to_int()
    match op {
      1 => {
        if i + 6 > count {
          break
        }
        ignore(
          audio_host.connect_node(
            read_f64_le(stream, (i + 1) * 8).to_int(),
            read_f64_le(stream, (i + 2) * 8).to_int(),
            read_f64_le(stream, (i + 3) * 8).to_int(),
            read_f64_le(stream, (i + 4) * 8).to_int(),
            read_f64_le(stream, (i + 5) * 8).to_int(),
          ),
        )
        i += 6
        applied += 1
      }
      2 => {
        if i + 6 > count {
          break
        }
        ignore(
          audio_host.disconnect_node(
            read_f64_le(stream, (i + 1) * 8).to_int(),
            read_f64_le(stream, (i + 2) * 8).to_int(),
            read_f64_le(stream, (i + 3) * 8).to_int(),
            read_f64_le(stream, (i + 4) * 8).to_int(),
            read_f64_le(stream, (i + 5) * 8).to_int(),
          ),
        )
        i += 6
        applied += 1
      }
      3 => {
        if i + 5 > count {
          break
        }
        ignore(
          audio_host.set_node_prop_num(
            read_f64_le(stream, (i + 1) * 8).to_int(),
            read_f64_le(stream, (i + 2) * 8).to_int(),
            str_at(read_f64_le(stream, (i + 3) * 8).to_int()),
            read_f64_le(stream, (i + 4) * 8),
          ),
        )
        i += 5
        applied += 1
      }
      4 => {
        if i + 8 > count {
          break
        }
        ignore(
          audio_host.param_schedule(
            read_f64_le(stream, (i + 1) * 8).to_int(),
            read_f64_le(stream, (i + 2) * 8).to_int(),
            str_at(read_f64_le(stream, (i + 3) * 8).to_int()),
            read_f64_le(stream, (i + 4) * 8).to_int(),
            read_f64_le(stream, (i + 5) * 8),
            read_f64_le(stream, (i + 6) * 8),
            read_f64_le(stream, (i + 7) * 8),
            b""[:],
          ),
        )
        i += 8
        applied += 1
      }
      5 => {
        if i + 6 > count {
          break
        }
        ignore(
          audio_host.start_node(
            read_f64_le(stream, (i + 1) * 8).to_int(),
            read_f64_le(stream, (i + 2) * 8).to_int(),
            read_f64_le(stream, (i + 3) * 8),
            read_f64_le(stream, (i + 4) * 8),
            read_f64_le(stream, (i + 5) * 8),
          ),
        )
        i += 6
        applied += 1
      }
      6 => {
        if i + 4 > count {
          break
        }
        ignore(
          audio_host.stop_node(
            read_f64_le(stream, (i + 1) * 8).to_int(),
            read_f64_le(stream, (i + 2) * 8).to_int(),
            read_f64_le(stream, (i + 3) * 8),
          ),
        )
        i += 4
        applied += 1
      }
      _ => break
    }
  }
  applied
}
