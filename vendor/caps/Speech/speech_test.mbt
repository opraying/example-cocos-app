///|
test "SpeechHost STT session, interim filtering, and stop lifecycle" {
  let drv = @speech.MemorySpeechDriver::new()
  let host = @speech.SpeechHost::new(drv)
  assert_true(host.is_stt_available())
  assert_false(drv.is_stt_listening())

  let transcripts : Array[@speech.SttTranscript] = []
  let opts = @speech.SttOptions::new(
    locale="en-US",
    interim_results=false,
    on_device_only=true,
  )
  assert_eq(host.start_stt(opts, fn(t) { transcripts.push(t) }), Ok(()))
  assert_true(drv.is_stt_listening())
  assert_eq(drv.active_stt_options(), Some(opts))

  // Interim result is filtered out when interim_results=false.
  assert_false(
    drv.simulate_transcript({ text: "hel", is_final: false, confidence: 0.4, }),
  )
  assert_true(
    drv.simulate_transcript({
      text: "hello world",
      is_final: true,
      confidence: 0.96,
    }),
  )
  assert_eq(transcripts.length(), 1)
  assert_eq(transcripts[0].text, "hello world")

  host.stop_stt()
  assert_false(drv.is_stt_listening())
  assert_false(
    drv.simulate_transcript({
      text: "after stop",
      is_final: true,
      confidence: 1.0,
    }),
  )
}

///|
test "SpeechHost TTS voices, speak validation, and stop_speaking" {
  let drv = @speech.MemorySpeechDriver::new()
  drv.add_voice({
    id: "mem-en-gb",
    name: "Memory English (UK)",
    locale: "en-GB",
  })
  let host = @speech.SpeechHost::new_dyn(drv)
  assert_true(host.is_tts_available())
  assert_eq(host.voices().length(), 3)
  assert_eq(host.voices_for_locale("en").length(), 2)
  assert_eq(host.voices_for_locale("ja-jp").length(), 1)

  assert_true(host.speak(@speech.TtsSpeakSpec::new("   ")) is Err(_))
  assert_true(
    host.speak(@speech.TtsSpeakSpec::new("Hi", voice_id=Some("missing-voice")))
    is Err(_),
  )

  let spec = @speech.TtsSpeakSpec::new(
    "Welcome to App",
    locale="en-GB",
    voice_id=Some("mem-en-gb"),
    rate=1.1,
    pitch=1.0,
    volume=0.85,
  )
  assert_eq(host.speak(spec), Ok(()))
  assert_true(drv.is_speaking())
  assert_eq(drv.spoken_utterances(), [spec])

  host.stop_speaking()
  assert_false(drv.is_speaking())
}

///|
test "SpeechHost unavailable STT and TTS return errors" {
  let host = @speech.SpeechHost::new(
    @speech.MemorySpeechDriver::new(stt_available=false, tts_available=false, voices=[]),
  )
  assert_false(host.is_stt_available())
  assert_false(host.is_tts_available())
  assert_true(host.start_stt(@speech.SttOptions::new(), fn(_) { () }) is Err(_))
  assert_true(host.speak(@speech.TtsSpeakSpec::new("hello")) is Err(_))
}
