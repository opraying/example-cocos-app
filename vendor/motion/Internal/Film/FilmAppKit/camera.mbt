///|
/// Failures while driving or capturing the UI.
pub suberror FilmError {
  NoView(String)
  CaptureFailed(String)
  ActionFailed(String)
  FfmpegNotFound
  EncodeFailed(String)
  /// An invalid setting: the environment variable (or field) and why.
  BadOption(String, String)
}

///|
pub impl Show for FilmError with fn output(self, logger) {
  match self {
    NoView(id) => logger.write_string("no view with testid \{id}")
    CaptureFailed(name) => logger.write_string("capture failed for \{name}")
    ActionFailed(what) => logger.write_string("action failed: \{what}")
    FfmpegNotFound =>
      logger.write_string(
        "ffmpeg not found: install it (brew install ffmpeg) or set FFMPEG=/path/to/ffmpeg",
      )
    EncodeFailed(why) => logger.write_string("mp4 encode failed: \{why}")
    BadOption(name, why) => logger.write_string("invalid \{name}: \{why}")
  }
}

///|
/// Records an `AppKitSurface` into a `@Film.Reel`. The drawn cursor is
/// separate from the real UI: it only moves when you tell it to.
pub struct Camera {
  priv capture : (Double, (Double, Double)?, Bool) -> Bytes
  priv options : Options
  priv reel : @Film.Reel
  priv mut cursor : (Double, Double)?
  priv mut pending_click : Bool
}

///|
/// A camera over any renderer instead of an `AppKitSurface`, for example a
/// Core Animation layer tree frozen at a chosen time. The scene is
/// `size` points; for every `snap` / `tick` the camera allocates an RGBA
/// bitmap of `size * options.scale` pixels (its size set in points, so drawing
/// is scaled) and calls `draw(rep)`, then adds the cursor and encodes PNG.
/// `draw` typically fetches `NSGraphicsContext::graphics_context_with_bitmap_image_rep(rep)`
/// and renders into its CGContext. There is no view tree, so `point_at`,
/// `click` and `type_` raise; drive the cursor with `point_xy`.
pub fn Camera::from_renderer(
  size~ : (Double, Double),
  draw : (@AppKit.NSBitmapImageRep) -> Unit raise,
  title~ : String,
  options~ : Options = Options::default(),
) -> Camera {
  {
    capture: (scale, cursor, click) => {
      guard new_rep(size.0, size.1, scale) is Some(rep) else { return b"" }
      draw(rep) catch {
        _ => return b""
      }
      finish_png(rep, size.1, cursor, click)
    },
    options,
    reel: @Film.Reel::new(
      title~,
      scale=options.scale,
      burst_frames=options.svg_burst_frames,
    ),
    cursor: None,
    pending_click: false,
  }
}

///|
/// Move the drawn cursor to the centre of `testid`. With `click=true` the
/// next snapshot also shows a click ring. Does not touch the real UI.
pub fn Camera::point_at(
  _self : Camera,
  testid : String,
  click~ : Bool = false,
) -> Unit raise {
  ignore(click)
  raise NoView(testid)
}

///|
/// Move the drawn cursor to an explicit point `(x, y)` in window coordinates
/// (top-left origin, in points). Useful for smooth cursor sweeps and drags.
pub fn Camera::point_xy(
  self : Camera,
  x : Double,
  y : Double,
  click~ : Bool = false,
) -> Unit {
  self.cursor = Some((x, y))
  self.pending_click = click
}

///|
/// Point at `testid` with a click ring, then really click it.
pub fn Camera::click(_self : Camera, testid : String) -> Unit raise {
  raise NoView(testid)
}

///|
/// Type `text` into the editable view `testid`.
pub fn Camera::type_(
  _self : Camera,
  testid : String,
  text : String,
) -> Unit raise {
  ignore(text)
  raise NoView(testid)
}

///|
pub fn Camera::hide_cursor(self : Camera) -> Unit {
  self.cursor = None
  self.pending_click = false
}

///|
/// Capture the window in memory and append it as a frame, using the current
/// cursor. The pending click flag is cleared afterwards.
pub fn Camera::snap(
  self : Camera,
  name : String,
  hold~ : Double = 1.5,
  fade~ : Double = 0.35,
) -> Unit raise {
  let png = (self.capture)(self.options.scale, self.cursor, self.pending_click)
  if png.length() == 0 {
    raise CaptureFailed(name)
  }
  self.reel.push({
    name,
    png,
    hold,
    fade,
    cursor: None,
    click: false,
    tick: false,
  })
  self.pending_click = false
}

///|
/// Capture one frame on a fake clock: it lasts `1/fps` seconds in the
/// output, however long the capture really took. `fps` defaults to
/// `options.fps`. Call it in a loop (step the UI, `flush`, `tick`) to record
/// a smooth burst, or use `burst`. Ticks use the current cursor, with a click
/// ring when `click` is true.
pub fn Camera::tick(
  self : Camera,
  fps? : Int32,
  click~ : Bool = false,
) -> Unit raise {
  let fps = match fps {
    Some(f) => f
    None => self.options.fps
  }
  let png = (self.capture)(self.options.scale, self.cursor, click)
  if png.length() == 0 {
    raise CaptureFailed("tick")
  }
  self.reel.tick(png, fps~)
}

///|
/// Video frame rate (`options.fps`).
pub fn Camera::fps(self : Camera) -> Int32 {
  self.options.fps
}

///|
pub fn Camera::options(self : Camera) -> Options {
  self.options
}

///|
/// Record `seconds` of simulated time for an app whose state advances at its
/// own rate, independent of the video fps. For each of the
/// `round(seconds * fps)` video frames, `step(i)` runs once per state update
/// that has come due (`step_hz` per second of simulated time; `i` counts
/// from 0), then `render()` shows the state and one tick is captured. At 30 Hz
/// state and 60 fps video, every state step is shown for two frames; the
/// recording length is `seconds` whatever the fps.
pub fn Camera::burst(
  self : Camera,
  seconds : Double,
  step_hz : Double,
  step : (Int32) -> Unit raise,
  render : () -> Unit raise,
) -> Unit raise {
  let fps = self.options.fps.to_double()
  let frames = (seconds * fps + 0.5).floor().to_int()
  let mut done = 0
  for f in 0..<frames {
    // steps due by the end of frame f (epsilon: 4.4 * 30 must not be 131.99)
    let due = ((f + 1).to_double() * step_hz / fps + 1.0e-6).floor().to_int()
    while done < due {
      step(done)
      done += 1
    }
    render()
    self.tick()
  }
}

///|
pub fn Camera::reel(self : Camera) -> @Film.Reel {
  self.reel
}

///|
pub fn Camera::to_svg(self : Camera) -> String {
  self.reel.to_svg()
}

///|
/// Encode the reel as H.264 MP4 with ffmpeg (found via `$FFMPEG`, Homebrew
/// paths, then `$PATH`). Key frames are held, ticks play at `options.fps`, and
/// every frame is bottom-center padded onto an `options.mp4_bg` canvas like
/// the SVG; `options.mp4_crf` sets quality. Crossfades and the drawn cursor are
/// not rendered in video.
pub fn Camera::to_mp4(self : Camera, path : String) -> Unit raise {
  let fps = self.options.fps
  let bg = self.options.mp4_bg
  let crf = self.options.mp4_crf
  guard find_ffmpeg() is Some(ffmpeg) else { raise FfmpegNotFound }
  let reel = self.reel
  let schedule = reel.video_frames(fps)
  if schedule.is_empty() {
    raise EncodeFailed("reel has no frames")
  }
  let (w, h) = reel.video_size()
  // Frames go to a scratch dir as 000000.png, 000001.png, ... (symlinks to
  // each unique PNG) so ffmpeg reads a plain image sequence: no stdin pipe to
  // deadlock or SIGPIPE.
  let dir = "\{path}.frames"
  let fm = @Foundation.NSFileManager::default_manager()
  if fm.file_exists_at_path(dir) {
    fm.remove_item_at_path(dir) catch {
      _ => raise EncodeFailed("cannot clear \{dir}")
    }
  }
  fm.create_directory_at_path_with_intermediate_directories(dir, true) catch {
    _ => raise EncodeFailed("cannot create \{dir}")
  }
  defer remove_quietly(fm, dir)
  encode(fm, ffmpeg, dir, path, schedule, reel, fps, w, h, bg, crf)
}

///|
/// Write `base.svg` and/or `base.mp4` as `options.svg` / `options.mp4`
/// select, returning the paths written. ffmpeg is only needed (and looked
/// for) when mp4 is on.
pub fn Camera::write(self : Camera, base : String) -> Array[String] raise {
  let written = []
  if self.options.svg {
    let path = "\{base}.svg"
    let data = @Foundation.NSData::from_bytes(@utf8.encode(self.reel.to_svg()))
    if !data.write_to_file(path) {
      raise ActionFailed("write \{path}")
    }
    written.push(path)
  }
  if self.options.mp4 {
    let path = "\{base}.mp4"
    self.to_mp4(path)
    written.push(path)
  }
  if self.options.webp {
    let path = "\{base}.webp"
    self.to_webp(path)
    written.push(path)
  }
  written
}

///|
/// Encode the reel as an animated WebP using `img2webp` (preferred, with
/// per-frame millisecond durations) or `ffmpeg -c:v libwebp_anim` as fallback.
pub fn Camera::to_webp(self : Camera, path : String) -> Unit raise {
  let fps = self.options.fps
  let bg = self.options.mp4_bg
  let quality = self.options.webp_quality
  let reel = self.reel
  let schedule = reel.video_frames(fps)
  if schedule.is_empty() {
    raise EncodeFailed("reel has no frames")
  }
  let (w, h) = reel.video_size()
  let dir = "\{path}.frames"
  let fm = @Foundation.NSFileManager::default_manager()
  if fm.file_exists_at_path(dir) {
    fm.remove_item_at_path(dir) catch {
      _ => raise EncodeFailed("cannot clear \{dir}")
    }
  }
  fm.create_directory_at_path_with_intermediate_directories(dir, true) catch {
    _ => raise EncodeFailed("cannot create \{dir}")
  }
  defer remove_quietly(fm, dir)

  match find_tool("IMG2WEBP", "img2webp") {
    Some(img2webp) => {
      let args : Array[String] = ["-loop", "0"]
      let ffmpeg_opt = find_ffmpeg()
      for entry in schedule {
        let (idx, repeat) = entry
        let src = "\{dir}/src\{idx}.png"
        let raw = reel.frames[idx].png
        let data = @Foundation.NSData::from_bytes(raw)
        if !data.write_to_file(src) {
          raise EncodeFailed("cannot write \{src}")
        }
        let frame_path = match @Film.png_size(raw) {
          Some((fw, fh)) if fw == w && fh == h => src
          _ =>
            match ffmpeg_opt {
              Some(ff) => {
                let padded = "\{dir}/pad\{idx}.png"
                let filter = "pad=\{w}:\{h}:(\{w}-iw)/2:\{h}-ih:color=\{bg}"
                run_task(ff, [
                  "-nostdin", "-y", "-loglevel", "error", "-i", src, "-vf", filter,
                  "-frames:v", "1", padded,
                ])
                padded
              }
              None => src
            }
        }
        let mut ms = (repeat.to_double() * 1000.0 / fps.to_double() + 0.5)
          .floor()
          .to_int()
        if ms < 10 {
          ms = 10
        }
        args.push("-d")
        args.push(ms.to_string())
        args.push("-lossy")
        args.push("-q")
        args.push(quality.to_string())
        args.push(frame_path)
      }
      args.push("-o")
      args.push(path)
      run_task(img2webp, args)
    }
    None => {
      guard find_ffmpeg() is Some(ffmpeg) else { raise FfmpegNotFound }
      let mut seq = 0
      for entry in schedule {
        let (idx, repeat) = entry
        let src = "\{dir}/src\{idx}.png"
        let data = @Foundation.NSData::from_bytes(reel.frames[idx].png)
        if !data.write_to_file(src) {
          raise EncodeFailed("cannot write \{src}")
        }
        for _ in 0..<repeat {
          let name = "\{dir}/\{pad6(seq)}.png"
          fm.create_symbolic_link_at_path_with_destination_path(
            name,
            "src\{idx}.png",
          ) catch {
            _ => raise EncodeFailed("cannot link \{name}")
          }
          seq += 1
        }
      }
      let filter = "pad=\{w}:\{h}:(\{w}-iw)/2:\{h}-ih:color=\{bg}"
      run_task(ffmpeg, [
        "-nostdin",
        "-y",
        "-loglevel",
        "error",
        "-framerate",
        fps.to_string(),
        "-i",
        "\{dir}/%06d.png",
        "-vf",
        filter,
        "-c:v",
        "libwebp_anim",
        "-lossless",
        "0",
        "-quality",
        quality.to_string(),
        "-loop",
        "0",
        path,
      ])
    }
  }
}

///|
fn run_task(exe : String, args : Array[String]) -> Unit raise {
  let task = @Foundation.NSTask::new()
  task.set_executable_url(Some(@Foundation.NSURL::file_path(exe)))
  task.set_arguments(
    Some(
      @Foundation.NSArrayOf::from_array(
        args.map(a => @Foundation.NSString::from_view(a)),
      ),
    ),
  )
  task.launch_and_return_error() catch {
    _ => raise EncodeFailed("cannot launch \{exe}")
  }
  task.wait_until_exit()
  let status = task.termination_status()
  if status != 0 {
    raise EncodeFailed("\{exe} exited with status \{status}")
  }
}

///|
fn find_tool(env_var : String, bin_name : String) -> String? {
  let fm = @Foundation.NSFileManager::default_manager()
  let env = @Foundation.NSProcessInfo::process_info().environment()
  let candidates : Array[String] = []
  if env.get_str(env_var) is Some(p) && !p.is_empty() {
    candidates.push(p.to_string())
  }
  candidates.push("/opt/homebrew/bin/\{bin_name}")
  candidates.push("/usr/local/bin/\{bin_name}")
  if env.get_str("PATH") is Some(path) {
    for dir in path.to_string().split(":") {
      if !dir.is_empty() {
        candidates.push("\{dir}/\{bin_name}")
      }
    }
  }
  for c in candidates {
    if fm.is_executable_file_at_path(c) {
      return Some(c)
    }
  }
  None
}

///|
fn remove_quietly(fm : @Foundation.NSFileManager, path : String) -> Unit {
  fm.remove_item_at_path(path) catch {
    _ => ()
  }
}

///|
fn encode(
  fm : @Foundation.NSFileManager,
  ffmpeg : String,
  dir : String,
  path : String,
  schedule : Array[(Int32, Int32)],
  reel : @Film.Reel,
  fps : Int32,
  w : Int32,
  h : Int32,
  bg : String,
  crf : Int32,
) -> Unit raise {
  let mut seq = 0
  for entry in schedule {
    let (idx, repeat) = entry
    let src = "\{dir}/src\{idx}.png"
    let data = @Foundation.NSData::from_bytes(reel.frames[idx].png)
    if !data.write_to_file(src) {
      raise EncodeFailed("cannot write \{src}")
    }
    for _ in 0..<repeat {
      let name = "\{dir}/\{pad6(seq)}.png"
      fm.create_symbolic_link_at_path_with_destination_path(
        name,
        "src\{idx}.png",
      ) catch {
        _ => raise EncodeFailed("cannot link \{name}")
      }
      seq += 1
    }
  }
  let filter = "pad=\{w}:\{h}:(\{w}-iw)/2:\{h}-ih:color=\{bg},format=yuv420p"
  let args = [
    "-nostdin",
    "-y",
    "-loglevel",
    "error",
    "-framerate",
    fps.to_string(),
    "-i",
    "\{dir}/%06d.png",
    "-vf",
    filter,
    "-c:v",
    "libx264",
    "-preset",
    "medium",
    "-crf",
    crf.to_string(),
    "-movflags",
    "+faststart",
    path,
  ]
  let task = @Foundation.NSTask::new()
  task.set_executable_url(Some(@Foundation.NSURL::file_path(ffmpeg)))
  task.set_arguments(
    Some(
      @Foundation.NSArrayOf::from_array(
        args.map(a => @Foundation.NSString::from_view(a)),
      ),
    ),
  )
  task.launch_and_return_error() catch {
    _ => raise EncodeFailed("cannot launch \{ffmpeg}")
  }
  task.wait_until_exit()
  let status = task.termination_status()
  if status != 0 {
    raise EncodeFailed("ffmpeg exited with status \{status}")
  }
}

///|
fn pad6(n : Int32) -> String {
  let s = n.to_string()
  "\{"0".repeat(6 - s.length())}\{s}"
}

///|
/// `$FFMPEG`, then Homebrew's two prefixes, then each `$PATH` entry.
fn find_ffmpeg() -> String? {
  let fm = @Foundation.NSFileManager::default_manager()
  let env = @Foundation.NSProcessInfo::process_info().environment()
  let candidates : Array[String] = []
  if env.get_str("FFMPEG") is Some(p) {
    candidates.push(p.to_string())
  }
  candidates.push("/opt/homebrew/bin/ffmpeg")
  candidates.push("/usr/local/bin/ffmpeg")
  if env.get_str("PATH") is Some(p) {
    for dir in p.to_string().split(":") {
      if dir.length() > 0 {
        candidates.push("\{dir}/ffmpeg")
      }
    }
  }
  candidates.iter().find_first(c => fm.is_executable_file_at_path(c))
}

///|
fn draw_cursor_on_rep(
  rep : @AppKit.NSBitmapImageRep,
  height : Double,
  x : Double,
  y : Double,
  click : Bool,
) -> Unit {
  guard @AppKit.NSGraphicsContext::graphics_context_with_bitmap_image_rep(rep)
    is Some(ctx) else {
    return
  }
  @AppKit.NSGraphicsContext::save_graphics_state_cls()
  @AppKit.NSGraphicsContext::set_current_context(Some(ctx))
  let by = height - y

  if click {
    let ring = @AppKit.NSBezierPath::bezier_path_with_oval_in_rect(
      @CoreFoundation.CGRect::new(x - 11.0, by - 11.0, 22.0, 22.0),
    )
    ring.set_line_width(1.6)
    @AppKit.NSColor::color_with_srgb_red(1.0, green=1.0, blue=1.0, alpha=0.55).set_stroke()
    ring.stroke()
  }

  // Classic macOS pointer arrow with tip at (x, by) in bottom-left coordinates.
  let arrow = @AppKit.NSBezierPath::bezier_path()
  arrow.move_to_point(@CoreFoundation.CGPoint::new(x, by))
  arrow.line_to_point(@CoreFoundation.CGPoint::new(x, by - 16.0))
  arrow.line_to_point(@CoreFoundation.CGPoint::new(x + 4.2, by - 12.2))
  arrow.line_to_point(@CoreFoundation.CGPoint::new(x + 7.4, by - 18.8))
  arrow.line_to_point(@CoreFoundation.CGPoint::new(x + 9.8, by - 17.6))
  arrow.line_to_point(@CoreFoundation.CGPoint::new(x + 6.6, by - 11.0))
  arrow.line_to_point(@CoreFoundation.CGPoint::new(x + 11.8, by - 11.0))
  arrow.close_path()
  arrow.set_line_width(1.4)
  @AppKit.NSColor::color_with_srgb_red(0.07, green=0.07, blue=0.08, alpha=1.0).set_fill()
  arrow.fill()
  @AppKit.NSColor::white_color().set_stroke()
  arrow.stroke()

  @AppKit.NSGraphicsContext::restore_graphics_state_cls()
}

///|
/// An empty RGBA bitmap for a `width` x `height` point scene at `scale`
/// pixels per point. The bitmap is allocated here instead of asking the view
/// for one, because the view would size it by the window's backing scale.
fn new_rep(
  width : Double,
  height : Double,
  scale : Double,
) -> @AppKit.NSBitmapImageRep? {
  if width <= 0.0 || height <= 0.0 {
    return None
  }
  guard @AppKit.ns_device_rgb_color_space() is Some(rgb) else { return None }
  guard @AppKit.NSBitmapImageRep::new_with_bitmap_data_planes(
      b"", // NULL: AppKit allocates the pixels
      pixels_wide=@Film.pixel_extent(width, scale),
      pixels_high=@Film.pixel_extent(height, scale),
      bits_per_sample=8L,
      samples_per_pixel=4L,
      has_alpha=true,
      is_planar=false,
      color_space_name=rgb,
      bytes_per_row=0L,
      bits_per_pixel=0L,
    )
    is Some(rep) else {
    return None
  }
  // Size in points: drawing into the rep is scaled by pixels / size.
  rep.as_nsimagerep().set_size(@CoreFoundation.CGSize::new(width, height))
  Some(rep)
}

///|
fn finish_png(
  rep : @AppKit.NSBitmapImageRep,
  height : Double,
  cursor : (Double, Double)?,
  click : Bool,
) -> Bytes {
  if cursor is Some((cx, cy)) {
    draw_cursor_on_rep(rep, height, cx, cy, click)
  }
  match
    rep.representation_using_type(
      @AppKit.NSBitmapImageFileType::png(),
      properties=@Foundation.NSDictionary::new(),
    ) {
    Some(data) => data.to_bytes()
    None => b""
  }
}
