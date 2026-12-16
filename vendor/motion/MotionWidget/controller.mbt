///|
let next_id : Ref[Int32] = Ref(1)

///|
/// What a view is told about how to show its scene.
#derive(Eq, Debug)
pub(all) struct Props {
  fit : Fit
  alignment : Alignment
  autoplay : Bool
  loop_ : LoopMode
  paused : Bool
  rate : Double
  essential : Bool
  rest_at : Double?
}

///|
pub fn Props::new(
  fit~ : Fit = Contain,
  alignment~ : Alignment = Center,
  autoplay~ : Bool = true,
  loop_~ : LoopMode = Authored,
  paused~ : Bool = false,
  rate~ : Double = 1.0,
  essential~ : Bool = false,
  rest_at? : Double,
) -> Props {
  { fit, alignment, autoplay, loop_, paused, rate, essential, rest_at, }
}

///|
/// Playback of one scene, driven by app code and by a view that calls
/// `advance` once per display tick. Everything here is pure: the view reads
/// `frame` and draws it.
///
/// The scene clock runs in seconds while the controller is running (not paused,
/// visible, rate above 0). Inputs are events stamped with the clock; `seek`
/// rewinds the clock and drops the events after it.
pub struct Controller {
  id : String
  scene : @MotionCore.Scene
  priv mut effective : @MotionCore.Scene
  priv mut player : @MotionCore.Player
  priv log : Array[@MotionCore.Event]
  priv mut clock : Double
  priv mut plan : Plan
  priv mut playing : Bool
  priv mut paused : Bool
  priv mut visible : Bool
  priv mut rate : Double
  priv mut configured : Bool
  priv mut explicit_start : Bool
  priv mut completed : Bool
  priv mut last_event : Double
  priv mut dirty : Bool
  priv mut states : Array[(String, String)]
  priv pass : Double
  priv bounded : Bool
  priv settle : Double
  priv ever_busy : Bool
  priv counters : Map[String, Double]
  priv state_callbacks : Array[(String, String, String) -> Unit]
  priv complete_callbacks : Array[() -> Unit]
}

///|
pub fn Controller::new(scene : @MotionCore.Scene, id? : String) -> Controller {
  let id = match id {
    Some(id) => id
    None => {
      let n = next_id.val
      next_id.val = n + 1
      "motion-\{n}"
    }
  }
  let plan = Plan::new(started=0.0)
  let player = @MotionCore.Player::new(scene)
  {
    id,
    scene,
    effective: scene,
    player,
    log: [],
    clock: 0.0,
    plan,
    playing: true,
    paused: false,
    visible: true,
    rate: 1.0,
    configured: false,
    explicit_start: false,
    completed: false,
    last_event: -1.0e9,
    dirty: true,
    states: [],
    pass: pass_end(scene.autoplay),
    bounded: !loops_forever(scene.autoplay),
    settle: settle_time(scene),
    ever_busy: has_state_timelines(scene),
    counters: Map([]),
    state_callbacks: [],
    complete_callbacks: [],
  }
}

///|
fn Controller::rebuild(self : Controller) -> Unit {
  self.effective = effective_scene(self.scene, self.plan)
  let player = @MotionCore.Player::new(self.effective)
  for e in self.log {
    player.send(e)
  }
  self.player = player
  self.dirty = true
}

///|
fn Controller::replan(self : Controller, plan : Plan) -> Unit {
  if plan != self.plan {
    self.plan = plan
    self.rebuild()
    self.completed = false
  }
}

///|
/// Applies the playback props of a view. `autoplay` is read the first time:
/// without it the timeline waits for `play`/`restart` (unless one came first).
pub fn Controller::configure(self : Controller, props : Props) -> Unit {
  if !self.configured {
    self.configured = true
    if !props.autoplay && !self.explicit_start {
      self.replan({ ..self.plan, started: None, })
    }
  }
  self.paused = props.paused
  self.rate = if props.rate > 0.0 { props.rate } else { 0.0 }
  self.replan({
    ..self.plan,
    loop_: props.loop_,
    essential: props.essential,
    rest_at: props.rest_at,
  })
}

///|
/// Sets the system preference (the view reads it from the OS).
pub fn Controller::set_motion(
  self : Controller,
  preference : MotionPreference,
) -> Unit {
  if preference == self.plan.preference {
    return
  }
  self.replan({ ..self.plan, preference, })
  if self.plan.reduced() {
    self.finish_for_reduced()
  }
}

///|
/// Reduce Motion jumps to the end state: in flight transitions finish and
/// `on_complete` fires for a timeline that has an end.
fn Controller::finish_for_reduced(self : Controller) -> Unit {
  self.clock = self.clock + self.settle
  self.notify()
  self.check_complete(true)
}

///|
pub fn Controller::set_visible(self : Controller, visible : Bool) -> Unit {
  self.visible = visible
}

///|
pub fn Controller::is_visible(self : Controller) -> Bool {
  self.visible
}

///|
pub fn Controller::preference(self : Controller) -> MotionPreference {
  self.plan.preference
}

///|
/// The clock advances: not paused (by app code or props), visible, rate > 0.
pub fn Controller::is_running(self : Controller) -> Bool {
  self.playing && !self.paused && self.visible && self.rate > 0.0
}

///|
/// Whether the autoplay timeline cycles without an end under the current plan
/// (used by hosts for InactivePause: keep a display link while shown but not
/// key so a forever loop can resume with phase).
pub fn Controller::loops_indefinitely(self : Controller) -> Bool {
  !self.plan.reduced() &&
  self.pass > 0.0 &&
  self.plan.started is Some(_) &&
  (self.plan.loop_ == Forever || (self.plan.loop_ == Authored && !self.bounded))
}

///|
pub fn Controller::time(self : Controller) -> Double {
  self.clock
}

///|
pub fn Controller::frame(self : Controller) -> @MotionCore.Frame {
  self.player.frame(self.clock)
}

///|
/// Return the effective scene after playback/loop/reduce-motion policy rewrite.
pub fn Controller::effective_scene(self : Controller) -> @MotionCore.Scene {
  self.effective
}

///|
/// Return the underlying pure `@MotionCore.Player` driving `self`.
pub fn Controller::player(self : Controller) -> @MotionCore.Player {
  self.player
}

///|
/// Return the current length of the input/pointer event log recorded on `self`.
pub fn Controller::event_count(self : Controller) -> Int32 {
  self.log.length()
}

///|
/// Whether the view must redraw: the picture changes with the clock, or the
/// controller changed since `mark_drawn`.
pub fn Controller::needs_frame(self : Controller) -> Bool {
  if self.dirty {
    return true
  }
  if !self.is_running() {
    return false
  }
  if self.ever_busy {
    return true
  }
  let timeline_busy = match self.plan.started {
    Some(s) => {
      let cycling = !self.plan.reduced() &&
        self.pass > 0.0 &&
        (
          self.plan.loop_ == Forever ||
          (self.plan.loop_ == Authored && !self.bounded)
        )
      cycling || self.clock < s + self.hold_end()
    }
    None => false
  }
  timeline_busy || self.clock < self.last_event + self.settle
}

///|
fn Controller::hold_end(self : Controller) -> Double {
  if self.plan.reduced() {
    self.plan.rest_at.unwrap_or(self.pass)
  } else {
    self.pass
  }
}

///|
pub fn Controller::mark_drawn(self : Controller) -> Unit {
  self.dirty = false
}

///|
/// Moves the clock by `dt` wall seconds (times the rate) when running and
/// reports state changes and completion.
pub fn Controller::advance(self : Controller, dt : Double) -> Unit {
  if !self.is_running() || dt <= 0.0 {
    return
  }
  self.clock = self.clock + dt * self.rate
  self.dirty = true
  self.notify()
  self.check_complete(false)
}

///|
fn Controller::notify(self : Controller) -> Unit {
  if self.state_callbacks.is_empty() || self.effective.layers.is_empty() {
    return
  }
  let now = self.player.states(self.clock)
  let before = self.states
  self.states = now
  for i in 0..<now.length() {
    if i < before.length() && before[i].1 != now[i].1 {
      for cb in self.state_callbacks {
        cb(now[i].0, before[i].1, now[i].1)
      }
    }
  }
}

///|
fn Controller::check_complete(self : Controller, force : Bool) -> Unit {
  guard self.plan.started is Some(s) else { return }
  let ends = self.pass > 0.0 &&
    (
      self.plan.reduced() ||
      self.plan.loop_ == Once ||
      (self.plan.loop_ == Authored && self.bounded)
    )
  if !ends || self.completed {
    return
  }
  if force || self.clock >= s + self.hold_end() {
    self.completed = true
    for cb in self.complete_callbacks {
      cb()
    }
  }
}

///|
pub fn Controller::play(self : Controller) -> Unit {
  self.playing = true
  self.explicit_start = true
  if self.plan.started is None {
    self.replan({ ..self.plan, started: Some(self.clock), })
  }
}

///|
pub fn Controller::pause(self : Controller) -> Unit {
  self.playing = false
}

///|
/// Plays the autoplay timeline again from its start, now.
/// Hosts typically drive this by bumping a `restart` counter (`bind_restart`),
/// Loom's sequence-number pattern: each increase replays without a command API.
pub fn Controller::restart(self : Controller) -> Unit {
  self.playing = true
  self.explicit_start = true
  self.completed = false
  self.plan = { ..self.plan, started: Some(self.clock), }
  self.rebuild()
  if self.plan.reduced() {
    self.finish_for_reduced()
  }
}

///|
/// Moves the clock to `t` (seconds on the scene clock, which is the
/// timeline's time when it started at 0). Input events after `t` are dropped.
pub fn Controller::seek(self : Controller, t : Double) -> Unit {
  let t = if t > 0.0 { t } else { 0.0 }
  self.log.retain(fn(e) { e.at <= t })
  self.last_event = if self.log.is_empty() {
    -1.0e9
  } else {
    self.log[self.log.length() - 1].at
  }
  self.clock = t
  self.completed = false
  self.rebuild()
  if !self.state_callbacks.is_empty() && !self.effective.layers.is_empty() {
    self.states = self.player.states(t)
  }
  self.check_complete(false)
}

///|
/// Applies an input action now (a typed handle's action, such as
/// `switch.on.set(true)`). Under Reduce Motion the clock then jumps past the
/// machine's settle time, so the change shows its result at once.
pub fn Controller::send(self : Controller, action : @MotionCore.Action) -> Unit {
  let e : @MotionCore.Event = { at: self.clock, kind: Act(action), }
  self.player.send(e)
  self.log.push(e)
  self.last_event = self.clock
  self.dirty = true
  if self.plan.reduced() {
    self.clock = self.clock + self.settle
  }
  self.notify()
}

///|
/// Forwards a pointer event in **scene** coordinates (same space as
/// `MotionCore.Event` / Preview / Verify). Logs it like `send`, so hosts can
/// drive Click/Down/Up/Enter/Leave listeners. Under Reduce Motion the clock
/// jumps past settle after the event, matching `send`.
pub fn Controller::pointer(
  self : Controller,
  kind : @MotionCore.PointerKind,
  x : Double,
  y : Double,
) -> Unit {
  let e : @MotionCore.Event = { at: self.clock, kind: Pointer(kind, x, y), }
  self.player.send(e)
  self.log.push(e)
  self.last_event = self.clock
  self.dirty = true
  if self.plan.reduced() {
    self.clock = self.clock + self.settle
  }
  self.notify()
}

///|
fn Controller::input_index(self : Controller, name : String) -> Int32 {
  for i, input in self.scene.inputs {
    if input.name == name {
      return i
    }
  }
  abort("motion: no input named '\{name}'")
}

///|
pub fn Controller::set_bool(self : Controller, name : String, v : Bool) -> Unit {
  self.send(SetBool(self.input_index(name), v))
}

///|
pub fn Controller::toggle(self : Controller, name : String) -> Unit {
  self.send(Toggle(self.input_index(name)))
}

///|
pub fn Controller::set_number(
  self : Controller,
  name : String,
  v : Double,
) -> Unit {
  self.send(SetNumber(self.input_index(name), v))
}

///|
pub fn Controller::set_choice(
  self : Controller,
  name : String,
  case_ : String,
) -> Unit {
  let i = self.input_index(name)
  guard self.scene.inputs[i].kind is ChoiceIn(cases, _) else {
    abort("motion: input '\{name}' is not a choice")
  }
  for k, c in cases {
    if c == case_ {
      self.send(SetChoice(i, k))
      return
    }
  }
  abort("motion: input '\{name}' has no case '\{case_}'")
}

///|
pub fn Controller::fire(self : Controller, name : String) -> Unit {
  self.send(Fire(self.input_index(name)))
}

///|
/// Current value of a bool input.
pub fn Controller::bool_value(self : Controller, name : String) -> Bool {
  self.player.input(self.input_index(name), self.clock) != 0.0
}

///|
/// Current value of a number input (after smoothing).
pub fn Controller::number_value(self : Controller, name : String) -> Double {
  self.player.smoothed(self.input_index(name), self.clock)
}

///|
/// Binds a bool input to app state: sets it when it differs.
pub fn Controller::bind_bool(
  self : Controller,
  name : String,
  v : Bool,
) -> Unit {
  if self.bool_value(name) != v {
    self.set_bool(name, v)
  }
}

///|
pub fn Controller::bind_number(
  self : Controller,
  name : String,
  v : Double,
) -> Unit {
  let i = self.input_index(name)
  if self.player.input(i, self.clock) != v {
    self.set_number(name, v)
  }
}

///|
pub fn Controller::bind_choice(
  self : Controller,
  name : String,
  case_ : String,
) -> Unit {
  let i = self.input_index(name)
  if self.player.input_text(i, self.clock) != case_ {
    self.set_choice(name, case_)
  }
}

///|
/// Binds a counter in app state to a trigger: each increase fires it once.
/// The first value seen is the baseline.
pub fn Controller::bind_fire(
  self : Controller,
  name : String,
  count : Double,
) -> Unit {
  match self.counters.get("fire:\{name}") {
    Some(last) => if count > last { self.fire(name) }
    None => ()
  }
  self.counters["fire:\{name}"] = count
}

///|
/// Binds a counter in app state to `restart`: each increase restarts the
/// timeline. The first value seen is the baseline.
pub fn Controller::bind_restart(self : Controller, count : Double) -> Unit {
  match self.counters.get("restart") {
    Some(last) => if count > last { self.restart() }
    None => ()
  }
  self.counters["restart"] = count
}

///|
/// Called when a layer of the state machine enters another state:
/// `(layer, from, to)`.
pub fn Controller::on_state_change(
  self : Controller,
  f : (String, String, String) -> Unit,
) -> Unit {
  if self.state_callbacks.is_empty() && !self.effective.layers.is_empty() {
    self.states = self.player.states(self.clock)
  }
  self.state_callbacks.push(f)
}

///|
/// Called when a timeline that ends (once, or authored without forever loops)
/// reaches its end, and at the jump under Reduce Motion.
pub fn Controller::on_complete(self : Controller, f : () -> Unit) -> Unit {
  self.complete_callbacks.push(f)
}
