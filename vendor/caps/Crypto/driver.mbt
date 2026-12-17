///|
/// Unified SubtleCryptoDriver contract & helpers designed to retire
/// `posix/subtle_bridge.c` (483 LOC) and Apple-private `CCCryptorGCM` SPI
/// (`macos/appkit/subtle.m`, 415 LOC).

///|
#derive(Eq, Debug)
pub(all) enum HashAlgorithm {
  Sha1
  Sha256
  Sha384
  Sha512
}

///|
pub fn HashAlgorithm::name(self : HashAlgorithm) -> String {
  match self {
    Sha1 => "SHA-1"
    Sha256 => "SHA-256"
    Sha384 => "SHA-384"
    Sha512 => "SHA-512"
  }
}

///|
pub fn HashAlgorithm::digest_len(self : HashAlgorithm) -> Int32 {
  match self {
    Sha1 => 20
    Sha256 => 32
    Sha384 => 48
    Sha512 => 64
  }
}

///|
pub fn HashAlgorithm::block_len(self : HashAlgorithm) -> Int32 {
  match self {
    Sha1 | Sha256 => 64
    Sha384 | Sha512 => 128
  }
}

///|
pub fn parse_hash_algorithm(name : String) -> HashAlgorithm? {
  let sb = StringBuilder()
  for c in name {
    let cp = c.to_int()
    if cp >= 'A'.to_int() && cp <= 'Z'.to_int() {
      sb.write_char(Int32::unsafe_to_char(cp + 32))
    } else {
      sb.write_char(c)
    }
  }
  match sb.to_string() {
    "sha-1" => Some(Sha1)
    "sha-256" => Some(Sha256)
    "sha-384" => Some(Sha384)
    "sha-512" => Some(Sha512)
    _ => None
  }
}

///|
#derive(Eq, Debug)
pub(all) suberror CryptoError {
  UnsupportedAlgorithm(String)
  InvalidKeyLength
  InvalidIvLength
  AuthenticationFailed
  InvalidParameter(String)
  InternalError(String)
  NotSupported(String)
  DataError(String)
  OperationError(String)
  InvalidAccessError(String)
  QuotaExceededError(String)
  InvalidJson(String)
}

///|
pub impl Show for CryptoError with fn output(self, logger) {
  let msg = match self {
    UnsupportedAlgorithm(s) => "NotSupportedError: unsupported algorithm: \{s}"
    InvalidKeyLength => "DataError: invalid key length"
    InvalidIvLength => "OperationError: invalid IV length"
    AuthenticationFailed =>
      "OperationError: authentication tag verification failed"
    InvalidParameter(s) => "DataError: \{s}"
    InternalError(s) => "OperationError: \{s}"
    NotSupported(s) => "NotSupportedError: \{s}"
    DataError(s) => "DataError: \{s}"
    OperationError(s) => "OperationError: \{s}"
    InvalidAccessError(s) => "InvalidAccessError: \{s}"
    QuotaExceededError(s) => "QuotaExceededError: \{s}"
    InvalidJson(s) => "SyntaxError: \{s}"
  }
  logger.write_string(msg)
}

///|
pub fn parse_hash_alg_or_raise(
  name : String,
) -> HashAlgorithm raise CryptoError {
  match parse_hash_algorithm(name) {
    Some(alg) => alg
    None =>
      raise CryptoError::NotSupported("Unsupported hash algorithm: \{name}")
  }
}

///|
pub(open) trait SubtleCryptoDriver {
  fn digest(Self, alg : HashAlgorithm, data : Bytes) -> Bytes raise CryptoError
  fn hmac(Self, alg : HashAlgorithm, key : Bytes, data : Bytes) -> Bytes raise CryptoError
  fn aes_gcm_encrypt(
    Self,
    key : Bytes,
    iv : Bytes,
    plaintext : Bytes,
    aad : Bytes,
  ) -> Bytes raise CryptoError
  fn aes_gcm_decrypt(
    Self,
    key : Bytes,
    iv : Bytes,
    ciphertext_and_tag : Bytes,
    aad : Bytes,
  ) -> Bytes raise CryptoError
  fn hkdf(
    Self,
    alg : HashAlgorithm,
    ikm : Bytes,
    salt : Bytes,
    info : Bytes,
    length : Int32,
  ) -> Bytes raise CryptoError
  fn pbkdf2(
    Self,
    alg : HashAlgorithm,
    password : Bytes,
    salt : Bytes,
    iterations : Int32,
    key_len : Int32,
  ) -> Bytes raise CryptoError
  fn random_bytes(Self, length : Int32) -> Bytes raise CryptoError
}

///|
pub fn bytes_to_hex(bytes : Bytes) -> String {
  let hex = "0123456789abcdef"
  let out = StringBuilder()
  for i in 0..<bytes.length() {
    let v = bytes[i].to_int()
    let hi = (v >> 4).land(0xf)
    let lo = v.land(0xf)
    out.write_char(Int32::unsafe_to_char(hex[hi].to_int()))
    out.write_char(Int32::unsafe_to_char(hex[lo].to_int()))
  }
  out.to_string()
}

///|
fn hex_nibble(cp : Int32) -> Int32? {
  if cp >= '0'.to_int() && cp <= '9'.to_int() {
    Some(cp - '0'.to_int())
  } else if cp >= 'a'.to_int() && cp <= 'f'.to_int() {
    Some(cp - 'a'.to_int() + 10)
  } else if cp >= 'A'.to_int() && cp <= 'F'.to_int() {
    Some(cp - 'A'.to_int() + 10)
  } else {
    None
  }
}

///|
pub fn hex_to_bytes(text : String) -> Bytes raise CryptoError {
  let n = text.length()
  if n % 2 != 0 {
    raise CryptoError::InvalidParameter("odd hex length")
  }
  let out = Array::make(n / 2, b'\x00')
  let mut i = 0
  while i < n {
    let hi = hex_nibble(text[i].to_int())
    let lo = hex_nibble(text[i + 1].to_int())
    match (hi, lo) {
      (Some(h), Some(l)) => out[i / 2] = ((h << 4) | l).to_byte()
      _ => raise CryptoError::InvalidParameter("invalid hex character")
    }
    i = i + 2
  }
  Bytes::from_array(out[:])
}

///|
pub fn constant_time_eq(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i in 0..<a.length() {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
pub fn bytes_slice(b : Bytes, start : Int32, end : Int32) -> Bytes {
  let s = if start < 0 { 0 } else { start }
  let e = if end > b.length() { b.length() } else { end }
  if e <= s {
    return Bytes::make(0, b'\x00')
  }
  Bytes::makei(e - s, fn(i) { b[s + i] })
}

///|
pub fn bytes_concat(a : Bytes, b : Bytes) -> Bytes {
  let al = a.length()
  let bl = b.length()
  Bytes::makei(al + bl, fn(i) { if i < al { a[i] } else { b[i - al] } })
}

///|
pub fn hmac_verify(
  alg : HashAlgorithm,
  key : Bytes,
  data : Bytes,
  mac : Bytes,
) -> Bool {
  constant_time_eq(hmac_bytes_alg(alg, key, data), mac)
}

///|
pub fn hkdf_derive_bits(
  alg : HashAlgorithm,
  ikm : Bytes,
  salt : Bytes,
  info : Bytes,
  bit_length : Int32,
) -> Bytes raise CryptoError {
  if bit_length < 0 || bit_length % 8 != 0 {
    raise CryptoError::OperationError(
      "HKDF length (\{bit_length}) must be a non-negative multiple of 8",
    )
  }
  let byte_len = bit_length / 8
  if byte_len == 0 {
    return Bytes::make(0, b'\x00')
  }
  hkdf_bytes_alg(alg, ikm, salt, info, byte_len)
}

///|
pub fn pbkdf2_derive_bits(
  alg : HashAlgorithm,
  password : Bytes,
  salt : Bytes,
  iterations : Int32,
  bit_length : Int32,
) -> Bytes raise CryptoError {
  if iterations <= 0 {
    raise CryptoError::OperationError("PBKDF2 iterations must be positive")
  }
  if bit_length < 0 || bit_length % 8 != 0 {
    raise CryptoError::OperationError(
      "PBKDF2 length (\{bit_length}) must be a non-negative multiple of 8",
    )
  }
  let byte_len = bit_length / 8
  if byte_len == 0 {
    return Bytes::make(0, b'\x00')
  }
  pbkdf2_hmac_bytes_alg(alg, password, salt, iterations, byte_len)
}

///|
/// Verify an RFC 8032 Ed25519 signature or raise `CryptoError` on malformed
/// inputs or signature mismatch.
pub fn ed25519_verify_or_raise(
  public_key : Bytes,
  message : Bytes,
  signature : Bytes,
) -> Unit raise CryptoError {
  if public_key.length() != 32 {
    raise CryptoError::InvalidKeyLength
  }
  if signature.length() != 64 {
    raise CryptoError::InvalidParameter("ed25519 signature must be 64 bytes")
  }
  if !ed25519_verify(public_key, message, signature) {
    raise CryptoError::AuthenticationFailed
  }
}
