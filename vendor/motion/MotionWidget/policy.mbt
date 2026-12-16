///|
let forever : Double = 1.0 / 0.0

///|
/// Far enough away that a timeline "has not started": a repeat level that begins
/// later reads 0.
let not_started : Double = 1.0e9

///|
/// Loop override for the autoplay timeline. `Authored` plays it as written;
/// `Once` plays one pass (the first pass of loops that repeat forever) and
/// holds the last pose; `Forever` repeats one pass.
#derive(Eq, Debug)
pub(all) enum LoopMode {
  Authored
  Once
  Forever
}

///|
pub fn LoopMode::parse(s : String) -> LoopMode? {
  match s {
    "authored" => Some(Authored)
    "once" => Some(Once)
    "forever" => Some(Forever)
    _ => None
  }
}

///|
pub fn LoopMode::name(self : LoopMode) -> String {
  match self {
    Authored => "authored"
    Once => "once"
    Forever => "forever"
  }
}

///|
/// What the system asks of motion (macOS: Reduce Motion).
#derive(Eq, Debug)
pub(all) enum MotionPreference {
  Full
  Reduced
}

///|
/// End of one pass of the autoplay timeline: the last key of a track, or the
/// end of the first pass of its outermost loop (all of a finite loop).
pub fn pass_end(timeline : @MotionCore.Timeline) -> Double {
  let mut end = 0.0
  for track in timeline.tracks {
    let t = if track.levels.length() > 0 {
      let l = track.levels[0]
      let cycle = if l.reverse { 2.0 * l.period } else { l.period }
      let passes = if l.count < forever { l.count } else { 1.0 }
      l.begin + cycle * passes
    } else if track.keys.length() > 0 {
      track.keys[track.keys.length() - 1].at
    } else {
      0.0
    }
    if t > end {
      end = t
    }
  }
  end
}

///|
/// Whether some track of the timeline repeats forever.
pub fn loops_forever(timeline : @MotionCore.Timeline) -> Bool {
  timeline.tracks.any(t => t.levels.any(l => l.count >= forever))
}

///|
/// Seconds after an input until the state machine is at rest: the longest
/// transition blend, number smoothing and trigger one-shot.
pub fn settle_time(scene : @MotionCore.Scene) -> Double {
  let mut settle = 0.0
  for layer in scene.layers {
    for tr in layer.transitions {
      settle = settle.max(tr.blend.length())
    }
  }
  for input in scene.inputs {
    if input.kind is NumberIn(smooth=Some(b), ..) {
      settle = settle.max(b.length())
    }
  }
  for shot in scene.oneshots {
    settle = settle.max(pass_end(shot.timeline))
  }
  settle
}

///|
/// A state that plays a timeline may run on its own: the scene is never idle.
pub fn has_state_timelines(scene : @MotionCore.Scene) -> Bool {
  scene.layers.any(l => l.states.any(s => s.play is Some(_)))
}

///|
/// How playback is bent for one scene.
#derive(Eq, Debug)
pub(all) struct Plan {
  loop_ : LoopMode
  /// Time the autoplay timeline starts; `None` until it is played.
  started : Double?
  preference : MotionPreference
  /// Loops that are not essential (decoration) are skipped under Reduce Motion.
  essential : Bool
  /// Pose to show under Reduce Motion instead of the end of one pass.
  rest_at : Double?
}

///|
pub fn Plan::new(
  loop_~ : LoopMode = Authored,
  started? : Double,
  preference~ : MotionPreference = Full,
  essential~ : Bool = false,
  rest_at? : Double,
) -> Plan {
  { loop_, started, preference, essential, rest_at, }
}

///|
/// The Reduce Motion policy: motion that is not essential is replaced by its
/// result. The autoplay timeline holds a rest pose (its end, or `rest_at`)
/// from the moment it starts, and an input takes effect at once: see
/// `Controller::send`, which jumps the clock past the machine's settle time.
/// Essential motion (a progress spinner) plays as authored.
pub fn Plan::reduced(self : Plan) -> Bool {
  self.preference == Reduced && !self.essential
}

///|
/// The scene's autoplay timeline under `plan`: every track is shifted to
/// `started` and then held, wrapped or left looping according to the loop
/// override or the Reduce Motion rest pose. Nodes, inputs and the machine are
/// untouched, so frames of the result have the same layout as the original.
pub fn effective_scene(
  scene : @MotionCore.Scene,
  plan : Plan,
) -> @MotionCore.Scene {
  let pass = pass_end(scene.autoplay)
  let begin = plan.started.unwrap_or(not_started)
  let level : @MotionCore.Repeat? = if plan.reduced() {
    let rest = plan.rest_at.unwrap_or(pass)
    if rest > 0.0 {
      // Begins one rest earlier, so the pose is already held at `started`.
      Some({ begin: begin - rest, period: rest, count: 1.0, reverse: false, })
    } else {
      None
    }
  } else if pass <= 0.0 {
    None
  } else {
    match plan.loop_ {
      Once => Some({ begin, period: pass, count: 1.0, reverse: false, })
      Forever => Some({ begin, period: pass, count: forever, reverse: false, })
      Authored =>
        if begin != 0.0 {
          Some({ begin, period: not_started, count: 1.0, reverse: false, })
        } else {
          None
        }
    }
  }
  guard level is Some(level) else { return scene }
  let tracks = scene.autoplay.tracks.map(t => {
    ..t,
    levels: [level, ..t.levels],
    begins: t.begins + begin,
  })
  { ..scene, autoplay: { ..scene.autoplay, tracks, }, }
}
