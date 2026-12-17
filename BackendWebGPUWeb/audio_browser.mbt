///|
/// Browser audio driver: the same cocos audio surface as the native
/// `AudioWebAudio.Driver`, backed by `opraying/webaudio`'s browser
/// `AudioContext` (`WebAudioBrowser`). Graph per voice:
/// `BufferSource → Gain → StereoPanner → master Gain → destination`.
/// `pump` also nudges `resume()` until the context is running
/// (autoplay policy: contexts start suspended until a gesture).

///|
pub struct BrowserAudioDriver {
  priv ctx : @WebAudio.AudioContext
  priv master : @WebAudio.GainNode
  priv sounds : @arena.Arena[@audio.SoundInfo]
  priv buffers : Map[Int32, @WebAudio.AudioBuffer]
  priv voices : @arena.Arena[@audio.VoiceInfo]
  priv sources : Map[Int32, @WebAudio.AudioBufferSourceNode]
  priv resumed : Ref[Bool]
}

///|
fn try_init_browser_audio() -> Result[BrowserAudioDriver, String] {
  let ctx = @WebAudioBrowser.new_audio_context() catch {
    err => return Err("\{err}")
  }
  let master = ctx.create_gain()
  master.gain().set_value(1.0)
  master.connect(ctx.destination())
  Ok({
    ctx,
    master,
    sounds: @arena.Arena::new(),
    buffers: {},
    voices: @arena.Arena::new(),
    sources: {},
    resumed: { val: false, },
  })
}

///|
pub fn BrowserAudioDriver::try_new() -> BrowserAudioDriver? {
  match try_init_browser_audio() {
    Ok(d) => Some(d)
    Err(_) => None
  }
}

///|
pub fn BrowserAudioDriver::new() -> BrowserAudioDriver {
  match try_init_browser_audio() {
    Ok(d) => d
    Err(err) => abort("BrowserAudioDriver: no live audio context: \{err}")
  }
}

///|
pub impl @game.AudioDriver for BrowserAudioDriver with fn create_pcm(self, pcm) {
  BrowserAudioDriver::create_pcm(self, pcm)
}

///|
pub impl @game.AudioDriver for BrowserAudioDriver with fn play(
  self,
  sound,
  volume,
  pitch,
  pan,
) {
  BrowserAudioDriver::play(self, sound, volume~, pitch~, pan~)
}

///|
pub impl @game.AudioDriver for BrowserAudioDriver with fn set_master_volume(
  self,
  volume,
) {
  BrowserAudioDriver::set_master_volume(self, volume)
}

///|
pub impl @game.AudioDriver for BrowserAudioDriver with fn pump(self) {
  BrowserAudioDriver::pump(self)
}

///|
pub fn BrowserAudioDriver::create_pcm(
  self : BrowserAudioDriver,
  pcm : @audio.Pcm,
) -> @audio.Sound {
  let h = self.sounds.insert(pcm.info())
  let channels = if pcm.channels <= 0 { 1 } else { pcm.channels }
  let rate = if pcm.rate <= 0 { 44100 } else { pcm.rate }
  let buffer = @WebAudio.AudioBuffer::from_interleaved_f32(
    pcm.samples[:],
    number_of_channels=channels,
    sample_rate=rate.to_double(),
  ) catch {
    err => {
      println("BrowserAudioDriver: create_buffer failed: \{err}")
      abort("BrowserAudioDriver: create_buffer failed")
    }
  }
  self.buffers[h.index()] = buffer
  h
}

///|
pub fn BrowserAudioDriver::play(
  self : BrowserAudioDriver,
  sound : @audio.Sound,
  volume~ : Double = 1.0,
  pitch~ : Double = 1.0,
  pan~ : Double = 0.0,
  looping~ : Bool = false,
) -> @audio.Voice {
  let invalid : @audio.Voice = @arena.Handle::from_raw(-1)
  guard self.sounds.get(sound) is Some(info) && info.frames > 0 else {
    return invalid
  }
  guard self.buffers.get(sound.index()) is Some(buffer) else { return invalid }
  let vol = @audio.clamp_volume(volume)
  let rate = @audio.clamp_pitch(pitch)
  let p = if pan.is_nan() { 0.0 } else { pan.clamp(min=-1.0, max=1.0) }
  let vh = self.voices.insert({
    sound,
    volume: vol,
    pitch: rate,
    pan: p,
    looping,
  })
  let src = self.ctx.create_buffer_source()
  src.set_buffer(Some(buffer)) catch {
    err => abort("BrowserAudioDriver: set_buffer failed: \{err}")
  }
  src.playback_rate().set_value(rate)
  src.set_loop(looping)
  let gain = self.ctx.create_gain()
  gain.gain().set_value(vol)
  let panner = self.ctx.create_stereo_panner()
  panner.pan().set_value(p)
  src.connect(gain)
  gain.connect(panner)
  panner.connect(self.master)
  src.start() catch {
    err => println("BrowserAudioDriver: start failed: \{err}")
  }
  self.sources[vh.index()] = src
  vh
}

///|
pub fn BrowserAudioDriver::stop(
  self : BrowserAudioDriver,
  voice : @audio.Voice,
) -> Unit {
  if self.voices.remove(voice) is Some(_) {
    match self.sources.get(voice.index()) {
      Some(src) => {
        src.stop() catch {
          _ => ()
        }
        self.sources.remove(voice.index())
      }
      None => ()
    }
  }
}

///|
pub fn BrowserAudioDriver::set_master_volume(
  self : BrowserAudioDriver,
  volume : Double,
) -> Unit {
  self.master.gain().set_value(@audio.clamp_volume(volume))
}

///|
pub fn BrowserAudioDriver::pump(self : BrowserAudioDriver) -> Unit {
  if !self.resumed.val {
    self.ctx.resume_sync() catch {
      _ => ()
    }
    self.resumed.val = true
  }
  ignore(self.ctx.pump_adaptive())
}
