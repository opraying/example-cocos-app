///|
/// Video sprite demo: a caps `VideoDriver` (AVFoundation on macOS)
/// feeds frames into a cocos sprite texture, re-uploaded in place
/// every tick (`TextureHost.upload_texture`). The engine core stays
/// caps-free — the driver trait object comes from the host layer
/// (`@vidhost.macos_video_driver()`).

///|
#cfg(target = "native")
pub fn build_video_demo(
  gpu : &@core.TextureHost,
) -> @director.Director[Unit] {
  let driver = @vidhost.macos_video_driver()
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
  let node = d.scene.spawn(
    visual=Sprite(
      @scene.Image(tex, @math.Size(w.to_double(), h.to_double())),
    ),
    pos=v(480, 320),
    anchor=wv(0.5, 0.5),
  )
  // 320x180 source scaled to fill the 960-wide design width.
  let scale = 960.0 / w.to_double()
  ignore(d.scene.node(node).set_scale(v(scale, scale)))
  let _script = d.script(() => {
    while true {
      match driver.frame_rgba(src) {
        Some((fw, fh, bytes)) => gpu.upload_texture(tex, fw, fh, bytes)
        None => ()
      }
      d.next_frame()
    }
  })
  d
}
