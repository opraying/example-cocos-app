///|
/// Pure-MoonBit FIPS 197 AES-128 / AES-256 + NIST SP 800-38D AES-GCM
/// (zero OpenSSL, zero Apple private CCCryptorGCM SPI).

///|
let aes_sbox : Array[Int32] = [
  0x63, 0x7c, 0x77, 0x7b, 0xf2, 0x6b, 0x6f, 0xc5, 0x30, 0x01, 0x67, 0x2b, 0xfe, 0xd7,
  0xab, 0x76, 0xca, 0x82, 0xc9, 0x7d, 0xfa, 0x59, 0x47, 0xf0, 0xad, 0xd4, 0xa2, 0xaf,
  0x9c, 0xa4, 0x72, 0xc0, 0xb7, 0xfd, 0x93, 0x26, 0x36, 0x3f, 0xf7, 0xcc, 0x34, 0xa5,
  0xe5, 0xf1, 0x71, 0xd8, 0x31, 0x15, 0x04, 0xc7, 0x23, 0xc3, 0x18, 0x96, 0x05, 0x9a,
  0x07, 0x12, 0x80, 0xe2, 0xeb, 0x27, 0xb2, 0x75, 0x09, 0x83, 0x2c, 0x1a, 0x1b, 0x6e,
  0x5a, 0xa0, 0x52, 0x3b, 0xd6, 0xb3, 0x29, 0xe3, 0x2f, 0x84, 0x53, 0xd1, 0x00, 0xed,
  0x20, 0xfc, 0xb1, 0x5b, 0x6a, 0xcb, 0xbe, 0x39, 0x4a, 0x4c, 0x58, 0xcf, 0xd0, 0xef,
  0xaa, 0xfb, 0x43, 0x4d, 0x33, 0x85, 0x45, 0xf9, 0x02, 0x7f, 0x50, 0x3c, 0x9f, 0xa8,
  0x51, 0xa3, 0x40, 0x8f, 0x92, 0x9d, 0x38, 0xf5, 0xbc, 0xb6, 0xda, 0x21, 0x10, 0xff,
  0xf3, 0xd2, 0xcd, 0x0c, 0x13, 0xec, 0x5f, 0x97, 0x44, 0x17, 0xc4, 0xa7, 0x7e, 0x3d,
  0x64, 0x5d, 0x19, 0x73, 0x60, 0x81, 0x4f, 0xdc, 0x22, 0x2a, 0x90, 0x88, 0x46, 0xee,
  0xb8, 0x14, 0xde, 0x5e, 0x0b, 0xdb, 0xe0, 0x32, 0x3a, 0x0a, 0x49, 0x06, 0x24, 0x5c,
  0xc2, 0xd3, 0xac, 0x62, 0x91, 0x95, 0xe4, 0x79, 0xe7, 0xc8, 0x37, 0x6d, 0x8d, 0xd5,
  0x4e, 0xa9, 0x6c, 0x56, 0xf4, 0xea, 0x65, 0x7a, 0xae, 0x08, 0xba, 0x78, 0x25, 0x2e,
  0x1c, 0xa6, 0xb4, 0xc6, 0xe8, 0xdd, 0x74, 0x1f, 0x4b, 0xbd, 0x8b, 0x8a, 0x70, 0x3e,
  0xb5, 0x66, 0x48, 0x03, 0xf6, 0x0e, 0x61, 0x35, 0x57, 0xb9, 0x86, 0xc1, 0x1d, 0x9e,
  0xe1, 0xf8, 0x98, 0x11, 0x69, 0xd9, 0x8e, 0x94, 0x9b, 0x1e, 0x87, 0xe9, 0xce, 0x55,
  0x28, 0xdf, 0x8c, 0xa1, 0x89, 0x0d, 0xbf, 0xe6, 0x42, 0x68, 0x41, 0x99, 0x2d, 0x0f,
  0xb0, 0x54, 0xbb, 0x16,
]

///|
let aes_rcon : Array[UInt32] = [
  0x00000000U, 0x01000000U, 0x02000000U, 0x04000000U, 0x08000000U, 0x10000000U, 0x20000000U,
  0x40000000U, 0x80000000U, 0x1b000000U, 0x36000000U,
]

///|
fn sub_word(w : UInt32) -> UInt32 {
  let b0 = aes_sbox[((w >> 24) & 0xffU).reinterpret_as_int()].reinterpret_as_uint()
  let b1 = aes_sbox[((w >> 16) & 0xffU).reinterpret_as_int()].reinterpret_as_uint()
  let b2 = aes_sbox[((w >> 8) & 0xffU).reinterpret_as_int()].reinterpret_as_uint()
  let b3 = aes_sbox[(w & 0xffU).reinterpret_as_int()].reinterpret_as_uint()
  (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

///|
fn rot_word(w : UInt32) -> UInt32 {
  (w << 8) | (w >> 24)
}

///|
fn aes_expand_key(key : Bytes) -> (Int32, Array[UInt32]) raise CryptoError {
  let nk = match key.length() {
    16 => 4
    24 => 6
    32 => 8
    _ => raise CryptoError::InvalidKeyLength
  }
  let nr = nk + 6
  let total_words = 4 * (nr + 1)
  let rk = Array::make(total_words, 0U)
  for i in 0..<nk {
    rk[i] = read_be32(key, i * 4)
  }
  for i in nk..<total_words {
    let mut temp = rk[i - 1]
    if i % nk == 0 {
      temp = sub_word(rot_word(temp)) ^ aes_rcon[i / nk]
    } else if nk > 6 && i % nk == 4 {
      temp = sub_word(temp)
    }
    rk[i] = rk[i - nk] ^ temp
  }
  (nr, rk)
}

///|
fn xtime(x : Int32) -> Int32 {
  let shifted = (x << 1) & 0xff
  if (x & 0x80) != 0 {
    shifted ^ 0x1b
  } else {
    shifted
  }
}

///|
fn aes_encrypt_block(
  nr : Int32,
  rk : Array[UInt32],
  block : Array[Byte],
) -> Array[Byte] {
  let st = Array::make(16, 0)
  for i in 0..<16 {
    st[i] = block[i].to_int()
  }
  for c in 0..<4 {
    let w = rk[c]
    st[c * 4] = st[c * 4] ^ ((w >> 24) & 0xffU).reinterpret_as_int()
    st[c * 4 + 1] = st[c * 4 + 1] ^ ((w >> 16) & 0xffU).reinterpret_as_int()
    st[c * 4 + 2] = st[c * 4 + 2] ^ ((w >> 8) & 0xffU).reinterpret_as_int()
    st[c * 4 + 3] = st[c * 4 + 3] ^ (w & 0xffU).reinterpret_as_int()
  }
  for r in 1..<=nr {
    for i in 0..<16 {
      st[i] = aes_sbox[st[i]]
    }
    let t1 = st[1]
    st[1] = st[5]
    st[5] = st[9]
    st[9] = st[13]
    st[13] = t1

    let t2a = st[2]
    let t2b = st[6]
    st[2] = st[10]
    st[6] = st[14]
    st[10] = t2a
    st[14] = t2b

    let t3 = st[15]
    st[15] = st[11]
    st[11] = st[7]
    st[7] = st[3]
    st[3] = t3

    if r < nr {
      for c in 0..<4 {
        let base = c * 4
        let a0 = st[base]
        let a1 = st[base + 1]
        let a2 = st[base + 2]
        let a3 = st[base + 3]
        let t = a0 ^ a1 ^ a2 ^ a3
        let u = a0
        st[base] = a0 ^ t ^ xtime(a0 ^ a1)
        st[base + 1] = a1 ^ t ^ xtime(a1 ^ a2)
        st[base + 2] = a2 ^ t ^ xtime(a2 ^ a3)
        st[base + 3] = a3 ^ t ^ xtime(a3 ^ u)
      }
    }

    for c in 0..<4 {
      let w = rk[r * 4 + c]
      st[c * 4] = st[c * 4] ^ ((w >> 24) & 0xffU).reinterpret_as_int()
      st[c * 4 + 1] = st[c * 4 + 1] ^ ((w >> 16) & 0xffU).reinterpret_as_int()
      st[c * 4 + 2] = st[c * 4 + 2] ^ ((w >> 8) & 0xffU).reinterpret_as_int()
      st[c * 4 + 3] = st[c * 4 + 3] ^ (w & 0xffU).reinterpret_as_int()
    }
  }
  let out = Array::make(16, b'\x00')
  for i in 0..<16 {
    out[i] = st[i].to_byte()
  }
  out
}

///|
/// GF(2^128) multiplication (NIST SP 800-38D Algorithm 1) with big-endian bits.
fn gf128_mul(x : Array[Byte], y : Array[Byte]) -> Array[Byte] {
  let z = Array::make(16, 0)
  let v = Array::make(16, 0)
  for i in 0..<16 {
    v[i] = y[i].to_int()
  }
  for i in 0..<128 {
    let byte_idx = i / 8
    let mask = 0x80 >> (i % 8)
    if (x[byte_idx].to_int() & mask) != 0 {
      for k in 0..<16 {
        z[k] = z[k] ^ v[k]
      }
    }
    let lsb = v[15] & 1
    let mut carry = 0
    for k in 0..<16 {
      let next_carry = (v[k] & 1) << 7
      v[k] = (v[k] >> 1) | carry
      carry = next_carry
    }
    if lsb != 0 {
      v[0] = v[0] ^ 0xe1
    }
  }
  let out = Array::make(16, b'\x00')
  for i in 0..<16 {
    out[i] = z[i].to_byte()
  }
  out
}

///|
fn ghash_update(
  h : Array[Byte],
  acc : Array[Byte],
  data : Bytes,
  offset : Int32,
  len : Int32,
) -> Array[Byte] {
  let mut y = acc
  let mut pos = 0
  while pos < len {
    let blk = Array::make(16, b'\x00')
    let rem = len - pos
    let take = if rem < 16 { rem } else { 16 }
    for i in 0..<take {
      blk[i] = (y[i].to_int() ^ data[offset + pos + i].to_int()).to_byte()
    }
    for i in take..<16 {
      blk[i] = y[i]
    }
    y = gf128_mul(blk, h)
    pos = pos + 16
  }
  y
}

///|
fn ghash_compute(
  h : Array[Byte],
  aad : Bytes,
  ct : Bytes,
  ct_len : Int32,
) -> Array[Byte] {
  let mut y = Array::make(16, b'\x00')
  y = ghash_update(h, y, aad, 0, aad.length())
  y = ghash_update(h, y, ct, 0, ct_len)
  let len_blk = Array::make(16, b'\x00')
  let aad_bits = aad.length().to_uint64() * 8UL
  let ct_bits = ct_len.to_uint64() * 8UL
  for i in 0..<8 {
    len_blk[i] = ((aad_bits >> (56 - i * 8)) & 0xffUL).to_int().to_byte()
    len_blk[8 + i] = ((ct_bits >> (56 - i * 8)) & 0xffUL).to_int().to_byte()
  }
  for i in 0..<16 {
    len_blk[i] = (y[i].to_int() ^ len_blk[i].to_int()).to_byte()
  }
  gf128_mul(len_blk, h)
}

///|
fn inc32_be(ctr : Array[Byte]) -> Unit {
  let mut c = 1
  let mut i = 15
  while i >= 12 && c != 0 {
    let sum = ctr[i].to_int() + c
    ctr[i] = (sum & 0xff).to_byte()
    c = sum >> 8
    i = i - 1
  }
}

///|
fn gctr_xor(
  nr : Int32,
  rk : Array[UInt32],
  icb : Array[Byte],
  input : Bytes,
  len : Int32,
) -> Array[Byte] {
  let out = Array::make(len, b'\x00')
  let cb = icb.copy()
  let mut pos = 0
  while pos < len {
    let ks = aes_encrypt_block(nr, rk, cb)
    let rem = len - pos
    let take = if rem < 16 { rem } else { 16 }
    for i in 0..<take {
      out[pos + i] = (input[pos + i].to_int() ^ ks[i].to_int()).to_byte()
    }
    inc32_be(cb)
    pos = pos + 16
  }
  out
}

///|
fn validate_gcm_tag_bits(tag_bits : Int32) -> Int32 raise CryptoError {
  match tag_bits {
    32 | 64 | 96 | 104 | 112 | 120 | 128 => tag_bits / 8
    _ =>
      raise CryptoError::OperationError(
        "Unsupported AES-GCM tagLength: \{tag_bits}",
      )
  }
}

///|
fn compute_gcm_j0(h : Array[Byte], iv : Bytes) -> Array[Byte] raise CryptoError {
  if iv.length() == 0 {
    raise CryptoError::InvalidIvLength
  }
  if iv.length() == 12 {
    let j0 = Array::make(16, b'\x00')
    for i in 0..<12 {
      j0[i] = iv[i]
    }
    j0[15] = b'\x01'
    return j0
  }
  let mut y = Array::make(16, b'\x00')
  y = ghash_update(h, y, iv, 0, iv.length())
  let len_blk = Array::make(16, b'\x00')
  let iv_bits = iv.length().to_uint64() * 8UL
  for i in 0..<8 {
    len_blk[8 + i] = ((iv_bits >> (56 - i * 8)) & 0xffUL).to_int().to_byte()
  }
  for i in 0..<16 {
    len_blk[i] = (y[i].to_int() ^ len_blk[i].to_int()).to_byte()
  }
  gf128_mul(len_blk, h)
}

///|
/// NIST SP 800-38D AES-GCM (128/192/256-bit key, arbitrary non-empty IV,
/// configurable `tag_bits`) returning `ciphertext || tag`.
pub fn aes_gcm_encrypt_with_tag(
  key : Bytes,
  iv : Bytes,
  plaintext : Bytes,
  aad : Bytes,
  tag_bits~ : Int32 = 128,
) -> Bytes raise CryptoError {
  let tag_len = validate_gcm_tag_bits(tag_bits)
  let (nr, rk) = aes_expand_key(key)
  let h = aes_encrypt_block(nr, rk, Array::make(16, b'\x00'))
  let j0 = compute_gcm_j0(h, iv)
  let icb = j0.copy()
  inc32_be(icb)
  let ct_arr = gctr_xor(nr, rk, icb, plaintext, plaintext.length())
  let ct = Bytes::from_array(ct_arr[:])
  let s = ghash_compute(h, aad, ct, ct.length())
  let tag_mask = aes_encrypt_block(nr, rk, j0)
  let out = Array::make(ct.length() + tag_len, b'\x00')
  for i in 0..<ct.length() {
    out[i] = ct[i]
  }
  for i in 0..<tag_len {
    out[ct.length() + i] = (s[i].to_int() ^ tag_mask[i].to_int()).to_byte()
  }
  Bytes::from_array(out[:])
}

///|
/// NIST SP 800-38D AES-GCM authenticated decryption with configurable
/// `tag_bits` and non-empty IV.
pub fn aes_gcm_decrypt_with_tag(
  key : Bytes,
  iv : Bytes,
  ciphertext_and_tag : Bytes,
  aad : Bytes,
  tag_bits~ : Int32 = 128,
) -> Bytes raise CryptoError {
  let tag_len = validate_gcm_tag_bits(tag_bits)
  if iv.length() == 0 {
    raise CryptoError::InvalidIvLength
  }
  let (nr, rk) = aes_expand_key(key)
  if ciphertext_and_tag.length() < tag_len {
    raise CryptoError::AuthenticationFailed
  }
  let ct_len = ciphertext_and_tag.length() - tag_len
  let h = aes_encrypt_block(nr, rk, Array::make(16, b'\x00'))
  let j0 = compute_gcm_j0(h, iv)
  let s = ghash_compute(h, aad, ciphertext_and_tag, ct_len)
  let tag_mask = aes_encrypt_block(nr, rk, j0)
  let mut diff = 0
  for i in 0..<tag_len {
    let expected = s[i].to_int() ^ tag_mask[i].to_int()
    diff = diff | (expected ^ ciphertext_and_tag[ct_len + i].to_int())
  }
  if diff != 0 {
    raise CryptoError::AuthenticationFailed
  }
  let icb = j0.copy()
  inc32_be(icb)
  let pt_arr = gctr_xor(nr, rk, icb, ciphertext_and_tag, ct_len)
  Bytes::from_array(pt_arr[:])
}

///|
pub fn aes_gcm_encrypt_pure(
  key : Bytes,
  iv : Bytes,
  plaintext : Bytes,
  aad : Bytes,
) -> Bytes raise CryptoError {
  if key.length() != 16 && key.length() != 32 {
    raise CryptoError::InvalidKeyLength
  }
  if iv.length() != 12 {
    raise CryptoError::InvalidIvLength
  }
  aes_gcm_encrypt_with_tag(key, iv, plaintext, aad, tag_bits=128)
}

///|
pub fn aes_gcm_decrypt_pure(
  key : Bytes,
  iv : Bytes,
  ciphertext_and_tag : Bytes,
  aad : Bytes,
) -> Bytes raise CryptoError {
  if key.length() != 16 && key.length() != 32 {
    raise CryptoError::InvalidKeyLength
  }
  if iv.length() != 12 {
    raise CryptoError::InvalidIvLength
  }
  aes_gcm_decrypt_with_tag(key, iv, ciphertext_and_tag, aad, tag_bits=128)
}

///|
pub(all) struct PureMoonBitCrypto {
  mut rng_counter : UInt64
}

///|
pub fn PureMoonBitCrypto::new() -> PureMoonBitCrypto {
  { rng_counter: 1UL, }
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn digest(_, alg, data) {
  hash_bytes_alg(alg, data)
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn hmac(
  _,
  alg,
  key,
  data,
) {
  hmac_bytes_alg(alg, key, data)
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn aes_gcm_encrypt(
  _,
  key,
  iv,
  plaintext,
  aad,
) {
  aes_gcm_encrypt_pure(key, iv, plaintext, aad)
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn aes_gcm_decrypt(
  _,
  key,
  iv,
  ciphertext_and_tag,
  aad,
) {
  aes_gcm_decrypt_pure(key, iv, ciphertext_and_tag, aad)
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn hkdf(
  _,
  alg,
  ikm,
  salt,
  info,
  length,
) {
  hkdf_bytes_alg(alg, ikm, salt, info, length)
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn pbkdf2(
  _,
  alg,
  password,
  salt,
  iterations,
  key_len,
) {
  pbkdf2_hmac_bytes_alg(alg, password, salt, iterations, key_len)
}

///|
pub impl SubtleCryptoDriver for PureMoonBitCrypto with fn random_bytes(
  self,
  length,
) {
  if length < 0 || length > 65536 {
    raise CryptoError::InvalidParameter("random_bytes length out of range")
  }
  if length == 0 {
    return b""
  }
  let out = Array::make(length, b'\x00')
  let mut filled = 0
  while filled < length {
    self.rng_counter = self.rng_counter + 1UL
    let ctr = self.rng_counter
    let seed = Array::make(8, b'\x00')
    for i in 0..<8 {
      seed[i] = ((ctr >> (56 - i * 8)) & 0xffUL).to_int().to_byte()
    }
    let blk = sha256_bytes(Bytes::from_array(seed[:]))
    let rem = length - filled
    let take = if rem < 32 { rem } else { 32 }
    for i in 0..<take {
      out[filled + i] = blk[i]
    }
    filled = filled + take
  }
  Bytes::from_array(out[:])
}

///|
pub extend PureMoonBitCrypto with SubtleCryptoDriver::{
  digest,
  hmac,
  aes_gcm_encrypt,
  aes_gcm_decrypt,
  hkdf,
  pbkdf2,
  random_bytes,
}
