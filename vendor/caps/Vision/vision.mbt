///|
/// Portable on-device Vision capability: barcode scanning, OCR text recognition,
/// and face detection (`Vision.framework` on Apple, `ML Kit` on Android,
/// `BarcodeDetector` / worker bridge on Web, `MemoryVisionDriver` for tests/headless).

///|
#derive(Eq, Debug)
pub(all) enum BarcodeSymbology {
  Qr
  Ean13
  Ean8
  UpcA
  Code128
  Code39
  DataMatrix
  Pdf417
  Aztec
  Other(String)
}

///|
/// Canonical wire identifier for a barcode symbology.
pub fn BarcodeSymbology::wire_name(self : BarcodeSymbology) -> String {
  match self {
    Qr => "qr"
    Ean13 => "ean13"
    Ean8 => "ean8"
    UpcA => "upc_a"
    Code128 => "code128"
    Code39 => "code39"
    DataMatrix => "data_matrix"
    Pdf417 => "pdf417"
    Aztec => "aztec"
    Other(name) => name
  }
}

///|
/// Parse a wire name (case-insensitive) into a `BarcodeSymbology`.
pub fn BarcodeSymbology::from_wire_name(raw : String) -> BarcodeSymbology {
  let trimmed = raw.trim().to_owned()
  match trimmed.to_lower() {
    "qr" | "qr_code" | "qrcode" => Qr
    "ean13" | "ean_13" | "ean-13" => Ean13
    "ean8" | "ean_8" | "ean-8" => Ean8
    "upca" | "upc_a" | "upc-a" => UpcA
    "code128" | "code_128" | "code-128" => Code128
    "code39" | "code_39" | "code-39" => Code39
    "datamatrix" | "data_matrix" | "data-matrix" => DataMatrix
    "pdf417" | "pdf_417" | "pdf-417" => Pdf417
    "aztec" => Aztec
    _ => Other(trimmed)
  }
}

///|
#derive(Eq, Debug)
pub(all) struct VisionRect {
  x : Double
  y : Double
  w : Double
  h : Double
}

///|
/// Construct a `VisionRect`.
pub fn VisionRect::new(
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> VisionRect {
  { x, y, w, h, }
}

///|
/// Return a zero-sized rectangle at the origin.
pub fn VisionRect::zero() -> VisionRect {
  { x: 0.0, y: 0.0, w: 0.0, h: 0.0, }
}

///|
/// Compute the non-negative area of a `VisionRect`.
pub fn VisionRect::area(self : VisionRect) -> Double {
  if self.w <= 0.0 || self.h <= 0.0 {
    0.0
  } else {
    self.w * self.h
  }
}

///|
/// Check whether a point `(px, py)` falls inside the rectangle (inclusive).
pub fn VisionRect::contains_point(
  self : VisionRect,
  px : Double,
  py : Double,
) -> Bool {
  px >= self.x && px <= self.x + self.w && py >= self.y && py <= self.y + self.h
}

///|
#derive(Eq, Debug)
pub(all) struct VisionBarcode {
  symbology : BarcodeSymbology
  payload : String
  bounds : VisionRect
}

///|
#derive(Eq, Debug)
pub(all) struct OcrTextBlock {
  text : String
  confidence : Double
  bounds : VisionRect
}

///|
#derive(Eq, Debug)
pub(all) struct DetectedFace {
  bounds : VisionRect
  roll_deg : Double
  yaw_deg : Double
}

///|
#derive(Eq, Debug)
pub(all) struct VisionAnalysis {
  barcodes : Array[VisionBarcode]
  text_blocks : Array[OcrTextBlock]
  faces : Array[DetectedFace]
}

///|
/// Construct an empty `VisionAnalysis`.
pub fn VisionAnalysis::empty() -> VisionAnalysis {
  { barcodes: [], text_blocks: [], faces: [], }
}

///|
/// Join recognized OCR text blocks into a single newline-delimited string,
/// optionally filtering by minimum confidence.
pub fn VisionAnalysis::full_text(
  self : VisionAnalysis,
  min_confidence~ : Double = 0.0,
) -> String {
  let buf = StringBuilder()
  let mut first = true
  for block in self.text_blocks {
    if block.confidence >= min_confidence {
      if !first {
        buf.write_char('\n')
      }
      buf.write_string(block.text)
      first = false
    }
  }
  buf.to_string()
}

///|
fn clone_analysis(a : VisionAnalysis) -> VisionAnalysis {
  {
    barcodes: a.barcodes.copy(),
    text_blocks: a.text_blocks.copy(),
    faces: a.faces.copy(),
  }
}

///|
/// Platform driver contract for on-device image analysis and barcode scanning.
pub(open) trait VisionDriver {
  fn is_supported(Self) -> Bool
  fn analyze_image(Self, Bytes, String) -> Result[VisionAnalysis, String]
  fn scan_barcodes(Self, Bytes, Array[BarcodeSymbology]) -> Result[
    Array[VisionBarcode],
    String,
  ]
}

///|
/// Deterministic in-memory `VisionDriver` for tests and headless environments.
pub struct MemoryVisionDriver {
  priv supported : Bool
  priv mut default_analysis : VisionAnalysis
  priv queued_analyses : Array[VisionAnalysis]
  priv mut calls : Int32
  priv mut last_mime : String?
}

///|
/// Create a new `MemoryVisionDriver`.
pub fn MemoryVisionDriver::new(supported~ : Bool = true) -> MemoryVisionDriver {
  {
    supported,
    default_analysis: VisionAnalysis::empty(),
    queued_analyses: [],
    calls: 0,
    last_mime: None,
  }
}

///|
/// Set the default `VisionAnalysis` returned when the queue is empty.
pub fn MemoryVisionDriver::set_default_analysis(
  self : MemoryVisionDriver,
  analysis : VisionAnalysis,
) -> Unit {
  self.default_analysis = clone_analysis(analysis)
}

///|
/// Enqueue a one-shot `VisionAnalysis` returned on the next analysis or scan call.
pub fn MemoryVisionDriver::queue_analysis(
  self : MemoryVisionDriver,
  analysis : VisionAnalysis,
) -> Unit {
  self.queued_analyses.push(clone_analysis(analysis))
}

///|
/// Number of image analysis / barcode scan calls handled by this driver.
pub fn MemoryVisionDriver::call_count(self : MemoryVisionDriver) -> Int32 {
  self.calls
}

///|
/// Most recently supplied MIME type passed to `analyze_image`.
pub fn MemoryVisionDriver::last_mime_type(self : MemoryVisionDriver) -> String? {
  self.last_mime
}

///|
fn MemoryVisionDriver::next_analysis(
  self : MemoryVisionDriver,
) -> VisionAnalysis {
  if self.queued_analyses.length() > 0 {
    self.queued_analyses.remove(0)
  } else {
    clone_analysis(self.default_analysis)
  }
}

///|
pub impl VisionDriver for MemoryVisionDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl VisionDriver for MemoryVisionDriver with fn analyze_image(
  self,
  image_bytes,
  mime_type,
) {
  if !self.supported {
    return Err("vision unsupported")
  }
  if image_bytes.length() == 0 {
    return Err("image bytes must not be empty")
  }
  self.calls += 1
  self.last_mime = Some(mime_type)
  Ok(self.next_analysis())
}

///|
pub impl VisionDriver for MemoryVisionDriver with fn scan_barcodes(
  self,
  image_bytes,
  symbologies,
) {
  if !self.supported {
    return Err("vision unsupported")
  }
  if image_bytes.length() == 0 {
    return Err("image bytes must not be empty")
  }
  self.calls += 1
  let analysis = self.next_analysis()
  if symbologies.length() == 0 {
    return Ok(analysis.barcodes)
  }
  let filtered : Array[VisionBarcode] = []
  for bc in analysis.barcodes {
    let mut matched = false
    for allowed in symbologies {
      if bc.symbology == allowed {
        matched = true
        break
      }
    }
    if matched {
      filtered.push(bc)
    }
  }
  Ok(filtered)
}

///|
/// Ergonomic capability host wrapping any `VisionDriver`.
pub struct VisionHost {
  priv driver : &VisionDriver
}

///|
/// Construct a `VisionHost` from a concrete driver.
pub fn[D : VisionDriver] VisionHost::new(driver : D) -> VisionHost {
  { driver, }
}

///|
/// Construct a `VisionHost` from a dynamic driver trait object.
pub fn VisionHost::new_dyn(driver : &VisionDriver) -> VisionHost {
  { driver, }
}

///|
/// Report whether on-device vision analysis is available.
pub fn VisionHost::is_supported(self : VisionHost) -> Bool {
  self.driver.is_supported()
}

///|
/// Analyze an encoded image for barcodes, OCR text blocks, and faces.
pub fn VisionHost::analyze_image(
  self : VisionHost,
  image_bytes : Bytes,
  mime_type~ : String = "image/png",
) -> Result[VisionAnalysis, String] {
  if image_bytes.length() == 0 {
    return Err("image bytes must not be empty")
  }
  self.driver.analyze_image(image_bytes, mime_type)
}

///|
/// Scan barcodes from an encoded image, optionally restricted to specific symbologies.
pub fn VisionHost::scan_barcodes(
  self : VisionHost,
  image_bytes : Bytes,
  symbologies~ : Array[BarcodeSymbology] = [],
) -> Result[Array[VisionBarcode], String] {
  if image_bytes.length() == 0 {
    return Err("image bytes must not be empty")
  }
  self.driver.scan_barcodes(image_bytes, symbologies)
}

///|
/// Convenience helper to extract joined OCR text above a confidence threshold.
pub fn VisionHost::extract_text(
  self : VisionHost,
  image_bytes : Bytes,
  mime_type~ : String = "image/png",
  min_confidence~ : Double = 0.0,
) -> Result[String, String] {
  match self.analyze_image(image_bytes, mime_type~) {
    Ok(analysis) => Ok(analysis.full_text(min_confidence~))
    Err(err) => Err(err)
  }
}
