///|
/// CoreText `CanvasTextRasterizer` for the GPU canvas renderers (glyph
/// atlas): Helvetica Neue / Helvetica Neue Bold like the CoreGraphics HDB1
/// replay, whole runs shaped by a `CTLine` (kerning, ligatures, fallback
/// fonts), per-glyph 8-bit coverage with CoreGraphics font smoothing, placed
/// on CoreGraphics' own glyph grid (pen positions floored to quarter points,
/// with CoreGraphics' size-dependent subpixel steps).

///|
#borrow(utf8, ids, xs, ys)
extern "C" fn c_ct_shape(
  utf8 : Bytes,
  len : Int32,
  size : Double,
  weight : Int32,
  ids : FixedArray[Int32],
  xs : FixedArray[Double],
  ys : FixedArray[Double],
  cap : Int32,
) -> Int32 = "uih_ct_shape"

///|
#borrow(meta)
extern "C" fn c_ct_glyph_raster(
  id : Int32,
  px_size : Double,
  phase : Double,
  smooth : Int32,
  meta : FixedArray[Int32],
) -> Int32 = "uih_ct_glyph_raster"

///|
#borrow(out)
extern "C" fn c_ct_glyph_copy(out : FixedArray[Byte], n : Int32) -> Unit = "uih_ct_glyph_copy"

///|
/// CoreText glyph source for `@UiCanvasWebGPU` (and any atlas renderer).
pub struct CoreTextCanvasText {
  /// CoreGraphics font smoothing (stem darkening) when rasterizing glyphs;
  /// on by default to match the CoreGraphics HDB1 replay
  smooth : Bool
  priv meta : FixedArray[Int32]
}

///|
pub fn CoreTextCanvasText::new(smooth~ : Bool = true) -> CoreTextCanvasText {
  { smooth, meta: FixedArray::make(4, 0), }
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for CoreTextCanvasText with fn shape_text(
  _self,
  text,
  font_size,
  weight,
) {
  if text == "" {
    return []
  }
  let utf8 = @utf8.encode(text)
  let cap = text.length() + 8
  let ids : FixedArray[Int32] = FixedArray::make(cap, 0)
  let xs : FixedArray[Double] = FixedArray::make(cap, 0.0)
  let ys : FixedArray[Double] = FixedArray::make(cap, 0.0)
  let n = c_ct_shape(utf8, utf8.length(), font_size, weight, ids, xs, ys, cap)
  let out : Array[@UiCanvas.CanvasGlyph] = Array(capacity=n.max(0))
  for i in 0..<n {
    out.push({ id: ids[i].reinterpret_as_uint(), x: xs[i], y: ys[i], })
  }
  out
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for CoreTextCanvasText with fn rasterize_glyph(
  self,
  id,
  font_size,
  _weight,
  px_per_dip,
  subpixel_x,
) {
  let n = c_ct_glyph_raster(
    id.reinterpret_as_int(),
    font_size * px_per_dip,
    subpixel_x,
    if self.smooth {
      1
    } else {
      0
    },
    self.meta,
  )
  if n <= 0 {
    return None
  }
  let buf : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  c_ct_glyph_copy(buf, n)
  Some({
    width: self.meta[0],
    height: self.meta[1],
    left: self.meta[2],
    top: self.meta[3],
    coverage: Bytes::makei(n, fn(i) { buf[i] }),
  })
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for CoreTextCanvasText with fn text_backend_name(
  _self,
) {
  "CoreText"
}

///|
/// CoreGraphics' horizontal glyph grid, measured on macOS 26 (centroid of a
/// glyph swept in 1/64 px steps): origins are floored to `1/n` device
/// pixel with `n = ceil((100/3) / pixel_size)` clamped to 1 ... 5 (whole
/// pixels from 33.34 px, halves from 16.67 px, thirds from 11.12 px,
/// quarters from 8.34 px, fifths below).
pub fn coretext_glyph_grid(
  font_size : Double,
  px_per_dip : Double,
) -> @UiCanvas.CanvasGlyphGrid {
  let s = if px_per_dip > 0.0 { px_per_dip } else { 1.0 }
  let px = (if font_size > 0.0 { font_size } else { 14.0 }) * s
  let n = (100.0 / 3.0 / px).ceil().to_int().clamp(min=1, max=5)
  { step_px: 1.0 / n.to_double(), round: false, }
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for CoreTextCanvasText with fn glyph_grid(
  _self,
  font_size,
  _weight,
  px_per_dip,
) {
  coretext_glyph_grid(font_size, px_per_dip)
}
