///|
/// One screenshot in a reel. `cursor` is in the frame's own point space
/// (top-left origin, i.e. PNG pixels / scale); `click` makes a ring pulse.
pub(all) struct Frame {
  name : String
  png : Bytes
  hold : Double
  fade : Double
  cursor : (Double, Double)?
  click : Bool
  /// A fake-clock tick: `hold` is one tick's duration, `fade` is 0. Runs of
  /// consecutive ticks form a burst. Key frames (`snap`) have `tick=false`.
  tick : Bool
}

///|
/// Ordered screenshots rendered as one looping, script-free animated SVG.
pub struct Reel {
  title : String
  scale : Double
  /// Most frames of one burst kept in the SVG (video keeps all ticks).
  burst_frames : Int32
  frames : Array[Frame]
}

///|
pub fn Reel::new(
  title~ : String,
  scale~ : Double = 2.0,
  burst_frames~ : Int32 = 8,
) -> Reel {
  {
    title,
    scale,
    burst_frames: if burst_frames < 1 {
      1
    } else {
      burst_frames
    },
    frames: [],
  }
}

///|
pub fn Reel::push(self : Reel, frame : Frame) -> Unit {
  self.frames.push(frame)
}

///|
/// Append a screenshot. `fade` is the crossfade into this frame (for the
/// first frame, the crossfade back into it when the loop restarts).
pub fn Reel::snap(
  self : Reel,
  name : String,
  png : Bytes,
  hold~ : Double = 1.5,
  fade~ : Double = 0.35,
  cursor? : (Double, Double),
  click~ : Bool = false,
) -> Unit {
  self.push({ name, png, hold, fade, cursor, click, tick: false, })
}

///|
/// Append one fake-clock tick lasting `1/fps` seconds, with no crossfade.
/// Consecutive ticks form a burst: the SVG shows at most `burst_frames`
/// evenly spaced samples of it (hard cuts) over the burst's real duration,
/// while video output keeps every tick.
pub fn Reel::tick(
  self : Reel,
  png : Bytes,
  fps~ : Int32 = 30,
  cursor? : (Double, Double),
) -> Unit {
  let fps = if fps < 1 { 1 } else { fps }
  self.push({
    name: "tick",
    png,
    hold: 1.0 / fps.to_double(),
    fade: 0.0,
    cursor,
    click: false,
    tick: true,
  })
}

///|
/// Frames as the SVG draws them: key frames unchanged; each burst replaced by
/// up to `burst_frames` evenly spaced ticks whose holds add up to the
/// burst's real duration.
fn svg_frames(frames : Array[Frame], burst_frames : Int32) -> Array[Frame] {
  let out : Array[Frame] = []
  let mut i = 0
  while i < frames.length() {
    if !frames[i].tick {
      out.push(frames[i])
      i += 1
      continue
    }
    let mut j = i
    let mut total = 0.0
    while j < frames.length() && frames[j].tick {
      total += frames[j].hold
      j += 1
    }
    let n = j - i
    let k = if n < burst_frames { n } else { burst_frames }
    for s in 0..<k {
      out.push({ ..frames[i + s * n / k], hold: total / k.to_double(), })
    }
    i = j
  }
  out
}

///|
/// Canvas size in pixels for video: the largest frame, rounded up to even
/// (yuv420p needs even dimensions).
pub fn Reel::video_size(self : Reel) -> (Int32, Int32) {
  let mut w = 0
  let mut h = 0
  for f in self.frames {
    if png_size(f.png) is Some((pw, ph)) {
      if pw > w {
        w = pw
      }
      if ph > h {
        h = ph
      }
    }
  }
  (w + w % 2, h + h % 2)
}

///|
/// Expand the reel into a constant-`fps` video schedule: `(frame index,
/// repeat count)` pairs in order. Every frame (key or tick) occupies its real
/// time span, snapped to the frame grid, so ticks recorded at another fps are
/// resampled and total length stays within a frame of the reel's. Crossfades
/// are not rendered: video v1 hard-cuts at each frame's hold (fade time is
/// dropped). Frames that round to zero repeats are skipped.
pub fn Reel::video_frames(self : Reel, fps : Int32) -> Array[(Int32, Int32)] {
  let out : Array[(Int32, Int32)] = []
  let rate = fps.to_double()
  let mut t = 0.0
  let mut slot = 0
  for i, f in self.frames {
    t += f.hold
    let end = (t * rate + 0.5).floor().to_int()
    if end > slot {
      out.push((i, end - slot))
      slot = end
    }
  }
  out
}

///|
/// Pixel size (width, height) from a PNG's IHDR chunk, if it looks like a PNG.
pub fn png_size(png : Bytes) -> (Int32, Int32)? {
  guard png.length() >= 24 else { return None }
  let sig : Array[Int32] = [137, 80, 78, 71, 13, 10, 26, 10]
  for i in 0..<8 {
    if png[i].to_int() != sig[i] {
      return None
    }
  }
  fn be32(at : Int32) -> Int32 {
    (png[at].to_int() << 24) |
    (png[at + 1].to_int() << 16) |
    (png[at + 2].to_int() << 8) |
    png[at + 3].to_int()
  }

  Some((be32(16), be32(20)))
}

///|
/// Fixed-point decimal text without trailing zeros, e.g. `12.5`.
fn fmt_num(x : Double, places : Int32) -> String {
  let mut p = 1
  for _ in 0..<places {
    p = p * 10
  }
  let scaled = (x.abs() * p.to_double() + 0.5).to_int64()
  let whole = scaled / p.to_int64()
  let frac = (scaled % p.to_int64()).to_int()
  let sign = if x < 0.0 && scaled != 0L { "-" } else { "" }
  if frac == 0 {
    return "\{sign}\{whole}"
  }
  let mut digits = frac.to_string()
  while digits.length() < places {
    digits = "0\{digits}"
  }
  while digits.has_suffix("0") {
    digits = digits[:digits.length() - 1].to_owned()
  }
  "\{sign}\{whole}.\{digits}"
}

///|
fn xml_escape(s : String) -> String {
  s
  .replace_all(old="&", new="&amp;")
  .replace_all(old="<", new="&lt;")
  .replace_all(old=">", new="&gt;")
}

///|
/// Seconds at which each frame starts fading in (`start`), is fully opaque
/// (`full`) and ends its hold (`done`); plus the loop length.
priv struct Timeline {
  start : Array[Double]
  full : Array[Double]
  done : Array[Double]
  total : Double
}

///|
fn timeline(frames : Array[Frame]) -> Timeline {
  let start = []
  let full = []
  let done = []
  let mut t = 0.0
  for i, f in frames {
    let s = if i == 0 { 0.0 } else { t }
    let u = if i == 0 { 0.0 } else { s + f.fade }
    start.push(s)
    full.push(u)
    t = u + f.hold
    done.push(t)
  }
  // A first frame without a fade still needs a sliver of wrap so the loop
  // restart is a distinct keyframe stop.
  let wrap = if frames.length() > 1 {
    if frames[0].fade > 0.0 {
      frames[0].fade
    } else {
      EPS
    }
  } else {
    0.0
  }
  { start, full, done, total: t + wrap, }
}

///|
/// Tiny offset so two stops at "the same time" form a hard step.
const EPS : Double = 0.001

///|
fn pct(t : Double, total : Double) -> String {
  fmt_num(t / total * 100.0, 3)
}

///|
fn stop(t : Double, total : Double, body : String) -> String {
  "\{pct(t, total)}%{\{body}}"
}

///|
/// Opacity keyframes for frame `i`: the incoming frame fades in on top of
/// the outgoing one, which is dropped once the newcomer is opaque.
fn frame_keyframes(tl : Timeline, i : Int32, n : Int32) -> String {
  let total = tl.total
  let stops : Array[String] = []
  let op = fn(t : Double, v : Int32) {
    stops.push(stop(t, total, "opacity:\{v}"))
  }
  let step = fn(t : Double, v : Int32) {
    // hard step: 1->0 or 0->1 just after `t`
    let before = 1 - v
    stops.push(stop(t, total, "opacity:\{before}"))
    stops.push(stop(t + EPS * total / 100.0, total, "opacity:\{v}"))
  }
  if i == 0 {
    op(0.0, 1)
    if n > 1 {
      step(tl.full[1], 0)
      step(tl.done[n - 1], 1)
    }
    stops.push("100%{opacity:1}")
  } else {
    stops.push("0%{opacity:0}")
    if tl.full[i] > tl.start[i] {
      op(tl.start[i], 0)
      op(tl.full[i], 1)
    } else {
      // no fade (a tick): hard cut in
      step(tl.full[i], 1)
    }
    if i < n - 1 {
      step(tl.full[i + 1], 0)
      stops.push("100%{opacity:0}")
    } else {
      op(tl.done[i], 1)
      stops.push("100%{opacity:0}")
    }
  }
  "@keyframes a\{i}{\{stops.join("")}}"
}

///|
priv struct Waypoint {
  t : Double
  x : Double
  y : Double
  show : Bool
}

///|
fn cursor_keyframes(
  tl : Timeline,
  targets : Array[(Double, Double)?],
) -> String {
  let total = tl.total
  let wps : Array[Waypoint] = []
  let mut pos = (0.0, 0.0)
  let mut vis = false
  for i, c in targets {
    let s = tl.start[i]
    let u = tl.full[i]
    match c {
      Some(p) => {
        if i > 0 {
          wps.push({
            t: s,
            x: if vis {
              pos.0
            } else {
              p.0
            },
            y: if vis {
              pos.1
            } else {
              p.1
            },
            show: vis,
          })
        }
        wps.push({ t: u, x: p.0, y: p.1, show: true, })
        wps.push({ t: tl.done[i], x: p.0, y: p.1, show: true, })
        pos = p
        vis = true
      }
      None => {
        if i > 0 {
          wps.push({ t: s, x: pos.0, y: pos.1, show: vis, })
          wps.push({ t: u, x: pos.0, y: pos.1, show: false, })
        } else {
          wps.push({ t: 0.0, x: 0.0, y: 0.0, show: false, })
        }
        wps.push({ t: tl.done[i], x: pos.0, y: pos.1, show: false, })
        vis = false
      }
    }
  }
  // fade the cursor out with the last frame as the loop wraps
  wps.push({ t: total, x: pos.0, y: pos.1, show: false, })
  let stops = wps.map(w => {
    let o = if w.show { 1 } else { 0 }
    stop(
      w.t,
      total,
      "transform:translate(\{fmt_num(w.x, 1)}px,\{fmt_num(w.y, 1)}px);opacity:\{o}",
    )
  })
  "@keyframes cur{\{stops.join("")}}"
}

///|
fn ring_keyframes(tl : Timeline, clicks : Array[Int32]) -> String {
  let total = tl.total
  let rest = "opacity:0;transform:scale(0.3)"
  let stops = ["0%{\{rest}}"]
  for i in clicks {
    let c0 = tl.full[i] + 0.25
    let c1 = c0 + 0.5
    stops.push(stop(c0 - EPS, total, rest))
    stops.push(stop(c0, total, "opacity:0.7;transform:scale(0.3)"))
    stops.push(stop(c1, total, "opacity:0;transform:scale(1.6)"))
  }
  stops.push("100%{\{rest}}")
  "@keyframes ring{\{stops.join("")}}"
}

///|
/// Render the reel. Frames are bottom-center aligned on a canvas big enough
/// for the largest one; the cursor is a vector arrow gliding between targets.
pub fn Reel::to_svg(self : Reel) -> String {
  let frames = svg_frames(self.frames, self.burst_frames)
  let n = frames.length()
  let sizes : Array[(Double, Double)] = frames.map(f => {
    let (pw, ph) = match png_size(f.png) {
      Some(s) => s
      None => (0, 0)
    }
    (pw.to_double() / self.scale, ph.to_double() / self.scale)
  })
  let mut cw = 0.0
  let mut ch = 0.0
  for s in sizes {
    if s.0 > cw {
      cw = s.0
    }
    if s.1 > ch {
      ch = s.1
    }
  }
  let w = fmt_num(cw, 2)
  let h = fmt_num(ch, 2)
  let out = StringBuilder()
  out.write_string(
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 \{w} \{h}\" width=\"\{w}\" height=\"\{h}\" role=\"img\">",
  )
  out.write_string("<title>\{xml_escape(self.title)}</title>")
  if n == 0 {
    out.write_string("</svg>\n")
    return out.to_string()
  }
  let tl = timeline(frames)
  let targets : Array[(Double, Double)?] = []
  let clicks : Array[Int32] = []
  for i, f in frames {
    let ox = (cw - sizes[i].0) / 2.0
    let oy = ch - sizes[i].1
    targets.push(
      match f.cursor {
        Some((x, y)) => Some((x + ox, y + oy))
        None => None
      },
    )
    if f.cursor is Some(_) && f.click {
      clicks.push(i)
    }
  }
  let has_cursor = targets.iter().any(t => t is Some(_))
  let secs = fmt_num(tl.total, 3)
  out.write_string("<style>")
  if n > 1 {
    for i in 0..<n {
      out.write_string(frame_keyframes(tl, i, n))
      out.write_string(".f\{i}{animation:a\{i} \{secs}s linear infinite}")
    }
    if has_cursor {
      out.write_string(cursor_keyframes(tl, targets))
      out.write_string(".cur{animation:cur \{secs}s linear infinite}")
      if !clicks.is_empty() {
        out.write_string(ring_keyframes(tl, clicks))
        out.write_string(
          ".ring{animation:ring \{secs}s linear infinite;transform-box:fill-box;transform-origin:center}",
        )
      }
    }
  }
  out.write_string(
    "@media (prefers-reduced-motion:reduce){.fr,.cur,.ring{animation:none}.fr{opacity:0}.last{opacity:1}.cur{opacity:0}}",
  )
  out.write_string("</style>")
  for i, f in frames {
    let ox = (cw - sizes[i].0) / 2.0
    let oy = ch - sizes[i].1
    let cls = if i == n - 1 { "fr f\{i} last" } else { "fr f\{i}" }
    let hidden = if i == 0 { "" } else { " opacity=\"0\"" }
    let b64 = @base64.encode(f.png[:])
    out.write_string(
      "<image class=\"\{cls}\"\{hidden} x=\"\{fmt_num(ox, 2)}\" y=\"\{fmt_num(oy, 2)}\" width=\"\{fmt_num(sizes[i].0, 2)}\" height=\"\{fmt_num(sizes[i].1, 2)}\" href=\"data:image/png;base64,\{b64}\"><title>\{xml_escape(f.name)}</title></image>",
    )
  }
  if has_cursor {
    out.write_string("<g class=\"cur\" style=\"opacity:0\">")
    if !clicks.is_empty() {
      out.write_string(
        "<circle class=\"ring\" r=\"14\" fill=\"none\" stroke=\"#fff\" stroke-width=\"2\" opacity=\"0\"/>",
      )
    }
    out.write_string(
      "<path d=\"M0 0 L0 15.5 L4 12 L6.8 18.2 L9.2 17.2 L6.5 11.2 L11.8 11.2 Z\" fill=\"#fff\" stroke=\"#111\" stroke-width=\"1.2\" stroke-linejoin=\"round\"/>",
    )
    out.write_string("</g>")
  }
  out.write_string("</svg>\n")
  out.to_string()
}

///|
/// Pixels needed to cover `points` at `scale` pixels per point, rounded up
/// (a tiny tolerance keeps 920.0 * 2.0 from becoming 1841 on float noise).
pub fn pixel_extent(points : Double, scale : Double) -> Int64 {
  let px = (points * scale - 1.0e-6).ceil()
  if px < 1.0 {
    1L
  } else {
    px.to_int64()
  }
}
