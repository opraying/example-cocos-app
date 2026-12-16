///|
/// One native animation of a channel. A base (`hold`) fills both ways; an
/// overlay applies only inside its outermost level. `paused` freezes the
/// animation at that local time (a scrubbed timeline).
#derive(Eq, Debug)
pub(all) struct Anim {
  track : Track
  additive : Bool
  hold : Bool
  paused : Double?
}

///|
/// What a channel shows from an event at `at` on: a new model value (if any), then
/// its animations in order, a base first and overlays (additive offsets,
/// windows of fitted keyframes) after.
#derive(Eq, Debug)
pub(all) struct Op {
  node : Int32
  channel : Channel
  at : Double
  model : Sample?
  anims : Array[Anim]
}

///|
/// Native lowering of a scene. `plan` holds the autoplay tracks of what
/// only the autoplay timeline writes; `live` channels (written by the
/// machine, drives or one-shots) are lowered again at every event from the
/// core's description of them (`@MotionCore.Player::parts`). `replicators` become
/// `CAReplicatorLayer`s; `gradients` fill through a gradient layer.
pub struct Native {
  scene : @MotionCore.Scene
  plan : Plan
  live : Array[(Int32, Channel)]
  replicators : Array[Int32]
  gradients : Array[Int32]
  priv last : Map[Int64, Array[(@MotionCore.Base, Array[@MotionCore.Decay])]]
}

///|
#inline
fn live_channel_tag(ch : Channel) -> Int32 {
  match ch {
    Position => 0
    Anchor => 1
    Rotation => 2
    ScaleX => 3
    ScaleY => 4
    Opacity => 5
    Hidden => 6
    Bounds => 7
    Outline => 8
    Fill => 9
    Gradient => 10
    Stroke => 11
    LineWidth => 12
    StrokeStart => 13
    StrokeEnd => 14
    Dashes => 15
    DashPhase => 16
    ShadowColor => 17
    ShadowOpacity => 18
    ShadowRadius => 19
    ShadowOffset => 20
    Words => 21
    BackgroundColor => 22
    CornerRadius => 23
    BorderWidth => 24
    BorderColor => 25
    AffineTransform => 26
  }
}

///|
#inline
fn pack_live_key(node : Int32, ch : Channel) -> Int64 {
  (node.to_int64() << 8) | live_channel_tag(ch).to_int64()
}

///|
priv struct LowerTables {
  mut channels : FixedArray[Array[Channel]?]?
  mut props : FixedArray[Array[@MotionCore.Prop]?]?
}

///|
let lower_tables : LowerTables = { channels: None, props: None, }

///|
fn make_channels_entry(idx : Int32) -> Array[Channel] {
  match idx {
    1 =>
      [
        Position,
        Anchor,
        Rotation,
        ScaleX,
        ScaleY,
        Opacity,
        Hidden,
        Bounds,
        ShadowColor,
        ShadowOpacity,
        ShadowRadius,
        ShadowOffset,
        Outline,
        Fill,
        Stroke,
        LineWidth,
        StrokeStart,
        StrokeEnd,
        Dashes,
        DashPhase,
      ]
    2 =>
      [
        Position,
        Anchor,
        Rotation,
        ScaleX,
        ScaleY,
        Opacity,
        Hidden,
        Bounds,
        ShadowColor,
        ShadowOpacity,
        ShadowRadius,
        ShadowOffset,
        Outline,
        Gradient,
        Stroke,
        LineWidth,
        StrokeStart,
        StrokeEnd,
        Dashes,
        DashPhase,
      ]
    3 =>
      [
        Position,
        Anchor,
        Rotation,
        ScaleX,
        ScaleY,
        Opacity,
        Hidden,
        Bounds,
        ShadowColor,
        ShadowOpacity,
        ShadowRadius,
        ShadowOffset,
        Fill,
        Words,
      ]
    _ =>
      [
        Position,
        Anchor,
        Rotation,
        ScaleX,
        ScaleY,
        Opacity,
        Hidden,
        Bounds,
        ShadowColor,
        ShadowOpacity,
        ShadowRadius,
        ShadowOffset,
      ]
  }
}

///|
/// Channels a node of `kind` has, as `expected` lists them.
pub fn channels_of(kind : @MotionCore.Kind, gradient : Bool) -> Array[Channel] {
  let idx = match kind {
    Rect | Ellipse | Path => if gradient { 2 } else { 1 }
    Text(_) => 3
    _ => 0
  }
  let arr = match lower_tables.channels {
    Some(a) => a
    None => {
      let a : FixedArray[Array[Channel]?] = FixedArray::make(4, None)
      lower_tables.channels = Some(a)
      a
    }
  }
  match arr[idx] {
    Some(v) => v
    None => {
      let v = make_channels_entry(idx)
      arr[idx] = Some(v)
      v
    }
  }
}

///|
fn make_channel_props(idx : Int32) -> Array[@MotionCore.Prop] {
  match idx {
    0 => [Position]
    1 => [Anchor]
    2 => [Rotation]
    3 => [ScaleX]
    4 => [ScaleY]
    5 => [Opacity]
    6 => [Visible]
    7 => [Size]
    8 => [Size, CornerRadius]
    9 => [Shape]
    10 => [Fill]
    11 => [Stroke]
    12 => [StrokeWidth]
    13 => [TrimStart]
    14 => [TrimEnd]
    15 => [Dashes]
    16 => [DashPhase]
    17 => [ShadowColor]
    18 => [ShadowOpacity]
    19 => [ShadowRadius]
    20 => [ShadowOffset]
    21 => [Content]
    22 => [CornerRadius]
    _ => [Rotation, ScaleX, ScaleY]
  }
}

///|
/// Core properties a channel shows.
pub fn channel_props(
  kind : @MotionCore.Kind,
  channel : Channel,
) -> Array[@MotionCore.Prop] {
  let idx = match channel {
    Position => 0
    Anchor => 1
    Rotation => 2
    ScaleX => 3
    ScaleY => 4
    Opacity => 5
    Hidden => 6
    Bounds => 7
    Outline =>
      match kind {
        Rect => 8
        Ellipse => 7
        _ => 9
      }
    Fill | Gradient | BackgroundColor => 10
    Stroke | BorderColor => 11
    LineWidth | BorderWidth => 12
    StrokeStart => 13
    StrokeEnd => 14
    Dashes => 15
    DashPhase => 16
    ShadowColor => 17
    ShadowOpacity => 18
    ShadowRadius => 19
    ShadowOffset => 20
    Words => 21
    CornerRadius => 22
    AffineTransform => 23
  }
  let arr = match lower_tables.props {
    Some(a) => a
    None => {
      let a : FixedArray[Array[@MotionCore.Prop]?] = FixedArray::make(24, None)
      lower_tables.props = Some(a)
      a
    }
  }
  match arr[idx] {
    Some(v) => v
    None => {
      let v = make_channel_props(idx)
      arr[idx] = Some(v)
      v
    }
  }
}

///|
pub fn Native::new(scene : @MotionCore.Scene) -> Native {
  let (lowered, replicators) = lower_static(scene, true)
  let gradients = gradient_nodes(scene)
  let dynamic = scene.dynamic_slots()
  let copies = @set.Set([])
  for id, node in scene.nodes {
    if node.kind is Replicator(_) && !replicators.contains(id) {
      for c in subtree(scene, id) {
        copies.add(c)
      }
    }
  }
  let live = []
  for id, node in scene.nodes {
    if copies.contains(id) {
      continue
    }
    let pose = dynamic.contains(@MotionCore.slot(id, Rotation)) ||
      dynamic.contains(@MotionCore.slot(id, ScaleX)) ||
      dynamic.contains(@MotionCore.slot(id, ScaleY))
    let has_grad = gradients.contains(id)
    for channel in channels_of(node.kind, has_grad) {
      let mut written = pose && channel is (Rotation | ScaleX | ScaleY)
      if !written {
        for p in channel_props(node.kind, channel) {
          if dynamic.contains(@MotionCore.slot(id, p)) {
            written = true
            break
          }
        }
      }
      if !written {
        continue
      }
      live.push((id, channel))
    }
  }
  {
    scene,
    plan: { tracks: lowered.tracks, sampled: lowered.sampled, },
    live,
    replicators,
    gradients,
    last: Map([]),
  }
}

///|
/// Whether `channel` of `node` is animated natively (by the plan or live).
pub fn Native::owns(self : Native, node : Int32, channel : Channel) -> Bool {
  self.live.contains((node, channel)) ||
  self.plan.tracks.iter().any(t => t.node == node && t.channel == channel)
}

///|
/// The channel's sample at `t` as the core shows it (untinted).
fn channel_at(
  player : @MotionCore.Player,
  node : Int32,
  kind : @MotionCore.Kind,
  channel : Channel,
  t : Double,
) -> Sample {
  match (channel, kind) {
    (Outline, Rect) => {
      let (w, h) = player.value(node, Size, t).vec()
      let r = player.value(node, CornerRadius, t).num()
      Shape(RoundRect(w, h, @MotionCore.clamp_radius(w, h, r)))
    }
    (Outline, Ellipse) => {
      let (w, h) = player.value(node, Size, t).vec()
      Shape(Oval(w, h))
    }
    _ =>
      sample_of(channel, player.value(node, channel_props(kind, channel)[0], t))
  }
}

///|
fn biggest(xs : Array[Double]) -> Double {
  xs.fold(init=0.0, (m, x) => if x.abs() > m { x.abs() } else { m })
}

///|
fn span_track(
  node : Int32,
  channel : Channel,
  begin : Double,
  length : Double,
  times : Array[Double],
  values : Array[Sample],
  timings : Array[Timing],
) -> Track {
  {
    node,
    channel,
    levels: [Span(begin, length)],
    discrete: false,
    times: times.map(x => (x - begin) / length),
    values,
    timings,
  }
}

///|
/// Additive animations of a blend offset decaying to zero: a tween is one
/// segment shaped by the blend's ease; a spring is the sum of its two
/// closed-form modes (released from the offset, and from the velocity),
/// each fitted.
fn decay_anims(
  node : Int32,
  channel : Channel,
  d : @MotionCore.Decay,
) -> Array[Anim] {
  let sample = (comps : Array[Double]) => {
    sample_of(channel, d.template.with_components(comps))
  }
  let zero = d.delta.map(_ => 0.0)
  let overlay = (track : Track) => {
    track: subdivide(track),
    additive: true,
    hold: false,
    paused: None,
  }
  match d.blend.ease {
    Spring(spring) => {
      let out = []
      let tol = tolerance(channel)
      for mode in [(d.delta, 1.0, 0.0), (d.velocity, 0.0, 1.0)] {
        let (vector, x0, v0) = mode
        let size = biggest(sample(vector).components())
        if size <= 0.0 {
          continue
        }
        let length = spring_tail(spring, x0, v0, 0.1 * tol / size)
        let (ts, gs, timings) = fit_scalar(
          s => spring.motion(x0, v0, s - d.at).0,
          d.at,
          d.at + length,
          0.5 * tol / size,
        )
        let values : Array[Sample] = Array(capacity=gs.length())
        for g in gs {
          values.push(sample(vector.map(x => x * g)))
        }
        out.push(
          overlay(span_track(node, channel, d.at, length, ts, values, timings)),
        )
      }
      out
    }
    ease => {
      let length = if d.blend.duration > 0.0 {
        d.blend.duration
      } else {
        1.0e-6
      }
      let (values, timing) = match (ease, ease.bezier()) {
        (_, Some((x1, y1, x2, y2))) =>
          ([sample(d.delta), sample(zero)], Timing::Cubic(x1, y1, x2, y2))
        (Hold, _) => ([sample(d.delta), sample(d.delta)], Linear)
        _ => ([sample(d.delta), sample(zero)], Linear)
      }
      [
        overlay({
          node,
          channel,
          levels: [Span(d.at, length)],
          discrete: false,
          times: [0.0, 1.0],
          values,
          timings: [timing],
        }),
      ]
    }
  }
}

///|
/// Seconds a decay lasts before it is within tolerance of zero.
fn decay_length(channel : Channel, d : @MotionCore.Decay) -> Double {
  match d.blend.ease {
    Spring(spring) => {
      let eps = 0.1 * tolerance(channel)
      let a = biggest(d.delta)
      let b = biggest(d.velocity)
      let la = if a > 0.0 {
        spring_tail(spring, 1.0, 0.0, eps / a)
      } else {
        0.0
      }
      let lb = if b > 0.0 {
        spring_tail(spring, 0.0, 1.0, eps / b)
      } else {
        0.0
      }
      @cmp.maximum(la, lb)
    }
    _ => d.blend.duration
  }
}

///|
/// The channel over `[t0, t1]` as fitted keyframes (a window overlay).
fn bake(
  player : @MotionCore.Player,
  node : Int32,
  kind : @MotionCore.Kind,
  channel : Channel,
  t0 : Double,
  t1 : Double,
) -> Track {
  let template = channel_at(player, node, kind, channel, t0)
  let n = template.components().length()
  let f = (t : Double) => {
    let c = channel_at(player, node, kind, channel, t).components()
    if c.length() == n {
      c
    } else {
      template.components()
    }
  }
  let (ts, vs, timings) = fit(f, t0, t1, tolerance(channel))
  subdivide(
    span_track(
      node,
      channel,
      t0,
      t1 - t0,
      ts,
      vs.map(v => template.with_components(v)),
      timings,
    ),
  )
}

///|
/// A discrete channel over `[t0, t1]` as a discrete keyframe track: every
/// instant the shown value changes (a label's string as its smoothed number
/// crosses a rounding step, a flag), found by scanning at 1 ms and halving
/// each change down to 1e-9 s. A value that changes and changes back within
/// one millisecond is missed.
fn bake_discrete(
  player : @MotionCore.Player,
  node : Int32,
  kind : @MotionCore.Kind,
  channel : Channel,
  t0 : Double,
  t1 : Double,
) -> Track {
  let at = (s : Double) => channel_at(player, node, kind, channel, s)
  let changes = [t0]
  let values = [at(t0)]
  fn find(a : Double, sa : Sample, b : Double, sb : Sample) -> Unit {
    if b - a <= 1.0e-9 {
      changes.push(b)
      values.push(sb)
      return
    }
    let m = (a + b) / 2.0
    let sm = at(m)
    if sm != sa {
      find(a, sa, m, sm)
    }
    if sm != sb {
      find(m, sm, b, sb)
    }
  }

  let length = t1 - t0
  let n = @cmp.maximum(1, (length * 1000.0).ceil().to_int())
  let mut a = t0
  let mut sa = values[0]
  for k in 1..<=n {
    let b = if k == n {
      t1
    } else {
      t0 + length * k.to_double() / n.to_double()
    }
    let sb = at(b)
    if sb != sa {
      find(a, sa, b, sb)
    }
    a = b
    sa = sb
  }
  let times = changes.map(c => (c - t0) / length)
  times.push(1.0)
  {
    node,
    channel,
    levels: [Span(t0, length)],
    discrete: true,
    times,
    values,
    timings: [],
  }
}

///|
/// When a smoothed number input stays within 1e-9 of its range of its raw
/// value (a tween blend: its end; a spring: its tail), so a discrete value
/// it drives cannot change any more.
fn input_settle_time(
  player : @MotionCore.Player,
  input : Int32,
  since : Double,
  min : Double,
  max : Double,
) -> Double {
  let raw = player.input(input, since)
  let eps = 1.0e-9 * @cmp.maximum(1.0, (max - min).abs())
  let step = 1.0 / 120.0
  let max_k = 30 * 120 - 1
  let k_start = match player.scene.inputs[input].kind {
    NumberIn(smooth=Some(blend), ..) if player.input(input, since + 30.0) == raw =>
      match blend.ease {
        Spring(sp) => {
          let w0 = (sp.stiffness / sp.mass).sqrt()
          let zeta = sp.damping / (2.0 * (sp.stiffness * sp.mass).sqrt())
          if w0 > 0.0 && zeta > 0.0 && eps > 0.0 {
            let decay = if (zeta - 1.0).abs() < 1.0e-9 {
              0.5 * w0
            } else if zeta < 1.0 {
              zeta * w0
            } else {
              let root = w0 * (zeta * zeta - 1.0).sqrt()
              zeta * w0 - root
            }
            let amp = @cmp.maximum(1.0, (max - min).abs()) * 100.0
            let t_max = if amp > eps && decay > 0.0 {
              @math.ln(amp / eps) / decay + 2.0 * step
            } else {
              30.0
            }
            @cmp.minimum(max_k, @cmp.maximum(0, (t_max / step).ceil().to_int()))
          } else {
            max_k
          }
        }
        _ =>
          @cmp.minimum(
            max_k,
            @cmp.maximum(0, (blend.duration / step).ceil().to_int() + 1),
          )
      }
    _ => max_k
  }
  let mut k = k_start
  while k >= 0 {
    let s = k.to_double() * step
    if (player.smoothed(input, since + s) - raw).abs() > eps {
      return since + s + step
    }
    k -= 1
  }
  since + step
}

///|
fn base_anim(track : Track) -> Anim {
  { track: subdivide(track), additive: false, hold: true, paused: None, }
}

///|
/// When a drive's smoothing has settled to within tolerance.
fn settle_time(
  player : @MotionCore.Player,
  node : Int32,
  kind : @MotionCore.Kind,
  channel : Channel,
  since : Double,
  blend : @MotionCore.Blend,
) -> Double {
  let final_ = channel_at(player, node, kind, channel, since + 600.0)
  let mut w = since + blend.length()
  while w < since + 30.0 &&
        spread(channel_at(player, node, kind, channel, w), final_) >
        0.1 * tolerance(channel) {
    w += 0.05
  }
  w
}

///|
fn Native::lower(
  self : Native,
  player : @MotionCore.Player,
  id : Int32,
  channel : Channel,
  parts : Array[(@MotionCore.Base, Array[@MotionCore.Decay])],
  t : Double,
) -> Op {
  let kind = self.scene.nodes[id].kind
  let props = channel_props(kind, channel)
  let additive = channel
    is (Position
    | Anchor
    | Rotation
    | ScaleX
    | ScaleY
    | Opacity
    | Bounds
    | LineWidth
    | StrokeStart
    | StrokeEnd
    | DashPhase
    | ShadowOpacity
    | ShadowRadius
    | ShadowOffset)
  let anims = []
  let mut model = channel_at(player, id, kind, channel, t)
  let mut window = t
  let mut settled : Sample? = None
  let until = (timeline : @MotionCore.Timeline, origin : Double) => {
    @cmp.minimum(origin + timeline.duration, t + 30.0)
  }
  let sources = props.mapi((i, p) => {
    match parts[i].0 {
      Still(v) => Source::Fixed(v)
      Timed(timeline, origin, start) => timed(timeline, id, p, origin, start)
      Driven(_, _) => Sampled("drive")
    }
  })
  let boxed = channel is Outline && kind is (Rect | Ellipse)
  if !boxed {
    let prop = props[0]
    match (parts[0].0, sources[0]) {
      (_, Fixed(v)) => {
        model = sample_of(channel, v)
        settled = Some(model)
      }
      (Timed(timeline, origin, _), Animated(curves)) =>
        match tracks_of(id, channel, curves) {
          Ok(tracks) => anims.append(tracks.map(base_anim))
          Err(_) => window = @cmp.maximum(window, until(timeline, origin))
        }
      (Timed(timeline, origin, _), _) =>
        window = @cmp.maximum(window, until(timeline, origin))
      (Driven(i, since), _) => {
        let drive = self.scene.drives[i]
        let input = self.scene.inputs[drive.input]
        match input.kind {
          NumberIn(smooth=Some(_), min~, max~, ..) if channel
            is (Hidden | Words) => {
            let w = input_settle_time(player, drive.input, since, min, max)
            window = @cmp.maximum(window, w)
            settled = Some(channel_at(player, id, kind, channel, w))
          }
          NumberIn(smooth=Some(blend), ..) => {
            let w = settle_time(player, id, kind, channel, since, blend)
            window = @cmp.maximum(window, w)
            settled = Some(channel_at(player, id, kind, channel, w))
          }
          NumberIn(min~, max~, ..) if drive.target is Scrub(timeline) => {
            let x = if max == min {
              0.0
            } else {
              (player.smoothed(drive.input, t) - min) / (max - min)
            }
            let base = self.scene.nodes[id].base_value(prop)
            let starts = timeline.tracks
              .iter()
              .any(tr => {
                tr.node == id &&
                tr.prop == prop &&
                tr.keys.iter().any(k => k.value is Start)
              })
            match (starts, timed(timeline, id, prop, 0.0, base)) {
              (false, Animated(curves)) =>
                if tracks_of(id, channel, curves) is Ok(tracks) {
                  for track in tracks {
                    anims.push({
                      track: subdivide(track),
                      additive: false,
                      hold: true,
                      paused: Some(x * timeline.duration),
                    })
                  }
                }
              _ => ()
            }
          }
          _ => ()
        }
      }
      _ => ()
    }
    for d in parts[0].1 {
      match d.hold {
        Some(h) =>
          anims.push({
            track: {
              node: id,
              channel,
              levels: [Span(d.at, @cmp.maximum(d.until - d.at, 1.0e-6))],
              discrete: true,
              times: [0.0, 0.5, 1.0],
              values: [sample_of(channel, h), sample_of(channel, h)],
              timings: [],
            },
            additive: false,
            hold: false,
            paused: None,
          })
        None if additive => anims.append(decay_anims(id, channel, d))
        None => window = @cmp.maximum(window, d.at + decay_length(channel, d))
      }
    }
  } else {
    // A rect or ellipse outline from its size (and corner radius).
    let rect = kind is Rect
    let radius = if rect { sources[1] } else { Fixed(Num(0.0)) }
    for i, p in parts {
      for d in p.1 {
        window = @cmp.maximum(window, d.at + decay_length(channel, d))
      }
      match p.0 {
        Timed(timeline, origin, _) =>
          if !(sources[i] is Animated(_)) {
            window = @cmp.maximum(window, until(timeline, origin))
          }
        Driven(_, _) => window = @cmp.maximum(window, t + 30.0)
        Still(_) => ()
      }
    }
    let outline = (w : Double, h : Double, r : Double) => {
      Sample::Shape(
        if rect {
          RoundRect(w, h, @MotionCore.clamp_radius(w, h, r))
        } else {
          Oval(w, h)
        },
      )
    }
    match (sources[0], radius) {
      (Fixed(s), Fixed(r)) => {
        model = outline(s.vec().0, s.vec().1, r.num())
        settled = Some(model)
      }
      (Animated([c]), Fixed(r)) => {
        let r = r.num()
        anims.push(
          base_anim(
            outline_track(
              id,
              rect,
              c.levels,
              c.times,
              c.values.map(v => (v.vec().0, v.vec().1, r)),
              c.timings,
              [],
            ),
          ),
        )
      }
      (Fixed(s), Animated([c])) if rect => {
        let (w, h) = s.vec()
        anims.push(
          base_anim(
            outline_track(
              id,
              rect,
              c.levels,
              c.times,
              c.values.map(v => (w, h, v.num())),
              c.timings,
              [],
            ),
          ),
        )
      }
      (Animated([sc]), Animated([rc])) if rect && same_timing(sc, rc) =>
        anims.push(
          base_anim(
            outline_track(
              id,
              rect,
              sc.levels,
              sc.times,
              sc.values.mapi((i, v) => {
                (v.vec().0, v.vec().1, rc.values[i].num())
              }),
              sc.timings,
              [],
            ),
          ),
        )
      _ => {
        window = @cmp.maximum(window, t + 30.0)
        settled = None
      }
    }
  }
  if window > t {
    anims.push({
      track: if channel is (Hidden | Words) {
        bake_discrete(player, id, kind, channel, t, window)
      } else {
        bake(player, id, kind, channel, t, window)
      },
      additive: false,
      hold: false,
      paused: None,
    })
    if anims.length() == 1 {
      model = match settled {
        Some(s) => s
        None => channel_at(player, id, kind, channel, window)
      }
    }
  }
  { node: id, channel, at: t, model: Some(model), anims, }
}

///|
/// Ops for every live channel whose make-up changed at `t`. Call after
/// `player` has taken the events at `t` (and at time 0 for the first
/// state); valid until the next event or exit-time pass.
pub fn Native::react(
  self : Native,
  player : @MotionCore.Player,
  t : Double,
) -> Array[Op] {
  let ops = []
  for entry in self.live {
    let (id, channel) = entry
    let kind = self.scene.nodes[id].kind
    let parts = channel_props(kind, channel).map(p => player.parts(id, p, t))
    let key = pack_live_key(id, channel)
    if self.last.get(key) is Some(before) && before == parts {
      continue
    }
    self.last[key] = parts
    ops.push(self.lower(player, id, channel, parts, t))
  }
  ops
}

///|
/// Forgets what was lowered (after the stage dropped its animations).
pub fn Native::reset(self : Native) -> Unit {
  self.last.clear()
}
