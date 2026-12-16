///|
priv struct LayerDraft {
  name : String
  states : Array[(String, Array[@MotionCore.Target], Clip?)]
  mut initial : Int32
  transitions : Array[@MotionCore.Transition]
}

///|
/// Collects a scene. Create nodes, inputs and layers through it, then call
/// `build`.
pub struct Builder {
  priv size : (Double, Double)
  priv background : Color
  priv measure : &@MotionCore.Measure
  priv nodes : Array[@MotionCore.Node]
  priv main : Array[Clip]
  priv inputs : Array[@MotionCore.Input]
  priv layers : Array[LayerDraft]
  priv drives : Array[(Int32, DriveDraft)]
  priv listeners : Array[@MotionCore.Listener]
  priv shots : Array[(Int32, Clip)]
}

///|
priv enum DriveDraft {
  Set(Int32, @MotionCore.Prop, Value, Value, Ease)
  Scrub(Clip)
  Label(Int32, (Double) -> String)
}

///|
/// Starts a scene of `width` x `height` points (y down).
pub fn scene(
  width~ : Double,
  height~ : Double,
  background~ : Color = @MotionCore.clear,
  measure? : &@MotionCore.Measure,
) -> Builder {
  let root = @MotionCore.Node::new("root", Group)
  root.base[Size] = Vec(width, height)
  root.base[Anchor] = Vec(0.0, 0.0)
  {
    size: (width, height),
    background,
    measure: match measure {
      Some(m) => m
      None => @MotionCore.Estimate::{ }
    },
    nodes: [root],
    main: [],
    inputs: [],
    layers: [],
    drives: [],
    listeners: [],
    shots: [],
  }
}

///|
/// The root group.
pub fn Builder::root(self : Builder) -> Node {
  ignore(self)
  Node::new(0)
}

///|
fn Builder::adopt(self : Builder, parent : Int32, child : Int32) -> Unit {
  let node = self.nodes[child]
  if node.parent is Some(old) {
    let kids = self.nodes[old].children
    match kids.search(child) {
      Some(i) => ignore(kids.remove(i))
      None => ()
    }
  }
  node.parent = Some(parent)
  self.nodes[parent].children.push(child)
}

///|
/// Moves `children` into `parent` (in order, after its current children).
pub fn Builder::add(
  self : Builder,
  parent : Node,
  children : Array[Node],
) -> Unit {
  for c in children {
    self.adopt(parent.id, c.id)
  }
}

///|
/// Masks `target` by the alpha of `mask`, drawn in `target`'s space.
pub fn Builder::mask(self : Builder, target : Node, mask : Node) -> Unit {
  let m = self.nodes[mask.id]
  if m.parent is Some(old) {
    let kids = self.nodes[old].children
    match kids.search(mask.id) {
      Some(i) => ignore(kids.remove(i))
      None => ()
    }
  }
  m.parent = Some(target.id)
  self.nodes[target.id].mask = Some(mask.id)
}

///|
/// A drop shadow.
pub fn shadow(
  color~ : Color = @MotionCore.black,
  opacity~ : Double = 0.3,
  radius~ : Double = 6.0,
  x~ : Double = 0.0,
  y~ : Double = 2.0,
) -> Shadow {
  { color, opacity, radius, offset: (x, y), }
}

///|
fn Builder::create(
  self : Builder,
  kind : @MotionCore.Kind,
  prefix : String,
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  anchor? : (Double, Double),
  size? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  clip? : Bool,
  shadow? : Shadow,
  fill? : Paint,
  stroke? : Color,
  stroke_width? : Double,
  cap? : Cap,
  join? : Join,
  dashes? : Array[Double],
  dash_phase? : Double,
  trim? : (Double, Double),
) -> Node {
  let id = self.nodes.length()
  let name = match name {
    Some(n) => {
      if self.nodes.iter().any(x => x.name == n) {
        abort("duplicate node name \{n}")
      }
      n
    }
    None => "\{prefix}\{id}"
  }
  let node = @MotionCore.Node::new(name, kind)
  self.nodes.push(node)
  self.adopt(
    match parent {
      Some(p) => p.id
      None => 0
    },
    id,
  )
  let b = node.base
  if at is Some(p) {
    b[Position] = vec(p)
  }
  if anchor is Some(p) {
    b[Anchor] = vec(p)
  }
  if size is Some(p) {
    b[Size] = vec(p)
  }
  if rotation is Some(x) {
    b[Rotation] = Num(x)
  }
  if scale is Some(x) {
    b[ScaleX] = Num(x)
    b[ScaleY] = Num(x)
  }
  if opacity is Some(x) {
    b[Opacity] = Num(x)
  }
  if visible is Some(x) {
    b[Visible] = Flag(x)
  }
  if fill is Some(p) {
    b[Fill] = Paint(p)
  }
  if stroke is Some(c) {
    b[Stroke] = Color(c)
    if stroke_width is None {
      b[StrokeWidth] = Num(1.0)
    }
  }
  if stroke_width is Some(x) {
    b[StrokeWidth] = Num(x)
  }
  if dashes is Some(d) {
    b[Dashes] = Dashes(d)
  }
  if dash_phase is Some(x) {
    b[DashPhase] = Num(x)
  }
  if trim is Some((s, e)) {
    b[TrimStart] = Num(s)
    b[TrimEnd] = Num(e)
  }
  if shadow is Some(s) {
    b[ShadowColor] = Color(s.color)
    b[ShadowOpacity] = Num(s.opacity)
    b[ShadowRadius] = Num(s.radius)
    b[ShadowOffset] = vec(s.offset)
  }
  if z is Some(z) {
    node.z = z
  }
  if clip is Some(c) {
    node.clip = c
  }
  if cap is Some(c) {
    node.cap = c
  }
  if join is Some(j) {
    node.join = j
  }
  Node::new(id)
}

///|
/// A rectangle of `size` with corner `radius`, centred on `at`.
pub fn Builder::rect(
  self : Builder,
  size~ : (Double, Double),
  radius~ : Double = 0.0,
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  clip? : Bool,
  shadow? : Shadow,
  fill? : Paint,
  stroke? : Color,
  stroke_width? : Double,
  dashes? : Array[Double],
  dash_phase? : Double,
  trim? : (Double, Double),
) -> Node {
  let n = self.create(
    Rect,
    "rect",
    size~,
    name?,
    parent?,
    at?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    clip?,
    shadow?,
    fill?,
    stroke?,
    stroke_width?,
    dashes?,
    dash_phase?,
    trim?,
  )
  self.nodes[n.id].base[CornerRadius] = Num(radius)
  n
}

///|
/// An ellipse filling `size`, centred on `at`.
pub fn Builder::ellipse(
  self : Builder,
  size~ : (Double, Double),
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  clip? : Bool,
  shadow? : Shadow,
  fill? : Paint,
  stroke? : Color,
  stroke_width? : Double,
  dashes? : Array[Double],
  dash_phase? : Double,
  trim? : (Double, Double),
) -> Node {
  self.create(
    Ellipse,
    "ellipse",
    size~,
    name?,
    parent?,
    at?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    clip?,
    shadow?,
    fill?,
    stroke?,
    stroke_width?,
    dashes?,
    dash_phase?,
    trim?,
  )
}

///|
/// A circle of `radius` centred on `at`.
pub fn Builder::circle(
  self : Builder,
  radius~ : Double,
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  shadow? : Shadow,
  fill? : Paint,
  stroke? : Color,
  stroke_width? : Double,
  dashes? : Array[Double],
  dash_phase? : Double,
  trim? : (Double, Double),
) -> Node {
  self.ellipse(
    size=(2.0 * radius, 2.0 * radius),
    name?,
    parent?,
    at?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    shadow?,
    fill?,
    stroke?,
    stroke_width?,
    dashes?,
    dash_phase?,
    trim?,
  )
}

///|
/// A path in the node's own coordinates: `at` is where its origin goes
/// (the box is empty unless `size` is given).
pub fn Builder::path(
  self : Builder,
  path : Path,
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  size? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  shadow? : Shadow,
  fill? : Paint,
  stroke? : Color,
  stroke_width? : Double,
  cap? : Cap,
  join? : Join,
  dashes? : Array[Double],
  dash_phase? : Double,
  trim? : (Double, Double),
) -> Node {
  let n = self.create(
    Path,
    "path",
    name?,
    parent?,
    at?,
    size?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    shadow?,
    fill?,
    stroke?,
    stroke_width?,
    cap?,
    join?,
    dashes?,
    dash_phase?,
    trim?,
  )
  self.nodes[n.id].base[Shape] = Path(path)
  n
}

///|
/// A line of text in a box (sized by the builder's `Measure` when `box` is
/// not given, and re-fitted by `Scene::measure_text`), aligned within it
/// and centred on `at`. `font` "" is the system font; `weight` is 100..900.
pub fn Builder::text(
  self : Builder,
  content : String,
  font~ : String = "",
  size~ : Double = 17.0,
  weight~ : Double = 400.0,
  align~ : Align = Center,
  box? : (Double, Double),
  color~ : Color = @MotionCore.black,
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  shadow? : Shadow,
) -> Node {
  let style : @MotionCore.TextStyle = { font, size, weight, align, }
  let auto = box is None
  let box = match box {
    Some(b) => b
    None => {
      let m = self.measure.text(content, style)
      (m.width, m.height())
    }
  }
  let n = self.create(
    Text(style),
    "text",
    size=box,
    fill=Solid(color),
    name?,
    parent?,
    at?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    shadow?,
  )
  self.nodes[n.id].base[Content] = Text(content)
  self.nodes[n.id].auto_size = auto
  n
}

///|
/// A named image asset drawn into `size`.
pub fn Builder::image(
  self : Builder,
  asset : String,
  size~ : (Double, Double),
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  clip? : Bool,
  shadow? : Shadow,
) -> Node {
  self.create(
    Image(asset),
    "image",
    size~,
    name?,
    parent?,
    at?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    clip?,
    shadow?,
  )
}

///|
/// A group; `children` move into it. Its box is empty unless `size` is
/// given, so children are placed relative to `at`.
pub fn Builder::group(
  self : Builder,
  children~ : Array[Node] = [],
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  size? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
  clip? : Bool,
  shadow? : Shadow,
) -> Node {
  let g = self.create(
    Group,
    "group",
    name?,
    parent?,
    at?,
    size?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
    clip?,
    shadow?,
  )
  self.add(g, children)
  g
}

///|
/// `count` copies of `children`; copy `i` is moved by (`offset`,
/// `rotation` degrees, `scale`) `i` times about the replicator's anchor,
/// runs `i * delay` seconds late and is tinted by `color + i * color_step`.
pub fn Builder::replicator(
  self : Builder,
  count~ : Int32,
  children~ : Array[Node] = [],
  offset~ : (Double, Double) = (0.0, 0.0),
  step_rotation~ : Double = 0.0,
  step_scale~ : (Double, Double) = (1.0, 1.0),
  delay~ : Double = 0.0,
  color~ : Color = @MotionCore.white,
  color_step~ : (Double, Double, Double, Double) = (0.0, 0.0, 0.0, 0.0),
  name? : String,
  parent? : Node,
  at? : (Double, Double),
  size? : (Double, Double),
  anchor? : (Double, Double),
  rotation? : Double,
  scale? : Double,
  opacity? : Double,
  visible? : Bool,
  z? : Int32,
) -> Node {
  let r = self.create(
    Replicator({
      count,
      offset,
      rotation: step_rotation,
      scale: step_scale,
      delay,
      color,
      color_step,
    }),
    "replicator",
    name?,
    parent?,
    at?,
    size?,
    anchor?,
    rotation?,
    scale?,
    opacity?,
    visible?,
    z?,
  )
  self.add(r, children)
  r
}

///|
/// Sets the authored value a property has before anything animates it.
pub fn[T] Builder::init(self : Builder, prop : Prop[T], value : T) -> Unit {
  for p in prop.props {
    self.nodes[prop.node].base[p] = (prop.lift)(value)
  }
}

///|
/// Adds a clip to the autoplay timeline (clips play together from 0).
pub fn Builder::play(self : Builder, clip : Clip) -> Unit {
  self.main.push(clip)
}
