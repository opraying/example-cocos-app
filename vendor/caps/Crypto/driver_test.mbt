///|
test "SubtleCryptoDriver pure-MoonBit FIPS 180-4 & RFC vectors: SHA-1/256/384/512, HMAC, HKDF, PBKDF2, AES-128/256-GCM" {
  let c : &@crypto.SubtleCryptoDriver = @crypto.PureMoonBitCrypto::new()

  // 1. FIPS 180-4 SHA-1, SHA-256, SHA-384, SHA-512
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha256, b"")),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha256, b"abc")),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha256, Bytes::make(4096, b'x'))),
    "a2e659dacb4691e887ac0139f8893d04764ee197d70fb73d3190d56113d18e3e",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha1, b"abc")),
    "a9993e364706816aba3e25717850c26c9cd0d89d",
  )

  // Official FIPS 180-4 SHA-384 vectors (empty, "abc", and 112-byte 2-block boundary message)
  let fips_112 = b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha384, b"")),
    "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha384, b"abc")),
    "cb00753f45a35e8bb5a03d699ac65007272c32ab0eded1631a8b605a43ff5bed8086072ba1e7cc2358baeca134c825a7",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha384, fips_112)),
    "09330c33f71147e83d192fc782cd1b4753111b173b3b05d22fa08086e3b0f712fcc7c71a557e2db966c3e9fa91746039",
  )

  // Official FIPS 180-4 SHA-512 vectors (empty, "abc", and 112-byte 2-block boundary message)
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha512, b"")),
    "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha512, b"abc")),
    "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.digest(@crypto.Sha512, fips_112)),
    "8e959b75dae313da8cf4f72814fc143f8f7779c6eb9f7fa17299aeadb6889018501d289e4900f7e4331b99dec4b5433ac7d329eeb6dd26545e96e55b874be909",
  )

  // 2. RFC 4231 HMAC-SHA-256 / HMAC-SHA-384 / HMAC-SHA-512 Test Cases 1 & 2
  let key_0b = Bytes::make(20, b'\x0b')
  assert_eq(
    @crypto.bytes_to_hex(c.hmac(@crypto.Sha256, key_0b, b"Hi There")),
    "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7",
  )
  assert_eq(
    @crypto.bytes_to_hex(
      c.hmac(@crypto.Sha256, b"Jefe", b"what do ya want for nothing?"),
    ),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.hmac(@crypto.Sha384, key_0b, b"Hi There")),
    "afd03944d84895626b0825f4ab46907f15f9dadbe4101ec682aa034c7cebc59cfaea9ea9076ede7f4af152e8b2fa9cb6",
  )
  assert_eq(
    @crypto.bytes_to_hex(
      c.hmac(@crypto.Sha384, b"Jefe", b"what do ya want for nothing?"),
    ),
    "af45d2e376484031617f78d2b58a6b1b9c7ef464f5a01b47e42ec3736322445e8e2240ca5e69e2c78b3239ecfab21649",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.hmac(@crypto.Sha512, key_0b, b"Hi There")),
    "87aa7cdea5ef619d4ff0b4241a1d6cb02379f4e2ce4ec2787ad0b30545e17cdedaa833b7d6b8a702038b274eaea3f4e4be9d914eeb61f1702e696c203a126854",
  )
  assert_eq(
    @crypto.bytes_to_hex(
      c.hmac(@crypto.Sha512, b"Jefe", b"what do ya want for nothing?"),
    ),
    "164b7a7bfcf819e2e395fbe73b56e0a387bd64222e831fd610270cd7ea2505549758bf75c05a994a6d034f65f8f0e6fdcaeab1a34d4a6b4b636e070a38bce737",
  )

  // 3. RFC 5869 HKDF-SHA-256 Appendix A.1 & A.3
  let ikm = Bytes::make(22, b'\x0b')
  let salt = @crypto.hex_to_bytes("000102030405060708090a0b0c")
  let info = @crypto.hex_to_bytes("f0f1f2f3f4f5f6f7f8f9")
  assert_eq(
    @crypto.bytes_to_hex(c.hkdf(@crypto.Sha256, ikm, salt, info, 42)),
    "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.hkdf(@crypto.Sha256, ikm, b"", b"", 42)),
    "8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8",
  )

  // 4. RFC 6070 / RFC 7914 PBKDF2-HMAC-SHA256 official test vectors
  assert_eq(
    @crypto.bytes_to_hex(c.pbkdf2(@crypto.Sha256, b"password", b"salt", 1, 32)),
    "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b",
  )
  assert_eq(
    @crypto.bytes_to_hex(c.pbkdf2(@crypto.Sha256, b"password", b"salt", 2, 32)),
    "ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43",
  )
  assert_eq(
    @crypto.bytes_to_hex(
      c.pbkdf2(@crypto.Sha256, b"password", b"salt", 4096, 32),
    ),
    "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a",
  )

  // 5. NIST SP 800-38D AES-128-GCM Test Case 1 & Test Case 4
  let zero_key128 = Bytes::make(16, b'\x00')
  let zero_iv = Bytes::make(12, b'\x00')
  let empty_ct = c.aes_gcm_encrypt(zero_key128, zero_iv, b"", b"")
  assert_eq(@crypto.bytes_to_hex(empty_ct), "58e2fccefa7e3061367f1d57a4e7455a")
  assert_eq(c.aes_gcm_decrypt(zero_key128, zero_iv, empty_ct, b""), b"")

  // Tamper tag -> must fail with AuthenticationFailed
  let tampered = Array::make(empty_ct.length(), b'\x00')
  for i in 0..<empty_ct.length() {
    tampered[i] = empty_ct[i]
  }
  tampered[15] = (tampered[15].to_int() ^ 0xff).to_byte()
  let tamper_res : Result[Bytes, @crypto.CryptoError] = Ok(
    c.aes_gcm_decrypt(zero_key128, zero_iv, Bytes::from_array(tampered[:]), b""),
  ) catch {
    e => Err(e)
  }
  assert_eq(tamper_res, Err(@crypto.CryptoError::AuthenticationFailed))

  // NIST SP 800-38D TC4 (128-bit key, 60-byte PT, 20-byte AAD)
  let nist_key = @crypto.hex_to_bytes("feffe9928665731c6d6a8f9467308308")
  let nist_iv = @crypto.hex_to_bytes("cafebabefacedbaddecaf888")
  let nist_pt = @crypto.hex_to_bytes(
    "d9313225f88406e5a55909c5aff5269a86a7a9531534f7da2e4c303d8a318a721c3c0c95956809532fcf0e2449a6b525b16aedf5aa0de657ba637b39",
  )
  let nist_aad = @crypto.hex_to_bytes(
    "feedfacedeadbeeffeedfacedeadbeefabaddad2",
  )
  let nist_ct_expect = "42831ec2217774244b7221b784d0d49ce3aa212f2c02a4e035c17e2329aca12e21d514b25466931c7d8f6a5aac84aa051ba30b396a0aac973d58e0915bc94fbc3221a5db94fae95ae7121a47"
  let nist_ct = c.aes_gcm_encrypt(nist_key, nist_iv, nist_pt, nist_aad)
  assert_eq(@crypto.bytes_to_hex(nist_ct), nist_ct_expect)
  assert_eq(c.aes_gcm_decrypt(nist_key, nist_iv, nist_ct, nist_aad), nist_pt)

  // 6. AES-256-GCM vector (256-bit zero key, zero iv, "abc")
  let zero_key256 = Bytes::make(32, b'\x00')
  let abc_ct = c.aes_gcm_encrypt(zero_key256, zero_iv, b"abc", b"")
  assert_eq(
    @crypto.bytes_to_hex(abc_ct),
    "afc52354109ef65a2f5ccbb3f052097814df3c",
  )
  assert_eq(c.aes_gcm_decrypt(zero_key256, zero_iv, abc_ct, b""), b"abc")

  // 7. Invalid key / IV lengths rejected cleanly
  let bad_iv : Result[Bytes, @crypto.CryptoError] = Ok(
    c.aes_gcm_encrypt(zero_key128, b"short", b"x", b""),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_iv, Err(@crypto.CryptoError::InvalidIvLength))
  let bad_key : Result[Bytes, @crypto.CryptoError] = Ok(
    c.aes_gcm_encrypt(Bytes::make(24, b'\x00'), zero_iv, b"x", b""),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_key, Err(@crypto.CryptoError::InvalidKeyLength))
}

///|
test "TlsDriver zero-OpenSSL contract, SPKI pinning, ALPN negotiation, and platform mappings" {
  let tls : &@crypto.TlsDriver = @crypto.LoopbackTlsDriver::new(
    "sha256/app-test-pin-1",
  )
  let cfg : @crypto.TlsClientConfig = {
    host: "api.example.com",
    port: 443,
    alpn_protocols: ["h2", "http/1.1"],
    min_version: @crypto.Tls13,
    trust_policy: @crypto.Sha256SpkiPins(["sha256/app-test-pin-1"]),
    timeout_ms: 5000,
  }
  let sess = tls.connect(cfg)
  assert_eq(sess.peer_host(), "api.example.com")
  assert_eq(sess.negotiated_alpn(), Some("h2"))
  assert_eq(sess.tls_version(), @crypto.Tls13)
  assert_eq(sess.write(b"PING"), 4)
  assert_eq(sess.read(16), b"PING")
  sess.shutdown()
  assert_eq(sess.state(), @crypto.Shutdown)
  sess.close()
  assert_eq(sess.state(), @crypto.Closed)

  let bad_pin_res : Result[Unit, @crypto.TlsError] = try {
    let s = tls.connect({
      ..cfg,
      trust_policy: @crypto.Sha256SpkiPins(["sha256/wrong-pin"]),
    })
    s.close()
    Ok(())
  } catch {
    e => Err(e)
  }
  assert_true(bad_pin_res is Err(@crypto.TlsError::PinMismatch(_)))

  let mappings = @crypto.platform_tls_crypto_mappings()
  assert_eq(mappings.length(), 5)
  for m in mappings {
    assert_true(m.retires_openssl_dlopen)
    assert_true(m.retires_private_cc_gcm_spi)
  }
}
