///|
/// Cross-platform Pure RGBA Pixel Pipeline, RFC 2083 PNG Encoder, and Native
/// Codec / Video Frame Thumbnail Hook (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Validated tightly-packed 8-bit-per-channel RGBA image (`width * height * 4` bytes).
#derive(Eq, Debug)
pub struct RgbaImage {
  width : Int32
  height : Int32
  pixels : Bytes
}

///|
/// Constructs a validated `RgbaImage`. Rejects non-positive dimensions or a
/// pixel buffer whose length does not equal `width * height * 4`.
pub fn RgbaImage::new(
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Result[RgbaImage, String] {
  if width <= 0 || height <= 0 {
    return Err("image width and height must be positive")
  }
  let expected = width.to_int64() * height.to_int64() * 4L
  if pixels.length().to_int64() != expected {
    return Err(
      "RGBA pixel buffer length mismatch: expected \{expected} bytes, got \{pixels.length()}",
    )
  }
  Ok({ width, height, pixels, })
}

///|
/// Constructs a solid-color `RgbaImage` of size `width x height`.
pub fn RgbaImage::solid(
  width : Int32,
  height : Int32,
  r : Byte,
  g : Byte,
  b : Byte,
  a : Byte,
) -> Result[RgbaImage, String] {
  if width <= 0 || height <= 0 {
    return Err("image width and height must be positive")
  }
  let total_64 = width.to_int64() * height.to_int64() * 4L
  if total_64 > 0x7FFFFFFFL {
    return Err("image dimensions exceed maximum buffer size")
  }
  let total = total_64.to_int()
  let buf : Array[Byte] = Array::make(total, b'\x00')
  let mut i = 0
  while i < total {
    buf[i] = r
    buf[i + 1] = g
    buf[i + 2] = b
    buf[i + 3] = a
    i += 4
  }
  Ok({ width, height, pixels: Bytes::from_array(buf), })
}

///|
/// Returns the `(r, g, b, a)` channels at pixel `(x, y)`, or `None` if out of bounds.
pub fn RgbaImage::pixel_at(
  self : RgbaImage,
  x : Int32,
  y : Int32,
) -> (Byte, Byte, Byte, Byte)? {
  if x < 0 || y < 0 || x >= self.width || y >= self.height {
    return None
  }
  let off = (y * self.width + x) * 4
  Some(
    (
      self.pixels[off],
      self.pixels[off + 1],
      self.pixels[off + 2],
      self.pixels[off + 3],
    ),
  )
}

// ============================================================================
// Pure RGBA pixel operations (identical on native & js, bounds-checked)
// ============================================================================

///|
fn copy_rgba_pixels(pixels : Bytes) -> Array[Byte] {
  Array::makei(pixels.length(), fn(i) { pixels[i] })
}

///|
/// Crops the rectangle `(x, y, w, h)` from `img`, returning an error if any
/// coordinate or dimension is out of bounds.
pub fn crop_rgba(
  img : RgbaImage,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
) -> Result[RgbaImage, String] {
  if x < 0 || y < 0 || w <= 0 || h <= 0 {
    return Err("crop rectangle must have non-negative origin and positive size")
  }
  if x.to_int64() + w.to_int64() > img.width.to_int64() ||
    y.to_int64() + h.to_int64() > img.height.to_int64() {
    return Err("crop rectangle exceeds image bounds")
  }
  let out : Array[Byte] = Array::make(w * h * 4, b'\x00')
  let src_stride = img.width * 4
  let dst_stride = w * 4
  for row in 0..<h {
    let src_off = (y + row) * src_stride + x * 4
    let dst_off = row * dst_stride
    for i in 0..<dst_stride {
      out[dst_off + i] = img.pixels[src_off + i]
    }
  }
  Ok({ width: w, height: h, pixels: Bytes::from_array(out), })
}

///|
fn clamp_byte_round(v : Double) -> Byte {
  let r = (v + 0.5).to_int()
  if r < 0 {
    b'\x00'
  } else if r > 255 {
    b'\xff'
  } else {
    r.to_byte()
  }
}

///|
/// Resizes `img` to `(dst_w, dst_h)` using pixel-center-aligned bilinear
/// interpolation. Returns an exact copy when `dst_w == img.width && dst_h == img.height`.
pub fn resize_rgba_bilinear(
  img : RgbaImage,
  dst_w : Int32,
  dst_h : Int32,
) -> Result[RgbaImage, String] {
  if dst_w <= 0 || dst_h <= 0 {
    return Err("target width and height must be positive")
  }
  let total_64 = dst_w.to_int64() * dst_h.to_int64() * 4L
  if total_64 > 0x7FFFFFFFL {
    return Err("target dimensions exceed maximum buffer size")
  }
  if dst_w == img.width && dst_h == img.height {
    return Ok({
      width: dst_w,
      height: dst_h,
      pixels: Bytes::from_array(copy_rgba_pixels(img.pixels)),
    })
  }
  let src_w = img.width
  let src_h = img.height
  let scale_x = src_w.to_double() / dst_w.to_double()
  let scale_y = src_h.to_double() / dst_h.to_double()
  let max_sx = src_w - 1
  let max_sy = src_h - 1
  let out : Array[Byte] = Array::make(dst_w * dst_h * 4, b'\x00')

  for dy in 0..<dst_h {
    let raw_sy = (dy.to_double() + 0.5) * scale_y - 0.5
    let sy = if raw_sy < 0.0 {
      0.0
    } else if raw_sy > max_sy.to_double() {
      max_sy.to_double()
    } else {
      raw_sy
    }
    let y0 = sy.to_int()
    let y1 = if y0 + 1 < src_h { y0 + 1 } else { max_sy }
    let fy = sy - y0.to_double()
    let wy0 = 1.0 - fy
    let wy1 = fy

    for dx in 0..<dst_w {
      let raw_sx = (dx.to_double() + 0.5) * scale_x - 0.5
      let sx = if raw_sx < 0.0 {
        0.0
      } else if raw_sx > max_sx.to_double() {
        max_sx.to_double()
      } else {
        raw_sx
      }
      let x0 = sx.to_int()
      let x1 = if x0 + 1 < src_w { x0 + 1 } else { max_sx }
      let fx = sx - x0.to_double()
      let wx0 = 1.0 - fx
      let wx1 = fx

      let o00 = (y0 * src_w + x0) * 4
      let o10 = (y0 * src_w + x1) * 4
      let o01 = (y1 * src_w + x0) * 4
      let o11 = (y1 * src_w + x1) * 4
      let dst_off = (dy * dst_w + dx) * 4

      for c in 0..<4 {
        let top = img.pixels[o00 + c].to_int().to_double() * wx0 +
          img.pixels[o10 + c].to_int().to_double() * wx1
        let bot = img.pixels[o01 + c].to_int().to_double() * wx0 +
          img.pixels[o11 + c].to_int().to_double() * wx1
        out[dst_off + c] = clamp_byte_round(top * wy0 + bot * wy1)
      }
    }
  }
  Ok({ width: dst_w, height: dst_h, pixels: Bytes::from_array(out), })
}

///|
/// Rotates `img` clockwise by `quarter_turns * 90` degrees (modulo 4; negative
/// values rotate counter-clockwise).
pub fn rotate_rgba_90(img : RgbaImage, quarter_turns : Int32) -> RgbaImage {
  let turns = (quarter_turns % 4 + 4) % 4
  let w = img.width
  let h = img.height
  if turns == 0 {
    return {
      width: w,
      height: h,
      pixels: Bytes::from_array(copy_rgba_pixels(img.pixels)),
    }
  }
  let (dst_w, dst_h) = if turns == 1 || turns == 3 { (h, w) } else { (w, h) }
  let out : Array[Byte] = Array::make(dst_w * dst_h * 4, b'\x00')
  for sy in 0..<h {
    for sx in 0..<w {
      let (dx, dy) = match turns {
        1 => (h - 1 - sy, sx)
        2 => (w - 1 - sx, h - 1 - sy)
        _ => (sy, w - 1 - sx)
      }
      let src_off = (sy * w + sx) * 4
      let dst_off = (dy * dst_w + dx) * 4
      out[dst_off] = img.pixels[src_off]
      out[dst_off + 1] = img.pixels[src_off + 1]
      out[dst_off + 2] = img.pixels[src_off + 2]
      out[dst_off + 3] = img.pixels[src_off + 3]
    }
  }
  { width: dst_w, height: dst_h, pixels: Bytes::from_array(out), }
}

///|
/// Flips `img` horizontally and/or vertically.
pub fn flip_rgba(
  img : RgbaImage,
  horizontal~ : Bool = false,
  vertical~ : Bool = false,
) -> RgbaImage {
  let w = img.width
  let h = img.height
  if !horizontal && !vertical {
    return {
      width: w,
      height: h,
      pixels: Bytes::from_array(copy_rgba_pixels(img.pixels)),
    }
  }
  let out : Array[Byte] = Array::make(w * h * 4, b'\x00')
  for sy in 0..<h {
    let dy = if vertical { h - 1 - sy } else { sy }
    for sx in 0..<w {
      let dx = if horizontal { w - 1 - sx } else { sx }
      let src_off = (sy * w + sx) * 4
      let dst_off = (dy * w + dx) * 4
      out[dst_off] = img.pixels[src_off]
      out[dst_off + 1] = img.pixels[src_off + 1]
      out[dst_off + 2] = img.pixels[src_off + 2]
      out[dst_off + 3] = img.pixels[src_off + 3]
    }
  }
  { width: w, height: h, pixels: Bytes::from_array(out), }
}

///|
/// Normalizes `img` from EXIF orientation code `1..8` into upright display orientation:
/// - `1`: Normal (identity)
/// - `2`: Flip horizontal
/// - `3`: Rotate 180°
/// - `4`: Flip vertical
/// - `5`: Transpose (mirror horizontal + rotate 270° CW, `(x, y) -> (y, x)`)
/// - `6`: Rotate 90° CW
/// - `7`: Transverse (mirror horizontal + rotate 90° CW)
/// - `8`: Rotate 270° CW (90° CCW)
///
/// Out-of-range orientation values return an unchanged copy.
pub fn apply_exif_orientation_rgba(
  img : RgbaImage,
  orientation : Int32,
) -> RgbaImage {
  match orientation {
    1 =>
      {
        width: img.width,
        height: img.height,
        pixels: Bytes::from_array(copy_rgba_pixels(img.pixels)),
      }
    2 => flip_rgba(img, horizontal=true)
    3 => rotate_rgba_90(img, 2)
    4 => flip_rgba(img, vertical=true)
    5 => flip_rgba(rotate_rgba_90(img, 1), horizontal=true)
    6 => rotate_rgba_90(img, 1)
    7 => flip_rgba(rotate_rgba_90(img, 3), horizontal=true)
    8 => rotate_rgba_90(img, 3)
    _ =>
      {
        width: img.width,
        height: img.height,
        pixels: Bytes::from_array(copy_rgba_pixels(img.pixels)),
      }
  }
}

///|
fn clamp_rect(
  img_w : Int32,
  img_h : Int32,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
) -> (Int32, Int32, Int32, Int32)? {
  if w <= 0 || h <= 0 {
    return None
  }
  let x0 = if x < 0 { 0 } else { x }
  let y0 = if y < 0 { 0 } else { y }
  let x1_64 = x.to_int64() + w.to_int64()
  let y1_64 = y.to_int64() + h.to_int64()
  let x1 = if x1_64 > img_w.to_int64() {
    img_w
  } else if x1_64 < 0L {
    0
  } else {
    x1_64.to_int()
  }
  let y1 = if y1_64 > img_h.to_int64() {
    img_h
  } else if y1_64 < 0L {
    0
  } else {
    y1_64.to_int()
  }
  if x0 >= x1 || y0 >= y1 {
    None
  } else {
    Some((x0, y0, x1, y1))
  }
}

///|
/// Pixelates (mosaic blurs) the rectangle `(x, y, w, h)` using `block_size x block_size`
/// tiles by averaging each tile's RGBA channels. Out-of-bounds parts of the
/// rectangle are clamped; `block_size <= 1` or an empty clamped region returns
/// an unchanged copy.
pub fn pixelate_rgba(
  img : RgbaImage,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  block_size : Int32,
) -> RgbaImage {
  let out = copy_rgba_pixels(img.pixels)
  if block_size <= 1 {
    return {
      width: img.width,
      height: img.height,
      pixels: Bytes::from_array(out),
    }
  }
  let (x0, y0, x1, y1) = match clamp_rect(img.width, img.height, x, y, w, h) {
    Some(r) => r
    None =>
      return {
        width: img.width,
        height: img.height,
        pixels: Bytes::from_array(out),
      }
  }
  let mut by = y0
  while by < y1 {
    let by_end = if by + block_size < y1 { by + block_size } else { y1 }
    let mut bx = x0
    while bx < x1 {
      let bx_end = if bx + block_size < x1 { bx + block_size } else { x1 }
      let mut sr = 0L
      let mut sg = 0L
      let mut sb = 0L
      let mut sa = 0L
      let mut count = 0L
      for py in by..<by_end {
        for px in bx..<bx_end {
          let off = (py * img.width + px) * 4
          sr += img.pixels[off].to_int().to_int64()
          sg += img.pixels[off + 1].to_int().to_int64()
          sb += img.pixels[off + 2].to_int().to_int64()
          sa += img.pixels[off + 3].to_int().to_int64()
          count += 1L
        }
      }
      let half = count / 2L
      let ar = ((sr + half) / count).to_int().to_byte()
      let ag = ((sg + half) / count).to_int().to_byte()
      let ab = ((sb + half) / count).to_int().to_byte()
      let aa = ((sa + half) / count).to_int().to_byte()
      for py in by..<by_end {
        for px in bx..<bx_end {
          let off = (py * img.width + px) * 4
          out[off] = ar
          out[off + 1] = ag
          out[off + 2] = ab
          out[off + 3] = aa
        }
      }
      bx = bx_end
    }
    by = by_end
  }
  { width: img.width, height: img.height, pixels: Bytes::from_array(out), }
}

///|
/// Fills the rectangle `(x, y, w, h)` with solid RGBA color `(r, g, b, a)`.
/// Coordinates outside the image are safely clipped.
pub fn fill_rect_rgba(
  img : RgbaImage,
  x : Int32,
  y : Int32,
  w : Int32,
  h : Int32,
  r : Byte,
  g : Byte,
  b : Byte,
  a : Byte,
) -> RgbaImage {
  let out = copy_rgba_pixels(img.pixels)
  let (x0, y0, x1, y1) = match clamp_rect(img.width, img.height, x, y, w, h) {
    Some(rect) => rect
    None =>
      return {
        width: img.width,
        height: img.height,
        pixels: Bytes::from_array(out),
      }
  }
  for py in y0..<y1 {
    for px in x0..<x1 {
      let off = (py * img.width + px) * 4
      out[off] = r
      out[off + 1] = g
      out[off + 2] = b
      out[off + 3] = a
    }
  }
  { width: img.width, height: img.height, pixels: Bytes::from_array(out), }
}

///|
/// Declarative image editing operation executed by `apply_image_ops` or
/// `ImageEditDriver::edit_image_file`.
#derive(Eq, Debug)
pub(all) enum ImageEditOp {
  Crop(Int32, Int32, Int32, Int32)
  Resize(Int32, Int32)
  Rotate90(Int32)
  Flip(Bool, Bool)
  ExifOrient(Int32)
  Pixelate(Int32, Int32, Int32, Int32, Int32)
  FillRect(Int32, Int32, Int32, Int32, Byte, Byte, Byte, Byte)
}

///|
/// Applies a sequence of `ImageEditOp` steps in order, stopping on the first error.
pub fn apply_image_ops(
  img : RgbaImage,
  ops : Array[ImageEditOp],
) -> Result[RgbaImage, String] {
  let mut cur = img
  for op in ops {
    match op {
      Crop(x, y, w, h) =>
        match crop_rgba(cur, x, y, w, h) {
          Ok(next) => cur = next
          Err(e) => return Err(e)
        }
      Resize(dst_w, dst_h) =>
        match resize_rgba_bilinear(cur, dst_w, dst_h) {
          Ok(next) => cur = next
          Err(e) => return Err(e)
        }
      Rotate90(turns) => cur = rotate_rgba_90(cur, turns)
      Flip(horizontal, vertical) => cur = flip_rgba(cur, horizontal~, vertical~)
      ExifOrient(orient) => cur = apply_exif_orientation_rgba(cur, orient)
      Pixelate(x, y, w, h, block_size) =>
        cur = pixelate_rgba(cur, x, y, w, h, block_size)
      FillRect(x, y, w, h, r, g, b, a) =>
        cur = fill_rect_rgba(cur, x, y, w, h, r, g, b, a)
    }
  }
  Ok(cur)
}

// ============================================================================
// Output format, native codec / video thumbnail driver, memory driver & host
// ============================================================================

///|
/// Output encoding format for `ImageEditDriver::edit_image_file`.
/// `Jpeg(quality)` expects quality in `1..=100`.
#derive(Eq, Debug)
pub(all) enum ImageOutputFormat {
  Png
  Jpeg(Int32)
}

///|
/// Platform backend contract for native file-based image editing (JPEG/HEIC/WebP/PNG)
/// and video frame thumbnail extraction.
///
/// Every method defaults to an honest unavailable response (`false` /
/// `Err("native codec unavailable")`).
pub(open) trait ImageEditDriver {
  fn is_native_codec_available(Self) -> Bool = _
  fn edit_image_file(
    Self,
    String,
    String,
    Array[ImageEditOp],
    ImageOutputFormat,
  ) -> Result[(Int32, Int32), String] = _
  fn video_frame_thumbnail(Self, String, Double, Int32) -> Result[Bytes, String] = _
}

///|
impl ImageEditDriver with fn is_native_codec_available(_self) {
  false
}

///|
impl ImageEditDriver with fn edit_image_file(
  _self,
  _src_path,
  _dst_path,
  _ops,
  _format,
) {
  Err("native codec unavailable")
}

///|
impl ImageEditDriver with fn video_frame_thumbnail(
  _self,
  _video_path,
  _time_sec,
  _max_size,
) {
  Err("native codec unavailable")
}

///|
/// Zero-state `ImageEditDriver` exposing the honest default implementations.
pub struct UnsupportedImageEditDriver {}

///|
/// Creates an `UnsupportedImageEditDriver`.
pub fn UnsupportedImageEditDriver::new() -> UnsupportedImageEditDriver {
  UnsupportedImageEditDriver::{ }
}

///|
pub impl ImageEditDriver for UnsupportedImageEditDriver

///|
/// Deterministic in-memory `ImageEditDriver` for headless tests.
pub struct MemoryImageEditDriver {
  priv mut available : Bool
  priv images : Map[String, RgbaImage]
  priv encoded_pngs : Map[String, Bytes]
  priv output_formats : Map[String, ImageOutputFormat]
  priv video_frames : Map[String, RgbaImage]
  priv video_requests : Array[(String, Double, Int32)]
}

///|
/// Creates a `MemoryImageEditDriver` (defaults to `available = true`).
pub fn MemoryImageEditDriver::new(
  available~ : Bool = true,
) -> MemoryImageEditDriver {
  {
    available,
    images: Map([]),
    encoded_pngs: Map([]),
    output_formats: Map([]),
    video_frames: Map([]),
    video_requests: [],
  }
}

///|
/// Toggles whether the simulated native codec reports availability.
pub fn MemoryImageEditDriver::set_available(
  self : MemoryImageEditDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Seeds an in-memory image at `path`.
pub fn MemoryImageEditDriver::seed_image(
  self : MemoryImageEditDriver,
  path : String,
  img : RgbaImage,
) -> Unit {
  self.images.set(path, img)
}

///|
/// Reads back an image stored at `path` (seeded or produced by `edit_image_file`).
pub fn MemoryImageEditDriver::read_image(
  self : MemoryImageEditDriver,
  path : String,
) -> RgbaImage? {
  self.images.get(path)
}

///|
/// Returns the encoded PNG bytes written to `dst_path` by `edit_image_file`
/// when `format == Png`.
pub fn MemoryImageEditDriver::read_encoded_png(
  self : MemoryImageEditDriver,
  path : String,
) -> Bytes? {
  self.encoded_pngs.get(path)
}

///|
/// Returns the `ImageOutputFormat` used when `edit_image_file` wrote `dst_path`.
pub fn MemoryImageEditDriver::read_output_format(
  self : MemoryImageEditDriver,
  path : String,
) -> ImageOutputFormat? {
  self.output_formats.get(path)
}

///|
/// Seeds a video frame image returned (proportionally scaled to `max_size` and
/// PNG-encoded) by `video_frame_thumbnail`.
pub fn MemoryImageEditDriver::seed_video_frame(
  self : MemoryImageEditDriver,
  video_path : String,
  frame : RgbaImage,
) -> Unit {
  self.video_frames.set(video_path, frame)
}

///|
/// Returns `(video_path, time_sec, max_size)` calls recorded by `video_frame_thumbnail`.
pub fn MemoryImageEditDriver::video_thumbnail_requests(
  self : MemoryImageEditDriver,
) -> Array[(String, Double, Int32)] {
  self.video_requests.copy()
}

///|
fn is_finite_double(v : Double) -> Bool {
  v == v && v - v == 0.0
}

///|
fn fit_within_max_size(
  w : Int32,
  h : Int32,
  max_size : Int32,
) -> (Int32, Int32) {
  let max_dim = if w >= h { w } else { h }
  if max_dim <= max_size {
    return (w, h)
  }
  let scale = max_size.to_double() / max_dim.to_double()
  let nw = (w.to_double() * scale + 0.5).to_int()
  let nh = (h.to_double() * scale + 0.5).to_int()
  (if nw < 1 { 1 } else { nw }, if nh < 1 { 1 } else { nh })
}

///|
pub impl ImageEditDriver for MemoryImageEditDriver with fn is_native_codec_available(
  self,
) {
  self.available
}

///|
pub impl ImageEditDriver for MemoryImageEditDriver with fn edit_image_file(
  self,
  src_path,
  dst_path,
  ops,
  format,
) {
  if !self.available {
    return Err("native codec unavailable")
  }
  if src_path.trim().to_owned() == "" {
    return Err("src_path must not be empty")
  }
  if dst_path.trim().to_owned() == "" {
    return Err("dst_path must not be empty")
  }
  match format {
    Jpeg(q) =>
      if q < 1 || q > 100 {
        return Err("JPEG quality must be in 1..=100, got \{q}")
      }
    Png => ()
  }
  let src = match self.images.get(src_path) {
    Some(img) => img
    None => return Err("source image not found: \{src_path}")
  }
  let edited = match apply_image_ops(src, ops) {
    Ok(img) => img
    Err(e) => return Err(e)
  }
  self.images.set(dst_path, edited)
  self.output_formats.set(dst_path, format)
  match format {
    Png => self.encoded_pngs.set(dst_path, encode_rgba_png(edited))
    Jpeg(_) => self.encoded_pngs.remove(dst_path)
  }
  Ok((edited.width, edited.height))
}

///|
pub impl ImageEditDriver for MemoryImageEditDriver with fn video_frame_thumbnail(
  self,
  video_path,
  time_sec,
  max_size,
) {
  if !self.available {
    return Err("native codec unavailable")
  }
  if video_path.trim().to_owned() == "" {
    return Err("video_path must not be empty")
  }
  if !is_finite_double(time_sec) || time_sec < 0.0 {
    return Err("time_sec must be finite and non-negative")
  }
  if max_size <= 0 {
    return Err("max_size must be positive")
  }
  let frame = match self.video_frames.get(video_path) {
    Some(img) => img
    None => return Err("video not found: \{video_path}")
  }
  self.video_requests.push((video_path, time_sec, max_size))
  let (tw, th) = fit_within_max_size(frame.width, frame.height, max_size)
  let scaled = match resize_rgba_bilinear(frame, tw, th) {
    Ok(img) => img
    Err(e) => return Err(e)
  }
  Ok(encode_rgba_png(scaled))
}

// ============================================================================
// Typed host facade & JSON RPC dispatcher
// ============================================================================

///|
/// High-level Image Editing host wrapping any `&ImageEditDriver`.
pub struct ImageEditHost(&ImageEditDriver)

///|
/// Creates an `ImageEditHost` from a concrete `ImageEditDriver`.
pub fn[D : ImageEditDriver] ImageEditHost::new(driver : D) -> ImageEditHost {
  ImageEditHost(driver)
}

///|
/// Creates an `ImageEditHost` from a trait object `&ImageEditDriver`.
pub fn ImageEditHost::new_dyn(driver : &ImageEditDriver) -> ImageEditHost {
  ImageEditHost(driver)
}

///|
/// Reports whether the platform driver provides native image/video codecs.
pub fn ImageEditHost::is_native_codec_available(self : ImageEditHost) -> Bool {
  self.0.is_native_codec_available()
}

///|
/// Applies `ops` to `src_path`, encodes as `format` to `dst_path`, and returns
/// the output `(width, height)`.
pub fn ImageEditHost::edit_image_file(
  self : ImageEditHost,
  src_path : String,
  dst_path : String,
  ops : Array[ImageEditOp],
  format : ImageOutputFormat,
) -> Result[(Int32, Int32), String] {
  self.0.edit_image_file(src_path, dst_path, ops, format)
}

///|
/// Extracts a video frame at `time_sec` scaled within `max_size` as PNG bytes.
pub fn ImageEditHost::video_frame_thumbnail(
  self : ImageEditHost,
  video_path : String,
  time_sec : Double,
  max_size~ : Int32 = 256,
) -> Result[Bytes, String] {
  self.0.video_frame_thumbnail(video_path, time_sec, max_size)
}

// ============================================================================
// JSON / base64 wire helpers for `ImageEditHost::dispatch_op`
// ============================================================================

///|
const IMG_B64 : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
fn img_b64_encode(data : Bytes) -> String {
  let sb = StringBuilder()
  let n = data.length()
  let mut i = 0
  while i < n {
    let b0 = data[i].to_int()
    let b1 = if i + 1 < n { data[i + 1].to_int() } else { 0 }
    let b2 = if i + 2 < n { data[i + 2].to_int() } else { 0 }
    let v = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(IMG_B64[(v >> 18) & 63].unsafe_to_char())
    sb.write_char(IMG_B64[(v >> 12) & 63].unsafe_to_char())
    sb.write_char(
      if i + 1 < n {
        IMG_B64[(v >> 6) & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    sb.write_char(
      if i + 2 < n {
        IMG_B64[v & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    i += 3
  }
  sb.to_string()
}

///|
fn img_b64_val(code : Int32) -> Int32 {
  if code >= 65 && code <= 90 {
    code - 65
  } else if code >= 97 && code <= 122 {
    code - 97 + 26
  } else if code >= 48 && code <= 57 {
    code - 48 + 52
  } else if code == 43 {
    62
  } else if code == 47 {
    63
  } else {
    -1
  }
}

///|
fn img_b64_decode(s : String) -> Result[Bytes, String] {
  let clean : Array[Int32] = []
  for i in 0..<s.length() {
    let c = s[i].to_int()
    if c == 32 || c == 9 || c == 10 || c == 13 {
      continue
    }
    clean.push(c)
  }
  let n = clean.length()
  if n % 4 != 0 {
    return Err("invalid base64 length")
  }
  let out : Array[Byte] = []
  let mut i = 0
  while i < n {
    let c0 = clean[i]
    let c1 = clean[i + 1]
    let c2 = clean[i + 2]
    let c3 = clean[i + 3]
    let v0 = img_b64_val(c0)
    let v1 = img_b64_val(c1)
    if v0 < 0 || v1 < 0 {
      return Err("invalid base64 character")
    }
    let pad2 = c2 == 61
    let pad3 = c3 == 61
    let v2 = if pad2 { 0 } else { img_b64_val(c2) }
    let v3 = if pad3 { 0 } else { img_b64_val(c3) }
    if (!pad2 && v2 < 0) || (!pad3 && v3 < 0) || (pad2 && !pad3) {
      return Err("invalid base64 padding")
    }
    let triple = (v0 << 18) | (v1 << 12) | (v2 << 6) | v3
    out.push(((triple >> 16) & 0xFF).to_byte())
    if !pad2 {
      out.push(((triple >> 8) & 0xFF).to_byte())
    }
    if !pad3 {
      out.push((triple & 0xFF).to_byte())
    }
    i += 4
  }
  Ok(Bytes::from_array(out))
}

///|
fn img_ok_json(fields : Array[(String, Json)]) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(true))
  for kv in fields {
    m.set(kv.0, kv.1)
  }
  Json::object(m).stringify()
}

///|
fn img_err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn img_parse_payload_obj(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  let trimmed = payload_json.trim().to_owned()
  if trimmed == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(trimmed) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
fn img_req_str(m : Map[String, Json], key : String) -> Result[String, String] {
  match m.get(key) {
    Some(String(s)) => Ok(s)
    _ => Err("missing string field '\{key}'")
  }
}

///|
fn img_req_int32(m : Map[String, Json], key : String) -> Result[Int32, String] {
  match m.get(key) {
    Some(Number(n, ..)) => Ok(n.to_int())
    _ => Err("missing numeric field '\{key}'")
  }
}

///|
fn img_opt_int32(
  m : Map[String, Json],
  key : String,
  default : Int32,
) -> Result[Int32, String] {
  match m.get(key) {
    None | Some(Null) => Ok(default)
    Some(Number(n, ..)) => Ok(n.to_int())
    _ => Err("field '\{key}' must be a number")
  }
}

///|
fn img_opt_bool(
  m : Map[String, Json],
  key : String,
  default : Bool,
) -> Result[Bool, String] {
  match m.get(key) {
    None | Some(Null) => Ok(default)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("field '\{key}' must be a boolean")
  }
}

///|
fn img_req_byte(m : Map[String, Json], key : String) -> Result[Byte, String] {
  match m.get(key) {
    Some(Number(n, ..)) => {
      let v = n.to_int()
      if v < 0 || v > 255 {
        Err("channel '\{key}' must be in 0..=255")
      } else {
        Ok(v.to_byte())
      }
    }
    _ => Err("missing numeric byte field '\{key}'")
  }
}

///|
fn parse_image_op_json(item : Json) -> Result[ImageEditOp, String] {
  let obj = match item {
    Object(m) => m
    _ => return Err("each op must be a JSON object")
  }
  let kind = match img_req_str(obj, "op") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  match kind {
    "crop" => {
      let x = match img_req_int32(obj, "x") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match img_req_int32(obj, "y") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let w = match img_req_int32(obj, "w") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let h = match img_req_int32(obj, "h") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(Crop(x, y, w, h))
    }
    "resize" => {
      let w = match img_req_int32(obj, "w") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let h = match img_req_int32(obj, "h") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(Resize(w, h))
    }
    "rotate90" | "rotate_90" => {
      let turns = match img_req_int32(obj, "quarter_turns") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(Rotate90(turns))
    }
    "flip" => {
      let horizontal = match img_opt_bool(obj, "horizontal", false) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let vertical = match img_opt_bool(obj, "vertical", false) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(Flip(horizontal, vertical))
    }
    "exif_orient" | "exifOrient" => {
      let orientation = match img_req_int32(obj, "orientation") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(ExifOrient(orientation))
    }
    "pixelate" => {
      let x = match img_req_int32(obj, "x") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match img_req_int32(obj, "y") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let w = match img_req_int32(obj, "w") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let h = match img_req_int32(obj, "h") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let block_size = match img_req_int32(obj, "block_size") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(Pixelate(x, y, w, h, block_size))
    }
    "fill_rect" | "fillRect" => {
      let x = match img_req_int32(obj, "x") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let y = match img_req_int32(obj, "y") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let w = match img_req_int32(obj, "w") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let h = match img_req_int32(obj, "h") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let r = match img_req_byte(obj, "r") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let g = match img_req_byte(obj, "g") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let b = match img_req_byte(obj, "b") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      let a = match img_req_byte(obj, "a") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      Ok(FillRect(x, y, w, h, r, g, b, a))
    }
    other => Err("unknown image edit op: \{other}")
  }
}

///|
fn parse_image_ops_array(
  m : Map[String, Json],
) -> Result[Array[ImageEditOp], String] {
  match m.get("ops") {
    None | Some(Null) => Ok([])
    Some(Array(items)) => {
      let out : Array[ImageEditOp] = []
      for item in items {
        match parse_image_op_json(item) {
          Ok(op) => out.push(op)
          Err(e) => return Err(e)
        }
      }
      Ok(out)
    }
    _ => Err("field 'ops' must be an array")
  }
}

///|
fn parse_output_format(
  m : Map[String, Json],
) -> Result[ImageOutputFormat, String] {
  match m.get("format") {
    None | Some(Null) | Some(String("png")) => Ok(Png)
    Some(String("jpeg")) | Some(String("jpg")) => {
      let quality = match img_opt_int32(m, "quality", 85) {
        Ok(q) => q
        Err(e) => return Err(e)
      }
      Ok(Jpeg(quality))
    }
    Some(Object(fm)) =>
      match fm.get("jpeg") {
        Some(Number(q, ..)) => Ok(Jpeg(q.to_int()))
        _ => Err("format object must contain numeric 'jpeg' quality")
      }
    Some(String(other)) => Err("unknown image output format: \{other}")
    _ => Err("field 'format' must be 'png', 'jpeg', or {\"jpeg\": quality}")
  }
}

///|
/// Dispatches a JSON image-edit RPC operation `(op, payload_json)` and returns
/// a structured JSON response (`{"ok":true,...}` or `{"ok":false,"error":...}`).
///
/// Supported ops: `is_native_codec_available`, `edit_image_file` / `edit_image`,
/// `video_frame_thumbnail` / `video_frame`, and `apply_png_ops` (plus camelCase aliases).
pub fn ImageEditHost::dispatch_op(
  self : ImageEditHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match img_parse_payload_obj(payload_json) {
    Ok(m) => m
    Err(msg) => return img_err_json(msg)
  }
  match op {
    "is_native_codec_available" | "isNativeCodecAvailable" =>
      img_ok_json([
        ("available", Json::boolean(self.is_native_codec_available())),
      ])
    "edit_image_file" | "editImageFile" | "edit_image" | "editImage" => {
      let src_path = match img_req_str(obj, "src_path") {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let dst_path = match img_req_str(obj, "dst_path") {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let ops = match parse_image_ops_array(obj) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let format = match parse_output_format(obj) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      match self.edit_image_file(src_path, dst_path, ops, format) {
        Ok((w, h)) =>
          img_ok_json([
            ("width", Json::number(w.to_double())),
            ("height", Json::number(h.to_double())),
          ])
        Err(msg) => img_err_json(msg)
      }
    }
    "video_frame_thumbnail"
    | "videoFrameThumbnail"
    | "video_frame"
    | "videoFrame" => {
      let video_path = match img_req_str(obj, "video_path") {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let time_sec = match obj.get("time_sec") {
        None | Some(Null) => 0.0
        Some(Number(n, ..)) => n
        _ => return img_err_json("field 'time_sec' must be a number")
      }
      let max_size = match img_opt_int32(obj, "max_size", 256) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      match self.video_frame_thumbnail(video_path, time_sec, max_size~) {
        Ok(png) =>
          img_ok_json([
            ("byte_length", Json::number(png.length().to_double())),
            ("png_base64", Json::string(img_b64_encode(png))),
          ])
        Err(msg) => img_err_json(msg)
      }
    }
    "apply_png_ops" | "applyPngOps" => {
      let b64 = match img_req_str(obj, "png_base64") {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let png_bytes = match img_b64_decode(b64) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let img = match decode_stored_rgba_png(png_bytes) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let ops = match parse_image_ops_array(obj) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let edited = match apply_image_ops(img, ops) {
        Ok(v) => v
        Err(msg) => return img_err_json(msg)
      }
      let out_png = encode_rgba_png(edited)
      img_ok_json([
        ("width", Json::number(edited.width.to_double())),
        ("height", Json::number(edited.height.to_double())),
        ("byte_length", Json::number(out_png.length().to_double())),
        ("png_base64", Json::string(img_b64_encode(out_png))),
      ])
    }
    other => img_err_json("unknown imageedit op: \{other}")
  }
}
