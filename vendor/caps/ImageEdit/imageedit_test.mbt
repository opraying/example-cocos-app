///|
fn test_b64_encode(data : Bytes) -> String {
  let alpha = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  let sb = StringBuilder()
  let n = data.length()
  let mut i = 0
  while i < n {
    let b0 = data[i].to_int()
    let b1 = if i + 1 < n { data[i + 1].to_int() } else { 0 }
    let b2 = if i + 2 < n { data[i + 2].to_int() } else { 0 }
    let v = (b0 << 16) | (b1 << 8) | b2
    sb.write_char(alpha[(v >> 18) & 63].unsafe_to_char())
    sb.write_char(alpha[(v >> 12) & 63].unsafe_to_char())
    sb.write_char(
      if i + 1 < n {
        alpha[(v >> 6) & 63].unsafe_to_char()
      } else {
        '='
      },
    )
    sb.write_char(if i + 2 < n { alpha[v & 63].unsafe_to_char() } else { '=' })
    i += 3
  }
  sb.to_string()
}

///|
fn make_labeled_3x2() -> @imageedit.RgbaImage {
  // 6 distinct pixels so every coordinate transform is uniquely observable:
  // row 0: (10,1,2,255) (20,1,2,255) (30,1,2,255)
  // row 1: (40,1,2,255) (50,1,2,255) (60,1,2,255)
  let raw : Array[Byte] = [
    b'\x0a', b'\x01', b'\x02', b'\xff', b'\x14', b'\x01', b'\x02', b'\xff', b'\x1e',
    b'\x01', b'\x02', b'\xff', b'\x28', b'\x01', b'\x02', b'\xff', b'\x32', b'\x01',
    b'\x02', b'\xff', b'\x3c', b'\x01', b'\x02', b'\xff',
  ]
  match @imageedit.RgbaImage::new(3, 2, Bytes::from_array(raw)) {
    Ok(img) => img
    Err(e) => abort("make_labeled_3x2 failed: \{e}")
  }
}

///|
fn red_grid(img : @imageedit.RgbaImage) -> Array[Int32] {
  let out : Array[Int32] = []
  for y in 0..<img.height {
    for x in 0..<img.width {
      match img.pixel_at(x, y) {
        Some((r, _, _, _)) => out.push(r.to_int())
        None => out.push(-1)
      }
    }
  }
  out
}

///|
test "RgbaImage validation, solid construction, and pixel_at bounds" {
  assert_true(
    @imageedit.RgbaImage::new(0, 1, Bytes::make(0, b'\x00')) is Err(_),
  )
  assert_true(
    @imageedit.RgbaImage::new(1, -2, Bytes::make(0, b'\x00')) is Err(_),
  )
  assert_true(
    @imageedit.RgbaImage::new(2, 2, Bytes::make(12, b'\x00')) is Err(_),
  )

  let img = match
    @imageedit.RgbaImage::solid(2, 3, b'\x10', b'\x20', b'\x30', b'\x40') {
    Ok(v) => v
    Err(e) => fail("solid failed: \{e}")
  }
  assert_eq(img.width, 2)
  assert_eq(img.height, 3)
  assert_eq(img.pixels.length(), 24)
  assert_eq(img.pixel_at(1, 2), Some((b'\x10', b'\x20', b'\x30', b'\x40')))
  assert_eq(img.pixel_at(-1, 0), None)
  assert_eq(img.pixel_at(2, 0), None)
  assert_eq(img.pixel_at(0, 3), None)
}

///|
test "crop_rgba extracts exact sub-rectangle and rejects out-of-bounds" {
  let img = make_labeled_3x2()
  let cropped = match @imageedit.crop_rgba(img, 1, 0, 2, 2) {
    Ok(c) => c
    Err(e) => fail("crop failed: \{e}")
  }
  assert_eq(cropped.width, 2)
  assert_eq(cropped.height, 2)
  assert_eq(red_grid(cropped), [20, 30, 50, 60])

  assert_true(@imageedit.crop_rgba(img, -1, 0, 1, 1) is Err(_))
  assert_true(@imageedit.crop_rgba(img, 0, 0, 0, 1) is Err(_))
  assert_true(@imageedit.crop_rgba(img, 2, 0, 2, 1) is Err(_))
  assert_true(@imageedit.crop_rgba(img, 0, 1, 1, 2) is Err(_))
}

///|
test "resize_rgba_bilinear identity, solid invariance, and interpolation" {
  let img = make_labeled_3x2()
  assert_eq(@imageedit.resize_rgba_bilinear(img, 3, 2), Ok(img))
  assert_true(@imageedit.resize_rgba_bilinear(img, 0, 2) is Err(_))
  assert_true(@imageedit.resize_rgba_bilinear(img, 2, -1) is Err(_))

  // Solid image stays identical at any target resolution.
  let solid = match
    @imageedit.RgbaImage::solid(3, 3, b'\x7f', b'\x11', b'\xfe', b'\xcc') {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let resized_solid = match @imageedit.resize_rgba_bilinear(solid, 7, 5) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(resized_solid.width, 7)
  assert_eq(resized_solid.height, 5)
  assert_eq(
    resized_solid.pixel_at(3, 2),
    Some((b'\x7f', b'\x11', b'\xfe', b'\xcc')),
  )

  // 2x1 horizontal gradient [0, 200] -> 4x1 samples at centers -0.25(0), 0.25, 0.75, 1.25(1)
  let grad = match
    @imageedit.RgbaImage::new(
      2,
      1,
      Bytes::from_array([
        b'\x00', b'\x00', b'\x00', b'\xff', b'\xc8', b'\x00', b'\x00', b'\xff',
      ]),
    ) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let up = match @imageedit.resize_rgba_bilinear(grad, 4, 1) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(red_grid(up), [0, 50, 150, 200])

  // Downscaling 2x1 [0, 200] -> 1x1 averages center at 0.5 -> 100.
  let down = match @imageedit.resize_rgba_bilinear(grad, 1, 1) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(red_grid(down), [100])
}

///|
test "rotate_rgba_90 and flip_rgba geometry on asymmetric 3x2 grid" {
  let img = make_labeled_3x2()

  // 90 CW: 2x3
  let r90 = @imageedit.rotate_rgba_90(img, 1)
  assert_eq((r90.width, r90.height), (2, 3))
  assert_eq(red_grid(r90), [40, 10, 50, 20, 60, 30])

  // 180: 3x2
  let r180 = @imageedit.rotate_rgba_90(img, 2)
  assert_eq((r180.width, r180.height), (3, 2))
  assert_eq(red_grid(r180), [60, 50, 40, 30, 20, 10])

  // 270 CW (and -1 turn): 2x3
  let r270 = @imageedit.rotate_rgba_90(img, 3)
  assert_eq((r270.width, r270.height), (2, 3))
  assert_eq(red_grid(r270), [30, 60, 20, 50, 10, 40])
  assert_eq(@imageedit.rotate_rgba_90(img, -1), r270)
  assert_eq(@imageedit.rotate_rgba_90(img, 4), img)

  // Flips
  let fh = @imageedit.flip_rgba(img, horizontal=true)
  assert_eq(red_grid(fh), [30, 20, 10, 60, 50, 40])
  let fv = @imageedit.flip_rgba(img, vertical=true)
  assert_eq(red_grid(fv), [40, 50, 60, 10, 20, 30])
  assert_eq(@imageedit.flip_rgba(img, horizontal=true, vertical=true), r180)
  assert_eq(@imageedit.flip_rgba(img), img)
}

///|
test "apply_exif_orientation_rgba covers all 8 EXIF orientation codes" {
  let img = make_labeled_3x2()

  // 1: identity
  assert_eq(@imageedit.apply_exif_orientation_rgba(img, 1), img)
  // 2: horizontal mirror
  assert_eq(red_grid(@imageedit.apply_exif_orientation_rgba(img, 2)), [
    30, 20, 10, 60, 50, 40,
  ])
  // 3: rotate 180
  assert_eq(red_grid(@imageedit.apply_exif_orientation_rgba(img, 3)), [
    60, 50, 40, 30, 20, 10,
  ])
  // 4: vertical mirror
  assert_eq(red_grid(@imageedit.apply_exif_orientation_rgba(img, 4)), [
    40, 50, 60, 10, 20, 30,
  ])
  // 5: transpose (ux, uy) = (sy, sx) -> 2x3: [10, 40; 20, 50; 30, 60]
  let o5 = @imageedit.apply_exif_orientation_rgba(img, 5)
  assert_eq((o5.width, o5.height), (2, 3))
  assert_eq(red_grid(o5), [10, 40, 20, 50, 30, 60])
  assert_eq(@imageedit.apply_exif_orientation_rgba(o5, 5), img)
  // 6: rotate 90 CW -> 2x3: [40, 10; 50, 20; 60, 30]
  let o6 = @imageedit.apply_exif_orientation_rgba(img, 6)
  assert_eq((o6.width, o6.height), (2, 3))
  assert_eq(red_grid(o6), [40, 10, 50, 20, 60, 30])
  // 7: transverse (ux, uy) = (h-1-sy, w-1-sx) -> 2x3: [60, 30; 50, 20; 40, 10]
  let o7 = @imageedit.apply_exif_orientation_rgba(img, 7)
  assert_eq((o7.width, o7.height), (2, 3))
  assert_eq(red_grid(o7), [60, 30, 50, 20, 40, 10])
  assert_eq(@imageedit.apply_exif_orientation_rgba(o7, 7), img)
  // 8: rotate 270 CW -> 2x3: [30, 60; 20, 50; 10, 40]
  let o8 = @imageedit.apply_exif_orientation_rgba(img, 8)
  assert_eq((o8.width, o8.height), (2, 3))
  assert_eq(red_grid(o8), [30, 60, 20, 50, 10, 40])
  // 6 followed by 8 is identity
  assert_eq(@imageedit.apply_exif_orientation_rgba(o6, 8), img)
  // Out-of-range orientation is a safe copy
  assert_eq(@imageedit.apply_exif_orientation_rgba(img, 0), img)
  assert_eq(@imageedit.apply_exif_orientation_rgba(img, 99), img)
}

///|
test "pixelate_rgba, fill_rect_rgba, and apply_image_ops pipeline" {
  // 4x2 image:
  // left 2x2 block has R values 10, 30, 50, 70 -> average 40
  let raw : Array[Byte] = [
    b'\x0a', b'\x00', b'\x00', b'\xff', b'\x1e', b'\x00', b'\x00', b'\xff', b'\xc8',
    b'\x00', b'\x00', b'\xff', b'\xd2', b'\x00', b'\x00', b'\xff', b'\x32', b'\x00',
    b'\x00', b'\xff', b'\x46', b'\x00', b'\x00', b'\xff', b'\xdc', b'\x00', b'\x00',
    b'\xff', b'\xe6', b'\x00', b'\x00', b'\xff',
  ]
  let img = match @imageedit.RgbaImage::new(4, 2, Bytes::from_array(raw)) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let pix = @imageedit.pixelate_rgba(img, 0, 0, 2, 2, 2)
  assert_eq(red_grid(pix), [40, 40, 200, 210, 40, 40, 220, 230])
  assert_eq(@imageedit.pixelate_rgba(img, 0, 0, 4, 2, 1), img)

  // fill_rect_rgba clips safely against image bounds
  let filled = @imageedit.fill_rect_rgba(
    img, 2, -1, 10, 2, b'\xff', b'\x80', b'\x00', b'\xff',
  )
  assert_eq(filled.pixel_at(2, 0), Some((b'\xff', b'\x80', b'\x00', b'\xff')))
  assert_eq(filled.pixel_at(3, 0), Some((b'\xff', b'\x80', b'\x00', b'\xff')))
  assert_eq(filled.pixel_at(2, 1), Some((b'\xdc', b'\x00', b'\x00', b'\xff')))

  // Pipeline via apply_image_ops
  let ops : Array[@imageedit.ImageEditOp] = [
    FillRect(0, 0, 2, 2, b'\x64', b'\x32', b'\x10', b'\xff'),
    Crop(0, 0, 2, 2),
    Rotate90(1),
    Resize(4, 4),
  ]
  let out = match @imageedit.apply_image_ops(img, ops) {
    Ok(v) => v
    Err(e) => fail("apply_image_ops failed: \{e}")
  }
  assert_eq((out.width, out.height), (4, 4))
  assert_eq(out.pixel_at(2, 2), Some((b'\x64', b'\x32', b'\x10', b'\xff')))

  // Invalid op short-circuits with Err
  assert_true(@imageedit.apply_image_ops(img, [Crop(0, 0, 99, 1)]) is Err(_))
}

///|
test "RFC checksum test vectors (CRC-32 & Adler-32)" {
  let crc_vec = Bytes::from_array([
    b'1', b'2', b'3', b'4', b'5', b'6', b'7', b'8', b'9',
  ])
  assert_eq(@imageedit.crc32_bytes(crc_vec), 0xCBF43926U)

  let adler_vec = Bytes::from_array([
    b'W', b'i', b'k', b'i', b'p', b'e', b'd', b'i', b'a',
  ])
  assert_eq(@imageedit.adler32_bytes(adler_vec), 0x11E60398U)
}

///|
test "encode_rgba_png & decode_stored_rgba_png structure and exact round-trip" {
  let img = make_labeled_3x2()
  let png = @imageedit.encode_rgba_png(img)

  // Verify 8-byte PNG signature
  assert_eq(png[0], b'\x89')
  assert_eq(png[1], b'P')
  assert_eq(png[2], b'N')
  assert_eq(png[3], b'G')
  assert_eq(png[4], b'\x0d')
  assert_eq(png[5], b'\x0a')
  assert_eq(png[6], b'\x1a')
  assert_eq(png[7], b'\x0a')

  // Verify IHDR chunk header & fields (8-bit RGBA color_type=6)
  assert_eq(png[11], b'\x0d')
  assert_eq(png[12], b'I')
  assert_eq(png[13], b'H')
  assert_eq(png[14], b'D')
  assert_eq(png[15], b'R')
  assert_eq(png[24], b'\x08')
  assert_eq(png[25], b'\x06')

  // Verify IDAT zlib header CMF=0x78 FLG=0x01 right after IHDR
  assert_eq(png[37], b'I')
  assert_eq(png[38], b'D')
  assert_eq(png[39], b'A')
  assert_eq(png[40], b'T')
  assert_eq(png[41], b'\x78')
  assert_eq(png[42], b'\x01')

  // Verify trailing IEND chunk (length 0 + "IEND" + CRC 0xAE426082)
  let n = png.length()
  assert_eq(png[n - 8], b'I')
  assert_eq(png[n - 7], b'E')
  assert_eq(png[n - 6], b'N')
  assert_eq(png[n - 5], b'D')
  assert_eq(png[n - 4], b'\xae')
  assert_eq(png[n - 3], b'\x42')
  assert_eq(png[n - 2], b'\x60')
  assert_eq(png[n - 1], b'\x82')

  // Exact pixel round-trip
  assert_eq(@imageedit.decode_stored_rgba_png(png), Ok(img))
}

///|
test "PNG encoder splits large images across multiple <=65535-byte stored DEFLATE blocks" {
  // 160x110 RGBA -> 110 * (1 + 640) = 70,510 raw bytes (> 65535 -> 2 stored blocks!)
  let w = 160
  let h = 110
  let buf : Array[Byte] = Array::make(w * h * 4, b'\x00')
  for y in 0..<h {
    for x in 0..<w {
      let off = (y * w + x) * 4
      buf[off] = ((x * 3 + y) & 0xFF).to_byte()
      buf[off + 1] = ((y * 5) & 0xFF).to_byte()
      buf[off + 2] = ((x ^ y) & 0xFF).to_byte()
      buf[off + 3] = b'\xff'
    }
  }
  let big = match @imageedit.RgbaImage::new(w, h, Bytes::from_array(buf)) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  let png = @imageedit.encode_rgba_png(big)
  // First stored block header at byte 43 must have BFINAL=0 (non-final block)
  assert_eq(png[43], b'\x00')
  assert_eq(@imageedit.decode_stored_rgba_png(png), Ok(big))
}

///|
test "decode_stored_rgba_png rejects corrupted signature, CRC, Adler-32, and framing" {
  let img = make_labeled_3x2()
  let valid = @imageedit.encode_rgba_png(img)

  // Bad signature
  let bad_sig = Array::makei(valid.length(), fn(i) { valid[i] })
  bad_sig[0] = b'\x00'
  assert_true(
    @imageedit.decode_stored_rgba_png(Bytes::from_array(bad_sig)) is Err(_),
  )

  // Corrupted IHDR CRC byte
  let bad_crc = Array::makei(valid.length(), fn(i) { valid[i] })
  bad_crc[32] = (bad_crc[32].to_int() ^ 0xFF).to_byte()
  assert_true(
    @imageedit.decode_stored_rgba_png(Bytes::from_array(bad_crc)) is Err(_),
  )

  // Truncated before IEND
  let trunc = Array::makei(valid.length() - 12, fn(i) { valid[i] })
  assert_true(
    @imageedit.decode_stored_rgba_png(Bytes::from_array(trunc)) is Err(_),
  )

  // Corrupted Adler-32 with recomputed IDAT CRC so we specifically verify Adler-32 check
  let bad_adler_buf = Array::makei(valid.length(), fn(i) { valid[i] })
  let idat_len = (valid[33].to_int() << 24) |
    (valid[34].to_int() << 16) |
    (valid[35].to_int() << 8) |
    valid[36].to_int()
  let adler_last_byte = 33 + 8 + idat_len - 1
  bad_adler_buf[adler_last_byte] = (bad_adler_buf[adler_last_byte].to_int() ^ 1).to_byte()
  let idat_slice = Bytes::from_array(
    Array::makei(4 + idat_len, fn(i) { bad_adler_buf[37 + i] }),
  )
  let new_crc = @imageedit.crc32_bytes(idat_slice)
  let crc_off = 33 + 8 + idat_len
  bad_adler_buf[crc_off] = ((new_crc >> 24) & 0xFFU)
    .reinterpret_as_int()
    .to_byte()
  bad_adler_buf[crc_off + 1] = ((new_crc >> 16) & 0xFFU)
    .reinterpret_as_int()
    .to_byte()
  bad_adler_buf[crc_off + 2] = ((new_crc >> 8) & 0xFFU)
    .reinterpret_as_int()
    .to_byte()
  bad_adler_buf[crc_off + 3] = (new_crc & 0xFFU).reinterpret_as_int().to_byte()
  assert_true(
    @imageedit.decode_stored_rgba_png(Bytes::from_array(bad_adler_buf))
    is Err(_),
  )
}

///|
test "ImageEditDriver honest defaults and MemoryImageEditDriver file/video flows" {
  // Default unsupported driver returns honest unavailability.
  let unsup = @imageedit.ImageEditHost::new(
    @imageedit.UnsupportedImageEditDriver::new(),
  )
  assert_false(unsup.is_native_codec_available())
  assert_eq(
    unsup.edit_image_file(
      "/a.png",
      "/b.png",
      [],
      @imageedit.ImageOutputFormat::Png,
    ),
    Err("native codec unavailable"),
  )
  assert_eq(
    unsup.video_frame_thumbnail("/v.mp4", 1.5, max_size=128),
    Err("native codec unavailable"),
  )

  // MemoryImageEditDriver exercises full edit + PNG encode + video frame scaling.
  let drv = @imageedit.MemoryImageEditDriver::new()
  let src = make_labeled_3x2()
  drv.seed_image("/in/photo.png", src)
  let vframe = match
    @imageedit.RgbaImage::solid(40, 20, b'\x10', b'\x90', b'\xf0', b'\xff') {
    Ok(v) => v
    Err(e) => fail(e)
  }
  drv.seed_video_frame("/in/clip.mp4", vframe)

  let host = @imageedit.ImageEditHost::new(drv)
  assert_true(host.is_native_codec_available())

  // Edit image to PNG and verify encoded PNG round-trips!
  let dims = host.edit_image_file(
    "/in/photo.png",
    "/out/edited.png",
    [Rotate90(1), Flip(true, false)],
    @imageedit.ImageOutputFormat::Png,
  )
  assert_eq(dims, Ok((2, 3)))
  assert_eq(drv.read_output_format("/out/edited.png"), Some(Png))
  match
    (drv.read_image("/out/edited.png"), drv.read_encoded_png("/out/edited.png")) {
    (Some(expected_img), Some(png_bytes)) =>
      assert_eq(@imageedit.decode_stored_rgba_png(png_bytes), Ok(expected_img))
    _ => fail("expected stored edited image and PNG bytes")
  }

  // JPEG quality validation
  assert_true(
    host.edit_image_file("/in/photo.png", "/out/bad.jpg", [], Jpeg(0)) is Err(_),
  )
  assert_eq(
    host.edit_image_file("/in/photo.png", "/out/ok.jpg", [], Jpeg(85)),
    Ok((3, 2)),
  )
  assert_eq(drv.read_output_format("/out/ok.jpg"), Some(Jpeg(85)))

  // Video frame thumbnail scales 40x20 proportionally into max_size=10 -> 10x5 valid PNG
  let thumb_png = match
    host.video_frame_thumbnail("/in/clip.mp4", 2.5, max_size=10) {
    Ok(b) => b
    Err(e) => fail("video_frame_thumbnail failed: \{e}")
  }
  let decoded_thumb = match @imageedit.decode_stored_rgba_png(thumb_png) {
    Ok(img) => img
    Err(e) => fail("thumb decode failed: \{e}")
  }
  assert_eq((decoded_thumb.width, decoded_thumb.height), (10, 5))
  assert_eq(
    decoded_thumb.pixel_at(5, 2),
    Some((b'\x10', b'\x90', b'\xf0', b'\xff')),
  )
  assert_eq(drv.video_thumbnail_requests(), [("/in/clip.mp4", 2.5, 10)])
  assert_true(host.video_frame_thumbnail("/in/clip.mp4", -1.0) is Err(_))

  // Disabling driver restores honest native codec unavailable error
  drv.set_available(false)
  assert_false(host.is_native_codec_available())
  assert_eq(
    host.edit_image_file("/in/photo.png", "/out/x.png", [], Png),
    Err("native codec unavailable"),
  )
}

///|
test "ImageEditHost::dispatch_op JSON RPC round-trip" {
  let drv = @imageedit.MemoryImageEditDriver::new()
  let src = make_labeled_3x2()
  drv.seed_image("/src.png", src)
  let vframe = match
    @imageedit.RgbaImage::solid(8, 4, b'\x22', b'\x44', b'\x66', b'\xff') {
    Ok(v) => v
    Err(e) => fail(e)
  }
  drv.seed_video_frame("/clip.mp4", vframe)
  let host = @imageedit.ImageEditHost::new(drv)

  let avail = host.dispatch_op("is_native_codec_available", "{}")
  assert_true(avail.contains("\"ok\":true"))
  assert_true(avail.contains("\"available\":true"))

  let edited = host.dispatch_op(
    "edit_image_file", "{\"src_path\":\"/src.png\",\"dst_path\":\"/dst.png\",\"ops\":[{\"op\":\"exif_orient\",\"orientation\":6},{\"op\":\"pixelate\",\"x\":0,\"y\":0,\"w\":2,\"h\":2,\"block_size\":2}],\"format\":\"png\"}",
  )
  assert_true(edited.contains("\"ok\":true"))
  assert_true(edited.contains("\"width\":2"))
  assert_true(edited.contains("\"height\":3"))

  // Guest/core wire aliases: edit_image + video_frame
  let edited_alias = host.dispatch_op(
    "edit_image", "{\"src_path\":\"/src.png\",\"dst_path\":\"/dst2.jpg\",\"ops\":[],\"format\":\"jpeg\",\"quality\":90}",
  )
  assert_true(edited_alias.contains("\"ok\":true"))
  assert_true(edited_alias.contains("\"width\":3"))
  assert_true(edited_alias.contains("\"height\":2"))

  let vthumb = host.dispatch_op(
    "videoFrameThumbnail", "{\"video_path\":\"/clip.mp4\",\"time_sec\":1.25,\"max_size\":4}",
  )
  assert_true(vthumb.contains("\"ok\":true"))
  assert_true(vthumb.contains("\"png_base64\":"))

  let vthumb_alias = host.dispatch_op(
    "video_frame", "{\"video_path\":\"/clip.mp4\",\"time_sec\":0.5,\"max_size\":4}",
  )
  assert_true(vthumb_alias.contains("\"ok\":true"))
  assert_true(vthumb_alias.contains("\"png_base64\":"))

  // Pure in-memory PNG ops via dispatch_op
  let png_b64 = test_b64_encode(@imageedit.encode_rgba_png(src))
  let applied = host.dispatch_op(
    "apply_png_ops",
    "{\"png_base64\":\"\{png_b64}\",\"ops\":[{\"op\":\"rotate90\",\"quarter_turns\":1},{\"op\":\"fill_rect\",\"x\":0,\"y\":0,\"w\":1,\"h\":1,\"r\":255,\"g\":0,\"b\":0,\"a\":255}]}",
  )
  assert_true(applied.contains("\"ok\":true"))
  assert_true(applied.contains("\"width\":2"))
  assert_true(applied.contains("\"height\":3"))

  // Error handling
  assert_true(host.dispatch_op("unknown", "{}").contains("\"ok\":false"))
  assert_true(
    host.dispatch_op("edit_image_file", "bad-json").contains("\"ok\":false"),
  )
}
