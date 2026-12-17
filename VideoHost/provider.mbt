///|
/// Host video provider for three's native `VideoTexture`: frames
/// are pulled from a caps `VideoDriver` (Apple AVFoundation on
/// macOS). `open_video*` returns the element value to hand to
/// `@three_core.VideoTexture::new`; the registered provider reads
/// the caps handle back out of it on every frame pull.

///|
/// The process-wide macOS video driver (created lazily, shared by
/// the provider registration and every `open_video*` call so
/// handles stay in one namespace).
let _macos_driver : Ref[&@caps_video.VideoDriver?] = { val: None }

///|
/// The shared macOS caps video driver, created on first use.
pub fn macos_video_driver() -> &@caps_video.VideoDriver {
  match _macos_driver.val {
    Some(d) => d
    None => {
      let d : &@caps_video.VideoDriver =
        @caps_apple.AppleVideoDriver::new()
      _macos_driver.val = Some(d)
      d
    }
  }
}

///|
/// Open a video source on `driver` and wrap its handle as a three
/// video element value. Aborts when the source cannot open.
pub fn open_video(
  driver : &@caps_video.VideoDriver,
  src : @caps_video.VideoSource,
) -> @three_core.JsValue {
  let handle = driver.open_source(src)
  if handle <= 0 {
    abort("VideoHost: open failed: " + driver.last_error())
  }
  let m : Map[String, @three_core.JsValue] = Map([])
  m["__host_video"] = @three_core.JsValue::BoolV(true)
  m["handle"] = @three_core.JsValue::NumV(handle.to_double())
  @three_core.JsValue::ObjV(m)
}

///|
/// Open in-memory media bytes on the shared macOS driver.
pub fn open_video_bytes(bytes : Bytes) -> @three_core.JsValue {
  open_video(
    macos_video_driver(), @caps_video.VideoSource::Bytes(bytes),
  )
}

///|
/// Register `driver` as three's host video frame provider.
pub fn install_video_provider(
  driver : &@caps_video.VideoDriver,
) -> Unit {
  @three_core.register_host_video_provider(video => {
    match video {
      @three_core.JsValue::ObjV(m) =>
        match m.get("handle") {
          Some(@three_core.JsValue::NumV(n)) =>
            match driver.frame_rgba(n.to_int()) {
              Some((w, h, rgba)) => {
                let out : Array[Double] = []
                for i in 0..<rgba.length() {
                  out.push(rgba[i].to_double())
                }
                Some((w, h, out))
              }
              None => None
            }
          _ => None
        }
      _ => None
    }
  })
}

///|
/// Install the macOS (AVFoundation) video provider. Call once at
/// host startup before creating video textures.
pub fn install_macos_video_provider() -> Unit {
  install_video_provider(macos_video_driver())
}
