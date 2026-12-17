///|
/// Pure MoonBit zero-C RFC 2083 PNG encoder & stored-block PNG decoder
/// (`supported_targets = "native+js"`).
///
/// Emits 8-bit RGBA (color type 6) PNG streams using RFC 1950 zlib framing
/// (`CMF=0x78`, `FLG=0x01`), RFC 1951 uncompressed DEFLATE stored blocks
/// (`<= 65535` bytes each), Adler-32 checksum, and per-chunk IEEE CRC-32.

///|
let png_signature : FixedArray[Byte] = [
  b'\x89', b'\x50', b'\x4e', b'\x47', b'\x0d', b'\x0a', b'\x1a', b'\x0a',
]

///|
fn make_crc32_table() -> FixedArray[UInt32] {
  let table = FixedArray::make(256, 0U)
  for n in 0..<256 {
    let mut c = n.reinterpret_as_uint()
    for _ in 0..<8 {
      if (c & 1U) != 0U {
        c = 0xEDB88320U ^ (c >> 1)
      } else {
        c = c >> 1
      }
    }
    table[n] = c
  }
  table
}

///|
let crc32_table : FixedArray[UInt32] = make_crc32_table()

///|
fn crc32_update_bytes(
  crc_init : UInt32,
  data : Bytes,
  start : Int32,
  len : Int32,
) -> UInt32 {
  let mut c = crc_init
  let end = start + len
  for i in start..<end {
    let idx = ((c ^ data[i].to_int().reinterpret_as_uint()) & 0xFFU).reinterpret_as_int()
    c = crc32_table[idx] ^ (c >> 8)
  }
  c
}

///|
fn crc32_update_array(
  crc_init : UInt32,
  data : Array[Byte],
  start : Int32,
  len : Int32,
) -> UInt32 {
  let mut c = crc_init
  let end = start + len
  for i in start..<end {
    let idx = ((c ^ data[i].to_int().reinterpret_as_uint()) & 0xFFU).reinterpret_as_int()
    c = crc32_table[idx] ^ (c >> 8)
  }
  c
}

///|
/// Computes the standard IEEE 802.3 CRC-32 checksum (PNG / gzip polynomial `0xEDB88320`).
pub fn crc32_bytes(data : Bytes) -> UInt32 {
  crc32_update_bytes(0xFFFFFFFFU, data, 0, data.length()) ^ 0xFFFFFFFFU
}

///|
/// Computes the RFC 1950 Adler-32 checksum over `data`.
pub fn adler32_bytes(data : Bytes) -> UInt32 {
  adler32_bytes_slice(data, 0, data.length())
}

///|
fn adler32_bytes_slice(data : Bytes, start : Int32, len : Int32) -> UInt32 {
  let mut s1 = 1U
  let mut s2 = 0U
  let mod_adler = 65521U
  let end = start + len
  let mut i = start
  while i < end {
    // 5552 is the largest chunk size guaranteed not to overflow 32-bit unsigned s2.
    let chunk_end = if i + 5552 < end { i + 5552 } else { end }
    while i < chunk_end {
      s1 = s1 + data[i].to_int().reinterpret_as_uint()
      s2 = s2 + s1
      i += 1
    }
    s1 = s1 % mod_adler
    s2 = s2 % mod_adler
  }
  (s2 << 16) | s1
}

///|
fn adler32_array(data : Array[Byte]) -> UInt32 {
  let mut s1 = 1U
  let mut s2 = 0U
  let mod_adler = 65521U
  let n = data.length()
  let mut i = 0
  while i < n {
    let chunk_end = if i + 5552 < n { i + 5552 } else { n }
    while i < chunk_end {
      s1 = s1 + data[i].to_int().reinterpret_as_uint()
      s2 = s2 + s1
      i += 1
    }
    s1 = s1 % mod_adler
    s2 = s2 % mod_adler
  }
  (s2 << 16) | s1
}

///|
fn push_u32_be(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 24) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((v >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  out.push(((v >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  out.push((v & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn push_u16_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn read_u32_be(data : Bytes, offset : Int32) -> UInt32 {
  let b0 = data[offset].to_int().reinterpret_as_uint()
  let b1 = data[offset + 1].to_int().reinterpret_as_uint()
  let b2 = data[offset + 2].to_int().reinterpret_as_uint()
  let b3 = data[offset + 3].to_int().reinterpret_as_uint()
  (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

///|
fn read_u16_le(data : Array[Byte], offset : Int32) -> Int32 {
  data[offset].to_int() | (data[offset + 1].to_int() << 8)
}

///|
fn push_png_chunk(
  out : Array[Byte],
  c0 : Byte,
  c1 : Byte,
  c2 : Byte,
  c3 : Byte,
  payload : Array[Byte],
) -> Unit {
  push_u32_be(out, payload.length().reinterpret_as_uint())
  let type_start = out.length()
  out.push(c0)
  out.push(c1)
  out.push(c2)
  out.push(c3)
  for b in payload {
    out.push(b)
  }
  let crc = crc32_update_array(
      0xFFFFFFFFU,
      out,
      type_start,
      4 + payload.length(),
    ) ^
    0xFFFFFFFFU
  push_u32_be(out, crc)
}

///|
/// Encodes `img` as a valid RFC 2083 8-bit truecolor+alpha (color type 6) PNG
/// using uncompressed DEFLATE stored blocks (`<= 65535` bytes each) inside a
/// zlib stream (`CMF=0x78, FLG=0x01`) with Adler-32 and per-chunk CRC-32.
pub fn encode_rgba_png(img : RgbaImage) -> Bytes {
  let w = img.width
  let h = img.height
  let row_bytes = w * 4
  let raw_len = h * (1 + row_bytes)

  // Build raw filtered scanlines (filter 0 = None per row).
  let raw : Array[Byte] = Array(capacity=raw_len)
  for y in 0..<h {
    raw.push(b'\x00')
    let src_row = y * row_bytes
    for i in 0..<row_bytes {
      raw.push(img.pixels[src_row + i])
    }
  }

  // Build zlib stream: CMF=0x78, FLG=0x01 + stored DEFLATE blocks + Adler-32.
  let max_block = 65535
  let block_count = if raw_len == 0 {
    1
  } else {
    (raw_len + max_block - 1) / max_block
  }
  let zlib : Array[Byte] = Array(capacity=2 + raw_len + block_count * 5 + 4)
  zlib.push(b'\x78')
  zlib.push(b'\x01')

  let mut pos = 0
  if raw_len == 0 {
    zlib.push(b'\x01')
    push_u16_le(zlib, 0)
    push_u16_le(zlib, 0xFFFF)
  } else {
    while pos < raw_len {
      let rem = raw_len - pos
      let blk_len = if rem > max_block { max_block } else { rem }
      let is_final = pos + blk_len >= raw_len
      zlib.push(if is_final { b'\x01' } else { b'\x00' })
      push_u16_le(zlib, blk_len)
      push_u16_le(zlib, blk_len ^ 0xFFFF)
      for i in 0..<blk_len {
        zlib.push(raw[pos + i])
      }
      pos += blk_len
    }
  }
  push_u32_be(zlib, adler32_array(raw))

  // Build PNG output: signature + IHDR + IDAT + IEND.
  let ihdr : Array[Byte] = Array(capacity=13)
  push_u32_be(ihdr, w.reinterpret_as_uint())
  push_u32_be(ihdr, h.reinterpret_as_uint())
  ihdr.push(b'\x08') // bit depth = 8
  ihdr.push(b'\x06') // color type = 6 (RGBA)
  ihdr.push(b'\x00') // compression = 0 (DEFLATE)
  ihdr.push(b'\x00') // filter = 0 (adaptive)
  ihdr.push(b'\x00') // interlace = 0 (none)

  let out : Array[Byte] = Array(capacity=8 + 25 + 12 + zlib.length() + 12)
  for b in png_signature {
    out.push(b)
  }
  push_png_chunk(out, b'I', b'H', b'D', b'R', ihdr)
  push_png_chunk(out, b'I', b'D', b'A', b'T', zlib)
  push_png_chunk(out, b'I', b'E', b'N', b'D', [])
  Bytes::from_array(out)
}

///|
fn paeth_predictor(a : Int32, b : Int32, c : Int32) -> Int32 {
  let p = a + b - c
  let pa = if p >= a { p - a } else { a - p }
  let pb = if p >= b { p - b } else { b - p }
  let pc = if p >= c { p - c } else { c - p }
  if pa <= pb && pa <= pc {
    a
  } else if pb <= pc {
    b
  } else {
    c
  }
}

///|
/// Decodes an 8-bit RGBA PNG containing uncompressed DEFLATE stored blocks
/// (such as output from `encode_rgba_png`). Validates the PNG signature,
/// per-chunk CRC-32, `IHDR` metadata, zlib header & Adler-32 checksum, stored
/// block framing (`LEN`/`NLEN`), and scanline reconstruction.
pub fn decode_stored_rgba_png(png : Bytes) -> Result[RgbaImage, String] {
  let total = png.length()
  if total < 8 {
    return Err("PNG data too short for signature")
  }
  for i in 0..<8 {
    if png[i] != png_signature[i] {
      return Err("invalid PNG signature")
    }
  }

  let mut pos = 8
  let mut saw_ihdr = false
  let mut saw_iend = false
  let mut width = 0
  let mut height = 0
  let idat : Array[Byte] = []

  while pos < total {
    if pos + 12 > total {
      return Err("truncated PNG chunk header at byte \{pos}")
    }
    let chunk_len_u = read_u32_be(png, pos)
    if chunk_len_u > 0x7FFFFFFFU {
      return Err("PNG chunk length exceeds 31-bit limit")
    }
    let chunk_len = chunk_len_u.reinterpret_as_int()
    let data_start = pos + 8
    let crc_offset = data_start + chunk_len
    if crc_offset + 4 > total {
      return Err("truncated PNG chunk data at byte \{pos}")
    }

    // Verify chunk CRC-32 over chunk type (4 bytes) + chunk data.
    let expected_crc = read_u32_be(png, crc_offset)
    let actual_crc = crc32_update_bytes(
        0xFFFFFFFFU,
        png,
        pos + 4,
        4 + chunk_len,
      ) ^
      0xFFFFFFFFU
    if actual_crc != expected_crc {
      return Err("PNG chunk CRC-32 mismatch at byte \{pos}")
    }

    let t0 = png[pos + 4]
    let t1 = png[pos + 5]
    let t2 = png[pos + 6]
    let t3 = png[pos + 7]

    if t0 == b'I' && t1 == b'H' && t2 == b'D' && t3 == b'R' {
      if saw_ihdr {
        return Err("duplicate IHDR chunk")
      }
      if pos != 8 {
        return Err("IHDR must be the first PNG chunk")
      }
      if chunk_len != 13 {
        return Err("invalid IHDR chunk length: \{chunk_len}")
      }
      let w_u = read_u32_be(png, data_start)
      let h_u = read_u32_be(png, data_start + 4)
      if w_u == 0U || h_u == 0U || w_u > 0x7FFFFFFFU || h_u > 0x7FFFFFFFU {
        return Err("invalid IHDR image dimensions")
      }
      let bit_depth = png[data_start + 8].to_int()
      let color_type = png[data_start + 9].to_int()
      let compression = png[data_start + 10].to_int()
      let filter = png[data_start + 11].to_int()
      let interlace = png[data_start + 12].to_int()
      if bit_depth != 8 || color_type != 6 {
        return Err(
          "unsupported PNG format: expected 8-bit RGBA (color_type=6), got bit_depth=\{bit_depth} color_type=\{color_type}",
        )
      }
      if compression != 0 || filter != 0 || interlace != 0 {
        return Err("unsupported PNG compression, filter, or interlace method")
      }
      width = w_u.reinterpret_as_int()
      height = h_u.reinterpret_as_int()
      saw_ihdr = true
    } else if t0 == b'I' && t1 == b'D' && t2 == b'A' && t3 == b'T' {
      if !saw_ihdr {
        return Err("IDAT encountered before IHDR")
      }
      for i in 0..<chunk_len {
        idat.push(png[data_start + i])
      }
    } else if t0 == b'I' && t1 == b'E' && t2 == b'N' && t3 == b'D' {
      if chunk_len != 0 {
        return Err("IEND chunk must have zero length")
      }
      saw_iend = true
      pos = crc_offset + 4
      break
    } else if !saw_ihdr {
      return Err("IHDR must be the first PNG chunk")
    }
    pos = crc_offset + 4
  }

  if !saw_ihdr {
    return Err("missing IHDR chunk")
  }
  if !saw_iend {
    return Err("missing IEND chunk")
  }
  if idat.length() < 6 {
    return Err("IDAT zlib stream too short")
  }

  // Validate zlib header (RFC 1950).
  let cmf = idat[0].to_int()
  let flg = idat[1].to_int()
  if (cmf & 0x0F) != 8 || cmf >> 4 > 7 {
    return Err("invalid zlib CMF header")
  }
  if (cmf * 256 + flg) % 31 != 0 {
    return Err("invalid zlib header checksum (FCHECK)")
  }
  if (flg & 0x20) != 0 {
    return Err("unsupported zlib preset dictionary (FDICT)")
  }

  // Parse uncompressed DEFLATE stored blocks (RFC 1951 section 3.2.4).
  let raw : Array[Byte] = []
  let mut zpos = 2
  let zlib_data_end = idat.length() - 4
  let mut finished = false
  while !finished {
    if zpos >= zlib_data_end {
      return Err("truncated DEFLATE stream before final block")
    }
    let header = idat[zpos].to_int()
    zpos += 1
    let bfinal = header & 1
    let btype = (header >> 1) & 3
    if btype != 0 {
      return Err(
        "unsupported DEFLATE block type \{btype} (only stored blocks supported)",
      )
    }
    if header >> 3 != 0 {
      return Err("non-zero reserved padding bits in stored DEFLATE header")
    }
    if zpos + 4 > zlib_data_end {
      return Err("truncated DEFLATE stored block length header")
    }
    let blk_len = read_u16_le(idat, zpos)
    let blk_nlen = read_u16_le(idat, zpos + 2)
    zpos += 4
    if (blk_len ^ blk_nlen) != 0xFFFF {
      return Err("DEFLATE stored block LEN/NLEN mismatch")
    }
    if zpos + blk_len > zlib_data_end {
      return Err("truncated DEFLATE stored block payload")
    }
    for i in 0..<blk_len {
      raw.push(idat[zpos + i])
    }
    zpos += blk_len
    if bfinal == 1 {
      finished = true
    }
  }
  if zpos != zlib_data_end {
    return Err("unexpected trailing bytes in zlib stream before Adler-32")
  }

  // Validate Adler-32 checksum.
  let expected_adler = (
      idat[zlib_data_end].to_int().reinterpret_as_uint() << 24
    ) |
    (idat[zlib_data_end + 1].to_int().reinterpret_as_uint() << 16) |
    (idat[zlib_data_end + 2].to_int().reinterpret_as_uint() << 8) |
    idat[zlib_data_end + 3].to_int().reinterpret_as_uint()
  let actual_adler = adler32_array(raw)
  if actual_adler != expected_adler {
    return Err("zlib Adler-32 checksum mismatch")
  }

  // Reconstruct RGBA pixels from filtered scanlines.
  let row_bytes_64 = width.to_int64() * 4L
  let expected_raw_len = height.to_int64() * (1L + row_bytes_64)
  if raw.length().to_int64() != expected_raw_len {
    return Err(
      "decoded scanline byte count mismatch: expected \{expected_raw_len}, got \{raw.length()}",
    )
  }
  let row_bytes = width * 4
  let pixels : Array[Byte] = Array::make(height * row_bytes, b'\x00')
  let bpp = 4
  for y in 0..<height {
    let raw_row = y * (1 + row_bytes)
    let filter_type = raw[raw_row].to_int()
    let dst_row = y * row_bytes
    for x in 0..<row_bytes {
      let cur = raw[raw_row + 1 + x].to_int()
      let left = if x >= bpp { pixels[dst_row + x - bpp].to_int() } else { 0 }
      let up = if y > 0 { pixels[dst_row - row_bytes + x].to_int() } else { 0 }
      let up_left = if y > 0 && x >= bpp {
        pixels[dst_row - row_bytes + x - bpp].to_int()
      } else {
        0
      }
      let recon = match filter_type {
        0 => cur
        1 => (cur + left) & 0xFF
        2 => (cur + up) & 0xFF
        3 => (cur + ((left + up) >> 1)) & 0xFF
        4 => (cur + paeth_predictor(left, up, up_left)) & 0xFF
        other => return Err("invalid PNG scanline filter type: \{other}")
      }
      pixels[dst_row + x] = recon.to_byte()
    }
  }
  RgbaImage::new(width, height, Bytes::from_array(pixels))
}
