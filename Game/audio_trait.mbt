///|
/// Backend-neutral audio surface used by games. Implemented by the
/// native `AudioWebAudio.Driver` (CoreAudio via `opraying/webaudio`)
/// and the browser driver (Web Audio via `WebAudioBrowser`).

///|
pub(open) trait AudioDriver {
  /// Upload a PCM buffer; returns its generational `Sound` handle.
  fn create_pcm(Self, @audio.Pcm) -> @audio.Sound
  /// Play once: `volume`, `pitch` (playback rate), `pan` (-1..1).
  fn play(Self, @audio.Sound, Double, Double, Double) -> @audio.Voice
  /// Set master volume (clamped 0..1 by implementations).
  fn set_master_volume(Self, Double) -> Unit
  /// Pump audio rendering; call at frame rate.
  fn pump(Self) -> Unit
}

///|
/// Portable silent `AudioDriver` used when a shell omits audio or WebAudio is
/// unavailable (e.g. headless CI).
pub struct NullAudioDriver {
  priv sounds : @arena.Arena[@audio.SoundInfo]
}

///|
pub fn NullAudioDriver::new() -> NullAudioDriver {
  { sounds: @arena.Arena::new(), }
}

///|
pub impl AudioDriver for NullAudioDriver with fn create_pcm(self, pcm) {
  self.sounds.insert(pcm.info())
}

///|
pub impl AudioDriver for NullAudioDriver with fn play(
  _self,
  _sound,
  _volume,
  _pitch,
  _pan,
) {
  @arena.Handle::from_raw(-1)
}

///|
pub impl AudioDriver for NullAudioDriver with fn set_master_volume(
  _self,
  _volume,
) {
  ()
}

///|
pub impl AudioDriver for NullAudioDriver with fn pump(_self) {
  ()
}
