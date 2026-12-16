///|
#derive(Eq, Hash, Debug, Compare)
pub(all) enum Prop {
  Position
  Anchor
  Rotation
  ScaleX
  ScaleY
  Opacity
  Visible
  Size
  CornerRadius
  Fill
  Stroke
  StrokeWidth
  Dashes
  DashPhase
  TrimStart
  TrimEnd
  ShadowColor
  ShadowOpacity
  ShadowRadius
  ShadowOffset
  Content
  Shape
  Uniform(Int32)
}

///|
/// The fixed properties of every node; shader uniforms (`Uniform(k)`) come
/// on top, one per uniform the node's shader declares.
pub let props : ReadOnlyArray[Prop] = [
  Position,
  Anchor,
  Rotation,
  ScaleX,
  ScaleY,
  Opacity,
  Visible,
  Size,
  CornerRadius,
  Fill,
  Stroke,
  StrokeWidth,
  Dashes,
  DashPhase,
  TrimStart,
  TrimEnd,
  ShadowColor,
  ShadowOpacity,
  ShadowRadius,
  ShadowOffset,
  Content,
  Shape,
]

///|
pub fn Prop::index(self : Prop) -> Int32 {
  match self {
    Position => 0
    Anchor => 1
    Rotation => 2
    ScaleX => 3
    ScaleY => 4
    Opacity => 5
    Visible => 6
    Size => 7
    CornerRadius => 8
    Fill => 9
    Stroke => 10
    StrokeWidth => 11
    Dashes => 12
    DashPhase => 13
    TrimStart => 14
    TrimEnd => 15
    ShadowColor => 16
    ShadowOpacity => 17
    ShadowRadius => 18
    ShadowOffset => 19
    Content => 20
    Shape => 21
    Uniform(k) => 32 + k
  }
}

///|
/// Inverse of `Prop::index`.
pub fn Prop::of_index(i : Int32) -> Prop {
  if i >= 32 {
    Uniform(i - 32)
  } else {
    props[i]
  }
}

///|
pub fn Prop::name(self : Prop) -> String {
  match self {
    Position => "position"
    Anchor => "anchor"
    Rotation => "rotation"
    ScaleX => "scale_x"
    ScaleY => "scale_y"
    Opacity => "opacity"
    Visible => "visible"
    Size => "size"
    CornerRadius => "radius"
    Fill => "fill"
    Stroke => "stroke"
    StrokeWidth => "stroke_width"
    Dashes => "dashes"
    DashPhase => "dash_phase"
    TrimStart => "trim_start"
    TrimEnd => "trim_end"
    ShadowColor => "shadow_color"
    ShadowOpacity => "shadow_opacity"
    ShadowRadius => "shadow_radius"
    ShadowOffset => "shadow_offset"
    Content => "content"
    Shape => "shape"
    Uniform(k) => "uniform\{k}"
  }
}

///|
/// Discrete properties switch instead of interpolating.
pub fn Prop::is_discrete(self : Prop) -> Bool {
  self is (Visible | Content)
}

///|
pub fn Prop::default_value(self : Prop) -> Value {
  match self {
    Position => Vec(0.0, 0.0)
    Anchor => Vec(0.5, 0.5)
    Rotation => Num(0.0)
    ScaleX | ScaleY | Opacity | TrimEnd => Num(1.0)
    Visible => Flag(true)
    Size => Vec(0.0, 0.0)
    CornerRadius | StrokeWidth | DashPhase | TrimStart => Num(0.0)
    ShadowOpacity | ShadowRadius => Num(0.0)
    Fill => Paint(Solid(clear))
    Stroke => Color(clear)
    Dashes => Dashes([])
    ShadowColor => Color(black)
    ShadowOffset => Vec(0.0, 0.0)
    Content => Text("")
    Shape => Path(Path::new())
    Uniform(_) => Num(0.0)
  }
}

///|
/// Slot of a node's property, used as a map key.
#inline
pub fn slot(node : Int32, prop : Prop) -> Int32 {
  node * 64 + prop.index()
}

///|
#derive(Eq, Debug)
pub(all) enum Align {
  Left
  Center
  Right
}

///|
#derive(Eq, Debug)
pub(all) struct TextStyle {
  font : String
  size : Double
  weight : Double
  align : Align
}

///|
/// Instance `i` is transformed by (offset, rotation, scale) applied `i`
/// times about the replicator's anchor, runs `i * delay` seconds late and
/// is tinted by `color + i * color_step`.
#derive(Eq, Debug)
pub(all) struct Replicator {
  count : Int32
  offset : (Double, Double)
  rotation : Double
  scale : (Double, Double)
  delay : Double
  color : Color
  color_step : (Double, Double, Double, Double)
}

///|
#derive(Eq, Debug)
pub(all) enum Kind {
  Group
  Rect
  Ellipse
  Path
  Text(TextStyle)
  Image(String)
  Replicator(Replicator)
  Shader(Shader)
}

///|
pub fn Kind::name(self : Kind) -> String {
  match self {
    Group => "group"
    Rect => "rect"
    Ellipse => "ellipse"
    Path => "path"
    Text(_) => "text"
    Image(_) => "image"
    Replicator(_) => "replicator"
    Shader(_) => "shader"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum Cap {
  Butt
  Round
  Square
}

///|
#derive(Eq, Debug)
pub(all) enum Join {
  Miter
  Round
  Bevel
}

///|
/// A node. `base` holds authored values; missing properties take
/// `Prop::default_value`.
#derive(Debug)
pub(all) struct Node {
  name : String
  kind : Kind
  children : Array[Int32]
  base : Map[Prop, Value]
  mut parent : Int32?
  mut cap : Cap
  mut join : Join
  mut z : Int32
  mut mask : Int32?
  mut clip : Bool
  /// A text node whose box follows its measured content.
  mut auto_size : Bool
}

///|
pub fn Node::new(name : String, kind : Kind) -> Node {
  {
    name,
    kind,
    children: [],
    base: Map([]),
    parent: None,
    cap: Butt,
    join: Miter,
    z: 0,
    mask: None,
    clip: false,
    auto_size: false,
  }
}

///|
pub fn Node::base_value(self : Node, prop : Prop) -> Value {
  match self.base.get(prop) {
    Some(v) => v
    None => prop.default_value()
  }
}

///|
/// How a value moves to a new target: a tween of `duration` seconds, or a
/// spring (`ease` is `Spring`; the duration is ignored).
#derive(Eq, Debug)
pub(all) struct Blend {
  duration : Double
  ease : Ease
}

///|
pub let cut : Blend = { duration: 0.0, ease: Linear, }

///|
#derive(Eq, Debug)
pub(all) enum InputKind {
  BoolIn(Bool)
  NumberIn(min~ : Double, max~ : Double, init~ : Double, smooth~ : Blend?)
  TriggerIn
  ChoiceIn(Array[String], Int32)
}

///|
#derive(Eq, Debug)
pub(all) struct Input {
  name : String
  kind : InputKind
}

///|
#derive(Eq, Debug)
pub(all) enum Cond {
  IsTrue(Int32)
  IsFalse(Int32)
  Above(Int32, Double)
  Below(Int32, Double)
  Fired(Int32)
  Is(Int32, Int32)
  IsNot(Int32, Int32)
}

///|
#derive(Eq, Debug)
pub(all) struct Transition {
  from : Int32?
  to : Int32
  when : Array[Cond]
  after : Double?
  blend : Blend
}

///|
#derive(Eq, Debug)
pub(all) struct Target {
  node : Int32
  prop : Prop
  value : Value
}

///|
#derive(Debug)
pub(all) struct State {
  name : String
  set : Array[Target]
  play : Timeline?
}

///|
#derive(Debug)
pub(all) struct Layer {
  name : String
  states : Array[State]
  initial : Int32
  transitions : Array[Transition]
}

///|
pub(all) enum DriveTarget {
  SetProp(Int32, Prop, Value, Value, Ease)
  Scrub(Timeline)
  Label(Int32, (Double) -> String)
}

///|
pub(all) struct Drive {
  input : Int32
  target : DriveTarget
}

///|
#derive(Eq, Debug)
pub(all) enum Gesture {
  Enter
  Leave
  Down
  Up
  Click
}

///|
#derive(Eq, Debug)
pub(all) enum Action {
  SetBool(Int32, Bool)
  Toggle(Int32)
  SetNumber(Int32, Double)
  Fire(Int32)
  SetChoice(Int32, Int32)
}

///|
#derive(Eq, Debug)
pub(all) struct Listener {
  node : Int32
  on : Gesture
  actions : Array[Action]
}

///|
#derive(Debug)
pub(all) struct OneShot {
  trigger : Int32
  timeline : Timeline
}

///|
#derive(Eq, Debug)
pub(all) enum PointerKind {
  Move
  Press
  Release
}

///|
#derive(Eq, Debug)
pub(all) enum EventKind {
  Act(Action)
  Pointer(PointerKind, Double, Double)
}

///|
/// Something that happens at scene time `at`. Pointer coordinates are in
/// scene space.
#derive(Eq, Debug)
pub(all) struct Event {
  at : Double
  kind : EventKind
}

///|
pub(all) struct Scene {
  size : (Double, Double)
  background : Color
  nodes : Array[Node]
  autoplay : Timeline
  inputs : Array[Input]
  layers : Array[Layer]
  drives : Array[Drive]
  listeners : Array[Listener]
  oneshots : Array[OneShot]
}

///|
/// Node ids in drawing order of the subtree at `id` (z-sorted siblings).
pub fn Scene::sorted_children(self : Scene, id : Int32) -> Array[Int32] {
  let kids = self.nodes[id].children.copy()
  stable_sort(kids, c => self.nodes[c].z.to_double())
  kids
}

///|
/// Every (node, prop) slot something other than the autoplay timeline can
/// write: state targets and timelines, drives, one-shots.
pub fn Scene::dynamic_slots(self : Scene) -> @set.Set[Int32] {
  let out = @set.Set([])
  let timeline = (t : Timeline) => {
    for track in t.tracks {
      out.add(slot(track.node, track.prop))
    }
  }
  for layer in self.layers {
    for state in layer.states {
      for target in state.set {
        out.add(slot(target.node, target.prop))
      }
      if state.play is Some(t) {
        timeline(t)
      }
    }
  }
  for drive in self.drives {
    match drive.target {
      SetProp(node, prop, _, _, _) => out.add(slot(node, prop))
      Scrub(t) => timeline(t)
      Label(node, _) => out.add(slot(node, Content))
    }
  }
  for shot in self.oneshots {
    timeline(shot.timeline)
  }
  out
}
