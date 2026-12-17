///|
test "NDEF URI prefix table (0x00..0x23) wire encoding and round-trip" {
  // https:// -> 0x04
  let https_bytes = @nfc.encode_ndef_message([
    @nfc.NdefRecordKind::Uri("https://example.com/docs"),
  ])
  // MB|ME|SR|TNF(1) = 0xD1, type_len = 1, payload_len = 1 + 16 = 17, type = 'U', code = 0x04
  assert_eq(https_bytes[0], b'\xD1')
  assert_eq(https_bytes[1], b'\x01')
  assert_eq(https_bytes[2], b'\x11')
  assert_eq(https_bytes[3], b'U')
  assert_eq(https_bytes[4], b'\x04')
  assert_eq(
    @nfc.decode_ndef_message(https_bytes),
    Ok([@nfc.NdefRecordKind::Uri("https://example.com/docs")]),
  )

  // https://www. -> 0x02 (longest prefix beats 0x04 https://)
  let www_bytes = @nfc.encode_ndef_message([
    @nfc.NdefRecordKind::Uri("https://www.example.com"),
  ])
  assert_eq(www_bytes[4], b'\x02')
  assert_eq(
    @nfc.decode_ndef_message(www_bytes),
    Ok([@nfc.NdefRecordKind::Uri("https://www.example.com")]),
  )

  // http:// (0x03), tel: (0x05), mailto: (0x06), urn:nfc: (0x23), custom scheme (0x00)
  let uris : Array[(String, Byte)] = [
    ("http://example.org", b'\x03'),
    ("tel:+15551234567", b'\x05'),
    ("mailto:hi@example.com", b'\x06'),
    ("urn:nfc:ext:app:demo", b'\x23'),
    ("app://open/card/42", b'\x00'),
  ]
  for item in uris {
    let (uri, expected_code) = item
    let enc = @nfc.encode_ndef_message([@nfc.NdefRecordKind::Uri(uri)])
    assert_eq(enc[4], expected_code)
    assert_eq(
      @nfc.decode_ndef_message(enc),
      Ok([@nfc.NdefRecordKind::Uri(uri)]),
    )
  }
}

///|
test "NDEF UTF-8 Text, Empty, Mime, External, multi-record, and long (>255B) round-trip" {
  // Multi-record message covering all 5 NdefRecordKind variants + Unicode UTF-8 text
  let records : Array[@nfc.NdefRecordKind] = [
    @nfc.NdefRecordKind::Text("en", "Hello, NFC!"),
    @nfc.NdefRecordKind::Text("ja", "こんにちは世界"),
    @nfc.NdefRecordKind::Uri("https://example.com"),
    @nfc.NdefRecordKind::Mime("application/json", b"{\"ok\":true}"),
    @nfc.NdefRecordKind::External("example.com:badge", b"\xDE\xAD\xBE\xEF"),
    @nfc.NdefRecordKind::Empty,
  ]
  let encoded = @nfc.encode_ndef_message(records)
  // First record has MB=1, ME=0 -> 0x91 (SR=1, TNF=1)
  assert_eq(encoded[0], b'\x91')
  assert_eq(@nfc.decode_ndef_message(encoded), Ok(records))

  // Empty message encodes to empty bytes and decodes to []
  assert_eq(@nfc.encode_ndef_message([]), b"")
  assert_eq(@nfc.decode_ndef_message(b""), Ok([]))

  // Long payload (> 255 bytes) forces SR=0 with 4-byte big-endian payload length
  let long_buf = StringBuilder()
  for _i = 0; _i < 300; _i = _i + 1 {
    long_buf.write_char('A')
  }
  let long_text = long_buf.to_string()
  let long_enc = @nfc.encode_ndef_message([
    @nfc.NdefRecordKind::Text("en", long_text),
  ])
  // MB=1, ME=1, SR=0, TNF=1 => 0xC1
  assert_eq(long_enc[0], b'\xC1')
  assert_eq(
    @nfc.decode_ndef_message(long_enc),
    Ok([@nfc.NdefRecordKind::Text("en", long_text)]),
  )
}

///|
test "NDEF decoder rejects malformed frames" {
  // Missing MB flag
  assert_true(@nfc.decode_ndef_message(b"\x51\x01\x01U\x00") is Err(_))
  // Missing ME flag (truncated stream)
  assert_true(@nfc.decode_ndef_message(b"\x91\x01\x01U\x00") is Err(_))
  // Unknown URI prefix code 0x24
  assert_true(@nfc.decode_ndef_message(b"\xD1\x01\x01U\x24") is Err(_))
  // Truncated payload
  assert_true(@nfc.decode_ndef_message(b"\xD1\x01\x05U\x04hi") is Err(_))
  // Chunked record (CF=1)
  assert_true(@nfc.decode_ndef_message(b"\xF1\x01\x01U\x00") is Err(_))
}

///|
test "NfcHost session, tag detection, NDEF write capacity/readonly checks, and APDU transceive" {
  let drv = @nfc.MemoryNfcDriver::new()
  let host = @nfc.NfcHost::new(drv)
  assert_true(host.is_available())

  let seen : Array[String] = []
  assert_true(
    host.start_session("Hold iPhone near tag", fn(t) { seen.push(t.uid_hex) }),
  )
  assert_true(drv.is_session_active())
  assert_eq(drv.last_alert_message(), "Hold iPhone near tag")

  let tag : @nfc.NfcTag = {
    uid_hex: "04A1B2C3D4E5F6",
    techs: ["Ndef", "IsoDep"],
    records: [@nfc.NdefRecordKind::Uri("https://example.com")],
    writable: true,
    max_bytes: 64,
  }
  assert_true(drv.simulate_tag_detected(tag))
  assert_eq(seen, ["04A1B2C3D4E5F6"])

  // Write valid NDEF records within capacity
  let mut write_ok = false
  let new_records : Array[@nfc.NdefRecordKind] = [
    @nfc.NdefRecordKind::Text("en", "Tap"),
    @nfc.NdefRecordKind::Uri("tel:+1234567890"),
  ]
  host.write_ndef("04A1B2C3D4E5F6", new_records, fn(res) {
    match res {
      Ok(_) => write_ok = true
      Err(_) => ()
    }
  })
  assert_true(write_ok)
  match drv.tag_by_uid("04A1B2C3D4E5F6") {
    Some(updated) => assert_eq(updated.records, new_records)
    None => fail("expected updated tag")
  }

  // Exceed max_bytes -> Err
  let big_buf = StringBuilder()
  for _i = 0; _i < 80; _i = _i + 1 {
    big_buf.write_char('Z')
  }
  let mut cap_err = ""
  host.write_ndef(
    "04A1B2C3D4E5F6",
    [@nfc.NdefRecordKind::Text("en", big_buf.to_string())],
    fn(res) {
      match res {
        Err(e) => cap_err = e
        Ok(_) => ()
      }
    },
  )
  assert_true(cap_err.contains("exceeds tag capacity"))

  // Read-only tag rejects write
  drv.register_tag({
    uid_hex: "04READONLY",
    techs: ["Ndef"],
    records: [],
    writable: false,
    max_bytes: 128,
  })
  let mut ro_err = ""
  host.write_ndef("04READONLY", [@nfc.NdefRecordKind::Empty], fn(res) {
    match res {
      Err(e) => ro_err = e
      Ok(_) => ()
    }
  })
  assert_true(ro_err.contains("read-only"))

  // APDU transceive (default SW 90 00, custom handler, and short APDU error)
  let mut apdu_resp = b""
  host.transceive_apdu("04A1B2C3D4E5F6", b"\x00\xA4\x04\x00", fn(res) {
    match res {
      Ok(b) => apdu_resp = b
      Err(_) => ()
    }
  })
  assert_eq(apdu_resp, b"\x90\x00")

  drv.set_apdu_handler(fn(_uid, cmd) {
    if cmd[1] == b'\xCA' {
      Ok(b"\x48\x4F\x4C\x54\x90\x00")
    } else {
      Ok(b"\x6D\x00")
    }
  })
  host.transceive_apdu("04A1B2C3D4E5F6", b"\x00\xCA\x00\x00", fn(res) {
    match res {
      Ok(b) => apdu_resp = b
      Err(_) => ()
    }
  })
  assert_eq(apdu_resp, b"\x48\x4F\x4C\x54\x90\x00")

  let mut short_err = ""
  host.transceive_apdu("04A1B2C3D4E5F6", b"\x00\xA4", fn(res) {
    match res {
      Err(e) => short_err = e
      Ok(_) => ()
    }
  })
  assert_true(short_err.contains("shorter than 4 bytes"))

  host.stop_session()
  assert_false(drv.is_session_active())
}
