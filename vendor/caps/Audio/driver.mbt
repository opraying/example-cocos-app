///|
/// Portable PCM output stream handle contract for session `audio` streams.
pub(open) trait AudioPcmStream {
  fn start(Self) -> Unit
  fn suspend(Self) -> Unit
  fn resume_(Self) -> Unit
  fn close(Self) -> Unit
  fn push_f32_samples(Self, FixedArray[Float], Int32) -> Int32
}

///|
/// Portable PCM output device driver contract for session `audio` streams.
pub(open) trait AudioPcmDriver {
  fn open_stream(Self, Double, Int32, Int32) -> &AudioPcmStream?
}

///|
/// No-op in-memory PCM stream used when no OS audio backend is attached.
pub struct NullAudioPcmStream {
  sample_rate : Double
  channels : Int32
  mut closed : Bool
}

///|
pub fn NullAudioPcmStream::new(
  sample_rate~ : Double = 48000.0,
  channels~ : Int32 = 2,
) -> NullAudioPcmStream {
  { sample_rate, channels, closed: false, }
}

///|
pub impl AudioPcmStream for NullAudioPcmStream with fn start(_self) {
  ()
}

///|
pub impl AudioPcmStream for NullAudioPcmStream with fn suspend(_self) {
  ()
}

///|
pub impl AudioPcmStream for NullAudioPcmStream with fn resume_(_self) {
  ()
}

///|
pub impl AudioPcmStream for NullAudioPcmStream with fn close(self) {
  self.closed = true
}

///|
pub impl AudioPcmStream for NullAudioPcmStream with fn push_f32_samples(
  self,
  samples,
  frame_count,
) {
  if self.closed || self.channels <= 0 || frame_count <= 0 {
    return 0
  }
  let max_frames = samples.length() / self.channels
  if frame_count < max_frames {
    frame_count
  } else {
    max_frames
  }
}

///|
/// No-op PCM output driver returning `NullAudioPcmStream` handles.
pub struct NullAudioPcmDriver {
  dummy : Unit
}

///|
pub fn NullAudioPcmDriver::new() -> NullAudioPcmDriver {
  { dummy: (), }
}

///|
pub impl AudioPcmDriver for NullAudioPcmDriver with fn open_stream(
  _self,
  sample_rate,
  channels,
  _frames_per_buffer,
) {
  Some(NullAudioPcmStream::new(sample_rate~, channels~))
}

///|
/// Backend-agnostic contract for session-scoped W3C WebAudio DSP graphs.
/// Concrete implementations live in `opraying/caps-native` (delegating to
/// `opraying/webaudio`) or in-memory test stubs (`MemoryAudioGraphDriver`).
pub(open) trait AudioGraphDriver {
  fn last_error(Self) -> String
  fn backend_name(Self) -> String
  fn is_native_output_supported(Self) -> Bool
  fn codec_backend_name(Self) -> String
  fn is_input_supported(Self) -> Bool
  fn input_backend_name(Self) -> String
  fn create_context(Self, Double, Int32, Int32) -> Int32
  fn destroy_context(Self, Int32) -> Int32
  fn set_target_latency_seconds(Self, Int32, Double) -> Int32
  fn set_state(Self, Int32, Int32) -> Int32
  fn get_state(Self, Int32) -> Int32
  fn get_current_time(Self, Int32) -> Double
  fn get_base_latency(Self, Int32) -> Double
  fn get_output_latency(Self, Int32) -> Double
  fn get_sample_rate(Self, Int32) -> Double
  fn get_channels(Self, Int32) -> Int32
  fn destination_node_id(Self, Int32) -> Int32
  fn create_node(Self, Int32, Int32, Double, Double, String) -> Int32
  fn create_buffer(Self, Int32, Int32, Int32, Double) -> Int32
  fn set_buffer_channel_f32_le(Self, Int32, Int32, Int32, BytesView) -> Int32
  fn get_buffer_channel_f32_le(Self, Int32, Int32, Int32) -> Bytes
  fn get_buffer_channels(Self, Int32, Int32) -> Int32
  fn get_buffer_length(Self, Int32, Int32) -> Int32
  fn get_buffer_sample_rate(Self, Int32, Int32) -> Double
  fn bind_source_buffer(Self, Int32, Int32, Int32) -> Int32
  fn decode_wav_to_buffer(Self, Int32, BytesView) -> Int32
  fn decode_audio_to_buffer(Self, Int32, BytesView) -> Int32
  fn open_input_stream(Self, Double, Int32) -> Int32
  fn close_input_stream(Self, Int32) -> Int32
  fn set_input_stream_muted(Self, Int32, Bool) -> Int32
  fn is_input_stream_muted(Self, Int32) -> Bool
  fn create_media_stream_source_node(Self, Int32, Int32) -> Int32
  fn set_wave_shaper_curve(Self, Int32, Int32, BytesView) -> Int32
  fn connect_node(Self, Int32, Int32, Int32, Int32, Int32) -> Int32
  fn connect_param(Self, Int32, Int32, Int32, String, Int32) -> Int32
  fn disconnect_node(Self, Int32, Int32, Int32, Int32, Int32) -> Int32
  fn disconnect_param(Self, Int32, Int32, Int32, String, Int32) -> Int32
  fn set_node_prop_num(Self, Int32, Int32, String, Double) -> Int32
  fn get_node_prop_num(Self, Int32, Int32, String) -> Double
  fn set_node_prop_str(Self, Int32, Int32, String, String) -> Int32
  fn get_node_prop_str(Self, Int32, Int32, String) -> String
  fn set_periodic_wave_coeffs(Self, Int32, Int32, BytesView, BytesView, Bool) -> Int32
  fn param_schedule(
    Self,
    Int32,
    Int32,
    String,
    Int32,
    Double,
    Double,
    Double,
    BytesView,
  ) -> Int32
  fn param_get_value(Self, Int32, Int32, String) -> Double
  fn start_node(Self, Int32, Int32, Double, Double, Double) -> Int32
  fn stop_node(Self, Int32, Int32, Double) -> Int32
  fn analyser_get_float_time(Self, Int32, Int32, Int32) -> Bytes
  fn analyser_get_byte_time(Self, Int32, Int32, Int32) -> Bytes
  fn analyser_get_float_freq(Self, Int32, Int32, Int32) -> Bytes
  fn analyser_get_byte_freq(Self, Int32, Int32, Int32) -> Bytes
  fn biquad_frequency_response(Self, Int32, Int32, BytesView) -> Bytes
  fn render_offline_f32_le(Self, Int32, Int32) -> Bytes
  fn pump_interleaved_f32_le(Self, Int32, Int32) -> Bytes
  fn pump_running_streams(Self, Int32) -> Int32
  fn has_running_live_contexts(Self) -> Bool
  fn close_all(Self) -> Unit
}

///|
priv struct MemAudioBuffer {
  channels : Int32
  length : Int32
  sample_rate : Double
}

///|
priv struct MemAudioContext {
  sample_rate : Double
  channels : Int32
  offline_frames : Int32
  mut state : Int32
  mut next_node_id : Int32
  mut next_buf_id : Int32
  buffers : Map[Int32, MemAudioBuffer]
}

///|
/// Headless in-memory `AudioGraphDriver` stub preserving lifecycle state, node/buffer IDs,
/// and zero-filled render buffers for portable capability tests without OS FFI.
pub struct MemoryAudioGraphDriver {
  priv contexts : Map[Int32, MemAudioContext]
  priv muted_inputs : Map[Int32, Bool]
  priv mut next_ctx_id : Int32
  priv mut next_input_id : Int32
}

///|
pub fn MemoryAudioGraphDriver::new() -> MemoryAudioGraphDriver {
  {
    contexts: Map([]),
    muted_inputs: Map([]),
    next_ctx_id: 1,
    next_input_id: 1,
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn last_error(_self) {
  ""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn backend_name(_self) {
  "memory"
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn is_native_output_supported(
  _self,
) {
  false
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn codec_backend_name(
  _self,
) {
  "memory"
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn is_input_supported(
  _self,
) {
  false
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn input_backend_name(
  _self,
) {
  "memory"
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn create_context(
  self,
  sample_rate,
  channels,
  offline_frames,
) {
  let id = self.next_ctx_id
  self.next_ctx_id = id + 1
  let rate = if sample_rate > 0.0 { sample_rate } else { 48000.0 }
  let ch = if channels > 0 { channels } else { 2 }
  let state = if offline_frames > 0 { 0 } else { 1 }
  self.contexts[id] = {
    sample_rate: rate,
    channels: ch,
    offline_frames,
    state,
    next_node_id: 2,
    next_buf_id: 1,
    buffers: Map([]),
  }
  id
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn destroy_context(
  self,
  ctx_id,
) {
  if self.contexts.contains(ctx_id) {
    self.contexts.remove(ctx_id)
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_target_latency_seconds(
  self,
  ctx_id,
  _seconds,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_state(
  self,
  ctx_id,
  state,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => {
      ctx.state = state
      0
    }
    None => -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_state(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => ctx.state
    None => -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_current_time(
  _self,
  _ctx_id,
) {
  0.0
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_base_latency(
  _self,
  _ctx_id,
) {
  0.0
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_output_latency(
  _self,
  _ctx_id,
) {
  0.0
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_sample_rate(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => ctx.sample_rate
    None => 0.0
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_channels(
  self,
  ctx_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => ctx.channels
    None => 0
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn destination_node_id(
  self,
  ctx_id,
) {
  if self.contexts.contains(ctx_id) {
    1
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn create_node(
  self,
  ctx_id,
  _kind,
  _param1,
  _param2,
  _str1,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => {
      let id = ctx.next_node_id
      ctx.next_node_id = id + 1
      id
    }
    None => -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn create_buffer(
  self,
  ctx_id,
  channels,
  length,
  sample_rate,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => {
      let id = ctx.next_buf_id
      ctx.next_buf_id = id + 1
      ctx.buffers[id] = { channels, length, sample_rate, }
      id
    }
    None => -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_buffer_channel_f32_le(
  self,
  ctx_id,
  _buf_id,
  _channel,
  _data,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_buffer_channel_f32_le(
  _self,
  _ctx_id,
  _buf_id,
  _channel,
) {
  b""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_buffer_channels(
  self,
  ctx_id,
  buf_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) =>
      match ctx.buffers.get(buf_id) {
        Some(buf) => buf.channels
        None => 0
      }
    None => 0
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_buffer_length(
  self,
  ctx_id,
  buf_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) =>
      match ctx.buffers.get(buf_id) {
        Some(buf) => buf.length
        None => 0
      }
    None => 0
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_buffer_sample_rate(
  self,
  ctx_id,
  buf_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) =>
      match ctx.buffers.get(buf_id) {
        Some(buf) => buf.sample_rate
        None => 0.0
      }
    None => 0.0
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn bind_source_buffer(
  self,
  ctx_id,
  _src_id,
  _buf_id,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn decode_wav_to_buffer(
  self,
  ctx_id,
  _wav,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn decode_audio_to_buffer(
  self,
  ctx_id,
  _bytes,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn open_input_stream(
  self,
  _sample_rate,
  _channels,
) {
  let id = self.next_input_id
  self.next_input_id = id + 1
  self.muted_inputs[id] = false
  id
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn close_input_stream(
  self,
  input_id,
) {
  if self.muted_inputs.contains(input_id) {
    self.muted_inputs.remove(input_id)
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_input_stream_muted(
  self,
  input_id,
  muted,
) {
  if self.muted_inputs.contains(input_id) {
    self.muted_inputs[input_id] = muted
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn is_input_stream_muted(
  self,
  input_id,
) {
  self.muted_inputs.get(input_id).unwrap_or(false)
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn create_media_stream_source_node(
  self,
  ctx_id,
  _input_id,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) => {
      let id = ctx.next_node_id
      ctx.next_node_id = id + 1
      id
    }
    None => -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_wave_shaper_curve(
  self,
  ctx_id,
  _node_id,
  _curve,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn connect_node(
  self,
  ctx_id,
  _src_id,
  _dst_id,
  _output_idx,
  _input_idx,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn connect_param(
  self,
  ctx_id,
  _src_id,
  _dst_id,
  _param_name,
  _output_idx,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn disconnect_node(
  self,
  ctx_id,
  _src_id,
  _dst_id,
  _output_idx,
  _input_idx,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn disconnect_param(
  self,
  ctx_id,
  _src_id,
  _dst_id,
  _param_name,
  _output_idx,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_node_prop_num(
  self,
  ctx_id,
  _node_id,
  _prop,
  _value,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_node_prop_num(
  _self,
  _ctx_id,
  _node_id,
  _prop,
) {
  0.0
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_node_prop_str(
  self,
  ctx_id,
  _node_id,
  _prop,
  _value,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn get_node_prop_str(
  _self,
  _ctx_id,
  _node_id,
  _prop,
) {
  ""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn set_periodic_wave_coeffs(
  self,
  ctx_id,
  _node_id,
  _real,
  _imag,
  _disable_norm,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn param_schedule(
  self,
  ctx_id,
  _node_id,
  _param_name,
  _op,
  _value,
  _time_sec,
  _tc_or_dur,
  _curve,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn param_get_value(
  _self,
  _ctx_id,
  _node_id,
  _param_name,
) {
  0.0
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn start_node(
  self,
  ctx_id,
  _node_id,
  _when_sec,
  _offset_sec,
  _duration_sec,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn stop_node(
  self,
  ctx_id,
  _node_id,
  _when_sec,
) {
  if self.contexts.contains(ctx_id) {
    0
  } else {
    -1
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn analyser_get_float_time(
  _self,
  _ctx_id,
  _node_id,
  _len,
) {
  b""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn analyser_get_byte_time(
  _self,
  _ctx_id,
  _node_id,
  _len,
) {
  b""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn analyser_get_float_freq(
  _self,
  _ctx_id,
  _node_id,
  _len,
) {
  b""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn analyser_get_byte_freq(
  _self,
  _ctx_id,
  _node_id,
  _len,
) {
  b""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn biquad_frequency_response(
  _self,
  _ctx_id,
  _node_id,
  _freq_hz,
) {
  b""
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn render_offline_f32_le(
  self,
  ctx_id,
  frames,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) if frames > 0 => {
      ctx.state = 2
      Bytes::make(frames * ctx.channels * 4, b'\x00')
    }
    _ => b""
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn pump_interleaved_f32_le(
  self,
  ctx_id,
  frames,
) {
  match self.contexts.get(ctx_id) {
    Some(ctx) if frames > 0 => Bytes::make(frames * ctx.channels * 4, b'\x00')
    _ => b""
  }
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn pump_running_streams(
  _self,
  _max_quanta_per_stream,
) {
  0
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn has_running_live_contexts(
  self,
) {
  let mut running = false
  self.contexts.each(fn(_id, ctx) {
    if ctx.offline_frames <= 0 && ctx.state == 1 {
      running = true
    }
  })
  running
}

///|
pub impl AudioGraphDriver for MemoryAudioGraphDriver with fn close_all(self) {
  self.contexts.clear()
  self.muted_inputs.clear()
}
