///|
/// `Driver` — cocos2d audio surface (`create_pcm` / `play` /
/// `set_master_volume` / `pump`, generational `Sound`/`Voice` handles)
/// backed by the caps `AudioGraphDriver` contract instead of talking
/// to `opraying/webaudio` directly. Platform output lives in
/// caps-native drivers (e.g. CapsMacos `MacosAudioOutputDriver` over
/// CoreAudio); this adapter only maps the game-facing graph
/// (`BufferSource → Gain → StereoPanner → master Gain → destination`)
/// onto caps graph calls. Headless tests drive it with caps'
/// `MemoryAudioGraphDriver`.
///
/// Node kinds follow the caps/webaudio registry numbering:
/// 1=Gain, 5=StereoPanner, 8=BufferSource.

///|
/// Deinterleave one channel of `pcm` and encode it as little-endian
/// float32 bytes for `set_buffer_channel_f32_le`.
fn f32le_channel(pcm : @audio.Pcm, channel : Int32) -> Bytes {
  let frames = pcm.frames()
  let channels = if pcm.channels <= 0 { 1 } else { pcm.channels }
  let bytes : Array[Byte] = []
  for f in 0..<frames {
    let sample = pcm.samples[f * channels + channel]
    let bits = sample.reinterpret_as_uint()
    bytes.push((bits & 0xFFU).to_byte())
    bytes.push(((bits >> 8) & 0xFFU).to_byte())
    bytes.push(((bits >> 16) & 0xFFU).to_byte())
    bytes.push(((bits >> 24) & 0xFFU).to_byte())
  }
  Bytes::from_array(bytes)
}

///|
pub struct Driver[G] {
  priv graph : G
  priv ctx : Int32
  priv master : Int32
  priv sounds : @arena.Arena[@audio.SoundInfo]
  priv buffers : Map[Int32, Int32]
  priv voices : @arena.Arena[@audio.VoiceInfo]
  priv sources : Map[Int32, Int32]
}

///|
/// Open a caps audio context (48 kHz stereo, best-effort resume) and
/// a master gain feeding the destination.
pub fn[G: @caps_audio.AudioGraphDriver] Driver::new(
  graph : G,
) -> Driver[G] {
  let ctx = graph.create_context(48000.0, 2, 0)
  if ctx <= 0 {
    abort("AudioCaps: create_context failed: " + graph.last_error())
  }
  ignore(graph.set_state(ctx, 1))
  let master = graph.create_node(ctx, 1, 1.0, 0.0 / 0.0, "")
  if master <= 0 {
    abort("AudioCaps: master gain failed: " + graph.last_error())
  }
  ignore(
    graph.connect_node(ctx, master, graph.destination_node_id(ctx), 0, 0),
  )
  {
    graph,
    ctx,
    master,
    sounds: @arena.Arena::new(),
    buffers: {},
    voices: @arena.Arena::new(),
    sources: {},
  }
}

///|
/// macOS factory: caps-native CoreAudio output driver behind the
/// caps graph driver.
pub fn Driver::new_macos() -> Driver[@caps_audio_wa.WebAudioGraphDriver] {
  let out = @caps_macos.MacosAudioOutputDriver::new()
  Driver::new(@caps_audio_wa.WebAudioGraphDriver::new(output=out))
}

///|
pub fn[G: @caps_audio.AudioGraphDriver] Driver::create_pcm(
  self : Driver[G],
  pcm : @audio.Pcm,
) -> @audio.Sound {
  let h = self.sounds.insert(pcm.info())
  let channels = if pcm.channels <= 0 { 1 } else { pcm.channels }
  let rate = if pcm.rate <= 0 { 44100 } else { pcm.rate }
  let buffer = self.graph.create_buffer(
    self.ctx, channels, pcm.frames(), rate.to_double(),
  )
  if buffer <= 0 {
    abort("AudioCaps: create_buffer failed: " + self.graph.last_error())
  }
  for ch in 0..<channels {
    let data = f32le_channel(pcm, ch)
    ignore(
      self.graph.set_buffer_channel_f32_le(
        self.ctx, buffer, ch, data.view(),
      ),
    )
  }
  self.buffers[h.index()] = buffer
  h
}

///|
/// Play a sound once. Returns an invalid handle (`index == -1`) on
/// failure, mirroring upstream `NativeAudio::play`.
pub fn[G: @caps_audio.AudioGraphDriver] Driver::play(
  self : Driver[G],
  sound : @audio.Sound,
  volume~ : Double = 1.0,
  pitch~ : Double = 1.0,
  pan~ : Double = 0.0,
  looping~ : Bool = false,
) -> @audio.Voice {
  ignore(looping)
  let invalid : @audio.Voice = @arena.Handle::from_raw(-1)
  guard self.sounds.get(sound) is Some(info) && info.frames > 0 else {
    return invalid
  }
  guard self.buffers.get(sound.index()) is Some(buffer) else {
    return invalid
  }
  let vol = @audio.clamp_volume(volume)
  let rate = @audio.clamp_pitch(pitch)
  let p = if pan.is_nan() { 0.0 } else { pan.clamp(min=-1.0, max=1.0) }
  let vh = self.voices.insert({
    sound,
    volume: vol,
    pitch: rate,
    pan: p,
    looping: false,
  })
  let src = self.graph.create_node(self.ctx, 8, 0.0, 0.0, "")
  if src <= 0 {
    return invalid
  }
  ignore(self.graph.bind_source_buffer(self.ctx, src, buffer))
  ignore(self.graph.set_node_prop_num(self.ctx, src, "playbackRate", rate))
  let gain = self.graph.create_node(self.ctx, 1, vol, 0.0 / 0.0, "")
  let panner = self.graph.create_node(self.ctx, 5, p, 0.0 / 0.0, "")
  ignore(self.graph.connect_node(self.ctx, src, gain, 0, 0))
  ignore(self.graph.connect_node(self.ctx, gain, panner, 0, 0))
  ignore(self.graph.connect_node(self.ctx, panner, self.master, 0, 0))
  ignore(self.graph.start_node(self.ctx, src, 0.0, 0.0, -1.0))
  self.sources[vh.index()] = src
  vh
}

///|
/// Stop a voice (best effort; finished one-shots are already silent).
pub fn[G: @caps_audio.AudioGraphDriver] Driver::stop(
  self : Driver[G],
  voice : @audio.Voice,
) -> Unit {
  if self.voices.remove(voice) is Some(_) {
    match self.sources.get(voice.index()) {
      Some(src) => {
        ignore(self.graph.stop_node(self.ctx, src, 0.0))
        self.sources.remove(voice.index())
      }
      None => ()
    }
  }
}

///|
pub fn[G: @caps_audio.AudioGraphDriver] Driver::set_master_volume(
  self : Driver[G],
  volume : Double,
) -> Unit {
  ignore(
    self.graph.set_node_prop_num(
      self.ctx, self.master, "gain", @audio.clamp_volume(volume),
    ),
  )
}

///|
/// Pump hardware rendering; call at frame rate.
pub fn[G: @caps_audio.AudioGraphDriver] Driver::pump(
  self : Driver[G],
) -> Unit {
  ignore(self.graph.pump_running_streams(self.ctx))
}
