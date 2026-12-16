///|
/// Host text shaping + glyph rasterization for GPU canvas renderers (the
/// WebGPU `"HDB1"` renderer keeps a glyph atlas; the glyph shapes come from
/// the platform: CoreText on Apple, DirectWrite on Windows, Canvas 2D on the
/// web). Units: `font_size` and glyph positions are DIPs, masks are device
/// pixels.

///|
/// One positioned glyph of a shaped run. `id` is an opaque host key (it
/// names the font face as well as the glyph); `x` / `y` are the pen
/// position in DIPs relative to the run origin on the alphabetic baseline
/// (`y` grows down).
#derive(Eq, Debug)
pub(all) struct CanvasGlyph {
  id : UInt32
  x : Double
  y : Double
}

///|
/// 8-bit coverage mask of one glyph rasterized at a device scale. The mask's
/// top-left pixel sits `left` px right of and `top` px above the pen
/// position on the baseline; rows run top to bottom.
#derive(Eq, Debug)
pub(all) struct CanvasGlyphMask {
  width : Int32
  height : Int32
  left : Int32
  top : Int32
  coverage : Bytes
}

///|
/// Where a GPU renderer may place a glyph horizontally for an atlas lookup:
/// pen positions snap to multiples of `step_px` device pixels (`0.25` =
/// four subpixel phases per pixel), to the nearest multiple when `round`,
/// else down. Each distinct phase is its own atlas entry, rasterized at that
/// offset, so a renderer matches the platform's own glyph positioning.
/// Steps should divide 1 into at most 240 parts' multiples (1/2 ... 1/6,
/// 1/8): atlas keys hold the phase in 1/240 px.
#derive(Eq, Debug)
pub(all) struct CanvasGlyphGrid {
  step_px : Double
  round : Bool
}

///|
/// Four horizontal phases per device pixel, nearest (Skia, Cairo, Direct2D
/// natural mode).
pub fn CanvasGlyphGrid::quarter_pixel() -> CanvasGlyphGrid {
  { step_px: 0.25, round: true, }
}

///|
/// Snap a device-pixel pen position `x` to `grid`: `(whole, phase)`
/// with `whole` an integer and `0 <= phase < 1` the subpixel offset the
/// glyph is rasterized at (`whole + phase` is the snapped position).
pub fn CanvasGlyphGrid::snap(
  self : CanvasGlyphGrid,
  x : Double,
) -> (Double, Double) {
  let step = if self.step_px > 0.0 && self.step_px <= 1.0 {
    self.step_px
  } else {
    1.0
  }
  let q = x / step
  let snapped = (if self.round {
      (q + 0.5).floor()
    } else {
      (q + 1.0e-9).floor()
    }) *
    step
  // Absorb float noise (k * step a hair below an integer).
  let whole = (snapped + 1.0e-6).floor()
  let phase = snapped - whole
  (whole, if phase < 1.0e-6 { 0.0 } else { phase })
}

///|
/// Platform text backend for GPU canvas renderers.
pub(open) trait CanvasTextRasterizer {
  /// Shape `text` at `font_size` DIPs and `weight` (`0` = regular,
  /// `>= 600` = bold) into positioned glyphs.
  fn shape_text(Self, String, Double, Int32) -> Array[CanvasGlyph]
  /// Rasterize glyph `id` (from `shape_text` with the same size and
  /// weight) at `px_per_dip` device pixels per DIP, shifted right by
  /// `subpixel_x` (`0 <= subpixel_x < 1`) device pixels.
  fn rasterize_glyph(Self, UInt32, Double, Int32, Double, Double) -> CanvasGlyphMask?
  /// Short name of the backend (`"CoreText"`, `"DirectWrite"`, ...).
  fn text_backend_name(Self) -> String = _
  /// Horizontal glyph grid for `(font_size, weight, px_per_dip)` (default:
  /// quarter pixels, nearest).
  fn glyph_grid(Self, Double, Int32, Double) -> CanvasGlyphGrid = _
  /// Called by a renderer at the start of every frame, before any
  /// `shape_text`: a backend that interns runs may drop its table here (and
  /// only here). Returns the id generation; when it changes, glyph ids from
  /// earlier frames are stale and the renderer drops its shaped runs and
  /// glyph atlas.
  fn begin_text_frame(Self) -> Int32 = _
}

///|
impl CanvasTextRasterizer with fn text_backend_name(_self) {
  "text"
}

///|
impl CanvasTextRasterizer with fn glyph_grid(_self, _size, _weight, _px_per_dip) {
  CanvasGlyphGrid::quarter_pixel()
}

///|
impl CanvasTextRasterizer with fn begin_text_frame(_self) {
  0
}

///|
/// A rasterizer without fonts: text draws nothing.
pub struct NoCanvasText {}

///|
pub fn NoCanvasText::new() -> NoCanvasText {
  NoCanvasText::{ }
}

///|
pub impl CanvasTextRasterizer for NoCanvasText with fn shape_text(
  _self,
  _,
  _,
  _,
) {
  []
}

///|
pub impl CanvasTextRasterizer for NoCanvasText with fn rasterize_glyph(
  _self,
  _,
  _,
  _,
  _,
  _,
) {
  None
}

///|
pub impl CanvasTextRasterizer for NoCanvasText with fn text_backend_name(_self) {
  "none"
}

///|
/// Deterministic block-glyph rasterizer for tests and headless runs: every
/// non-space character is a glyph advancing `0.6 * font_size` whose mask is
/// a solid box from the cap height to the baseline.
pub struct BoxCanvasText {}

///|
pub fn BoxCanvasText::new() -> BoxCanvasText {
  BoxCanvasText::{ }
}

///|
pub impl CanvasTextRasterizer for BoxCanvasText with fn shape_text(
  _self,
  text,
  font_size,
  _weight,
) {
  let out : Array[CanvasGlyph] = []
  let adv = font_size * 0.6
  let mut x = 0.0
  for ch in text {
    if ch != ' ' {
      out.push({ id: ch.to_int().reinterpret_as_uint(), x, y: 0.0, })
    }
    x = x + adv
  }
  out
}

///|
pub impl CanvasTextRasterizer for BoxCanvasText with fn rasterize_glyph(
  _self,
  _id,
  font_size,
  _weight,
  px_per_dip,
  _subpixel_x,
) {
  let s = if px_per_dip > 0.0 { px_per_dip } else { 1.0 }
  let w = (font_size * 0.5 * s).round().to_int().max(1)
  let h = (font_size * 0.7 * s).round().to_int().max(1)
  Some({
    width: w,
    height: h,
    left: 0,
    top: h,
    coverage: Bytes::make(w * h, b'\xff'),
  })
}

///|
pub impl CanvasTextRasterizer for BoxCanvasText with fn text_backend_name(_self) {
  "box"
}

///|
/// Interned text runs for backends that rasterize whole runs (the browser's
/// `fillText`, a Pango layout, a DirectWrite text layout) as one atlas
/// "glyph": `shape` gives a run one glyph id at the pen origin; the
/// rasterizer looks the string up again by id. Dynamic text adds a run per
/// value, so `begin_frame` drops the table once it holds `max_runs`
/// strings and bumps the id generation (the renderer then drops its shaped
/// runs and atlas).
pub struct CanvasRunTable {
  priv ids : Map[String, UInt32]
  priv runs : Array[String]
  priv max_runs : Int32
  priv mut generation : Int32
}

///|
pub fn CanvasRunTable::new(max_runs~ : Int32 = 4096) -> CanvasRunTable {
  { ids: Map([]), runs: [], max_runs: max_runs.max(16), generation: 0, }
}

///|
/// Interned runs.
pub fn CanvasRunTable::length(self : CanvasRunTable) -> Int32 {
  self.runs.length()
}

///|
/// One glyph for the run `text` at the pen origin (interned on first use);
/// blank runs draw nothing.
pub fn CanvasRunTable::shape(
  self : CanvasRunTable,
  text : String,
) -> Array[CanvasGlyph] {
  let mut blank = true
  for ch in text {
    if ch != ' ' && ch != '\t' && ch != '\n' && ch != '\r' {
      blank = false
      break
    }
  }
  if blank {
    return []
  }
  let id = match self.ids.get(text) {
    Some(id) => id
    None => {
      let id = self.runs.length().reinterpret_as_uint()
      self.runs.push(text)
      self.ids[text] = id
      id
    }
  }
  [{ id, x: 0.0, y: 0.0, }]
}

///|
/// The string of run `id` (`None` for an id of another generation).
pub fn CanvasRunTable::get(self : CanvasRunTable, id : UInt32) -> String? {
  let i = id.reinterpret_as_int()
  if i >= 0 && i < self.runs.length() {
    Some(self.runs[i])
  } else {
    None
  }
}

///|
/// `CanvasTextRasterizer::begin_text_frame` for a run-based backend.
pub fn CanvasRunTable::begin_frame(self : CanvasRunTable) -> Int32 {
  if self.runs.length() >= self.max_runs {
    self.ids.clear()
    self.runs.clear()
    self.generation += 1
  }
  self.generation
}
