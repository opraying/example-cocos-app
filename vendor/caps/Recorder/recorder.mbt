///|
/// Portable Crash-Safe WAV Audio Recorder and Remotion-style Offscreen
/// UI-to-Video Exporter capability (`supported_targets = "native+js"`, 0 C stubs).
///
/// Includes pure RIFF/WAVE PCM header generation (`build_wav_header`) and
/// crash-safe header repair (`repair_wav_header`) for streaming PCM captures.

///|
/// Linear PCM WAV audio format specification.
#derive(Eq, Debug)
pub(all) struct WavSpec {
  sample_rate : Int32
  channels : Int32
  bits_per_sample : Int32
}

///|
/// Creates a `WavSpec` with standard 44.1 kHz, mono, 16-bit PCM defaults.
pub fn WavSpec::new(
  sample_rate~ : Int32 = 44100,
  channels~ : Int32 = 1,
  bits_per_sample~ : Int32 = 16,
) -> WavSpec {
  { sample_rate, channels, bits_per_sample, }
}

///|
/// Returns `true` when sample rate, channel count, and bit depth are valid PCM values.
pub fn WavSpec::is_valid(self : WavSpec) -> Bool {
  self.sample_rate > 0 &&
  self.channels > 0 &&
  self.channels <= 16 &&
  (
    self.bits_per_sample == 8 ||
    self.bits_per_sample == 16 ||
    self.bits_per_sample == 24 ||
    self.bits_per_sample == 32
  )
}

///|
/// Bytes per multi-channel PCM sample frame (`channels * (bits_per_sample / 8)`).
pub fn WavSpec::block_align(self : WavSpec) -> Int32 {
  self.channels * (self.bits_per_sample / 8)
}

///|
/// Streaming byte rate (`sample_rate * block_align`).
pub fn WavSpec::byte_rate(self : WavSpec) -> Int32 {
  self.sample_rate * self.block_align()
}

///|
fn push_u16_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
}

///|
fn push_u32_le(out : Array[Byte], v : Int32) -> Unit {
  out.push((v & 0xFF).to_byte())
  out.push(((v >> 8) & 0xFF).to_byte())
  out.push(((v >> 16) & 0xFF).to_byte())
  out.push(((v >> 24) & 0xFF).to_byte())
}

///|
fn put_u32_le(buf : Array[Byte], offset : Int32, v : Int32) -> Unit {
  buf[offset] = (v & 0xFF).to_byte()
  buf[offset + 1] = ((v >> 8) & 0xFF).to_byte()
  buf[offset + 2] = ((v >> 16) & 0xFF).to_byte()
  buf[offset + 3] = ((v >> 24) & 0xFF).to_byte()
}

///|
fn read_u32_le_i64(bytes : Bytes, offset : Int32) -> Int64 {
  let b0 = bytes[offset].to_int().to_int64() & 0xFFL
  let b1 = bytes[offset + 1].to_int().to_int64() & 0xFFL
  let b2 = bytes[offset + 2].to_int().to_int64() & 0xFFL
  let b3 = bytes[offset + 3].to_int().to_int64() & 0xFFL
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn bytes_match_at(bytes : Bytes, offset : Int32, magic : Bytes) -> Bool {
  let mlen = magic.length()
  if offset < 0 || offset + mlen > bytes.length() {
    return false
  }
  for i = 0; i < mlen; i = i + 1 {
    if bytes[offset + i] != magic[i] {
      return false
    }
  }
  true
}

///|
/// Builds a standard 44-byte RIFF/WAVE PCM header for `spec` and `data_bytes`.
///
/// Negative `data_bytes` values are clamped to `0` (useful as a crash-safe
/// initial placeholder header before streaming PCM samples to disk).
pub fn build_wav_header(spec : WavSpec, data_bytes : Int32) -> Bytes {
  let safe_data = if data_bytes < 0 { 0 } else { data_bytes }
  let riff_chunk_size = 36 + safe_data
  let block_align = spec.block_align()
  let byte_rate = spec.byte_rate()
  let out : Array[Byte] = []
  // "RIFF"
  out.push(b'R')
  out.push(b'I')
  out.push(b'F')
  out.push(b'F')
  // ChunkSize = 36 + Subchunk2Size
  push_u32_le(out, riff_chunk_size)
  // "WAVE"
  out.push(b'W')
  out.push(b'A')
  out.push(b'V')
  out.push(b'E')
  // "fmt "
  out.push(b'f')
  out.push(b'm')
  out.push(b't')
  out.push(b' ')
  // Subchunk1Size = 16 (PCM)
  push_u32_le(out, 16)
  // AudioFormat = 1 (Linear PCM)
  push_u16_le(out, 1)
  // NumChannels
  push_u16_le(out, spec.channels)
  // SampleRate
  push_u32_le(out, spec.sample_rate)
  // ByteRate
  push_u32_le(out, byte_rate)
  // BlockAlign
  push_u16_le(out, block_align)
  // BitsPerSample
  push_u16_le(out, spec.bits_per_sample)
  // "data"
  out.push(b'd')
  out.push(b'a')
  out.push(b't')
  out.push(b'a')
  // Subchunk2Size = data_bytes
  push_u32_le(out, safe_data)
  Bytes::from_array(out)
}

///|
/// Repairs a crash-interrupted WAV buffer by patching the RIFF chunk size
/// (`total_len - 8`) and the `data` subchunk size (`total_len - (data_offset + 8)`)
/// from the actual byte length of `wav_bytes`.
///
/// If `wav_bytes` is shorter than 44 bytes or does not begin with a valid
/// `RIFF....WAVE` header, returns `wav_bytes` unmodified.
pub fn repair_wav_header(wav_bytes : Bytes) -> Bytes {
  let total_len = wav_bytes.length()
  if total_len < 44 ||
    !bytes_match_at(wav_bytes, 0, b"RIFF") ||
    !bytes_match_at(wav_bytes, 8, b"WAVE") {
    return wav_bytes
  }
  let out : Array[Byte] = Array::makei(total_len, fn(i) { wav_bytes[i] })
  // Patch RIFF chunk size at bytes 4..8
  put_u32_le(out, 4, total_len - 8)
  // Fast path: standard 44-byte PCM header has "data" at offset 36
  if bytes_match_at(wav_bytes, 36, b"data") {
    put_u32_le(out, 40, total_len - 44)
    return Bytes::from_array(out)
  }
  // General RIFF subchunk scan for WAV files containing extra chunks before "data"
  let total_len64 = total_len.to_int64()
  let mut pos : Int64 = 12L
  while pos + 8L <= total_len64 {
    let pos32 = pos.to_int()
    if bytes_match_at(wav_bytes, pos32, b"data") {
      put_u32_le(out, pos32 + 4, total_len - (pos32 + 8))
      break
    }
    let sub_size = read_u32_le_i64(wav_bytes, pos32 + 4)
    let padded = sub_size + (sub_size & 1L)
    let next_pos = pos + 8L + padded
    if next_pos <= pos || next_pos > total_len64 {
      break
    }
    pos = next_pos
  }
  Bytes::from_array(out)
}

///|
/// Configuration for starting a crash-safe audio recording session.
#derive(Eq, Debug)
pub(all) struct AudioRecordingSpec {
  output_path : String
  wav_spec : WavSpec
  flush_interval_ms : Int32
}

///|
/// Creates an `AudioRecordingSpec` with sensible defaults.
pub fn AudioRecordingSpec::new(
  output_path : String,
  wav_spec~ : WavSpec = WavSpec::new(),
  flush_interval_ms~ : Int32 = 1000,
) -> AudioRecordingSpec {
  { output_path, wav_spec, flush_interval_ms, }
}

///|
/// Current lifecycle state of the audio recorder.
#derive(Eq, Debug)
pub(all) enum AudioRecordingState {
  Idle
  Recording(
    output_path~ : String,
    started_at_ms~ : Int64,
    bytes_written~ : Int64,
  )
  Stopped(output_path~ : String, duration_ms~ : Int64, bytes_written~ : Int64)
  Failed(String)
}

///|
/// Summary returned when an audio recording completes and its WAV header is finalized.
#derive(Eq, Debug)
pub(all) struct AudioRecordingSummary {
  output_path : String
  duration_ms : Int64
  bytes_written : Int64
  wav_spec : WavSpec
}

///|
/// Target video codec for offscreen UI-to-Video export.
#derive(Eq, Debug)
pub(all) enum VideoCodec {
  H264
  Hevc
  Vp9
  ProRes
}

///|
/// Returns the canonical wire name for a `VideoCodec`.
pub fn VideoCodec::code(self : VideoCodec) -> String {
  match self {
    H264 => "h264"
    Hevc => "hevc"
    Vp9 => "vp9"
    ProRes => "prores"
  }
}

///|
/// Output video + optional PCM audio specification for offscreen UI-to-Video export.
#derive(Eq, Debug)
pub(all) struct VideoExportSpec {
  output_path : String
  width : Int32
  height : Int32
  fps : Int32
  codec : VideoCodec
  bitrate_kbps : Int32
  sample_rate : Int32?
  channels : Int32?
}

///|
/// Opaque handle identifying an active offscreen video export session.
#derive(Eq, Debug)
pub struct VideoExportSessionId(Int64)

///|
/// Returns the underlying numeric session identifier.
pub fn VideoExportSessionId::value(self : VideoExportSessionId) -> Int64 {
  self.0
}

///|
/// Finalized statistics produced by `finish_video_export`.
#derive(Eq, Debug)
pub(all) struct VideoExportSummary {
  output_path : String
  width : Int32
  height : Int32
  fps : Int32
  codec : VideoCodec
  frame_count : Int32
  audio_chunk_count : Int32
  total_video_bytes : Int64
  total_audio_bytes : Int64
  duration_ms : Int64
}

///|
/// Platform driver contract for crash-safe WAV audio recording and offscreen
/// UI-to-Video export.
pub(open) trait RecorderDriver {
  fn start_audio_recording(Self, AudioRecordingSpec) -> Result[Unit, String] = _
  fn stop_audio_recording(Self) -> Result[AudioRecordingSummary, String] = _
  fn audio_recording_state(Self) -> AudioRecordingState = _
  fn begin_video_export(Self, VideoExportSpec) -> Result[
    VideoExportSessionId,
    String,
  ] = _
  fn write_video_rgba_frame(Self, VideoExportSessionId, Bytes, Int64) -> Result[
    Unit,
    String,
  ] = _
  fn write_video_pcm_chunk(Self, VideoExportSessionId, Bytes, Int64) -> Result[
    Unit,
    String,
  ] = _
  fn finish_video_export(Self, VideoExportSessionId) -> Result[
    VideoExportSummary,
    String,
  ] = _
}

///|
impl RecorderDriver with fn start_audio_recording(_self, _spec) {
  Err("audio recording unsupported")
}

///|
impl RecorderDriver with fn stop_audio_recording(_self) {
  Err("audio recording unsupported")
}

///|
impl RecorderDriver with fn audio_recording_state(_self) {
  AudioRecordingState::Idle
}

///|
impl RecorderDriver with fn begin_video_export(_self, _spec) {
  Err("video export unsupported")
}

///|
impl RecorderDriver with fn write_video_rgba_frame(
  _self,
  _session,
  _rgba_bytes,
  _pts_ms,
) {
  Err("video export unsupported")
}

///|
impl RecorderDriver with fn write_video_pcm_chunk(
  _self,
  _session,
  _pcm_bytes,
  _pts_ms,
) {
  Err("video export unsupported")
}

///|
impl RecorderDriver with fn finish_video_export(_self, _session) {
  Err("video export unsupported")
}

///|
priv struct ActiveAudioSession {
  spec : AudioRecordingSpec
  started_at_ms : Int64
  raw_buffer : Array[Byte]
}

///|
priv struct ActiveVideoSession {
  spec : VideoExportSpec
  mut frame_count : Int32
  mut audio_chunk_count : Int32
  mut total_video_bytes : Int64
  mut total_audio_bytes : Int64
  mut last_video_pts_ms : Int64
  mut max_pts_ms : Int64
  mut finished : Bool
}

///|
/// Deterministic in-memory `RecorderDriver` for tests and headless environments.
pub struct MemoryRecorderDriver {
  priv mut available : Bool
  priv mut clock_ms : Int64
  priv mut audio_state : AudioRecordingState
  priv mut active_audio : ActiveAudioSession?
  priv finalized_wavs : Map[String, Bytes]
  priv mut next_video_session_id : Int64
  priv video_sessions : Map[Int64, ActiveVideoSession]
}

///|
/// Creates a `MemoryRecorderDriver`.
pub fn MemoryRecorderDriver::new(
  available~ : Bool = true,
  clock_ms~ : Int64 = 1700000000000L,
) -> MemoryRecorderDriver {
  {
    available,
    clock_ms,
    audio_state: AudioRecordingState::Idle,
    active_audio: None,
    finalized_wavs: Map([]),
    next_video_session_id: 1L,
    video_sessions: Map([]),
  }
}

///|
/// Toggles whether recording/export services are available.
pub fn MemoryRecorderDriver::set_available(
  self : MemoryRecorderDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Updates the simulated wall-clock timestamp in milliseconds.
pub fn MemoryRecorderDriver::set_clock_ms(
  self : MemoryRecorderDriver,
  now_ms : Int64,
) -> Unit {
  self.clock_ms = now_ms
}

///|
/// Simulates streaming raw PCM bytes into the active crash-safe WAV recording.
/// Returns `false` if no audio recording is currently active.
pub fn MemoryRecorderDriver::append_audio_pcm(
  self : MemoryRecorderDriver,
  pcm_bytes : Bytes,
) -> Bool {
  match self.active_audio {
    None => false
    Some(sess) => {
      for i = 0; i < pcm_bytes.length(); i = i + 1 {
        sess.raw_buffer.push(pcm_bytes[i])
      }
      let data_len = (sess.raw_buffer.length() - 44).to_int64()
      self.audio_state = AudioRecordingState::Recording(
        output_path=sess.spec.output_path,
        started_at_ms=sess.started_at_ms,
        bytes_written=data_len,
      )
      true
    }
  }
}

///|
/// Returns the un-repaired in-flight WAV buffer of an active recording (with
/// 0-size header placeholder), useful for testing crash recovery via `repair_wav_header`.
pub fn MemoryRecorderDriver::in_flight_wav_bytes(
  self : MemoryRecorderDriver,
) -> Bytes? {
  match self.active_audio {
    None => None
    Some(sess) => Some(Bytes::from_array(sess.raw_buffer))
  }
}

///|
/// Returns the finalized, header-repaired WAV bytes written for `output_path`.
pub fn MemoryRecorderDriver::recorded_wav_bytes(
  self : MemoryRecorderDriver,
  output_path : String,
) -> Bytes? {
  self.finalized_wavs.get(output_path)
}

///|
fn validate_video_spec(spec : VideoExportSpec) -> String? {
  if spec.output_path.trim().to_owned() == "" {
    return Some("output_path must not be empty")
  }
  if spec.width <= 0 || spec.height <= 0 {
    return Some("video width and height must be positive")
  }
  if spec.fps <= 0 {
    return Some("video fps must be positive")
  }
  if spec.bitrate_kbps <= 0 {
    return Some("video bitrate_kbps must be positive")
  }
  match (spec.sample_rate, spec.channels) {
    (Some(sr), Some(ch)) =>
      if sr <= 0 || ch <= 0 || ch > 16 {
        return Some(
          "audio sample_rate and channels must be valid positive values",
        )
      }
    (Some(_), None) | (None, Some(_)) =>
      return Some("sample_rate and channels must both be set or both be None")
    (None, None) => ()
  }
  None
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn start_audio_recording(
  self,
  spec,
) {
  if !self.available {
    return Err("recorder unavailable")
  }
  if spec.output_path.trim().to_owned() == "" {
    return Err("output_path must not be empty")
  }
  if !spec.wav_spec.is_valid() {
    return Err("invalid WavSpec")
  }
  if self.active_audio is Some(_) {
    return Err("audio recording already in progress")
  }
  // Write crash-safe 44-byte placeholder header with data_bytes = 0
  let hdr = build_wav_header(spec.wav_spec, 0)
  let buf : Array[Byte] = Array::makei(hdr.length(), fn(i) { hdr[i] })
  self.active_audio = Some({
    spec,
    started_at_ms: self.clock_ms,
    raw_buffer: buf,
  })
  self.audio_state = AudioRecordingState::Recording(
    output_path=spec.output_path,
    started_at_ms=self.clock_ms,
    bytes_written=0L,
  )
  Ok(())
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn stop_audio_recording(
  self,
) {
  match self.active_audio {
    None => Err("no active audio recording")
    Some(sess) => {
      self.active_audio = None
      let repaired = repair_wav_header(Bytes::from_array(sess.raw_buffer))
      let data_bytes = (repaired.length() - 44).to_int64()
      let byte_rate = sess.spec.wav_spec.byte_rate().to_int64()
      let duration_ms = if byte_rate > 0L {
        data_bytes * 1000L / byte_rate
      } else {
        0L
      }
      self.finalized_wavs.set(sess.spec.output_path, repaired)
      self.audio_state = AudioRecordingState::Stopped(
        output_path=sess.spec.output_path,
        duration_ms~,
        bytes_written=data_bytes,
      )
      Ok({
        output_path: sess.spec.output_path,
        duration_ms,
        bytes_written: data_bytes,
        wav_spec: sess.spec.wav_spec,
      })
    }
  }
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn audio_recording_state(
  self,
) {
  self.audio_state
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn begin_video_export(
  self,
  spec,
) {
  if !self.available {
    return Err("recorder unavailable")
  }
  match validate_video_spec(spec) {
    Some(msg) => return Err(msg)
    None => ()
  }
  let id = self.next_video_session_id
  self.next_video_session_id += 1L
  self.video_sessions.set(id, {
    spec,
    frame_count: 0,
    audio_chunk_count: 0,
    total_video_bytes: 0L,
    total_audio_bytes: 0L,
    last_video_pts_ms: -1L,
    max_pts_ms: 0L,
    finished: false,
  })
  Ok(VideoExportSessionId(id))
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn write_video_rgba_frame(
  self,
  session,
  rgba_bytes,
  pts_ms,
) {
  if pts_ms < 0L {
    return Err("pts_ms must be non-negative")
  }
  match self.video_sessions.get(session.0) {
    None => Err("unknown video export session: \{session.0}")
    Some(sess) => {
      if sess.finished {
        return Err("video export session already finished")
      }
      let expected_len = sess.spec.width.to_int64() *
        sess.spec.height.to_int64() *
        4L
      if rgba_bytes.length().to_int64() != expected_len {
        return Err(
          "RGBA frame size mismatch: expected \{expected_len} bytes, got \{rgba_bytes.length()}",
        )
      }
      if pts_ms < sess.last_video_pts_ms {
        return Err("video pts_ms must be monotonically non-decreasing")
      }
      sess.frame_count += 1
      sess.total_video_bytes += rgba_bytes.length().to_int64()
      sess.last_video_pts_ms = pts_ms
      if pts_ms > sess.max_pts_ms {
        sess.max_pts_ms = pts_ms
      }
      Ok(())
    }
  }
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn write_video_pcm_chunk(
  self,
  session,
  pcm_bytes,
  pts_ms,
) {
  if pts_ms < 0L {
    return Err("pts_ms must be non-negative")
  }
  match self.video_sessions.get(session.0) {
    None => Err("unknown video export session: \{session.0}")
    Some(sess) => {
      if sess.finished {
        return Err("video export session already finished")
      }
      if sess.spec.sample_rate is None || sess.spec.channels is None {
        return Err("video export session has no audio track configured")
      }
      sess.audio_chunk_count += 1
      sess.total_audio_bytes += pcm_bytes.length().to_int64()
      if pts_ms > sess.max_pts_ms {
        sess.max_pts_ms = pts_ms
      }
      Ok(())
    }
  }
}

///|
pub impl RecorderDriver for MemoryRecorderDriver with fn finish_video_export(
  self,
  session,
) {
  match self.video_sessions.get(session.0) {
    None => Err("unknown video export session: \{session.0}")
    Some(sess) => {
      if sess.finished {
        return Err("video export session already finished")
      }
      sess.finished = true
      let frame_dur_ms = if sess.spec.fps > 0 && sess.frame_count > 0 {
        sess.frame_count.to_int64() * 1000L / sess.spec.fps.to_int64()
      } else {
        0L
      }
      let duration_ms = if sess.max_pts_ms > frame_dur_ms {
        sess.max_pts_ms
      } else {
        frame_dur_ms
      }
      Ok({
        output_path: sess.spec.output_path,
        width: sess.spec.width,
        height: sess.spec.height,
        fps: sess.spec.fps,
        codec: sess.spec.codec,
        frame_count: sess.frame_count,
        audio_chunk_count: sess.audio_chunk_count,
        total_video_bytes: sess.total_video_bytes,
        total_audio_bytes: sess.total_audio_bytes,
        duration_ms,
      })
    }
  }
}

///|
/// High-level portable host facade over any `RecorderDriver`.
pub struct RecorderHost(&RecorderDriver)

///|
/// Wraps a concrete `RecorderDriver` in a `RecorderHost`.
pub fn[D : RecorderDriver] RecorderHost::new(driver : D) -> RecorderHost {
  RecorderHost(driver)
}

///|
/// Wraps a trait object `&RecorderDriver` in a `RecorderHost`.
pub fn RecorderHost::new_dyn(driver : &RecorderDriver) -> RecorderHost {
  RecorderHost(driver)
}

///|
/// Starts a crash-safe WAV audio recording session.
pub fn RecorderHost::start_audio_recording(
  self : RecorderHost,
  spec : AudioRecordingSpec,
) -> Result[Unit, String] {
  if spec.output_path.trim().to_owned() == "" {
    return Err("output_path must not be empty")
  }
  if !spec.wav_spec.is_valid() {
    return Err("invalid WavSpec")
  }
  self.0.start_audio_recording(spec)
}

///|
/// Stops the active audio recording and finalizes its WAV header.
pub fn RecorderHost::stop_audio_recording(
  self : RecorderHost,
) -> Result[AudioRecordingSummary, String] {
  self.0.stop_audio_recording()
}

///|
/// Returns the current audio recording state.
pub fn RecorderHost::audio_recording_state(
  self : RecorderHost,
) -> AudioRecordingState {
  self.0.audio_recording_state()
}

///|
/// Begins a Remotion-style offscreen UI-to-Video export session.
pub fn RecorderHost::begin_video_export(
  self : RecorderHost,
  spec : VideoExportSpec,
) -> Result[VideoExportSessionId, String] {
  match validate_video_spec(spec) {
    Some(msg) => return Err(msg)
    None => ()
  }
  self.0.begin_video_export(spec)
}

///|
/// Appends one offscreen RGBA8 frame (`width * height * 4` bytes) at `pts_ms`.
pub fn RecorderHost::write_video_rgba_frame(
  self : RecorderHost,
  session : VideoExportSessionId,
  rgba_bytes : Bytes,
  pts_ms : Int64,
) -> Result[Unit, String] {
  self.0.write_video_rgba_frame(session, rgba_bytes, pts_ms)
}

///|
/// Appends one interleaved PCM audio chunk at `pts_ms`.
pub fn RecorderHost::write_video_pcm_chunk(
  self : RecorderHost,
  session : VideoExportSessionId,
  pcm_bytes : Bytes,
  pts_ms : Int64,
) -> Result[Unit, String] {
  self.0.write_video_pcm_chunk(session, pcm_bytes, pts_ms)
}

///|
/// Finalizes muxing and flushes the exported video container.
pub fn RecorderHost::finish_video_export(
  self : RecorderHost,
  session : VideoExportSessionId,
) -> Result[VideoExportSummary, String] {
  self.0.finish_video_export(session)
}

///|
fn rec_err_json(msg : String) -> String {
  let m : Map[String, Json] = Map([])
  m.set("ok", Json::boolean(false))
  m.set("error", Json::string(msg))
  Json::object(m).stringify()
}

///|
fn rec_opt_str(m : Map[String, Json], key : String) -> String? {
  match m.get(key) {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn rec_opt_int32(m : Map[String, Json], key : String, default : Int32) -> Int32 {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => default
  }
}

///|
fn parse_video_codec(s : String) -> VideoCodec? {
  match s {
    "h264" => Some(H264)
    "hevc" => Some(Hevc)
    "vp9" => Some(Vp9)
    "prores" => Some(ProRes)
    _ => None
  }
}

///|
/// Dispatches a JSON recorder control operation against this host.
///
/// Supported ops: `"startAudioRecording"`, `"stopAudioRecording"`,
/// `"audioRecordingState"`, `"beginVideoExport"`, `"finishVideoExport"`.
pub fn RecorderHost::dispatch_op(
  self : RecorderHost,
  req_json : String,
) -> String {
  let parsed = @json.parse(req_json) catch {
    err => return rec_err_json("invalid json: \{err}")
  }
  let obj = match parsed {
    Object(m) => m
    _ => return rec_err_json("request must be a JSON object")
  }
  let op = match rec_opt_str(obj, "op") {
    Some(s) => s
    None => return rec_err_json("missing string field 'op'")
  }
  match op {
    "startAudioRecording" => {
      let output_path = match rec_opt_str(obj, "output_path") {
        Some(s) => s
        None => return rec_err_json("missing string field 'output_path'")
      }
      let spec : AudioRecordingSpec = {
        output_path,
        wav_spec: {
          sample_rate: rec_opt_int32(obj, "sample_rate", 44100),
          channels: rec_opt_int32(obj, "channels", 1),
          bits_per_sample: rec_opt_int32(obj, "bits_per_sample", 16),
        },
        flush_interval_ms: rec_opt_int32(obj, "flush_interval_ms", 1000),
      }
      match self.start_audio_recording(spec) {
        Ok(_) => "{\"ok\":true}"
        Err(msg) => rec_err_json(msg)
      }
    }
    "stopAudioRecording" =>
      match self.stop_audio_recording() {
        Ok(sum) => {
          let m : Map[String, Json] = Map([])
          m.set("ok", Json::boolean(true))
          m.set("output_path", Json::string(sum.output_path))
          m.set("duration_ms", Json::number(sum.duration_ms.to_double()))
          m.set("bytes_written", Json::number(sum.bytes_written.to_double()))
          Json::object(m).stringify()
        }
        Err(msg) => rec_err_json(msg)
      }
    "audioRecordingState" => {
      let m : Map[String, Json] = Map([])
      m.set("ok", Json::boolean(true))
      match self.audio_recording_state() {
        Idle => m.set("state", Json::string("idle"))
        Recording(output_path~, started_at_ms~, bytes_written~) => {
          m.set("state", Json::string("recording"))
          m.set("output_path", Json::string(output_path))
          m.set("started_at_ms", Json::number(started_at_ms.to_double()))
          m.set("bytes_written", Json::number(bytes_written.to_double()))
        }
        Stopped(output_path~, duration_ms~, bytes_written~) => {
          m.set("state", Json::string("stopped"))
          m.set("output_path", Json::string(output_path))
          m.set("duration_ms", Json::number(duration_ms.to_double()))
          m.set("bytes_written", Json::number(bytes_written.to_double()))
        }
        Failed(msg) => {
          m.set("state", Json::string("failed"))
          m.set("error", Json::string(msg))
        }
      }
      Json::object(m).stringify()
    }
    "beginVideoExport" => {
      let output_path = match rec_opt_str(obj, "output_path") {
        Some(s) => s
        None => return rec_err_json("missing string field 'output_path'")
      }
      let codec = match rec_opt_str(obj, "codec") {
        Some(c) =>
          match parse_video_codec(c) {
            Some(v) => v
            None => return rec_err_json("unknown video codec: \{c}")
          }
        None => VideoCodec::H264
      }
      let sample_rate : Int32? = match obj.get("sample_rate") {
        Some(Number(n, ..)) => Some(n.to_int())
        _ => None
      }
      let channels : Int32? = match obj.get("channels") {
        Some(Number(n, ..)) => Some(n.to_int())
        _ => None
      }
      let spec : VideoExportSpec = {
        output_path,
        width: rec_opt_int32(obj, "width", 1920),
        height: rec_opt_int32(obj, "height", 1080),
        fps: rec_opt_int32(obj, "fps", 30),
        codec,
        bitrate_kbps: rec_opt_int32(obj, "bitrate_kbps", 8000),
        sample_rate,
        channels,
      }
      match self.begin_video_export(spec) {
        Ok(sid) => {
          let m : Map[String, Json] = Map([])
          m.set("ok", Json::boolean(true))
          m.set("session_id", Json::number(sid.0.to_double()))
          Json::object(m).stringify()
        }
        Err(msg) => rec_err_json(msg)
      }
    }
    "finishVideoExport" => {
      let sid = match obj.get("session_id") {
        Some(Number(n, ..)) => VideoExportSessionId(n.to_int64())
        _ => return rec_err_json("missing numeric field 'session_id'")
      }
      match self.finish_video_export(sid) {
        Ok(sum) => {
          let m : Map[String, Json] = Map([])
          m.set("ok", Json::boolean(true))
          m.set("output_path", Json::string(sum.output_path))
          m.set("codec", Json::string(sum.codec.code()))
          m.set("frame_count", Json::number(sum.frame_count.to_double()))
          m.set("duration_ms", Json::number(sum.duration_ms.to_double()))
          Json::object(m).stringify()
        }
        Err(msg) => rec_err_json(msg)
      }
    }
    other => rec_err_json("unknown recorder op: \{other}")
  }
}
