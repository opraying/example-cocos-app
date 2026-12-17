///|
test "public Apple CommonCrypto + SecRandom matches PureMoonBitCrypto byte-for-byte without private SPI" {
  let pure : &@crypto.SubtleCryptoDriver = @crypto.PureMoonBitCrypto::new()
  let apple : &@crypto.SubtleCryptoDriver = @crypto.AppleCommonCrypto::new()

  let msgs : Array[Bytes] = [
    b"",
    b"abc",
    b"app-posix-retirement-check",
    Bytes::make(128, b'z'),
    Bytes::make(4096, b'x'),
  ]
  for alg in [@crypto.Sha1, @crypto.Sha256, @crypto.Sha384, @crypto.Sha512] {
    for msg in msgs {
      assert_eq(apple.digest(alg, msg), pure.digest(alg, msg))
    }
    let short_key = b"secret-key"
    let long_key = Bytes::make(131, b'\xaa')
    assert_eq(
      apple.hmac(alg, short_key, b"app-hmac"),
      pure.hmac(alg, short_key, b"app-hmac"),
    )
    assert_eq(
      apple.hmac(alg, long_key, b"Test Using Larger Than Block-Size Key"),
      pure.hmac(alg, long_key, b"Test Using Larger Than Block-Size Key"),
    )
    assert_eq(
      apple.pbkdf2(alg, b"password", b"salt", 128, 32),
      pure.pbkdf2(alg, b"password", b"salt", 128, 32),
    )
  }

  let salt = @crypto.hex_to_bytes("000102030405060708090a0b0c")
  let info = @crypto.hex_to_bytes("f0f1f2f3f4f5f6f7f8f9")
  let ikm = Bytes::make(22, b'\x0b')
  assert_eq(
    apple.hkdf(@crypto.Sha256, ikm, salt, info, 42),
    pure.hkdf(@crypto.Sha256, ikm, salt, info, 42),
  )

  let r1 = apple.random_bytes(32)
  let r2 = apple.random_bytes(32)
  assert_eq(r1.length(), 32)
  assert_eq(r2.length(), 32)
  assert_true(r1 != r2)
}
