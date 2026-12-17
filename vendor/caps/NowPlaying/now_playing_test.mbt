///|
test "NowPlayingHost set_info, clear, and remote command dispatch" {
  let drv = @now_playing.MemoryNowPlayingDriver::new()
  let host = @now_playing.NowPlayingHost::new(drv)
  assert_true(host.is_supported())
  assert_eq(drv.current_info(), None)

  let info = @now_playing.NowPlayingInfo::new(
    "North Wind",
    artist="Sample Band",
    album="Field Notes",
    artwork_mime=Some("image/png"),
    artwork_bytes=b"\x89PNG",
    duration_sec=242.0,
    position_sec=30.5,
    playback_rate=1.0,
    is_playing=true,
  )
  assert_true(host.set_info(info))
  assert_eq(drv.current_info(), Some(info))
  assert_eq(drv.update_count(), 1)

  let commands : Array[@now_playing.MediaRemoteCommand] = []
  host.on_command(fn(cmd) { commands.push(cmd) })
  drv.simulate_command(@now_playing.MediaRemoteCommand::Pause)
  drv.simulate_command(@now_playing.MediaRemoteCommand::TogglePlayPause)
  drv.simulate_command(@now_playing.MediaRemoteCommand::NextTrack)
  drv.simulate_command(@now_playing.MediaRemoteCommand::PreviousTrack)
  drv.simulate_command(@now_playing.MediaRemoteCommand::SeekTo(95.0))
  drv.simulate_command(@now_playing.MediaRemoteCommand::SkipForward(15.0))
  drv.simulate_command(@now_playing.MediaRemoteCommand::SkipBackward(10.0))
  drv.simulate_command(@now_playing.MediaRemoteCommand::Play)
  assert_eq(commands, [
    @now_playing.MediaRemoteCommand::Pause,
    @now_playing.MediaRemoteCommand::TogglePlayPause,
    @now_playing.MediaRemoteCommand::NextTrack,
    @now_playing.MediaRemoteCommand::PreviousTrack,
    @now_playing.MediaRemoteCommand::SeekTo(95.0),
    @now_playing.MediaRemoteCommand::SkipForward(15.0),
    @now_playing.MediaRemoteCommand::SkipBackward(10.0),
    @now_playing.MediaRemoteCommand::Play,
  ])

  host.clear()
  assert_eq(drv.current_info(), None)
}

///|
test "NowPlayingHost unsupported driver rejects set_info" {
  let drv = @now_playing.MemoryNowPlayingDriver::new(supported=false)
  let host = @now_playing.NowPlayingHost::new_dyn(drv)
  assert_false(host.is_supported())
  assert_false(host.set_info(@now_playing.NowPlayingInfo::new("Track")))
  assert_eq(drv.current_info(), None)
  assert_eq(drv.update_count(), 0)
}
