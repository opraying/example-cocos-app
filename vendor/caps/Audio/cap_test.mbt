///|
fn f64_le_bytes(vals : Array[Double]) -> Bytes {
  let arr : Array[Byte] = Array::make(vals.length() * 8, b'\x00')
  for i, v in vals {
    let bits = v.reinterpret_as_uint64()
    let base = i * 8
    arr[base] = bits.land(0xffUL).to_int().to_byte()
    arr[base + 1] = (bits >> 8).land(0xffUL).to_int().to_byte()
    arr[base + 2] = (bits >> 16).land(0xffUL).to_int().to_byte()
    arr[base + 3] = (bits >> 24).land(0xffUL).to_int().to_byte()
    arr[base + 4] = (bits >> 32).land(0xffUL).to_int().to_byte()
    arr[base + 5] = (bits >> 40).land(0xffUL).to_int().to_byte()
    arr[base + 6] = (bits >> 48).land(0xffUL).to_int().to_byte()
    arr[base + 7] = (bits >> 56).land(0xffUL).to_int().to_byte()
  }
  Bytes::from_array(arr[:])
}

///|
test "audio_cap_mount serves offline DSP, commitBatch, PCM streams, and reload teardown" {
  let perms = @permissions.MemoryPermissionDriver::new()
  perms.set_status(@permissions.Microphone, @permissions.Denied)
  let mount = @audio.audio_cap_mount(permission_driver=Some(perms))
  let inst = mount.instance()
  assert_true(
    inst.dispatch("openInputStream", [Number(48000.0), Number(1.0)])
    is Err({ code: Denied, .. }),
  )

  let ctx = match
    inst.dispatch("createContext", [Number(48000.0), Number(1.0), Number(512.0)]) {
    Ok(Int(id)) => {
      assert_true(id > 0)
      id
    }
    _ => fail("expected audio context id")
  }
  let dst = match
    inst.dispatch("destinationNodeId", [Number(ctx.to_double())]) {
    Ok(Int(id)) => id
    _ => fail("expected destination node id")
  }
  let osc = match
    inst.dispatch("createNode", [
      Number(ctx.to_double()),
      Number(2.0),
      Number(440.0),
      Number(0.0 / 0.0),
      Str("sine"),
    ]) {
    Ok(Int(id)) => id
    _ => fail("expected osc node id")
  }
  let gain = match
    inst.dispatch("createNode", [
      Number(ctx.to_double()),
      Number(1.0),
      Number(0.25),
    ]) {
    Ok(Int(id)) => id
    _ => fail("expected gain node id")
  }
  let batch = f64_le_bytes([
    1.0,
    ctx.to_double(),
    osc.to_double(),
    gain.to_double(),
    0.0,
    0.0,
    1.0,
    ctx.to_double(),
    gain.to_double(),
    dst.to_double(),
    0.0,
    0.0,
    5.0,
    ctx.to_double(),
    osc.to_double(),
    0.0,
    0.0,
    -1.0,
  ])
  assert_eq(inst.dispatch("commitBatch", [Bytes(batch)]), Ok(Int(3)))
  match
    inst.dispatch("renderOfflineF32", [Number(ctx.to_double()), Number(256.0)]) {
    Ok(Bytes(b)) => assert_eq(b.length(), 256 * 4)
    _ => fail("expected rendered f32 buffer")
  }

  let sh = match inst.dispatch("createStream", [Number(48000.0), Number(2.0)]) {
    Ok(Int(id)) => {
      assert_true(id > 0)
      id
    }
    _ => fail("expected pcm stream handle")
  }
  assert_eq(
    inst.dispatch("writePcm", [
      Number(sh.to_double()),
      Bytes(Bytes::make(16, b'\x00')),
    ]),
    Ok(Int(4)),
  )
  assert_eq(inst.dispatch("endStream", [Number(sh.to_double())]), Ok(Void))
  assert_eq(inst.dispatch("poll", []), Ok(Str("{\"t\":\"ended\",\"h\":1}")))
  assert_eq(inst.dispatch("poll", []), Ok(Null))

  inst.reload()
  assert_eq(inst.dispatch("getState", [Number(ctx.to_double())]), Ok(Int(-1)))
  inst.close()
}
