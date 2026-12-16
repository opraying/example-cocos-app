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
