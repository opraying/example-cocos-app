///|
/// Host image decoding for three's native loaders: ImageIO-backed
/// decoder registered via `@loaders.register_host_image_decoder`.
/// Covers JPEG/WebP/GIF/BMP etc. that the in-engine PNG decoder
/// declines; failures return `None` (three falls back to its
/// sniff-only placeholder / error path).

///|
/// Decode encoded image `bytes` (f64 byte values, three's native
/// interchange form) to `(width, height, RGBA8 byte values)`.
pub fn decode_image_bytes(
  bytes : Array[Double],
) -> (Int32, Int32, Array[Double])? {
  let arr : Array[Byte] = []
  for b in bytes {
    arr.push((b.to_int() & 0xFF).to_byte())
  }
  let raw = Bytes::from_array(arr)
  match @ImageIO.cg_image_source_decode_rgba(raw) {
    Some((w, h, rgba)) => {
      let out : Array[Double] = []
      for i in 0..<rgba.length() {
        out.push(rgba[i].to_double())
      }
      Some((w, h, out))
    }
    None => None
  }
}

///|
/// Register the ImageIO decoder with three's loaders. Call once at
/// host startup before any image load.
pub fn install_imageio_decoder() -> Unit {
  @loaders.register_host_image_decoder(decode_image_bytes)
}
