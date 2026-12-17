///|
/// The caps adapter against the headless `MemoryAudioGraphDriver`:
/// PCM upload, one-shot play, master volume, pump and stop all map
/// onto graph calls without audio hardware.
#cfg(target = "native")
test "caps adapter drives the memory graph driver" {
  let driver = Driver::new(@caps_audio.MemoryAudioGraphDriver::new())
  let pcm : @audio.Pcm = {
    samples: FixedArray::make(4800, Float::from_double(0.1)),
    rate: 48000,
    channels: 1,
  }
  let sound = driver.create_pcm(pcm)
  assert_true(sound.index() >= 0)
  let voice = driver.play(sound, volume=0.5, pitch=1.0, pan=0.0)
  assert_true(voice.index() >= 0)
  driver.set_master_volume(0.8)
  driver.pump()
  driver.stop(voice)
}
