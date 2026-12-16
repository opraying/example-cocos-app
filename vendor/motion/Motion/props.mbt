///|
/// A typed, animatable property of one node. Some handles write several
/// core properties at once (`scale` writes both axes).
pub struct Prop[T] {
  node : Int32
  props : Array[@MotionCore.Prop]
  lift : (T) -> Value
}

///|
/// Property assignments for a state.
pub struct Target {
  targets : Array[@MotionCore.Target]
}

///|
fn default_duration(ease : Ease) -> Double {
  match ease {
    Spring(s) => s.settling()
    _ => 0.3
  }
}

///|
/// Tweens to `value` (from the current value unless `from` is given).
/// Springs last until settled unless `dur` is given.
pub fn[T] Prop::to(
  self : Prop[T],
  value : T,
  dur? : Double,
  ease~ : Ease = Out,
  from? : T,
  delay~ : Double = 0.0,
) -> Clip {
  let duration = match dur {
    Some(d) => d
    None => default_duration(ease)
  }
  let to = (self.lift)(value)
  let from = match from {
    Some(f) => Some((self.lift)(f))
    None => None
  }
  let tweens = self.props.map(prop => {
    Clip::Tween(node=self.node, prop~, from~, to~, duration~, ease~)
  })
  let clip = if tweens.length() == 1 { tweens[0] } else { Par(tweens) }
  if delay > 0.0 {
    clip.delay(delay)
  } else {
    clip
  }
}

///|
/// Jumps to `value` (a zero-length tween).
pub fn[T] Prop::jump(self : Prop[T], value : T, delay~ : Double = 0.0) -> Clip {
  self.to(value, dur=0.0, ease=Linear, delay~)
}

///|
/// The property's value while a state is active.
pub fn[T] Prop::set(self : Prop[T], value : T) -> Target {
  let v = (self.lift)(value)
  { targets: self.props.map(prop => { node: self.node, prop, value: v, }), }
}

///|
fn[T] prop(node : Int32, p : @MotionCore.Prop, lift : (T) -> Value) -> Prop[T] {
  { node, props: [p], lift, }
}

///|
fn vec(p : (Double, Double)) -> Value {
  Vec(p.0, p.1)
}

///|
/// A node handle. Its fields are the node's typed properties.
pub struct Node {
  id : Int32
  position : Prop[(Double, Double)]
  anchor : Prop[(Double, Double)]
  rotation : Prop[Double]
  scale : Prop[Double]
  scale_x : Prop[Double]
  scale_y : Prop[Double]
  opacity : Prop[Double]
  visible : Prop[Bool]
  size : Prop[(Double, Double)]
  radius : Prop[Double]
  fill : Prop[Paint]
  color : Prop[Color]
  stroke : Prop[Color]
  stroke_width : Prop[Double]
  dashes : Prop[Array[Double]]
  dash_phase : Prop[Double]
  trim_start : Prop[Double]
  trim_end : Prop[Double]
  shadow_color : Prop[Color]
  shadow_opacity : Prop[Double]
  shadow_radius : Prop[Double]
  shadow_offset : Prop[(Double, Double)]
  content : Prop[String]
  shape : Prop[Path]
}

///|
fn Node::new(id : Int32) -> Node {
  let num = (x : Double) => Value::Num(x)
  {
    id,
    position: prop(id, Position, vec),
    anchor: prop(id, Anchor, vec),
    rotation: prop(id, Rotation, num),
    scale: { node: id, props: [ScaleX, ScaleY], lift: num, },
    scale_x: prop(id, ScaleX, num),
    scale_y: prop(id, ScaleY, num),
    opacity: prop(id, Opacity, num),
    visible: prop(id, Visible, b => Flag(b)),
    size: prop(id, Size, vec),
    radius: prop(id, CornerRadius, num),
    fill: prop(id, Fill, p => Paint(p)),
    color: prop(id, Fill, c => Paint(Solid(c))),
    stroke: prop(id, Stroke, c => Color(c)),
    stroke_width: prop(id, StrokeWidth, num),
    dashes: prop(id, Dashes, d => Dashes(d)),
    dash_phase: prop(id, DashPhase, num),
    trim_start: prop(id, TrimStart, num),
    trim_end: prop(id, TrimEnd, num),
    shadow_color: prop(id, ShadowColor, c => Color(c)),
    shadow_opacity: prop(id, ShadowOpacity, num),
    shadow_radius: prop(id, ShadowRadius, num),
    shadow_offset: prop(id, ShadowOffset, vec),
    content: prop(id, Content, s => Text(s)),
    shape: prop(id, Shape, p => Path(p)),
  }
}
