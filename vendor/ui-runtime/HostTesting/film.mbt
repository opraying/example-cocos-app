///|
/// Deterministic multi-frame UI craft, layout-parity, performance, and RGBA
/// pixel-diff recorder (`RgbaDiffSummary`, `FilmFrameReport`, `FilmReport`,
/// `FilmRecorder`) for `UiHostSession` across `native+js` and `HostAppKit`.

///|
/// Pixel-level diff summary between two RGBA8 frames.
#derive(Eq, Debug)
pub(all) struct RgbaDiffSummary {
  changed_pixels : Int32
  total_pixels : Int32
  changed_pct : Double
  diff_min_x : Int32
  diff_min_y : Int32
  diff_max_x : Int32
  diff_max_y : Int32
  max_channel_delta : Int32
}

///|
pub impl Show for RgbaDiffSummary with fn output(self, logger) {
  logger.write_string(
    "RgbaDiffSummary(changed=\{self.changed_pixels}/\{self.total_pixels}, pct=\{self.changed_pct}, max_delta=\{self.max_channel_delta})",
  )
}

///|
pub fn RgbaDiffSummary::to_json(self : RgbaDiffSummary) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["changed_pixels"] = Json::number(self.changed_pixels.to_double())
  obj["total_pixels"] = Json::number(self.total_pixels.to_double())
  obj["changed_pct"] = Json::number(self.changed_pct)
  obj["diff_min_x"] = Json::number(self.diff_min_x.to_double())
  obj["diff_min_y"] = Json::number(self.diff_min_y.to_double())
  obj["diff_max_x"] = Json::number(self.diff_max_x.to_double())
  obj["diff_max_y"] = Json::number(self.diff_max_y.to_double())
  obj["max_channel_delta"] = Json::number(self.max_channel_delta.to_double())
  Json::object(obj)
}

///|
/// Count pixels whose RGB channels differ from the top-left pixel `(0, 0)` with
/// non-zero alpha (`a > 0`), confirming non-blank rendering.
pub fn count_non_uniform_rgba(
  rgba : Bytes,
  width : Int32,
  height : Int32,
) -> Int32 {
  if width <= 0 || height <= 0 || rgba.length() < 4 {
    return 0
  }
  let max_px = rgba.length() / 4
  let total = (width * height).min(max_px)
  if total <= 0 {
    return 0
  }
  let r0 = rgba[0].to_int()
  let g0 = rgba[1].to_int()
  let b0 = rgba[2].to_int()
  let mut count = 0
  let mut p = 0
  while p < total {
    let off = p * 4
    let a = rgba[off + 3].to_int()
    if a > 0 &&
      (
        rgba[off].to_int() != r0 ||
        rgba[off + 1].to_int() != g0 ||
        rgba[off + 2].to_int() != b0
      ) {
      count += 1
    }
    p += 1
  }
  count
}

///|
fn abs_int(v : Int32) -> Int32 {
  if v < 0 {
    -v
  } else {
    v
  }
}

///|
/// Compare two RGBA8 buffers `(prev, curr)` that may have different pixel
/// dimensions (e.g., across a viewport resize). Pixels in `curr` outside
/// `prev`'s bounds count as changed so resize transitions are measured honestly.
pub fn diff_rgba_frames_resized(
  prev : Bytes,
  prev_width : Int32,
  prev_height : Int32,
  curr : Bytes,
  curr_width : Int32,
  curr_height : Int32,
) -> RgbaDiffSummary {
  if curr_width <= 0 || curr_height <= 0 {
    return {
      changed_pixels: 0,
      total_pixels: 0,
      changed_pct: 0.0,
      diff_min_x: -1,
      diff_min_y: -1,
      diff_max_x: -1,
      diff_max_y: -1,
      max_channel_delta: 0,
    }
  }
  let total_pixels = curr_width * curr_height
  let curr_max_px = curr.length() / 4
  let prev_max_px = prev.length() / 4
  let mut changed_pixels = 0
  let mut min_x = curr_width
  let mut min_y = curr_height
  let mut max_x = -1
  let mut max_y = -1
  let mut max_delta = 0
  let mut y = 0
  while y < curr_height {
    let mut x = 0
    while x < curr_width {
      let c_idx = y * curr_width + x
      let mut pixel_changed = false
      if c_idx < curr_max_px {
        let coff = c_idx * 4
        if x < prev_width && y < prev_height && prev_width > 0 {
          let p_idx = y * prev_width + x
          if p_idx < prev_max_px {
            let poff = p_idx * 4
            let dr = abs_int(curr[coff].to_int() - prev[poff].to_int())
            let dg = abs_int(curr[coff + 1].to_int() - prev[poff + 1].to_int())
            let db = abs_int(curr[coff + 2].to_int() - prev[poff + 2].to_int())
            let da = abs_int(curr[coff + 3].to_int() - prev[poff + 3].to_int())
            let m = dr.max(dg).max(db).max(da)
            if m > 0 {
              pixel_changed = true
              if m > max_delta {
                max_delta = m
              }
            }
          } else {
            pixel_changed = true
            let m = curr[coff]
              .to_int()
              .max(curr[coff + 1].to_int())
              .max(curr[coff + 2].to_int())
              .max(curr[coff + 3].to_int())
            if m > max_delta {
              max_delta = m
            }
          }
        } else {
          pixel_changed = true
          let m = curr[coff]
            .to_int()
            .max(curr[coff + 1].to_int())
            .max(curr[coff + 2].to_int())
            .max(curr[coff + 3].to_int())
          if m > max_delta {
            max_delta = m
          }
        }
      }
      if pixel_changed {
        changed_pixels += 1
        if x < min_x {
          min_x = x
        }
        if y < min_y {
          min_y = y
        }
        if x > max_x {
          max_x = x
        }
        if y > max_y {
          max_y = y
        }
      }
      x += 1
    }
    y += 1
  }
  let changed_pct = if total_pixels > 0 {
    changed_pixels.to_double() * 100.0 / total_pixels.to_double()
  } else {
    0.0
  }
  {
    changed_pixels,
    total_pixels,
    changed_pct,
    diff_min_x: if changed_pixels > 0 {
      min_x
    } else {
      -1
    },
    diff_min_y: if changed_pixels > 0 {
      min_y
    } else {
      -1
    },
    diff_max_x: max_x,
    diff_max_y: max_y,
    max_channel_delta: max_delta,
  }
}

///|
/// Compare two same-sized RGBA8 pixel buffers `(prev, curr)` and return
/// pixel diff count, percentage, bounding box, and max per-channel delta.
pub fn diff_rgba_frames(
  prev : Bytes,
  curr : Bytes,
  width : Int32,
  height : Int32,
) -> RgbaDiffSummary {
  diff_rgba_frames_resized(prev, width, height, curr, width, height)
}

///|
/// Telemetry and audit report for a single captured film frame.
#derive(Eq, Debug)
pub(all) struct FilmFrameReport {
  index : Int32
  label : String
  time_ms : Double
  width : Double
  height : Double
  node_count : Int32
  audit_faults : Int32
  scroll_faults : Int32
  unseen_press : Int32
  unnamed_press : Int32
  parity_diffs : Int32
  relayout_us : Int64
  changed_pixels : Int32
  total_pixels : Int32
  changed_pct : Double
  non_uniform_pixels : Int32
  png_path : String
}

///|
pub impl Show for FilmFrameReport with fn output(self, logger) {
  logger.write_string(
    "FilmFrameReport(#\{self.index} \"\{self.label}\" \{self.width}x\{self.height} nodes=\{self.node_count} parity=\{self.parity_diffs} unseen=\{self.unseen_press} unnamed=\{self.unnamed_press} changed=\{self.changed_pixels}/\{self.total_pixels})",
  )
}

///|
pub fn FilmFrameReport::to_json(self : FilmFrameReport) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["index"] = Json::number(self.index.to_double())
  obj["label"] = Json::string(self.label)
  obj["time_ms"] = Json::number(self.time_ms)
  obj["width"] = Json::number(self.width)
  obj["height"] = Json::number(self.height)
  obj["node_count"] = Json::number(self.node_count.to_double())
  obj["audit_faults"] = Json::number(self.audit_faults.to_double())
  obj["scroll_faults"] = Json::number(self.scroll_faults.to_double())
  obj["unseen_press"] = Json::number(self.unseen_press.to_double())
  obj["unnamed_press"] = Json::number(self.unnamed_press.to_double())
  obj["parity_diffs"] = Json::number(self.parity_diffs.to_double())
  obj["relayout_us"] = Json::number(self.relayout_us.to_double())
  obj["changed_pixels"] = Json::number(self.changed_pixels.to_double())
  obj["total_pixels"] = Json::number(self.total_pixels.to_double())
  obj["changed_pct"] = Json::number(self.changed_pct)
  obj["non_uniform_pixels"] = Json::number(self.non_uniform_pixels.to_double())
  obj["png_path"] = Json::string(self.png_path)
  Json::object(obj)
}

///|
/// Aggregated multi-frame report produced by `FilmRecorder` or `AppKitFilmRecorder`.
#derive(Eq, Debug)
pub(all) struct FilmReport {
  frames : Array[FilmFrameReport]
  total_frames : Int32
  total_duration_ms : Double
  max_audit_faults : Int32
  total_parity_diffs : Int32
}

///|
pub impl Show for FilmReport with fn output(self, logger) {
  logger.write_string(
    "FilmReport(frames=\{self.total_frames}, duration_ms=\{self.total_duration_ms}, max_audit_faults=\{self.max_audit_faults}, total_parity_diffs=\{self.total_parity_diffs})",
  )
}

///|
pub fn FilmReport::to_json(self : FilmReport) -> Json {
  let obj : Map[String, Json] = Map([])
  let mut max_unseen : Int32 = 0
  let mut max_unnamed : Int32 = 0
  let mut max_scroll : Int32 = 0
  let frame_arr : Array[Json] = Array(capacity=self.frames.length())
  for f in self.frames {
    if f.unseen_press > max_unseen {
      max_unseen = f.unseen_press
    }
    if f.unnamed_press > max_unnamed {
      max_unnamed = f.unnamed_press
    }
    if f.scroll_faults > max_scroll {
      max_scroll = f.scroll_faults
    }
    frame_arr.push(f.to_json())
  }
  obj["total_frames"] = Json::number(self.total_frames.to_double())
  obj["total_duration_ms"] = Json::number(self.total_duration_ms)
  obj["max_audit_faults"] = Json::number(self.max_audit_faults.to_double())
  obj["max_scroll_faults"] = Json::number(max_scroll.to_double())
  obj["max_unseen_press"] = Json::number(max_unseen.to_double())
  obj["max_unnamed_press"] = Json::number(max_unnamed.to_double())
  obj["total_parity_diffs"] = Json::number(self.total_parity_diffs.to_double())
  obj["frames"] = Json::array(frame_arr)
  Json::object(obj)
}

///|
/// Deterministic multi-frame recorder driving a `UiHostSession`, checking UI
/// craft audits and layout-cache parity on every captured frame.
pub struct FilmRecorder[Node] {
  priv session : @UiHost.UiHostSession[Node]
  priv include_layout_audit : Bool
  priv parity_tolerance : Double
  priv clock_us : () -> Int64
  priv mut elapsed_ms : Double
  priv frames : Array[FilmFrameReport]
  priv mut max_audit_faults : Int32
  priv mut total_parity_diffs : Int32
}

///|
pub fn[Node] FilmRecorder::new(
  session : @UiHost.UiHostSession[Node],
  include_layout_audit~ : Bool = false,
  parity_tolerance~ : Double = 0.5,
  clock_us? : () -> Int64,
) -> FilmRecorder[Node] {
  let now_us = clock_us.unwrap_or(fn() {
    @env.now().reinterpret_as_int64() * 1000L
  })
  {
    session,
    include_layout_audit,
    parity_tolerance,
    clock_us: now_us,
    elapsed_ms: 0.0,
    frames: [],
    max_audit_faults: 0,
    total_parity_diffs: 0,
  }
}

///|
/// Step `self.session` by `dt_ms` (when `dt_ms > 0.0`), run `light_audit` and
/// `layout_cache_parity_diffs`, and record a `FilmFrameReport`.
pub fn[Node] FilmRecorder::capture(
  self : FilmRecorder[Node],
  dt_ms~ : Double = 0.0,
  advance_session~ : Bool = true,
  label~ : String = "",
  width~ : Double = 0.0,
  height~ : Double = 0.0,
  measure_relayout~ : Bool = false,
  force_relayout~ : Bool = false,
  relayout_us? : Int64,
  png_path~ : String = "",
  changed_pixels~ : Int32 = 0,
  total_pixels~ : Int32 = 0,
  changed_pct~ : Double = 0.0,
  non_uniform_pixels~ : Int32 = 0,
) -> FilmFrameReport {
  let session = self.session
  if dt_ms > 0.0 {
    if advance_session {
      ignore(session.advance_frame_ms(dt_ms))
    }
    self.elapsed_ms += dt_ms
  }
  let measured_relayout_us : Int64 = match relayout_us {
    Some(us) => us
    None =>
      if measure_relayout {
        let t0 = (self.clock_us)()
        session.relayout(force=force_relayout)
        let t1 = (self.clock_us)()
        if t1 >= t0 {
          t1 - t0
        } else {
          0L
        }
      } else {
        match session.frame_profiler().latest() {
          Some(sample) => sample.layout_us
          None => 0L
        }
      }
  }
  let (auto_w, auto_h) = session_viewport_size(session)
  let eff_w = if width > 0.0 { width } else { auto_w }
  let eff_h = if height > 0.0 { height } else { auto_h }
  let audit = light_audit(
    session,
    include_layout_audit=self.include_layout_audit,
  )
  let parity = layout_cache_parity_diffs(
    session,
    tolerance=self.parity_tolerance,
  )
  let audit_faults = audit.fault_count()
  let parity_diffs = parity.length()
  if audit_faults > self.max_audit_faults {
    self.max_audit_faults = audit_faults
  }
  self.total_parity_diffs += parity_diffs
  let eff_pct = if total_pixels > 0 && changed_pct == 0.0 && changed_pixels > 0 {
    changed_pixels.to_double() * 100.0 / total_pixels.to_double()
  } else {
    changed_pct
  }
  let frame : FilmFrameReport = {
    index: self.frames.length(),
    label,
    time_ms: self.elapsed_ms,
    width: eff_w,
    height: eff_h,
    node_count: session.node_count(),
    audit_faults,
    scroll_faults: audit.scroll_faults.length(),
    unseen_press: audit.unseen_press_faults.length(),
    unnamed_press: audit.unnamed_press_faults.length(),
    parity_diffs,
    relayout_us: measured_relayout_us,
    changed_pixels,
    total_pixels,
    changed_pct: eff_pct,
    non_uniform_pixels,
    png_path,
  }
  self.frames.push(frame)
  frame
}

///|
pub fn[Node] FilmRecorder::frames(
  self : FilmRecorder[Node],
) -> Array[FilmFrameReport] {
  self.frames.copy()
}

///|
pub fn[Node] FilmRecorder::report(self : FilmRecorder[Node]) -> FilmReport {
  {
    frames: self.frames.copy(),
    total_frames: self.frames.length(),
    total_duration_ms: self.elapsed_ms,
    max_audit_faults: self.max_audit_faults,
    total_parity_diffs: self.total_parity_diffs,
  }
}

///|
pub fn[Node] FilmRecorder::to_json(self : FilmRecorder[Node]) -> Json {
  self.report().to_json()
}
