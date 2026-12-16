///|
/// Real macOS AppKit offscreen film recorder pairing `@HostAppKit.AppKitSurface`,
/// `UiHostSession[Int32]`, and `@HostTesting.FilmRecorder[Int32]` to capture
/// Retina PNG frames (`frame_000.png..frame_00N.png`), compute real consecutive
/// RGBA pixel diffs (`diff_rgba_frames_resized` / `count_non_uniform_rgba`),
/// run UI craft + layout parity gates, and emit `<out_dir>/film_report.json`.
pub struct AppKitFilmRecorder {
  priv surface : @HostAppKit.AppKitSurface
  priv session : @UiHost.UiHostSession[Int32]
  priv recorder : @HostTesting.FilmRecorder[Int32]
  priv out_dir : String
  priv mut prev_rgba : Bytes?
  priv mut prev_px_w : Int32
  priv mut prev_px_h : Int32
}

///|
fn pad3(n : Int32) -> String {
  if n < 10 {
    "00\{n}"
  } else if n < 100 {
    "0\{n}"
  } else {
    "\{n}"
  }
}

///|
fn ensure_film_dir(dir : String) -> Unit {
  if dir == "" {
    return
  }
  let fm = @Foundation.NSFileManager::default_manager()
  fm.create_directory_at_path_with_intermediate_directories(dir, true) catch {
    _ => ()
  }
}

///|
pub fn AppKitFilmRecorder::new(
  surface : @HostAppKit.AppKitSurface,
  session : @UiHost.UiHostSession[Int32],
  out_dir~ : String = "/tmp/appkit_film_out",
  include_layout_audit~ : Bool = false,
  parity_tolerance~ : Double = 0.5,
) -> AppKitFilmRecorder {
  ensure_film_dir(out_dir)
  let recorder : @HostTesting.FilmRecorder[Int32] = @HostTesting.FilmRecorder::new(
    session,
    include_layout_audit~,
    parity_tolerance~,
  )
  {
    surface,
    session,
    recorder,
    out_dir,
    prev_rgba: None,
    prev_px_w: 0,
    prev_px_h: 0,
  }
}

///|
/// Resize the underlying `AppKitSurface` viewport and re-run `session.relayout()`.
pub fn AppKitFilmRecorder::resize(
  self : AppKitFilmRecorder,
  width : Double,
  height : Double,
) -> Unit {
  self.surface.set_viewport_size(width, height)
  self.session.relayout()
}

///|
fn AppKitFilmRecorder::capture_rgba(
  self : AppKitFilmRecorder,
) -> (Int32, Int32, Bytes)? {
  match self.surface.capture_frame_rgba() {
    Ok((w, h, _scale, rgba)) if w > 0 && h > 0 => Some((w, h, rgba))
    _ => None
  }
}

///|
/// Advance `session` by `dt_ms`, measure high-resolution `relayout` duration,
/// capture `<out_dir>/frame_NNN.png` via `capture_window_png` + `to_rgba_bytes`,
/// compute consecutive pixel diffs + non-uniform pixel counts, and run
/// `light_audit` + `layout_cache_parity_diffs`.
pub fn AppKitFilmRecorder::capture_frame(
  self : AppKitFilmRecorder,
  label : String,
  dt_ms~ : Double = 16.0,
  force_relayout~ : Bool = false,
) -> @HostTesting.FilmFrameReport? {
  if dt_ms > 0.0 {
    ignore(self.session.advance_frame_ms(dt_ms))
  }
  let t0 = @QuartzCore.ca_current_media_time()
  self.session.relayout(force=force_relayout)
  let t1 = @QuartzCore.ca_current_media_time()
  let relayout_us = ((t1 - t0) * 1_000_000.0).max(0.0).to_int64()

  let idx = self.recorder.frames().length()
  let png_path = "\{self.out_dir}/frame_\{pad3(idx)}.png"
  guard self.capture_rgba() is Some((px_w, px_h, rgba)) else { return None }
  if !self.surface.capture_window_png(png_path) {
    return None
  }
  let non_uniform = @HostTesting.count_non_uniform_rgba(rgba, px_w, px_h)
  let total_pixels = px_w * px_h
  let (changed_pixels, changed_pct) = match self.prev_rgba {
    Some(prev) => {
      let d = @HostTesting.diff_rgba_frames_resized(
        prev,
        self.prev_px_w,
        self.prev_px_h,
        rgba,
        px_w,
        px_h,
      )
      (d.changed_pixels, d.changed_pct)
    }
    None => (0, 0.0)
  }
  self.prev_rgba = Some(rgba)
  self.prev_px_w = px_w
  self.prev_px_h = px_h

  let (vp_w, vp_h, _) = (self.surface.host_ops().viewport_size)()
  let frame = self.recorder.capture(
    dt_ms~,
    advance_session=false,
    label~,
    width=vp_w,
    height=vp_h,
    relayout_us~,
    png_path~,
    changed_pixels~,
    total_pixels~,
    changed_pct~,
    non_uniform_pixels=non_uniform,
  )
  Some(frame)
}

///|
pub fn AppKitFilmRecorder::frames(
  self : AppKitFilmRecorder,
) -> Array[@HostTesting.FilmFrameReport] {
  self.recorder.frames()
}

///|
pub fn AppKitFilmRecorder::report(
  self : AppKitFilmRecorder,
) -> @HostTesting.FilmReport {
  self.recorder.report()
}

///|
/// Persist `self.report().to_json()` to `<out_dir>/film_report.json`.
pub fn AppKitFilmRecorder::write_report(self : AppKitFilmRecorder) -> Bool {
  ensure_film_dir(self.out_dir)
  let json_bytes = @utf8.encode(self.recorder.to_json().stringify(indent=2))
  let data = @Foundation.NSData::from_bytes(json_bytes)
  data.write_to_file("\{self.out_dir}/film_report.json", atomically=true)
}
