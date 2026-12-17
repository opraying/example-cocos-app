///|
/// Real MoonBit `--target js` compiler & runtime verification of output produced by
/// `CapTable::to_mbt_js_facade()` (multi-line docs, keywords, Ref, Opt args/rets,
/// Bytes copy, Int/Bool normalization, and JSON-serialized event callbacks).

///|
extern "js" fn install_mock_camera_host_js() -> Unit =
  #| () => {
  #|   const subs = [];
  #|   globalThis.__host = globalThis.__host || {};
  #|   globalThis.__host["com.acme.camera_ai"] = {
  #|     detectFrame(frame, note, openFlag) {
  #|       // Mutate incoming copy to confirm MoonBit Bytes immutability is preserved.
  #|       if (frame instanceof Uint8Array && frame.length > 0) frame[0] = 0xff;
  #|       if (note === "null") return null;
  #|       return 42.9; // tests Int32 truncation via | 0 -> 42
  #|     },
  #|     isReady(guardFlag) {
  #|       return guardFlag ? 1 : 0; // tests Boolean() coercion
  #|     },
  #|     echoRaw(data) {
  #|       return new DataView(data.buffer, data.byteOffset, data.byteLength);
  #|     },
  #|     getSummary(asString) {
  #|       return asString ? '{"label":"cached"}' : { label: "parsed" };
  #|     },
  #|     getOptSummary(kind) {
  #|       if (kind === 0) return null;
  #|       return kind === 1 ? '{"label":"str"}' : { label: "obj" };
  #|     },
  #|     losslessRaw: Object.assign(
  #|       () => JSON.parse('{"track_id":9007199254740993}'),
  #|       { __raw: () => '{"track_id":9007199254740993}' },
  #|     ),
  #|     onDetectionEvent: Object.assign(
  #|       (cb) => {
  #|         subs.push(cb);
  #|         return () => {};
  #|       },
  #|       {
  #|         __rawBatch(cb) {
  #|           subs.push((ev) => {
  #|             if (typeof ev === "string" && ev.startsWith("[")) cb(ev);
  #|             else cb(JSON.stringify([ev]));
  #|           });
  #|           return () => {};
  #|         },
  #|       },
  #|     ),
  #|     __fireDetection(ev) {
  #|       for (const cb of subs) cb(ev);
  #|     },
  #|   };
  #| }

///|
extern "js" fn fire_mock_detection_js(payload : String) -> Unit =
  #| (p) => { globalThis.__host["com.acme.camera_ai"].__fireDetection(p); }

///|
extern "js" fn fire_mock_detection_undef_js() -> Unit =
  #| () => { globalThis.__host["com.acme.camera_ai"].__fireDetection(undefined); }

// --- Exact generated output from `CapTable::to_mbt_js_facade()` ---

///|
/// Line 1 of doc
/// Line 2 with */ safe text
extern "js" fn __ffi_com__acme__camera_ai_detect_frame(
  __has_p0 : Bool,
  __val_p0 : Bytes,
  __has_p1 : Bool,
  __val_p1 : String,
  __val_p2 : Bool,
  __on_some : (Int32) -> Unit,
  __on_none : () -> Unit,
) -> Unit =
  #| (__p0_ok, __p0_v, __p1_ok, __p1_v, __p2, __on_some, __on_none) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["detectFrame"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.detectFrame");
  #|   }
  #|   const __r = h["detectFrame"](__p0_ok ? new Uint8Array(__p0_v) : undefined, __p1_ok ? __p1_v : undefined, __p2);
  #|   if (__r === null || __r === undefined) { __on_none(); return; }
  #|   __on_some(((__r) | 0));
  #| }

///|
pub fn com__acme__camera_ai_detect_frame(
  frame : Bytes?,
  note : String?,
  open_ : Bool,
) -> Int32? {
  let __res : Ref[Int32?] = { val: None, }
  __ffi_com__acme__camera_ai_detect_frame(
    frame is Some(_),
    frame.unwrap_or(b""),
    note is Some(_),
    note.unwrap_or(""),
    open_,
    fn(v) { __res.val = Some(v) },
    fn() { __res.val = None },
  )
  __res.val
}

///|
pub extern "js" fn com__acme__camera_ai_is_ready(guard_ : Bool) -> Bool =
  #| (__p0) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["isReady"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.isReady");
  #|   }
  #|   const __r = h["isReady"](__p0);
  #|   return Boolean(__r);
  #| }

///|
pub extern "js" fn com__acme__camera_ai_echo_raw(data : Bytes) -> Bytes =
  #| (__p0) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["echoRaw"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.echoRaw");
  #|   }
  #|   const __r = h["echoRaw"](new Uint8Array(__p0));
  #|   return (__r instanceof Uint8Array ? ((__r.byteOffset === 0 && __r.byteLength === __r.buffer.byteLength) ? __r : new Uint8Array(__r)) : ArrayBuffer.isView(__r) ? new Uint8Array(__r.buffer.slice(__r.byteOffset, __r.byteOffset + __r.byteLength)) : __r instanceof ArrayBuffer ? new Uint8Array(__r.slice(0)) : new Uint8Array(0));
  #| }

///|
pub extern "js" fn com__acme__camera_ai_zero_copy_ret() -> Bytes =
  #| () => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["echoRaw"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.echoRaw");
  #|   }
  #|   const buf = new Uint8Array([9, 8, 7]);
  #|   globalThis.__lastZeroCopyBuf = buf;
  #|   const __r = buf;
  #|   return (__r instanceof Uint8Array ? ((__r.byteOffset === 0 && __r.byteLength === __r.buffer.byteLength) ? __r : new Uint8Array(__r)) : ArrayBuffer.isView(__r) ? new Uint8Array(__r.buffer.slice(__r.byteOffset, __r.byteOffset + __r.byteLength)) : __r instanceof ArrayBuffer ? new Uint8Array(__r.slice(0)) : new Uint8Array(0));
  #| }

///|
extern "js" fn is_same_bytes_ref(b : Bytes) -> Bool =
  #| (b) => b === globalThis.__lastZeroCopyBuf

///|
pub extern "js" fn com__acme__camera_ai_on_detection_event(
  cb : (String) -> Unit,
) -> () -> Unit =
  #| (cb) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["onDetectionEvent"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.onDetectionEvent");
  #|   }
  #|   return h["onDetectionEvent"]((ev) => {
  #|     const __s = JSON.stringify(ev);
  #|     cb(__s === undefined ? "null" : __s);
  #|   });
  #| }

///|
pub extern "js" fn com__acme__camera_ai_on_detection_batch(
  cb : (String) -> Unit,
) -> () -> Unit =
  #| (cb) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["onDetectionEvent"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.onDetectionEvent");
  #|   }
  #|   const __fn = h["onDetectionEvent"];
  #|   if (typeof __fn.__rawBatch === "function") return __fn.__rawBatch(cb);
  #|   return __fn((ev) => {
  #|     const __s = JSON.stringify(ev);
  #|     cb("[" + (__s === undefined ? "null" : __s) + "]");
  #|   });
  #| }

///|

///|
pub extern "js" fn com__acme__camera_ai_get_summary(as_string : Bool) -> String =
  #| (__p0) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["getSummary"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.getSummary");
  #|   }
  #|   const __r = h["getSummary"](__p0);
  #|   return (typeof (__r) === "string" ? (__r) : (JSON.stringify(__r) ?? "null"));
  #| }

///|
extern "js" fn __ffi_com__acme__camera_ai_get_opt_summary(
  __val_p0 : Int32,
  __on_some : (String) -> Unit,
  __on_none : () -> Unit,
) -> Unit =
  #| (__p0, __on_some, __on_none) => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["getOptSummary"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.getOptSummary");
  #|   }
  #|   const __r = h["getOptSummary"](__p0);
  #|   if (__r === null || __r === undefined) { __on_none(); return; }
  #|   __on_some((typeof (__r) === "string" ? (__r) : (JSON.stringify(__r) ?? "null")));
  #| }

///|
pub fn com__acme__camera_ai_get_opt_summary(kind : Int32) -> String? {
  let __res : Ref[String?] = { val: None, }
  __ffi_com__acme__camera_ai_get_opt_summary(
    kind,
    fn(v) { __res.val = Some(v) },
    fn() { __res.val = None },
  )
  __res.val
}

///|

///|
pub extern "js" fn com__acme__camera_ai_lossless_raw() -> String =
  #| () => {
  #|   const h = globalThis.__host && globalThis.__host["com.acme.camera_ai"];
  #|   if (!h || typeof h["losslessRaw"] !== "function") {
  #|     throw new Error("capability not mounted: com.acme.camera_ai.losslessRaw");
  #|   }
  #|   const __op = h["losslessRaw"];
  #|   const __fn = typeof __op.__raw === "function" ? __op.__raw : __op;
  #|   const __r = __fn.call(h);
  #|   return (typeof (__r) === "string" ? (__r) : (JSON.stringify(__r) ?? "null"));
  #| }

///|
test "generated MBT-JS facade compiles under --target js and preserves Bytes/Opt/Int/Event semantics" {
  install_mock_camera_host_js()
  let src = b"\x01\x02\x03"
  assert_eq(
    com__acme__camera_ai_detect_frame(Some(src), Some("ok"), true),
    Some(42),
  )
  // Incoming Bytes copy preserved src[0] despite host buffer mutation!
  assert_eq(src[0], b'\x01')
  assert_eq(com__acme__camera_ai_detect_frame(None, Some("null"), false), None)
  assert_true(com__acme__camera_ai_is_ready(true))
  assert_false(com__acme__camera_ai_is_ready(false))
  // DataView return converts cleanly without truncation.
  assert_eq(com__acme__camera_ai_echo_raw(b"\x0a\x0b\x0c"), b"\x0a\x0b\x0c")
  let seen : Array[String] = []
  let unsub = com__acme__camera_ai_on_detection_event(fn(s) { seen.push(s) })
  // String event stays valid JSON ("\"hello\""), undefined stays "null".
  fire_mock_detection_js("hello")
  fire_mock_detection_undef_js()
  unsub()
  assert_eq(seen.length(), 2)
  assert_true(
    (@json.parse(seen[0]) catch { _ => Json::null() }) == Json::string("hello"),
  )
  assert_true(
    (@json.parse(seen[1]) catch { _ => Json::string("bad") }) == Json::null(),
  )
  // Both raw JSON string and pre-parsed JS object structured returns normalize cleanly.
  assert_eq(com__acme__camera_ai_get_summary(true), "{\"label\":\"cached\"}")
  assert_eq(com__acme__camera_ai_get_summary(false), "{\"label\":\"parsed\"}")
  assert_eq(com__acme__camera_ai_get_opt_summary(0), None)
  assert_eq(
    com__acme__camera_ai_get_opt_summary(1),
    Some("{\"label\":\"str\"}"),
  )
  assert_eq(
    com__acme__camera_ai_get_opt_summary(2),
    Some("{\"label\":\"obj\"}"),
  )
  // Preferring __raw bypasses parseRet and preserves 64-bit integer precision!
  assert_eq(
    com__acme__camera_ai_lossless_raw(),
    "{\"track_id\":9007199254740993}",
  )
  // Full-buffer Uint8Array returns stay zero-copy (same reference)!
  let zc = com__acme__camera_ai_zero_copy_ret()
  assert_eq(zc, b"\x09\x08\x07")
  assert_true(is_same_bytes_ref(zc))
  // __rawBatch passes batch JSON strings directly without re-parsing!
  let batches : Array[String] = []
  let unsub_b = com__acme__camera_ai_on_detection_batch(fn(raw) {
    batches.push(raw)
  })
  fire_mock_detection_js("[{\"id\":1},{\"id\":2}]")
  unsub_b()
  assert_eq(batches, ["[{\"id\":1},{\"id\":2}]"])
}

///|
extern "js" fn install_mock_outbuf_host_js() -> Unit =
  #| () => {
  #|   globalThis.__host = globalThis.__host || {};
  #|   globalThis.__host["out.js"] = {
  #|     fillInto(offset, dest) {
  #|       if (!(dest instanceof Uint8Array)) throw new Error("expected Uint8Array");
  #|       const start = offset ?? 0;
  #|       if (dest.length >= 2) {
  #|         dest[0] = 0x41 + start;
  #|         dest[1] = 0x42 + start;
  #|       }
  #|       return 2;
  #|     },
  #|   };
  #| }

///|
extern "js" fn __ffi_out__js_fill_into(
  __has_p0 : Bool,
  __val_p0 : Double,
  __val_p1 : FixedArray[Byte],
) -> Int32 =
  #| (__p0_ok, __p0_v, __p1) => {
  #|   const h = globalThis.__host && globalThis.__host["out.js"];
  #|   return ((h["fillInto"](__p0_ok ? __p0_v : undefined, __p1)) | 0);
  #| }

///|
test "compiled --target js FixedArray[Byte] output_arg writes caller buffer in place" {
  install_mock_outbuf_host_js()
  let buf = FixedArray::make(4, b'\x00')
  let n = __ffi_out__js_fill_into(true, 1.0, buf)
  assert_eq(n, 2)
  assert_eq(buf[0], b'B')
  assert_eq(buf[1], b'C')
  assert_eq(buf[2], b'\x00')
}
