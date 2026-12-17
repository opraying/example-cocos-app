///|
/// Browser counterpart of `VideoHost` (native-only): a shared
/// `CapsWeb` `HTMLVideoElement` driver behind the same caps
/// `VideoDriver` contract, registration with three core's host
/// video provider (mirroring `VideoHost::install_video_provider`'s
/// handle protocol), and the portable `Video`-visual demo builder
/// for `cmd/Web` (the web analogue of `GameNative`'s
/// `build_video_demo`, which is gated on the macOS driver).
///
/// Note: three core's JS path uses real DOM `<video>` elements
/// directly, so its `register_host_video_provider` is a no-op stub
/// on this target; the registration below keeps the install call
/// identical across targets and correct if the provider seam is
/// ever enabled on JS.

///|
let _web_video_driver : Ref[&@caps_video.VideoDriver?] = { val: None }

///|
/// The shared browser caps video driver, created on first use.
pub fn web_video_driver() -> &@caps_video.VideoDriver {
  match _web_video_driver.val {
    Some(d) => d
    None => {
      let d : &@caps_video.VideoDriver =
        @caps_web.WebVideoDriver::new()
      _web_video_driver.val = Some(d)
      d
    }
  }
}

///|
/// Open a video source on `driver` and wrap its handle as a three
/// video element value. Aborts when the source cannot open.
pub fn open_web_video(
  driver : &@caps_video.VideoDriver,
  src : @caps_video.VideoSource,
) -> @three_core.JsValue {
  let handle = driver.open_source(src)
  if handle <= 0 {
    abort("BackendWebGPUWeb: video open failed: " + driver.last_error())
  }
  // On JS, three's `JsValue` is the opaque JS value itself (the
  // native `ObjV` enum protocol does not exist): build a plain
  // object carrying the same fields `VideoHost::open_video` sets.
  let obj = @three_core.JsValue::object()
  obj.set("__host_video", @three_core.JsValue::of(true))
  obj.set("handle", @three_core.JsValue::of(handle.to_double()))
  obj
}

///|
/// Register `driver` as three's host video frame provider.
pub fn install_video_provider(
  driver : &@caps_video.VideoDriver,
) -> Unit {
  @three_core.register_host_video_provider(video => {
    let handle = video.get("handle")
    if handle.is_undefined() || handle.is_null() {
      None
    } else {
      let n : Double = handle.cast()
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
    }
  })
}

///|
/// Install the browser (`HTMLVideoElement` via CapsWeb) video
/// provider. Call once at host startup before creating video
/// textures.
pub fn install_web_video_provider() -> Unit {
  install_video_provider(web_video_driver())
}

///|
extern "js" fn bw_location_wants_video_demo() -> Bool =
  #|() => {
  #|  try {
  #|    return typeof location !== "undefined" && !!location &&
  #|      String(location.search || "").indexOf("demo=video") >= 0;
  #|  } catch { return false; }
  #|}

///|
/// Whether the page URL selects the video demo (`?demo=video`);
/// the default web demo remains the portable fireworks game.
pub fn browser_wants_video_demo() -> Bool {
  bw_location_wants_video_demo()
}

///|
/// Video sprite demo for the browser: the CapsWeb driver feeds
/// the embedded fixture (via blob URL) into the engine `Video`
/// visual, mirroring `GameNative::build_video_demo` with the
/// driver injected from this host layer. Element metadata loads
/// asynchronously on the web, so when no frame is ready yet the
/// texture is seeded with a solid 320x180 placeholder at the
/// fixture's dimensions; the `Video` visual re-pulls
/// `frame_rgba` on every draw and replaces it.
pub fn build_video_demo_browser(
  gpu : &@core.TextureHost,
) -> @director.Director[Unit] {
  let driver = web_video_driver()
  let src = driver.open_source(
    @caps_video.VideoSource::Bytes(@game.video_fixture_mp4()),
  )
  if src <= 0 {
    abort("video demo (web): open failed: " + driver.last_error())
  }
  ignore(driver.set_looping(src, true))
  ignore(driver.play(src))
  let (w, h, first) = match driver.frame_rgba(src) {
    Some(frame) => frame
    None => {
      let bytes : Array[Byte] = []
      let (r, g, b, a) : (Int32, Int32, Int32, Int32) = (32, 64, 128, 255)
      for _i in 0..<(320 * 180) {
        bytes.push(r.to_byte())
        bytes.push(g.to_byte())
        bytes.push(b.to_byte())
        bytes.push(a.to_byte())
      }
      (320, 180, Bytes::from_array(bytes))
    }
  }
  let tex = gpu.create_texture(w, h, first)
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(@game.three_design),
  )
  // Display size: the 320x180 source scaled to the 960-wide design width.
  let scale = 960.0 / w.to_double()
  let _ = d.scene.spawn(
    visual=Video(
      @scene.VideoSource(
        tex,
        () => driver.frame_rgba(src),
        size=@math.Size(960, h.to_double() * scale),
      ),
    ),
    pos=@math.Vec2(480.0, 320.0),
    anchor=@math.Vec2(0.5, 0.5),
  )
  d
}
