///|
/// The caps adapter against the headless `MemoryAudioGraphDriver`:
/// PCM upload, one-shot play, master volume, pump and stop all map
/// onto graph calls without audio hardware.
#cfg(target = "native")
test "caps adapter drives the memory graph driver" {
  let driver = Driver::new(@caps_audio.MemoryAudioGraphDriver::new())
  let pcm : @audio.Pcm = {
    samples: FixedArray::make(4800, Float::from_double(0.1)),
    rate: 48000,
    channels: 1,
  }
  let sound = driver.create_pcm(pcm)
  assert_true(sound.index() >= 0)
  let voice = driver.play(sound, volume=0.5, pitch=1.0, pan=0.0)
  assert_true(voice.index() >= 0)
  driver.set_master_volume(0.8)
  driver.pump()
  driver.stop(voice)
}

///|
/// Hand-rolled minimal WAV: RIFF/WAVE, PCM16 mono at 48 kHz, `frames`
/// frames cycling an 8-step sine approximation.
fn sine_wav_bytes(frames : Int32) -> Bytes {
  let rate = 48000
  let data_bytes = frames * 2
  let bytes : Array[Byte] = []
  for b in [b'R', b'I', b'F', b'F'] {
    bytes.push(b)
  }
  let riff_size = (36 + data_bytes).reinterpret_as_uint()
  bytes.push((riff_size & 0xFFU).to_byte())
  bytes.push(((riff_size >> 8) & 0xFFU).to_byte())
  bytes.push(((riff_size >> 16) & 0xFFU).to_byte())
  bytes.push(((riff_size >> 24) & 0xFFU).to_byte())
  for b in [b'W', b'A', b'V', b'E', b'f', b'm', b't', b' '] {
    bytes.push(b)
  }
  let fmt_size = 16U
  bytes.push((fmt_size & 0xFFU).to_byte())
  bytes.push(((fmt_size >> 8) & 0xFFU).to_byte())
  bytes.push(0U.to_byte())
  bytes.push(0U.to_byte())
  let audio_format = 1U
  bytes.push((audio_format & 0xFFU).to_byte())
  bytes.push(((audio_format >> 8) & 0xFFU).to_byte())
  let channels = 1U
  bytes.push((channels & 0xFFU).to_byte())
  bytes.push(((channels >> 8) & 0xFFU).to_byte())
  let rate_u = rate.reinterpret_as_uint()
  bytes.push((rate_u & 0xFFU).to_byte())
  bytes.push(((rate_u >> 8) & 0xFFU).to_byte())
  bytes.push(((rate_u >> 16) & 0xFFU).to_byte())
  bytes.push(((rate_u >> 24) & 0xFFU).to_byte())
  let byte_rate = (rate * 2).reinterpret_as_uint()
  bytes.push((byte_rate & 0xFFU).to_byte())
  bytes.push(((byte_rate >> 8) & 0xFFU).to_byte())
  bytes.push(((byte_rate >> 16) & 0xFFU).to_byte())
  bytes.push(((byte_rate >> 24) & 0xFFU).to_byte())
  let block_align = 2U
  bytes.push((block_align & 0xFFU).to_byte())
  bytes.push(((block_align >> 8) & 0xFFU).to_byte())
  let bits = 16U
  bytes.push((bits & 0xFFU).to_byte())
  bytes.push(((bits >> 8) & 0xFFU).to_byte())
  for b in [b'd', b'a', b't', b'a'] {
    bytes.push(b)
  }
  let data_size = data_bytes.reinterpret_as_uint()
  bytes.push((data_size & 0xFFU).to_byte())
  bytes.push(((data_size >> 8) & 0xFFU).to_byte())
  bytes.push(((data_size >> 16) & 0xFFU).to_byte())
  bytes.push(((data_size >> 24) & 0xFFU).to_byte())
  // One sine period (8 steps), as PCM16 bit patterns in Int32.
  let cycle : Array[Int32] = [
    0,
    23170,
    32767,
    23170,
    0,
    42366,
    32769,
    42366,
  ]
  for i in 0..<frames {
    let s = cycle[i % 8]
    bytes.push((s & 0xFF).to_byte())
    bytes.push(((s >> 8) & 0xFF).to_byte())
  }
  Bytes::from_array(bytes)
}

///|
/// Portable encoded-decode path via the memory driver. Its
/// `decode_audio_to_buffer` is a stub: it returns success (`0`)
/// without registering a buffer, so the probed `SoundInfo` has zero
/// frames and `play` returns an invalid voice (mirroring upstream
/// `NativeAudio::play` for empty sounds) instead of panicking. The
/// macOS roundtrip below covers real decoding.
#cfg(target = "native")
test "caps adapter create_from_encoded maps the memory stub handle" {
  let driver = Driver::new(@caps_audio.MemoryAudioGraphDriver::new())
  let sound = driver.create_from_encoded(sine_wav_bytes(480))
  assert_true(sound.index() >= 0)
  match driver.sounds.get(sound) {
    Some(info) => assert_true(info.frames == 0)
    None => assert_true(false)
  }
  let voice = driver.play(sound)
  assert_true(voice.index() < 0)
  driver.pump()
  driver.stop(voice)
}

///|
/// macOS roundtrip: hand-rolled WAV -> `create_from_encoded` ->
/// `play`. The real `WebAudioGraphDriver` (default WAV codec)
/// registers a buffer, so the probed info has frames > 0, a
/// positive duration, and `play` yields a valid voice. This is
/// the backend difference the memory stub above cannot cover.
#cfg(target = "native")
test "caps adapter create_from_encoded macOS WAV roundtrip" {
  let driver = Driver::new_macos()
  let sound = driver.create_from_encoded(sine_wav_bytes(4800))
  assert_true(sound.index() >= 0)
  match driver.sounds.get(sound) {
    Some(info) => {
      assert_true(info.frames > 0)
      assert_true(info.rate > 0)
      assert_true(info.channels >= 1)
      assert_true(info.duration() > 0.0)
    }
    None => assert_true(false)
  }
  let voice = driver.play(sound, volume=0.5, pitch=1.0, pan=0.0)
  assert_true(voice.index() >= 0)
  driver.pump()
  driver.stop(voice)
}
