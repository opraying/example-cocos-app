///|
/// A 2D affine matrix: x' = a x + c y + e, y' = b x + d y + f.
#derive(Eq, Debug)
pub(all) struct Matrix {
  a : Double
  b : Double
  c : Double
  d : Double
  e : Double
  f : Double
}

///|
pub let identity : Matrix = { a: 1.0, b: 0.0, c: 0.0, d: 1.0, e: 0.0, f: 0.0, }

///|
/// `m * n`: apply `n` first.
#inline
pub fn Matrix::multiply(m : Matrix, n : Matrix) -> Matrix {
  {
    a: m.a * n.a + m.c * n.b,
    b: m.b * n.a + m.d * n.b,
    c: m.a * n.c + m.c * n.d,
    d: m.b * n.c + m.d * n.d,
    e: m.a * n.e + m.c * n.f + m.e,
    f: m.b * n.e + m.d * n.f + m.f,
  }
}

///|
pub fn Matrix::translate(x : Double, y : Double) -> Matrix {
  { ..identity, e: x, f: y, }
}

///|
/// Rotation in degrees (clockwise on screen, y down), then scale.
pub fn Matrix::rotate_scale(
  degrees : Double,
  sx : Double,
  sy : Double,
) -> Matrix {
  let r = degrees * @math.PI / 180.0
  let (cos, sin) = (@math.cos(r), @math.sin(r))
  { a: cos * sx, b: sin * sx, c: -sin * sy, d: cos * sy, e: 0.0, f: 0.0, }
}

///|
#inline
pub fn Matrix::apply(self : Matrix, x : Double, y : Double) -> (Double, Double) {
  (self.a * x + self.c * y + self.e, self.b * x + self.d * y + self.f)
}

///|
/// The inverse, or `None` when singular.
pub fn Matrix::invert(self : Matrix) -> Matrix? {
  let det = self.a * self.d - self.b * self.c
  if det.abs() < 1.0e-12 {
    return None
  }
  let a = self.d / det
  let b = -self.b / det
  let c = -self.c / det
  let d = self.a / det
  Some({
    a,
    b,
    c,
    d,
    e: -(a * self.e + c * self.f),
    f: -(b * self.e + d * self.f),
  })
}

///|
#derive(Eq, Debug)
pub(all) struct Shadow {
  color : Color
  opacity : Double
  radius : Double
  offset : (Double, Double)
}

///|
/// One drawn node at one instant. `parent` and `mask_of` index
/// `Frame::nodes`. Colours are untinted; multiply by `tint`.
#derive(Debug)
pub(all) struct NodeFrame {
  key : String
  node : Int32
  kind : Kind
  parent : Int32?
  mask_of : Int32?
  instance : Int32
  replicated : Bool
  matrix : Matrix
  world : Matrix
  opacity : Double
  world_opacity : Double
  shown : Bool
  visible : Bool
  position : (Double, Double)
  anchor : (Double, Double)
  rotation : Double
  scale : (Double, Double)
  size : (Double, Double)
  radius : Double
  fill : Paint
  stroke : Color
  stroke_width : Double
  dashes : Array[Double]
  dash_phase : Double
  trim : (Double, Double)
  shadow : Shadow
  path : Path
  content : String
  tint : Color
  cap : Cap
  join : Join
  clip : Bool
  clock : Double
  uniforms : Array[Value]
}

///|
pub(all) struct Frame {
  time : Double
  nodes : Array[NodeFrame]
  states : Array[(String, String)]
  inputs : Array[(String, String)]
}

///|
/// Corner radius as drawn: never past half the shorter side.
#inline
pub fn clamp_radius(w : Double, h : Double, r : Double) -> Double {
  let limit = (if w < h { w } else { h }) / 2.0
  clamp(r, 0.0, if limit > 0.0 { limit } else { 0.0 })
}

///|
fn power(m : Matrix, n : Int32) -> Matrix {
  let mut out = identity
  for _ in 0..<n {
    out = out.multiply(m)
  }
  out
}

///|
/// Every node at time `t`, parents first, siblings by z.
pub fn Player::frame(self : Player, t : Double) -> Frame {
  self.advance(t)
  let scene = self.scene
  let nodes : Array[NodeFrame] = Array(capacity=scene.nodes.length())
  fn visit(
    id : Int32,
    parent : Int32?,
    mask_of : Int32?,
    pre : Matrix,
    shift : Double,
    tint : Color,
    suffix : String,
    instance : Int32,
  ) -> Unit {
    let node = scene.nodes[id]
    let at = t - shift
    let v = (p : Prop) => self.value(id, p, at)
    let position = v(Position).vec()
    let anchor = v(Anchor).vec()
    let rotation = v(Rotation).num()
    let scale = (v(ScaleX).num(), v(ScaleY).num())
    let size = v(Size).vec()
    let matrix = pre
      .multiply(Matrix::translate(position.0, position.1))
      .multiply(Matrix::rotate_scale(rotation, scale.0, scale.1))
      .multiply(Matrix::translate(-anchor.0 * size.0, -anchor.1 * size.1))
    let opacity = v(Opacity).num()
    let shown = v(Visible).flag()
    let (world, world_opacity, visible) = match parent {
      Some(p) => {
        let pf = nodes[p]
        (
          pf.world.multiply(matrix),
          pf.world_opacity * opacity,
          pf.visible && shown,
        )
      }
      None => (matrix, opacity, shown)
    }
    let radius = v(CornerRadius).num()
    let path = match node.kind {
      Rect =>
        Path::round_rect(size.0, size.1, clamp_radius(size.0, size.1, radius))
      Ellipse => Path::oval(size.0, size.1)
      _ => v(Shape).path()
    }
    let index = nodes.length()
    nodes.push({
      key: if suffix.is_empty() {
        node.name
      } else {
        node.name + suffix
      },
      node: id,
      kind: node.kind,
      parent,
      mask_of,
      instance,
      replicated: !suffix.is_empty(),
      matrix,
      world,
      opacity,
      world_opacity,
      shown,
      visible,
      position,
      anchor,
      rotation,
      scale,
      size,
      radius,
      fill: v(Fill).paint(),
      stroke: v(Stroke).color(),
      stroke_width: v(StrokeWidth).num(),
      dashes: v(Dashes).dashes(),
      dash_phase: v(DashPhase).num(),
      trim: (v(TrimStart).num(), v(TrimEnd).num()),
      shadow: {
        color: v(ShadowColor).color(),
        opacity: v(ShadowOpacity).num(),
        radius: v(ShadowRadius).num(),
        offset: v(ShadowOffset).vec(),
      },
      path,
      content: v(Content).text(),
      tint,
      cap: node.cap,
      join: node.join,
      clip: node.clip,
      clock: at,
      uniforms: match node.kind {
        Shader(sh) => Array::makei(sh.uniforms.length(), k => v(Uniform(k)))
        _ => []
      },
    })
    if node.mask is Some(m) {
      visit(
        m,
        Some(index),
        Some(index),
        identity,
        shift,
        tint,
        suffix,
        instance,
      )
    }
    match node.kind {
      Replicator(r) => {
        let pivot = Matrix::translate(anchor.0 * size.0, anchor.1 * size.1)
        let back = Matrix::translate(-anchor.0 * size.0, -anchor.1 * size.1)
        let step = Matrix::translate(r.offset.0, r.offset.1).multiply(
          Matrix::rotate_scale(r.rotation, r.scale.0, r.scale.1),
        )
        for i in 0..<r.count {
          let k = i.to_double()
          let (dr, dg, db, da) = r.color_step
          let own = {
            r: clamp(r.color.r + k * dr, 0.0, 1.0),
            g: clamp(r.color.g + k * dg, 0.0, 1.0),
            b: clamp(r.color.b + k * db, 0.0, 1.0),
            a: clamp(r.color.a + k * da, 0.0, 1.0),
          }
          let mixed = {
            r: tint.r * own.r,
            g: tint.g * own.g,
            b: tint.b * own.b,
            a: tint.a * own.a,
          }
          let m = pivot.multiply(power(step, i)).multiply(back)
          for child in scene.sorted_children(id) {
            visit(
              child,
              Some(index),
              None,
              m,
              shift + k * r.delay,
              mixed,
              "\{suffix}#\{i}",
              i,
            )
          }
        }
      }
      _ =>
        for child in scene.sorted_children(id) {
          visit(
            child,
            Some(index),
            None,
            identity,
            shift,
            tint,
            suffix,
            instance,
          )
        }
    }
  }

  visit(0, None, None, identity, 0.0, white, "", 0)
  {
    time: t,
    nodes,
    states: self.states(t),
    inputs: scene.inputs.mapi((i, input) => (input.name, self.input_text(i, t))),
  }
}

///|
/// Evaluates `scene` at `t` after the events at or before `t`.
pub fn frame(scene : Scene, events : Array[Event], t : Double) -> Frame {
  let player = Player::new(scene)
  for e in events {
    if e.at <= t {
      player.send(e)
    }
  }
  player.frame(t)
}

///|
/// Whether a point in the node's matrix space is on it (not its children).
pub fn NodeFrame::contains(self : NodeFrame, x : Double, y : Double) -> Bool {
  let (w, h) = self.size
  match self.kind {
    Group | Replicator(_) => false
    Text(_) | Image(_) | Shader(_) => x >= 0.0 && y >= 0.0 && x <= w && y <= h
    Rect | Ellipse | Path => {
      let filled = !(self.fill is Solid(c) && c.a == 0.0)
      (filled && self.path.contains(x, y)) ||
      (
        self.stroke_width > 0.0 &&
        self.path.distance(x, y) <= self.stroke_width / 2.0
      )
    }
  }
}

///|
/// Node ids under a scene-space point: every visible node whose shape
/// contains it, and their ancestors. Masks are not hit.
pub fn Frame::hit(self : Frame, x : Double, y : Double) -> Array[Int32] {
  let out = []
  for n in self.nodes {
    if !n.visible || n.mask_of is Some(_) {
      continue
    }
    guard n.world.invert() is Some(inv) else { continue }
    let (lx, ly) = inv.apply(x, y)
    if n.contains(lx, ly) {
      let mut at : NodeFrame? = Some(n)
      while at is Some(f) {
        if !out.contains(f.node) {
          out.push(f.node)
        }
        at = match f.parent {
          Some(p) => Some(self.nodes[p])
          None => None
        }
      }
    }
  }
  out
}

///|
pub fn Frame::find(self : Frame, key : String) -> NodeFrame? {
  for n in self.nodes {
    if n.key == key {
      return Some(n)
    }
  }
  None
}

///|
/// The first frame entry of node `id` (instance 0 of replicated nodes).
pub fn Frame::node(self : Frame, id : Int32) -> NodeFrame {
  for n in self.nodes {
    if n.node == id {
      return n
    }
  }
  abort("node \{id} is not in the frame")
}
