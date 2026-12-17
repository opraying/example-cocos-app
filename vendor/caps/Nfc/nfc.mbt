///|
/// Portable NFC capability contract & full pure-MoonBit NFC Forum NDEF binary codec
/// (`supported_targets = "native+js"`, zero C stubs).
///
/// Maps to `CoreNFC` (`NFCNDEFReaderSession` / `NFCTagReaderSession`) on Apple,
/// `android.nfc` (`NfcAdapter` / `Ndef` / `IsoDep`) on Android,
/// `Windows.Networking.Proximity` on Windows, PC/SC (`libpcsclite`) on Linux,
/// and Web NFC (`NDEFReader`) on Web.

///|
#derive(Eq, Debug)
pub(all) enum NdefRecordKind {
  Empty
  Text(String, String)
  Uri(String)
  Mime(String, Bytes)
  External(String, Bytes)
}

///|
/// NFC Forum RTD-URI Identifier Code Table (`0x00..=0x23`).
let ndef_uri_prefixes : FixedArray[String] = [
  "", // 0x00: N/A (no prepending)
   "http://www.", // 0x01
   "https://www.", // 0x02
   "http://", // 0x03
   "https://", // 0x04
   "tel:", // 0x05
   "mailto:", // 0x06
   "ftp://anonymous:anonymous@", // 0x07
   "ftp://ftp.", // 0x08
   "ftps://", // 0x09
   "sftp://", // 0x0A
   "smb://", // 0x0B
   "nfs://", // 0x0C
   "ftp://", // 0x0D
   "dav://", // 0x0E
   "news:", // 0x0F
   "telnet://", // 0x10
   "imap:", // 0x11
   "rtsp://", // 0x12
   "urn:", // 0x13
   "pop:", // 0x14
   "sip:", // 0x15
   "sips:", // 0x16
   "tftp:", // 0x17
   "btspp://", // 0x18
   "btl2cap://", // 0x19
   "btgoep://", // 0x1A
   "tcpobex://", // 0x1B
   "irdaobex://", // 0x1C
   "file://", // 0x1D
   "urn:epc:id:", // 0x1E
   "urn:epc:tag:", // 0x1F
   "urn:epc:pat:", // 0x20
   "urn:epc:raw:", // 0x21
   "urn:epc:", // 0x22
   "urn:nfc:", // 0x23
]

///|
fn match_uri_prefix(uri : String) -> (Int32, String) {
  let mut best_code : Int32 = 0
  let mut best_len : Int32 = 0
  for code = 1; code < ndef_uri_prefixes.length(); code = code + 1 {
    let prefix = ndef_uri_prefixes[code]
    let plen = prefix.length()
    if plen > best_len && uri.has_prefix(prefix) {
      best_code = code
      best_len = plen
    }
  }
  if best_code == 0 {
    (0, uri)
  } else {
    let rest = uri[best_len:].to_owned()
    (best_code, rest)
  }
}

///|
fn push_bytes(out : Array[Byte], src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    out.push(src[i])
  }
}

///|
fn encode_single_record(
  out : Array[Byte],
  record : NdefRecordKind,
  is_first : Bool,
  is_last : Bool,
) -> Unit {
  let (tnf, type_bytes, payload_bytes) : (Int32, Bytes, Bytes) = match record {
    Empty => (0x00, b"", b"")
    Text(lang, text) => {
      let lang_raw = @utf8.encode(lang)
      let lang_len = if lang_raw.length() > 63 { 63 } else { lang_raw.length() }
      let text_raw = @utf8.encode(text)
      let payload : Array[Byte] = []
      // Status byte: bit 7 = 0 (UTF-8), bits 5..0 = language code length
      payload.push((lang_len & 0x3F).to_byte())
      for i = 0; i < lang_len; i = i + 1 {
        payload.push(lang_raw[i])
      }
      push_bytes(payload, text_raw)
      (0x01, b"T", Bytes::from_array(payload))
    }
    Uri(uri) => {
      let (prefix_code, remainder) = match_uri_prefix(uri)
      let rem_raw = @utf8.encode(remainder)
      let payload : Array[Byte] = []
      payload.push(prefix_code.to_byte())
      push_bytes(payload, rem_raw)
      (0x01, b"U", Bytes::from_array(payload))
    }
    Mime(mime_type, data) => (0x02, @utf8.encode(mime_type), data)
    External(ext_type, data) => (0x04, @utf8.encode(ext_type), data)
  }
  let type_len = type_bytes.length()
  let payload_len = payload_bytes.length()
  let short_record = payload_len <= 255
  let mut flags = tnf & 0x07
  if is_first {
    flags = flags | 0x80 // MB
  }
  if is_last {
    flags = flags | 0x40 // ME
  }
  if short_record {
    flags = flags | 0x10 // SR
  }
  out.push(flags.to_byte())
  out.push((type_len & 0xFF).to_byte())
  if short_record {
    out.push((payload_len & 0xFF).to_byte())
  } else {
    out.push(((payload_len >> 24) & 0xFF).to_byte())
    out.push(((payload_len >> 16) & 0xFF).to_byte())
    out.push(((payload_len >> 8) & 0xFF).to_byte())
    out.push((payload_len & 0xFF).to_byte())
  }
  push_bytes(out, type_bytes)
  push_bytes(out, payload_bytes)
}

///|
/// Encodes a sequence of `NdefRecordKind` values into an NFC Forum NDEF binary message.
pub fn encode_ndef_message(records : Array[NdefRecordKind]) -> Bytes {
  let count = records.length()
  if count == 0 {
    return b""
  }
  let out : Array[Byte] = []
  for i = 0; i < count; i = i + 1 {
    encode_single_record(out, records[i], i == 0, i == count - 1)
  }
  Bytes::from_array(out)
}

///|
fn slice_bytes(src : Bytes, start : Int32, len : Int32) -> Bytes {
  let arr : Array[Byte] = Array::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    arr[i] = src[start + i]
  }
  Bytes::from_array(arr)
}

///|
fn decode_utf8_strict(data : BytesView) -> Result[String, String] {
  Ok(@utf8.decode(data)) catch {
    _ => Err("invalid UTF-8 sequence in NDEF record")
  }
}

///|
/// Decodes an NFC Forum NDEF binary message into `Array[NdefRecordKind]`.
pub fn decode_ndef_message(
  raw : Bytes,
) -> Result[Array[NdefRecordKind], String] {
  let total = raw.length()
  if total == 0 {
    return Ok([])
  }
  let records : Array[NdefRecordKind] = []
  let mut pos : Int32 = 0
  let mut saw_end = false
  while pos < total {
    if pos + 2 > total {
      return Err("truncated NDEF record header at offset \{pos}")
    }
    let flags = raw[pos].to_int()
    let mb = (flags & 0x80) != 0
    let me = (flags & 0x40) != 0
    let cf = (flags & 0x20) != 0
    let sr = (flags & 0x10) != 0
    let il = (flags & 0x08) != 0
    let tnf = flags & 0x07
    if records.length() == 0 && !mb {
      return Err("first NDEF record missing MB flag")
    }
    if records.length() > 0 && mb {
      return Err("unexpected MB flag on non-first NDEF record")
    }
    if cf {
      return Err("chunked NDEF records (CF=1) are not supported")
    }
    let type_len = raw[pos + 1].to_int()
    pos += 2
    let payload_len : Int32 = if sr {
      if pos + 1 > total {
        return Err("truncated NDEF short payload length")
      }
      let l = raw[pos].to_int()
      pos += 1
      l
    } else {
      if pos + 4 > total {
        return Err("truncated NDEF 32-bit payload length")
      }
      let b0 = raw[pos].to_int()
      let b1 = raw[pos + 1].to_int()
      let b2 = raw[pos + 2].to_int()
      let b3 = raw[pos + 3].to_int()
      if (b0 & 0x80) != 0 {
        return Err("NDEF payload length exceeds Int32 range")
      }
      pos += 4
      (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
    }
    let id_len : Int32 = if il {
      if pos + 1 > total {
        return Err("truncated NDEF ID length")
      }
      let l = raw[pos].to_int()
      pos += 1
      l
    } else {
      0
    }
    if pos + type_len + id_len + payload_len > total {
      return Err("truncated NDEF record body at offset \{pos}")
    }
    let type_start = pos
    pos += type_len
    // Skip optional ID field
    pos += id_len
    let payload_start = pos
    pos += payload_len

    let record : NdefRecordKind = match tnf {
      0x00 =>
        if type_len != 0 || payload_len != 0 || id_len != 0 {
          return Err("NDEF Empty record must have zero type, id, and payload")
        } else {
          Empty
        }
      0x01 =>
        if type_len == 1 && raw[type_start] == b'T' {
          if payload_len < 1 {
            return Err("NDEF Text record missing status byte")
          }
          let status = raw[payload_start].to_int()
          let is_utf16 = (status & 0x80) != 0
          if is_utf16 {
            return Err("UTF-16 NDEF Text records are not supported")
          }
          let lang_len = status & 0x3F
          if 1 + lang_len > payload_len {
            return Err("NDEF Text language length exceeds payload")
          }
          let lang = match
            decode_utf8_strict(
              raw[payload_start + 1:payload_start + 1 + lang_len],
            ) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          let text = match
            decode_utf8_strict(
              raw[payload_start + 1 + lang_len:payload_start + payload_len],
            ) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Text(lang, text)
        } else if type_len == 1 && raw[type_start] == b'U' {
          if payload_len < 1 {
            return Err("NDEF URI record missing identifier code")
          }
          let code = raw[payload_start].to_int()
          if code >= ndef_uri_prefixes.length() {
            return Err("unknown NDEF URI prefix code: \{code}")
          }
          let suffix = match
            decode_utf8_strict(
              raw[payload_start + 1:payload_start + payload_len],
            ) {
            Ok(s) => s
            Err(e) => return Err(e)
          }
          Uri(ndef_uri_prefixes[code] + suffix)
        } else {
          return Err("unsupported NDEF Well-Known Type")
        }
      0x02 => {
        let mime_type = match
          decode_utf8_strict(raw[type_start:type_start + type_len]) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        Mime(mime_type, slice_bytes(raw, payload_start, payload_len))
      }
      0x03 => {
        let abs_uri = match
          decode_utf8_strict(raw[type_start:type_start + type_len]) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        Uri(abs_uri)
      }
      0x04 => {
        let ext_type = match
          decode_utf8_strict(raw[type_start:type_start + type_len]) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        External(ext_type, slice_bytes(raw, payload_start, payload_len))
      }
      _ => return Err("unsupported NDEF TNF value: \{tnf}")
    }
    records.push(record)
    if me {
      saw_end = true
      break
    }
  }
  if !saw_end {
    return Err("NDEF message terminated without ME flag")
  }
  if pos != total {
    return Err("trailing bytes after NDEF ME record")
  }
  Ok(records)
}

///|
#derive(Eq, Debug)
pub(all) struct NfcTag {
  uid_hex : String
  techs : Array[String]
  records : Array[NdefRecordKind]
  writable : Bool
  max_bytes : Int32
}

///|
pub(open) trait NfcDriver {
  fn is_available(Self) -> Bool
  fn start_session(Self, String, (NfcTag) -> Unit) -> Bool
  fn stop_session(Self) -> Unit
  fn write_ndef(
    Self,
    String,
    Array[NdefRecordKind],
    (Result[Unit, String]) -> Unit,
  ) -> Unit
  fn transceive_apdu(Self, String, Bytes, (Result[Bytes, String]) -> Unit) -> Unit
}

///|
pub struct MemoryNfcDriver {
  priv available : Bool
  priv mut session_active : Bool
  priv mut alert_message : String
  priv mut tag_callback : ((NfcTag) -> Unit)?
  priv tags : Map[String, NfcTag]
  priv mut apdu_handler : ((String, Bytes) -> Result[Bytes, String])?
}

///|
pub fn MemoryNfcDriver::new(available~ : Bool = true) -> MemoryNfcDriver {
  {
    available,
    session_active: false,
    alert_message: "",
    tag_callback: None,
    tags: Map([]),
    apdu_handler: None,
  }
}

///|
pub fn MemoryNfcDriver::register_tag(
  self : MemoryNfcDriver,
  tag : NfcTag,
) -> Unit {
  self.tags.set(tag.uid_hex, tag)
}

///|
pub fn MemoryNfcDriver::tag_by_uid(
  self : MemoryNfcDriver,
  uid_hex : String,
) -> NfcTag? {
  self.tags.get(uid_hex)
}

///|
pub fn MemoryNfcDriver::is_session_active(self : MemoryNfcDriver) -> Bool {
  self.session_active
}

///|
pub fn MemoryNfcDriver::last_alert_message(self : MemoryNfcDriver) -> String {
  self.alert_message
}

///|
pub fn MemoryNfcDriver::set_apdu_handler(
  self : MemoryNfcDriver,
  handler : (String, Bytes) -> Result[Bytes, String],
) -> Unit {
  self.apdu_handler = Some(handler)
}

///|
/// Simulates bringing an NFC tag into the reader field. Stores/updates the tag
/// and delivers it to the active session callback if a session is running.
pub fn MemoryNfcDriver::simulate_tag_detected(
  self : MemoryNfcDriver,
  tag : NfcTag,
) -> Bool {
  self.tags.set(tag.uid_hex, tag)
  if !self.session_active {
    return false
  }
  match self.tag_callback {
    Some(cb) => {
      cb(tag)
      true
    }
    None => false
  }
}

///|
pub impl NfcDriver for MemoryNfcDriver with fn is_available(self) {
  self.available
}

///|
pub impl NfcDriver for MemoryNfcDriver with fn start_session(
  self,
  alert_message,
  on_tag,
) {
  if !self.available {
    return false
  }
  self.session_active = true
  self.alert_message = alert_message
  self.tag_callback = Some(on_tag)
  true
}

///|
pub impl NfcDriver for MemoryNfcDriver with fn stop_session(self) {
  self.session_active = false
  self.tag_callback = None
}

///|
pub impl NfcDriver for MemoryNfcDriver with fn write_ndef(
  self,
  uid_hex,
  records,
  on_result,
) {
  if !self.available {
    on_result(Err("nfc unavailable"))
    return
  }
  match self.tags.get(uid_hex) {
    None => on_result(Err("unknown nfc tag: \{uid_hex}"))
    Some(tag) => {
      if !tag.writable {
        on_result(Err("nfc tag is read-only: \{uid_hex}"))
        return
      }
      let encoded = encode_ndef_message(records)
      if encoded.length() > tag.max_bytes {
        on_result(
          Err(
            "ndef payload (\{encoded.length()}B) exceeds tag capacity (\{tag.max_bytes}B)",
          ),
        )
        return
      }
      self.tags.set(uid_hex, { ..tag, records: records.copy(), })
      on_result(Ok(()))
    }
  }
}

///|
pub impl NfcDriver for MemoryNfcDriver with fn transceive_apdu(
  self,
  uid_hex,
  apdu,
  on_result,
) {
  if !self.available {
    on_result(Err("nfc unavailable"))
    return
  }
  if !self.tags.contains(uid_hex) {
    on_result(Err("unknown nfc tag: \{uid_hex}"))
    return
  }
  if apdu.length() < 4 {
    on_result(Err("invalid ISO 7816-4 APDU: shorter than 4 bytes"))
    return
  }
  match self.apdu_handler {
    Some(handler) => on_result(handler(uid_hex, apdu))
    None => on_result(Ok(b"\x90\x00"))
  }
}

///|
pub struct NfcHost {
  priv driver : &NfcDriver
}

///|
pub fn[D : NfcDriver] NfcHost::new(driver : D) -> NfcHost {
  { driver, }
}

///|
pub fn NfcHost::new_dyn(driver : &NfcDriver) -> NfcHost {
  { driver, }
}

///|
pub fn NfcHost::is_available(self : NfcHost) -> Bool {
  self.driver.is_available()
}

///|
pub fn NfcHost::start_session(
  self : NfcHost,
  alert_message : String,
  on_tag : (NfcTag) -> Unit,
) -> Bool {
  self.driver.start_session(alert_message, on_tag)
}

///|
pub fn NfcHost::stop_session(self : NfcHost) -> Unit {
  self.driver.stop_session()
}

///|
pub fn NfcHost::write_ndef(
  self : NfcHost,
  uid_hex : String,
  records : Array[NdefRecordKind],
  on_result : (Result[Unit, String]) -> Unit,
) -> Unit {
  self.driver.write_ndef(uid_hex, records, on_result)
}

///|
pub fn NfcHost::transceive_apdu(
  self : NfcHost,
  uid_hex : String,
  apdu : Bytes,
  on_result : (Result[Bytes, String]) -> Unit,
) -> Unit {
  self.driver.transceive_apdu(uid_hex, apdu, on_result)
}
