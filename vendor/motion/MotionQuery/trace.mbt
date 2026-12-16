///|
/// A scene and an event log. Facts are read from fresh players, so a trace
/// can be asked for any time in any order (a `Player` only moves forward).
pub struct Trace {
  priv scene : @MotionCore.Scene
  priv events : Array[@MotionCore.Event]
}

///|
/// A trace of `scene` with `events` (sorted by time; events at the same
/// time keep their order).
pub fn Trace::new(
  scene : @MotionCore.Scene,
  events~ : Array[@MotionCore.Event] = [],
) -> Trace {
  let sorted = events.copy()
  @MotionCore.stable_sort(sorted, e => e.at)
  { scene, events: sorted, }
}

///|
pub fn Trace::scene(self : Trace) -> @MotionCore.Scene {
  self.scene
}

///|
/// The events of the trace, in time order.
pub fn Trace::events(self : Trace) -> Array[@MotionCore.Event] {
  self.events.copy()
}

///|
/// Every node at time `t`, after the events at or before `t`.
pub fn Trace::frame(self : Trace, t : Double) -> @MotionCore.Frame {
  @MotionCore.frame(self.scene, self.events, t)
}

///|
/// The scene's own box, `[0, width] x [0, height]`.
pub fn Trace::stage(self : Trace) -> Box {
  stage(self.scene)
}

///|
/// Bounds of the node named `key` at time `t` (see `bounds`).
pub fn Trace::bounds(self : Trace, key : String, t : Double) -> Box? {
  bounds(self.frame(t), key)
}

///|
/// The times in `[0, until]` where the picture can change abruptly: the
/// events, and the exit-time passes the state machine runs on its own.
/// Each returned time is the first instant after the change.
pub fn Trace::changes(self : Trace, until : Double) -> Array[Double] {
  let out : Array[Double] = []
  let player = @MotionCore.Player::new(self.scene)
  fn add(t : Double) -> Unit {
    if t >= 0.0 && t <= until && !out.contains(t) {
      out.push(t)
    }
  }

  for e in self.events {
    if e.at > until {
      break
    }
    player.send(e)
    add(e.at)
  }
  while player.next_pass(until) is Some(at) {
    // The pass runs just after `at`; the state is settled from there on.
    player.advance_to(at + 1.0e-9)
    add(at)
  }
  @MotionCore.stable_sort(out, t => t)
  out
}
