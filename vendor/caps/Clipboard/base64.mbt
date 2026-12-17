///|
fn base64_value(c : Char) -> Int32? {
  match c {
    'A'..<='Z' => Some(c.to_int() - 'A'.to_int())
    'a'..<='z' => Some(c.to_int() - 'a'.to_int() + 26)
    '0'..<='9' => Some(c.to_int() - '0'.to_int() + 52)
    '+' => Some(62)
    '/' => Some(63)
    _ => None
  }
}

///|
/// Trailing `=` dropped, characters outside the alphabet skipped.
pub fn decode_base64(text : String) -> Bytes {
  let chars = text.iter().collect()
  while chars.last() == Some('=') {
    chars.pop() |> ignore
  }
  let out : Array[Byte] = []
  let mut bits = 0
  let mut value = 0
  for c in chars {
    guard base64_value(c) is Some(v) else { continue }
    value = ((value << 6) | v) & 0xffffff
    bits += 6
    if bits >= 8 {
      bits -= 8
      out.push(((value >> bits) & 0xff).to_byte())
    }
  }
  Bytes::from_array(out)
}

///|
/// Payload after the comma in a `data:` URI, or empty bytes.
pub fn bytes_from_data_uri(uri : String) -> Bytes {
  match uri.find(",") {
    None => Bytes::make(0, b'\x00')
    Some(comma) => decode_base64(uri.clamped_view(start=comma + 1).to_owned())
  }
}
