///|
/// Bounded owned completion layout (`HLT1`) shared across capability hosts.

///|
fn cap_result_u32(bytes : Bytes, at : Int32) -> Int32 {
  bytes[at]
  .to_int()
  .lor(bytes[at + 1].to_int() << 8)
  .lor(bytes[at + 2].to_int() << 16)
  .lor(bytes[at + 3].to_int() << 24)
}

///|
/// Validate and decode the UTF-8 metadata header of an `HLT1` capability packet.
pub fn capability_result_metadata(packet : Bytes) -> Result[String, String] {
  if packet.length() < 12 || cap_result_u32(packet, 0) != 0x31544c48 {
    return Err("invalid capability result header")
  }
  let n = cap_result_u32(packet, 4)
  let count = cap_result_u32(packet, 8)
  if n < 0 ||
    n > 16 * 1024 * 1024 ||
    count < 0 ||
    count > 64 ||
    n > packet.length() - 12 {
    return Err("invalid capability result bounds")
  }
  let mut at = 12 + n
  let mut total = 0
  for i = 0; i < count; i = i + 1 {
    if at > packet.length() - 4 {
      return Err("truncated capability result")
    }
    let size = cap_result_u32(packet, at)
    at = at + 4
    if size < 0 ||
      size > 1024 * 1024 ||
      size > packet.length() - at ||
      total + size > 8 * 1024 * 1024 {
      return Err("invalid capability blob bounds")
    }
    total = total + size
    at = at + size
  }
  if at != packet.length() {
    return Err("trailing capability result bytes")
  }
  Ok(@utf8.decode_lossy(packet[12:12 + n].to_owned()))
}

///|
/// Snapshot one raw blob for direct native consumers; no borrowed worker memory.
pub fn capability_result_blob(
  packet : Bytes,
  index : Int32,
) -> Result[Bytes, String] {
  match capability_result_metadata(packet) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let count = cap_result_u32(packet, 8)
  if index < 0 || index >= count {
    return Err("invalid capability blob index")
  }
  let mut at = 12 + cap_result_u32(packet, 4)
  for i = 0; i < count; i = i + 1 {
    let size = cap_result_u32(packet, at)
    at = at + 4
    if i == index {
      return Ok(packet[at:at + size].to_owned())
    }
    at = at + size
  }
  Err("invalid capability blob index")
}

///|
pub fn capability_result_pack(metadata : String, blobs : Array[Bytes]) -> Bytes {
  let text = @utf8.encode(metadata)
  let mut size = 12 + text.length() + 4 * blobs.length()
  for blob in blobs {
    size = size + blob.length()
  }
  let out : Array[Byte] = Array::make(size, b'\x00')
  out[0] = b'H'
  out[1] = b'L'
  out[2] = b'T'
  out[3] = b'1'
  let put = fn(at : Int32, value : Int32) {
    for i = 0; i < 4; i = i + 1 {
      out[at + i] = (value >> (i * 8)).land(255).to_byte()
    }
  }
  put(4, text.length())
  put(8, blobs.length())
  for i = 0; i < text.length(); i = i + 1 {
    out[12 + i] = text[i]
  }
  let mut at = 12 + text.length()
  for blob in blobs {
    put(at, blob.length())
    at = at + 4
    for i = 0; i < blob.length(); i = i + 1 {
      out[at + i] = blob[i]
    }
    at = at + blob.length()
  }
  Bytes::from_array(out[:])
}
