///|
/// Portable OS Now Playing metadata & lock-screen / headset media remote command
/// capability (`supported_targets = "native+js"`, 0 C stubs).
///
/// Maps onto `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` on Apple,
/// `MediaSessionCompat` on Android, `SystemMediaTransportControls` on Windows,
/// MPRIS2 D-Bus (`org.mpris.MediaPlayer2.Player`) on Linux, and
/// `navigator.mediaSession` on Web.

///|
/// Media playback metadata published to system lock-screen and control center surfaces.
#derive(Eq, Debug)
pub(all) struct NowPlayingInfo {
  title : String
  artist : String
  album : String
  artwork_mime : String?
  artwork_bytes : Bytes
  duration_sec : Double
  position_sec : Double
  playback_rate : Double
  is_playing : Bool
}

///|
/// Creates a `NowPlayingInfo` with sensible defaults for optional metadata fields.
pub fn NowPlayingInfo::new(
  title : String,
  artist~ : String = "",
  album~ : String = "",
  artwork_mime~ : String? = None,
  artwork_bytes~ : Bytes = b"",
  duration_sec~ : Double = 0.0,
  position_sec~ : Double = 0.0,
  playback_rate~ : Double = 1.0,
  is_playing~ : Bool = false,
) -> NowPlayingInfo {
  {
    title,
    artist,
    album,
    artwork_mime,
    artwork_bytes,
    duration_sec,
    position_sec,
    playback_rate,
    is_playing,
  }
}

///|
/// Remote transport command originating from OS media controls, lock screen,
/// Bluetooth headset, or hardware media keys.
#derive(Eq, Debug)
pub(all) enum MediaRemoteCommand {
  Play
  Pause
  TogglePlayPause
  NextTrack
  PreviousTrack
  SeekTo(Double)
  SkipForward(Double)
  SkipBackward(Double)
}

///|
/// Platform driver contract for publishing Now Playing state and receiving
/// media remote commands.
pub(open) trait NowPlayingDriver {
  fn is_supported(Self) -> Bool
  fn set_info(Self, NowPlayingInfo) -> Bool
  fn clear(Self) -> Unit
  fn on_command(Self, (MediaRemoteCommand) -> Unit) -> Unit
}

///|
/// Deterministic in-memory `NowPlayingDriver` for tests and headless environments.
pub struct MemoryNowPlayingDriver {
  priv supported : Bool
  priv mut current : NowPlayingInfo?
  priv updates : Array[NowPlayingInfo]
  priv listeners : Array[(MediaRemoteCommand) -> Unit]
}

///|
/// Constructs a `MemoryNowPlayingDriver`.
pub fn MemoryNowPlayingDriver::new(
  supported~ : Bool = true,
) -> MemoryNowPlayingDriver {
  { supported, current: None, updates: [], listeners: [], }
}

///|
/// Returns the currently published `NowPlayingInfo`, or `None` if cleared.
pub fn MemoryNowPlayingDriver::current_info(
  self : MemoryNowPlayingDriver,
) -> NowPlayingInfo? {
  self.current
}

///|
/// Returns the total number of successful `set_info` updates recorded.
pub fn MemoryNowPlayingDriver::update_count(
  self : MemoryNowPlayingDriver,
) -> Int32 {
  self.updates.length()
}

///|
/// Simulates a media remote command from the OS or hardware controls.
pub fn MemoryNowPlayingDriver::simulate_command(
  self : MemoryNowPlayingDriver,
  command : MediaRemoteCommand,
) -> Unit {
  for cb in self.listeners {
    cb(command)
  }
}

///|
pub impl NowPlayingDriver for MemoryNowPlayingDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl NowPlayingDriver for MemoryNowPlayingDriver with fn set_info(
  self,
  info,
) {
  if !self.supported {
    return false
  }
  self.current = Some(info)
  self.updates.push(info)
  true
}

///|
pub impl NowPlayingDriver for MemoryNowPlayingDriver with fn clear(self) {
  self.current = None
}

///|
pub impl NowPlayingDriver for MemoryNowPlayingDriver with fn on_command(
  self,
  cb,
) {
  self.listeners.push(cb)
}

///|
/// High-level portable host facade over any `NowPlayingDriver`.
pub struct NowPlayingHost(&NowPlayingDriver)

///|
/// Wraps a concrete `NowPlayingDriver` implementation in a `NowPlayingHost`.
pub fn[D : NowPlayingDriver] NowPlayingHost::new(driver : D) -> NowPlayingHost {
  NowPlayingHost(driver)
}

///|
/// Wraps a trait object `&NowPlayingDriver` in a `NowPlayingHost`.
pub fn NowPlayingHost::new_dyn(driver : &NowPlayingDriver) -> NowPlayingHost {
  NowPlayingHost(driver)
}

///|
/// Returns whether Now Playing integration is supported on the current host.
pub fn NowPlayingHost::is_supported(self : NowPlayingHost) -> Bool {
  self.0.is_supported()
}

///|
/// Publishes updated Now Playing metadata and playback state.
pub fn NowPlayingHost::set_info(
  self : NowPlayingHost,
  info : NowPlayingInfo,
) -> Bool {
  self.0.set_info(info)
}

///|
/// Clears the current Now Playing session from OS media controls.
pub fn NowPlayingHost::clear(self : NowPlayingHost) -> Unit {
  self.0.clear()
}

///|
/// Registers a callback invoked when the OS dispatches a media remote command.
pub fn NowPlayingHost::on_command(
  self : NowPlayingHost,
  cb : (MediaRemoteCommand) -> Unit,
) -> Unit {
  self.0.on_command(cb)
}
