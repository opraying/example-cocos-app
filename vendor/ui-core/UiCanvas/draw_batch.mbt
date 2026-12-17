///|
/// Canonical HDB1 ("Holt DrawBatch v1") single-FFI-hop batched 2D draw command buffer.
/// Target-independent (`native+js`) binary wire format shared across all 6 Holt OS drivers:
/// - Apple (`opraying/objc2/CoreGraphics`: `CGDrawBatch` / `CGContext::replay_batch`)
/// - Android (`opraying/jni/AndroidGraphics`: `DrawBatch` / `Canvas::execute_batch`)
/// - Windows (`opraying/win32/D2d1`: `DrawBatch::execute_on_device_context`)
/// - Linux (`opraying/linux/Cairo`: `DrawCommandList` / `Context::replay_batch`)
/// - Web (`opraying/js/Canvas`: `DrawBatch` / `CanvasRenderingContext2D::replay_batch`)

///|
pub const DRAW_BATCH_MAGIC_0 : Byte = b'H'

///|
pub const DRAW_BATCH_MAGIC_1 : Byte = b'D'

///|
pub const DRAW_BATCH_MAGIC_2 : Byte = b'B'

///|
pub const DRAW_BATCH_MAGIC_3 : Byte = b'1'

///|
pub const DRAW_BATCH_OP_SAVE : Byte = b'\x01'

///|
pub const DRAW_BATCH_OP_RESTORE : Byte = b'\x02'

///|
pub const DRAW_BATCH_OP_TRANSLATE : Byte = b'\x03'

///|
pub const DRAW_BATCH_OP_SCALE : Byte = b'\x04'

///|
pub const DRAW_BATCH_OP_ROTATE : Byte = b'\x05'

///|
pub const DRAW_BATCH_OP_SET_ALPHA : Byte = b'\x06'

///|
pub const DRAW_BATCH_OP_CLIP_RECT : Byte = b'\x07'

///|
pub const DRAW_BATCH_OP_CLIP_ROUND_RECT : Byte = b'\x08'

///|
pub const DRAW_BATCH_OP_CLEAR_RECT : Byte = b'\x09'

///|
pub const DRAW_BATCH_OP_FILL_RECT : Byte = b'\x10'

///|
pub const DRAW_BATCH_OP_STROKE_RECT : Byte = b'\x11'

///|
pub const DRAW_BATCH_OP_FILL_ROUND_RECT : Byte = b'\x12'

///|
pub const DRAW_BATCH_OP_STROKE_ROUND_RECT : Byte = b'\x13'

///|
pub const DRAW_BATCH_OP_DRAW_LINE : Byte = b'\x14'

///|
pub const DRAW_BATCH_OP_FILL_CIRCLE : Byte = b'\x15'

///|
pub const DRAW_BATCH_OP_STROKE_CIRCLE : Byte = b'\x16'

///|
pub const DRAW_BATCH_OP_DRAW_ARC : Byte = b'\x17'

///|
pub const DRAW_BATCH_OP_DRAW_TEXT : Byte = b'\x18'

///|
pub const DRAW_BATCH_OP_DRAW_BITMAP_RGBA : Byte = b'\x19'

///|
pub const DRAW_BATCH_OP_FILL_PATH : Byte = b'\x1A'

///|
pub const DRAW_BATCH_OP_STROKE_PATH : Byte = b'\x1B'

///|
pub const DRAW_BATCH_OP_FILL_BAND : Byte = b'\x1C'

///|
#derive(Eq, Debug)
pub(all) enum DrawBatchCmd {
  Save
  Restore
  Translate(Double, Double)
  Scale(Double, Double)
  Rotate(Double)
  SetAlpha(Double)
  ClipRect(Double, Double, Double, Double)
  ClipRoundRect(Double, Double, Double, Double, Double, Double)
  ClearRect(Double, Double, Double, Double)
  FillRect(Double, Double, Double, Double, Double, Double, Double, Double)
  StrokeRect(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
  )
  FillRoundRect(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
  )
  StrokeRoundRect(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
  )
  DrawLine(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
  )
  FillCircle(Double, Double, Double, Double, Double, Double, Double)
  StrokeCircle(Double, Double, Double, Double, Double, Double, Double, Double)
  DrawArc(
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Double,
    Bool,
    Bool,
  )
  /// `(text, x, baseline_y, font_size, weight, align, r, g, b, a)`.
  DrawText(
    String,
    Double,
    Double,
    Double,
    Int32,
    TextAlign,
    Double,
    Double,
    Double,
    Double,
  )
  DrawBitmapRgba(
    Double,
    Double,
    Double,
    Double,
    Int32,
    Int32,
    Bytes,
    Double,
    Bool,
  )
  /// Fill a path (sub-paths close implicitly).
  FillPath(Array[PathVerb], FillRule, CanvasPaint)
  /// Stroke a path.
  StrokePath(Array[PathVerb], StrokeStyle, CanvasPaint)
  /// `(x0, dx, tops, bots, paint)`: fill the region between two
  /// piecewise-linear curves sampled at `x0 + i * dx` (see `band_path`).
  FillBand(Double, Double, Array[Double], Array[Double], CanvasPaint)
}

///|
pub extend DrawBatchCmd with Eq::{not_equal, equal}

///|
pub extend DrawBatchCmd with Debug::{to_repr}

///|
fn hdb_push_u16_le(buf : Array[Byte], v : Int32) -> Unit {
  let u = v.reinterpret_as_uint()
  buf.push((u & 0xFFU).to_byte())
  buf.push(((u >> 8) & 0xFFU).to_byte())
}

///|
fn hdb_push_u32_le(buf : Array[Byte], v : UInt32) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn hdb_push_f32_le(buf : Array[Byte], v : Double) -> Unit {
  hdb_push_u32_le(buf, Float::from_double(v).reinterpret_as_uint())
}

///|
fn hdb_write_u32_le(buf : Array[Byte], off : Int32, v : UInt32) -> Unit {
  buf[off] = (v & 0xFFU).to_byte()
  buf[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  buf[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  buf[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn hdb_rd_u16_le(b : Bytes, off : Int32) -> Int32 {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
fn hdb_rd_u32_le(b : Bytes, off : Int32) -> UInt32 {
  b[off].to_uint() |
  (b[off + 1].to_uint() << 8) |
  (b[off + 2].to_uint() << 16) |
  (b[off + 3].to_uint() << 24)
}

///|
fn hdb_rd_f32_le(b : Bytes, off : Int32) -> Double {
  Float::reinterpret_from_uint(hdb_rd_u32_le(b, off)).to_double()
}

///|
fn hdb_push_utf8(buf : Array[Byte], text : String) -> Int32 {
  let start = buf.length()
  for c in text {
    let cp = c.to_int()
    if cp < 0x80 {
      buf.push(cp.to_byte())
    } else if cp < 0x800 {
      buf.push((0xC0 | (cp >> 6)).to_byte())
      buf.push((0x80 | (cp & 0x3F)).to_byte())
    } else if cp < 0x10000 {
      buf.push((0xE0 | (cp >> 12)).to_byte())
      buf.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      buf.push((0x80 | (cp & 0x3F)).to_byte())
    } else {
      buf.push((0xF0 | (cp >> 18)).to_byte())
      buf.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
      buf.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
      buf.push((0x80 | (cp & 0x3F)).to_byte())
    }
  }
  buf.length() - start
}

///|
fn hdb_decode_utf8(b : Bytes, off : Int32, len : Int32) -> String? {
  if off < 0 || len < 0 || off + len > b.length() {
    return None
  }
  let sb = StringBuilder()
  let mut i = off
  let end = off + len
  while i < end {
    let b0 = b[i].to_int()
    if b0 < 0x80 {
      sb.write_char(Int32::unsafe_to_char(b0))
      i += 1
    } else if (b0 & 0xE0) == 0xC0 && i + 1 < end {
      let b1 = b[i + 1].to_int()
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      sb.write_char(Int32::unsafe_to_char(cp))
      i += 2
    } else if (b0 & 0xF0) == 0xE0 && i + 2 < end {
      let b1 = b[i + 1].to_int()
      let b2 = b[i + 2].to_int()
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      sb.write_char(Int32::unsafe_to_char(cp))
      i += 3
    } else if (b0 & 0xF8) == 0xF0 && i + 3 < end {
      let b1 = b[i + 1].to_int()
      let b2 = b[i + 2].to_int()
      let b3 = b[i + 3].to_int()
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      sb.write_char(Int32::unsafe_to_char(cp))
      i += 4
    } else {
      sb.write_char(Int32::unsafe_to_char(0xFFFD))
      i += 1
    }
  }
  Some(sb.to_string())
}

///|
fn hdb_init_header(buf : Array[Byte]) -> Unit {
  buf.push(DRAW_BATCH_MAGIC_0)
  buf.push(DRAW_BATCH_MAGIC_1)
  buf.push(DRAW_BATCH_MAGIC_2)
  buf.push(DRAW_BATCH_MAGIC_3)
  hdb_push_u32_le(buf, 0U)
}

///|
/// Reusable encoder for canonical `"HDB1"` 2D draw command streams.
pub struct DrawBatchBuilder {
  priv buf : Array[Byte]
  priv mut count : Int32
}

///|
pub fn DrawBatchBuilder::new(capacity~ : Int32 = 256) -> DrawBatchBuilder {
  let cap = if capacity < 8 { 8 } else { capacity }
  let buf : Array[Byte] = Array(capacity=cap)
  hdb_init_header(buf)
  { buf, count: 0, }
}

///|
pub fn DrawBatchBuilder::clear(self : DrawBatchBuilder) -> Unit {
  self.buf.clear()
  hdb_init_header(self.buf)
  self.count = 0
}

///|
pub fn DrawBatchBuilder::len(self : DrawBatchBuilder) -> Int32 {
  self.count
}

///|
pub fn DrawBatchBuilder::is_empty(self : DrawBatchBuilder) -> Bool {
  self.count == 0
}

///|
pub fn DrawBatchBuilder::byte_length(self : DrawBatchBuilder) -> Int32 {
  self.buf.length()
}

///|
pub fn DrawBatchBuilder::to_bytes(self : DrawBatchBuilder) -> Bytes {
  hdb_write_u32_le(self.buf, 4, self.count.reinterpret_as_uint())
  Bytes::from_array(self.buf[:])
}

///|
fn DrawBatchBuilder::bump(self : DrawBatchBuilder) -> Unit {
  self.count += 1
}

///|
pub fn DrawBatchBuilder::save(self : DrawBatchBuilder) -> Unit {
  self.buf.push(DRAW_BATCH_OP_SAVE)
  self.bump()
}

///|
pub fn DrawBatchBuilder::restore(self : DrawBatchBuilder) -> Unit {
  self.buf.push(DRAW_BATCH_OP_RESTORE)
  self.bump()
}

///|
pub fn DrawBatchBuilder::translate(
  self : DrawBatchBuilder,
  tx : Double,
  ty : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_TRANSLATE)
  hdb_push_f32_le(self.buf, tx)
  hdb_push_f32_le(self.buf, ty)
  self.bump()
}

///|
pub fn DrawBatchBuilder::scale(
  self : DrawBatchBuilder,
  sx : Double,
  sy : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_SCALE)
  hdb_push_f32_le(self.buf, sx)
  hdb_push_f32_le(self.buf, sy)
  self.bump()
}

///|
pub fn DrawBatchBuilder::rotate(
  self : DrawBatchBuilder,
  radians : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_ROTATE)
  hdb_push_f32_le(self.buf, radians)
  self.bump()
}

///|
pub fn DrawBatchBuilder::set_alpha(
  self : DrawBatchBuilder,
  alpha : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_SET_ALPHA)
  hdb_push_f32_le(self.buf, alpha)
  self.bump()
}

///|
pub fn DrawBatchBuilder::clip_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_CLIP_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  self.bump()
}

///|
pub fn DrawBatchBuilder::clip_round_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_CLIP_ROUND_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  hdb_push_f32_le(self.buf, rx)
  hdb_push_f32_le(self.buf, ry)
  self.bump()
}

///|
pub fn DrawBatchBuilder::clear_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_CLEAR_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  self.bump()
}

///|
pub fn DrawBatchBuilder::fill_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_FILL_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::stroke_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  line_width : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_STROKE_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  hdb_push_f32_le(self.buf, line_width)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::fill_round_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_FILL_ROUND_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  hdb_push_f32_le(self.buf, rx)
  hdb_push_f32_le(self.buf, ry)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::stroke_round_rect(
  self : DrawBatchBuilder,
  x : Double,
  y : Double,
  w : Double,
  h : Double,
  rx : Double,
  ry : Double,
  line_width : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_STROKE_ROUND_RECT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, w)
  hdb_push_f32_le(self.buf, h)
  hdb_push_f32_le(self.buf, rx)
  hdb_push_f32_le(self.buf, ry)
  hdb_push_f32_le(self.buf, line_width)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::draw_line(
  self : DrawBatchBuilder,
  x1 : Double,
  y1 : Double,
  x2 : Double,
  y2 : Double,
  line_width : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_DRAW_LINE)
  hdb_push_f32_le(self.buf, x1)
  hdb_push_f32_le(self.buf, y1)
  hdb_push_f32_le(self.buf, x2)
  hdb_push_f32_le(self.buf, y2)
  hdb_push_f32_le(self.buf, line_width)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::fill_circle(
  self : DrawBatchBuilder,
  cx : Double,
  cy : Double,
  radius : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_FILL_CIRCLE)
  hdb_push_f32_le(self.buf, cx)
  hdb_push_f32_le(self.buf, cy)
  hdb_push_f32_le(self.buf, radius)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::stroke_circle(
  self : DrawBatchBuilder,
  cx : Double,
  cy : Double,
  radius : Double,
  line_width : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_STROKE_CIRCLE)
  hdb_push_f32_le(self.buf, cx)
  hdb_push_f32_le(self.buf, cy)
  hdb_push_f32_le(self.buf, radius)
  hdb_push_f32_le(self.buf, line_width)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  self.bump()
}

///|
pub fn DrawBatchBuilder::draw_arc(
  self : DrawBatchBuilder,
  cx : Double,
  cy : Double,
  radius : Double,
  start_angle : Double,
  end_angle : Double,
  line_width : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
  stroke~ : Bool = true,
  counterclockwise~ : Bool = false,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_DRAW_ARC)
  hdb_push_f32_le(self.buf, cx)
  hdb_push_f32_le(self.buf, cy)
  hdb_push_f32_le(self.buf, radius)
  hdb_push_f32_le(self.buf, start_angle)
  hdb_push_f32_le(self.buf, end_angle)
  hdb_push_f32_le(self.buf, line_width)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  let flags = (if stroke { 1 } else { 0 }) |
    (if counterclockwise { 2 } else { 0 })
  self.buf.push(flags.to_byte())
  self.bump()
}

///|
pub fn DrawBatchBuilder::draw_text(
  self : DrawBatchBuilder,
  text : String,
  x : Double,
  y : Double,
  font_size : Double,
  r : Double,
  g : Double,
  b : Double,
  a~ : Double = 1.0,
  font_weight~ : Int32 = 400,
  align~ : TextAlign = Left,
) -> Unit {
  self.buf.push(DRAW_BATCH_OP_DRAW_TEXT)
  hdb_push_f32_le(self.buf, x)
  hdb_push_f32_le(self.buf, y)
  hdb_push_f32_le(self.buf, font_size)
  hdb_push_f32_le(self.buf, r)
  hdb_push_f32_le(self.buf, g)
  hdb_push_f32_le(self.buf, b)
  hdb_push_f32_le(self.buf, a)
  let w = if font_weight < 0 {
    0
  } else if font_weight > 1000 {
    1000
  } else {
    font_weight
  }
  hdb_push_u16_le(self.buf, w)
  self.buf.push(text_align_code(align))
  let len_pos = self.buf.length()
  hdb_push_u32_le(self.buf, 0U)
  let byte_len = hdb_push_utf8(self.buf, text)
  hdb_write_u32_le(self.buf, len_pos, byte_len.reinterpret_as_uint())
  self.bump()
}

///|
pub fn DrawBatchBuilder::draw_bitmap_rgba(
  self : DrawBatchBuilder,
  dx : Double,
  dy : Double,
  dw : Double,
  dh : Double,
  img_w : Int32,
  img_h : Int32,
  rgba : Bytes,
  alpha~ : Double = 1.0,
  premultiplied~ : Bool = true,
) -> Bool {
  if img_w <= 0 || img_h <= 0 {
    return false
  }
  let expected = img_w.to_int64() * img_h.to_int64() * 4L
  if expected <= 0L || rgba.length().to_int64() < expected {
    return false
  }
  let n = expected.to_int()
  self.buf.push(DRAW_BATCH_OP_DRAW_BITMAP_RGBA)
  hdb_push_f32_le(self.buf, dx)
  hdb_push_f32_le(self.buf, dy)
  hdb_push_f32_le(self.buf, dw)
  hdb_push_f32_le(self.buf, dh)
  hdb_push_f32_le(self.buf, alpha)
  hdb_push_u32_le(self.buf, img_w.reinterpret_as_uint())
  hdb_push_u32_le(self.buf, img_h.reinterpret_as_uint())
  self.buf.push(if premultiplied { b'\x01' } else { b'\x00' })
  hdb_push_u32_le(self.buf, n.reinterpret_as_uint())
  for i in 0..<n {
    self.buf.push(rgba[i])
  }
  self.bump()
  true
}
