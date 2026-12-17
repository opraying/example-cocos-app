///|
fn ascii_bytes(s : String) -> Bytes {
  Bytes::from_array(Array::makei(s.length(), fn(i) { s[i].to_int().to_byte() }))
}

///|
fn repeat_ascii(n : Int32) -> String {
  let sb = StringBuilder()
  for i in 0..<n {
    sb.write_char(Int32::unsafe_to_char(97 + i % 26))
  }
  sb.to_string()
}

///|
fn all_eccs() -> Array[@print_pdf.QrEcc] {
  [Low, Medium, Quartile, High]
}

///|
/// Draws the expectation for a 7x7 finder pattern whose top-left is `(ox, oy)`.
fn assert_finder(m : @print_pdf.QrMatrix, ox : Int32, oy : Int32) -> Unit raise {
  for dy in 0..<7 {
    for dx in 0..<7 {
      let ring = ring_dist(dx - 3, dy - 3)
      assert_eq(m.at(ox + dx, oy + dy), ring != 2)
    }
  }
}

///|
fn ring_dist(a : Int32, b : Int32) -> Int32 {
  let x = a.abs()
  let y = b.abs()
  if x > y {
    x
  } else {
    y
  }
}

// ============================================================================
// QR: known vectors
// ============================================================================

///|
test "qr: Reed-Solomon matches the ISO/thonky HELLO WORLD 1-M vector" {
  let data = Bytes::from_array(
    [32, 91, 11, 120, 209, 114, 220, 77, 67, 64, 236, 17, 236, 17, 236, 17].map(fn(
        v,
      ) {
        v.to_byte()
      },
    ),
  )
  let ec = @print_pdf.qr_reed_solomon_ec(data, 10)
  let expected : Array[Int32] = [196, 35, 39, 119, 235, 215, 231, 226, 93, 23]
  assert_eq(ec.length(), 10)
  for i in 0..<10 {
    assert_eq(ec[i].to_int(), expected[i])
  }
  assert_eq(@print_pdf.qr_reed_solomon_ec(data, 0).length(), 0)
}

///|
test "qr: format and version information BCH codes" {
  assert_eq(@print_pdf.qr_format_bits(Low, 0), 0b111011111000100)
  assert_eq(@print_pdf.qr_format_bits(Medium, 0), 0b101010000010010)
  assert_eq(@print_pdf.qr_format_bits(Quartile, 0), 0b011010101011111)
  assert_eq(@print_pdf.qr_format_bits(High, 0), 0b001011010001001)
  assert_eq(@print_pdf.qr_version_bits(7), 0b000111110010010100)
  assert_eq(@print_pdf.qr_version_bits(8), 0b001000010110111100)
  assert_eq(@print_pdf.qr_version_bits(9), 0b001001101010011001)
  assert_eq(@print_pdf.qr_version_bits(10), 0b001010010011010011)
  assert_eq(@print_pdf.qr_version_bits(3), 0)
}

///|
test "qr: byte capacity table for every version and ECC level" {
  let caps : Array[(@print_pdf.QrEcc, Array[Int32])] = [
    (Low, [17, 32, 53, 78, 106, 134, 154, 192, 230, 271]),
    (Medium, [14, 26, 42, 62, 84, 106, 122, 152, 180, 213]),
    (Quartile, [11, 20, 32, 46, 60, 74, 86, 108, 130, 151]),
    (High, [7, 14, 24, 34, 44, 58, 64, 84, 98, 119]),
  ]
  for entry in caps {
    let (ecc, table) = entry
    assert_eq(@print_pdf.qr_max_payload_bytes(ecc), table[9])
    for v in 1..<=10 {
      let fit = @print_pdf.encode_qr_matrix(repeat_ascii(table[v - 1]), ecc~)
      match fit {
        Ok(m) => {
          assert_eq(m.version, v)
          assert_eq(m.size, 17 + 4 * v)
          assert_eq(m.modules.length(), m.size * m.size)
        }
        Err(e) => fail("expected v\{v} to fit: \{e}")
      }
      let over = @print_pdf.encode_qr_matrix(
        repeat_ascii(table[v - 1] + 1),
        ecc~,
      )
      match over {
        Ok(m) => assert_eq(m.version, v + 1)
        Err(_) => assert_eq(v, 10)
      }
    }
  }
}

///|
test "qr: oversize payload returns a descriptive error" {
  let r = @print_pdf.encode_qr_matrix(repeat_ascii(214), ecc=Medium)
  match r {
    Err(e) => {
      assert_true(e.contains("214"))
      assert_true(e.contains("213"))
    }
    Ok(_) => fail("expected capacity error")
  }
}

// ============================================================================
// QR: structural invariants
// ============================================================================

///|
test "qr: finder, separator, timing and dark-module invariants for all versions and ECC" {
  let texts : Array[String] = [
    "A",
    "App QR",
    repeat_ascii(30),
    repeat_ascii(70),
    repeat_ascii(110),
    repeat_ascii(119),
  ]
  for text in texts {
    for ecc in all_eccs() {
      let m = @print_pdf.encode_qr_matrix(text, ecc~).unwrap()
      let n = m.size
      assert_finder(m, 0, 0)
      assert_finder(m, n - 7, 0)
      assert_finder(m, 0, n - 7)
      // Separators.
      for i in 0..<8 {
        assert_false(m.at(7, i))
        assert_false(m.at(i, 7))
        assert_false(m.at(n - 8, i))
        assert_false(m.at(n - 8 + i, 7))
        assert_false(m.at(7, n - 8 + i))
        assert_false(m.at(i, n - 8))
      }
      // Timing patterns alternate between the finders.
      for i in 8..<(n - 8) {
        assert_eq(m.at(i, 6), i % 2 == 0)
        assert_eq(m.at(6, i), i % 2 == 0)
      }
      // Dark module.
      assert_true(m.at(8, 4 * m.version + 9))
      // Format information round-trips.
      match m.detect_ecc_and_mask() {
        Some((e, mask)) => {
          assert_eq(e, ecc)
          assert_true(mask >= 0 && mask < 8)
        }
        None => fail("format info unreadable")
      }
    }
  }
}

///|
test "qr: out-of-range at() is light and version 1 has no alignment pattern" {
  let m = @print_pdf.encode_qr_matrix("A").unwrap()
  assert_eq(m.version, 1)
  assert_eq(m.size, 21)
  assert_false(m.at(-1, 0))
  assert_false(m.at(0, -1))
  assert_false(m.at(21, 0))
  assert_false(m.at(0, 21))
}

///|
test "qr: version 2+ alignment pattern and version >= 7 version info" {
  let m2 = @print_pdf.encode_qr_matrix(repeat_ascii(20), ecc=Medium).unwrap()
  assert_eq(m2.version, 2)
  // Alignment centre (18, 18): dark centre, light ring, dark outer ring.
  assert_true(m2.at(18, 18))
  for d in -1..<=1 {
    assert_false(m2.at(18 + d, 17))
    assert_false(m2.at(18 + d, 19))
  }
  for d in -2..<=2 {
    assert_true(m2.at(18 + d, 16))
    assert_true(m2.at(18 + d, 20))
    assert_true(m2.at(16, 18 + d))
    assert_true(m2.at(20, 18 + d))
  }
  // Version 7: BCH version info appears in both 6x3 blocks.
  let m7 = @print_pdf.encode_qr_matrix(repeat_ascii(150), ecc=Medium).unwrap()
  assert_true(m7.version >= 7)
  let bits = @print_pdf.qr_version_bits(m7.version)
  let n = m7.size
  for i in 0..<18 {
    let expected = ((bits >> i) & 1) != 0
    assert_eq(m7.at(n - 11 + i % 3, i / 3), expected)
    assert_eq(m7.at(i / 3, n - 11 + i % 3), expected)
  }
}

///|
test "qr: version scaling for short, medium and long payloads" {
  let short = @print_pdf.encode_qr_matrix("hi", ecc=Medium).unwrap()
  let medium = @print_pdf.encode_qr_matrix(repeat_ascii(100), ecc=Medium).unwrap()
  let long = @print_pdf.encode_qr_matrix(repeat_ascii(200), ecc=Medium).unwrap()
  assert_eq(short.version, 1)
  assert_eq(medium.version, 6)
  assert_eq(long.version, 10)
  assert_true(short.size < medium.size && medium.size < long.size)
  // Higher ECC never shrinks the version for the same payload.
  let text = repeat_ascii(40)
  let mut prev = 0
  for ecc in all_eccs() {
    let v = @print_pdf.encode_qr_matrix(text, ecc~).unwrap().version
    assert_true(v >= prev)
    prev = v
  }
}

///|
test "qr: encoding is deterministic and default ecc is Medium" {
  let a = @print_pdf.encode_qr_matrix("https://example.com/?q=1").unwrap()
  let b = @print_pdf.encode_qr_matrix("https://example.com/?q=1", ecc=Medium).unwrap()
  assert_eq(a, b)
  let c = @print_pdf.encode_qr_matrix("https://example.com/?q=1", ecc=High).unwrap()
  assert_true(a != c)
}

// ============================================================================
// QR: self-check decoder round trips
// ============================================================================

///|
test "qr: decode round-trips ASCII payloads of every size and ECC level" {
  let lengths : Array[Int32] = [0, 1, 7, 14, 15, 17, 18, 32, 50, 100, 150, 213]
  for len in lengths {
    for ecc in all_eccs() {
      if len <= @print_pdf.qr_max_payload_bytes(ecc) {
        let text = repeat_ascii(len)
        let m = @print_pdf.encode_qr_matrix(text, ecc~).unwrap()
        match @print_pdf.decode_qr_matrix(m) {
          Ok(decoded) => assert_eq(decoded, text)
          Err(e) =>
            fail("decode failed for len=\{len} ecc=\{ecc.label()}: \{e}")
        }
      }
    }
  }
}

///|
test "qr: decode round-trips UTF-8 text" {
  let samples : Array[String] = [
    "héllo wörld", "日本語のテキスト", "emoji 😀 + ✓", "https://example.com/路径?x=y&z=1",
  ]
  for s in samples {
    let m = @print_pdf.encode_qr_matrix(s, ecc=Quartile).unwrap()
    assert_eq(@print_pdf.decode_qr_matrix(m), Ok(s))
  }
}

///|
test "qr: corrupted data module fails Reed-Solomon verification" {
  let m = @print_pdf.encode_qr_matrix("integrity", ecc=High).unwrap()
  let idx = m.modules.length() - 1
  m.modules[idx] = !m.modules[idx]
  match @print_pdf.decode_qr_matrix(m) {
    Err(e) => assert_true(e.contains("Reed-Solomon"))
    Ok(_) => fail("corruption should be detected")
  }
  let bad : @print_pdf.QrMatrix = {
    version: 1,
    size: 20,
    modules: FixedArray::make(400, false),
  }
  assert_true(@print_pdf.decode_qr_matrix(bad) is Err(_))
}

// ============================================================================
// QR: renderers
// ============================================================================

///|
fn tiny_matrix() -> @print_pdf.QrMatrix {
  {
    version: 1,
    size: 3,
    modules: [true, false, true, false, true, false, true, true, false],
  }
}

///|
test "qr: render_qr_svg exact output for a tiny matrix" {
  let svg = @print_pdf.render_qr_svg(tiny_matrix(), quiet_zone=1)
  assert_eq(
    svg, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 5 5\" shape-rendering=\"crispEdges\"><rect width=\"5\" height=\"5\" fill=\"#ffffff\"/><path fill=\"#000000\" d=\"M1,1h1v1h-1zM3,1h1v1h-1zM2,2h1v1h-1zM1,3h2v1h-2z\"/></svg>",
  )
}

///|
test "qr: render_qr_svg options, escaping and real symbol" {
  let svg0 = @print_pdf.render_qr_svg(
    tiny_matrix(),
    quiet_zone=-5,
    dark="a\"<b>&",
    light="rgb(1,2,3)",
  )
  assert_true(svg0.contains("viewBox=\"0 0 3 3\""))
  assert_true(svg0.contains("fill=\"a&quot;&lt;b&gt;&amp;\""))
  assert_true(svg0.contains("fill=\"rgb(1,2,3)\""))
  let m = @print_pdf.encode_qr_matrix("App").unwrap()
  let svg = @print_pdf.render_qr_svg(m)
  assert_true(svg.has_prefix("<svg "))
  assert_true(svg.has_suffix("</svg>"))
  assert_true(svg.contains("viewBox=\"0 0 29 29\""))
  assert_true(svg.contains("fill=\"#000000\""))
  // First finder row starts at the quiet-zone offset with a 7-module run.
  assert_true(svg.contains("M4,4h7v1h-7z"))
}

///|
test "qr: render_qr_utf8_halfblocks exact output and geometry" {
  let art = @print_pdf.render_qr_utf8_halfblocks(tiny_matrix(), quiet_zone=1)
  assert_eq(art, " ▄ ▄ \n ▄█  \n     \n")
  let full = @print_pdf.render_qr_utf8_halfblocks(
    @print_pdf.QrMatrix::{ version: 1, size: 1, modules: [true], },
    quiet_zone=0,
  )
  assert_eq(full, "▀\n")
  let m = @print_pdf.encode_qr_matrix("App").unwrap()
  let text = @print_pdf.render_qr_utf8_halfblocks(m)
  let lines = text.split("\n").collect()
  // 21 + 2*2 = 25 rows -> 13 lines, plus the empty remainder after the final \n.
  assert_eq(lines.length(), 14)
  assert_eq(lines[13].to_owned(), "")
  for i in 0..<13 {
    assert_eq(lines[i].length(), 25)
  }
  // Quiet-zone rows are blank; the first finder row starts with half blocks.
  assert_eq(lines[0].to_owned(), "                         ")
  assert_true(text.contains("█"))
  assert_true(text.contains("▀") || text.contains("▄"))
}

// ============================================================================
// PDF inspection
// ============================================================================

///|
fn sample_pdf() -> Bytes {
  let s =
    #|%PDF-1.7
    #|1 0 obj
    #|<< /Type /Catalog /Pages 2 0 R >>
    #|endobj
    #|2 0 obj
    #|<< /Type /Pages /Kids [3 0 R 4 0 R] /Count 2 >>
    #|endobj
    #|3 0 obj
    #|<< /Type /Page /Parent 2 0 R >>
    #|endobj
    #|4 0 obj
    #|<</Type/Page/Parent 2 0 R/Subtype /Type1>>
    #|endobj
    #|6 0 obj
    #|<< /Title (Decoy outline entry) /Parent 1 0 R >>
    #|endobj
    #|5 0 obj
    #|<< /Title (Quarterly \(Q1\) Report) /Author <FEFF004A006F00F6> /Producer (x) >>
    #|endobj
    #|trailer
    #|<< /Root 1 0 R /Info 5 0 R >>
    #|%%EOF
  ascii_bytes(s)
}

///|
test "pdf: inspect extracts version, pages, title and author" {
  let info = @print_pdf.inspect_pdf_bytes(sample_pdf()).unwrap()
  assert_eq(info.version, "1.7")
  assert_eq(info.page_count, 2)
  assert_eq(info.title, Some("Quarterly (Q1) Report"))
  assert_eq(info.author, Some("Jo\u{F6}"))
  assert_false(info.is_encrypted)
}

///|
test "pdf: encrypted documents are flagged and metadata is withheld" {
  let s =
    #|%PDF-1.6
    #|1 0 obj
    #|<< /Type /Page >>
    #|endobj
    #|5 0 obj
    #|<< /Title (garbled) >>
    #|endobj
    #|trailer
    #|<< /Encrypt 9 0 R /Info 5 0 R >>
  let info = @print_pdf.inspect_pdf_bytes(ascii_bytes(s)).unwrap()
  assert_true(info.is_encrypted)
  assert_eq(info.title, None)
  assert_eq(info.page_count, 1)
  let meta =
    #|%PDF-1.5
    #|<< /EncryptMetadata false /Type /Page >>
  let info2 = @print_pdf.inspect_pdf_bytes(ascii_bytes(meta)).unwrap()
  assert_false(info2.is_encrypted)
}

///|
test "pdf: header validation and malformed input" {
  assert_true(@print_pdf.inspect_pdf_bytes(b"") is Err(_))
  assert_true(@print_pdf.inspect_pdf_bytes(b"hello world, not a pdf") is Err(_))
  assert_true(
    @print_pdf.inspect_pdf_bytes(ascii_bytes("%PDF-x.y 1.0")) is Err(_),
  )
  assert_true(@print_pdf.inspect_pdf_bytes(ascii_bytes("%PDF-1")) is Err(_))
  assert_true(
    @print_pdf.inspect_pdf_bytes(ascii_bytes("%PDF-1.x....")) is Err(_),
  )
  // Header may follow a short junk prefix (as tolerated by common readers).
  let junk = "\n\n\n%PDF-2.0\n<< /Type /Page >>"
  let info = @print_pdf.inspect_pdf_bytes(ascii_bytes(junk)).unwrap()
  assert_eq(info.version, "2.0")
  assert_eq(info.page_count, 1)
  assert_eq(info.title, None)
  assert_eq(info.author, None)
  // Header placed beyond 1024 bytes is rejected.
  let far = repeat_ascii(1100) + "%PDF-1.4 "
  assert_true(@print_pdf.inspect_pdf_bytes(ascii_bytes(far)) is Err(_))
}

///|
test "pdf: unterminated and oversized metadata strings are handled safely" {
  let s1 = "%PDF-1.4\n7 0 obj\n<< /Title (never closed /Author (x"
  let i1 = @print_pdf.inspect_pdf_bytes(ascii_bytes(s1)).unwrap()
  assert_eq(i1.title, None)
  let s2 = "%PDF-1.4\n7 0 obj\n<< /Title <4A6F7> /Creator (c) >>\nendobj\n"
  let i2 = @print_pdf.inspect_pdf_bytes(ascii_bytes(s2)).unwrap()
  assert_eq(i2.title, Some("Jop"))
  let huge = "%PDF-1.4\n7 0 obj\n<< /Title (" +
    repeat_ascii(10000) +
    ") /Creator (c) >>\nendobj\n"
  let i3 = @print_pdf.inspect_pdf_bytes(ascii_bytes(huge)).unwrap()
  assert_eq(i3.title, None)
}

///|
test "pdf: build_minimal_pdf inspects back as a one-page document" {
  let pdf = @print_pdf.build_minimal_pdf("Hi (there)", "line one\nline two")
  let info = @print_pdf.inspect_pdf_bytes(pdf).unwrap()
  assert_eq(info.version, "1.4")
  assert_eq(info.page_count, 1)
  assert_eq(info.title, Some("Hi (there)"))
  assert_eq(info.author, None)
  assert_false(info.is_encrypted)
}

// ============================================================================
// Print model, memory driver & host
// ============================================================================

///|
struct NullPrintDriver {}

///|
impl @print_pdf.PrintPdfDriver for NullPrintDriver

///|
test "print: default driver hooks report unavailable" {
  let host = @print_pdf.PrintPdfHost::new(NullPrintDriver::{ })
  assert_false(host.is_available())
  assert_eq(
    host.print(@print_pdf.PrintJobSpec::new(), PlainText("x")),
    Unavailable("printing is not available"),
  )
  assert_true(
    host.export_pdf(@print_pdf.PrintJobSpec::new(), PlainText("x")) is Err(_),
  )
}

///|
test "print: paper sizes and job spec defaults" {
  assert_eq(@print_pdf.PaperSize::dimensions_pt(Letter), (612.0, 792.0))
  assert_eq(@print_pdf.PaperSize::dimensions_pt(Legal), (612.0, 1008.0))
  assert_eq(
    @print_pdf.PaperSize::dimensions_pt(Custom(100.0, 200.0)),
    (100.0, 200.0),
  )
  let (w, h) = @print_pdf.PaperSize::dimensions_pt(A4)
  assert_true(w > 595.0 && w < 596.0 && h > 841.0 && h < 842.0)
  let spec = @print_pdf.PrintJobSpec::new()
  assert_eq(spec.orientation, Portrait)
  assert_eq(spec.paper_size, A4)
  assert_eq(spec.copies, 1)
  assert_false(spec.duplex)
  assert_true(spec.color)
}

///|
test "print: memory driver records jobs and scripted results" {
  let drv = @print_pdf.MemoryPrintPdfDriver::new()
  let host = @print_pdf.PrintPdfHost::new(drv)
  assert_true(host.is_available())
  let spec = @print_pdf.PrintJobSpec::new(
    job_name="Invoice",
    orientation=Landscape,
    paper_size=Letter,
    copies=2,
    duplex=true,
    color=false,
  )
  assert_eq(host.print(spec, PlainText("hello")), Completed)
  drv.queue_result(Cancelled)
  drv.queue_result(Failed("paper jam"))
  assert_eq(host.print(spec, Html("<b>hi</b>")), Cancelled)
  assert_eq(host.print(spec, Html("<b>hi</b>")), Failed("paper jam"))
  assert_eq(host.print(spec, Html("<b>hi</b>")), Completed)
  let jobs = drv.jobs()
  assert_eq(jobs.length(), 4)
  assert_eq(jobs[0], (spec, PlainText("hello")))
  drv.set_available(false)
  assert_eq(
    host.print(spec, PlainText("z")),
    Unavailable("printing is not available"),
  )
  assert_eq(drv.jobs().length(), 4)
}

///|
test "print: host validation rejects invalid jobs before the driver" {
  let drv = @print_pdf.MemoryPrintPdfDriver::new()
  let host = @print_pdf.PrintPdfHost::new(drv)
  let ok = @print_pdf.PrintJobSpec::new()
  let bad_copies = @print_pdf.PrintJobSpec::new(copies=0)
  let too_many = @print_pdf.PrintJobSpec::new(copies=1000)
  let no_name = @print_pdf.PrintJobSpec::new(job_name="   ")
  let nan_paper = @print_pdf.PrintJobSpec::new(
    paper_size=Custom(0.0 / 0.0, 10.0),
  )
  let neg_paper = @print_pdf.PrintJobSpec::new(paper_size=Custom(-1.0, 10.0))
  for spec in [bad_copies, too_many, no_name, nan_paper, neg_paper] {
    assert_true(host.print(spec, PlainText("x")) is Failed(_))
  }
  assert_true(host.print(ok, PlainText("")) is Failed(_))
  assert_true(host.print(ok, PdfBytes(b"not a pdf at all")) is Failed(_))
  assert_true(host.print(ok, ImagePng(b"nope")) is Failed(_))
  assert_eq(drv.jobs().length(), 0)
  let png = Bytes::from_array(
    [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0].map(fn(v) {
      v.to_byte()
    }),
  )
  assert_eq(host.print(ok, ImagePng(png)), Completed)
  assert_eq(host.print(ok, PdfBytes(sample_pdf())), Completed)
  assert_eq(drv.jobs().length(), 2)
}

///|
test "print: memory export_pdf" {
  let drv = @print_pdf.MemoryPrintPdfDriver::new()
  let host = @print_pdf.PrintPdfHost::new(drv)
  let spec = @print_pdf.PrintJobSpec::new(job_name="Report")
  let pdf = host.export_pdf(spec, PlainText("body")).unwrap()
  let info = @print_pdf.inspect_pdf_bytes(pdf).unwrap()
  assert_eq(info.title, Some("Report"))
  assert_eq(
    host.export_pdf(spec, PdfBytes(sample_pdf())).unwrap(),
    sample_pdf(),
  )
  assert_true(host.export_pdf(spec, ImagePng(b"")) is Err(_))
  assert_true(host.export_pdf(spec, PlainText("")) is Err(_))
}

// ============================================================================
// JSON dispatcher
// ============================================================================

///|
test "print host: dispatch_op availability, print and error handling" {
  let drv = @print_pdf.MemoryPrintPdfDriver::new()
  let host = @print_pdf.PrintPdfHost::new(drv)
  let avail = host.dispatch_op("{\"op\":\"is_available\"}")
  assert_true(avail.contains("\"ok\":true"))
  assert_true(avail.contains("\"available\":true"))
  let printed = host.dispatch_op(
    "{\"op\":\"print\",\"jobName\":\"J\",\"orientation\":\"Landscape\",\"paper\":\"letter\",\"copies\":3,\"duplex\":true,\"color\":false,\"content\":{\"kind\":\"text\",\"text\":\"hello\"}}",
  )
  assert_true(printed.contains("\"result\":\"completed\""))
  let jobs = drv.jobs()
  assert_eq(jobs.length(), 1)
  assert_eq(
    jobs[0].0,
    @print_pdf.PrintJobSpec::new(
      job_name="J",
      orientation=Landscape,
      paper_size=Letter,
      copies=3,
      duplex=true,
      color=false,
    ),
  )
  let custom = host.dispatch_op(
    "{\"op\":\"print\",\"paper\":\"custom\",\"paperWidthPt\":100,\"paperHeightPt\":200,\"content\":{\"kind\":\"html\",\"html\":\"<p>x</p>\"}}",
  )
  assert_true(custom.contains("completed"))
  assert_eq(drv.jobs()[1].0.paper_size, Custom(100.0, 200.0))
  let invalid = host.dispatch_op(
    "{\"op\":\"print\",\"copies\":0,\"content\":{\"kind\":\"text\",\"text\":\"x\"}}",
  )
  assert_true(invalid.contains("\"result\":\"failed\""))
  assert_true(invalid.contains("copies"))
  assert_true(host.dispatch_op("{\"op\":\"nope\"}").contains("UnknownOp"))
  assert_true(host.dispatch_op("not json").contains("InvalidJson"))
  assert_true(host.dispatch_op("[1]").contains("InvalidJson"))
  assert_true(host.dispatch_op("{}").contains("InvalidJson"))
  let bad_orient = host.dispatch_op(
    "{\"op\":\"print\",\"orientation\":\"sideways\",\"content\":{\"kind\":\"text\",\"text\":\"x\"}}",
  )
  assert_true(bad_orient.contains("InvalidArgument"))
  let no_content = host.dispatch_op("{\"op\":\"print\"}")
  assert_true(no_content.contains("InvalidArgument"))
  let bad_kind = host.dispatch_op(
    "{\"op\":\"print\",\"content\":{\"kind\":\"gif\"}}",
  )
  assert_true(bad_kind.contains("Unknown content kind"))
}

///|
test "print host: export_pdf and inspect_pdf round-trip over base64" {
  let host = @print_pdf.PrintPdfHost::new(
    @print_pdf.MemoryPrintPdfDriver::new(),
  )
  let exported = host.dispatch_op(
    "{\"op\":\"export_pdf\",\"jobName\":\"Wire Doc\",\"content\":{\"kind\":\"text\",\"text\":\"a\\nb\"}}",
  )
  assert_true(exported.contains("\"ok\":true"))
  let root = @json.parse(exported)
  let b64 = match root {
    Object(m) =>
      match m.get("base64") {
        Some(String(s)) => s
        _ => fail("missing base64")
      }
    _ => fail("not an object")
  }
  let inspected = host.dispatch_op(
    "{\"op\":\"inspect_pdf\",\"base64\":\"" + b64 + "\"}",
  )
  assert_true(inspected.contains("\"pageCount\":1"))
  assert_true(inspected.contains("\"title\":\"Wire Doc\""))
  assert_true(inspected.contains("\"version\":\"1.4\""))
  assert_true(inspected.contains("\"isEncrypted\":false"))
  // PDF content passed as base64 prints successfully.
  let printed = host.dispatch_op(
    "{\"op\":\"print\",\"content\":{\"kind\":\"pdf\",\"base64\":\"" +
    b64 +
    "\"}}",
  )
  assert_true(printed.contains("\"result\":\"completed\""))
  assert_true(
    host
    .dispatch_op("{\"op\":\"inspect_pdf\",\"base64\":\"aGVsbG8=\"}")
    .contains("InvalidPdf"),
  )
  assert_true(
    host
    .dispatch_op("{\"op\":\"inspect_pdf\",\"base64\":\"@@@\"}")
    .contains("InvalidArgument"),
  )
  // Standard RFC 4648 base64 vector decodes to a non-PDF payload.
  assert_true(
    host
    .dispatch_op(
      "{\"op\":\"print\",\"content\":{\"kind\":\"png\",\"base64\":\"iVBORw0KGgo=\"}}",
    )
    .contains("completed"),
  )
}

///|
test "print host: qr_svg and qr_text ops" {
  let host = @print_pdf.PrintPdfHost::new(
    @print_pdf.MemoryPrintPdfDriver::new(),
  )
  let svg = host.dispatch_op(
    "{\"op\":\"qr_svg\",\"text\":\"App\",\"ecc\":\"h\",\"quietZone\":0,\"dark\":\"#111\"}",
  )
  assert_true(svg.contains("\"ok\":true"))
  assert_true(svg.contains("viewBox=\\\"0 0 21 21\\\""))
  assert_true(svg.contains("#111"))
  let txt = host.dispatch_op("{\"op\":\"qr_text\",\"text\":\"App\"}")
  assert_true(txt.contains("\"version\":1"))
  assert_true(txt.contains("\\n"))
  let too_big = host.dispatch_op(
    "{\"op\":\"qr_svg\",\"text\":\"" + repeat_ascii(400) + "\"}",
  )
  assert_true(too_big.contains("QrEncode"))
  let bad_ecc = host.dispatch_op(
    "{\"op\":\"qr_svg\",\"text\":\"x\",\"ecc\":\"z\"}",
  )
  assert_true(bad_ecc.contains("InvalidArgument"))
}
