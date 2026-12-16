///|
/// `Driver` — cocos2d audio surface (`create_pcm` / `play` /
/// `set_master_volume`, generational `Sound`/`Voice` handles) backed by
/// `opraying/webaudio`'s live CoreAudio `AudioContext` instead of
/// upstream's hand-written ObjC `AudioQueue` FFI.
///
/// Graph per voice: `BufferSource → Gain → StereoPanner → master Gain →
/// destination`. The host pumps the context from a Director fixed system
/// (see `Game::build`), so no host integration is needed.

///|
pub struct Driver {
  priv ctx : @WebAudio.AudioContext
  priv master : @WebAudio.GainNode
  priv sounds : @arena.Arena[@audio.SoundInfo]
  priv buffers : Map[Int32, @WebAudio.AudioBuffer]
  priv voices : @arena.Arena[@audio.VoiceInfo]
  priv sources : Map[Int32, @WebAudio.AudioBufferSourceNode]
}

///|
/// Open a live audio context (CoreAudio on macOS via
/// `opraying/webaudio`), falling back to the default software backend if
/// no hardware driver is available. The master gain starts at unity.
pub fn Driver::new() -> Driver {
  let ctx = @WebAudioApple.default_audio_context() catch {
    err => {
      println(
        "AudioWebAudio: live context unavailable (\{err}), using software backend",
      )
      @WebAudio.AudioContext::new() catch {
        err2 => abort("AudioWebAudio: no audio context available: \{err2}")
      }
    }
  }
  ctx.resume_sync() catch {
    err => println("AudioWebAudio: resume failed: \{err}")
  }
  let master = ctx.create_gain()
  master.gain().set_value(1.0)
  master.connect(ctx.destination())
  {
    ctx,
    master,
    sounds: @arena.Arena::new(),
    buffers: {},
    voices: @arena.Arena::new(),
    sources: {},
  }
}

///|
/// Pump hardware/software rendering. Call at frame rate (the game
/// registers this on a Director fixed system).
pub fn Driver::pump(self : Driver) -> Unit {
  ignore(self.ctx.pump_adaptive())
}

///|
/// Upload a PCM buffer; returns its generational `Sound` handle.
pub fn Driver::create_pcm(self : Driver, pcm : @audio.Pcm) -> @audio.Sound {
  let h = self.sounds.insert(pcm.info())
  let channels = if pcm.channels <= 0 { 1 } else { pcm.channels }
  let rate = if pcm.rate <= 0 { 44100 } else { pcm.rate }
  let buffer = @WebAudio.AudioBuffer::from_interleaved_f32(
    pcm.samples[:],
    number_of_channels=channels,
    sample_rate=rate.to_double(),
  ) catch {
    err => {
      println("AudioWebAudio: create_buffer failed: \{err}")
      abort("AudioWebAudio: create_buffer failed")
    }
  }
  self.buffers[h.index()] = buffer
  h
}

///|
/// Play a sound once (or looped). Returns a generational `Voice` handle,
/// or an invalid handle (`index == -1` via `from_raw`) on failure —
/// mirroring upstream `NativeAudio::play`.
pub fn Driver::play(
  self : Driver,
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
    err => {
      println("AudioWebAudio: set_buffer failed: \{err}")
      abort("AudioWebAudio: set_buffer failed")
    }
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
    err => println("AudioWebAudio: start failed: \{err}")
  }
  self.sources[vh.index()] = src
  vh
}

///|
/// Stop a voice (best effort; finished one-shots are already silent).
pub fn Driver::stop(self : Driver, voice : @audio.Voice) -> Unit {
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
pub fn Driver::set_master_volume(self : Driver, volume : Double) -> Unit {
  self.master.gain().set_value(@audio.clamp_volume(volume))
}
