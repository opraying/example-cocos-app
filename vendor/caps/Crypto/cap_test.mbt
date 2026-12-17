///|
test "crypto_cap_mount serves sha256Hex (Bytes/Str), CSPRNG, dispatch, and resets on reload" {
  let mount = @crypto.crypto_cap_mount(
    driver=Some(@crypto.MemoryCryptoDriver::new(seed=77UL)),
  )
  let inst = mount.instance()
  assert_eq(
    inst.dispatch("sha256Hex", [Str("abc")]),
    Ok(Str("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")),
  )
  assert_eq(
    inst.dispatch("sha256Hex", [Bytes(b"abc")]),
    Ok(Str("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")),
  )
  assert_true(
    inst.dispatch("sha256Hex", [Number(1.0)]) is Err({ code: BadArgs, .. }),
  )
  match inst.dispatch("randomBytes", [Number(16.0)]) {
    Ok(Bytes(b)) => assert_eq(b.length(), 16)
    _ => fail("expected 16 random bytes")
  }
  match inst.dispatch("randomUUID", []) {
    Ok(Str(u)) => assert_eq(u.length(), 36)
    _ => fail("expected UUID string")
  }
  let gen = "{\"op\":\"generateKey\",\"algorithm\":\"AES-GCM\",\"length\":256,\"extractable\":false,\"usages\":[\"encrypt\",\"decrypt\"]}"
  assert_true(inst.dispatch("dispatch", [Str(gen)]) is Ok(Bytes(_)))
  match inst.dispatch("lastMetaJson", []) {
    Ok(Str(meta)) => assert_true(meta.contains("\"keyId\":1"))
    _ => fail("expected keyId metadata")
  }
  assert_eq(inst.host().session().key_count(), 1)
  inst.reload()
  assert_eq(inst.host().session().key_count(), 0)
  assert_eq(inst.dispatch("lastMetaJson", []), Ok(Str("")))
  inst.close()
}
