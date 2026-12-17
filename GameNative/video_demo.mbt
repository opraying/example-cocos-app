///|
/// Video sprite demo: a caps `VideoDriver` (AVFoundation on macOS)
/// feeds frames into the engine's `Video` visual, which pulls the
/// current frame at draw evaluation and re-uploads its texture via
/// the plan's texture updates (`GpuCore::submit_to`). The engine core
/// stays caps-free — the driver trait object is injected by the host
/// layer (`@vidhost.macos_video_driver()` on Apple platforms).

///|
#cfg(target="native")
pub fn build_video_demo(
  gpu : &@core.TextureHost,
  driver : &@caps_video.VideoDriver,
) -> @director.Director[Unit] {
  let src = driver.open_source(
    @caps_video.VideoSource::Bytes(video_fixture_mp4()),
  )
  if src <= 0 {
    abort("video demo: open failed: " + driver.last_error())
  }
  ignore(driver.set_looping(src, true))
  ignore(driver.play(src))
  let (w, h, first) = match driver.frame_rgba(src) {
    Some(frame) => frame
    None => abort("video demo: first frame unavailable")
  }
  let tex = gpu.create_texture(w, h, first)
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(three_design),
  )
  // Display size: the source scaled to the 960-wide design width.
  let scale = 960.0 / w.to_double()
  let _ = d.scene.spawn(
    visual=Video(
      @scene.VideoSource(
        tex,
        () => driver.frame_rgba(src),
        size=@math.Size(960, h.to_double() * scale),
      ),
    ),
    pos=v(480, 320),
    anchor=wv(0.5, 0.5),
  )
  d
}
