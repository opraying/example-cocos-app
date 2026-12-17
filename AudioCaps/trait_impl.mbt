///|
/// `Driver` as the game-facing `AudioDriver` trait object.

///|
pub impl[G : @caps_audio.AudioGraphDriver] @game.AudioDriver for Driver[G] with fn create_pcm(
  self,
  pcm,
) {
  Driver::create_pcm(self, pcm)
}

///|
pub impl[G : @caps_audio.AudioGraphDriver] @game.AudioDriver for Driver[G] with fn play(
  self,
  sound,
  volume,
  pitch,
  pan,
) {
  Driver::play(self, sound, volume~, pitch~, pan~)
}

///|
pub impl[G : @caps_audio.AudioGraphDriver] @game.AudioDriver for Driver[G] with fn set_master_volume(
  self,
  volume,
) {
  Driver::set_master_volume(self, volume)
}

///|
pub impl[G : @caps_audio.AudioGraphDriver] @game.AudioDriver for Driver[G] with fn pump(
  self,
) {
  Driver::pump(self)
}
