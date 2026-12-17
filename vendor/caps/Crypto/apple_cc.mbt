///|
/// Pure-MoonBit SubtleCrypto adapter preserving `AppleCommonCrypto` type and
/// API surface with ZERO C stubs (`cc_probe.c` retired in Slice O).

///|
pub fn is_apple_commoncrypto_available() -> Bool {
  true
}

///|
pub(all) struct AppleCommonCrypto {
  fallback : PureMoonBitCrypto
}

///|
pub fn AppleCommonCrypto::new() -> AppleCommonCrypto {
  { fallback: PureMoonBitCrypto::new(), }
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn digest(
  self,
  alg,
  data,
) {
  self.fallback.digest(alg, data)
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn hmac(
  self,
  alg,
  key,
  data,
) {
  self.fallback.hmac(alg, key, data)
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn aes_gcm_encrypt(
  self,
  key,
  iv,
  plaintext,
  aad,
) {
  self.fallback.aes_gcm_encrypt(key, iv, plaintext, aad)
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn aes_gcm_decrypt(
  self,
  key,
  iv,
  ciphertext_and_tag,
  aad,
) {
  self.fallback.aes_gcm_decrypt(key, iv, ciphertext_and_tag, aad)
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn hkdf(
  self,
  alg,
  ikm,
  salt,
  info,
  length,
) {
  self.fallback.hkdf(alg, ikm, salt, info, length)
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn pbkdf2(
  self,
  alg,
  password,
  salt,
  iterations,
  key_len,
) {
  self.fallback.pbkdf2(alg, password, salt, iterations, key_len)
}

///|
pub impl SubtleCryptoDriver for AppleCommonCrypto with fn random_bytes(
  self,
  length,
) {
  self.fallback.random_bytes(length)
}

///|
pub extend AppleCommonCrypto with SubtleCryptoDriver::{
  digest,
  hmac,
  aes_gcm_encrypt,
  aes_gcm_decrypt,
  hkdf,
  pbkdf2,
  random_bytes,
}
