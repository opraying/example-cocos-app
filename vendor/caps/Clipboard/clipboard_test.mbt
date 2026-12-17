///|
test "ClipboardHost rich formats, probes, and 48MiB RGBA guard" {
  let host = @clipboard.ClipboardHost::new(
    @clipboard.MemoryClipboardDriver::new(),
  )
  assert_eq(host.has_text(), false)
  assert_eq(host.has_image(), false)

  host.write_item("hello", html=Some("<b>hello</b>"))
  assert_eq(host.has_text(), true)
  assert_eq(host.has_html(), true)
  assert_eq(host.read_text(), "hello")
  assert_eq(host.read_html(), Some("<b>hello</b>"))

  let img = match
    @clipboard.ClipboardImageRgba::new(2, 2, Bytes::make(16, b'\xff')) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(host.write_image_rgba(img), Ok(()))
  assert_eq(host.has_image(), true)
  assert_eq(host.has_text(), false)
  assert_eq(host.read_image_rgba(), Some(img))

  // Oversized image dimension guard (> 48 MiB)
  let too_big = @clipboard.ClipboardImageRgba::new(
    4096, 4096, b"\x00\x00\x00\x00",
  )
  assert_true(too_big is Err(_))

  host.write_files(["/tmp/a.txt", "/tmp/b.png"])
  assert_eq(host.has_files(), true)
  assert_eq(host.read_files(), ["/tmp/a.txt", "/tmp/b.png"])
}

///|
test "decodeBase64 matches the TS decoder" {
  assert_eq(@clipboard.decode_base64("aGk="), b"hi")
  assert_eq(@clipboard.decode_base64("aG k"), b"hi")
  assert_eq(@clipboard.decode_base64(""), b"")
  assert_eq(@clipboard.bytes_from_data_uri("data:image/png;base64,aGk="), b"hi")
  assert_eq(@clipboard.bytes_from_data_uri("no-comma"), b"")
}

///|
test "allowed MIME types" {
  assert_true(@clipboard.mime_allowed("text/plain"))
  assert_true(@clipboard.mime_allowed("text/html"))
  assert_true(@clipboard.mime_allowed("image/png"))
  assert_false(@clipboard.mime_allowed("text/rtf"))
  assert_eq(@clipboard.allowed_types().length(), 3)
}

///|
struct MinimalTextClipboard {
  mut text : String
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn has_text(self) {
  self.text != ""
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn has_image(
  _self,
) {
  false
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn has_html(_self) {
  false
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn has_files(
  _self,
) {
  false
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn read_text(self) {
  self.text
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn write_text(
  self,
  s,
) {
  self.text = s
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn read_html(
  _self,
) {
  None
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn write_item(
  self,
  text,
  html~,
) {
  ignore(html)
  self.text = text
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn read_image_rgba(
  _self,
) {
  None
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn write_image_rgba(
  _self,
  _img,
) {
  Ok(())
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn read_files(
  _self,
) {
  []
}

///|
impl @clipboard.ClipboardDriver for MinimalTextClipboard with fn write_files(
  _self,
  _paths,
) {
  ()
}

///|
test "ClipboardDriver concealed text tracking and default delegation" {
  let drv = @clipboard.MemoryClipboardDriver::new()
  let host = @clipboard.ClipboardHost::new(drv)
  assert_eq(drv.last_concealed(), false)

  assert_eq(host.write_concealed_text("s3cr3t-token"), true)
  assert_eq(drv.last_concealed(), true)
  assert_eq(host.read_text(), "s3cr3t-token")
  assert_eq(host.has_text(), true)

  host.write_text("public-text")
  assert_eq(drv.last_concealed(), false)
  assert_eq(host.read_text(), "public-text")

  assert_eq(host.write_concealed_text("otp-424242"), true)
  assert_eq(drv.last_concealed(), true)
  host.write_item("plain", html=Some("<i>plain</i>"))
  assert_eq(drv.last_concealed(), false)

  // Default trait implementation delegates write_concealed_text -> write_text
  let minimal : MinimalTextClipboard = { text: "", }
  let min_host = @clipboard.ClipboardHost::new(minimal)
  assert_eq(min_host.write_concealed_text("delegated-secret"), true)
  assert_eq(min_host.read_text(), "delegated-secret")
}

///|
test "clipboard_cap_table and ClipboardSession support ordinal dispatch, typed blobs, images, files, and to_dts" {
  let drv = @clipboard.MemoryClipboardDriver::new()
  let mount = @clipboard.clipboard_cap_mount(driver=Some(drv))
  let live = mount.instance()
  assert_true(live.dispatch("write", [Str("hello")]) is Ok(Void))
  assert_eq(live.dispatch("read", []), Ok(Str("hello")))
  assert_eq(live.dispatch_ordinal(9, []), Ok(Int(1))) // changeCount
  assert_true(
    live.dispatch("writeType", [Str("text/html"), Bytes(b"<b>hi</b>")])
    is Ok(Void),
  )
  assert_true(live.dispatch("hasHtml", []) is Ok(Bool(true)))
  match live.dispatch("readType", [Str("text/html")]) {
    Ok(Int(id)) =>
      match live.dispatch("bytes", [Number(id.to_double())]) {
        Ok(ExternalBytes(b)) => assert_eq(b, b"<b>hi</b>")
        _ => abort("unexpected bytes result")
      }
    _ => abort("unexpected readType result")
  }
  assert_true(
    live.dispatch("writeRgba", [
      Number(1.0),
      Number(1.0),
      Bytes(b"\x11\x22\x33\x44"),
    ])
    is Ok(Bool(true)),
  )
  assert_true(live.dispatch("hasImage", []) is Ok(Bool(true)))
  match live.dispatch("getImage", []) {
    Ok(Str(meta)) => assert_true(meta.contains("\"width\":1"))
    _ => abort("unexpected getImage result")
  }
  assert_eq(live.dispatch("writeFiles", [Str("[\"/tmp/a.txt\"]")]), Ok(Int(1)))
  assert_eq(live.dispatch("getFiles", []), Ok(Str("[\"/tmp/a.txt\"]")))
  assert_true(live.dispatch("clear", []) is Ok(Void))
  assert_eq(live.dispatch("read", []), Ok(Str("")))
  let dts = @clipboard.clipboard_cap_table().to_dts()
  assert_true(dts.contains("export declare namespace clipboard {"))
  assert_true(
    dts.contains(
      "function writeType(mime: string, data: ArrayBufferView | ArrayBuffer): void;",
    ),
  )

  // write_text invalidates stale typed cache, reload clears blobs, and blob stash is bounded FIFO.
  assert_true(
    live.dispatch("writeType", [Str("text/html"), Bytes(b"<b>stale</b>")])
    is Ok(Void),
  )
  assert_true(live.dispatch("write", [Str("fresh")]) is Ok(Void))
  assert_false(live.dispatch("hasHtml", []) is Ok(Bool(true)))
  let first_id = match live.dispatch("readType", [Str("text/plain")]) {
    Ok(Int(id)) => id
    _ => abort("expected blob id")
  }
  for _i = 0; _i < @clipboard.MAX_CLIPBOARD_SESSION_BLOBS; _i = _i + 1 {
    ignore(live.dispatch("readType", [Str("text/plain")]))
  }
  assert_true(
    live.dispatch("bytes", [Number(first_id.to_double())]) is Ok(Undef),
  )
  let reload_id = match live.dispatch("readType", [Str("text/plain")]) {
    Ok(Int(id)) => id
    _ => abort("expected blob id before reload")
  }
  live.reload()
  assert_true(
    live.dispatch("bytes", [Number(reload_id.to_double())]) is Ok(Undef),
  )
  live.close()
}
