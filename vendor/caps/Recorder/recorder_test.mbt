///|
fn read_u16_le(b : Bytes, off : Int32) -> Int32 {
  (b[off].to_int() & 0xFF) | ((b[off + 1].to_int() & 0xFF) << 8)
}

///|
fn read_u32_le(b : Bytes, off : Int32) -> Int32 {
  (b[off].to_int() & 0xFF) |
  ((b[off + 1].to_int() & 0xFF) << 8) |
  ((b[off + 2].to_int() & 0xFF) << 16) |
  ((b[off + 3].to_int() & 0xFF) << 24)
}

///|
fn concat_bytes(a : Bytes, b : Bytes) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < a.length(); i = i + 1 {
    out.push(a[i])
  }
  for i = 0; i < b.length(); i = i + 1 {
    out.push(b[i])
  }
  Bytes::from_array(out)
}

///|
struct MinimalRecorderDriver {
  tag : Int32
}

///|
impl @recorder.RecorderDriver for MinimalRecorderDriver

///|
test "build_wav_header writes exact 44-byte RIFF/WAVE PCM header" {
  // 48 kHz, stereo, 16-bit PCM -> block_align = 4, byte_rate = 192000
  let spec = @recorder.WavSpec::new(
    sample_rate=48000,
    channels=2,
    bits_per_sample=16,
  )
  assert_true(spec.is_valid())
  assert_eq(spec.block_align(), 4)
  assert_eq(spec.byte_rate(), 192000)

  let data_bytes = 96000
  let hdr = @recorder.build_wav_header(spec, data_bytes)
  assert_eq(hdr.length(), 44)

  // Magic tags: "RIFF", "WAVE", "fmt ", "data"
  assert_eq(hdr[0], b'R')
  assert_eq(hdr[1], b'I')
  assert_eq(hdr[2], b'F')
  assert_eq(hdr[3], b'F')
  assert_eq(read_u32_le(hdr, 4), 36 + data_bytes)
  assert_eq(hdr[8], b'W')
  assert_eq(hdr[9], b'A')
  assert_eq(hdr[10], b'V')
  assert_eq(hdr[11], b'E')
  assert_eq(hdr[12], b'f')
  assert_eq(hdr[13], b'm')
  assert_eq(hdr[14], b't')
  assert_eq(hdr[15], b' ')
  // PCM subchunk1 fields
  assert_eq(read_u32_le(hdr, 16), 16)
  assert_eq(read_u16_le(hdr, 20), 1)
  assert_eq(read_u16_le(hdr, 22), 2)
  assert_eq(read_u32_le(hdr, 24), 48000)
  assert_eq(read_u32_le(hdr, 28), 192000)
  assert_eq(read_u16_le(hdr, 32), 4)
  assert_eq(read_u16_le(hdr, 34), 16)
  // "data" subchunk
  assert_eq(hdr[36], b'd')
  assert_eq(hdr[37], b'a')
  assert_eq(hdr[38], b't')
  assert_eq(hdr[39], b'a')
  assert_eq(read_u32_le(hdr, 40), data_bytes)

  // Negative data_bytes clamps to 0
  let zero_hdr = @recorder.build_wav_header(spec, -50)
  assert_eq(read_u32_le(zero_hdr, 4), 36)
  assert_eq(read_u32_le(zero_hdr, 40), 0)
}

///|
test "repair_wav_header patches crash-interrupted standard and extra-chunk WAV buffers" {
  let spec = @recorder.WavSpec::new(
    sample_rate=44100,
    channels=1,
    bits_per_sample=16,
  )
  // Crash scenario: placeholder header written with 0 data_bytes, then 16 bytes of PCM streamed
  let placeholder = @recorder.build_wav_header(spec, 0)
  let pcm = Bytes::makei(16, fn(i) { ((i + 1) * 7).to_byte() })
  let crashed = concat_bytes(placeholder, pcm)
  assert_eq(crashed.length(), 60)
  assert_eq(read_u32_le(crashed, 4), 36)
  assert_eq(read_u32_le(crashed, 40), 0)

  let repaired = @recorder.repair_wav_header(crashed)
  assert_eq(repaired.length(), 60)
  // RIFF ChunkSize = 60 - 8 = 52; data Subchunk2Size = 60 - 44 = 16
  assert_eq(read_u32_le(repaired, 4), 52)
  assert_eq(read_u32_le(repaired, 40), 16)
  // PCM payload preserved verbatim
  for i = 0; i < 16; i = i + 1 {
    assert_eq(repaired[44 + i], pcm[i])
  }

  // Extra chunk before "data" (e.g. JUNK chunk of 4 bytes)
  let extra : Array[Byte] = []
  for i = 0; i < 36; i = i + 1 {
    extra.push(placeholder[i])
  }
  // JUNK chunk: 4-byte ID + 4-byte size (4) + 4 bytes payload = 12 bytes
  extra.push(b'J')
  extra.push(b'U')
  extra.push(b'N')
  extra.push(b'K')
  extra.push(b'\x04')
  extra.push(b'\x00')
  extra.push(b'\x00')
  extra.push(b'\x00')
  extra.push(b'\xAA')
  extra.push(b'\xBB')
  extra.push(b'\xCC')
  extra.push(b'\xDD')
  // data chunk header with stale size 0 at offset 48, followed by 8 PCM bytes
  extra.push(b'd')
  extra.push(b'a')
  extra.push(b't')
  extra.push(b'a')
  extra.push(b'\x00')
  extra.push(b'\x00')
  extra.push(b'\x00')
  extra.push(b'\x00')
  for i = 0; i < 8; i = i + 1 {
    extra.push((i + 1).to_byte())
  }
  let extra_repaired = @recorder.repair_wav_header(Bytes::from_array(extra))
  assert_eq(extra_repaired.length(), 64)
  assert_eq(read_u32_le(extra_repaired, 4), 56)
  assert_eq(read_u32_le(extra_repaired, 52), 8)

  // Non-WAV and truncated inputs return unchanged without panicking
  assert_eq(@recorder.repair_wav_header(b"NOT_A_WAV"), b"NOT_A_WAV")
  let bad_magic = Bytes::makei(48, fn(_) { b'X' })
  assert_eq(@recorder.repair_wav_header(bad_magic), bad_magic)
}

///|
test "RecorderHost crash-safe audio recording lifecycle" {
  let drv = @recorder.MemoryRecorderDriver::new(clock_ms=5000L)
  let host = @recorder.RecorderHost::new(drv)
  assert_eq(host.audio_recording_state(), @recorder.AudioRecordingState::Idle)

  // 16 kHz mono 16-bit -> 32,000 bytes/sec -> 16,000 bytes = 500 ms
  let spec = @recorder.AudioRecordingSpec::new(
    "/tmp/voice_note.wav",
    wav_spec=@recorder.WavSpec::new(
      sample_rate=16000,
      channels=1,
      bits_per_sample=16,
    ),
  )
  assert_eq(host.start_audio_recording(spec), Ok(()))
  // Second concurrent start fails
  assert_true(host.start_audio_recording(spec) is Err(_))

  let chunk = Bytes::makei(16000, fn(i) { (i & 0xFF).to_byte() })
  assert_true(drv.append_audio_pcm(chunk))
  assert_eq(
    host.audio_recording_state(),
    @recorder.AudioRecordingState::Recording(
      output_path="/tmp/voice_note.wav",
      started_at_ms=5000L,
      bytes_written=16000L,
    ),
  )

  // In-flight file has placeholder 0 size, repairable on crash
  match drv.in_flight_wav_bytes() {
    Some(inflight) => {
      assert_eq(read_u32_le(inflight, 40), 0)
      let recovered = @recorder.repair_wav_header(inflight)
      assert_eq(read_u32_le(recovered, 4), 16036)
      assert_eq(read_u32_le(recovered, 40), 16000)
    }
    None => fail("expected in-flight wav bytes")
  }

  // Normal stop repairs header & updates state
  match host.stop_audio_recording() {
    Ok(sum) => {
      assert_eq(sum.output_path, "/tmp/voice_note.wav")
      assert_eq(sum.bytes_written, 16000L)
      assert_eq(sum.duration_ms, 500L)
    }
    Err(e) => fail("unexpected stop error: \{e}")
  }
  match drv.recorded_wav_bytes("/tmp/voice_note.wav") {
    Some(final_wav) => {
      assert_eq(final_wav.length(), 16044)
      assert_eq(read_u32_le(final_wav, 4), 16036)
      assert_eq(read_u32_le(final_wav, 40), 16000)
    }
    None => fail("expected finalized wav bytes")
  }
  assert_true(host.stop_audio_recording() is Err(_))
}

///|
test "RecorderHost offscreen UI-to-Video exporter, validation, defaults, and JSON dispatch" {
  let drv = @recorder.MemoryRecorderDriver::new()
  let host = @recorder.RecorderHost::new(drv)

  let spec : @recorder.VideoExportSpec = {
    output_path: "/tmp/render.mp4",
    width: 4,
    height: 2,
    fps: 30,
    codec: @recorder.VideoCodec::Hevc,
    bitrate_kbps: 4500,
    sample_rate: Some(48000),
    channels: Some(2),
  }
  let sid = match host.begin_video_export(spec) {
    Ok(id) => id
    Err(e) => fail("unexpected begin_video_export error: \{e}")
  }
  assert_eq(sid.value(), 1L)

  // Wrong RGBA frame byte length rejected (expected 4 * 2 * 4 = 32)
  assert_true(host.write_video_rgba_frame(sid, b"short", 0L) is Err(_))

  let frame = Bytes::makei(32, fn(i) { i.to_byte() })
  assert_eq(host.write_video_rgba_frame(sid, frame, 0L), Ok(()))
  assert_eq(host.write_video_rgba_frame(sid, frame, 33L), Ok(()))
  assert_eq(host.write_video_rgba_frame(sid, frame, 66L), Ok(()))
  // Out-of-order PTS rejected
  assert_true(host.write_video_rgba_frame(sid, frame, 10L) is Err(_))

  let pcm = Bytes::makei(128, fn(_) { b'\x00' })
  assert_eq(host.write_video_pcm_chunk(sid, pcm, 0L), Ok(()))
  assert_eq(host.write_video_pcm_chunk(sid, pcm, 50L), Ok(()))

  match host.finish_video_export(sid) {
    Ok(sum) => {
      assert_eq(sum.output_path, "/tmp/render.mp4")
      assert_eq(sum.width, 4)
      assert_eq(sum.height, 2)
      assert_eq(sum.fps, 30)
      assert_eq(sum.codec, @recorder.VideoCodec::Hevc)
      assert_eq(sum.frame_count, 3)
      assert_eq(sum.audio_chunk_count, 2)
      assert_eq(sum.total_video_bytes, 96L)
      assert_eq(sum.total_audio_bytes, 256L)
      assert_eq(sum.duration_ms, 100L)
    }
    Err(e) => fail("unexpected finish_video_export error: \{e}")
  }
  // Subsequent writes or double finish rejected
  assert_true(host.write_video_rgba_frame(sid, frame, 100L) is Err(_))
  assert_true(host.finish_video_export(sid) is Err(_))

  // Video-only session rejects PCM chunks
  let video_only_sid = match
    host.begin_video_export({ ..spec, sample_rate: None, channels: None, }) {
    Ok(id) => id
    Err(e) => fail("unexpected video-only begin error: \{e}")
  }
  assert_true(host.write_video_pcm_chunk(video_only_sid, pcm, 0L) is Err(_))
  assert_true(host.finish_video_export(video_only_sid) is Ok(_))

  // Minimal driver defaults
  let min_drv : MinimalRecorderDriver = { tag: 3, }
  let min_host = @recorder.RecorderHost::new_dyn(min_drv)
  assert_eq(min_drv.tag, 3)
  assert_eq(
    min_host.audio_recording_state(),
    @recorder.AudioRecordingState::Idle,
  )
  assert_true(min_host.begin_video_export(spec) is Err(_))

  // JSON op dispatch roundtrip
  let idle_res = host.dispatch_op("{\"op\":\"audioRecordingState\"}")
  assert_true(idle_res.contains("\"idle\""))
  let start_res = host.dispatch_op(
    "{\"op\":\"startAudioRecording\",\"output_path\":\"/tmp/j.wav\",\"sample_rate\":44100,\"channels\":1,\"bits_per_sample\":16}",
  )
  assert_true(start_res.contains("\"ok\":true"))
  let rec_res = host.dispatch_op("{\"op\":\"audioRecordingState\"}")
  assert_true(rec_res.contains("\"recording\""))
  let stop_res = host.dispatch_op("{\"op\":\"stopAudioRecording\"}")
  assert_true(stop_res.contains("\"ok\":true"))
  let st_res = host.dispatch_op("{\"op\":\"audioRecordingState\"}")
  assert_true(st_res.contains("\"stopped\""))
  let begin_res = host.dispatch_op(
    "{\"op\":\"beginVideoExport\",\"output_path\":\"/tmp/j.mov\",\"width\":1280,\"height\":720,\"fps\":60,\"codec\":\"prores\",\"bitrate_kbps\":12000}",
  )
  assert_true(begin_res.contains("\"ok\":true"))
  let fin_res = host.dispatch_op(
    "{\"op\":\"finishVideoExport\",\"session_id\":3}",
  )
  assert_true(fin_res.contains("\"prores\""))
}
