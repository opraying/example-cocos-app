///|
/// Pure-MoonBit RFC 8032 Ed25519 signature verification over `sha512_bytes`.
/// Pure integer Curve25519 / Edwards25519 arithmetic (`native+js` compatible),
/// zero C stubs and zero private Apple Security SPI.

///|
/// Extended twisted Edwards coordinates `(X : Y : Z : T)` with
/// `x = X / Z`, `y = Y / Z`, `x * y = T / Z` on `-x^2 + y^2 = 1 + d * x^2 * y^2`.
priv struct EdPoint {
  x : Array[Int64]
  y : Array[Int64]
  z : Array[Int64]
  t : Array[Int64]
}

///|
fn fe_zero() -> Array[Int64] {
  Array::make(16, 0L)
}

///|
fn fe_one() -> Array[Int64] {
  let out = Array::make(16, 0L)
  out[0] = 1L
  out
}

///|
fn fe_d() -> Array[Int64] {
  [
    0x78a3L, 0x1359L, 0x4dcaL, 0x75ebL, 0xd8abL, 0x4141L, 0x0a4dL, 0x0070L, 0xe898L,
    0x7779L, 0x4079L, 0x8cc7L, 0xfe73L, 0x2b6fL, 0x6ceeL, 0x5203L,
  ]
}

///|
fn fe_d2() -> Array[Int64] {
  [
    0xf159L, 0x26b2L, 0x9b94L, 0xebd6L, 0xb156L, 0x8283L, 0x149aL, 0x00e0L, 0xd130L,
    0xeef3L, 0x80f2L, 0x198eL, 0xfce7L, 0x56dfL, 0xd9dcL, 0x2406L,
  ]
}

///|
fn fe_sqrt_m1() -> Array[Int64] {
  [
    0xa0b0L, 0x4a0eL, 0x1b27L, 0xc4eeL, 0xe478L, 0xad2fL, 0x1806L, 0x2f43L, 0xd7a7L,
    0x3dfbL, 0x0099L, 0x2b4dL, 0xdf0bL, 0x4fc1L, 0x2480L, 0x2b83L,
  ]
}

///|
fn base_point() -> EdPoint {
  let x : Array[Int64] = [
    0xd51aL, 0x8f25L, 0x2d60L, 0xc956L, 0xa7b2L, 0x9525L, 0xc760L, 0x692cL, 0xdc5cL,
    0xfdd6L, 0xe231L, 0xc0a4L, 0x53feL, 0xcd6eL, 0x36d3L, 0x2169L,
  ]
  let y : Array[Int64] = [
    0x6658L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
    0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L, 0x6666L,
  ]
  { x, y, z: fe_one(), t: fe_mul(x, y), }
}

///|
fn point_identity() -> EdPoint {
  { x: fe_zero(), y: fe_one(), z: fe_one(), t: fe_zero(), }
}

///|
/// Normalize 16 non-negative Int64 limbs into `[0, 65535]` modulo `2^255 - 19`.
fn fe_carry(t : Array[Int64]) -> Array[Int64] {
  let out = t.copy()
  for _ in 0..<3 {
    let mut carry = 0L
    for i in 0..<16 {
      let v = out[i] + carry
      out[i] = v & 0xffffL
      carry = v >> 16
    }
    out[0] = out[0] + carry * 38L
  }
  out
}

///|
/// Canonical reduction of a normalized field element into `[0, p - 1]`.
fn fe_reduce(a : Array[Int64]) -> Array[Int64] {
  let t = a.copy()
  let top = t[15] >> 15
  t[15] = t[15] & 0x7fffL
  let mut carry = top * 19L
  for i in 0..<16 {
    let v = t[i] + carry
    t[i] = v & 0xffffL
    carry = v >> 16
  }
  let u = t.copy()
  let mut ucarry = 19L
  for i in 0..<16 {
    let v = u[i] + ucarry
    u[i] = v & 0xffffL
    ucarry = v >> 16
  }
  if u[15] >> 15 != 0L {
    u[15] = u[15] & 0x7fffL
    u
  } else {
    t
  }
}

///|
fn fe_add(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let out = Array::make(16, 0L)
  for i in 0..<16 {
    out[i] = a[i] + b[i]
  }
  fe_carry(out)
}

///|
/// Subtract `b` from `a` mod `p`. Adds `4 * p` so every limb stays strictly
/// positive before carry propagation, avoiding negative-shift ambiguity.
fn fe_sub(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let out = Array::make(16, 0L)
  out[0] = a[0] + 130996L - b[0]
  for i in 1..<16 {
    out[i] = a[i] + 131070L - b[i]
  }
  fe_carry(out)
}

///|
fn fe_neg(a : Array[Int64]) -> Array[Int64] {
  fe_sub(fe_zero(), a)
}

///|
fn fe_mul(a : Array[Int64], b : Array[Int64]) -> Array[Int64] {
  let t = Array::make(31, 0L)
  for i in 0..<16 {
    let ai = a[i]
    for j in 0..<16 {
      t[i + j] = t[i + j] + ai * b[j]
    }
  }
  for i in 0..<15 {
    t[i] = t[i] + 38L * t[i + 16]
  }
  let out = Array::make(16, 0L)
  for i in 0..<16 {
    out[i] = t[i]
  }
  fe_carry(out)
}

///|
fn fe_sq(a : Array[Int64]) -> Array[Int64] {
  fe_mul(a, a)
}

///|
fn fe_sq_n(a : Array[Int64], n : Int32) -> Array[Int64] {
  let mut cur = a
  for _ in 0..<n {
    cur = fe_sq(cur)
  }
  cur
}

///|
/// Compute `z^(2^252 - 3) mod p = z^((p - 5) / 8) mod p`.
fn fe_pow22523(z : Array[Int64]) -> Array[Int64] {
  let t0 = fe_sq(z)
  let mut t1 = fe_sq(fe_sq(t0))
  t1 = fe_mul(z, t1)
  let t0b = fe_mul(t0, t1)
  let mut t2 = fe_sq(t0b)
  t1 = fe_mul(t1, t2) // z^(2^5 - 1)
  t2 = fe_sq_n(t1, 5)
  t1 = fe_mul(t2, t1) // z^(2^10 - 1)
  t2 = fe_sq_n(t1, 10)
  t2 = fe_mul(t2, t1) // z^(2^20 - 1)
  let mut t3 = fe_sq_n(t2, 20)
  t2 = fe_mul(t3, t2) // z^(2^40 - 1)
  t2 = fe_sq_n(t2, 10)
  t1 = fe_mul(t2, t1) // z^(2^50 - 1)
  t2 = fe_sq_n(t1, 50)
  t2 = fe_mul(t2, t1) // z^(2^100 - 1)
  t3 = fe_sq_n(t2, 100)
  t2 = fe_mul(t3, t2) // z^(2^200 - 1)
  t2 = fe_sq_n(t2, 50)
  t1 = fe_mul(t2, t1) // z^(2^250 - 1)
  t1 = fe_sq(fe_sq(t1)) // z^(2^252 - 4)
  fe_mul(t1, z)
}

///|
fn fe_is_zero(a : Array[Int64]) -> Bool {
  let r = fe_reduce(a)
  for i in 0..<16 {
    if r[i] != 0L {
      return false
    }
  }
  true
}

///|
fn fe_eq(a : Array[Int64], b : Array[Int64]) -> Bool {
  let ra = fe_reduce(a)
  let rb = fe_reduce(b)
  for i in 0..<16 {
    if ra[i] != rb[i] {
      return false
    }
  }
  true
}

///|
/// Decode a 32-byte RFC 8032 point encoding per §5.1.3, rejecting non-canonical
/// `y >= p`, non-residues, and `x = 0` with sign bit `x_0 = 1`.
fn point_decode(encoded : Bytes, off : Int32) -> EdPoint? {
  let x_0 = (encoded[off + 31].to_int() >> 7) & 1
  let y = Array::make(16, 0L)
  for i in 0..<16 {
    let lo = encoded[off + i * 2].to_int().to_int64()
    let mut hi = encoded[off + i * 2 + 1].to_int().to_int64()
    if i == 15 {
      hi = hi & 0x7fL
    }
    y[i] = lo | (hi << 8)
  }
  // Reject non-canonical y >= 2^255 - 19
  let mut all_ff = true
  for i in 1..<15 {
    if y[i] != 0xffffL {
      all_ff = false
      break
    }
  }
  if y[15] == 0x7fffL && all_ff && y[0] >= 0xffedL {
    return None
  }
  let y2 = fe_sq(y)
  let u = fe_sub(y2, fe_one())
  let v = fe_add(fe_mul(fe_d(), y2), fe_one())
  let v2 = fe_sq(v)
  let v3 = fe_mul(v2, v)
  let v6 = fe_sq(v3)
  let v7 = fe_mul(v6, v)
  let uv7 = fe_mul(u, v7)
  let mut x = fe_mul(fe_mul(u, v3), fe_pow22523(uv7))
  let vx2 = fe_mul(v, fe_sq(x))
  if !fe_eq(vx2, u) {
    if fe_eq(vx2, fe_neg(u)) {
      x = fe_mul(x, fe_sqrt_m1())
    } else {
      return None
    }
  }
  let mut rx = fe_reduce(x)
  let mut is_zero = true
  for i in 0..<16 {
    if rx[i] != 0L {
      is_zero = false
      break
    }
  }
  if is_zero && x_0 == 1 {
    return None
  }
  if (rx[0] & 1L).to_int() != x_0 {
    rx = fe_reduce(fe_neg(rx))
  }
  let t = fe_mul(rx, y)
  Some({ x: rx, y, z: fe_one(), t, })
}

///|
/// Unified complete addition (`add-2008-hwcd-3`) for `a = -1`.
fn point_add(p : EdPoint, q : EdPoint) -> EdPoint {
  let a = fe_mul(fe_sub(p.y, p.x), fe_sub(q.y, q.x))
  let b = fe_mul(fe_add(p.y, p.x), fe_add(q.y, q.x))
  let c = fe_mul(fe_mul(p.t, q.t), fe_d2())
  let dz = fe_mul(p.z, q.z)
  let d = fe_add(dz, dz)
  let e = fe_sub(b, a)
  let f = fe_sub(d, c)
  let g = fe_add(d, c)
  let h = fe_add(b, a)
  { x: fe_mul(e, f), y: fe_mul(g, h), z: fe_mul(f, g), t: fe_mul(e, h), }
}

///|
/// Point doubling (`dbl-2008-hwcd`) for `a = -1`.
fn point_double(p : EdPoint) -> EdPoint {
  let a = fe_sq(p.x)
  let b = fe_sq(p.y)
  let c0 = fe_sq(p.z)
  let c = fe_add(c0, c0)
  let d = fe_neg(a)
  let xy = fe_add(p.x, p.y)
  let e = fe_sub(fe_sub(fe_sq(xy), a), b)
  let g = fe_add(d, b)
  let f = fe_sub(g, c)
  let h = fe_sub(d, b)
  { x: fe_mul(e, f), y: fe_mul(g, h), z: fe_mul(f, g), t: fe_mul(e, h), }
}

///|
fn point_eq(p : EdPoint, q : EdPoint) -> Bool {
  if fe_is_zero(p.z) || fe_is_zero(q.z) {
    return false
  }
  fe_eq(fe_mul(p.x, q.z), fe_mul(q.x, p.z)) &&
  fe_eq(fe_mul(p.y, q.z), fe_mul(q.y, p.z))
}

///|
fn point_mul_limbs(
  p : EdPoint,
  s0 : UInt64,
  s1 : UInt64,
  s2 : UInt64,
  s3 : UInt64,
) -> EdPoint {
  let mut acc = point_identity()
  let mut bit = 255
  while bit >= 0 {
    acc = point_double(acc)
    let limb = match bit >> 6 {
      0 => s0
      1 => s1
      2 => s2
      _ => s3
    }
    if ((limb >> (bit & 63)) & 1UL) != 0UL {
      acc = point_add(acc, p)
    }
    bit = bit - 1
  }
  acc
}

///|
let ed25519_l_bytes : Array[Int32] = [
  0xed, 0xd3, 0xf5, 0x5c, 0x1a, 0x63, 0x12, 0x58, 0xd6, 0x9c, 0xf7, 0xa2, 0xde, 0xf9,
  0xde, 0x14, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
  0x00, 0x00, 0x00, 0x10,
]

///|
/// Return true iff 32-byte little-endian `S` satisfies `0 <= S < L`.
fn sc_is_canonical(sig : Bytes, off : Int32) -> Bool {
  let mut i = 31
  while i >= 0 {
    let sb = sig[off + i].to_int()
    let lb = ed25519_l_bytes[i]
    if sb < lb {
      return true
    }
    if sb > lb {
      return false
    }
    i = i - 1
  }
  false
}

///|
fn read_le64(b : Bytes, off : Int32) -> UInt64 {
  b[off].to_uint64() |
  (b[off + 1].to_uint64() << 8) |
  (b[off + 2].to_uint64() << 16) |
  (b[off + 3].to_uint64() << 24) |
  (b[off + 4].to_uint64() << 32) |
  (b[off + 5].to_uint64() << 40) |
  (b[off + 6].to_uint64() << 48) |
  (b[off + 7].to_uint64() << 56)
}

///|
fn sub_borrow(x : UInt64, y : UInt64, borrow : UInt64) -> (UInt64, UInt64) {
  let d1 = x - y
  let b1 = if x < y { 1UL } else { 0UL }
  let d2 = d1 - borrow
  let b2 = if d1 < borrow { 1UL } else { 0UL }
  (d2, b1 + b2)
}

///|
/// Reduce 64-byte little-endian `SHA-512` scalar digest modulo `L`.
fn sc_reduce_64(h : Bytes) -> (UInt64, UInt64, UInt64, UInt64) {
  let l0 = 0x5812631a5cf5d3edUL
  let l1 = 0x14def9dea2f79cd6UL
  let l2 = 0x0000000000000000UL
  let l3 = 0x1000000000000000UL
  let mut a0 = 0UL
  let mut a1 = 0UL
  let mut a2 = 0UL
  let mut a3 = 0UL
  let mut byte_idx = 63
  while byte_idx >= 0 {
    let byte_val = h[byte_idx].to_int()
    let mut bit_idx = 7
    while bit_idx >= 0 {
      let bit = ((byte_val >> bit_idx) & 1).to_uint64()
      a3 = (a3 << 1) | (a2 >> 63)
      a2 = (a2 << 1) | (a1 >> 63)
      a1 = (a1 << 1) | (a0 >> 63)
      a0 = (a0 << 1) | bit
      let ge = a3 > l3 ||
        (
          a3 == l3 &&
          (a2 > l2 || (a2 == l2 && (a1 > l1 || (a1 == l1 && a0 >= l0))))
        )
      if ge {
        let (d0, b0) = sub_borrow(a0, l0, 0UL)
        let (d1, b1) = sub_borrow(a1, l1, b0)
        let (d2, b2) = sub_borrow(a2, l2, b1)
        let (d3, _) = sub_borrow(a3, l3, b2)
        a0 = d0
        a1 = d1
        a2 = d2
        a3 = d3
      }
      bit_idx = bit_idx - 1
    }
    byte_idx = byte_idx - 1
  }
  (a0, a1, a2, a3)
}

///|
/// Verify an RFC 8032 §5.1.7 pure Ed25519 signature over `message`.
/// Rejects invalid key/signature lengths, non-canonical `S >= L`, non-canonical
/// `y >= p`, invalid curve points, and non-matching `[S]B = R + [k]A`.
pub fn ed25519_verify(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Bool {
  if public_key.length() != 32 || signature.length() != 64 {
    return false
  }
  if !sc_is_canonical(signature, 32) {
    return false
  }
  let r_pt = match point_decode(signature, 0) {
    Some(p) => p
    None => return false
  }
  let a_pt = match point_decode(public_key, 0) {
    Some(p) => p
    None => return false
  }
  let mlen = message.length()
  let hash_in = Array::make(64 + mlen, b'\x00')
  for i in 0..<32 {
    hash_in[i] = signature[i]
    hash_in[32 + i] = public_key[i]
  }
  for i in 0..<mlen {
    hash_in[64 + i] = message[i]
  }
  let h = sha512_bytes(Bytes::from_array(hash_in[:]))
  let (k0, k1, k2, k3) = sc_reduce_64(h)
  let s0 = read_le64(signature, 32)
  let s1 = read_le64(signature, 40)
  let s2 = read_le64(signature, 48)
  let s3 = read_le64(signature, 56)
  let sb = point_mul_limbs(base_point(), s0, s1, s2, s3)
  let ka = point_mul_limbs(a_pt, k0, k1, k2, k3)
  let rhs = point_add(r_pt, ka)
  point_eq(sb, rhs)
}

// ============================================================================
// RFC 8032 Ed25519 Key Derivation, Signing & RFC 8410 PKCS#8 / SPKI Codecs
// ============================================================================

///|
fn ed_p() -> BigInt {
  (1N << 255) - 19N
}

///|
fn ed_l() -> BigInt {
  (1N << 252) + 27742317777372353535851937790883648493N
}

///|
fn ed_mod(x : BigInt, m : BigInt) -> BigInt {
  let r = x % m
  if r < 0N {
    r + m
  } else {
    r
  }
}

///|
fn ed_pow_mod(base : BigInt, exp : BigInt, m : BigInt) -> BigInt {
  let mut result = 1N
  let mut b = ed_mod(base, m)
  let mut e = exp
  while e > 0N {
    if (e & 1N) == 1N {
      result = result * b % m
    }
    b = b * b % m
    e = e >> 1
  }
  result
}

///|
fn ed_inv_mod(x : BigInt, p : BigInt) -> BigInt {
  ed_pow_mod(x, p - 2N, p)
}

///|
fn ed_d_big() -> BigInt {
  let p = ed_p()
  ed_mod(-121665N * ed_inv_mod(121666N, p), p)
}

///|
fn ed_base_point_big() -> (BigInt, BigInt, BigInt, BigInt) {
  let p = ed_p()
  let bx = 15112221349535400772501151409588531511454012693041857206046113283949847762202N
  let by = 46316835694926478169428394003475163141307993866256225615783033603165251855960N
  (bx, by, 1N, bx * by % p)
}

///|
fn ed_point_add_big(
  pt1 : (BigInt, BigInt, BigInt, BigInt),
  pt2 : (BigInt, BigInt, BigInt, BigInt),
) -> (BigInt, BigInt, BigInt, BigInt) {
  let (x1, y1, z1, t1) = pt1
  let (x2, y2, z2, t2) = pt2
  let p = ed_p()
  let d2 = ed_mod(2N * ed_d_big(), p)
  let a = ed_mod((y1 - x1) * (y2 - x2), p)
  let b = ed_mod((y1 + x1) * (y2 + x2), p)
  let c = ed_mod(t1 * d2 * t2, p)
  let d = ed_mod(2N * z1 * z2, p)
  let e = ed_mod(b - a, p)
  let f = ed_mod(d - c, p)
  let g = ed_mod(d + c, p)
  let h = ed_mod(b + a, p)
  (e * f % p, g * h % p, f * g % p, e * h % p)
}

///|
fn ed_scalarmult_big(
  pt : (BigInt, BigInt, BigInt, BigInt),
  scalar : BigInt,
) -> (BigInt, BigInt, BigInt, BigInt) {
  let mut res = (0N, 1N, 1N, 0N)
  let mut cur = pt
  let mut s = scalar
  while s > 0N {
    if (s & 1N) == 1N {
      res = ed_point_add_big(res, cur)
    }
    cur = ed_point_add_big(cur, cur)
    s = s >> 1
  }
  res
}

///|
fn bigint_from_le_bytes(b : Bytes, start : Int32, len : Int32) -> BigInt {
  let mut acc = 0N
  for i = len - 1; i >= 0; i = i - 1 {
    acc = (acc << 8) | BigInt::from_int(b[start + i].to_int())
  }
  acc
}

///|
fn bigint_to_le_32(x : BigInt) -> Bytes {
  let mut v = x
  let out = Array::make(32, b'\x00')
  for i in 0..<32 {
    out[i] = (v & 0xFFN).to_int().to_byte()
    v = v >> 8
  }
  Bytes::from_array(out[:])
}

///|
fn ed_encode_point_big(pt : (BigInt, BigInt, BigInt, BigInt)) -> Bytes {
  let (x, y, z, _t) = pt
  let p = ed_p()
  let zinv = ed_inv_mod(z, p)
  let ax = x * zinv % p
  let ay = y * zinv % p
  let sign_bit = if (ax & 1N) == 1N { 1N } else { 0N }
  bigint_to_le_32(ay | (sign_bit << 255))
}

///|
fn ed_clamp_scalar_from_hash(h : Bytes) -> BigInt {
  let arr = Array::makei(32, fn(i) { h[i] })
  arr[0] = (arr[0].to_int() & 248).to_byte()
  arr[31] = ((arr[31].to_int() & 127) | 64).to_byte()
  bigint_from_le_bytes(Bytes::from_array(arr[:]), 0, 32)
}

///|
/// Derives the 32-byte Ed25519 public key from a 32-byte private seed (RFC 8032).
pub fn ed25519_public_key_from_seed(seed : Bytes) -> Bytes raise CryptoError {
  if seed.length() != 32 {
    raise CryptoError::DataError("Ed25519 seed must be 32 bytes")
  }
  let h = sha512_bytes(seed)
  let s = ed_clamp_scalar_from_hash(h)
  ed_encode_point_big(ed_scalarmult_big(ed_base_point_big(), s))
}

///|
/// Signs `msg` with a 32-byte Ed25519 seed, producing a 64-byte signature (RFC 8032).
pub fn ed25519_sign(seed : Bytes, msg : Bytes) -> Bytes raise CryptoError {
  if seed.length() != 32 {
    raise CryptoError::DataError("Ed25519 seed must be 32 bytes")
  }
  let l = ed_l()
  let h = sha512_bytes(seed)
  let a = ed_clamp_scalar_from_hash(h)
  let pub_bytes = ed_encode_point_big(ed_scalarmult_big(ed_base_point_big(), a))
  let prefix = bytes_slice(h, 32, 64)
  let r_hash = sha512_bytes(bytes_concat(prefix, msg))
  let r = ed_mod(bigint_from_le_bytes(r_hash, 0, 64), l)
  let r_enc = ed_encode_point_big(ed_scalarmult_big(ed_base_point_big(), r))
  let k_hash = sha512_bytes(bytes_concat(bytes_concat(r_enc, pub_bytes), msg))
  let k = ed_mod(bigint_from_le_bytes(k_hash, 0, 64), l)
  let s = ed_mod(r + k * a, l)
  bytes_concat(r_enc, bigint_to_le_32(s))
}

///|
let ed25519_pkcs8_prefix : FixedArray[Byte] = [
  b'\x30', b'\x2e', b'\x02', b'\x01', b'\x00', b'\x30', b'\x05', b'\x06', b'\x03',
  b'\x2b', b'\x65', b'\x70', b'\x04', b'\x22', b'\x04', b'\x20',
]

///|
let ed25519_spki_prefix : FixedArray[Byte] = [
  b'\x30', b'\x2a', b'\x30', b'\x05', b'\x06', b'\x03', b'\x2b', b'\x65', b'\x70',
  b'\x03', b'\x21', b'\x00',
]

///|
pub fn ed25519_wrap_pkcs8(seed : Bytes) -> Bytes raise CryptoError {
  if seed.length() != 32 {
    raise CryptoError::DataError("Ed25519 seed must be 32 bytes")
  }
  let prefix = Bytes::makei(16, fn(i) { ed25519_pkcs8_prefix[i] })
  bytes_concat(prefix, seed)
}

///|
pub fn ed25519_unwrap_pkcs8(der : Bytes) -> Bytes raise CryptoError {
  if der.length() != 48 {
    raise CryptoError::DataError("Invalid RFC 8410 Ed25519 PKCS#8 length")
  }
  for i in 0..<16 {
    if der[i] != ed25519_pkcs8_prefix[i] {
      raise CryptoError::DataError("Invalid RFC 8410 Ed25519 PKCS#8 header")
    }
  }
  bytes_slice(der, 16, 48)
}

///|
pub fn ed25519_wrap_spki(pub_key : Bytes) -> Bytes raise CryptoError {
  if pub_key.length() != 32 {
    raise CryptoError::DataError("Ed25519 public key must be 32 bytes")
  }
  let prefix = Bytes::makei(12, fn(i) { ed25519_spki_prefix[i] })
  bytes_concat(prefix, pub_key)
}

///|
pub fn ed25519_unwrap_spki(der : Bytes) -> Bytes raise CryptoError {
  if der.length() != 44 {
    raise CryptoError::DataError("Invalid RFC 8410 Ed25519 SPKI length")
  }
  for i in 0..<12 {
    if der[i] != ed25519_spki_prefix[i] {
      raise CryptoError::DataError("Invalid RFC 8410 Ed25519 SPKI header")
    }
  }
  bytes_slice(der, 12, 44)
}
