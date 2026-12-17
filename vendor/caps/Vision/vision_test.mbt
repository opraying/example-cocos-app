///|
test "BarcodeSymbology wire name round-trip and VisionRect geometry" {
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("QR_CODE"),
    @vision.BarcodeSymbology::Qr,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("ean-13"),
    @vision.BarcodeSymbology::Ean13,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("ean8"),
    @vision.BarcodeSymbology::Ean8,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("upc-a"),
    @vision.BarcodeSymbology::UpcA,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("code_128"),
    @vision.BarcodeSymbology::Code128,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("code39"),
    @vision.BarcodeSymbology::Code39,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("data-matrix"),
    @vision.BarcodeSymbology::DataMatrix,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("pdf417"),
    @vision.BarcodeSymbology::Pdf417,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("aztec"),
    @vision.BarcodeSymbology::Aztec,
  )
  assert_eq(
    @vision.BarcodeSymbology::from_wire_name("maxicode"),
    @vision.BarcodeSymbology::Other("maxicode"),
  )
  assert_eq(@vision.BarcodeSymbology::DataMatrix.wire_name(), "data_matrix")
  assert_eq(@vision.BarcodeSymbology::Other("itf").wire_name(), "itf")

  let r = @vision.VisionRect::new(10.0, 20.0, 100.0, 50.0)
  assert_eq(r.area(), 5000.0)
  assert_true(r.contains_point(10.0, 20.0))
  assert_true(r.contains_point(60.0, 45.0))
  assert_false(r.contains_point(111.0, 45.0))
  assert_eq(@vision.VisionRect::zero().area(), 0.0)
}

///|
test "VisionHost analyze_image, extract_text, and symbology-filtered scan_barcodes" {
  let drv = @vision.MemoryVisionDriver::new()
  let qr : @vision.VisionBarcode = {
    symbology: @vision.BarcodeSymbology::Qr,
    payload: "https://example.com",
    bounds: @vision.VisionRect::new(0.1, 0.1, 0.3, 0.3),
  }
  let ean : @vision.VisionBarcode = {
    symbology: @vision.BarcodeSymbology::Ean13,
    payload: "4006381333931",
    bounds: @vision.VisionRect::new(0.5, 0.5, 0.4, 0.2),
  }
  let analysis : @vision.VisionAnalysis = {
    barcodes: [qr, ean],
    text_blocks: [
      {
        text: "TOTAL $19.99",
        confidence: 0.96,
        bounds: @vision.VisionRect::new(0.05, 0.7, 0.5, 0.1),
      },
      {
        text: "blurry noise",
        confidence: 0.35,
        bounds: @vision.VisionRect::new(0.6, 0.8, 0.2, 0.05),
      },
    ],
    faces: [
      {
        bounds: @vision.VisionRect::new(0.2, 0.2, 0.25, 0.25),
        roll_deg: -3.5,
        yaw_deg: 12.0,
      },
    ],
  }
  drv.set_default_analysis(analysis)
  let host = @vision.VisionHost::new(drv)
  assert_true(host.is_supported())

  let png = b"\x89PNG\r\n\x1a\n"
  match host.analyze_image(png, mime_type="image/png") {
    Ok(res) => {
      assert_eq(res.barcodes.length(), 2)
      assert_eq(res.text_blocks.length(), 2)
      assert_eq(res.faces.length(), 1)
      assert_eq(res.faces[0].yaw_deg, 12.0)
    }
    Err(e) => fail("unexpected error: \{e}")
  }
  assert_eq(drv.last_mime_type(), Some("image/png"))

  match host.extract_text(png, min_confidence=0.8) {
    Ok(txt) => assert_eq(txt, "TOTAL $19.99")
    Err(e) => fail("unexpected error: \{e}")
  }

  match host.scan_barcodes(png, symbologies=[@vision.BarcodeSymbology::Qr]) {
    Ok(codes) => {
      assert_eq(codes.length(), 1)
      assert_eq(codes[0].payload, "https://example.com")
    }
    Err(e) => fail("unexpected error: \{e}")
  }

  match host.scan_barcodes(png) {
    Ok(codes) => assert_eq(codes.length(), 2)
    Err(e) => fail("unexpected error: \{e}")
  }
  assert_eq(drv.call_count(), 4)
}

///|
test "VisionHost queued analysis, empty bytes guard, and unsupported driver" {
  let drv = @vision.MemoryVisionDriver::new()
  drv.queue_analysis({
    barcodes: [
      {
        symbology: @vision.BarcodeSymbology::Aztec,
        payload: "BOARDING-42A",
        bounds: @vision.VisionRect::zero(),
      },
    ],
    text_blocks: [],
    faces: [],
  })
  let host = @vision.VisionHost::new_dyn(drv)
  assert_true(host.analyze_image(b"") is Err(_))
  assert_true(host.scan_barcodes(b"") is Err(_))

  match host.scan_barcodes(b"\xff\xd8\xff") {
    Ok(codes) => {
      assert_eq(codes.length(), 1)
      assert_eq(codes[0].symbology, @vision.BarcodeSymbology::Aztec)
    }
    Err(e) => fail("unexpected error: \{e}")
  }
  // Queue drained -> falls back to empty default
  match host.scan_barcodes(b"\xff\xd8\xff") {
    Ok(codes) => assert_eq(codes.length(), 0)
    Err(e) => fail("unexpected error: \{e}")
  }

  let unsupported = @vision.VisionHost::new(
    @vision.MemoryVisionDriver::new(supported=false),
  )
  assert_false(unsupported.is_supported())
  assert_true(unsupported.analyze_image(b"\x01\x02") is Err(_))
}
