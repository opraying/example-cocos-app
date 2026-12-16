///|
/// Cross-platform zero-FFI zero-layout batch `SamplerBackend` (`opraying/motion/MotionUi`).
/// Provides exact `@MotionCurve.Curve::progress` parity with `CABackend` and `WaapiBackend`
/// for Linux GTK4, Windows/Android fallback paths, and headless tests on `native+js`.

///|
/// One merged property sample emitted by `SamplerBackend::step(dt)` for a
/// single `(node, channel)` pair (ready for zero-layout visual-only host writes).
#derive(Eq, Debug)
pub(all) struct SampledUpdate {
  node : Int32
  channel : @MotionLower.Channel
  value : @MotionLower.Sample
}

///|
priv struct AbsoluteTrack {
  from : @MotionLower.Sample
  to : @MotionLower.Sample
  curve : @MotionCurve.Curve
  cached : Double
  mut elapsed : Double
}

///|
priv struct ResidualTrack {
  delta : @MotionLower.Sample
  zero : @MotionLower.Sample
  curve : @MotionCurve.Curve
  cached : Double
  mut elapsed : Double
}

///|
priv struct ChannelState {
  mut target : @MotionLower.Sample
  mut absolute : AbsoluteTrack?
  residuals : Array[ResidualTrack]
}

///|
priv struct PendingSamplerRetire {
  fired : Ref[Bool]
  finalize : () -> Unit
}

///|
/// Pure zero-FFI batch sampler backend implementing `@MotionUi.Backend`.
pub struct SamplerBackend {
  priv channels : Map[Int64, ChannelState]
  priv models : Map[Int64, @MotionLower.Sample]
  priv mut retires : Map[Int32, PendingSamplerRetire]?
  priv scratch_finished : Array[Int64]
}

///|
/// Construct an empty `SamplerBackend`.
pub fn SamplerBackend::new() -> SamplerBackend {
  { channels: Map([]), models: Map([]), retires: None, scratch_finished: [], }
}

///|
#inline
fn channel_tag(ch : @MotionLower.Channel) -> Int32 {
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
fn channel_from_tag(tag : Int32) -> @MotionLower.Channel {
  match tag {
    0 => Position
    1 => Anchor
    2 => Rotation
    3 => ScaleX
    4 => ScaleY
    5 => Opacity
    6 => Hidden
    7 => Bounds
    8 => Outline
    9 => Fill
    10 => Gradient
    11 => Stroke
    12 => LineWidth
    13 => StrokeStart
    14 => StrokeEnd
    15 => Dashes
    16 => DashPhase
    17 => ShadowColor
    18 => ShadowOpacity
    19 => ShadowRadius
    20 => ShadowOffset
    21 => Words
    22 => BackgroundColor
    23 => CornerRadius
    24 => BorderWidth
    25 => BorderColor
    _ => AffineTransform
  }
}

///|
#inline
fn pack_node_channel(node : Int32, ch : @MotionLower.Channel) -> Int64 {
  (node.to_int64() << 8) | channel_tag(ch).to_int64()
}

///|
#inline
fn packed_key_node(key : Int64) -> Int32 {
  (key >> 8).to_int()
}

///|
#inline
fn cache_track_spring(curve : @MotionCurve.Curve) -> Double {
  match curve {
    Spring(spring~, play_in~, ..) => {
      let nat = @MotionCurve.settle(spring)
      match play_in {
        Some(d) => if d > 0.0 { nat / d } else { 0.0 }
        None => nat
      }
    }
    Instant | Timing(..) => 0.0
  }
}

///|
#inline
fn track_total_duration(curve : @MotionCurve.Curve, cached : Double) -> Double {
  match curve {
    Instant => 0.0
    Timing(duration~, delay~, ..) => delay + duration
    Spring(play_in~, delay~, ..) =>
      match play_in {
        Some(d) => delay + d
        None => delay + cached
      }
  }
}

///|
#inline
fn pow2_cap(n : Int32) -> Int32 {
  if n <= 4 {
    4
  } else if n <= 8 {
    8
  } else if n <= 16 {
    16
  } else if n <= 32 {
    32
  } else if n <= 64 {
    64
  } else {
    let mut cap = 128
    while cap < n && cap < 1073741824 {
      cap = cap << 1
    }
    cap
  }
}

///|
fn make_absolute_track(
  from : @MotionLower.Sample,
  to : @MotionLower.Sample,
  curve : @MotionCurve.Curve,
) -> AbsoluteTrack {
  { from, to, curve, cached: cache_track_spring(curve), elapsed: 0.0, }
}

///|
fn make_residual_track(
  delta : @MotionLower.Sample,
  zero : @MotionLower.Sample,
  curve : @MotionCurve.Curve,
) -> ResidualTrack {
  { delta, zero, curve, cached: cache_track_spring(curve), elapsed: 0.0, }
}

///|
#inline
fn eval_track_progress(
  curve : @MotionCurve.Curve,
  cached : Double,
  elapsed : Double,
) -> Double {
  match curve {
    Instant => 1.0
    Timing(duration~, ease~, delay~) => {
      let active = elapsed - delay
      if active <= 0.0 {
        0.0
      } else if active >= duration {
        1.0
      } else {
        ease.at(active / duration, duration~)
      }
    }
    Spring(spring~, play_in~, delay~) => {
      let active = elapsed - delay
      if active <= 0.0 {
        0.0
      } else {
        match play_in {
          Some(d) =>
            if !(d > 0.0) || active >= d {
              1.0
            } else {
              spring.progress(active * cached)
            }
          None => if active >= cached { 1.0 } else { spring.progress(active) }
        }
      }
    }
  }
}

///|
#inline
fn lerp_sample(
  from : @MotionLower.Sample,
  to : @MotionLower.Sample,
  p : Double,
) -> @MotionLower.Sample {
  if p == 0.0 {
    return from
  }
  if p == 1.0 {
    return to
  }
  @MotionLower.Sample::lerp(from, to, p)
}

///|
#inline
fn add_sample(
  base : @MotionLower.Sample,
  delta : @MotionLower.Sample,
) -> @MotionLower.Sample {
  match (base, delta) {
    (Scalar(a), Scalar(b)) => Scalar(a + b)
    (Point(x0, y0), Point(x1, y1)) => Point(x0 + x1, y0 + y1)
    (Rgba(r0, g0, b0, a0), Rgba(r1, g1, b1, a1)) =>
      Rgba(r0 + r1, g0 + g1, b0 + b1, a0 + a1)
    _ => base
  }
}

///|
fn ChannelState::is_active(self : ChannelState) -> Bool {
  self.absolute is Some(_) || !self.residuals.is_empty()
}

///|
fn ChannelState::sample(self : ChannelState) -> @MotionLower.Sample {
  let mut val = match self.absolute {
    Some(abs) => {
      let p = eval_track_progress(abs.curve, abs.cached, abs.elapsed)
      lerp_sample(abs.from, abs.to, p)
    }
    None => self.target
  }
  for res in self.residuals {
    let p = eval_track_progress(res.curve, res.cached, res.elapsed)
    let rem = lerp_sample(res.delta, res.zero, p)
    val = add_sample(val, rem)
  }
  val
}

///|
fn SamplerBackend::apply_one(
  self : SamplerBackend,
  node : Int32,
  change : Change,
) -> Bool {
  let key = pack_node_channel(node, change.channel)
  self.models[key] = change.to
  if change.from == change.to ||
    change.curve.is_instant() ||
    !(change.curve.duration() > 0.0) {
    if self.channels.get(key) is Some(st) {
      st.target = change.to
    }
    return false
  }
  let st = match self.channels.get(key) {
    Some(existing) => existing
    None => { target: change.to, absolute: None, residuals: [], }
  }
  let was_active = st.is_active()
  let cur_sample = if was_active { st.sample() } else { change.from }
  st.target = change.to
  match change.mode {
    Residual =>
      match residual_endpoints(change.from, change.to) {
        Some((delta, zero)) =>
          // Spike 2 parity: fold > 2 stacked additive residuals into 1 FromPresentation
          // track starting seamlessly from the current sampled value.
          if st.residuals.length() >= 2 {
            st.residuals.clear()
            st.absolute = Some(
              make_absolute_track(cur_sample, change.to, change.curve),
            )
          } else {
            st.residuals.push(make_residual_track(delta, zero, change.curve))
          }
        None => {
          st.residuals.clear()
          st.absolute = Some(
            make_absolute_track(cur_sample, change.to, change.curve),
          )
        }
      }
    FromPresentation => {
      st.residuals.clear()
      st.absolute = Some(
        make_absolute_track(cur_sample, change.to, change.curve),
      )
    }
  }
  self.channels[key] = st
  true
}

///|
/// Return `true` while at least one channel track is still animating.
pub fn SamplerBackend::has_active(self : SamplerBackend) -> Bool {
  !self.channels.is_empty()
}

///|
/// Return the number of active `(node, channel)` tracks currently animating.
pub fn SamplerBackend::active_count(self : SamplerBackend) -> Int32 {
  self.channels.length().to_int()
}

///|
/// Return the number of active additive residual tracks on `(node, channel)`.
pub fn SamplerBackend::active_residual_count(
  self : SamplerBackend,
  node : Int32,
  channel : @MotionLower.Channel,
) -> Int32 {
  match self.channels.get(pack_node_channel(node, channel)) {
    Some(st) => st.residuals.length().to_int()
    None => 0
  }
}

///|
/// Advance all active tracks by `dt` seconds and return exactly one merged
/// `SampledUpdate` per active `(node, channel)`. Settled tracks emit their
/// final landing value and are removed; completed `retire` nodes invoke their
/// `finalize` callback idempotently.
pub fn SamplerBackend::step(
  self : SamplerBackend,
  dt : Double,
) -> Array[SampledUpdate] {
  let step_dt = if dt > 0.0 { dt } else { 0.0 }
  let n = self.channels.length()
  let updates : Array[SampledUpdate] = if n == 0 {
    []
  } else {
    Array(capacity=pow2_cap(n))
  }
  self.scratch_finished.clear()
  for key, st in self.channels {
    if st.absolute is Some(abs) {
      abs.elapsed = abs.elapsed + step_dt
    }
    for res in st.residuals {
      res.elapsed = res.elapsed + step_dt
    }
    let val = st.sample()
    updates.push({
      node: packed_key_node(key),
      channel: channel_from_tag((key & 255L).to_int()),
      value: val,
    })
    if st.absolute is Some(abs) &&
      abs.elapsed >= track_total_duration(abs.curve, abs.cached) {
      st.absolute = None
    }
    if !st.residuals.is_empty() {
      st.residuals.retain(fn(r) {
        r.elapsed < track_total_duration(r.curve, r.cached)
      })
    }
    if !st.is_active() {
      self.scratch_finished.push(key)
    }
  }
  for key in self.scratch_finished {
    self.channels.remove(key)
  }
  match self.retires {
    Some(retires) if !retires.is_empty() => {
      let settled_nodes : Array[Int32] = []
      for node, _ in retires {
        let mut still_running = false
        for key, _ in self.channels {
          if packed_key_node(key) == node {
            still_running = true
            break
          }
        }
        if !still_running {
          settled_nodes.push(node)
        }
      }
      for node in settled_nodes {
        if retires.get(node) is Some(entry) {
          retires.remove(node)
          self.clear_node_models(node)
          if !entry.fired.val {
            entry.fired.val = true
            (entry.finalize)()
          }
        }
      }
    }
    _ => ()
  }
  updates
}

///|
fn SamplerBackend::clear_node_models(
  self : SamplerBackend,
  node : Int32,
) -> Unit {
  let stale : Array[Int64] = []
  for key, _ in self.models {
    if packed_key_node(key) == node {
      stale.push(key)
    }
  }
  for key in stale {
    self.models.remove(key)
  }
}

///|
/// Apply one or more property transitions onto `node`.
pub fn SamplerBackend::apply(
  self : SamplerBackend,
  node : Int32,
  changes : ArrayView[Change],
) -> Unit {
  for ch in changes {
    ignore(self.apply_one(node, ch))
  }
}

///|
pub impl Backend for SamplerBackend with fn apply(self, node, changes) {
  self.apply(node, changes)
}

///|
/// Play `changes` as an exit transition on `node`, invoking `finalize` idempotently
/// once all exit tracks settle in `step(dt)` (or synchronously if no exit track
/// can be started, returning `false`).
pub fn SamplerBackend::retire(
  self : SamplerBackend,
  node : Int32,
  changes : ArrayView[Change],
  finalize : () -> Unit,
) -> Bool {
  let mut started = false
  for ch in changes {
    if self.apply_one(node, ch) {
      started = true
    }
  }
  if !started {
    finalize()
    return false
  }
  let retires = match self.retires {
    Some(m) => m
    None => {
      let m : Map[Int32, PendingSamplerRetire] = Map([])
      self.retires = Some(m)
      m
    }
  }
  retires[node] = { fired: { val: false, }, finalize, }
  true
}

///|
pub impl Backend for SamplerBackend with fn retire(
  self,
  node,
  changes,
  finalize,
) {
  self.retire(node, changes, finalize)
}

///|
fn SamplerBackend::current_point(
  self : SamplerBackend,
  node : Int32,
  channel : @MotionLower.Channel,
) -> (Double, Double)? {
  let key = pack_node_channel(node, channel)
  let sample = match self.channels.get(key) {
    Some(st) => Some(st.sample())
    None => self.models.get(key)
  }
  match sample {
    Some(Point(a, b)) => Some((a, b))
    _ => None
  }
}

///|
/// Read `node`'s in-flight presentation rect `(x, y, w, h)` from active `Position`
/// and `Bounds` tracks (falling back to latest recorded model geometry).
pub fn SamplerBackend::presentation_rect(
  self : SamplerBackend,
  node : Int32,
) -> (Double, Double, Double, Double)? {
  let pos = self.current_point(node, Position)
  let sz = self.current_point(node, Bounds)
  match (pos, sz) {
    (None, None) => None
    _ => {
      let (x, y) = pos.unwrap_or((0.0, 0.0))
      let (w, h) = sz.unwrap_or((0.0, 0.0))
      Some((x, y, w, h))
    }
  }
}

///|
pub impl Backend for SamplerBackend with fn presentation_rect(self, node) {
  self.presentation_rect(node)
}

///|
/// Cancel all active tracks and pending retire state for `node`.
pub fn SamplerBackend::cancel(self : SamplerBackend, node : Int32) -> Unit {
  if self.retires is Some(retires) {
    if retires.get(node) is Some(entry) {
      entry.fired.val = true
      retires.remove(node)
    }
  }
  let stale : Array[Int64] = []
  for key, _ in self.channels {
    if packed_key_node(key) == node {
      stale.push(key)
    }
  }
  for key in stale {
    self.channels.remove(key)
  }
}

///|
pub impl Backend for SamplerBackend with fn cancel(self, node) {
  self.cancel(node)
}
