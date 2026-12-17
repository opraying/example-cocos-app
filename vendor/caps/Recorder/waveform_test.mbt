///|
fn wf_u16(b : Bytes, off : Int32) -> Int32 {
  (b[off].to_int() & 0xFF) | ((b[off + 1].to_int() & 0xFF) << 8)
}

///|
fn wf_u32(b : Bytes, off : Int32) -> Int32 {
  wf_u16(b, off) | (wf_u16(b, off + 2) << 16)
}

///|
fn pcm16_bytes(samples : Array[Int32]) -> Bytes {
  let out : Array[Byte] = []
  for s in samples {
    let u = if s < 0 { s + 65536 } else { s }
    out.push((u & 0xFF).to_byte())
    out.push(((u >> 8) & 0xFF).to_byte())
  }
  Bytes::from_array(out)
}

///|
test "waveform: float32 wav header layout" {
  let h = @recorder.build_wav_float32_header(48000, 2, 1000)
  assert_eq(h.length(), 44)
  assert_eq(h[0], b'R')
  assert_eq(h[3], b'F')
  assert_eq(h[8], b'W')
  assert_eq(h[11], b'E')
  assert_eq(h[12], b'f')
  assert_eq(h[15], b' ')
  assert_eq(wf_u32(h, 4), 36 + 1000 * 2 * 4)
  assert_eq(wf_u32(h, 16), 16)
  assert_eq(wf_u16(h, 20), 3)
  assert_eq(wf_u16(h, 22), 2)
  assert_eq(wf_u32(h, 24), 48000)
  assert_eq(wf_u32(h, 28), 48000 * 2 * 4)
  assert_eq(wf_u16(h, 32), 8)
  assert_eq(wf_u16(h, 34), 32)
  assert_eq(h[36], b'd')
  assert_eq(h[39], b'a')
  assert_eq(wf_u32(h, 40), 8000)
}

///|
test "waveform: float32 header clamps invalid arguments and saturates sizes" {
  let h = @recorder.build_wav_float32_header(0, 0, -5)
  assert_eq(wf_u32(h, 24), 1)
  assert_eq(wf_u16(h, 22), 1)
  assert_eq(wf_u32(h, 40), 0)
  assert_eq(wf_u32(h, 4), 36)
  // 2_000_000_000 frames * 8 channels * 4 bytes overflows u32 -> saturates.
  let big = @recorder.build_wav_float32_header(44100, 8, 2000000000)
  assert_eq(wf_u32(big, 40), -1)
  assert_eq(wf_u32(big, 4), -1)
  assert_eq(big.length(), 44)
}

///|
test "waveform: pcm16 mono peaks with exact buckets" {
  let pcm = pcm16_bytes([0, 16384, -16384, 32767, -32768, 0, 8192, -8192])
  let b = @recorder.compute_waveform_peaks_pcm16(pcm, 1, 4)
  assert_eq(b.length(), 4)
  assert_eq(b[0].min, 0.0)
  assert_eq(b[0].max, 0.5)
  assert_eq(b[1].min, -0.5)
  assert_eq(b[1].max, 32767.0 / 32768.0)
  assert_eq(b[2].min, -1.0)
  assert_eq(b[2].max, 0.0)
  assert_true((b[2].rms - 0.7071067811865476).abs() < 1.0e-12)
  assert_eq(b[3].min, -0.25)
  assert_eq(b[3].max, 0.25)
  assert_eq(b[3].rms, 0.25)
}

///|
test "waveform: pcm16 stereo is averaged and partial frames ignored" {
  // frames: (16384, 0) -> 0.25 ; (-16384, -16384) -> -0.5 ; trailing odd bytes
  let base = pcm16_bytes([16384, 0, -16384, -16384])
  let bytes = Bytes::from_array([..base, 0x7F])
  let b = @recorder.compute_waveform_peaks_pcm16(bytes, 2, 2)
  assert_eq(b.length(), 2)
  assert_eq(b[0].min, 0.25)
  assert_eq(b[0].max, 0.25)
  assert_eq(b[1].min, -0.5)
  assert_eq(b[1].max, -0.5)
  assert_eq(b[1].rms, 0.5)
}

///|
test "waveform: pcm16 edge cases" {
  assert_eq(@recorder.compute_waveform_peaks_pcm16(b"", 1, 0).length(), 0)
  assert_eq(@recorder.compute_waveform_peaks_pcm16(b"", 1, -3).length(), 0)
  let empty = @recorder.compute_waveform_peaks_pcm16(b"", 2, 3)
  assert_eq(empty.length(), 3)
  assert_eq(empty[0], { min: 0.0, max: 0.0, rms: 0.0, })
  // Fewer frames than buckets: every bucket still sees at least one sample.
  let few = @recorder.compute_waveform_peaks_pcm16(
    pcm16_bytes([16384, -16384]),
    1,
    5,
  )
  assert_eq(few.length(), 5)
  for bk in few {
    assert_true(bk.max >= bk.min)
    assert_true(bk.rms > 0.0)
  }
  // channels < 1 is treated as mono.
  let mono = @recorder.compute_waveform_peaks_pcm16(pcm16_bytes([8192]), 0, 1)
  assert_eq(mono[0].max, 0.25)
}

///|
test "waveform: f32 peaks min max rms and non-finite handling" {
  let b = @recorder.compute_waveform_peaks_f32(
    [0.5, -0.5, 1.0, 0.0, 0.25, -0.75],
    3,
  )
  assert_eq(b.length(), 3)
  assert_eq(b[0], { min: -0.5, max: 0.5, rms: 0.5, })
  assert_eq(b[1].min, 0.0)
  assert_eq(b[1].max, 1.0)
  assert_eq(b[1].rms, (0.5 : Double).sqrt())
  assert_eq(b[2].min, -0.75)
  assert_eq(b[2].max, 0.25)
  let nan = @recorder.compute_waveform_peaks_f32([0.0 / 0.0, 2.0], 1)
  assert_eq(nan[0].min, 0.0)
  assert_eq(nan[0].max, 2.0)
  assert_eq(@recorder.compute_waveform_peaks_f32([], 0).length(), 0)
  assert_eq(@recorder.compute_waveform_peaks_f32([], 2).length(), 2)
  // One bucket spans the whole signal.
  let one = @recorder.compute_waveform_peaks_f32([1.0, -1.0, 1.0, -1.0], 1)
  assert_eq(one[0], { min: -1.0, max: 1.0, rms: 1.0, })
}
