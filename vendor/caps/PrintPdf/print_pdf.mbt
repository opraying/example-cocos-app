///|
/// Portable print & PDF capability: print job model, `PrintPdfDriver` trait with
/// safe "unavailable" defaults, deterministic `MemoryPrintPdfDriver`, pure
/// `inspect_pdf_bytes` sniffer, JSON `PrintPdfHost` dispatcher, and QR-code ops
/// backed by the pure encoder in `qrcode.mbt` (`native+js`, 0 C stubs).

// ============================================================================
// Print job model
// ============================================================================

///|
/// Page orientation for a print job.
#derive(Eq, Debug)
pub(all) enum PrintOrientation {
  Portrait
  Landscape
}

///|
/// Paper size. `Custom(width_pt, height_pt)` uses PostScript points (1/72 in).
#derive(Eq, Debug)
pub(all) enum PaperSize {
  Letter
  A4
  Legal
  Custom(Double, Double)
}

///|
/// Returns the portrait `(width_pt, height_pt)` of `self` in PostScript points.
pub fn PaperSize::dimensions_pt(self : PaperSize) -> (Double, Double) {
  match self {
    Letter => (612.0, 792.0)
    A4 => (595.276, 841.89)
    Legal => (612.0, 1008.0)
    Custom(w, h) => (w, h)
  }
}

///|
/// Print job settings.
#derive(Eq, Debug)
pub(all) struct PrintJobSpec {
  job_name : String
  orientation : PrintOrientation
  paper_size : PaperSize
  copies : Int32
  duplex : Bool
  color : Bool
}

///|
/// Creates a `PrintJobSpec` (portrait A4, one colour copy, simplex by default).
pub fn PrintJobSpec::new(
  job_name~ : String = "App Print Job",
  orientation~ : PrintOrientation = Portrait,
  paper_size~ : PaperSize = A4,
  copies~ : Int32 = 1,
  duplex~ : Bool = false,
  color~ : Bool = true,
) -> PrintJobSpec {
  { job_name, orientation, paper_size, copies, duplex, color, }
}

///|
/// Content to print or export.
#derive(Eq, Debug)
pub(all) enum PrintContent {
  PlainText(String)
  Html(String)
  PdfBytes(Bytes)
  ImagePng(Bytes)
}

///|
/// Outcome of a print request.
#derive(Eq, Debug)
pub(all) enum PrintResult {
  Completed
  Cancelled
  Unavailable(String)
  Failed(String)
}

///|
/// Maximum number of copies accepted by `PrintPdfHost`.
pub const MAX_PRINT_COPIES : Int32 = 999

///|
/// Validates a print request; returns an error message when it is unacceptable.
pub fn validate_print_job(
  spec : PrintJobSpec,
  content : PrintContent,
) -> String? {
  if spec.job_name.trim().to_owned() == "" {
    return Some("job_name must not be empty")
  }
  if spec.copies < 1 || spec.copies > MAX_PRINT_COPIES {
    return Some("copies must be in 1..=\{MAX_PRINT_COPIES}, got \{spec.copies}")
  }
  match spec.paper_size {
    Custom(w, h) =>
      if w.is_nan() ||
        h.is_nan() ||
        w.is_inf() ||
        h.is_inf() ||
        w <= 0.0 ||
        h <= 0.0 ||
        w > 14400.0 ||
        h > 14400.0 {
        return Some("custom paper size must be finite and within (0, 14400] pt")
      }
    _ => ()
  }
  match content {
    PlainText(s) =>
      if s == "" {
        return Some("print content must not be empty")
      }
    Html(s) => if s == "" { return Some("print content must not be empty") }
    PdfBytes(b) =>
      match inspect_pdf_bytes(b) {
        Ok(_) => ()
        Err(e) => return Some("invalid PDF content: \{e}")
      }
    ImagePng(b) =>
      if !has_png_signature(b) {
        return Some("invalid PNG content: missing PNG signature")
      }
  }
  None
}

///|
fn has_png_signature(b : Bytes) -> Bool {
  if b.length() < 8 {
    return false
  }
  let sig : Array[Int32] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
  for i in 0..<8 {
    if b[i].to_int() != sig[i] {
      return false
    }
  }
  true
}

// ============================================================================
// Pure PDF inspection
// ============================================================================

///|
/// Lightweight facts extracted from a PDF byte buffer.
#derive(Eq, Debug)
pub(all) struct PdfDocumentInfo {
  version : String
  page_count : Int32
  title : String?
  author : String?
  is_encrypted : Bool
}

///|
fn is_pdf_ws(b : Int32) -> Bool {
  b == 0 || b == 9 || b == 10 || b == 12 || b == 13 || b == 32
}

///|
fn is_pdf_delim(b : Int32) -> Bool {
  b == 40 ||
  b == 41 ||
  b == 60 ||
  b == 62 ||
  b == 91 ||
  b == 93 ||
  b == 123 ||
  b == 125 ||
  b == 47 ||
  b == 37
}

///|
fn is_pdf_regular(b : Int32) -> Bool {
  !is_pdf_ws(b) && !is_pdf_delim(b)
}

///|
fn pdf_match_at(data : Bytes, pos : Int32, pat : Bytes) -> Bool {
  if pos < 0 || pos + pat.length() > data.length() {
    return false
  }
  for k in 0..<pat.length() {
    if data[pos + k] != pat[k] {
      return false
    }
  }
  true
}

///|
/// Finds `pat` in `data[from, limit)`; returns `-1` when absent.
fn pdf_find(data : Bytes, pat : Bytes, from : Int32, limit : Int32) -> Int32 {
  let end = if limit > data.length() { data.length() } else { limit }
  let mut i = if from < 0 { 0 } else { from }
  while i + pat.length() <= end {
    if pdf_match_at(data, i, pat) {
      return i
    }
    i += 1
  }
  -1
}

///|
fn pdf_skip_ws(data : Bytes, from : Int32, limit : Int32) -> Int32 {
  let mut i = from
  while i < limit && is_pdf_ws(data[i].to_int()) {
    i += 1
  }
  i
}

///|
/// True when a PDF name `key` (e.g. `/Encrypt`) starts at `pos` and is not a
/// prefix of a longer name (e.g. `/EncryptMetadata`).
fn pdf_key_at(data : Bytes, pos : Int32, key : Bytes) -> Bool {
  if !pdf_match_at(data, pos, key) {
    return false
  }
  let next = pos + key.length()
  next >= data.length() || !is_pdf_regular(data[next].to_int())
}

///|
fn pdf_contains_key(data : Bytes, key : Bytes) -> Bool {
  let mut i = 0
  while true {
    let p = pdf_find(data, key, i, data.length())
    if p < 0 {
      return false
    }
    if pdf_key_at(data, p, key) {
      return true
    }
    i = p + 1
  }
  false
}

///|
fn pdf_count_pages(data : Bytes) -> Int32 {
  let mut count = 0
  let mut i = 0
  let len = data.length()
  while true {
    let p = pdf_find(data, b"/Type", i, len)
    if p < 0 {
      break
    }
    i = p + 5
    if i < len && is_pdf_regular(data[i].to_int()) {
      continue
    }
    let j = pdf_skip_ws(data, i, len)
    if pdf_key_at(data, j, b"/Page") {
      count += 1
    }
  }
  count
}

///|
fn pdf_char_from_cp(cp : Int32) -> Char {
  if cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) {
    Int32::unsafe_to_char(0xFFFD)
  } else {
    Int32::unsafe_to_char(cp)
  }
}

///|
/// Decodes a PDF text string (UTF-16BE with BOM, UTF-8 with BOM, otherwise
/// Latin-1 as an approximation of PDFDocEncoding).
fn pdf_decode_text(raw : Array[Int32]) -> String {
  let sb = StringBuilder()
  let n = raw.length()
  if n >= 2 && raw[0] == 0xFE && raw[1] == 0xFF {
    let mut i = 2
    while i + 1 < n {
      let u = (raw[i] << 8) | raw[i + 1]
      i += 2
      if u >= 0xD800 && u <= 0xDBFF {
        if i + 1 < n {
          let lo = (raw[i] << 8) | raw[i + 1]
          if lo >= 0xDC00 && lo <= 0xDFFF {
            i += 2
            sb.write_char(
              pdf_char_from_cp(0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)),
            )
            continue
          }
        }
        sb.write_char(Int32::unsafe_to_char(0xFFFD))
      } else {
        sb.write_char(pdf_char_from_cp(u))
      }
    }
  } else if n >= 3 && raw[0] == 0xEF && raw[1] == 0xBB && raw[2] == 0xBF {
    let rest : Array[Int32] = []
    for i in 3..<n {
      rest.push(raw[i])
    }
    match qr_utf8_decode(rest) {
      Ok(s) => sb.write_string(s)
      Err(_) =>
        for b in rest {
          sb.write_char(pdf_char_from_cp(b))
        }
    }
  } else {
    for b in raw {
      sb.write_char(pdf_char_from_cp(b))
    }
  }
  sb.to_string()
}

///|
fn pdf_hex_val(b : Int32) -> Int32 {
  if b >= 48 && b <= 57 {
    b - 48
  } else if b >= 65 && b <= 70 {
    b - 55
  } else if b >= 97 && b <= 102 {
    b - 87
  } else {
    -1
  }
}

///|
/// Maximum accepted PDF metadata string length in bytes.
const PDF_MAX_META_BYTES : Int32 = 4096

///|
/// Parses a `( ... )` literal string at `pos` (pointing at `(`); `None` if
/// unterminated or longer than `PDF_MAX_META_BYTES`.
fn pdf_parse_literal(data : Bytes, pos : Int32, limit : Int32) -> Array[Int32]? {
  let out : Array[Int32] = []
  let mut i = pos + 1
  let mut depth = 1
  while i < limit {
    let c = data[i].to_int()
    i += 1
    if out.length() > PDF_MAX_META_BYTES {
      return None
    }
    if c == 92 {
      if i >= limit {
        return None
      }
      let e = data[i].to_int()
      i += 1
      match e {
        110 => out.push(10)
        114 => out.push(13)
        116 => out.push(9)
        98 => out.push(8)
        102 => out.push(12)
        13 => if i < limit && data[i].to_int() == 10 { i += 1 }
        10 => ()
        _ =>
          if e >= 48 && e <= 55 {
            let mut v = e - 48
            let mut k = 0
            while k < 2 && i < limit {
              let d = data[i].to_int()
              if d >= 48 && d <= 55 {
                v = v * 8 + (d - 48)
                i += 1
                k += 1
              } else {
                break
              }
            }
            out.push(v & 0xFF)
          } else {
            out.push(e)
          }
      }
    } else if c == 40 {
      depth += 1
      out.push(c)
    } else if c == 41 {
      depth -= 1
      if depth == 0 {
        return Some(out)
      }
      out.push(c)
    } else {
      out.push(c)
    }
  }
  None
}

///|
/// Parses a `<hex>` string at `pos` (pointing at `<`).
fn pdf_parse_hex(data : Bytes, pos : Int32, limit : Int32) -> Array[Int32]? {
  let out : Array[Int32] = []
  let mut i = pos + 1
  let mut hi = -1
  while i < limit {
    let c = data[i].to_int()
    i += 1
    if c == 62 {
      if hi >= 0 {
        out.push(hi * 16)
      }
      return Some(out)
    }
    if is_pdf_ws(c) {
      continue
    }
    let v = pdf_hex_val(c)
    if v < 0 || out.length() > PDF_MAX_META_BYTES {
      return None
    }
    if hi < 0 {
      hi = v
    } else {
      out.push(hi * 16 + v)
      hi = -1
    }
  }
  None
}

///|
/// Extracts the string value of dictionary key `key` within `data[start, end)`.
fn pdf_extract_string(
  data : Bytes,
  key : Bytes,
  start : Int32,
  end : Int32,
) -> String? {
  let mut i = start
  while true {
    let p = pdf_find(data, key, i, end)
    if p < 0 {
      return None
    }
    i = p + 1
    if !pdf_key_at(data, p, key) {
      continue
    }
    let j = pdf_skip_ws(data, p + key.length(), end)
    if j >= end {
      return None
    }
    let c = data[j].to_int()
    let raw : Array[Int32]? = if c == 40 {
      pdf_parse_literal(data, j, end)
    } else if c == 60 && !(j + 1 < end && data[j + 1].to_int() == 60) {
      pdf_parse_hex(data, j, end)
    } else {
      None
    }
    match raw {
      Some(bytes) => {
        let s = pdf_decode_text(bytes)
        return if s == "" { None } else { Some(s) }
      }
      None => ()
    }
  }
  None
}

///|
fn pdf_read_uint(data : Bytes, from : Int32, limit : Int32) -> (Int32, Int32)? {
  let mut i = from
  let mut v = 0
  let mut digits = 0
  while i < limit {
    let c = data[i].to_int()
    if c < 48 || c > 57 || digits >= 9 {
      break
    }
    v = v * 10 + (c - 48)
    digits += 1
    i += 1
  }
  if digits == 0 {
    None
  } else {
    Some((v, i))
  }
}

///|
/// Locates the byte range of the document Info dictionary object.
fn pdf_info_range(data : Bytes) -> (Int32, Int32)? {
  let len = data.length()
  // Last trailer `/Info N G R` reference (latest incremental update wins).
  let mut ref_obj = -1
  let mut ref_gen = 0
  let mut i = 0
  while true {
    let p = pdf_find(data, b"/Info", i, len)
    if p < 0 {
      break
    }
    i = p + 1
    if !pdf_key_at(data, p, b"/Info") {
      continue
    }
    let a = pdf_skip_ws(data, p + 5, len)
    match pdf_read_uint(data, a, len) {
      Some((n, after_n)) => {
        let b = pdf_skip_ws(data, after_n, len)
        match pdf_read_uint(data, b, len) {
          Some((g, after_g)) => {
            let c = pdf_skip_ws(data, after_g, len)
            if c < len && data[c].to_int() == 82 {
              ref_obj = n
              ref_gen = g
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }
  if ref_obj >= 0 {
    let pat = Bytes::from_array(
      Array::makei("\{ref_obj} \{ref_gen} obj".length(), fn(k) {
        "\{ref_obj} \{ref_gen} obj"[k].to_int().to_byte()
      }),
    )
    let mut last = -1
    let mut s = 0
    while true {
      let q = pdf_find(data, pat, s, len)
      if q < 0 {
        break
      }
      s = q + 1
      if q == 0 || !(data[q - 1].to_int() >= 48 && data[q - 1].to_int() <= 57) {
        last = q
      }
    }
    if last >= 0 {
      let e = pdf_find(data, b"endobj", last, len)
      return Some((last, if e < 0 { len } else { e }))
    }
  }
  // Fallback: the object containing the first Info-only key.
  let keys : Array[Bytes] = [
    b"/Producer", b"/Creator", b"/CreationDate", b"/Author",
  ]
  let mut first = -1
  for k in keys {
    let p = pdf_find(data, k, 0, len)
    if p >= 0 && (first < 0 || p < first) {
      first = p
    }
  }
  if first < 0 {
    return None
  }
  let mut start = 0
  let mut s = 0
  while true {
    let q = pdf_find(data, b" obj", s, first)
    if q < 0 {
      break
    }
    start = q
    s = q + 1
  }
  let e = pdf_find(data, b"endobj", first, len)
  Some((start, if e < 0 { len } else { e }))
}

///|
/// Inspects a PDF byte buffer without any parser dependency.
///
/// Validates the `%PDF-x.y` header (within the first 1024 bytes), detects
/// `/Encrypt`, counts `/Type /Page` objects (excluding `/Type /Pages`), and
/// reads `/Title` / `/Author` from the Info dictionary (literal or hex strings,
/// UTF-16BE / UTF-8 / Latin-1). PDFs that keep page objects inside compressed
/// object streams report `page_count = 0`. Metadata of encrypted documents is
/// not decoded (`None`).
pub fn inspect_pdf_bytes(data : Bytes) -> Result[PdfDocumentInfo, String] {
  let len = data.length()
  if len < 8 {
    return Err("data too short to be a PDF (\{len} bytes)")
  }
  let head = pdf_find(data, b"%PDF-", 0, 1024)
  if head < 0 {
    return Err("missing %PDF- header")
  }
  if head + 8 > len {
    return Err("truncated PDF header")
  }
  let major = data[head + 5].to_int()
  let dot = data[head + 6].to_int()
  let minor = data[head + 7].to_int()
  if major < 48 || major > 57 || dot != 46 || minor < 48 || minor > 57 {
    return Err("malformed PDF version in header")
  }
  let version = "\{major - 48}.\{minor - 48}"
  let encrypted = pdf_contains_key(data, b"/Encrypt")
  let page_count = pdf_count_pages(data)
  let mut title : String? = None
  let mut author : String? = None
  if !encrypted {
    match pdf_info_range(data) {
      Some((s, e)) => {
        title = pdf_extract_string(data, b"/Title", s, e)
        author = pdf_extract_string(data, b"/Author", s, e)
      }
      None => ()
    }
  }
  Ok({ version, page_count, title, author, is_encrypted: encrypted, })
}

// ============================================================================
// Minimal PDF writer (used by MemoryPrintPdfDriver export)
// ============================================================================

///|
fn pdf_ascii_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    let c = ch.to_int()
    if c == 40 || c == 41 || c == 92 {
      sb.write_char('\\')
      sb.write_char(ch)
    } else if c >= 32 && c <= 126 {
      sb.write_char(ch)
    } else {
      sb.write_char('?')
    }
  }
  sb.to_string()
}

///|
fn pad10(n : Int32) -> String {
  let s = n.to_string()
  let sb = StringBuilder()
  for _ in 0..<(10 - s.length()) {
    sb.write_char('0')
  }
  sb.write_string(s)
  sb.to_string()
}

///|
/// Builds a tiny valid single-page PDF 1.4 (Helvetica 12 pt text, Info `/Title`).
/// Non-ASCII characters are replaced by `?`.
pub fn build_minimal_pdf(title : String, text : String) -> Bytes {
  let content = StringBuilder()
  content.write_string("BT /F1 12 Tf 72 720 Td 14 TL\n")
  for line in text.split("\n") {
    let l = line.to_owned()
    content.write_string("(\{pdf_ascii_escape(l)}) Tj T*\n")
  }
  content.write_string("ET")
  let stream = content.to_string()
  let objs : Array[String] = [
    "<< /Type /Catalog /Pages 2 0 R >>",
    "<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
    "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>",
    "<< /Length \{stream.length()} >>\nstream\n\{stream}\nendstream",
    "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
    "<< /Title (\{pdf_ascii_escape(title)}) /Producer (App) >>",
  ]
  let sb = StringBuilder()
  sb.write_string("%PDF-1.4\n")
  let mut pos = 9
  let offsets : Array[Int32] = []
  for i in 0..<objs.length() {
    offsets.push(pos)
    let chunk = "\{i + 1} 0 obj\n\{objs[i]}\nendobj\n"
    sb.write_string(chunk)
    pos += chunk.length()
  }
  sb.write_string("xref\n0 \{objs.length() + 1}\n0000000000 65535 f \n")
  for off in offsets {
    sb.write_string("\{pad10(off)} 00000 n \n")
  }
  sb.write_string(
    "trailer\n<< /Size \{objs.length() + 1} /Root 1 0 R /Info 6 0 R >>\nstartxref\n\{pos}\n%%EOF\n",
  )
  let s = sb.to_string()
  Bytes::from_array(Array::makei(s.length(), fn(i) { s[i].to_int().to_byte() }))
}

// ============================================================================
// Driver trait & deterministic memory driver
// ============================================================================

///|
/// Backend abstraction implemented by each OS print adapter
/// (`UIPrintInteractionController`, `PrintManager`, `GtkPrintOperation`,
/// Windows print dialog, `window.print`) or `MemoryPrintPdfDriver`.
/// Every method has a safe "unavailable" default.
pub(open) trait PrintPdfDriver {
  fn is_available(Self) -> Bool = _
  fn print_content(Self, PrintJobSpec, PrintContent) -> PrintResult = _
  fn export_pdf(Self, PrintJobSpec, PrintContent) -> Result[Bytes, String] = _
}

///|
impl PrintPdfDriver with fn is_available(_self) {
  false
}

///|
impl PrintPdfDriver with fn print_content(_self, _spec, _content) {
  Unavailable("printing is not available on this platform")
}

///|
impl PrintPdfDriver with fn export_pdf(_self, _spec, _content) {
  Err("PDF export is not available on this platform")
}

///|
/// Deterministic in-memory print driver for headless tests.
pub struct MemoryPrintPdfDriver {
  priv mut available : Bool
  priv scripted : Array[PrintResult]
  priv jobs : Array[(PrintJobSpec, PrintContent)]
}

///|
pub fn MemoryPrintPdfDriver::new() -> MemoryPrintPdfDriver {
  { available: true, scripted: [], jobs: [], }
}

///|
/// Enables or disables the simulated print service.
pub fn MemoryPrintPdfDriver::set_available(
  self : MemoryPrintPdfDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Queues the result for the next accepted print job (FIFO); the default is `Completed`.
pub fn MemoryPrintPdfDriver::queue_result(
  self : MemoryPrintPdfDriver,
  result : PrintResult,
) -> Unit {
  self.scripted.push(result)
}

///|
/// Returns a copy of every job received by `print_content`.
pub fn MemoryPrintPdfDriver::jobs(
  self : MemoryPrintPdfDriver,
) -> Array[(PrintJobSpec, PrintContent)] {
  self.jobs.copy()
}

///|
pub impl PrintPdfDriver for MemoryPrintPdfDriver with fn is_available(self) {
  self.available
}

///|
pub impl PrintPdfDriver for MemoryPrintPdfDriver with fn print_content(
  self,
  spec,
  content,
) {
  if !self.available {
    return Unavailable("print service unavailable")
  }
  self.jobs.push((spec, content))
  if self.scripted.length() > 0 {
    self.scripted.remove(0)
  } else {
    Completed
  }
}

///|
pub impl PrintPdfDriver for MemoryPrintPdfDriver with fn export_pdf(
  self,
  spec,
  content,
) {
  if !self.available {
    return Err("print service unavailable")
  }
  match content {
    PdfBytes(b) =>
      match inspect_pdf_bytes(b) {
        Ok(_) => Ok(b)
        Err(e) => Err(e)
      }
    PlainText(t) => Ok(build_minimal_pdf(spec.job_name, t))
    Html(h) => Ok(build_minimal_pdf(spec.job_name, h))
    ImagePng(_) =>
      Err("PNG-to-PDF export is not supported by MemoryPrintPdfDriver")
  }
}

///|
pub extend MemoryPrintPdfDriver with PrintPdfDriver::{
  is_available,
  print_content,
  export_pdf,
}

// ============================================================================
// Base64 (standard alphabet) for JSON byte payloads
// ============================================================================

///|
const B64_ALPHABET : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
fn base64_encode(data : Bytes) -> String {
  let sb = StringBuilder()
  let n = data.length()
  let mut i = 0
  while i < n {
    let b0 = data[i].to_int()
    let b1 = if i + 1 < n { data[i + 1].to_int() } else { 0 }
    let b2 = if i + 2 < n { data[i + 2].to_int() } else { 0 }
    let v = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(B64_ALPHABET[(v >> 18) & 63].unsafe_to_char())
    sb.write_char(B64_ALPHABET[(v >> 12) & 63].unsafe_to_char())
    sb.write_char(
      if i + 1 < n {
        B64_ALPHABET[(v >> 6) & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    sb.write_char(
      if i + 2 < n {
        B64_ALPHABET[v & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    i += 3
  }
  sb.to_string()
}

///|
fn b64_val(c : Int32) -> Int32 {
  if c >= 65 && c <= 90 {
    c - 65
  } else if c >= 97 && c <= 122 {
    c - 71
  } else if c >= 48 && c <= 57 {
    c + 4
  } else if c == 43 {
    62
  } else if c == 47 {
    63
  } else {
    -1
  }
}

///|
fn base64_decode(s : String) -> Result[Bytes, String] {
  let out : Array[Byte] = []
  let mut acc = 0
  let mut bits = 0
  let mut pad = 0
  for ch in s {
    let c = ch.to_int()
    if c == 32 || c == 10 || c == 13 || c == 9 {
      continue
    }
    if c == 61 {
      pad += 1
      continue
    }
    if pad > 0 {
      return Err("invalid base64: data after padding")
    }
    let v = b64_val(c)
    if v < 0 {
      return Err("invalid base64 character")
    }
    acc = (acc << 6) | v
    bits += 6
    if bits >= 8 {
      bits -= 8
      out.push(((acc >> bits) & 0xFF).to_byte())
      acc = acc & ((1 << bits) - 1)
    }
  }
  if pad > 2 {
    return Err("invalid base64 padding")
  }
  Ok(Bytes::from_array(out))
}

// ============================================================================
// PrintPdfHost & JSON dispatcher
// ============================================================================

///|
/// Print / PDF / QR coordinator over a `PrintPdfDriver`.
pub struct PrintPdfHost[D] {
  priv driver : D
}

///|
pub fn[D] PrintPdfHost::new(driver : D) -> PrintPdfHost[D] {
  { driver, }
}

///|
pub fn[D] PrintPdfHost::driver(self : PrintPdfHost[D]) -> D {
  self.driver
}

///|
pub fn[D : PrintPdfDriver] PrintPdfHost::is_available(
  self : PrintPdfHost[D],
) -> Bool {
  self.driver.is_available()
}

///|
/// Validates then prints `content`. Returns `Unavailable` when the driver has no
/// print service and `Failed` for invalid requests.
pub fn[D : PrintPdfDriver] PrintPdfHost::print(
  self : PrintPdfHost[D],
  spec : PrintJobSpec,
  content : PrintContent,
) -> PrintResult {
  if !self.driver.is_available() {
    return Unavailable("printing is not available")
  }
  match validate_print_job(spec, content) {
    Some(msg) => Failed(msg)
    None => self.driver.print_content(spec, content)
  }
}

///|
/// Validates then exports `content` to PDF bytes.
pub fn[D : PrintPdfDriver] PrintPdfHost::export_pdf(
  self : PrintPdfHost[D],
  spec : PrintJobSpec,
  content : PrintContent,
) -> Result[Bytes, String] {
  match validate_print_job(spec, content) {
    Some(msg) => Err(msg)
    None => self.driver.export_pdf(spec, content)
  }
}

///|
priv suberror PrintWireError {
  PrintWireError(String)
}

///|
fn ok_json(extra : Array[(String, Json)]) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(true))
  for pair in extra {
    m.set(pair.0, pair.1)
  }
  Json::object(m).stringify()
}

///|
fn err_json(kind : String, message : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("errorKind", Json::string(kind))
  m.set("error", Json::string(message))
  Json::object(m).stringify()
}

///|
fn wire_str(
  obj : Map[String, Json],
  key : String,
  default : String?,
) -> String raise PrintWireError {
  match obj.get(key) {
    Some(String(s)) => s
    None | Some(Null) =>
      match default {
        Some(d) => d
        None => raise PrintWireError("Missing field '\{key}'")
      }
    _ => raise PrintWireError("Expected string for field '\{key}'")
  }
}

///|
fn wire_bool(
  obj : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise PrintWireError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    _ => raise PrintWireError("Expected boolean for field '\{key}'")
  }
}

///|
fn wire_int(
  obj : Map[String, Json],
  key : String,
  default : Int32,
) -> Int32 raise PrintWireError {
  match obj.get(key) {
    None | Some(Null) => default
    Some(Number(n, ..)) => {
      let i = n.to_int()
      if i.to_double() != n {
        raise PrintWireError("Expected integer for field '\{key}'")
      }
      i
    }
    _ => raise PrintWireError("Expected integer for field '\{key}'")
  }
}

///|
fn wire_num(
  obj : Map[String, Json],
  key : String,
) -> Double raise PrintWireError {
  match obj.get(key) {
    Some(Number(n, ..)) => n
    _ => raise PrintWireError("Missing or non-number field '\{key}'")
  }
}

///|
fn lower_ascii(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    let c = ch.to_int()
    if c >= 65 && c <= 90 {
      sb.write_char(Int32::unsafe_to_char(c + 32))
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn parse_print_job(
  obj : Map[String, Json],
) -> PrintJobSpec raise PrintWireError {
  let orientation = match
    lower_ascii(wire_str(obj, "orientation", Some("portrait"))) {
    "portrait" => Portrait
    "landscape" => Landscape
    other => raise PrintWireError("Unknown orientation '\{other}'")
  }
  let paper = match lower_ascii(wire_str(obj, "paper", Some("a4"))) {
    "a4" => A4
    "letter" => Letter
    "legal" => Legal
    "custom" =>
      Custom(wire_num(obj, "paperWidthPt"), wire_num(obj, "paperHeightPt"))
    other => raise PrintWireError("Unknown paper size '\{other}'")
  }
  {
    job_name: wire_str(obj, "jobName", Some("App Print Job")),
    orientation,
    paper_size: paper,
    copies: wire_int(obj, "copies", 1),
    duplex: wire_bool(obj, "duplex", false),
    color: wire_bool(obj, "color", true),
  }
}

///|
fn parse_print_content(
  obj : Map[String, Json],
) -> PrintContent raise PrintWireError {
  let c = match obj.get("content") {
    Some(Object(m)) => m
    _ => raise PrintWireError("Missing object field 'content'")
  }
  let decode = fn(key : String) -> Bytes raise PrintWireError {
    match base64_decode(wire_str(c, key, None)) {
      Ok(b) => b
      Err(e) => raise PrintWireError(e)
    }
  }
  match lower_ascii(wire_str(c, "kind", None)) {
    "text" => PlainText(wire_str(c, "text", None))
    "html" => Html(wire_str(c, "html", None))
    "pdf" => PdfBytes(decode("base64"))
    "png" => ImagePng(decode("base64"))
    other => raise PrintWireError("Unknown content kind '\{other}'")
  }
}

///|
fn parse_qr_ecc(obj : Map[String, Json]) -> QrEcc raise PrintWireError {
  match lower_ascii(wire_str(obj, "ecc", Some("m"))) {
    "l" | "low" => Low
    "m" | "medium" => Medium
    "q" | "quartile" => Quartile
    "h" | "high" => High
    other => raise PrintWireError("Unknown ECC level '\{other}'")
  }
}

///|
fn print_result_json(r : PrintResult) -> String {
  match r {
    Completed => ok_json([("result", Json::string("completed"))])
    Cancelled => ok_json([("result", Json::string("cancelled"))])
    Unavailable(m) =>
      ok_json([
        ("result", Json::string("unavailable")),
        ("message", Json::string(m)),
      ])
    Failed(m) =>
      ok_json([("result", Json::string("failed")), ("message", Json::string(m))])
  }
}

///|
fn pdf_info_json(info : PdfDocumentInfo) -> Json {
  let m : Map[String, Json] = Map([])
  m.set("version", Json::string(info.version))
  m.set("pageCount", Json::number(info.page_count.to_double()))
  m.set(
    "title",
    match info.title {
      Some(t) => Json::string(t)
      None => Json::null()
    },
  )
  m.set(
    "author",
    match info.author {
      Some(a) => Json::string(a)
      None => Json::null()
    },
  )
  m.set("isEncrypted", Json::boolean(info.is_encrypted))
  Json::object(m)
}

///|
/// Executes one JSON host command and returns a structured JSON response.
///
/// Ops: `is_available`, `print` (`jobName`, `orientation`, `paper`,
/// `paperWidthPt`/`paperHeightPt`, `copies`, `duplex`, `color`, `content` with
/// `kind` = `text`/`html`/`pdf`/`png`), `export_pdf` (same fields, returns
/// `base64`), `inspect_pdf` (`base64`), `qr_svg` and `qr_text` (`text`, `ecc`,
/// `quietZone`, and for SVG `dark` / `light`).
pub fn[D : PrintPdfDriver] PrintPdfHost::dispatch_op(
  self : PrintPdfHost[D],
  op_json : String,
) -> String {
  let root = @json.parse(op_json) catch {
    err => return err_json("InvalidJson", "JSON parse error: \{err}")
  }
  let obj = match root {
    Object(m) => m
    _ => return err_json("InvalidJson", "Expected top-level JSON object")
  }
  let op = wire_str(obj, "op", None) catch {
    PrintWireError(msg) => return err_json("InvalidJson", msg)
  }
  try {
    match op {
      "is_available" =>
        ok_json([("available", Json::boolean(self.is_available()))])
      "print" => {
        let spec = parse_print_job(obj)
        let content = parse_print_content(obj)
        print_result_json(self.print(spec, content))
      }
      "export_pdf" => {
        let spec = parse_print_job(obj)
        let content = parse_print_content(obj)
        match self.export_pdf(spec, content) {
          Ok(b) =>
            ok_json([
              ("base64", Json::string(base64_encode(b))),
              ("byteLength", Json::number(b.length().to_double())),
            ])
          Err(e) => err_json("ExportFailed", e)
        }
      }
      "inspect_pdf" => {
        let b = match base64_decode(wire_str(obj, "base64", None)) {
          Ok(b) => b
          Err(e) => raise PrintWireError(e)
        }
        match inspect_pdf_bytes(b) {
          Ok(info) => ok_json([("info", pdf_info_json(info))])
          Err(e) => err_json("InvalidPdf", e)
        }
      }
      "qr_svg" | "qr_text" => {
        let text = wire_str(obj, "text", None)
        let ecc = parse_qr_ecc(obj)
        match encode_qr_matrix(text, ecc~) {
          Err(e) => err_json("QrEncode", e)
          Ok(m) =>
            if op == "qr_svg" {
              let svg = render_qr_svg(
                m,
                quiet_zone=wire_int(obj, "quietZone", 4),
                dark=wire_str(obj, "dark", Some("#000000")),
                light=wire_str(obj, "light", Some("#ffffff")),
              )
              ok_json([
                ("svg", Json::string(svg)),
                ("version", Json::number(m.version.to_double())),
              ])
            } else {
              let art = render_qr_utf8_halfblocks(
                m,
                quiet_zone=wire_int(obj, "quietZone", 2),
              )
              ok_json([
                ("text", Json::string(art)),
                ("version", Json::number(m.version.to_double())),
              ])
            }
        }
      }
      other => err_json("UnknownOp", "Unknown PrintPdfHost op '\{other}'")
    }
  } catch {
    PrintWireError(msg) => err_json("InvalidArgument", msg)
  }
}
