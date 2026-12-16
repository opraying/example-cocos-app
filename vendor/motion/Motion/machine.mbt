///|
pub struct BoolInput {
  id : Int32
}

///|
pub struct NumberInput {
  id : Int32
}

///|
pub struct TriggerInput {
  id : Int32
}

///|
pub struct ChoiceInput {
  id : Int32
  cases : Array[String]
}

///|
pub fn BoolInput::is_true(self : BoolInput) -> Cond {
  IsTrue(self.id)
}

///|
pub fn BoolInput::is_false(self : BoolInput) -> Cond {
  IsFalse(self.id)
}

///|
pub fn BoolInput::set(self : BoolInput, value : Bool) -> Action {
  SetBool(self.id, value)
}

///|
pub fn BoolInput::toggle(self : BoolInput) -> Action {
  Toggle(self.id)
}

///|
pub fn NumberInput::above(self : NumberInput, x : Double) -> Cond {
  Above(self.id, x)
}

///|
pub fn NumberInput::below(self : NumberInput, x : Double) -> Cond {
  Below(self.id, x)
}

///|
pub fn NumberInput::set(self : NumberInput, x : Double) -> Action {
  SetNumber(self.id, x)
}

///|
pub fn TriggerInput::fired(self : TriggerInput) -> Cond {
  Fired(self.id)
}

///|
pub fn TriggerInput::fire(self : TriggerInput) -> Action {
  Fire(self.id)
}

///|
fn ChoiceInput::case_index(self : ChoiceInput, name : String) -> Int32 {
  match self.cases.search(name) {
    Some(i) => i
    None => abort("unknown case \{name}")
  }
}

///|
pub fn ChoiceInput::equals(self : ChoiceInput, name : String) -> Cond {
  Is(self.id, self.case_index(name))
}

///|
pub fn ChoiceInput::is_not(self : ChoiceInput, name : String) -> Cond {
  IsNot(self.id, self.case_index(name))
}

///|
pub fn ChoiceInput::set(self : ChoiceInput, name : String) -> Action {
  SetChoice(self.id, self.case_index(name))
}

///|
fn Builder::input(
  self : Builder,
  name : String,
  kind : @MotionCore.InputKind,
) -> Int32 {
  if self.inputs.iter().any(i => i.name == name) {
    abort("duplicate input \{name}")
  }
  self.inputs.push({ name, kind, })
  self.inputs.length() - 1
}

///|
pub fn Builder::bool(
  self : Builder,
  name : String,
  init~ : Bool = false,
) -> BoolInput {
  { id: self.input(name, BoolIn(init)), }
}

///|
/// A number in `[min, max]`. With `smooth`, everything it drives follows
/// changes through that ease (a spring keeps its overshoot).
pub fn Builder::number(
  self : Builder,
  name : String,
  min~ : Double = 0.0,
  max~ : Double = 1.0,
  init~ : Double = 0.0,
  smooth? : Ease,
  smooth_dur~ : Double = 0.3,
) -> NumberInput {
  let smooth = match smooth {
    Some(ease) => Some(@MotionCore.Blend::{ duration: smooth_dur, ease, })
    None => None
  }
  { id: self.input(name, NumberIn(min~, max~, init~, smooth~)), }
}

///|
pub fn Builder::trigger(self : Builder, name : String) -> TriggerInput {
  { id: self.input(name, TriggerIn), }
}

///|
pub fn Builder::choice(
  self : Builder,
  name : String,
  cases : Array[String],
  init? : String,
) -> ChoiceInput {
  let start = match init {
    Some(c) =>
      match cases.search(c) {
        Some(i) => i
        None => abort("unknown case \{c}")
      }
    None => 0
  }
  { id: self.input(name, ChoiceIn(cases, start)), cases, }
}

///|
/// A state machine layer. Layers run in parallel; later layers win.
pub struct Layer {
  priv builder : Builder
  index : Int32
}

///|
/// A state of one layer.
pub struct State {
  layer : Int32
  index : Int32
}

///|
pub fn Builder::layer(self : Builder, name : String) -> Layer {
  self.layers.push({ name, states: [], initial: 0, transitions: [], })
  { builder: self, index: self.layers.length() - 1, }
}

///|
fn Layer::draft(self : Layer) -> LayerDraft {
  self.builder.layers[self.index]
}

///|
/// A state that sets `set` and plays `play` while active. The first state
/// is the initial one unless `initial` is used.
pub fn Layer::state(
  self : Layer,
  name : String,
  set~ : Array[Target] = [],
  play? : Clip,
) -> State {
  let targets = []
  for t in set {
    targets.append(t.targets)
  }
  self.draft().states.push((name, targets, play))
  { layer: self.index, index: self.draft().states.length() - 1, }
}

///|
pub fn Layer::initial(self : Layer, state : State) -> Unit {
  self.own(state)
  self.draft().initial = state.index
}

///|
fn Layer::own(self : Layer, state : State) -> Unit {
  if state.layer != self.index {
    abort(
      "state \{state.index} belongs to layer \{state.layer}, not \{self.index}",
    )
  }
}

///|
/// Goes `from` -> `to` when every condition holds (and `from` has been
/// active `after` seconds), blending over `dur` with `ease` (a spring
/// ease blends by physics and ignores `dur`).
pub fn Layer::transition(
  self : Layer,
  from : State,
  to : State,
  when~ : Array[Cond] = [],
  after? : Double,
  dur~ : Double = 0.3,
  ease~ : Ease = InOut,
) -> Unit {
  self.own(from)
  self.own(to)
  self.draft().transitions.push({
    from: Some(from.index),
    to: to.index,
    when,
    after,
    blend: { duration: dur, ease, },
  })
}

///|
/// Like `transition`, from any state.
pub fn Layer::from_any(
  self : Layer,
  to : State,
  when~ : Array[Cond] = [],
  after? : Double,
  dur~ : Double = 0.3,
  ease~ : Ease = InOut,
) -> Unit {
  self.own(to)
  self.draft().transitions.push({
    from: None,
    to: to.index,
    when,
    after,
    blend: { duration: dur, ease, },
  })
}

///|
/// Runs `actions` when the pointer does `on` over `node`'s shape.
pub fn Builder::listen(
  self : Builder,
  node : Node,
  on : Gesture,
  actions : Array[Action],
) -> Unit {
  self.listeners.push({ node: node.id, on, actions, })
}

///|
/// Plays `clip` once each time `trigger` fires.
pub fn Builder::on_fire(
  self : Builder,
  trigger : TriggerInput,
  clip : Clip,
) -> Unit {
  self.shots.push((trigger.id, clip))
}

///|
/// Sets `prop` from `input`: `low` at its minimum, `high` at its maximum.
pub fn[T] Builder::drive(
  self : Builder,
  input : NumberInput,
  prop : Prop[T],
  low : T,
  high : T,
  ease~ : Ease = Linear,
) -> Unit {
  for p in prop.props {
    self.drives.push(
      (input.id, Set(prop.node, p, (prop.lift)(low), (prop.lift)(high), ease)),
    )
  }
}

///|
/// Scrubs `clip` with `input`: its minimum is the start, its maximum the end.
pub fn Builder::scrub(self : Builder, input : NumberInput, clip : Clip) -> Unit {
  self.drives.push((input.id, Scrub(clip)))
}

///|
/// Shows `input` (smoothed) as the text of `node`.
pub fn Builder::label(
  self : Builder,
  node : Node,
  input : NumberInput,
  format : (Double) -> String,
) -> Unit {
  self.drives.push((input.id, Label(node.id, format)))
}

///|
fn compile_or_abort(clip : Clip, what : String) -> @MotionCore.Timeline {
  @MotionCore.compile(clip) catch {
    e => abort("\{what}: \{e}")
  }
}

///|
fn check_morphs(clip : Clip) -> Unit {
  match clip {
    Tween(prop=Shape, from~, to~, ..) =>
      if from is Some(f) && !f.path().same_structure(to.path()) {
        abort(
          "path morph between different structures; use Path::compatible first",
        )
      }
    Tween(..) | Wait(_) => ()
    Seq(cs) | Par(cs) | Stagger(cs, _) =>
      for c in cs {
        check_morphs(c)
      }
    Loop(c, _, _) | Delay(_, c) | Freeze(_, c) => check_morphs(c)
    Series(parts) =>
      for p in parts {
        check_morphs(p.clip)
      }
  }
}

///|
/// Validates and freezes the scene.
pub fn Builder::build(self : Builder) -> Scene {
  let main = Clip::Par(self.main)
  check_morphs(main)
  let layers = self.layers.map(l => @MotionCore.Layer::{
    name: l.name,
    states: l.states.map(s => {
      let (name, set, play) = s
      @MotionCore.State::{
        name,
        set,
        play: match play {
          Some(c) => {
            check_morphs(c)
            Some(compile_or_abort(c, "state \{name}"))
          }
          None => None
        },
      }
    }),
    initial: l.initial,
    transitions: l.transitions,
  })
  for l in layers {
    if l.states.is_empty() {
      abort("layer \{l.name} has no states")
    }
  }
  {
    size: self.size,
    background: self.background,
    nodes: self.nodes,
    autoplay: compile_or_abort(main, "autoplay"),
    inputs: self.inputs,
    layers,
    drives: self.drives.map(d => {
      let (input, draft) = d
      let target : @MotionCore.DriveTarget = match draft {
        Set(n, p, a, b, e) => SetProp(n, p, a, b, e)
        Scrub(c) => Scrub(compile_or_abort(c, "scrub"))
        Label(n, f) => Label(n, f)
      }
      @MotionCore.Drive::{ input, target, }
    }),
    listeners: self.listeners,
    oneshots: self.shots.map(s => @MotionCore.OneShot::{
      trigger: s.0,
      timeline: compile_or_abort(s.1, "one-shot"),
    }),
  }
}

///|
/// A spring ease by feel: `duration` is the perceived period, `bounce`
/// 0 (no overshoot) to ~0.5 (playful).
pub fn spring(duration~ : Double = 0.5, bounce~ : Double = 0.0) -> Ease {
  Spring(@MotionCore.Spring::with_bounce(duration~, bounce~))
}

///|
/// A spring ease by physics.
pub fn spring_physics(
  stiffness~ : Double = 300.0,
  damping~ : Double = 24.0,
  mass~ : Double = 1.0,
) -> Ease {
  Spring(@MotionCore.Spring::new(stiffness~, damping~, mass~))
}

///|
pub fn hex(rgb : Int32, alpha~ : Double = 1.0) -> Color {
  @MotionCore.Color::hex(rgb, alpha~)
}

///|
pub fn solid(rgb : Int32, alpha~ : Double = 1.0) -> Paint {
  Solid(hex(rgb, alpha~))
}

///|
/// A linear gradient across the node's box (unit points).
pub fn linear(
  stops : Array[(Double, Color)],
  start~ : (Double, Double) = (0.5, 0.0),
  end~ : (Double, Double) = (0.5, 1.0),
) -> Paint {
  Linear(start~, end~, stops=stops.map(s => { at: s.0, color: s.1, }))
}

///|
/// A radial gradient from `center` to an edge `radius` away (unit box).
pub fn radial(
  stops : Array[(Double, Color)],
  center~ : (Double, Double) = (0.5, 0.5),
  radius~ : (Double, Double) = (0.5, 0.5),
) -> Paint {
  Radial(center~, radius~, stops=stops.map(s => { at: s.0, color: s.1, }))
}

///|
/// An action at a time, for scripted traces.
pub fn at(t : Double, action : Action) -> Event {
  { at: t, kind: Act(action), }
}

///|
/// A press and release at (`x`, `y`), `hold` seconds apart.
pub fn click(
  t : Double,
  x : Double,
  y : Double,
  hold~ : Double = 0.08,
) -> Array[Event] {
  [
    { at: t, kind: Pointer(Press, x, y), },
    { at: t + hold, kind: Pointer(Release, x, y), },
  ]
}

///|
pub fn press(t : Double, x : Double, y : Double) -> Event {
  { at: t, kind: Pointer(Press, x, y), }
}

///|
pub fn release(t : Double, x : Double, y : Double) -> Event {
  { at: t, kind: Pointer(Release, x, y), }
}

///|
pub fn hover(t : Double, x : Double, y : Double) -> Event {
  { at: t, kind: Pointer(Move, x, y), }
}
