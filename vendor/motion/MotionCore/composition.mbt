///|
/// Several shots on one canvas, for code-defined video.
/// `fps` is only the export sampling rate; shot times are seconds.
/// A non-positive `width` or `height` means "use the largest shot".
pub(all) struct Composition {
  id : String
  width : Double
  height : Double
  fps : Double
  background : Color
  shots : Array[Shot]
}

///|
/// One example (or scene) placed on the composition timeline.
/// `duration` is the shot's content length in seconds (example cycle).
/// `offset` is seconds on the composition timeline. A negative offset
/// overlaps the previous shot; the later shot in the array covers the
/// earlier one.
/// `playback_rate` speeds or slows content relative to the composition
/// clock (remotion Series/Sequence semantics, in seconds): wall span =
/// `duration / playback_rate`, and local content time advances at
/// `playback_rate`. Must be a positive finite number; non-positive is
/// treated as 1.
/// `freeze`, when set, pins the shot's content clock to that second for
/// the whole wall span (remotion Freeze, in seconds). Events up to the
/// frozen time still apply; later content does not advance.
pub(all) struct Shot {
  name : String
  scene : Scene
  events : Array[Event]
  duration : Double
  offset : Double
  /// Transition that brings this shot in over the previous one.
  /// The overlap is the negative `offset` against the previous shot, in seconds.
  transition : ShotTransition
  playback_rate : Double
  freeze : Double?
}

///|
/// Positive finite playback rate, or 1 when the stored value is unusable.
pub fn Shot::rate(self : Shot) -> Double {
  let r = self.playback_rate
  if r.is_nan() || r.is_inf() || r <= 0.0 {
    1.0
  } else {
    r
  }
}

///|
/// How long this shot occupies on the composition timeline, in seconds.
pub fn Shot::wall_duration(self : Shot) -> Double {
  self.duration / self.rate()
}

///|
/// Edge the entering shot comes from, for slide and wipe.
#derive(Eq, Debug)
pub(all) enum SlideEdge {
  FromLeft
  FromRight
  FromTop
  FromBottom
}

///|
/// How the incoming shot replaces the previous one during their overlap.
/// Modeled on remotion `transition_series` presentations (fade / slide / wipe /
/// iris / clock-wipe / push-cut / flip), in seconds. `Cut` keeps the later shot
/// covering the earlier one. Behaviour only — Remotion License sources are not copied.
#derive(Eq, Debug)
pub(all) enum ShotTransition {
  Cut
  Fade
  Slide(SlideEdge)
  Wipe(SlideEdge)
  /// Entering shot revealed by a circle growing from the canvas centre.
  Iris
  /// Entering shot revealed by a pie sweeping clockwise from 12 o'clock.
  ClockWipe
  /// Hard cut inside the overlap, with a short punch-in scale and a brief flash.
  PushCut
  /// 3D flip about Y (left/right) or X (top/bottom); backface is hidden.
  Flip(SlideEdge)
}

///|
/// Canvas-space clip for the entering shot (y-down). Used by wipe / iris /
/// clock-wipe on every playback path (film, SVG, Lottie).
#derive(Eq, Debug)
pub(all) enum ShotClip {
  Rect(Double, Double, Double, Double) // x, y, w, h
  Circle(Double, Double, Double) // cx, cy, r
  /// Pie from 12 o'clock clockwise; `progress` in 0..1 covers the full disc.
  Pie(Double, Double, Double, Double) // cx, cy, r, progress
}

///|
/// Max radius that covers the canvas from its centre: hypot(w, h) / 2.
pub fn canvas_cover_radius(width : Double, height : Double) -> Double {
  (width * width + height * height).sqrt() / 2.0
}

///|
/// Iris clip at overlap progress `p` (0..1). Radius = cover_radius * p.
pub fn iris_clip(p : Double, width : Double, height : Double) -> ShotClip {
  let r = canvas_cover_radius(width, height) * p
  Circle(width / 2.0, height / 2.0, r)
}

///|
/// Clock-wipe pie at overlap progress `p` (0..1). Sweep = p * 2π from 12 o'clock.
pub fn clock_wipe_clip(p : Double, width : Double, height : Double) -> ShotClip {
  let r = canvas_cover_radius(width, height)
  Pie(width / 2.0, height / 2.0, r, p)
}

///|
/// Rectangular wipe clip of the entering shot, canvas coordinates, y-down.
pub fn wipe_clip(
  edge : SlideEdge,
  p : Double,
  width : Double,
  height : Double,
) -> ShotClip {
  match edge {
    FromLeft => Rect(0.0, 0.0, width * p, height)
    FromRight => Rect(width * (1.0 - p), 0.0, width * p, height)
    FromTop => Rect(0.0, 0.0, width, height * p)
    FromBottom => Rect(0.0, height * (1.0 - p), width, height * p)
  }
}

///|
pub fn Composition::new(
  id : String,
  shots : Array[Shot],
  width~ : Double = 0.0,
  height~ : Double = 0.0,
  fps~ : Double = 60.0,
  background~ : Color = clear,
) -> Composition {
  { id, width, height, fps, background, shots, }
}

///|
/// Start of each shot, in seconds from the composition start.
/// Same placement as `series_starts`: `start = cursor + offset`, then
/// `cursor = start + duration`.
pub fn Composition::starts(self : Composition) -> Array[Double] {
  let out = []
  let mut cursor = 0.0
  for s in self.shots {
    out.push(cursor + s.offset)
    cursor = cursor + s.offset + s.wall_duration()
  }
  out
}

///|
/// End of the composition, in seconds. The furthest shot end, not below 0.
pub fn Composition::duration(self : Composition) -> Double {
  let starts = self.starts()
  let mut end = 0.0
  for i in 0..<self.shots.length() {
    let stop = starts[i] + self.shots[i].wall_duration()
    if stop > end {
      end = stop
    }
  }
  if end < 0.0 {
    0.0
  } else {
    end
  }
}

///|
/// Canvas size in points. Non-positive width or height takes the largest
/// shot on that axis.
pub fn Composition::canvas(self : Composition) -> (Double, Double) {
  let mut w = self.width
  let mut h = self.height
  if w <= 0.0 || h <= 0.0 {
    let mut max_w = 0.0
    let mut max_h = 0.0
    for s in self.shots {
      if s.scene.size.0 > max_w {
        max_w = s.scene.size.0
      }
      if s.scene.size.1 > max_h {
        max_h = s.scene.size.1
      }
    }
    if w <= 0.0 {
      w = max_w
    }
    if h <= 0.0 {
      h = max_h
    }
  }
  (w, h)
}

///|
/// Top-left of shot `index` when it is centered on the canvas.
pub fn Composition::origin(
  self : Composition,
  index : Int32,
) -> (Double, Double) {
  let (cw, ch) = self.canvas()
  let shot = self.shots[index]
  ((cw - shot.scene.size.0) / 2.0, (ch - shot.scene.size.1) / 2.0)
}

///|
/// Shot shown at composition time `t`. When shots overlap, the later shot
/// in the array wins (hard cut). `None` in a gap or outside the timeline.
pub fn Composition::shot_at(self : Composition, t : Double) -> Int32? {
  let starts = self.starts()
  let mut chosen : Int32? = None
  for i in 0..<self.shots.length() {
    let start = starts[i]
    let stop = start + self.shots[i].wall_duration()
    if t >= start && t < stop {
      chosen = Some(i)
    }
  }
  chosen
}

///|
/// Time inside shot `index` for composition time `t`, clamped to the shot.
pub fn Composition::shot_time(
  self : Composition,
  index : Int32,
  t : Double,
) -> Double {
  let shot = self.shots[index]
  let dur = shot.duration
  match shot.freeze {
    Some(pinned) =>
      if pinned < 0.0 {
        0.0
      } else if pinned > dur {
        dur
      } else {
        pinned
      }
    None => {
      let start = self.starts()[index]
      let wall = t - start
      let wall_dur = shot.wall_duration()
      let local_t = if wall < 0.0 {
        0.0
      } else if wall > wall_dur {
        wall_dur
      } else {
        wall
      }
      let content = local_t * shot.rate()
      if content < 0.0 {
        0.0
      } else if content > dur {
        dur
      } else {
        content
      }
    }
  }
}

///|
/// Shots whose interval contains `t`, in array order.
pub fn Composition::covering(self : Composition, t : Double) -> Array[Int32] {
  let starts = self.starts()
  let out = []
  for i in 0..<self.shots.length() {
    let start = starts[i]
    let stop = start + self.shots[i].wall_duration()
    if t >= start && t < stop {
      out.push(i)
    }
  }
  out
}

///|
/// Overlap of shot `index` with the previous shot, in composition seconds.
/// `None` when `index` is the first shot or the two do not overlap.
pub fn Composition::incoming_overlap(
  self : Composition,
  index : Int32,
) -> (Double, Double)? {
  if index <= 0 || index >= self.shots.length() {
    return None
  }
  let starts = self.starts()
  let prev = index - 1
  let prev_end = starts[prev] + self.shots[prev].wall_duration()
  let start = starts[index]
  let stop = start + self.shots[index].wall_duration()
  let end = if prev_end < stop { prev_end } else { stop }
  if start < end {
    Some((start, end))
  } else {
    None
  }
}

///|
/// What to draw at composition time `t`.
/// `outgoing` is the shot underneath during a transition; `None` for a hard cut
/// or a single shot. `progress` is 0 at the start of the overlap and 1 at its end.
pub(all) struct CompositionFrame {
  outgoing : Int32?
  incoming : Int32?
  progress : Double
  transition : ShotTransition
}

///|
pub fn Composition::frame_at(
  self : Composition,
  t : Double,
) -> CompositionFrame {
  let cover = self.covering(t)
  if cover.is_empty() {
    return { outgoing: None, incoming: None, progress: 1.0, transition: Cut, }
  }
  let incoming = cover[cover.length() - 1]
  if cover.length() == 1 {
    return {
      outgoing: None,
      incoming: Some(incoming),
      progress: 1.0,
      transition: self.shots[incoming].transition,
    }
  }
  let outgoing = cover[cover.length() - 2]
  let kind = self.shots[incoming].transition
  if kind is Cut {
    return {
      outgoing: None,
      incoming: Some(incoming),
      progress: 1.0,
      transition: Cut,
    }
  }
  let progress = match self.incoming_overlap(incoming) {
    Some((a, b)) => {
      let span = b - a
      if span <= 0.0 {
        1.0
      } else {
        let p = (t - a) / span
        if p < 0.0 {
          0.0
        } else if p > 1.0 {
          1.0
        } else {
          p
        }
      }
    }
    None => 1.0
  }
  {
    outgoing: Some(outgoing),
    incoming: Some(incoming),
    progress,
    transition: kind,
  }
}

///|
pub fn ShotTransition::label(self : ShotTransition) -> String {
  match self {
    Cut => "cut"
    Fade => "fade"
    Slide(FromLeft) => "slide-left"
    Slide(FromRight) => "slide-right"
    Slide(FromTop) => "slide-top"
    Slide(FromBottom) => "slide-bottom"
    Wipe(FromLeft) => "wipe-left"
    Wipe(FromRight) => "wipe-right"
    Wipe(FromTop) => "wipe-top"
    Wipe(FromBottom) => "wipe-bottom"
    Iris => "iris"
    ClockWipe => "clock-wipe"
    PushCut => "push-cut"
    Flip(FromLeft) => "flip-left"
    Flip(FromRight) => "flip-right"
    Flip(FromTop) => "flip-top"
    Flip(FromBottom) => "flip-bottom"
  }
}

///|
/// Parse a CLI transition name. Unknown names return `None`.
pub fn parse_transition(name : String) -> ShotTransition? {
  match name {
    "cut" => Some(Cut)
    "fade" => Some(Fade)
    "slide" | "slide-left" => Some(Slide(FromLeft))
    "slide-right" => Some(Slide(FromRight))
    "slide-top" => Some(Slide(FromTop))
    "slide-bottom" => Some(Slide(FromBottom))
    "wipe" | "wipe-left" => Some(Wipe(FromLeft))
    "wipe-right" => Some(Wipe(FromRight))
    "wipe-top" => Some(Wipe(FromTop))
    "wipe-bottom" => Some(Wipe(FromBottom))
    "iris" => Some(Iris)
    "clock-wipe" | "clock_wipe" | "clockWipe" => Some(ClockWipe)
    "push-cut" | "push_cut" | "pushCut" => Some(PushCut)
    "flip" | "flip-left" => Some(Flip(FromLeft))
    "flip-right" => Some(Flip(FromRight))
    "flip-top" => Some(Flip(FromTop))
    "flip-bottom" => Some(Flip(FromBottom))
    _ => None
  }
}

///|
/// Pose of remotion-style `pushCut` at overlap progress `p` (0..1).
/// Defaults: cut at 5/11, outgoing scale 1 → 1.04 (ease-in quad),
/// incoming scale 1.04 → 1.07 (ease-out quad), flash #f5f2ed at 0.2
/// for 2 frames of the overlap. `overlap_frames` is overlap seconds × fps.
pub(all) struct PushCutPose {
  outgoing_scale : Double
  incoming_scale : Double
  show_incoming : Bool
  flash : Double
}

///|
fn clamp01(x : Double) -> Double {
  if x < 0.0 {
    0.0
  } else if x > 1.0 {
    1.0
  } else {
    x
  }
}

///|
/// Linear interpolate `p` from `[in0, in1]` onto `[out0, out1]`, clamped.
fn map_clamped(
  p : Double,
  in0 : Double,
  in1 : Double,
  out0 : Double,
  out1 : Double,
) -> Double {
  let span = in1 - in0
  let t = if span == 0.0 {
    if p >= in1 {
      1.0
    } else {
      0.0
    }
  } else {
    clamp01((p - in0) / span)
  }
  lerp(out0, out1, t)
}

///|
pub fn push_cut_pose(p : Double, overlap_frames : Double) -> PushCutPose {
  let cut = 5.0 / 11.0
  let p = clamp01(p)
  let outgoing = map_clamped(p, 0.0, cut, 0.0, 1.0)
  let outgoing_eased = outgoing * outgoing
  let incoming = map_clamped(p, cut, 1.0, 0.0, 1.0)
  let incoming_eased = 1.0 - (1.0 - incoming) * (1.0 - incoming)
  let frames = if overlap_frames > 1.0 { overlap_frames } else { 1.0 }
  let one_frame = 1.0 / frames
  let flash_frames = 2.0
  let flash_tail = flash_frames / frames
  let show_incoming = p >= cut
  let flash = if show_incoming {
    map_clamped(p, cut, cut + flash_tail, 0.2, 0.0)
  } else {
    map_clamped(p, cut - one_frame, cut, 0.0, 0.2)
  }
  {
    outgoing_scale: lerp(1.0, 1.04, outgoing_eased),
    incoming_scale: lerp(1.04, 1.07, incoming_eased),
    show_incoming,
    flash,
  }
}

///|
/// Flash colour of `pushCut`, #f5f2ed.
pub fn push_cut_flash_color() -> Color {
  Color::hex(0xF5F2ED)
}

///|
/// Overlap length of the incoming shot, in export frames.
pub fn Composition::overlap_frames(
  self : Composition,
  incoming : Int32,
) -> Double {
  match self.incoming_overlap(incoming) {
    Some((a, b)) => {
      let fps = if self.fps < 1.0 { 1.0 } else { self.fps }
      (b - a) * fps
    }
    None => 1.0
  }
}

///|
/// Default CSS-style perspective distance for flip, in canvas pixels.
pub fn flip_default_perspective() -> Double {
  1000.0
}

///|
/// Remotion-style flip rotation in degrees at overlap progress `p`.
/// Entering goes from ±180 toward 0; exiting goes from 0 toward the opposite ±180.
/// `FromRight` / `FromTop` use the negative-sense start/end pair.
pub fn flip_rotation(edge : SlideEdge, entering : Bool, p : Double) -> Double {
  let towards_negative = match edge {
    FromRight | FromTop => true
    FromLeft | FromBottom => false
  }
  let start_entering = if towards_negative { 180.0 } else { -180.0 }
  let end_entering = if towards_negative { -180.0 } else { 180.0 }
  let t = clamp01(p)
  if entering {
    lerp(start_entering, 0.0, t)
  } else {
    lerp(0.0, end_entering, t)
  }
}

///|
/// True when the shot uses rotateX (top/bottom). Left/right use rotateY.
pub fn flip_rotate_x(edge : SlideEdge) -> Bool {
  match edge {
    FromTop | FromBottom => true
    FromLeft | FromRight => false
  }
}

///|
/// Backface hidden with origin 0.5 and translate 0: `perspective * cos(θ) < 0`.
/// Also treats |θ| == 90° (cos == 0, projected width 0) as hidden for numerics.
pub fn flip_faces_away(degrees : Double) -> Bool {
  let angle = degrees * @math.PI / 180.0
  // cos(90°) is a tiny positive under Double; treat near-zero as edge-on/hidden.
  @math.cos(angle) <= 1.0e-10
}

///|
/// Forward CSS-style perspective project of a canvas point.
/// rotateY: `u = dx * cosθ * P / (P + dx * sinθ)`.
/// rotateX: `v = dy * cosθ * P / (P - dy * sinθ)` — minus because CSS rotateX
/// turns +z toward -y on a y-down canvas when matching remotion's faces_away note.
/// Returns None when the point is behind the camera (denominator <= 0).
pub fn flip_project_point(
  x : Double,
  y : Double,
  degrees : Double,
  rotate_x : Bool,
  perspective : Double,
  width : Double,
  height : Double,
) -> (Double, Double)? {
  let angle = degrees * @math.PI / 180.0
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  let cx = width / 2.0
  let cy = height / 2.0
  let p = perspective
  if rotate_x {
    let dy = y - cy
    let den = p - dy * s
    if den <= 0.0 {
      return None
    }
    Some((x, cy + dy * c * p / den))
  } else {
    let dx = x - cx
    let den = p + dx * s
    if den <= 0.0 {
      return None
    }
    Some((cx + dx * c * p / den, y))
  }
}

///|
/// Local scale of the perspective projection at a canvas point.
/// rotateY compresses x by `cosθ · P² / (P + dx·sinθ)²` and leaves y.
/// rotateX compresses y by `cosθ · P² / (P − dy·sinθ)²` and leaves x.
/// Used so SVG/Lottie text glyphs follow the same foreshortening as a bitmap.
pub fn flip_glyph_scale(
  x : Double,
  y : Double,
  degrees : Double,
  rotate_x : Bool,
  perspective : Double,
  width : Double,
  height : Double,
) -> (Double, Double) {
  let angle = degrees * @math.PI / 180.0
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  let cx = width / 2.0
  let cy = height / 2.0
  let p = perspective
  if rotate_x {
    let dy = y - cy
    let den = p - dy * s
    if den.abs() <= 1.0e-9 {
      return (1.0, 0.0)
    }
    (1.0, c * p * p / (den * den))
  } else {
    let dx = x - cx
    let den = p + dx * s
    if den.abs() <= 1.0e-9 {
      return (0.0, 1.0)
    }
    (c * p * p / (den * den), 1.0)
  }
}

///|
/// Inverse of `flip_project_point` for destination → source resampling.
/// Returns None when the denominator is <= 0 (behind camera / undefined).
pub fn flip_unproject_point(
  x : Double,
  y : Double,
  degrees : Double,
  rotate_x : Bool,
  perspective : Double,
  width : Double,
  height : Double,
) -> (Double, Double)? {
  let angle = degrees * @math.PI / 180.0
  let c = @math.cos(angle)
  let s = @math.sin(angle)
  let cx = width / 2.0
  let cy = height / 2.0
  let p = perspective
  if rotate_x {
    let dy = y - cy
    let den = c * p + dy * s
    if den <= 0.0 {
      return None
    }
    Some((x, cy + dy * p / den))
  } else {
    let dx = x - cx
    let den = c * p - dx * s
    if den <= 0.0 {
      return None
    }
    Some((cx + dx * p / den, y))
  }
}
