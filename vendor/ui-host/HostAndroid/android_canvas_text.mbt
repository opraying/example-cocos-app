///|
/// Android text for the WebGPU `"HDB1"` renderer
/// (`@UiCanvas.CanvasTextRasterizer`). Each run is one atlas entry: the whole
/// string is drawn by `android.graphics.Canvas.drawText` (Minikin shaping,
/// the system fonts and their fallbacks) with the same `Paint` setup as the
/// hardware canvas replay (`Typeface.DEFAULT` / `DEFAULT_BOLD`, anti-aliased,
/// subpixel positioning) into an `ARGB_8888` bitmap whose alpha is the
/// coverage, at the run's quarter-pixel phase.

///|
/// `Paint.measureText` advance of `text` in the canvas text face: the
/// `UiCanvas` measurer Android installs with its canvas view.
pub fn android_text_advance(
  text : String,
  font_size : Double,
  weight : Int32,
) -> Double {
  if text == "" {
    return 0.0
  }
  with_jni_frame(fn() {
    let paint = @AndroidGraphics.Paint::new()
    paint.set_anti_alias(true)
    paint.set_text_size(
      Float::from_double(if font_size > 0.0 { font_size } else { 14.0 }),
    )
    let face = if weight >= 600 {
      @AndroidGraphics.Typeface::get_default_bold()
    } else {
      @AndroidGraphics.Typeface::get_default()
    }
    match face {
      Some(tf) => ignore(paint.set_typeface(tf))
      None => paint.set_fake_bold_text(weight >= 600)
    }
    paint.measure_text(text).to_double()
  })
}

///|
pub struct AndroidCanvasText {
  priv runs : @UiCanvas.CanvasRunTable
}

///|
/// `max_runs` interned strings are kept before the table is dropped at the
/// next frame start.
pub fn AndroidCanvasText::new(max_runs~ : Int32 = 4096) -> AndroidCanvasText {
  { runs: @UiCanvas.CanvasRunTable::new(max_runs~), }
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for AndroidCanvasText with fn shape_text(
  self,
  text,
  _font_size,
  _weight,
) {
  self.runs.shape(text)
}

///|
/// Coverage of `text` at `size_px` device pixels, its pen `subpixel_x` px
/// right of column `pad` and its baseline on row `pad + ascent`:
/// `(coverage, width, height, pad, baseline_row)`.
fn android_run_mask(
  text : String,
  size_px : Double,
  weight : Int32,
  subpixel_x : Double,
) -> (Bytes, Int32, Int32, Int32, Int32)? {
  let paint = @AndroidGraphics.Paint::new()
  paint.set_anti_alias(true)
  paint.set_subpixel_text(true)
  paint.set_text_size(Float::from_double(size_px))
  let face = if weight >= 600 {
    @AndroidGraphics.Typeface::get_default_bold()
  } else {
    @AndroidGraphics.Typeface::get_default()
  }
  match face {
    Some(tf) => ignore(paint.set_typeface(tf))
    None => paint.set_fake_bold_text(weight >= 600)
  }
  paint.set_color(-1)
  guard paint.font_metrics_int() is Some(fm) else { return None }
  let ascent = -fm.get_ascent()
  let descent = fm.get_descent()
  let adv = paint.measure_text(text).to_double().ceil().to_int()
  if adv <= 0 || ascent + descent <= 0 {
    return None
  }
  let pad = 2 + (size_px * 0.25).ceil().to_int()
  let w = adv + pad * 2 + 1
  let h = ascent + descent + pad * 2
  let bmp = @AndroidGraphics.Bitmap::create_bitmap_int_int_config(
    w,
    h,
    @AndroidGraphics.Bitmap_Config::get_argb_8888(),
  )
  let canvas = @AndroidGraphics.Canvas::new_bitmap(bmp)
  canvas.draw_text(
    text,
    Float::from_double(pad.to_double() + subpixel_x),
    Float::from_double((pad + ascent).to_double()),
    paint,
  )
  guard @JniRuntime.JIntArray::make(w * h) is Some(arr) else {
    bmp.recycle()
    return None
  }
  bmp.get_pixels(arr, 0, w, 0, 0, w, h)
  bmp.recycle()
  let px = arr.to_array()
  let coverage = Bytes::makei(w * h, fn(i) { ((px[i] >> 24) & 0xFF).to_byte() })
  Some((coverage, w, h, pad, pad + ascent))
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for AndroidCanvasText with fn rasterize_glyph(
  self,
  id,
  font_size,
  weight,
  px_per_dip,
  subpixel_x,
) {
  guard self.runs.get(id) is Some(text) else { return None }
  let s = if px_per_dip > 0.0 { px_per_dip } else { 1.0 }
  let size = if font_size > 0.0 { font_size } else { 14.0 }
  let mask = with_jni_frame(fn() {
    android_run_mask(text, size * s, weight, subpixel_x)
  })
  guard mask is Some((coverage, w, h, pad, top)) else { return None }
  Some({ width: w, height: h, left: -pad, top, coverage, })
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for AndroidCanvasText with fn text_backend_name(
  _self,
) {
  "Android Canvas"
}

///|
pub impl @UiCanvas.CanvasTextRasterizer for AndroidCanvasText with fn begin_text_frame(
  self,
) {
  self.runs.begin_frame()
}
