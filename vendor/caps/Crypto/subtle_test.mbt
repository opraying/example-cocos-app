///|
test "AES-192-GCM, general IV length, configurable tagLength & Ed25519 sign/PKCS8/SPKI" {
  let key192 = @crypto.hex_to_bytes(
    "000102030405060708090a0b0c0d0e0f1011121314151617",
  )
  let iv16 = @crypto.hex_to_bytes("000102030405060708090a0b0c0d0e0f")
  let aad = b"slice-ae-aad"
  let pt = b"AES-192-GCM with 16-byte IV and 96-bit tag"
  let ct = @crypto.aes_gcm_encrypt_with_tag(key192, iv16, pt, aad, tag_bits=96)
  assert_eq(ct.length(), pt.length() + 12)
  assert_eq(
    @crypto.aes_gcm_decrypt_with_tag(key192, iv16, ct, aad, tag_bits=96),
    pt,
  )

  // RFC 8032 Ed25519 Test 1 + Test 2 sign + RFC 8410 PKCS#8 / SPKI round-trip
  let sk1 = @crypto.hex_to_bytes(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  )
  let pk1 = @crypto.ed25519_public_key_from_seed(sk1)
  assert_eq(
    @crypto.bytes_to_hex(pk1),
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let sig1 = @crypto.ed25519_sign(sk1, b"")
  assert_eq(
    @crypto.bytes_to_hex(sig1),
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  assert_true(@crypto.ed25519_verify(pk1, b"", sig1))
  assert_false(@crypto.ed25519_verify(pk1, b"x", sig1))

  let sk2 = @crypto.hex_to_bytes(
    "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
  )
  let pk2 = @crypto.ed25519_public_key_from_seed(sk2)
  assert_eq(
    @crypto.bytes_to_hex(pk2),
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  )
  let sig2 = @crypto.ed25519_sign(sk2, b"\x72")
  assert_eq(
    @crypto.bytes_to_hex(sig2),
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  )
  assert_true(@crypto.ed25519_verify(pk2, b"\x72", sig2))

  let pkcs8 = @crypto.ed25519_wrap_pkcs8(sk1)
  assert_eq(pkcs8.length(), 48)
  assert_eq(@crypto.ed25519_unwrap_pkcs8(pkcs8), sk1)
  let spki = @crypto.ed25519_wrap_spki(pk1)
  assert_eq(spki.length(), 44)
  assert_eq(@crypto.ed25519_unwrap_spki(spki), pk1)
}

///|
test "CryptoSession CSPRNG, UUIDv4, Ed25519, AES-GCM, HKDF, PBKDF2 & clear_keys" {
  let sess = @crypto.CryptoSession::new_memory(seed=42UL)
  assert_eq(sess.get_random_values(32).length(), 32)
  assert_eq(sess.get_random_values(65536).length(), 65536)
  let quota_err = try {
    ignore(sess.get_random_values(65537))
    false
  } catch {
    @crypto.CryptoError::QuotaExceededError(_) => true
    _ => false
  }
  assert_true(quota_err)

  let u1 = sess.random_uuid()
  let u2 = sess.random_uuid()
  assert_eq(u1.length(), 36)
  assert_true(u1 != u2)
  assert_eq(u1[14], '4')

  // Generate AES-256-GCM key, encrypt & decrypt via dispatch
  let _ = sess.dispatch(
    "{\"op\":\"generateKey\",\"algorithm\":\"AES-GCM\",\"length\":256,\"extractable\":false,\"usages\":[\"encrypt\",\"decrypt\"]}",
    Bytes::make(0, b'\x00'),
    Bytes::make(0, b'\x00'),
  )
  let iv_hex = "000102030405060708090a0b"
  let (_, sealed_ct) = sess.dispatch(
    "{\"op\":\"encrypt\",\"algorithm\":\"AES-GCM\",\"keyId\":1,\"ivHex\":\"\{iv_hex}\"}",
    b"hello app",
    b"aad",
  )
  let (_, plain) = sess.dispatch(
    "{\"op\":\"decrypt\",\"algorithm\":\"AES-GCM\",\"keyId\":1,\"ivHex\":\"\{iv_hex}\"}",
    sealed_ct,
    b"aad",
  )
  assert_eq(plain, b"hello app")

  // Non-extractable key export rejected
  let non_extract = try {
    ignore(
      sess.dispatch(
        "{\"op\":\"exportKey\",\"format\":\"raw\",\"keyId\":1}",
        Bytes::make(0, b'\x00'),
        Bytes::make(0, b'\x00'),
      ),
    )
    false
  } catch {
    @crypto.CryptoError::InvalidAccessError(_) => true
    _ => false
  }
  assert_true(non_extract)

  // PBKDF2 deriveKey -> HMAC -> sign/verify
  let _ = sess.dispatch(
    "{\"op\":\"importKey\",\"format\":\"raw\",\"algorithm\":\"PBKDF2\",\"usages\":[\"deriveKey\"]}",
    b"passphrase",
    Bytes::make(0, b'\x00'),
  )
  let (hk_meta, _) = sess.dispatch(
    "{\"op\":\"deriveKey\",\"algorithm\":\"PBKDF2\",\"keyId\":2,\"hash\":\"SHA-256\",\"saltHex\":\"73616c74\",\"iterations\":10,\"derivedAlgorithm\":\"HMAC\",\"derivedHash\":\"SHA-256\",\"derivedLength\":256,\"extractable\":true,\"usages\":[\"sign\",\"verify\"]}",
    Bytes::make(0, b'\x00'),
    Bytes::make(0, b'\x00'),
  )
  assert_true(hk_meta.contains("\"keyId\":3"))
  let (_, sig) = sess.dispatch(
    "{\"op\":\"sign\",\"algorithm\":\"HMAC\",\"keyId\":3}",
    b"payload",
    Bytes::make(0, b'\x00'),
  )
  let (verify_meta, _) = sess.dispatch(
    "{\"op\":\"verify\",\"algorithm\":\"HMAC\",\"keyId\":3}", b"payload", sig,
  )
  assert_eq(verify_meta, "{\"verified\":true}")

  // Ed25519 generateKey -> sign/verify -> exportKey(spki/pkcs8)
  let (ed_meta, _) = sess.dispatch(
    "{\"op\":\"generateKey\",\"algorithm\":\"Ed25519\",\"extractable\":true,\"usages\":[\"sign\",\"verify\"]}",
    Bytes::make(0, b'\x00'),
    Bytes::make(0, b'\x00'),
  )
  assert_true(ed_meta.contains("\"keyId\":4"))
  assert_true(ed_meta.contains("\"keyId\":5"))
  let (_, ed_sig) = sess.dispatch(
    "{\"op\":\"sign\",\"algorithm\":\"Ed25519\",\"keyId\":5}",
    b"ed-payload",
    Bytes::make(0, b'\x00'),
  )
  let (ed_ok, _) = sess.dispatch(
    "{\"op\":\"verify\",\"algorithm\":\"Ed25519\",\"keyId\":4}", b"ed-payload", ed_sig,
  )
  assert_eq(ed_ok, "{\"verified\":true}")
  let (_, spki) = sess.dispatch(
    "{\"op\":\"exportKey\",\"format\":\"spki\",\"keyId\":4}",
    Bytes::make(0, b'\x00'),
    Bytes::make(0, b'\x00'),
  )
  let (_, pkcs8) = sess.dispatch(
    "{\"op\":\"exportKey\",\"format\":\"pkcs8\",\"keyId\":5}",
    Bytes::make(0, b'\x00'),
    Bytes::make(0, b'\x00'),
  )
  assert_eq(spki.length(), 44)
  assert_eq(pkcs8.length(), 48)

  // HMR key cleanup
  assert_eq(sess.key_count(), 5)
  sess.clear_keys()
  assert_eq(sess.key_count(), 0)
}
