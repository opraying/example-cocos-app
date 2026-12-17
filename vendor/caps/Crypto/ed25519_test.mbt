///|
fn add_le_32(a : Bytes, b : Bytes) -> Bytes {
  let out = Array::make(32, b'\x00')
  let mut carry = 0
  for i in 0..<32 {
    let sum = a[i].to_int() + b[i].to_int() + carry
    out[i] = (sum & 0xff).to_byte()
    carry = sum >> 8
  }
  Bytes::from_array(out[:])
}

///|
fn with_flipped_byte(src : Bytes, idx : Int32, mask : Int32) -> Bytes {
  let out = Array::make(src.length(), b'\x00')
  for i in 0..<src.length() {
    out[i] = src[i]
  }
  out[idx] = (out[idx].to_int() ^ mask).to_byte()
  Bytes::from_array(out[:])
}

///|
test "RFC 8032 §7.1 Ed25519 official test vectors 1, 2, 3 and strict rejection checks" {
  // RFC 8032 §7.1 TEST 1: empty message
  let pk1 = @crypto.hex_to_bytes(
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let sig1 = @crypto.hex_to_bytes(
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  assert_true(@crypto.ed25519_verify(pk1, b"", sig1))

  // RFC 8032 §7.1 TEST 2: 1-byte message 0x72
  let pk2 = @crypto.hex_to_bytes(
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  )
  let msg2 = @crypto.hex_to_bytes("72")
  let sig2 = @crypto.hex_to_bytes(
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  )
  assert_true(@crypto.ed25519_verify(pk2, msg2, sig2))

  // RFC 8032 §7.1 TEST 3: 2-byte message 0xaf82
  let pk3 = @crypto.hex_to_bytes(
    "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025",
  )
  let msg3 = @crypto.hex_to_bytes("af82")
  let sig3 = @crypto.hex_to_bytes(
    "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a",
  )
  assert_true(@crypto.ed25519_verify(pk3, msg3, sig3))

  // Updater enclosure vector (Node crypto.sign Ed25519, seed[i] = i * 7 + 3)
  let caps_pk = @crypto.hex_to_bytes(
    "755c4cb9256ca7cdc4acfdc6cfeeda849017e5b9f9514e99191bd67e0b0d4276",
  )
  let caps_sig = @crypto.hex_to_bytes(
    "7d0f978d1fc1feee940b0aad26f604a8f4095fe38c01098c31cd010fb4d9f39eaa74d5e2ae366cedf642d9d7a6cb2632c3537b54e872c8a7ec17231e0d282406",
  )
  assert_true(@crypto.ed25519_verify(caps_pk, b"app-enclosure-bytes", caps_sig))

  // Tampered message
  assert_false(@crypto.ed25519_verify(pk1, b"x", sig1))
  assert_false(@crypto.ed25519_verify(pk2, @crypto.hex_to_bytes("73"), sig2))
  assert_false(@crypto.ed25519_verify(pk3, @crypto.hex_to_bytes("af83"), sig3))
  assert_false(
    @crypto.ed25519_verify(caps_pk, b"App-enclosure-bytes", caps_sig),
  )

  // Tampered R (first 32 bytes of signature)
  assert_false(@crypto.ed25519_verify(pk1, b"", with_flipped_byte(sig1, 0, 1)))
  assert_false(
    @crypto.ed25519_verify(pk2, msg2, with_flipped_byte(sig2, 31, 0x40)),
  )

  // Tampered S (last 32 bytes of signature)
  assert_false(@crypto.ed25519_verify(pk1, b"", with_flipped_byte(sig1, 32, 1)))
  assert_false(
    @crypto.ed25519_verify(pk3, msg3, with_flipped_byte(sig3, 63, 1)),
  )

  // Tampered public key
  assert_false(@crypto.ed25519_verify(with_flipped_byte(pk1, 0, 1), b"", sig1))

  // Non-canonical S >= L (malleated S' = S + L satisfies [S']B = [S]B = R + [k]A,
  // so only canonical S < L enforcement rejects it)
  let l_le = @crypto.hex_to_bytes(
    "edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010",
  )
  let s2_bytes = sig2[32:64].to_owned()
  let s2_malleated = add_le_32(s2_bytes, l_le)
  let malleated_buf = Array::make(64, b'\x00')
  for i in 0..<32 {
    malleated_buf[i] = sig2[i]
    malleated_buf[32 + i] = s2_malleated[i]
  }
  assert_false(
    @crypto.ed25519_verify(pk2, msg2, Bytes::from_array(malleated_buf[:])),
  )

  // S == L exact boundary
  let s_eq_l = Array::make(64, b'\x00')
  for i in 0..<32 {
    s_eq_l[i] = sig1[i]
    s_eq_l[32 + i] = l_le[i]
  }
  assert_false(@crypto.ed25519_verify(pk1, b"", Bytes::from_array(s_eq_l[:])))

  // Non-canonical y >= p (y = p = 2^255 - 19) in public key and R
  let non_canon_y = @crypto.hex_to_bytes(
    "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
  )
  assert_false(@crypto.ed25519_verify(non_canon_y, b"", sig1))
  let bad_r_sig = Array::make(64, b'\x00')
  for i in 0..<32 {
    bad_r_sig[i] = non_canon_y[i]
    bad_r_sig[32 + i] = sig1[32 + i]
  }
  assert_false(
    @crypto.ed25519_verify(pk1, b"", Bytes::from_array(bad_r_sig[:])),
  )

  // Invalid point encoding: x = 0 with sign bit x_0 = 1 (y = 1, bit 255 = 1)
  let neg_zero_x = @crypto.hex_to_bytes(
    "0100000000000000000000000000000000000000000000000000000000000080",
  )
  assert_false(@crypto.ed25519_verify(neg_zero_x, b"", sig1))

  // Wrong key / signature lengths
  assert_false(@crypto.ed25519_verify(b"", b"", sig1))
  assert_false(@crypto.ed25519_verify(Bytes::make(31, b'\x00'), b"", sig1))
  assert_false(@crypto.ed25519_verify(Bytes::make(33, b'\x00'), b"", sig1))
  assert_false(@crypto.ed25519_verify(pk1, b"", b""))
  assert_false(@crypto.ed25519_verify(pk1, b"", Bytes::make(63, b'\x00')))
  assert_false(@crypto.ed25519_verify(pk1, b"", Bytes::make(65, b'\x00')))

  // ed25519_verify_or_raise helper contract
  @crypto.ed25519_verify_or_raise(pk1, b"", sig1)
  let bad_key_res : Result[Unit, @crypto.CryptoError] = Ok(
    @crypto.ed25519_verify_or_raise(b"short", b"", sig1),
  ) catch {
    e => Err(e)
  }
  assert_eq(bad_key_res, Err(@crypto.CryptoError::InvalidKeyLength))
  let bad_sig_res : Result[Unit, @crypto.CryptoError] = Ok(
    @crypto.ed25519_verify_or_raise(pk1, b"", b"short"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_sig_res is Err(@crypto.CryptoError::InvalidParameter(_)))
  let auth_fail_res : Result[Unit, @crypto.CryptoError] = Ok(
    @crypto.ed25519_verify_or_raise(pk1, b"tamper", sig1),
  ) catch {
    e => Err(e)
  }
  assert_eq(auth_fail_res, Err(@crypto.CryptoError::AuthenticationFailed))
}
