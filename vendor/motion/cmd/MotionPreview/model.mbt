///|
/// What the sidebar shows for one scene input.
priv enum Control {
  Check(input~ : Int32, name~ : String, init~ : Bool)
  Slider(
    input~ : Int32,
    name~ : String,
    min~ : Double,
    max~ : Double,
    init~ : Double,
  )
  Button(input~ : Int32, name~ : String)
  Segments(
    input~ : Int32,
    name~ : String,
    cases~ : Array[String],
    init~ : Int32,
  )
}

///|
fn controls(scene : @MotionCore.Scene) -> Array[Control] {
  scene.inputs.mapi((i, input) => {
    let name = input.name
    match input.kind {
      BoolIn(init) => Check(input=i, name~, init~)
      NumberIn(min~, max~, init~, ..) =>
        Slider(input=i, name~, min~, max~, init~)
      TriggerIn => Button(input=i, name~)
      ChoiceIn(cases, init) => Segments(input=i, name~, cases~, init~)
    }
  })
}

///|
fn Control::name(self : Control) -> String {
  match self {
    Check(name~, ..)
    | Slider(name~, ..)
    | Button(name~, ..)
    | Segments(name~, ..) => name
  }
}

///|
/// The action a widget change means; `value` is the checkbox state (0/1),
/// the slider value or the selected segment.
fn Control::action(self : Control, value : Double) -> @MotionCore.Action {
  match self {
    Check(input~, ..) => SetBool(input, value != 0.0)
    Slider(input~, min~, max~, ..) =>
      SetNumber(input, @MotionCore.clamp(value, min, max))
    Button(input~, ..) => Fire(input)
    Segments(input~, cases~, ..) =>
      SetChoice(
        input,
        @MotionCore.clamp(value.round(), 0.0, (cases.length() - 1).to_double()).to_int(),
      )
  }
}

///|
/// Parses a `--set name=value` or saved value for the input called `name`:
/// booleans take true/false/1/0, numbers a decimal, choices a case name or
/// index, triggers anything.
fn parse_action(
  scene : @MotionCore.Scene,
  name : String,
  text : String,
) -> @MotionCore.Action? {
  for i, input in scene.inputs {
    if input.name != name {
      continue
    }
    return match input.kind {
      BoolIn(_) =>
        match text {
          "true" | "1" | "on" => Some(SetBool(i, true))
          "false" | "0" | "off" => Some(SetBool(i, false))
          _ => None
        }
      NumberIn(min~, max~, ..) =>
        match parse_num(text) {
          Some(v) => Some(SetNumber(i, @MotionCore.clamp(v, min, max)))
          None => None
        }
      TriggerIn => Some(Fire(i))
      ChoiceIn(cases, _) =>
        match cases.search(text) {
          Some(c) => Some(SetChoice(i, c))
          None =>
            match parse_num(text) {
              Some(c) if c >= 0.0 && c < cases.length().to_double() =>
                Some(SetChoice(i, c.to_int()))
              _ => None
            }
        }
    }
  }
  None
}

///|
/// Transport state: scene time, play/pause, speed, and the length of the
/// timeline the scrubber covers.
priv struct Clock {
  mut t : Double
  mut playing : Bool
  mut speed : Double
  length : Double
}

///|
fn Clock::new(length : Double) -> Clock {
  {
    t: 0.0,
    playing: true,
    speed: 1.0,
    length: if length > 0.0 {
      length
    } else {
      1.0
    },
  }
}

///|
/// Moves time by `dt` real seconds when playing; true when it wrapped past
/// the end back to the start.
fn Clock::advance(self : Clock, dt : Double) -> Bool {
  if !self.playing {
    return false
  }
  self.t += dt * self.speed
  if self.t >= self.length {
    self.t = self.length
    return true
  }
  false
}

///|
fn Clock::seek(self : Clock, t : Double) -> Unit {
  self.t = @MotionCore.clamp(t, 0.0, self.length)
}

///|
let speeds : Array[Double] = [0.25, 0.5, 1.0]

///|
fn speed_index(speed : Double) -> Int32 {
  let mut best = 0
  for i, s in speeds {
    if (s - speed).abs() < (speeds[best] - speed).abs() {
      best = i
    }
  }
  best
}

///|
/// One example being previewed: its player, the input and pointer events
/// applied so far (in time order) and the transport clock.
priv struct Session {
  example : Item
  clock : Clock
  events : Array[@MotionCore.Event]
  mut player : @MotionCore.Player
}

///|

///|
/// Script + interactive events in time order for the Player (monotonic).
fn timeline_events(
  example : Item,
  events : Array[@MotionCore.Event],
) -> Array[@MotionCore.Event] {
  let out : Array[@MotionCore.Event] = []
  for e in example.script {
    out.push(e)
  }
  for e in events {
    // Insert by time so Player::send stays monotonic.
    let mut i = 0
    while i < out.length() && out[i].at <= e.at {
      i += 1
    }
    out.insert(i, e)
  }
  out
}

///|
fn Session::rebuild_player(self : Session) -> Unit {
  self.player = @MotionCore.Player::new(self.example.scene)
  for e in timeline_events(self.example, self.events) {
    self.player.send(e)
  }
}

///|
fn Session::new(example : Item) -> Session {
  let session = {
    example,
    clock: Clock::new(example.cycle),
    events: [],
    player: @MotionCore.Player::new(example.scene),
  }
  // Demo script drives sampler/Web; interactive history stays in `events`.
  session.rebuild_player()
  session
}

///|
/// Applies `event`. One earlier than a recorded event drops everything
/// after it, as editing the past would.
fn Session::send(self : Session, event : @MotionCore.Event) -> Unit {
  if self.events.last() is Some(last) && event.at < last.at {
    let kept = self.events.filter(e => e.at <= event.at)
    self.events.clear()
    self.events.push_iter(kept.iter())
  }
  self.events.push(event)
  self.rebuild_player()
}

///|
fn Session::act(self : Session, action : @MotionCore.Action) -> Unit {
  self.send({ at: self.clock.t, kind: Act(action), })
}

///|
fn Session::frame(self : Session) -> @MotionCore.Frame {
  self.player.frame(self.clock.t)
}

///|
/// The input values at the current time as `(name, text)`; triggers are
/// momentary and left out.
fn Session::values(self : Session) -> Array[(String, String)] {
  let t = self.clock.t
  let out = []
  for i, input in self.example.scene.inputs {
    let v = self.player.input(i, t)
    match input.kind {
      BoolIn(_) =>
        out.push((input.name, if v != 0.0 { "true" } else { "false" }))
      NumberIn(..) => out.push((input.name, v.to_string()))
      ChoiceIn(cases, _) => out.push((input.name, cases[v.to_int()]))
      TriggerIn => ()
    }
  }
  out
}

///|
/// Starts over at time 0, keeping the current input values.
fn Session::restart(self : Session) -> Unit {
  self.restore(self.values())
  self.clock.t = 0.0
}

///|
/// Replaces the interactive history with the given input values set at time 0.
/// Demo script is always re-applied underneath.
fn Session::restore(self : Session, values : Array[(String, String)]) -> Unit {
  self.events.clear()
  for v in values {
    if parse_action(self.example.scene, v.0, v.1) is Some(a) {
      self.events.push({ at: 0.0, kind: Act(a), })
    }
  }
  self.rebuild_player()
}

///|
/// What survives a rebuild of the preview.
priv struct Saved {
  example : String
  time : Double
  speed : Double
  playing : Bool
  inputs : Array[(String, String)]
  window : (Double, Double)?
}

///|
fn Saved::encode(self : Saved) -> String {
  let lines = [
    "example=\{self.example}",
    "time=\{self.time}",
    "speed=\{self.speed}",
    "playing=\{self.playing}",
  ]
  if self.window is Some((x, y)) {
    lines.push("window=\{x},\{y}")
  }
  for kv in self.inputs {
    lines.push("set.\{kv.0}=\{kv.1}")
  }
  lines.join("\n") + "\n"
}

///|
fn parse_num(text : String) -> Double? {
  Some(@string.parse_double(text)) catch {
    _ => None
  }
}

///|
fn num(text : String, fallback : Double) -> Double {
  parse_num(text).unwrap_or(fallback)
}

///|
fn Saved::decode(text : String) -> Saved {
  let mut example = ""
  let mut time = 0.0
  let mut speed = 1.0
  let mut playing = true
  let mut window = None
  let inputs = []
  for line in text.split("\n") {
    guard line.find("=") is Some(eq) else { continue }
    let key = line[:eq].to_owned()
    let value = line[eq + 1:].to_owned()
    if key == "example" {
      example = value
    } else if key == "time" {
      time = num(value, 0.0)
    } else if key == "speed" {
      speed = num(value, 1.0)
    } else if key == "playing" {
      playing = value != "false"
    } else if key == "window" {
      if value.find(",") is Some(c) {
        window = Some(
          (num(value[:c].to_owned(), 0.0), num(value[c + 1:].to_owned(), 0.0)),
        )
      }
    } else if key.has_prefix("set.") {
      inputs.push((key[4:].to_owned(), value))
    }
  }
  { example, time, speed, playing, inputs, window, }
}
