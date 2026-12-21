///|
/// Host decoder end-to-end on ImageIO itself: encode a solid-color
/// RGBA image to JPEG with CGImageDestination, then decode it back
/// through `decode_image_bytes` and check size + approximate center
/// pixels (JPEG is lossy; tolerances are generous).
#cfg(target="native")
test "ImageIO JPEG roundtrip through decode_image_bytes" {
  let w = 64
  let h = 64
  let vals : Array[Int32] = []
  for i in 0..<(w * h) {
    ignore(i)
    vals.push(200)
    vals.push(30)
    vals.push(60)
    vals.push(255)
  }
  let pixels : Array[Byte] = vals.map(n => n.to_byte())
  let img = match
    @CoreGraphics.CGImage::create_rgba8_zero_copy(
      w,
      h,
      Bytes::from_array(pixels),
      premultiplied=false,
      srgb=true,
    ) {
    Some(cg) => cg
    None => abort("roundtrip: create_rgba8_zero_copy failed")
  }
  let jpeg = match
    img.with_raw(fn(raw) {
      @ImageIO.cg_image_encode_to_bytes(raw, "public.jpeg")
    }) {
    Some(bytes) => bytes
    None => abort("roundtrip: JPEG encode failed")
  }
  let encoded : Array[Double] = []
  for i in 0..<jpeg.length() {
    encoded.push(jpeg[i].to_double())
  }
  match decode_image_bytes(encoded) {
    Some((dw, dh, rgba)) => {
      assert_eq(dw, w)
      assert_eq(dh, h)
      assert_eq(rgba.length(), w * h * 4)
      // Center pixel ≈ (200, 30, 60, 255) within JPEG tolerance.
      let c = (h / 2 * w + w / 2) * 4
      assert_true((rgba[c] - 200.0).abs() < 16.0)
      assert_true((rgba[c + 1] - 30.0).abs() < 16.0)
      assert_true((rgba[c + 2] - 60.0).abs() < 16.0)
      assert_eq(rgba[c + 3], 255.0)
    }
    None => assert_true(false)
  }
  // Garbage input is declined, not crashed on.
  assert_true(decode_image_bytes([1.0, 2.0, 3.0]) is None)
}
