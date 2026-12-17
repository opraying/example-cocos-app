///|
/// Pure-MoonBit ISO/IEC 18004 QR Code encoder (Byte mode, versions 1..=10,
/// ECC levels L/M/Q/H, GF(256) `0x11D` Reed-Solomon with block interleaving,
/// 8-mask penalty evaluation) plus SVG / UTF-8 half-block renderers and a
/// self-check decoder (`native+js`, 0 C stubs).

// ============================================================================
// Types
// ============================================================================

///|
/// QR error-correction level.
#derive(Eq, Debug)
pub(all) enum QrEcc {
  Low
  Medium
  Quartile
  High
}

///|
/// Encoded QR symbol. `modules` is row-major (`y * size + x`); `true` = dark.
#derive(Eq, Debug)
pub(all) struct QrMatrix {
  version : Int32
  size : Int32
  modules : FixedArray[Bool]
}

///|
/// Returns the module at column `x`, row `y`; out-of-range coordinates are light.
pub fn QrMatrix::at(self : QrMatrix, x : Int32, y : Int32) -> Bool {
  if x < 0 || y < 0 || x >= self.size || y >= self.size {
    false
  } else {
    self.modules[y * self.size + x]
  }
}

///|
fn QrEcc::ordinal(self : QrEcc) -> Int32 {
  match self {
    Low => 0
    Medium => 1
    Quartile => 2
    High => 3
  }
}

///|
/// 2-bit ISO 18004 format-information ECC indicator (L=01, M=00, Q=11, H=10).
fn QrEcc::format_bits(self : QrEcc) -> Int32 {
  match self {
    Low => 1
    Medium => 0
    Quartile => 3
    High => 2
  }
}

///|
fn qr_ecc_from_format_bits(bits : Int32) -> QrEcc {
  match bits {
    1 => Low
    0 => Medium
    3 => Quartile
    _ => High
  }
}

///|
/// Human-readable ECC label (`"L"`, `"M"`, `"Q"`, `"H"`).
pub fn QrEcc::label(self : QrEcc) -> String {
  match self {
    Low => "L"
    Medium => "M"
    Quartile => "Q"
    High => "H"
  }
}

// ============================================================================
// Version tables (versions 1..=10)
// ============================================================================

///|
const QR_MAX_VERSION : Int32 = 10

///|
/// Rows of `(ec_per_block, group1_blocks, group1_data, group2_blocks, group2_data)`
/// ordered by version then ECC level `L, M, Q, H`.
let qr_block_table : Array[Int32] = [
  // v1
  7, 1, 19, 0, 0, 10, 1, 16, 0, 0, 13, 1, 13, 0, 0, 17, 1, 9, 0, 0,
  // v2
   10, 1, 34, 0, 0, 16, 1, 28, 0, 0, 22, 1, 22, 0, 0, 28, 1, 16, 0, 0,
  // v3
   15, 1, 55, 0, 0, 26, 1, 44, 0, 0, 18, 2, 17, 0, 0, 22, 2, 13, 0, 0,
  // v4
   20, 1, 80, 0, 0, 18, 2, 32, 0, 0, 26, 2, 24, 0, 0, 16, 4, 9, 0, 0,
  // v5
   26, 1, 108, 0, 0, 24, 2, 43, 0, 0, 18, 2, 15, 2, 16, 22, 2, 11, 2, 12,
  // v6
   18, 2, 68, 0, 0, 16, 4, 27, 0, 0, 24, 4, 19, 0, 0, 28, 4, 15, 0, 0,
  // v7
   20, 2, 78, 0, 0, 18, 4, 31, 0, 0, 18, 2, 14, 4, 15, 26, 4, 13, 1, 14,
  // v8
   24, 2, 97, 0, 0, 22, 2, 38, 2, 39, 22, 4, 18, 2, 19, 26, 4, 14, 2, 15,
  // v9
   30, 2, 116, 0, 0, 22, 3, 36, 2, 37, 20, 4, 16, 4, 17, 24, 4, 12, 4, 13,
  // v10
   18, 2, 68, 2, 69, 26, 4, 43, 1, 44, 24, 6, 19, 2, 20, 28, 6, 15, 2, 16,
]

///|
/// Alignment-pattern centre coordinates per version.
fn qr_alignment_positions(version : Int32) -> Array[Int32] {
  match version {
    1 => []
    2 => [6, 18]
    3 => [6, 22]
    4 => [6, 26]
    5 => [6, 30]
    6 => [6, 34]
    7 => [6, 22, 38]
    8 => [6, 24, 42]
    9 => [6, 26, 46]
    _ => [6, 28, 50]
  }
}

///|
fn qr_table_value(version : Int32, ecc : QrEcc, col : Int32) -> Int32 {
  qr_block_table[((version - 1) * 4 + ecc.ordinal()) * 5 + col]
}

///|
/// Number of data codewords (excluding error correction) for `version` / `ecc`.
fn qr_data_codewords(version : Int32, ecc : QrEcc) -> Int32 {
  qr_table_value(version, ecc, 1) * qr_table_value(version, ecc, 2) +
  qr_table_value(version, ecc, 3) * qr_table_value(version, ecc, 4)
}

///|
fn qr_char_count_bits(version : Int32) -> Int32 {
  if version <= 9 {
    8
  } else {
    16
  }
}

///|
/// Maximum Byte-mode payload size (in UTF-8 bytes) for `ecc` at the largest
/// supported version (10).
pub fn qr_max_payload_bytes(ecc : QrEcc) -> Int32 {
  (
    qr_data_codewords(QR_MAX_VERSION, ecc) * 8 -
    4 -
    qr_char_count_bits(QR_MAX_VERSION)
  ) /
  8
}

// ============================================================================
// GF(256) Reed-Solomon
// ============================================================================

///|
/// Multiplies two GF(2^8) elements modulo the QR polynomial `0x11D`.
fn gf_mul(x : Int32, y : Int32) -> Int32 {
  let mut z = 0
  for i = 7; i >= 0; i = i - 1 {
    z = (z << 1) ^ ((z >> 7) * 0x11D)
    z = z ^ (((y >> i) & 1) * x)
  }
  z & 0xFF
}

///|
fn qr_rs_divisor(degree : Int32) -> Array[Int32] {
  let result : Array[Int32] = Array::make(degree, 0)
  result[degree - 1] = 1
  let mut root = 1
  for _ in 0..<degree {
    for j in 0..<degree {
      result[j] = gf_mul(result[j], root)
      if j + 1 < degree {
        result[j] = result[j] ^ result[j + 1]
      }
    }
    root = gf_mul(root, 2)
  }
  result
}

///|
fn qr_rs_remainder(data : Array[Int32], degree : Int32) -> Array[Int32] {
  let divisor = qr_rs_divisor(degree)
  let result : Array[Int32] = Array::make(degree, 0)
  for b in data {
    let factor = b ^ result[0]
    for i in 0..<(degree - 1) {
      result[i] = result[i + 1]
    }
    result[degree - 1] = 0
    for i in 0..<degree {
      result[i] = result[i] ^ gf_mul(divisor[i], factor)
    }
  }
  result
}

///|
/// Computes `ec_len` Reed-Solomon error-correction codewords (GF(256),
/// primitive polynomial `0x11D`, generator roots `α^0 .. α^(ec_len-1)`) for
/// `data`. Returns an empty buffer when `ec_len <= 0`.
pub fn qr_reed_solomon_ec(data : Bytes, ec_len : Int32) -> Bytes {
  if ec_len <= 0 {
    return b""
  }
  let arr : Array[Int32] = []
  for i in 0..<data.length() {
    arr.push(data[i].to_int())
  }
  let rem = qr_rs_remainder(arr, ec_len)
  Bytes::from_array(Array::makei(ec_len, fn(i) { rem[i].to_byte() }))
}

// ============================================================================
// Format / version information (BCH codes)
// ============================================================================

///|
/// 15-bit format information (BCH(15,5), generator `0x537`, XOR mask `0x5412`)
/// for `ecc` and mask pattern `mask` (`0..=7`).
pub fn qr_format_bits(ecc : QrEcc, mask : Int32) -> Int32 {
  let data = (ecc.format_bits() << 3) | (mask & 7)
  let mut rem = data
  for _ in 0..<10 {
    rem = (rem << 1) ^ ((rem >> 9) * 0x537)
  }
  ((data << 10) | rem) ^ 0x5412
}

///|
/// 18-bit version information (BCH(18,6), generator `0x1F25`) for versions >= 7.
/// Returns `0` for versions below 7.
pub fn qr_version_bits(version : Int32) -> Int32 {
  if version < 7 {
    return 0
  }
  let mut rem = version
  for _ in 0..<12 {
    rem = (rem << 1) ^ ((rem >> 11) * 0x1F25)
  }
  (version << 12) | rem
}

///|
fn bit_at(v : Int32, i : Int32) -> Bool {
  ((v >> i) & 1) != 0
}

// ============================================================================
// Matrix construction
// ============================================================================

///|
priv struct QrCanvas {
  size : Int32
  modules : FixedArray[Bool]
  is_func : FixedArray[Bool]
}

///|
fn QrCanvas::set_func(
  self : QrCanvas,
  x : Int32,
  y : Int32,
  dark : Bool,
) -> Unit {
  if x >= 0 && y >= 0 && x < self.size && y < self.size {
    self.modules[y * self.size + x] = dark
    self.is_func[y * self.size + x] = true
  }
}

///|
fn QrCanvas::draw_finder(self : QrCanvas, cx : Int32, cy : Int32) -> Unit {
  for dy = -4; dy <= 4; dy = dy + 1 {
    for dx = -4; dx <= 4; dx = dx + 1 {
      let dist = qr_max(dx.abs(), dy.abs())
      self.set_func(cx + dx, cy + dy, dist != 2 && dist != 4)
    }
  }
}

///|
fn qr_max(a : Int32, b : Int32) -> Int32 {
  if a > b {
    a
  } else {
    b
  }
}

///|
fn QrCanvas::draw_alignment(self : QrCanvas, cx : Int32, cy : Int32) -> Unit {
  for dy = -2; dy <= 2; dy = dy + 1 {
    for dx = -2; dx <= 2; dx = dx + 1 {
      self.set_func(cx + dx, cy + dy, qr_max(dx.abs(), dy.abs()) != 1)
    }
  }
}

///|
fn QrCanvas::draw_format(self : QrCanvas, ecc : QrEcc, mask : Int32) -> Unit {
  let bits = qr_format_bits(ecc, mask)
  let size = self.size
  // First copy around the top-left finder.
  for i in 0..<6 {
    self.set_func(8, i, bit_at(bits, i))
  }
  self.set_func(8, 7, bit_at(bits, 6))
  self.set_func(8, 8, bit_at(bits, 7))
  self.set_func(7, 8, bit_at(bits, 8))
  for i in 9..<15 {
    self.set_func(14 - i, 8, bit_at(bits, i))
  }
  // Second copy split between the top-right and bottom-left finders.
  for i in 0..<8 {
    self.set_func(size - 1 - i, 8, bit_at(bits, i))
  }
  for i in 8..<15 {
    self.set_func(8, size - 15 + i, bit_at(bits, i))
  }
  // Always-dark module at (8, 4 * version + 9).
  self.set_func(8, size - 8, true)
}

///|
fn QrCanvas::draw_version(self : QrCanvas, version : Int32) -> Unit {
  if version < 7 {
    return
  }
  let bits = qr_version_bits(version)
  for i in 0..<18 {
    let dark = bit_at(bits, i)
    let a = self.size - 11 + i % 3
    let b = i / 3
    self.set_func(a, b, dark)
    self.set_func(b, a, dark)
  }
}

///|
/// Builds a canvas holding every function pattern (finders, separators, timing,
/// alignment, version info, reserved format area, dark module) for `version`.
fn qr_function_canvas(version : Int32, ecc : QrEcc) -> QrCanvas {
  let size = version * 4 + 17
  let canvas : QrCanvas = {
    size,
    modules: FixedArray::make(size * size, false),
    is_func: FixedArray::make(size * size, false),
  }
  for i in 0..<size {
    canvas.set_func(6, i, i % 2 == 0)
    canvas.set_func(i, 6, i % 2 == 0)
  }
  canvas.draw_finder(3, 3)
  canvas.draw_finder(size - 4, 3)
  canvas.draw_finder(3, size - 4)
  let pos = qr_alignment_positions(version)
  let n = pos.length()
  for i in 0..<n {
    for j in 0..<n {
      let skip = (i == 0 && j == 0) ||
        (i == 0 && j == n - 1) ||
        (i == n - 1 && j == 0)
      if !skip {
        canvas.draw_alignment(pos[i], pos[j])
      }
    }
  }
  canvas.draw_format(ecc, 0)
  canvas.draw_version(version)
  canvas
}

///|
/// Visits data-module coordinates in ISO 18004 zig-zag placement order.
fn qr_visit_data_modules(
  canvas : QrCanvas,
  visit : (Int32, Int32) -> Unit,
) -> Unit {
  let size = canvas.size
  let mut right = size - 1
  while right >= 1 {
    if right == 6 {
      right = 5
    }
    for vert in 0..<size {
      for j in 0..<2 {
        let x = right - j
        let upward = ((right + 1) & 2) == 0
        let y = if upward { size - 1 - vert } else { vert }
        if !canvas.is_func[y * size + x] {
          visit(x, y)
        }
      }
    }
    right = right - 2
  }
}

///|
fn qr_mask_bit(mask : Int32, x : Int32, y : Int32) -> Bool {
  match mask {
    0 => (x + y) % 2 == 0
    1 => y % 2 == 0
    2 => x % 3 == 0
    3 => (x + y) % 3 == 0
    4 => (x / 3 + y / 2) % 2 == 0
    5 => x * y % 2 + x * y % 3 == 0
    6 => (x * y % 2 + x * y % 3) % 2 == 0
    _ => ((x + y) % 2 + x * y % 3) % 2 == 0
  }
}

///|
fn qr_apply_mask(canvas : QrCanvas, mask : Int32) -> Unit {
  let size = canvas.size
  for y in 0..<size {
    for x in 0..<size {
      if !canvas.is_func[y * size + x] && qr_mask_bit(mask, x, y) {
        canvas.modules[y * size + x] = !canvas.modules[y * size + x]
      }
    }
  }
}

///|
fn qr_module(
  m : FixedArray[Bool],
  size : Int32,
  vertical : Bool,
  a : Int32,
  b : Int32,
) -> Bool {
  if vertical {
    m[b * size + a]
  } else {
    m[a * size + b]
  }
}

///|
let qr_finder_like_a : Array[Bool] = [
  true, false, true, true, true, false, true, false, false, false, false,
]

///|
let qr_finder_like_b : Array[Bool] = [
  false, false, false, false, true, false, true, true, true, false, true,
]

///|
fn qr_window_matches(
  m : FixedArray[Bool],
  size : Int32,
  vertical : Bool,
  a : Int32,
  start : Int32,
  pat : Array[Bool],
) -> Bool {
  for k in 0..<11 {
    if qr_module(m, size, vertical, a, start + k) != pat[k] {
      return false
    }
  }
  true
}

///|
/// ISO 18004 mask penalty score (rules N1..N4).
fn qr_penalty(m : FixedArray[Bool], size : Int32) -> Int32 {
  let mut result = 0
  for dir in 0..<2 {
    let vertical = dir == 1
    for a in 0..<size {
      // N1: runs of >= 5 same-colour modules.
      let mut run = 1
      for b in 1..<size {
        if qr_module(m, size, vertical, a, b) ==
          qr_module(m, size, vertical, a, b - 1) {
          run += 1
        } else {
          if run >= 5 {
            result += run - 2
          }
          run = 1
        }
      }
      if run >= 5 {
        result += run - 2
      }
      // N3: finder-like 1:1:3:1:1 patterns with 4-module light border.
      for start in 0..<=(size - 11) {
        if qr_window_matches(m, size, vertical, a, start, qr_finder_like_a) {
          result += 40
        }
        if qr_window_matches(m, size, vertical, a, start, qr_finder_like_b) {
          result += 40
        }
      }
    }
  }
  // N2: 2x2 same-colour blocks.
  for y in 0..<(size - 1) {
    for x in 0..<(size - 1) {
      let c = m[y * size + x]
      if c == m[y * size + x + 1] &&
        c == m[(y + 1) * size + x] &&
        c == m[(y + 1) * size + x + 1] {
        result += 3
      }
    }
  }
  // N4: dark-module proportion deviation from 50%.
  let mut dark = 0
  for i in 0..<(size * size) {
    if m[i] {
      dark += 1
    }
  }
  let total = size * size
  let k = ((dark * 20 - total * 10).abs() + total - 1) / total - 1
  result += k * 10
  result
}

// ============================================================================
// Data encoding
// ============================================================================

///|
fn qr_utf8_encode(text : String) -> Array[Int32] {
  let out : Array[Int32] = []
  for ch in text {
    let raw = ch.to_int()
    let c = if raw >= 0xD800 && raw <= 0xDFFF { 0xFFFD } else { raw }
    if c < 0x80 {
      out.push(c)
    } else if c < 0x800 {
      out.push(0xC0 | (c >> 6))
      out.push(0x80 | (c & 0x3F))
    } else if c < 0x10000 {
      out.push(0xE0 | (c >> 12))
      out.push(0x80 | ((c >> 6) & 0x3F))
      out.push(0x80 | (c & 0x3F))
    } else {
      out.push(0xF0 | (c >> 18))
      out.push(0x80 | ((c >> 12) & 0x3F))
      out.push(0x80 | ((c >> 6) & 0x3F))
      out.push(0x80 | (c & 0x3F))
    }
  }
  out
}

///|
fn qr_utf8_decode(bytes : Array[Int32]) -> Result[String, String] {
  let sb = StringBuilder()
  let n = bytes.length()
  let mut i = 0
  while i < n {
    let b0 = bytes[i]
    let mut cp = 0
    let mut extra = 0
    if b0 < 0x80 {
      cp = b0
    } else if b0 >= 0xC2 && b0 < 0xE0 {
      cp = b0 & 0x1F
      extra = 1
    } else if b0 >= 0xE0 && b0 < 0xF0 {
      cp = b0 & 0x0F
      extra = 2
    } else if b0 >= 0xF0 && b0 < 0xF5 {
      cp = b0 & 0x07
      extra = 3
    } else {
      return Err("invalid UTF-8 lead byte at \{i}")
    }
    if extra > 0 && i + extra >= n {
      return Err("truncated UTF-8 sequence at \{i}")
    }
    for k in 1..<=extra {
      let bk = bytes[i + k]
      if (bk & 0xC0) != 0x80 {
        return Err("invalid UTF-8 continuation byte at \{i + k}")
      }
      cp = (cp << 6) | (bk & 0x3F)
    }
    if cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) {
      return Err("invalid UTF-8 code point at \{i}")
    }
    sb.write_char(Int32::unsafe_to_char(cp))
    i += 1 + extra
  }
  Ok(sb.to_string())
}

///|
fn qr_append_bits(bits : Array[Bool], value : Int32, count : Int32) -> Unit {
  for i = count - 1; i >= 0; i = i - 1 {
    bits.push(((value >> i) & 1) != 0)
  }
}

///|
/// Builds the padded data-codeword sequence for a Byte-mode payload.
fn qr_build_data_codewords(
  payload : Array[Int32],
  version : Int32,
  capacity_cw : Int32,
) -> Array[Int32] {
  let bits : Array[Bool] = []
  qr_append_bits(bits, 0b0100, 4)
  qr_append_bits(bits, payload.length(), qr_char_count_bits(version))
  for b in payload {
    qr_append_bits(bits, b, 8)
  }
  let cap_bits = capacity_cw * 8
  let term = qr_min(4, cap_bits - bits.length())
  qr_append_bits(bits, 0, term)
  while bits.length() % 8 != 0 {
    bits.push(false)
  }
  let cws : Array[Int32] = []
  for i = 0; i < bits.length(); i = i + 8 {
    let mut v = 0
    for k in 0..<8 {
      v = (v << 1) | (if bits[i + k] { 1 } else { 0 })
    }
    cws.push(v)
  }
  let mut pad = 0xEC
  while cws.length() < capacity_cw {
    cws.push(pad)
    pad = if pad == 0xEC { 0x11 } else { 0xEC }
  }
  cws
}

///|
fn qr_min(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// Block data lengths for `version` / `ecc` in block order.
fn qr_block_lengths(version : Int32, ecc : QrEcc) -> Array[Int32] {
  let out : Array[Int32] = []
  for _ in 0..<qr_table_value(version, ecc, 1) {
    out.push(qr_table_value(version, ecc, 2))
  }
  for _ in 0..<qr_table_value(version, ecc, 3) {
    out.push(qr_table_value(version, ecc, 4))
  }
  out
}

///|
/// Splits data codewords into blocks, appends Reed-Solomon ECC to each, and
/// interleaves data then ECC codewords per ISO 18004 section 7.6.
fn qr_interleave(
  data : Array[Int32],
  version : Int32,
  ecc : QrEcc,
) -> Array[Int32] {
  let lens = qr_block_lengths(version, ecc)
  let ec_len = qr_table_value(version, ecc, 0)
  let data_blocks : Array[Array[Int32]] = []
  let ec_blocks : Array[Array[Int32]] = []
  let mut offset = 0
  let mut max_len = 0
  for len in lens {
    let blk : Array[Int32] = []
    for i in 0..<len {
      blk.push(data[offset + i])
    }
    offset += len
    data_blocks.push(blk)
    ec_blocks.push(qr_rs_remainder(blk, ec_len))
    max_len = qr_max(max_len, len)
  }
  let out : Array[Int32] = []
  for i in 0..<max_len {
    for blk in data_blocks {
      if i < blk.length() {
        out.push(blk[i])
      }
    }
  }
  for i in 0..<ec_len {
    for blk in ec_blocks {
      out.push(blk[i])
    }
  }
  out
}

// ============================================================================
// Public encoder
// ============================================================================

///|
/// Encodes `text` (as UTF-8 bytes, Byte mode) into the smallest QR version in
/// `1..=10` that fits at error-correction level `ecc`, choosing the mask
/// pattern with the lowest ISO 18004 penalty score.
///
/// Returns `Err` when the payload exceeds `qr_max_payload_bytes(ecc)`.
pub fn encode_qr_matrix(
  text : String,
  ecc~ : QrEcc = Medium,
) -> Result[QrMatrix, String] {
  let payload = qr_utf8_encode(text)
  let mut version = 0
  for v in 1..<=QR_MAX_VERSION {
    if version == 0 {
      let needed = 4 + qr_char_count_bits(v) + payload.length() * 8
      if needed <= qr_data_codewords(v, ecc) * 8 {
        version = v
      }
    }
  }
  if version == 0 {
    return Err(
      "payload of \{payload.length()} bytes exceeds QR capacity of \{qr_max_payload_bytes(ecc)} bytes at ECC \{ecc.label()} (max version \{QR_MAX_VERSION})",
    )
  }
  let data = qr_build_data_codewords(
    payload,
    version,
    qr_data_codewords(version, ecc),
  )
  let all = qr_interleave(data, version, ecc)
  let base = qr_function_canvas(version, ecc)
  let size = base.size
  // Place codeword bits (remainder bits stay light).
  let mut bit_index = 0
  let total_bits = all.length() * 8
  qr_visit_data_modules(base, fn(x, y) {
    if bit_index < total_bits {
      let cw = all[bit_index / 8]
      base.modules[y * size + x] = ((cw >> (7 - bit_index % 8)) & 1) != 0
      bit_index += 1
    }
  })
  let mut best : FixedArray[Bool] = FixedArray::make(0, false)
  let mut best_penalty = 0x7FFFFFFF
  for mask in 0..<8 {
    let trial : QrCanvas = {
      size,
      modules: FixedArray::makei(size * size, fn(i) { base.modules[i] }),
      is_func: base.is_func,
    }
    qr_apply_mask(trial, mask)
    trial.draw_format(ecc, mask)
    let p = qr_penalty(trial.modules, size)
    if p < best_penalty {
      best_penalty = p
      best = trial.modules
    }
  }
  Ok({ version, size, modules: best, })
}

// ============================================================================
// Self-check decoder
// ============================================================================

///|
fn popcount15(v : Int32) -> Int32 {
  let mut c = 0
  for i in 0..<15 {
    if bit_at(v, i) {
      c += 1
    }
  }
  c
}

///|
/// Reads the 15 format-information bits from the top-left copy.
fn qr_read_format_bits(m : QrMatrix) -> Int32 {
  let mut bits = 0
  let set = fn(i : Int32, dark : Bool) { if dark { bits = bits | (1 << i) } }
  for i in 0..<6 {
    set(i, m.at(8, i))
  }
  set(6, m.at(8, 7))
  set(7, m.at(8, 8))
  set(8, m.at(7, 8))
  for i in 9..<15 {
    set(i, m.at(14 - i, 8))
  }
  bits
}

///|
/// Decodes the format-information area, correcting up to 3 bit errors, and
/// returns the symbol's `(ecc, mask)`; `None` when no valid codeword is close.
pub fn QrMatrix::detect_ecc_and_mask(self : QrMatrix) -> (QrEcc, Int32)? {
  let read = qr_read_format_bits(self)
  let mut best : (QrEcc, Int32)? = None
  let mut best_dist = 4
  for eb in 0..<4 {
    for mask in 0..<8 {
      let ecc = qr_ecc_from_format_bits(eb)
      let dist = popcount15(read ^ qr_format_bits(ecc, mask))
      if dist < best_dist {
        best_dist = dist
        best = Some((ecc, mask))
      }
    }
  }
  best
}

///|
/// Decodes a Byte-mode QR matrix produced by `encode_qr_matrix`: reads format
/// info, unmasks, de-interleaves, verifies every Reed-Solomon block, and
/// returns the UTF-8 payload. Intended as a self-check for tests and tooling.
pub fn decode_qr_matrix(m : QrMatrix) -> Result[String, String] {
  let version = (m.size - 17) / 4
  if version < 1 ||
    version > QR_MAX_VERSION ||
    version * 4 + 17 != m.size ||
    m.version != version ||
    m.modules.length() != m.size * m.size {
    return Err("unsupported QR matrix geometry")
  }
  let (ecc, mask) = match m.detect_ecc_and_mask() {
    Some(p) => p
    None => return Err("unreadable format information")
  }
  let canvas = qr_function_canvas(version, ecc)
  let size = m.size
  let total_cw = qr_data_codewords(version, ecc)
  let lens = qr_block_lengths(version, ecc)
  let ec_len = qr_table_value(version, ecc, 0)
  let all_cw = total_cw + ec_len * lens.length()
  let cws : Array[Int32] = Array::make(all_cw, 0)
  let mut bit_index = 0
  qr_visit_data_modules(canvas, fn(x, y) {
    if bit_index < all_cw * 8 {
      let dark = m.modules[y * size + x] != qr_mask_bit(mask, x, y)
      if dark {
        let k = bit_index / 8
        cws[k] = cws[k] | (1 << (7 - bit_index % 8))
      }
      bit_index += 1
    }
  })
  // De-interleave.
  let data_blocks : Array[Array[Int32]] = []
  let ec_blocks : Array[Array[Int32]] = []
  let mut max_len = 0
  for len in lens {
    data_blocks.push([])
    ec_blocks.push([])
    max_len = qr_max(max_len, len)
  }
  let mut idx = 0
  for i in 0..<max_len {
    for b in 0..<lens.length() {
      if i < lens[b] {
        data_blocks[b].push(cws[idx])
        idx += 1
      }
    }
  }
  for _ in 0..<ec_len {
    for b in 0..<lens.length() {
      ec_blocks[b].push(cws[idx])
      idx += 1
    }
  }
  let data : Array[Int32] = []
  for b in 0..<lens.length() {
    if qr_rs_remainder(data_blocks[b], ec_len) != ec_blocks[b] {
      return Err("Reed-Solomon check failed in block \{b}")
    }
    for v in data_blocks[b] {
      data.push(v)
    }
  }
  // Parse the Byte-mode bit stream.
  let bits : Array[Bool] = []
  for v in data {
    for k in 0..<8 {
      bits.push(((v >> (7 - k)) & 1) != 0)
    }
  }
  let mut pos = 0
  let read = fn(n : Int32) -> Int32 {
    let mut v = 0
    for _ in 0..<n {
      v = (v << 1) | (if pos < bits.length() && bits[pos] { 1 } else { 0 })
      pos += 1
    }
    v
  }
  let mode = read(4)
  if mode != 0b0100 {
    return Err("unsupported QR mode indicator \{mode}")
  }
  let count = read(qr_char_count_bits(version))
  if pos + count * 8 > bits.length() {
    return Err("QR character count exceeds data capacity")
  }
  let payload : Array[Int32] = []
  for _ in 0..<count {
    payload.push(read(8))
  }
  qr_utf8_decode(payload)
}

// ============================================================================
// Renderers
// ============================================================================

///|
fn xml_escape_attr(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      '\'' => sb.write_string("&apos;")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Renders `matrix` as a standalone crisp-edged SVG string. Dark modules are
/// emitted as horizontal-run subpaths of a single `<path>`; `dark` / `light`
/// are XML-escaped fill colours. Negative `quiet_zone` is treated as `0`.
pub fn render_qr_svg(
  matrix : QrMatrix,
  quiet_zone~ : Int32 = 4,
  dark~ : String = "#000000",
  light~ : String = "#ffffff",
) -> String {
  let q = if quiet_zone < 0 { 0 } else { quiet_zone }
  let dim = matrix.size + 2 * q
  let sb = StringBuilder()
  sb.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{dim} \{dim}\" shape-rendering=\"crispEdges\">",
  )
  sb.write_string(
    "<rect width=\"\{dim}\" height=\"\{dim}\" fill=\"\{xml_escape_attr(light)}\"/>",
  )
  sb.write_string("<path fill=\"\{xml_escape_attr(dark)}\" d=\"")
  for y in 0..<matrix.size {
    let mut x = 0
    while x < matrix.size {
      if matrix.at(x, y) {
        let start = x
        while x < matrix.size && matrix.at(x, y) {
          x += 1
        }
        let run = x - start
        sb.write_string("M\{start + q},\{y + q}h\{run}v1h-\{run}z")
      } else {
        x += 1
      }
    }
  }
  sb.write_string("\"/></svg>")
  sb.to_string()
}

///|
/// Renders `matrix` for terminals using Unicode half blocks (`█`, `▀`, `▄`,
/// space): each output line packs two module rows. Every line ends with `\n`.
/// Negative `quiet_zone` is treated as `0`.
pub fn render_qr_utf8_halfblocks(
  matrix : QrMatrix,
  quiet_zone~ : Int32 = 2,
) -> String {
  let q = if quiet_zone < 0 { 0 } else { quiet_zone }
  let dim = matrix.size + 2 * q
  let sb = StringBuilder()
  for y = 0; y < dim; y = y + 2 {
    for x in 0..<dim {
      let top = matrix.at(x - q, y - q)
      let bottom = matrix.at(x - q, y + 1 - q)
      let s = match (top, bottom) {
        (true, true) => "█"
        (true, false) => "▀"
        (false, true) => "▄"
        (false, false) => " "
      }
      sb.write_string(s)
    }
    sb.write_char('\n')
  }
  sb.to_string()
}
