///|
/// A Core Animation layer property.
#derive(Eq, Hash, Debug)
pub(all) enum Channel {
  Position
  Anchor
  Rotation
  ScaleX
  ScaleY
  Opacity
  Hidden
  Bounds
  Outline
  Fill
  Gradient
  Stroke
  LineWidth
  StrokeStart
  StrokeEnd
  Dashes
  DashPhase
  ShadowColor
  ShadowOpacity
  ShadowRadius
  ShadowOffset
  Words
  BackgroundColor
  CornerRadius
  BorderWidth
  BorderColor
  AffineTransform
}

///|
/// Key path of the channel on a layer of the given kind.
pub fn Channel::key_path(self : Channel, kind : @MotionCore.Kind) -> String {
  match self {
    Position => "position"
    Anchor => "anchorPoint"
    Rotation => "transform.rotation.z"
    ScaleX => "transform.scale.x"
    ScaleY => "transform.scale.y"
    Opacity => "opacity"
    Hidden => "hidden"
    Bounds => "bounds.size"
    Outline => "path"
    Fill => if kind is Text(_) { "foregroundColor" } else { "fillColor" }
    Gradient => "colors"
    Stroke => "strokeColor"
    LineWidth => "lineWidth"
    StrokeStart => "strokeStart"
    StrokeEnd => "strokeEnd"
    Dashes => "lineDashPattern"
    DashPhase => "lineDashPhase"
    ShadowColor => "shadowColor"
    ShadowOpacity => "shadowOpacity"
    ShadowRadius => "shadowRadius"
    ShadowOffset => "shadowOffset"
    Words => "string"
    BackgroundColor => "backgroundColor"
    CornerRadius => "cornerRadius"
    BorderWidth => "borderWidth"
    BorderColor => "borderColor"
    AffineTransform => "transform"
  }
}

///|
/// A shape layer's outline in its bounds `[0, w] x [0, h]`.
#derive(Eq, Debug)
pub(all) enum Geometry {
  RoundRect(Double, Double, Double)
  Oval(Double, Double)
  Curve(@MotionCore.Path)
}

///|
pub fn Geometry::path(self : Geometry) -> @MotionCore.Path {
  match self {
    RoundRect(w, h, r) => @MotionCore.Path::round_rect(w, h, r)
    Oval(w, h) => @MotionCore.Path::oval(w, h)
    Curve(p) => p
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Sample {
  Scalar(Double)
  Point(Double, Double)
  Rgba(Double, Double, Double, Double)
  Flag(Bool)
  Text(String)
  Shape(Geometry)
  Paint(@MotionCore.Paint)
  List(Array[Double])
  Affine(@MotionCore.Matrix)
}

///|
/// One native animation: keyframes of one channel under nested levels.
#derive(Eq, Debug)
pub(all) struct Track {
  node : Int32
  channel : Channel
  levels : Array[Level]
  discrete : Bool
  times : Array[Double]
  values : Array[Sample]
  timings : Array[Timing]
}

///|
/// Native tracks for the autoplay timeline, and why the other animated
/// properties are left to the sampler.
pub(all) struct Plan {
  tracks : Array[Track]
  sampled : Array[String]
}

///|
priv enum Source {
  Fixed(@MotionCore.Value)
  Animated(Array[Curve])
  Sampled(String)
  Live
}

///|
/// Nodes inside each replicator's subtree (children, recursively).
fn subtree(scene : @MotionCore.Scene, id : Int32) -> Array[Int32] {
  let out = []
  fn mark(id : Int32) {
    out.push(id)
    for c in scene.nodes[id].children {
      mark(c)
    }
  }

  for c in scene.nodes[id].children {
    mark(c)
  }
  out
}

///|
/// Shape nodes whose fill is a gradient somewhere (base, any timeline,
/// state target or drive): they draw their fill with a gradient layer.
pub fn gradient_nodes(scene : @MotionCore.Scene) -> Array[Int32] {
  let out = @set.Set([])
  let check = (node : Int32, v : @MotionCore.Value) => {
    if v is Paint(Linear(..) | Radial(..)) {
      out.add(node)
    }
  }
  let timeline = (t : @MotionCore.Timeline) => {
    for track in t.tracks {
      if track.prop is Fill {
        for k in track.keys {
          if k.value is Set(v) {
            check(track.node, v)
          }
        }
      }
    }
  }
  for id, node in scene.nodes {
    check(id, node.base_value(Fill))
  }
  timeline(scene.autoplay)
  for layer in scene.layers {
    for state in layer.states {
      for target in state.set {
        if target.prop is Fill {
          check(target.node, target.value)
        }
      }
      if state.play is Some(t) {
        timeline(t)
      }
    }
  }
  for drive in scene.drives {
    match drive.target {
      SetProp(node, Fill, low, high, _) => {
        check(node, low)
        check(node, high)
      }
      Scrub(t) => timeline(t)
      _ => ()
    }
  }
  for shot in scene.oneshots {
    timeline(shot.timeline)
  }
  let list = out.iter().to_array()
  list.sort()
  list.filter(id => scene.nodes[id].kind is (Rect | Ellipse | Path))
}

///|
fn shift_levels(levels : Array[Level], by : Double) -> Array[Level] {
  levels.mapi((i, level) => {
    if i > 0 {
      return level
    }
    match level {
      Span(b, d) => Span(b + by, d)
      Repeat(b, p, c, r) => Repeat(b + by, p, c, r)
      From(b) => From(b + by)
    }
  })
}

///|
/// Keyframe curves for the tracks `timeline` has for a property, read from
/// scene time `origin`, `Start` resolving to `start`. A later track takes
/// over at its first tween's start (a `From` level).
fn timed(
  timeline : @MotionCore.Timeline,
  node : Int32,
  prop : @MotionCore.Prop,
  origin : Double,
  start : @MotionCore.Value,
) -> Source {
  guard timeline.index.get(@MotionCore.slot(node, prop)) is Some(ids) else {
    return Fixed(start)
  }
  let tracks = ids.map(i => timeline.tracks[i])
  @MotionCore.stable_sort(tracks, t => t.begins)
  if prop is Dashes {
    let lengths = @set.Set([])
    for track in tracks {
      for k in track.keys {
        let v = match k.value {
          Start => start
          Set(v) => v
        }
        lengths.add(v.dashes().length())
      }
    }
    if lengths.length() > 1 {
      return Sampled("dash count changes")
    }
  }
  let curves = []
  for k, track in tracks {
    let pinned = track.pin is Some(_)
    let keys = match track.pin {
      Some(at) =>
        [
          @MotionCore.Key::{
            at: 0.0,
            value: Set(@MotionCore.sample_keys(prop, track.keys, at, start)),
            ease: Hold,
          },
        ]
      None => track.keys
    }
    let mut levels : Array[Level] = if pinned {
      []
    } else {
      track.levels.map(r => Level::Repeat(r.begin, r.period, r.count, r.reverse))
    }
    if levels.is_empty() {
      let last = keys[keys.length() - 1].at
      if pinned && tracks.length() == 1 {
        return Fixed(@MotionCore.sample_keys(prop, keys, 0.0, start))
      }
      if pinned {
        levels.push(Span(0.0, 1.0e9))
      } else if last <= 0.0 {
        if tracks.length() == 1 {
          return Fixed(@MotionCore.sample_keys(prop, track.keys, 1.0, start))
        }
        return Sampled("zero-length track among several")
      }
      // Past its end Core Animation reads a keyframe animation just
      // before the end (measured: 1e-6 of it), which would miss a jump on
      // the last key (a spring landing): hold the end a little longer.
      levels.push(Span(0.0, last + 0.25))
    }
    if k > 0 {
      levels = [From(track.begins), ..shift_levels(levels, -track.begins)]
    }
    match keyframes(prop, keys, start, shift_levels(levels, origin)) {
      Some(curve) => curves.push(curve)
      None => return Sampled("clipped cubic with no timing function")
    }
  }
  Animated(curves)
}

///|
fn source(
  scene : @MotionCore.Scene,
  dynamic : @set.Set[Int32],
  live : Bool,
  copies : @set.Set[Int32],
  node : Int32,
  prop : @MotionCore.Prop,
) -> Source {
  let base = scene.nodes[node].base_value(prop)
  let s = @MotionCore.slot(node, prop)
  let animated = scene.autoplay.index.contains(s)
  if copies.contains(node) && (animated || dynamic.contains(s)) {
    return Sampled("replicated")
  }
  if dynamic.contains(s) {
    return if live { Live } else { Sampled("state machine") }
  }
  if !animated {
    return Fixed(base)
  }
  timed(scene.autoplay, node, prop, 0.0, base)
}

///|
fn same_timing(a : Curve, b : Curve) -> Bool {
  a.levels == b.levels && a.times == b.times && a.timings == b.timings
}

///|
/// Curve parameters in (0, 1) where the timing curve's output equals `y`.
fn crossings(timing : Timing, y : Double) -> Array[Double] {
  match timing {
    Linear => if y > 0.0 && y < 1.0 { [y] } else { [] }
    Cubic(_, y1, _, y2) => {
      let f = (s : Double) => @MotionCore.bezier(y1, y2, s) - y
      let out = []
      let steps = 256
      for k in 0..<steps {
        let mut a = k.to_double() / steps.to_double()
        let mut b = (k + 1).to_double() / steps.to_double()
        let fa = f(a)
        if (fa < 0.0) == (f(b) < 0.0) {
          continue
        }
        for _ in 0..<60 {
          let m = (a + b) / 2.0
          if (f(m) < 0.0) == (fa < 0.0) {
            a = m
          } else {
            b = m
          }
        }
        let s = (a + b) / 2.0
        if s > 1.0e-9 && s < 1.0 - 1.0e-9 {
          out.push(s)
        }
      }
      out
    }
  }
}

///|
/// A rect or ellipse outline, `(w, h, r)` per keyframe. The radius clamp
/// bends the outline where it starts or stops; each bend becomes a keyframe
/// so the outline is linear between keyframes and native path animation is
/// exact.
fn outline_track(
  id : Int32,
  rect : Bool,
  levels : Array[Level],
  times : Array[Double],
  params : Array[(Double, Double, Double)],
  timings : Array[Timing],
  problems : Array[String],
) -> Track {
  let lerp = (
    a : (Double, Double, Double),
    b : (Double, Double, Double),
    u : Double,
  ) => (a.0 + (b.0 - a.0) * u, a.1 + (b.1 - a.1) * u, a.2 + (b.2 - a.2) * u)
  let out_times = [times[0]]
  let out_params = [params[0]]
  let out_timings = []
  for i in 0..<timings.length() {
    let (p0, p1, t0, t1) = (params[i], params[i + 1], times[i], times[i + 1])
    let kinks = []
    if rect && p0 != p1 {
      let gs = [
        (p : (Double, Double, Double)) => p.2 - p.0 / 2.0,
        (p : (Double, Double, Double)) => p.2 - p.1 / 2.0,
        (p : (Double, Double, Double)) => p.0 - p.1,
        (p : (Double, Double, Double)) => p.2,
      ]
      for g in gs {
        let (g0, g1) = (g(p0), g(p1))
        if g0 != g1 {
          kinks.append(crossings(timings[i], g0 / (g0 - g1)))
        }
      }
    }
    kinks.sort()
    let cuts = [0.0]
    for s in kinks {
      if s - cuts[cuts.length() - 1] > 1.0e-9 {
        cuts.push(s)
      }
    }
    cuts.push(1.0)
    for j in 0..<(cuts.length() - 1) {
      let (s0, s1) = (cuts[j], cuts[j + 1])
      let (x, y, timing) = match timings[i] {
        Linear => (s1, s1, Some(Timing::Linear))
        Cubic(x1, y1, x2, y2) =>
          (
            @MotionCore.bezier(x1, x2, s1),
            @MotionCore.bezier(y1, y2, s1),
            if cuts.length() == 2 {
              Some(timings[i])
            } else {
              sub_curve(x1, y1, x2, y2, s0, s1)
            },
          )
      }
      out_times.push(t0 + (t1 - t0) * x)
      out_params.push(if s1 >= 1.0 { p1 } else { lerp(p0, p1, y) })
      match timing {
        Some(timing) => out_timings.push(timing)
        None => {
          problems.push(
            "node \{id}: outline bends inside a flat stretch of its easing",
          )
          out_timings.push(Linear)
        }
      }
    }
  }
  {
    node: id,
    channel: Outline,
    levels,
    discrete: false,
    times: out_times,
    values: out_params.map(p => {
      let (w, h, r) = p
      Shape(
        if rect {
          RoundRect(w, h, @MotionCore.clamp_radius(w, h, r))
        } else {
          Oval(w, h)
        },
      )
    }),
    timings: out_timings,
  }
}

///|
/// Largest change one keyframe segment may make, per channel. Core Animation
/// snaps a segment to its end value when its local progress is within about
/// 1e-3 of an end (measured on macOS), so a segment that moves `d` can be
/// off by ~1e-3 * d next to a keyframe. Splitting bounds that error.
fn step_of(channel : Channel) -> Double {
  match channel {
    Position | Bounds | Outline | ShadowOffset => 2.0
    LineWidth | ShadowRadius | DashPhase => 0.2
    Anchor | Rotation | ScaleX | ScaleY | Opacity | Fill | Stroke => 0.02
    StrokeStart | StrokeEnd | ShadowOpacity | ShadowColor => 0.02
    Gradient => 0.02
    Dashes => 0.2
    BackgroundColor | BorderColor => 0.02
    CornerRadius | BorderWidth => 0.2
    AffineTransform => 0.02
    Hidden | Words => 1.0 / 0.0
  }
}

///|
/// How close fitted keyframes (springs, blends, sampled windows) stay to
/// the core evaluator, per channel.
pub fn tolerance(channel : Channel) -> Double {
  step_of(channel) * 5.0e-4
}

///|
fn spread(a : Sample, b : Sample) -> Double {
  let d = (x : Double, y : Double) => (x - y).abs()
  let most = (xs : Array[Double]) => {
    xs.fold(init=0.0, (m, x) => if x > m { x } else { m })
  }
  match (a, b) {
    (Scalar(x), Scalar(y)) => d(x, y)
    (Point(x0, y0), Point(x1, y1)) => most([d(x0, x1), d(y0, y1)])
    (Rgba(r0, g0, b0, a0), Rgba(r1, g1, b1, a1)) =>
      most([d(r0, r1), d(g0, g1), d(b0, b1), d(a0, a1)])
    (Shape(RoundRect(w0, h0, r0)), Shape(RoundRect(w1, h1, r1))) =>
      most([d(w0, w1), d(h0, h1), d(r0, r1)])
    (Shape(Oval(w0, h0)), Shape(Oval(w1, h1))) => most([d(w0, w1), d(h0, h1)])
    (Affine(m0), Affine(m1)) =>
      // Linear entries (`a..d`) share `step_of(AffineTransform) == 0.02`;
      // translation entries (`e, f`) are in pixels (`step == 2.0`, 100x scale).
      most([
        d(m0.a, m1.a),
        d(m0.b, m1.b),
        d(m0.c, m1.c),
        d(m0.d, m1.d),
        d(m0.e, m1.e) * 0.01,
        d(m0.f, m1.f) * 0.01,
      ])
    (Shape(Curve(_)), Shape(Curve(_)))
    | (Paint(_), Paint(_))
    | (List(_), List(_)) => {
      let (x, y) = (a.components(), b.components())
      if x.length() == y.length() {
        most(Array::makei(x.length(), i => d(x[i], y[i])))
      } else {
        0.0
      }
    }
    _ => 0.0
  }
}

///|
/// `a + (b - a) * u` per component; outlines interpolate their parameters
/// (or points), as Core Animation does.
pub fn Sample::lerp(a : Sample, b : Sample, u : Double) -> Sample {
  let l = (x : Double, y : Double) => x + (y - x) * u
  match (a, b) {
    (Scalar(x), Scalar(y)) => Scalar(l(x, y))
    (Point(x0, y0), Point(x1, y1)) => Point(l(x0, x1), l(y0, y1))
    (Rgba(r0, g0, b0, a0), Rgba(r1, g1, b1, a1)) =>
      Rgba(l(r0, r1), l(g0, g1), l(b0, b1), l(a0, a1))
    (Shape(RoundRect(w0, h0, r0)), Shape(RoundRect(w1, h1, r1))) =>
      Shape(RoundRect(l(w0, w1), l(h0, h1), l(r0, r1)))
    (Shape(Oval(w0, h0)), Shape(Oval(w1, h1))) =>
      Shape(Oval(l(w0, w1), l(h0, h1)))
    (Shape(Curve(p)), Shape(Curve(q))) =>
      Shape(Curve(@MotionCore.mix(Path(p), Path(q), u).path()))
    (Paint(p), Paint(q)) =>
      Paint(@MotionCore.mix(Paint(p), Paint(q), u).paint())
    (List(x), List(y)) if x.length() == y.length() =>
      List(Array::makei(x.length(), i => l(x[i], y[i])))
    (Affine(m0), Affine(m1)) =>
      Affine({
        a: l(m0.a, m1.a),
        b: l(m0.b, m1.b),
        c: l(m0.c, m1.c),
        d: l(m0.d, m1.d),
        e: l(m0.e, m1.e),
        f: l(m0.f, m1.f),
      })
    _ => if u < 1.0 { a } else { b }
  }
}

///|
/// Steepest slope of a timing curve (1 for linear), capped.
fn steepest(timing : Timing) -> Double {
  match timing {
    Linear => 1.0
    Cubic(x1, y1, x2, y2) => {
      let mut worst = 1.0
      let n = 64
      for k in 0..<n {
        let s0 = k.to_double() / n.to_double()
        let s1 = (k + 1).to_double() / n.to_double()
        let dx = @MotionCore.bezier(x1, x2, s1) - @MotionCore.bezier(x1, x2, s0)
        let dy = (@MotionCore.bezier(y1, y2, s1) -
        @MotionCore.bezier(y1, y2, s0)).abs()
        let slope = if dx > 1.0e-9 { dy / dx } else { 50.0 }
        if slope > worst {
          worst = slope
        }
      }
      if worst > 50.0 {
        50.0
      } else {
        worst
      }
    }
  }
}

///|
/// Splits continuous segments into exact sub-segments (linear pieces, or
/// sub-curves of the cubic) so no piece moves more than the channel's step.
pub fn subdivide(track : Track) -> Track {
  if track.discrete {
    return track
  }
  let step = step_of(track.channel)
  let times = [track.times[0]]
  let values = [track.values[0]]
  let timings = []
  for i, timing in track.timings {
    let (t0, t1) = (track.times[i], track.times[i + 1])
    let (v0, v1) = (track.values[i], track.values[i + 1])
    let raw = (spread(v0, v1) * steepest(timing) / step).ceil()
    let mut n = if t1 <= t0 || raw <= 1.0 {
      1
    } else if raw > 256.0 {
      256
    } else {
      raw.to_int()
    }
    let progress = (s : Double) => {
      match timing {
        Linear => s
        Cubic(_, b, _, d) => @MotionCore.bezier(b, d, s)
      }
    }
    // Core Animation turns path control points in polar form: split until
    // that stays within tolerance of the exact (linear) morph.
    if (v0, v1) is (Shape(Curve(_)), Shape(Curve(_))) {
      let fine = (n : Int32) => {
        let mut ok = true
        for k in 1..<=n {
          let a = v0.lerp(v1, progress((k - 1).to_double() / n.to_double()))
          let b = v0.lerp(v1, progress(k.to_double() / n.to_double()))
          if (a, b) is (Shape(Curve(p)), Shape(Curve(q))) &&
            polar_error(p, q) > tolerance(track.channel) {
            ok = false
          }
        }
        ok
      }
      while n < 1024 && !fine(n) {
        n = n * 2
      }
    }
    for k in 1..<=n {
      let s0 = (k - 1).to_double() / n.to_double()
      let s1 = k.to_double() / n.to_double()
      let (x, y, piece) = match timing {
        Linear => (s1, s1, Timing::Linear)
        Cubic(a, b, c, d) =>
          if n == 1 {
            (1.0, 1.0, timing)
          } else {
            (
              @MotionCore.bezier(a, c, s1),
              @MotionCore.bezier(b, d, s1),
              sub_curve(a, b, c, d, s0, s1).unwrap_or(Linear),
            )
          }
      }
      times.push(if k == n { t1 } else { t0 + (t1 - t0) * x })
      values.push(if k == n { v1 } else { v0.lerp(v1, y) })
      timings.push(piece)
    }
  }
  { ..track, times, values, timings, }
}

///|
fn color_sample(c : @MotionCore.Color) -> Sample {
  Rgba(c.r, c.g, c.b, c.a)
}

///|
/// Values of a gradient fill as samples of one gradient kind and stop count
/// (solid colours become that gradient in one colour), or `None` when the
/// kinds differ or solids sit between differently shaped gradients.
fn paint_samples(values : Array[@MotionCore.Value]) -> Array[Sample]? {
  let paints = values.map(v => v.paint())
  let gradients = paints.filter(p => !(p is Solid(_)))
  let template : @MotionCore.Paint = match gradients.get(0) {
    Some(g) => g
    None =>
      Linear(start=(0.5, 0.0), end=(0.5, 1.0), stops=[
        { at: 0.0, color: @MotionCore.clear, },
        { at: 1.0, color: @MotionCore.clear, },
      ])
  }
  let shape = (p : @MotionCore.Paint) => {
    match p {
      Linear(start~, end~, stops~) => (0, start, end, stops.map(s => s.at))
      Radial(center~, radius~, stops~) =>
        (1, center, radius, stops.map(s => s.at))
      Solid(_) => (2, (0.0, 0.0), (0.0, 0.0), [])
    }
  }
  let mut n = 2
  for g in gradients {
    if shape(g).0 != shape(template).0 {
      return None
    }
    if paints.iter().any(p => p is Solid(_)) && shape(g) != shape(template) {
      return None
    }
    let (_, _, _, ats) = shape(g)
    if ats.length() > n {
      n = ats.length()
    }
  }
  let pad = (stops : Array[@MotionCore.Stop]) => {
    let out = stops.copy()
    while out.length() < n {
      out.push(out[out.length() - 1])
    }
    out
  }
  let recolor = (c : @MotionCore.Color) => {
    let stops = match template {
      Linear(stops~, ..) | Radial(stops~, ..) => stops
      Solid(_) => []
    }
    stops.map(s => @MotionCore.Stop::{ at: s.at, color: c, })
  }
  Some(
    paints.map(p => {
      let out : @MotionCore.Paint = match (p, template) {
        (Solid(c), Linear(start~, end~, ..)) =>
          Linear(start~, end~, stops=pad(recolor(c)))
        (Solid(c), Radial(center~, radius~, ..)) =>
          Radial(center~, radius~, stops=pad(recolor(c)))
        (Linear(start~, end~, stops~), _) =>
          Linear(start~, end~, stops=pad(stops))
        (Radial(center~, radius~, stops~), _) =>
          Radial(center~, radius~, stops=pad(stops))
        (Solid(c), Solid(_)) => Solid(c)
      }
      Sample::Paint(out)
    }),
  )
}

///|
/// A value as a sample of `channel` (rotation in radians, visibility as
/// `hidden`). Gradients go through `paint_samples`.
pub fn sample_of(channel : Channel, v : @MotionCore.Value) -> Sample {
  match channel {
    Position | Anchor | Bounds | ShadowOffset => {
      let (x, y) = v.vec()
      Point(x, y)
    }
    Rotation => Scalar(v.num() * @math.PI / 180.0)
    Hidden => Flag(!v.flag())
    Fill | Stroke | ShadowColor | BackgroundColor | BorderColor =>
      color_sample(v.color())
    Gradient =>
      match paint_samples([v]) {
        Some(p) => p[0]
        None => Paint(v.paint())
      }
    Dashes => List(v.dashes())
    Words => Text(v.text())
    Outline => Shape(Curve(v.path()))
    _ => Scalar(v.num())
  }
}

///|
/// Tracks of `curves` on `channel`, or why they cannot be lowered.
fn tracks_of(
  id : Int32,
  channel : Channel,
  curves : Array[Curve],
) -> Result[Array[Track], String] {
  let out = []
  for curve in curves {
    let values = if channel is Gradient {
      match paint_samples(curve.values) {
        Some(v) => v
        None => return Err("gradient kinds or shapes differ")
      }
    } else {
      curve.values.map(v => sample_of(channel, v))
    }
    out.push({
      node: id,
      channel,
      levels: curve.levels,
      discrete: curve.discrete,
      times: curve.times,
      values,
      timings: curve.timings,
    })
  }
  Ok(out)
}

///|
priv struct Lowered {
  tracks : Array[Track]
  sampled : Array[String]
  sampled_nodes : @set.Set[Int32]
}

///|
/// Lowers the autoplay timeline for every node outside `copies`. With
/// `live`, slots the machine, drives or one-shots write are skipped (they
/// are lowered at events).
fn lower_nodes(
  scene : @MotionCore.Scene,
  live : Bool,
  copies : @set.Set[Int32],
  gradients : Array[Int32],
) -> Lowered {
  let out = { tracks: [], sampled: [], sampled_nodes: @set.Set([]), }
  let dynamic = scene.dynamic_slots()
  for id, node in scene.nodes {
    let at = (p : @MotionCore.Prop) => {
      source(scene, dynamic, live, copies, id, p)
    }
    let note = (p : @MotionCore.Prop, s : Source) => {
      if s is Sampled(why) {
        out.sampled.push("\{node.name}.\{p.name()}: \{why}")
        out.sampled_nodes.add(id)
      }
    }
    let add = (p : @MotionCore.Prop, channel : Channel, s : Source) => {
      if s is Animated(curves) {
        match tracks_of(id, channel, curves) {
          Ok(tracks) => out.tracks.append(tracks)
          Err(why) => note(p, Sampled(why))
        }
      }
    }
    let each = (p : @MotionCore.Prop, channel : Channel) => {
      let s = at(p)
      note(p, s)
      add(p, channel, s)
    }
    each(Position, Position)
    each(Anchor, Anchor)
    each(Opacity, Opacity)
    each(Visible, Hidden)
    let pose = [at(Rotation), at(ScaleX), at(ScaleY)]
    if pose.iter().any(s => s is Live) {
      ()
    } else if pose.iter().any(s => s is Sampled(_)) {
      for p in [@MotionCore.Prop::Rotation, ScaleX, ScaleY] {
        note(
          p,
          if at(p) is Sampled(_) {
            at(p)
          } else {
            Sampled("transform sampled")
          },
        )
      }
    } else {
      add(Rotation, Rotation, pose[0])
      add(ScaleX, ScaleX, pose[1])
      add(ScaleY, ScaleY, pose[2])
    }
    each(ShadowColor, ShadowColor)
    each(ShadowOpacity, ShadowOpacity)
    each(ShadowRadius, ShadowRadius)
    each(ShadowOffset, ShadowOffset)
    let size = at(Size)
    let radius = at(CornerRadius)
    match node.kind {
      Rect | Ellipse => {
        let rect = node.kind is Rect
        let several = (s : Source) => s is Animated(c) && c.length() > 1
        let sampled = size is Sampled(_) ||
          (rect && radius is Sampled(_)) ||
          several(size) ||
          (rect && several(radius))
        if size is Live || (rect && radius is Live) {
          if !(size is Live) {
            note(Size, size)
            add(Size, Bounds, size)
          }
        } else if sampled {
          let why = (s : Source) => {
            match s {
              Sampled(_) => s
              _ if several(s) => Sampled("outline animated in several loops")
              _ => Sampled("outline sampled")
            }
          }
          note(Size, why(size))
          if rect {
            note(CornerRadius, why(radius))
          }
        } else {
          add(Size, Bounds, size)
          let fixed_r = match radius {
            Fixed(v) => v.num()
            _ => 0.0
          }
          let push = (c : Curve, params : Array[(Double, Double, Double)]) => {
            out.tracks.push(
              outline_track(
                id,
                rect,
                c.levels,
                c.times,
                params,
                c.timings,
                out.sampled,
              ),
            )
          }
          match (size, radius) {
            (Animated(c), Fixed(_)) | (Animated(c), _) if !rect =>
              push(c[0], c[0].values.map(v => (v.vec().0, v.vec().1, fixed_r)))
            (Fixed(s), Animated(c)) if rect => {
              let (w, h) = s.vec()
              push(c[0], c[0].values.map(v => (w, h, v.num())))
            }
            (Animated(sc), Animated(rc)) if rect =>
              if same_timing(sc[0], rc[0]) {
                push(
                  sc[0],
                  sc[0].values.mapi((i, v) => {
                    (v.vec().0, v.vec().1, rc[0].values[i].num())
                  }),
                )
              } else {
                out.sampled.push(
                  "\{node.name}.size: size and radius animate on different keyframes",
                )
                out.sampled_nodes.add(id)
              }
            _ => ()
          }
        }
      }
      _ => {
        note(Size, size)
        add(Size, Bounds, size)
      }
    }
    match node.kind {
      Rect | Ellipse | Path => {
        each(Fill, if gradients.contains(id) { Gradient } else { Fill })
        each(Stroke, Stroke)
        each(StrokeWidth, LineWidth)
        each(TrimStart, StrokeStart)
        each(TrimEnd, StrokeEnd)
        each(DashPhase, DashPhase)
        each(Dashes, Dashes)
        if node.kind is Path {
          each(Shape, Outline)
        }
      }
      Text(_) => {
        each(Fill, Fill)
        each(Content, Words)
      }
      Shader(shader) =>
        for k, u in shader.uniforms {
          if at(Uniform(k)) is (Animated(_) | Sampled(_) | Live) {
            out.sampled.push(
              "\{node.name}.\{u.name}: shader uniform (GPU, set per tick)",
            )
            out.sampled_nodes.add(id)
          }
        }
      _ => ()
    }
  }
  { ..out, tracks: out.tracks.map(subdivide), }
}

///|
/// Replicators that become a `CAReplicatorLayer`: not nested. Channels
/// the machine, drives or one-shots write in their subtree are live on
/// copy 0 (the stage keeps their history, so delayed copies replay it).
fn replicator_candidates(scene : @MotionCore.Scene) -> Array[Int32] {
  let inside = @set.Set([])
  for id, node in scene.nodes {
    if node.kind is Replicator(_) {
      for c in subtree(scene, id) {
        inside.add(c)
      }
    }
  }
  let out = []
  for id, node in scene.nodes {
    guard node.kind is Replicator(_) && !inside.contains(id) else { continue }
    let nodes = subtree(scene, id)
    let nested = nodes.iter().any(c => scene.nodes[c].kind is Replicator(_))
    if !nested {
      out.push(id)
    }
  }
  out
}

///|
/// Static lowering: tracks, sampled reasons, native replicators.
fn lower_static(
  scene : @MotionCore.Scene,
  live : Bool,
) -> (Lowered, Array[Int32]) {
  let gradients = gradient_nodes(scene)
  let mut natives = replicator_candidates(scene)
  let copies_of = (natives : Array[Int32]) => {
    let copies = @set.Set([])
    for id, node in scene.nodes {
      if node.kind is Replicator(_) && !natives.contains(id) {
        for c in subtree(scene, id) {
          copies.add(c)
        }
      }
    }
    copies
  }
  for _ in 0..<4 {
    let lowered = lower_nodes(scene, live, copies_of(natives), gradients)
    let kept = natives.filter(r => {
      !subtree(scene, r).iter().any(c => lowered.sampled_nodes.contains(c))
    })
    if kept.length() == natives.length() {
      return (lowered, natives)
    }
    natives = kept
  }
  (lower_nodes(scene, live, copies_of(natives), gradients), natives)
}

///|
/// Lowers the autoplay timeline. Properties that cannot be lowered exactly,
/// or that the state machine, drives or one-shots also write, are listed in
/// `sampled` and left to the sampler (`Native` lowers those at events).
pub fn plan(scene : @MotionCore.Scene) -> Plan {
  let (lowered, _) = lower_static(scene, false)
  { tracks: lowered.tracks, sampled: lowered.sampled, }
}

///|
/// Every channel of a frame node as Core Animation should show it. Used by
/// the sampler and by verification. Colours include the replicator tint.
pub fn expected(n : @MotionCore.NodeFrame) -> Array[(Channel, Sample)] {
  let tint = (c : @MotionCore.Color) => {
    Sample::Rgba(c.r * n.tint.r, c.g * n.tint.g, c.b * n.tint.b, c.a * n.tint.a)
  }
  let out : Array[(Channel, Sample)] = [
    (Position, Point(n.position.0, n.position.1)),
    (Anchor, Point(n.anchor.0, n.anchor.1)),
    (Rotation, Scalar(n.rotation * @math.PI / 180.0)),
    (ScaleX, Scalar(n.scale.0)),
    (ScaleY, Scalar(n.scale.1)),
    (Opacity, Scalar(n.opacity)),
    (Hidden, Flag(!n.shown)),
    (Bounds, Point(n.size.0, n.size.1)),
    (ShadowColor, tint(n.shadow.color)),
    (ShadowOpacity, Scalar(n.shadow.opacity)),
    (ShadowRadius, Scalar(n.shadow.radius)),
    (ShadowOffset, Point(n.shadow.offset.0, n.shadow.offset.1)),
  ]
  let (w, h) = n.size
  let fill = match n.fill {
    Solid(c) => tint(c)
    _ => tint(@MotionCore.clear)
  }
  match n.kind {
    Rect | Ellipse | Path => {
      let geometry : Geometry = match n.kind {
        Rect => RoundRect(w, h, @MotionCore.clamp_radius(w, h, n.radius))
        Ellipse => Oval(w, h)
        _ => Curve(n.path)
      }
      out.push((Outline, Shape(geometry)))
      out.push((Fill, fill))
      out.push((Gradient, Paint(n.fill)))
      out.push((LineWidth, Scalar(n.stroke_width)))
      out.push((Stroke, tint(n.stroke)))
      out.push((StrokeStart, Scalar(n.trim.0)))
      out.push((StrokeEnd, Scalar(n.trim.1)))
      out.push((Dashes, List(n.dashes)))
      out.push((DashPhase, Scalar(n.dash_phase)))
    }
    Text(_) => {
      out.push((Fill, fill))
      out.push((Words, Text(n.content)))
    }
    _ => ()
  }
  out
}
