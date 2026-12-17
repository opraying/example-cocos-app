///|
/// Pure-MoonBit FIPS 180-4 SHA-1 / SHA-256 / SHA-384 / SHA-512,
/// RFC 2104 HMAC, RFC 5869 HKDF, and RFC 8018 PBKDF2-HMAC.
/// Zero OpenSSL, zero C stubs.

///|
fn rotr32(x : UInt32, n : Int32) -> UInt32 {
  (x >> n) | (x << (32 - n))
}

///|
fn rotl32(x : UInt32, n : Int32) -> UInt32 {
  (x << n) | (x >> (32 - n))
}

///|
fn rotr64(x : UInt64, n : Int32) -> UInt64 {
  (x >> n) | (x << (64 - n))
}

///|
fn read_be32(b : Bytes, off : Int32) -> UInt32 {
  (b[off].to_uint() << 24) |
  (b[off + 1].to_uint() << 16) |
  (b[off + 2].to_uint() << 8) |
  b[off + 3].to_uint()
}

///|
fn read_arr_be32(b : Array[Byte], off : Int32) -> UInt32 {
  (b[off].to_uint() << 24) |
  (b[off + 1].to_uint() << 16) |
  (b[off + 2].to_uint() << 8) |
  b[off + 3].to_uint()
}

///|
fn write_be32(out : Array[Byte], off : Int32, v : UInt32) -> Unit {
  out[off] = ((v >> 24) & 0xffU).reinterpret_as_int().to_byte()
  out[off + 1] = ((v >> 16) & 0xffU).reinterpret_as_int().to_byte()
  out[off + 2] = ((v >> 8) & 0xffU).reinterpret_as_int().to_byte()
  out[off + 3] = (v & 0xffU).reinterpret_as_int().to_byte()
}

///|
fn read_be64(b : Bytes, off : Int32) -> UInt64 {
  (b[off].to_uint64() << 56) |
  (b[off + 1].to_uint64() << 48) |
  (b[off + 2].to_uint64() << 40) |
  (b[off + 3].to_uint64() << 32) |
  (b[off + 4].to_uint64() << 24) |
  (b[off + 5].to_uint64() << 16) |
  (b[off + 6].to_uint64() << 8) |
  b[off + 7].to_uint64()
}

///|
fn read_arr_be64(b : Array[Byte], off : Int32) -> UInt64 {
  (b[off].to_uint64() << 56) |
  (b[off + 1].to_uint64() << 48) |
  (b[off + 2].to_uint64() << 40) |
  (b[off + 3].to_uint64() << 32) |
  (b[off + 4].to_uint64() << 24) |
  (b[off + 5].to_uint64() << 16) |
  (b[off + 6].to_uint64() << 8) |
  b[off + 7].to_uint64()
}

///|
fn write_be64(out : Array[Byte], off : Int32, v : UInt64) -> Unit {
  for i in 0..<8 {
    let shift = 56 - i * 8
    out[off + i] = ((v >> shift) & 0xffUL).to_int().to_byte()
  }
}

///|
let sha256_k : Array[UInt32] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U, 0x923f82a4U,
  0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U, 0x72be5d74U, 0x80deb1feU,
  0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU,
  0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU, 0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU,
  0x53380d13U, 0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U, 0x19a4c116U,
  0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U, 0x90befffaU, 0xa4506cebU, 0xbef9a3f7U,
  0xc67178f2U,
]

///|
let sha512_k : Array[UInt64] = [
  0x428a2f98d728ae22UL, 0x7137449123ef65cdUL, 0xb5c0fbcfec4d3b2fUL, 0xe9b5dba58189dbbcUL,
  0x3956c25bf348b538UL, 0x59f111f1b605d019UL, 0x923f82a4af194f9bUL, 0xab1c5ed5da6d8118UL,
  0xd807aa98a3030242UL, 0x12835b0145706fbeUL, 0x243185be4ee4b28cUL, 0x550c7dc3d5ffb4e2UL,
  0x72be5d74f27b896fUL, 0x80deb1fe3b1696b1UL, 0x9bdc06a725c71235UL, 0xc19bf174cf692694UL,
  0xe49b69c19ef14ad2UL, 0xefbe4786384f25e3UL, 0x0fc19dc68b8cd5b5UL, 0x240ca1cc77ac9c65UL,
  0x2de92c6f592b0275UL, 0x4a7484aa6ea6e483UL, 0x5cb0a9dcbd41fbd4UL, 0x76f988da831153b5UL,
  0x983e5152ee66dfabUL, 0xa831c66d2db43210UL, 0xb00327c898fb213fUL, 0xbf597fc7beef0ee4UL,
  0xc6e00bf33da88fc2UL, 0xd5a79147930aa725UL, 0x06ca6351e003826fUL, 0x142929670a0e6e70UL,
  0x27b70a8546d22ffcUL, 0x2e1b21385c26c926UL, 0x4d2c6dfc5ac42aedUL, 0x53380d139d95b3dfUL,
  0x650a73548baf63deUL, 0x766a0abb3c77b2a8UL, 0x81c2c92e47edaee6UL, 0x92722c851482353bUL,
  0xa2bfe8a14cf10364UL, 0xa81a664bbc423001UL, 0xc24b8b70d0f89791UL, 0xc76c51a30654be30UL,
  0xd192e819d6ef5218UL, 0xd69906245565a910UL, 0xf40e35855771202aUL, 0x106aa07032bbd1b8UL,
  0x19a4c116b8d2d0c8UL, 0x1e376c085141ab53UL, 0x2748774cdf8eeb99UL, 0x34b0bcb5e19b48a8UL,
  0x391c0cb3c5c95a63UL, 0x4ed8aa4ae3418acbUL, 0x5b9cca4f7763e373UL, 0x682e6ff3d6b2b8a3UL,
  0x748f82ee5defb2fcUL, 0x78a5636f43172f60UL, 0x84c87814a1f0ab72UL, 0x8cc702081a6439ecUL,
  0x90befffa23631e28UL, 0xa4506cebde82bde9UL, 0xbef9a3f7b2c67915UL, 0xc67178f2e372532bUL,
  0xca273eceea26619cUL, 0xd186b8c721c0c207UL, 0xeada7dd6cde0eb1eUL, 0xf57d4f7fee6ed178UL,
  0x06f067aa72176fbaUL, 0x0a637dc5a2c898a6UL, 0x113f9804bef90daeUL, 0x1b710b35131c471bUL,
  0x28db77f523047d84UL, 0x32caab7b40c72493UL, 0x3c9ebe0a15c9bebcUL, 0x431d67c49c100d4cUL,
  0x4cc5d4becb3e42b6UL, 0x597f299cfc657e2aUL, 0x5fcb6fab3ad6faecUL, 0x6c44198c4a475817UL,
]

///|
fn sha256_compress(state : Array[UInt32], w : Array[UInt32]) -> Unit {
  for i in 16..<64 {
    let s0 = rotr32(w[i - 15], 7) ^ rotr32(w[i - 15], 18) ^ (w[i - 15] >> 3)
    let s1 = rotr32(w[i - 2], 17) ^ rotr32(w[i - 2], 19) ^ (w[i - 2] >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i in 0..<64 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ ((e ^ 0xffffffffU) & g)
    let temp1 = h + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
pub fn sha256_bytes(data : Bytes) -> Bytes {
  let state : Array[UInt32] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU,
    0x1f83d9abU, 0x5be0cd19U,
  ]
  let len = data.length()
  let w : Array[UInt32] = Array::make(64, 0U)
  let mut off = 0
  while off + 64 <= len {
    for i in 0..<16 {
      w[i] = read_be32(data, off + i * 4)
    }
    sha256_compress(state, w)
    off = off + 64
  }
  let rem = len - off
  let blocks = if rem >= 56 { 2 } else { 1 }
  let tail : Array[Byte] = Array::make(blocks * 64, b'\x00')
  for i in 0..<rem {
    tail[i] = data[off + i]
  }
  tail[rem] = b'\x80'
  let bit_len = len.to_uint64() * 8UL
  let len_off = blocks * 64 - 8
  for i in 0..<8 {
    let shift = 56 - i * 8
    tail[len_off + i] = ((bit_len >> shift) & 0xffUL).to_int().to_byte()
  }
  for b in 0..<blocks {
    for i in 0..<16 {
      w[i] = read_arr_be32(tail, b * 64 + i * 4)
    }
    sha256_compress(state, w)
  }
  let out = Array::make(32, b'\x00')
  for i in 0..<8 {
    write_be32(out, i * 4, state[i])
  }
  Bytes::from_array(out[:])
}

///|
fn sha512_compress(state : Array[UInt64], w : Array[UInt64]) -> Unit {
  for i in 16..<80 {
    let s0 = rotr64(w[i - 15], 1) ^ rotr64(w[i - 15], 8) ^ (w[i - 15] >> 7)
    let s1 = rotr64(w[i - 2], 19) ^ rotr64(w[i - 2], 61) ^ (w[i - 2] >> 6)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i in 0..<80 {
    let s1 = rotr64(e, 14) ^ rotr64(e, 18) ^ rotr64(e, 41)
    let ch = (e & f) ^ ((e ^ 0xffffffffffffffffUL) & g)
    let temp1 = h + s1 + ch + sha512_k[i] + w[i]
    let s0 = rotr64(a, 28) ^ rotr64(a, 34) ^ rotr64(a, 39)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
/// Shared FIPS 180-4 64-bit SHA-2 engine backing both SHA-384 (6 output words)
/// and SHA-512 (8 output words).
fn sha512_core(
  data : Bytes,
  init_state : Array[UInt64],
  out_words : Int32,
) -> Bytes {
  let state = init_state.copy()
  let len = data.length()
  let w : Array[UInt64] = Array::make(80, 0UL)
  let mut off = 0
  while off + 128 <= len {
    for i in 0..<16 {
      w[i] = read_be64(data, off + i * 8)
    }
    sha512_compress(state, w)
    off = off + 128
  }
  let rem = len - off
  let blocks = if rem >= 112 { 2 } else { 1 }
  let tail : Array[Byte] = Array::make(blocks * 128, b'\x00')
  for i in 0..<rem {
    tail[i] = data[off + i]
  }
  tail[rem] = b'\x80'
  // 128-bit big-endian bit length; high 64 bits remain 0 for Bytes (< 2^61 bytes).
  let bit_len = len.to_uint64() * 8UL
  let len_off = blocks * 128 - 8
  write_be64(tail, len_off, bit_len)
  for b in 0..<blocks {
    for i in 0..<16 {
      w[i] = read_arr_be64(tail, b * 128 + i * 8)
    }
    sha512_compress(state, w)
  }
  let out = Array::make(out_words * 8, b'\x00')
  for i in 0..<out_words {
    write_be64(out, i * 8, state[i])
  }
  Bytes::from_array(out[:])
}

///|
pub fn sha384_bytes(data : Bytes) -> Bytes {
  sha512_core(
    data,
    [
      0xcbbb9d5dc1059ed8UL, 0x629a292a367cd507UL, 0x9159015a3070dd17UL, 0x152fecd8f70e5939UL,
      0x67332667ffc00b31UL, 0x8eb44a8768581511UL, 0xdb0c2e0d64f98fa7UL, 0x47b5481dbefa4fa4UL,
    ],
    6,
  )
}

///|
pub fn sha512_bytes(data : Bytes) -> Bytes {
  sha512_core(
    data,
    [
      0x6a09e667f3bcc908UL, 0xbb67ae8584caa73bUL, 0x3c6ef372fe94f82bUL, 0xa54ff53a5f1d36f1UL,
      0x510e527fade682d1UL, 0x9b05688c2b3e6c1fUL, 0x1f83d9abfb41bd6bUL, 0x5be0cd19137e2179UL,
    ],
    8,
  )
}

///|
fn sha1_compress(state : Array[UInt32], w : Array[UInt32]) -> Unit {
  for i in 16..<80 {
    w[i] = rotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1)
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  for i in 0..<80 {
    let (f, k) = if i < 20 {
      ((b & c) ^ ((b ^ 0xffffffffU) & d), 0x5a827999U)
    } else if i < 40 {
      (b ^ c ^ d, 0x6ed9eba1U)
    } else if i < 60 {
      ((b & c) | (b & d) | (c & d), 0x8f1bbcdcU)
    } else {
      (b ^ c ^ d, 0xca62c1d6U)
    }
    let temp = rotl32(a, 5) + f + e + k + w[i]
    e = d
    d = c
    c = rotl32(b, 30)
    b = a
    a = temp
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
}

///|
pub fn sha1_bytes(data : Bytes) -> Bytes {
  let state : Array[UInt32] = [
    0x67452301U, 0xefcdab89U, 0x98badcfeU, 0x10325476U, 0xc3d2e1f0U,
  ]
  let len = data.length()
  let w : Array[UInt32] = Array::make(80, 0U)
  let mut off = 0
  while off + 64 <= len {
    for i in 0..<16 {
      w[i] = read_be32(data, off + i * 4)
    }
    sha1_compress(state, w)
    off = off + 64
  }
  let rem = len - off
  let blocks = if rem >= 56 { 2 } else { 1 }
  let tail : Array[Byte] = Array::make(blocks * 64, b'\x00')
  for i in 0..<rem {
    tail[i] = data[off + i]
  }
  tail[rem] = b'\x80'
  let bit_len = len.to_uint64() * 8UL
  let len_off = blocks * 64 - 8
  for i in 0..<8 {
    let shift = 56 - i * 8
    tail[len_off + i] = ((bit_len >> shift) & 0xffUL).to_int().to_byte()
  }
  for b in 0..<blocks {
    for i in 0..<16 {
      w[i] = read_arr_be32(tail, b * 64 + i * 4)
    }
    sha1_compress(state, w)
  }
  let out = Array::make(20, b'\x00')
  for i in 0..<5 {
    write_be32(out, i * 4, state[i])
  }
  Bytes::from_array(out[:])
}

///|
pub fn hash_bytes_alg(alg : HashAlgorithm, data : Bytes) -> Bytes {
  match alg {
    Sha1 => sha1_bytes(data)
    Sha256 => sha256_bytes(data)
    Sha384 => sha384_bytes(data)
    Sha512 => sha512_bytes(data)
  }
}

///|
pub fn hmac_bytes_alg(alg : HashAlgorithm, key : Bytes, data : Bytes) -> Bytes {
  let block_len = alg.block_len()
  let k_pad : Array[Byte] = Array::make(block_len, b'\x00')
  let eff_key = if key.length() > block_len {
    hash_bytes_alg(alg, key)
  } else {
    key
  }
  for i in 0..<eff_key.length() {
    k_pad[i] = eff_key[i]
  }
  let inner_in : Array[Byte] = Array::make(block_len + data.length(), b'\x00')
  let o_pad : Array[Byte] = Array::make(block_len, b'\x00')
  for i in 0..<block_len {
    let kb = k_pad[i].to_int()
    o_pad[i] = (kb ^ 0x5c).to_byte()
    inner_in[i] = (kb ^ 0x36).to_byte()
  }
  for i in 0..<data.length() {
    inner_in[block_len + i] = data[i]
  }
  let inner_hash = hash_bytes_alg(alg, Bytes::from_array(inner_in[:]))
  let outer_in : Array[Byte] = Array::make(
    block_len + inner_hash.length(),
    b'\x00',
  )
  for i in 0..<block_len {
    outer_in[i] = o_pad[i]
  }
  for i in 0..<inner_hash.length() {
    outer_in[block_len + i] = inner_hash[i]
  }
  hash_bytes_alg(alg, Bytes::from_array(outer_in[:]))
}

///|
pub fn hkdf_bytes_alg(
  alg : HashAlgorithm,
  ikm : Bytes,
  salt : Bytes,
  info : Bytes,
  length : Int32,
) -> Bytes raise CryptoError {
  match alg {
    Sha1 => raise CryptoError::UnsupportedAlgorithm("HKDF-SHA-1")
    Sha256 | Sha384 | Sha512 => ()
  }
  let hash_len = alg.digest_len()
  let max_len = 255 * hash_len
  if length <= 0 || length > max_len {
    raise CryptoError::InvalidParameter("hkdf length")
  }
  let prk = hmac_bytes_alg(alg, salt, ikm)
  let okm = Array::make(length, b'\x00')
  let mut prev : Bytes = b""
  let mut filled = 0
  let mut counter = 1
  while filled < length {
    let blk = Array::make(prev.length() + info.length() + 1, b'\x00')
    for i in 0..<prev.length() {
      blk[i] = prev[i]
    }
    for i in 0..<info.length() {
      blk[prev.length() + i] = info[i]
    }
    blk[prev.length() + info.length()] = counter.to_byte()
    prev = hmac_bytes_alg(alg, prk, Bytes::from_array(blk[:]))
    let need = length - filled
    let take = if need < prev.length() { need } else { prev.length() }
    for i in 0..<take {
      okm[filled + i] = prev[i]
    }
    filled = filled + take
    counter = counter + 1
  }
  Bytes::from_array(okm[:])
}

///|
pub fn hkdf_sha256_bytes(
  ikm : Bytes,
  salt : Bytes,
  info : Bytes,
  length : Int32,
) -> Bytes raise CryptoError {
  hkdf_bytes_alg(Sha256, ikm, salt, info, length)
}

///|
pub fn pbkdf2_hmac_bytes_alg(
  alg : HashAlgorithm,
  password : Bytes,
  salt : Bytes,
  iterations : Int32,
  key_len : Int32,
) -> Bytes raise CryptoError {
  if iterations <= 0 {
    raise CryptoError::InvalidParameter("pbkdf2 iterations must be > 0")
  }
  if key_len <= 0 {
    raise CryptoError::InvalidParameter("pbkdf2 key_len must be > 0")
  }
  let hlen = alg.digest_len()
  let blocks = (key_len + hlen - 1) / hlen
  let out = Array::make(key_len, b'\x00')
  let mut written = 0
  for block_idx in 1..<=blocks {
    let init_buf = Array::make(salt.length() + 4, b'\x00')
    for i in 0..<salt.length() {
      init_buf[i] = salt[i]
    }
    init_buf[salt.length()] = ((block_idx >> 24) & 0xff).to_byte()
    init_buf[salt.length() + 1] = ((block_idx >> 16) & 0xff).to_byte()
    init_buf[salt.length() + 2] = ((block_idx >> 8) & 0xff).to_byte()
    init_buf[salt.length() + 3] = (block_idx & 0xff).to_byte()
    let mut u = hmac_bytes_alg(alg, password, Bytes::from_array(init_buf[:]))
    let acc = Array::make(hlen, b'\x00')
    for j in 0..<hlen {
      acc[j] = u[j]
    }
    for _ in 1..<iterations {
      u = hmac_bytes_alg(alg, password, u)
      for j in 0..<hlen {
        acc[j] = (acc[j].to_int() ^ u[j].to_int()).to_byte()
      }
    }
    let rem = key_len - written
    let take = if rem < hlen { rem } else { hlen }
    for j in 0..<take {
      out[written + j] = acc[j]
    }
    written = written + take
  }
  Bytes::from_array(out[:])
}

///|
pub fn pbkdf2_hmac_sha256_bytes(
  password : Bytes,
  salt : Bytes,
  iterations : Int32,
  key_len : Int32,
) -> Bytes raise CryptoError {
  pbkdf2_hmac_bytes_alg(Sha256, password, salt, iterations, key_len)
}
