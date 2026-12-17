///|
/// Shared updater errors, manifest/feed JSON parser, Ed25519 signature verifier,
/// HTTP Range header builder, and partial-download verifier (`native+js`).

///|
pub const MANIFEST_FILE : String = "latest.json"

///|
pub const SIGNATURE_FILE : String = "latest.json.sig"

///|
pub const CONFIG_ASSET : String = "app-updater.json"

///|
pub const MANIFEST_CONTEXT : Bytes = b"app-updater-manifest\x00"

///|
#derive(Eq, Debug)
pub(all) suberror UpdaterError {
  ConfigError(String)
  ManifestError(String)
  SignatureError(String)
  DownloadError(String)
  PatchError(String)
  TarError(String)
  InstallError(String)
  Unsupported(String)
}

///|
pub impl Show for UpdaterError with fn output(self, logger) {
  let msg = match self {
    ConfigError(s) => "ConfigError: \{s}"
    ManifestError(s) => "ManifestError: \{s}"
    SignatureError(s) => "SignatureError: \{s}"
    DownloadError(s) => "DownloadError: \{s}"
    PatchError(s) => "PatchError: \{s}"
    TarError(s) => "TarError: \{s}"
    InstallError(s) => "InstallError: \{s}"
    Unsupported(s) => "Unsupported: \{s}"
  }
  logger.write_string(msg)
}

///|
#derive(Eq, Debug)
pub(all) struct DeltaEntry {
  from : String
  base : String
  url : String
  sha256 : String
  size : Int64
  result : String
}

///|
#derive(Eq, Debug)
pub(all) struct NotesFile {
  url : String
  sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct UpdateAsset {
  url : String
  sha256 : String?
  size : Int64?
  deltas : Array[DeltaEntry]
}

///|
#derive(Eq, Debug)
pub(all) struct UpdateRelease {
  id : String
  version : String
  notes : String?
  localized_notes : Map[String, NotesFile]
  platforms : Map[String, UpdateAsset]
}

///|
#derive(Eq, Debug)
pub(all) struct UpdaterConfig {
  id : String
  version : String
  manifest_url : String
  public_key : String?
}

///|
#derive(Eq, Debug)
pub(all) struct AvailableUpdate {
  version : String
  notes : String?
  localized_notes : Map[String, NotesFile]
  url : String
  sha256 : String?
  size : Int64?
  delta : DeltaEntry?
}

///|
#derive(Eq, Debug)
pub(all) struct ContentRange {
  start : Int64
  end : Int64
  total : Int64?
}

///|
pub fn ascii_lowercase(s : String) -> String {
  let sb = StringBuilder()
  for c in s {
    let cp = c.to_int()
    if cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
      sb.write_char(Int32::unsafe_to_char(cp + 32))
    } else {
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
pub fn sha256_hex(data : Bytes) -> String {
  @crypto.bytes_to_hex(@crypto.hash_bytes_alg(@crypto.Sha256, data))
}

///|
pub fn base64_decode(s : String) -> Bytes raise UpdaterError {
  let out : Array[Byte] = []
  let mut acc = 0
  let mut bits = 0
  for c in s {
    if c == '=' || c == ' ' || c == '\n' || c == '\r' || c == '\t' {
      continue
    }
    let n = c.to_int()
    let v = if n >= 'A'.to_int() && n <= 'Z'.to_int() {
      n - 'A'.to_int()
    } else if n >= 'a'.to_int() && n <= 'z'.to_int() {
      n - 'a'.to_int() + 26
    } else if n >= '0'.to_int() && n <= '9'.to_int() {
      n - '0'.to_int() + 52
    } else if c == '+' || c == '-' {
      62
    } else if c == '/' || c == '_' {
      63
    } else {
      raise SignatureError("invalid base64 character")
    }
    acc = ((acc << 6) | v) & 0xFFFFFF
    bits = bits + 6
    if bits >= 8 {
      bits = bits - 8
      out.push(((acc >> bits) & 0xFF).to_byte())
    }
  }
  Bytes::from_array(out[:])
}

///|
pub fn base64_encode(bytes : Bytes) -> String {
  let alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  let sb = StringBuilder()
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i].to_int()
    let has1 = i + 1 < n
    let has2 = i + 2 < n
    let b1 = if has1 { bytes[i + 1].to_int() } else { 0 }
    let b2 = if has2 { bytes[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(alpha.get_char((triple >> 18) & 63).unwrap())
    sb.write_char(alpha.get_char((triple >> 12) & 63).unwrap())
    if has1 {
      sb.write_char(alpha.get_char((triple >> 6) & 63).unwrap())
    } else {
      sb.write_char('=')
    }
    if has2 {
      sb.write_char(alpha.get_char(triple & 63).unwrap())
    } else {
      sb.write_char('=')
    }
    i = i + 3
  }
  sb.to_string()
}

///|
fn decode_fixed_bytes(
  encoded : String,
  expected_len : Int32,
  label : String,
) -> Bytes raise UpdaterError {
  let trimmed = encoded.trim(chars=" \t\r\n").to_owned()
  if trimmed.length() == expected_len * 2 {
    let hex_opt : Bytes? = Some(@crypto.hex_to_bytes(trimmed)) catch {
      _ => None
    }
    match hex_opt {
      Some(b) => if b.length() == expected_len { return b }
      None => ()
    }
  }
  let b = base64_decode(trimmed)
  if b.length() != expected_len {
    raise SignatureError(
      "\{label}: expected \{expected_len} bytes, got \{b.length()}",
    )
  }
  b
}

///|
/// Verify an Ed25519 manifest signature (`public_key` and `signature` may be
/// standard/URL-safe Base64 or hex). Domain-separates `manifest` with `context`
/// (`MANIFEST_CONTEXT` by default; pass `b""` for raw message verification).
pub fn verify_manifest_ed25519(
  public_key : String,
  manifest : Bytes,
  signature : String,
  context~ : Bytes = MANIFEST_CONTEXT,
) -> Unit raise UpdaterError {
  let pk = decode_fixed_bytes(public_key, 32, "public_key")
  let sig = decode_fixed_bytes(signature, 64, "signature")
  let framed = if context.length() == 0 {
    manifest
  } else {
    @crypto.bytes_concat(context, manifest)
  }
  if !@crypto.ed25519_verify(pk, framed, sig) {
    raise SignatureError("Ed25519 manifest signature mismatch")
  }
}

///|
fn parse_nonneg_int64(s : String) -> Int64? {
  if s.length() == 0 {
    return None
  }
  let mut acc = 0L
  for c in s {
    let cp = c.to_int()
    if cp < '0'.to_int() || cp > '9'.to_int() {
      return None
    }
    let digit = (cp - '0'.to_int()).to_int64()
    if acc > (9223372036854775807L - digit) / 10L {
      return None
    }
    acc = acc * 10L + digit
  }
  Some(acc)
}

///|
fn json_req_string(
  obj : Map[String, Json],
  key : String,
) -> String raise UpdaterError {
  match obj.get(key) {
    Some(String(s)) => s
    Some(_) => raise ManifestError("field '\{key}' must be a string")
    None => raise ManifestError("missing required field '\{key}'")
  }
}

///|
fn json_opt_string(
  obj : Map[String, Json],
  key : String,
) -> String? raise UpdaterError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    Some(_) => raise ManifestError("field '\{key}' must be a string or null")
  }
}

///|
fn json_opt_nonneg_i64(
  obj : Map[String, Json],
  key : String,
) -> Int64? raise UpdaterError {
  match obj.get(key) {
    None | Some(Null) => None
    Some(Number(n, ..)) =>
      if n < 0.0 {
        raise ManifestError("field '\{key}' must be non-negative")
      } else {
        Some(n.to_int64())
      }
    Some(_) => raise ManifestError("field '\{key}' must be a number")
  }
}

///|
fn json_req_nonneg_i64(
  obj : Map[String, Json],
  key : String,
) -> Int64 raise UpdaterError {
  match json_opt_nonneg_i64(obj, key) {
    Some(v) => v
    None => raise ManifestError("missing required field '\{key}'")
  }
}

///|
fn parse_delta_entry(v : Json) -> DeltaEntry raise UpdaterError {
  let obj = match v {
    Object(m) => m
    _ => raise ManifestError("delta entry must be an object")
  }
  {
    from: json_req_string(obj, "from"),
    base: json_req_string(obj, "base"),
    url: json_req_string(obj, "url"),
    sha256: json_req_string(obj, "sha256"),
    size: json_req_nonneg_i64(obj, "size"),
    result: json_req_string(obj, "result"),
  }
}

///|
fn parse_notes_file(v : Json) -> NotesFile raise UpdaterError {
  let obj = match v {
    Object(m) => m
    _ => raise ManifestError("notes entry must be an object")
  }
  { url: json_req_string(obj, "url"), sha256: json_req_string(obj, "sha256"), }
}

///|
fn parse_update_asset(v : Json) -> UpdateAsset raise UpdaterError {
  let obj = match v {
    Object(m) => m
    _ => raise ManifestError("platform asset must be an object")
  }
  let url = json_req_string(obj, "url")
  let sha256 = json_opt_string(obj, "sha256")
  let size = json_opt_nonneg_i64(obj, "size")
  let deltas : Array[DeltaEntry] = []
  match obj.get("deltas") {
    None | Some(Null) => ()
    Some(Array(items)) =>
      for item in items {
        deltas.push(parse_delta_entry(item))
      }
    Some(_) => raise ManifestError("field 'deltas' must be an array")
  }
  { url, sha256, size, deltas, }
}

///|
/// Parse an update release manifest (`latest.json`).
pub fn parse_update_release(
  json_bytes : Bytes,
) -> UpdateRelease raise UpdaterError {
  let text = @utf8.decode_lossy(json_bytes)
  let root = @json.parse(text) catch {
    e => raise ManifestError("invalid JSON: \{e}")
  }
  let obj = match root {
    Object(m) => m
    _ => raise ManifestError("manifest root must be a JSON object")
  }
  let id = json_req_string(obj, "id")
  let version = json_req_string(obj, "version")
  let notes = json_opt_string(obj, "notes")
  let localized_notes : Map[String, NotesFile] = Map([])
  match obj.get("localizedNotes") {
    None | Some(Null) => ()
    Some(Object(m)) =>
      for tag, entry in m {
        localized_notes.set(tag, parse_notes_file(entry))
      }
    Some(_) => raise ManifestError("field 'localizedNotes' must be an object")
  }
  let platforms : Map[String, UpdateAsset] = Map([])
  match obj.get("platforms") {
    None | Some(Null) => ()
    Some(Object(m)) =>
      for plat, entry in m {
        platforms.set(plat, parse_update_asset(entry))
      }
    Some(_) => raise ManifestError("field 'platforms' must be an object")
  }
  { id, version, notes, localized_notes, platforms, }
}

///|
fn parse_semver_core(
  v : String,
) -> (Int64, Int64, Int64, String) raise UpdaterError {
  let trimmed = if v.has_prefix("v") {
    v.clamped_view(start=1).to_owned()
  } else {
    v
  }
  let mut core = trimmed
  let mut pre = ""
  match trimmed.find("+") {
    Some(idx) => core = trimmed.clamped_view(end=idx).to_owned()
    None => ()
  }
  match core.find("-") {
    Some(idx) => {
      pre = core.clamped_view(start=idx + 1).to_owned()
      core = core.clamped_view(end=idx).to_owned()
    }
    None => ()
  }
  let parts : Array[Int64] = []
  for seg in core.split(".") {
    match parse_nonneg_int64(seg.to_owned()) {
      Some(n) => parts.push(n)
      None => raise ManifestError("invalid semver version '\{v}'")
    }
  }
  if parts.length() != 3 {
    raise ManifestError("expected MAJOR.MINOR.PATCH in '\{v}'")
  }
  (parts[0], parts[1], parts[2], pre)
}

///|
pub fn compare_semver(a : String, b : String) -> Int32 raise UpdaterError {
  let (a0, a1, a2, ap) = parse_semver_core(a)
  let (b0, b1, b2, bp) = parse_semver_core(b)
  if a0 != b0 {
    return if a0 < b0 { -1 } else { 1 }
  }
  if a1 != b1 {
    return if a1 < b1 { -1 } else { 1 }
  }
  if a2 != b2 {
    return if a2 < b2 { -1 } else { 1 }
  }
  if ap == "" && bp == "" {
    0
  } else if ap == "" {
    1
  } else if bp == "" {
    -1
  } else if ap < bp {
    -1
  } else if ap > bp {
    1
  } else {
    0
  }
}

///|
pub fn check_https_or_loopback(url : String) -> Unit raise UpdaterError {
  if url.has_prefix("https://") {
    return
  }
  let prefixes = ["http://127.0.0.1", "http://localhost", "http://[::1]"]
  for p in prefixes {
    if url.has_prefix(p) {
      let rest = url.clamped_view(start=p.length()).to_owned()
      if rest == "" || rest.has_prefix(":") || rest.has_prefix("/") {
        return
      }
    }
  }
  raise ManifestError("URL must use https:// (got '\{url}')")
}

///|
pub fn resolve_relative_url(base : String, url : String) -> String {
  if url.contains("://") {
    return url
  }
  let mut path_end = base.length()
  match base.find("?") {
    Some(q) => if q < path_end { path_end = q }
    None => ()
  }
  match base.find("#") {
    Some(h) => if h < path_end { path_end = h }
    None => ()
  }
  let prefix = base.clamped_view(end=path_end).to_owned()
  match prefix.rev_find("/") {
    Some(idx) => prefix.clamped_view(end=idx + 1).to_owned() + url
    None => url
  }
}

///|
/// Verify signature (when `config.public_key` is set), parse manifest, check
/// whether a newer version is available for `platform`, and resolve URLs.
pub fn check_release(
  config : UpdaterConfig,
  manifest_bytes : Bytes,
  signature_b64 : String?,
  platform : String,
  context~ : Bytes = MANIFEST_CONTEXT,
) -> AvailableUpdate? raise UpdaterError {
  match config.public_key {
    Some(pk) => {
      let sig = match signature_b64 {
        Some(s) => s
        None => raise SignatureError("manifest signature is required")
      }
      verify_manifest_ed25519(pk, manifest_bytes, sig, context~)
    }
    None => ()
  }
  let rel = parse_update_release(manifest_bytes)
  if compare_semver(rel.version, config.version) <= 0 {
    return None
  }
  let asset = match rel.platforms.get(platform) {
    Some(a) => a
    None => return None
  }
  let resolved_url = resolve_relative_url(config.manifest_url, asset.url)
  check_https_or_loopback(resolved_url)
  let resolved_notes : Map[String, NotesFile] = Map([])
  for tag, nf in rel.localized_notes {
    let nurl = resolve_relative_url(config.manifest_url, nf.url)
    check_https_or_loopback(nurl)
    resolved_notes.set(tag, { url: nurl, sha256: nf.sha256, })
  }
  let mut matched_delta : DeltaEntry? = None
  for d in asset.deltas {
    if d.from == config.version {
      let durl = resolve_relative_url(config.manifest_url, d.url)
      check_https_or_loopback(durl)
      matched_delta = Some({ ..d, url: durl, })
      break
    }
  }
  Some({
    version: rel.version,
    notes: rel.notes,
    localized_notes: resolved_notes,
    url: resolved_url,
    sha256: asset.sha256,
    size: asset.size,
    delta: matched_delta,
  })
}

///|
/// Build HTTP Range header value `"bytes=<start>-<end>"`.
pub fn range_header_value(
  offset : Int64,
  length : Int64,
) -> String raise UpdaterError {
  if offset < 0L {
    raise DownloadError("range offset must be >= 0")
  }
  if length <= 0L {
    raise DownloadError("range length must be > 0")
  }
  let end = offset + length - 1L
  "bytes=\{offset}-\{end}"
}

///|
/// Build HTTP `("Range", "bytes=<start>-<end>")` header pair.
pub fn range_header(
  offset : Int64,
  length : Int64,
) -> (String, String) raise UpdaterError {
  ("Range", range_header_value(offset, length))
}

///|
/// Parse an HTTP `Content-Range` header (`bytes <start>-<end>/<total|*>`)
pub fn parse_content_range(
  header_value : String,
) -> ContentRange raise UpdaterError {
  let trimmed = header_value.trim(chars=" \t\r\n").to_owned()
  if !trimmed.has_prefix("bytes ") {
    raise DownloadError("Content-Range must start with 'bytes '")
  }
  let rest = trimmed.clamped_view(start=6).to_owned()
  let slash = match rest.find("/") {
    Some(i) => i
    None => raise DownloadError("Content-Range missing '/'")
  }
  let span_str = rest.clamped_view(end=slash).to_owned()
  let total_str = rest.clamped_view(start=slash + 1).to_owned()
  let dash = match span_str.find("-") {
    Some(i) => i
    None => raise DownloadError("Content-Range missing '-'")
  }
  let start = match
    parse_nonneg_int64(span_str.clamped_view(end=dash).to_owned()) {
    Some(n) => n
    None => raise DownloadError("invalid Content-Range start")
  }
  let end = match
    parse_nonneg_int64(span_str.clamped_view(start=dash + 1).to_owned()) {
    Some(n) => n
    None => raise DownloadError("invalid Content-Range end")
  }
  if end < start {
    raise DownloadError("Content-Range end < start")
  }
  let total = if total_str == "*" {
    None
  } else {
    match parse_nonneg_int64(total_str) {
      Some(n) => {
        if end >= n {
          raise DownloadError("Content-Range end >= total")
        }
        Some(n)
      }
      None => raise DownloadError("invalid Content-Range total")
    }
  }
  { start, end, total, }
}

///|
/// Stateful partial/resumable download verifier enforcing size bounds,
/// `Content-Range` alignment, and final SHA-256 integrity.
pub struct PartialDownloadVerifier {
  expected_sha256 : String
  expected_size : Int64?
  mut received : Int64
  chunks : Array[Bytes]
}

///|
pub fn PartialDownloadVerifier::new(
  expected_sha256 : String,
  expected_size : Int64?,
) -> PartialDownloadVerifier {
  {
    expected_sha256: ascii_lowercase(expected_sha256),
    expected_size,
    received: 0L,
    chunks: [],
  }
}

///|
pub fn PartialDownloadVerifier::bytes_received(
  self : PartialDownloadVerifier,
) -> Int64 {
  self.received
}

///|
pub fn PartialDownloadVerifier::push_chunk(
  self : PartialDownloadVerifier,
  chunk : Bytes,
) -> Int64 raise UpdaterError {
  let next = self.received + chunk.length().to_int64()
  match self.expected_size {
    Some(sz) =>
      if next > sz {
        raise DownloadError(
          "download exceeded expected size \{sz} bytes (got \{next})",
        )
      }
    None => ()
  }
  self.chunks.push(chunk)
  self.received = next
  self.received
}

///|
/// Validate an HTTP 206 `Content-Range` response chunk against the current
/// offset and expected total size, then append it.
pub fn PartialDownloadVerifier::push_range_chunk(
  self : PartialDownloadVerifier,
  content_range_hdr : String,
  chunk : Bytes,
) -> Int64 raise UpdaterError {
  let cr = parse_content_range(content_range_hdr)
  if cr.start != self.received {
    raise DownloadError(
      "range start mismatch: expected \{self.received}, got \{cr.start}",
    )
  }
  let span_len = cr.end - cr.start + 1L
  if span_len != chunk.length().to_int64() {
    raise DownloadError(
      "range length \{span_len} != chunk length \{chunk.length()}",
    )
  }
  match (self.expected_size, cr.total) {
    (Some(exp), Some(tot)) =>
      if exp != tot {
        raise DownloadError("range total \{tot} != expected size \{exp}")
      }
    _ => ()
  }
  self.push_chunk(chunk)
}

///|
pub fn PartialDownloadVerifier::finish(
  self : PartialDownloadVerifier,
) -> Bytes raise UpdaterError {
  match self.expected_size {
    Some(sz) =>
      if self.received != sz {
        raise DownloadError(
          "incomplete download: got \{self.received} bytes, expected \{sz}",
        )
      }
    None => ()
  }
  let total = self.received.to_int()
  let out = Array::make(total, b'\x00')
  let mut off = 0
  for c in self.chunks {
    for i in 0..<c.length() {
      out[off + i] = c[i]
    }
    off = off + c.length()
  }
  let joined = Bytes::from_array(out[:])
  let actual = sha256_hex(joined)
  if actual != self.expected_sha256 {
    raise DownloadError(
      "SHA-256 mismatch: actual \{actual}, expected \{self.expected_sha256}",
    )
  }
  joined
}
