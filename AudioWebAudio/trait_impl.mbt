///|
/// `Driver` as the game-facing `AudioDriver` trait object.

///|
pub impl @game.AudioDriver for Driver with fn create_pcm(self, pcm) {
  Driver::create_pcm(self, pcm)
}

///|
pub impl @game.AudioDriver for Driver with fn play(
  self,
  sound,
  volume,
  pitch,
  pan,
) {
  Driver::play(self, sound, volume~, pitch~, pan~)
}

///|
pub impl @game.AudioDriver for Driver with fn set_master_volume(self, volume) {
  Driver::set_master_volume(self, volume)
}

///|
pub impl @game.AudioDriver for Driver with fn pump(self) {
  Driver::pump(self)
}
