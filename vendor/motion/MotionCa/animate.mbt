///|
fn timing_function(
  timing : @MotionLower.Timing,
) -> @QuartzCore.CAMediaTimingFunction {
  match timing {
    Linear =>
      match @QuartzCore.k_ca_media_timing_function_linear() {
        Some(name) =>
          @QuartzCore.CAMediaTimingFunction::function_with_name(name)
        None => abort("kCAMediaTimingFunctionLinear")
      }
    Cubic(x1, y1, x2, y2) =>
      @QuartzCore.CAMediaTimingFunction::function_with_control_points(
        x1, y1, x2, y2,
      )
  }
}

///|
/// Applies one timing level. Inner levels fill both ways; the outermost
/// one fills both ways when `hold`, forwards for a `From` level, and not
/// at all for an overlay. Only the outermost level is offset by `base`.
fn set_level(
  timing : @QuartzCore.CAMediaTiming,
  level : @MotionLower.Level,
  outermost : Bool,
  hold : Bool,
  base : Double,
) -> Unit {
  let base = if outermost { base } else { 0.0 }
  match level {
    Span(begin, duration) => {
      timing.set_begin_time(base + begin)
      timing.set_duration(duration)
    }
    Repeat(begin, period, count, reverse) => {
      timing.set_begin_time(base + begin)
      timing.set_duration(period)
      timing.set_repeat_count(count)
      timing.set_autoreverses(reverse)
    }
    From(begin) => {
      timing.set_begin_time(base + begin)
      timing.set_duration(1.0e9)
    }
  }
  let mode = if level is From(_) {
    @QuartzCore.k_ca_fill_mode_forwards()
  } else if !outermost || hold {
    @QuartzCore.k_ca_fill_mode_both()
  } else {
    None
  }
  if mode is Some(m) {
    timing.set_fill_mode(m)
  }
}

///|
/// One track as a keyframe animation of `key_path` inside one group per
/// outer clock.
fn build(
  track : @MotionLower.Track,
  key_path : String,
  convert : (@MotionLower.Sample) -> @Foundation.NSObject,
  additive~ : Bool = false,
  hold~ : Bool = true,
  paused? : Double,
  within? : Double,
) -> @QuartzCore.CAAnimation {
  let anim = @QuartzCore.CAKeyframeAnimation::animation_with_key_path(
    Some(ns(key_path)),
  )
  anim.set_values(
    Some(@Foundation.NSArray::from_objects(track.values.map(convert))),
  )
  anim.set_key_times(
    Some(
      @Foundation.NSArrayOf::from_array(
        track.times.map(t => @Foundation.NSNumber::number_with_double(t)),
      ),
    ),
  )
  anim.as_capropertyanimation().set_additive(additive)
  if track.discrete {
    match @QuartzCore.k_ca_animation_discrete() {
      Some(mode) => anim.set_calculation_mode(mode)
      None => ()
    }
  } else if track.timings.iter().any(t => !(t is Linear)) {
    anim.set_timing_functions(
      Some(
        @Foundation.NSArrayOf::from_array(track.timings.map(timing_function)),
      ),
    )
  }
  // Inside a group that begins at scene time `within`, times are relative
  // to it.
  let base = match (paused, within) {
    (Some(_), _) => 0.0
    (None, Some(at)) => -at
    (None, None) => origin
  }
  let depth = track.levels.length()
  set_level(
    anim.as_camediatiming(),
    track.levels[depth - 1],
    depth == 1,
    hold,
    base,
  )
  anim.as_caanimation().set_removed_on_completion(false)
  let mut current = anim.as_caanimation()
  for i = depth - 2; i >= 0; i = i - 1 {
    let group = @QuartzCore.CAAnimationGroup::new()
    group.set_animations(Some(@Foundation.NSArrayOf::from_array([current])))
    set_level(group.as_camediatiming(), track.levels[i], i == 0, hold, base)
    group.as_caanimation().set_removed_on_completion(false)
    current = group.as_caanimation()
  }
  if paused is Some(at) {
    // Frozen at local time `at`: speed 0 ignores the parent clock.
    let group = @QuartzCore.CAAnimationGroup::new()
    group.set_animations(Some(@Foundation.NSArrayOf::from_array([current])))
    let timing = group.as_camediatiming()
    timing.set_speed(0.0)
    timing.set_time_offset(at)
    timing.set_duration(1.0e9)
    if @QuartzCore.k_ca_fill_mode_both() is Some(m) {
      timing.set_fill_mode(m)
    }
    group.as_caanimation().set_removed_on_completion(false)
    current = group.as_caanimation()
  }
  current
}

///|
/// One track as a keyframe animation inside one group per outer clock.
pub fn animation(
  track : @MotionLower.Track,
  kind : @MotionCore.Kind,
) -> @QuartzCore.CAAnimation {
  build(track, track.channel.key_path(kind), v => {
    sample_object(track.channel, v)
  })
}

///|
/// Where a channel lives: (layer, key path, value conversion) per target.
fn Stage::targets(
  self : Stage,
  key : String,
  handle : Handle,
  kind : @MotionCore.Kind,
  channel : @MotionLower.Channel,
) -> Array[
  (@QuartzCore.CALayer, String, (@MotionLower.Sample) -> @Foundation.NSObject),
] {
  let plain = (layer : @QuartzCore.CALayer) => {
    [
      (
        layer,
        channel.key_path(kind),
        (v : @MotionLower.Sample) => sample_object(channel, v),
      ),
    ]
  }
  match handle {
    Shape(s, Some(f)) =>
      match channel {
        Outline =>
          [f.mask.as_calayer(), f.stroke.as_calayer()].map(l => {
            (l, "path", (v : @MotionLower.Sample) => sample_object(channel, v))
          })
        Bounds =>
          [s.as_calayer(), f.gradient.as_calayer()].map(l => {
            (
              l,
              "bounds.size",
              (v : @MotionLower.Sample) => sample_object(channel, v),
            )
          })
        Gradient => {
          let g = f.gradient.as_calayer()
          let part = (v : @MotionLower.Sample) => {
            match v {
              Paint(p) => gradient_parts(p, @MotionCore.white)
              _ => gradient_parts(Solid(@MotionCore.clear), @MotionCore.white)
            }
          }
          [
            (g, "colors", v => part(v).0.as_nsobject()),
            (g, "locations", v => part(v).1.as_nsarray().as_nsobject()),
            (g, "startPoint", v => point_object(part(v).2)),
            (g, "endPoint", v => point_object(part(v).3)),
          ]
        }
        Fill => []
        Stroke | LineWidth | StrokeStart | StrokeEnd | Dashes | DashPhase =>
          plain(f.stroke.as_calayer())
        _ => plain(s.as_calayer())
      }
    Shape(_, None) if channel is Gradient => []
    Glyph(host, mask) =>
      match channel {
        Fill =>
          [
            (
              host,
              "backgroundColor",
              (v : @MotionLower.Sample) => sample_object(channel, v),
            ),
          ]
        Words =>
          [
            (
              mask,
              "contents",
              (v : @MotionLower.Sample) => {
                match v {
                  Text(s) => self.glyph_image(key, s)
                  _ => self.glyph_image(key, "")
                }
              },
            ),
          ]
        _ => plain(host)
      }
    _ => plain(handle.layer())
  }
}

///|
/// Adds every track of `plan` to its layer.
pub fn Stage::animate(self : Stage, plan : @MotionLower.Plan) -> Unit {
  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  for track in plan.tracks {
    let node = self.scene.nodes[track.node]
    let key = self.key_of(track.node)
    guard self.handles.get(key) is Some(handle) else { continue }
    self.own(key, track.channel)
    if track.channel is Gradient &&
      track.values.get(0) is Some(Paint(p)) &&
      handle is Shape(_, Some(f)) {
      set_kind(f.gradient, p)
    }
    let name = ns("plan.\{track.channel.key_path(node.kind)}")
    for target in self.targets(key, handle, node.kind, track.channel) {
      let (layer, key_path, convert) = target
      layer.add_animation(
        build(track, key_path, convert),
        for_key=ns("\{name}.\{key_path}"),
      )
    }
  }
  @QuartzCore.CATransaction::commit()
}

///|
/// Applies lowered ops: each replaces its channel's model value and live
/// animations (in order: base, then overlays).
pub fn Stage::apply(self : Stage, ops : Array[@MotionLower.Op]) -> Unit {
  @QuartzCore.CATransaction::begin()
  @QuartzCore.CATransaction::set_disable_actions(true)
  for op in ops {
    let node = self.scene.nodes[op.node]
    let key = self.key_of(op.node)
    guard self.handles.get(key) is Some(handle) else { continue }
    self.own(key, op.channel)
    let slot = "\{key}|\{op.channel.key_path(node.kind)}"
    let targets = self.targets(key, handle, node.kind, op.channel)
    if self.delays.get(op.node) is Some((_, lag)) && lag > 0.0 {
      self.apply_lagged(key, handle, op, targets, slot, lag)
      continue
    }
    if self.running.get(slot) is Some(names) {
      for name in names {
        for target in targets {
          target.0.remove_animation_for_key(ns(name))
        }
      }
    }
    if op.model is Some(sample) {
      self.set(key, handle, op.channel, sample, @MotionCore.white)
    }
    if op.channel is Gradient && handle is Shape(_, Some(f)) {
      for a in op.anims {
        if a.track.values.get(0) is Some(Paint(p)) {
          set_kind(f.gradient, p)
          break
        }
      }
    }
    let names = []
    for i, a in op.anims {
      for target in targets {
        let (layer, key_path, convert) = target
        let name = "live.\{i}.\{key_path}"
        names.push(name)
        layer.add_animation(
          build(
            a.track,
            key_path,
            convert,
            additive=a.additive,
            hold=a.hold,
            paused?=a.paused,
          ),
          for_key=ns(name),
        )
      }
    }
    self.running[slot] = names
  }
  @QuartzCore.CATransaction::commit()
}

///|
/// Hands the native channels to Core Animation: the autoplay plan, then
/// the live channels as `player` (fresh, or after its time-0 events) has
/// them at time 0. Apply `Native::react` after each later event.
pub fn Stage::start(self : Stage, player : @MotionCore.Player) -> Unit {
  guard self.native is Some(native) else { return }
  native.reset()
  let frame = player.frame(0.0)
  for entry in native.live {
    let (id, channel) = entry
    let key = self.key_of(id)
    if channel is (Rotation | ScaleX | ScaleY) {
      for n in frame.nodes {
        if n.key == key {
          self.pose[key] = (n.rotation * @math.PI / 180.0, n.scale.0, n.scale.1)
        }
      }
    }
  }
  self.animate(native.plan)
  self.apply(native.react(player, 0.0))
}

///|
/// Removes every native animation (sampler mode).
pub fn Stage::stop(self : Stage) -> Unit {
  for _, handle in self.handles {
    for layer in handle.layers() {
      layer.remove_all_animations()
    }
  }
  self.animated.clear()
  self.running.clear()
  self.history.clear()
}

///|
/// Applies an op to copy 0 of a native replicator whose copies lag behind
/// it (`instanceDelay`): copy i shows copy 0's animations `i * delay`
/// earlier, so what copy 0 showed before `op.at` must stay. Nothing is
/// removed or set on the model (after the first op): the op becomes one
/// group per target from `op.at` on, its model value a constant first
/// (non-additive, so it replaces everything older), then its animations.
/// Groups older than every copy's clock are dropped.
fn Stage::apply_lagged(
  self : Stage,
  key : String,
  handle : Handle,
  op : @MotionLower.Op,
  targets : Array[
    (@QuartzCore.CALayer, String, (@MotionLower.Sample) -> @Foundation.NSObject),
  ],
  slot : String,
  lag : Double,
) -> Unit {
  let generations = self.history.get(slot).unwrap_or([])
  if generations.is_empty() && op.model is Some(sample) {
    self.set(key, handle, op.channel, sample, @MotionCore.white)
  }
  let serial = self.serial.val
  self.serial.val += 1
  let added = []
  for target in targets {
    let (layer, key_path, convert) = target
    let parts = []
    if op.model is Some(sample) {
      let still : @MotionLower.Track = {
        node: op.node,
        channel: op.channel,
        levels: [Span(op.at, 1.0e9)],
        discrete: true,
        times: [0.0, 0.5, 1.0],
        values: [sample, sample],
        timings: [],
      }
      parts.push(build(still, key_path, convert, within=op.at))
    }
    for a in op.anims {
      parts.push(
        build(
          a.track,
          key_path,
          convert,
          additive=a.additive,
          hold=a.hold,
          paused?=a.paused,
          within=op.at,
        ),
      )
    }
    let group = @QuartzCore.CAAnimationGroup::new()
    group.set_animations(Some(@Foundation.NSArrayOf::from_array(parts)))
    let timing = group.as_camediatiming()
    timing.set_begin_time(origin + op.at)
    timing.set_duration(1.0e9)
    if @QuartzCore.k_ca_fill_mode_forwards() is Some(m) {
      timing.set_fill_mode(m)
    }
    group.as_caanimation().set_removed_on_completion(false)
    let name = "lagged.\{serial}.\{key_path}"
    layer.add_animation(group.as_caanimation(), for_key=ns(name))
    added.push((layer, name))
  }
  generations.push((op.at, added))
  // A group is hidden by the next one from its start on; once even the
  // last copy's clock is past that start, it is never shown again.
  while generations.length() >= 2 && generations[1].0 < op.at - lag - 0.1 {
    for entry in generations[0].1 {
      entry.0.remove_animation_for_key(ns(entry.1))
    }
    generations.remove(0) |> ignore
  }
  self.history[slot] = generations
}

///|
/// Applies `Native::react` at `t` onto this stage (no-op without a native
/// lowering).
pub fn Stage::apply_react(
  self : Stage,
  player : @MotionCore.Player,
  t : Double,
) -> Unit {
  guard self.native is Some(native) else { return }
  self.apply(native.react(player, t))
}

///|
/// Rebuilds plan + live animations for scene time `t` from a fresh player
/// that only receives `events` with `at <= t` (and exit-time passes). Call
/// after a scrub or seek that moves earlier than the last applied live op
/// — discrete label windows (`hold: false`) do not cover times before their
/// `begin`, so seeking back without re-lowering drops to the model value
/// (often the initial `"0%"`).
pub fn Stage::replay_live(
  self : Stage,
  events : Array[@MotionCore.Event],
  t : Double,
) -> @MotionCore.Player {
  let player = @MotionCore.Player::new(self.scene)
  self.stop()
  guard self.native is Some(native) else {
    for e in events {
      if e.at <= t {
        player.send(e)
      } else {
        break
      }
    }
    return player
  }
  self.start(player)
  let mut next = 0
  while true {
    let at = if next < events.length() { events[next].at } else { 1.0e9 }
    let limit = if at <= t { at } else { t }
    if player.next_pass(limit) is Some(x) {
      player.advance_to(x)
      self.apply(native.react(player, x))
      continue
    }
    if at <= t {
      player.send(events[next])
      next += 1
      self.apply(native.react(player, at))
      continue
    }
    break
  }
  self.seek(t)
  player
}

///|
/// Makes every text node show `frame`'s content, even if Words was lowered
/// to a discrete `CAKeyframeAnimation`. Scrubbing (and mid-timeline seeks)
/// otherwise miss `hold: false` windows and the presentation falls back to
/// the model — often the initial `"0%"`.
pub fn Stage::sync_words(self : Stage, frame : @MotionCore.Frame) -> Unit {
  for raw in frame.nodes {
    guard self.handles.get(raw.key) is Some(handle) else { continue }
    match handle {
      Words(text) => {
        text.as_calayer().remove_all_animations()
        self.set(raw.key, handle, Words, Text(raw.content), raw.tint)
      }
      Glyph(host, mask) => {
        // Discrete label tracks animate the mask's `contents`.
        mask.remove_all_animations()
        host.remove_all_animations()
        self.set(raw.key, handle, Words, Text(raw.content), raw.tint)
      }
      _ => ()
    }
  }
}
