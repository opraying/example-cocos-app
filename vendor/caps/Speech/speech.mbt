///|
/// Portable Speech-to-Text (STT) and Text-to-Speech (TTS) capability
/// (`supported_targets = "native+js"`, 0 C stubs).
///
/// Maps onto `SFSpeechRecognizer` / `AVSpeechSynthesizer` on Apple,
/// `SpeechRecognizer` / `TextToSpeech` on Android, WinRT `SpeechRecognizer` /
/// `SpeechSynthesizer` on Windows, `speech-dispatcher` on Linux, and
/// `SpeechRecognition` / `window.speechSynthesis` on Web.

///|
/// Options controlling a speech recognition (STT) session.
#derive(Eq, Debug)
pub(all) struct SttOptions {
  locale : String
  interim_results : Bool
  on_device_only : Bool
}

///|
/// Creates an `SttOptions` with sensible defaults (`en-US`, interim results enabled).
pub fn SttOptions::new(
  locale~ : String = "en-US",
  interim_results~ : Bool = true,
  on_device_only~ : Bool = false,
) -> SttOptions {
  { locale, interim_results, on_device_only, }
}

///|
/// Speech recognition transcript event emitted during an STT session.
#derive(Eq, Debug)
pub(all) struct SttTranscript {
  text : String
  is_final : Bool
  confidence : Double
}

///|
/// Metadata describing an installed text-to-speech voice.
#derive(Eq, Debug)
pub(all) struct TtsVoice {
  id : String
  name : String
  locale : String
}

///|
/// Utterance specification for text-to-speech playback.
#derive(Eq, Debug)
pub(all) struct TtsSpeakSpec {
  text : String
  locale : String
  voice_id : String?
  rate : Double
  pitch : Double
  volume : Double
}

///|
/// Creates a `TtsSpeakSpec` with default rate/pitch/volume (`1.0`).
pub fn TtsSpeakSpec::new(
  text : String,
  locale~ : String = "en-US",
  voice_id~ : String? = None,
  rate~ : Double = 1.0,
  pitch~ : Double = 1.0,
  volume~ : Double = 1.0,
) -> TtsSpeakSpec {
  { text, locale, voice_id, rate, pitch, volume, }
}

///|
/// Platform driver contract for Speech-to-Text and Text-to-Speech.
pub(open) trait SpeechDriver {
  fn is_stt_available(Self) -> Bool
  fn start_stt(Self, SttOptions, (SttTranscript) -> Unit) -> Result[
    Unit,
    String,
  ]
  fn stop_stt(Self) -> Unit
  fn is_tts_available(Self) -> Bool
  fn voices(Self) -> Array[TtsVoice]
  fn speak(Self, TtsSpeakSpec) -> Result[Unit, String]
  fn stop_speaking(Self) -> Unit
}

///|
fn default_memory_voices() -> Array[TtsVoice] {
  [
    { id: "mem-en-us", name: "Memory English (US)", locale: "en-US", },
    { id: "mem-ja-jp", name: "Memory Japanese", locale: "ja-JP", },
  ]
}

///|
/// Deterministic in-memory `SpeechDriver` for tests and headless environments.
pub struct MemorySpeechDriver {
  priv stt_available : Bool
  priv tts_available : Bool
  priv mut stt_listening : Bool
  priv mut stt_options : SttOptions?
  priv mut stt_listener : ((SttTranscript) -> Unit)?
  priv mut tts_speaking : Bool
  priv available_voices : Array[TtsVoice]
  priv spoken : Array[TtsSpeakSpec]
}

///|
/// Constructs a `MemorySpeechDriver` with configurable STT/TTS availability and voices.
pub fn MemorySpeechDriver::new(
  stt_available~ : Bool = true,
  tts_available~ : Bool = true,
  voices~ : Array[TtsVoice] = default_memory_voices(),
) -> MemorySpeechDriver {
  {
    stt_available,
    tts_available,
    stt_listening: false,
    stt_options: None,
    stt_listener: None,
    tts_speaking: false,
    available_voices: voices.copy(),
    spoken: [],
  }
}

///|
/// Appends an additional voice to the simulated TTS voice catalog.
pub fn MemorySpeechDriver::add_voice(
  self : MemorySpeechDriver,
  voice : TtsVoice,
) -> Unit {
  self.available_voices.push(voice)
}

///|
/// Returns whether an STT recognition session is currently active.
pub fn MemorySpeechDriver::is_stt_listening(self : MemorySpeechDriver) -> Bool {
  self.stt_listening
}

///|
/// Returns the active STT options if currently listening.
pub fn MemorySpeechDriver::active_stt_options(
  self : MemorySpeechDriver,
) -> SttOptions? {
  self.stt_options
}

///|
/// Simulates an incoming STT transcript. Returns `true` if delivered to the
/// active listener (respecting `SttOptions::interim_results`).
pub fn MemorySpeechDriver::simulate_transcript(
  self : MemorySpeechDriver,
  transcript : SttTranscript,
) -> Bool {
  if !self.stt_listening {
    return false
  }
  match self.stt_options {
    Some(opts) if !opts.interim_results && !transcript.is_final => return false
    _ => ()
  }
  match self.stt_listener {
    Some(cb) => {
      cb(transcript)
      true
    }
    None => false
  }
}

///|
/// Returns whether TTS playback is currently marked active.
pub fn MemorySpeechDriver::is_speaking(self : MemorySpeechDriver) -> Bool {
  self.tts_speaking
}

///|
/// Returns a copy of all utterances accepted by `speak`.
pub fn MemorySpeechDriver::spoken_utterances(
  self : MemorySpeechDriver,
) -> Array[TtsSpeakSpec] {
  self.spoken.copy()
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn is_stt_available(self) {
  self.stt_available
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn start_stt(
  self,
  options,
  on_transcript,
) {
  if !self.stt_available {
    return Err("stt unavailable")
  }
  if options.locale.trim().to_owned() == "" {
    return Err("stt locale must not be empty")
  }
  self.stt_listening = true
  self.stt_options = Some(options)
  self.stt_listener = Some(on_transcript)
  Ok(())
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn stop_stt(self) {
  self.stt_listening = false
  self.stt_options = None
  self.stt_listener = None
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn is_tts_available(self) {
  self.tts_available
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn voices(self) {
  if self.tts_available {
    self.available_voices.copy()
  } else {
    []
  }
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn speak(self, spec) {
  if !self.tts_available {
    return Err("tts unavailable")
  }
  if spec.text.trim().to_owned() == "" {
    return Err("tts text must not be empty")
  }
  match spec.voice_id {
    Some(vid) => {
      let mut found = false
      for v in self.available_voices {
        if v.id == vid {
          found = true
          break
        }
      }
      if !found {
        return Err("unknown tts voice id: \{vid}")
      }
    }
    None => ()
  }
  self.spoken.push(spec)
  self.tts_speaking = true
  Ok(())
}

///|
pub impl SpeechDriver for MemorySpeechDriver with fn stop_speaking(self) {
  self.tts_speaking = false
}

///|
/// High-level portable host facade over any `SpeechDriver`.
pub struct SpeechHost(&SpeechDriver)

///|
/// Wraps a concrete `SpeechDriver` implementation in a `SpeechHost`.
pub fn[D : SpeechDriver] SpeechHost::new(driver : D) -> SpeechHost {
  SpeechHost(driver)
}

///|
/// Wraps a trait object `&SpeechDriver` in a `SpeechHost`.
pub fn SpeechHost::new_dyn(driver : &SpeechDriver) -> SpeechHost {
  SpeechHost(driver)
}

///|
/// Returns whether speech recognition (STT) is available.
pub fn SpeechHost::is_stt_available(self : SpeechHost) -> Bool {
  self.0.is_stt_available()
}

///|
/// Starts a speech recognition session and delivers transcripts to `on_transcript`.
pub fn SpeechHost::start_stt(
  self : SpeechHost,
  options : SttOptions,
  on_transcript : (SttTranscript) -> Unit,
) -> Result[Unit, String] {
  self.0.start_stt(options, on_transcript)
}

///|
/// Stops any active speech recognition session.
pub fn SpeechHost::stop_stt(self : SpeechHost) -> Unit {
  self.0.stop_stt()
}

///|
/// Returns whether text-to-speech (TTS) is available.
pub fn SpeechHost::is_tts_available(self : SpeechHost) -> Bool {
  self.0.is_tts_available()
}

///|
/// Returns all available TTS voices.
pub fn SpeechHost::voices(self : SpeechHost) -> Array[TtsVoice] {
  self.0.voices()
}

///|
/// Filters available TTS voices matching the given locale prefix (case-insensitive).
pub fn SpeechHost::voices_for_locale(
  self : SpeechHost,
  locale : String,
) -> Array[TtsVoice] {
  let needle = locale.trim().to_owned().to_lower()
  let out : Array[TtsVoice] = []
  for v in self.0.voices() {
    if v.locale.to_lower().has_prefix(needle) {
      out.push(v)
    }
  }
  out
}

///|
/// Synthesizes and speaks the requested utterance.
pub fn SpeechHost::speak(
  self : SpeechHost,
  spec : TtsSpeakSpec,
) -> Result[Unit, String] {
  self.0.speak(spec)
}

///|
/// Stops any active speech synthesis playback.
pub fn SpeechHost::stop_speaking(self : SpeechHost) -> Unit {
  self.0.stop_speaking()
}
