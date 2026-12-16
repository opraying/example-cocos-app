///|
/// A shader uniform of WGSL type `f32` starting at `init`.
pub fn float(name : String, init : Double) -> Uniform {
  { name, init: Num(init), }
}

///|
/// A shader uniform of WGSL type `vec2f`.
pub fn float2(name : String, init : (Double, Double)) -> Uniform {
  { name, init: Vec(init.0, init.1), }
}

///|
/// A shader uniform of WGSL type `vec4f`, a straight sRGB colour.
pub fn rgba(name : String, init : Color) -> Uniform {
  { name, init: Color(init), }
}

///|
/// A build-time shader program and values for its uniforms, ready for
/// `Builder::shader`.
pub struct Effect {
  program : @MotionCore.ShaderProgram
  uniforms : Array[Uniform]
}

///|
/// A shader node handle: `node` has the usual properties; `num`, `vec` and
/// `color` give its uniforms as typed properties.
pub struct ShaderNode {
  node : Node
  uniforms : Array[Uniform]
}

///|
fn ShaderNode::find(self : ShaderNode, name : String) -> (Int32, Value) {
  for k, u in self.uniforms {
    if u.name == name {
      return (k, u.init)
    }
  }
  abort("shader has no uniform \{name}")
}

///|
/// The `float` uniform `name`.
pub fn ShaderNode::num(self : ShaderNode, name : String) -> Prop[Double] {
  let (k, init) = self.find(name)
  guard init is Num(_) else { abort("uniform \{name} is not a float") }
  prop(self.node.id, Uniform(k), x => Num(x))
}

///|
/// The `float2` uniform `name`.
pub fn ShaderNode::vec(
  self : ShaderNode,
  name : String,
) -> Prop[(Double, Double)] {
  let (k, init) = self.find(name)
  guard init is Vec(_, _) else { abort("uniform \{name} is not a float2") }
  prop(self.node.id, Uniform(k), vec)
}

///|
/// The `float4` colour uniform `name`.
pub fn ShaderNode::color(self : ShaderNode, name : String) -> Prop[Color] {
  let (k, init) = self.find(name)
  guard init is Color(_) else { abort("uniform \{name} is not a colour") }
  prop(self.node.id, Uniform(k), c => Color(c))
}

///|
fn wgsl_type(t : @MotionCore.UniformType) -> String {
  match t {
    F32 => "f32"
    Vec2f => "vec2f"
    Vec4f => "vec4f"
  }
}

///|
/// `given` in the program's field order, a field nobody gave at zero.
/// Aborts on a name the program does not declare, a wrong type or a
/// duplicate.
fn resolve_uniforms(
  program : @MotionCore.ShaderProgram,
  given : Array[Uniform],
) -> Array[Uniform] {
  if program.fields.length() > @MotionCore.max_uniforms {
    abort("a shader takes at most \{@MotionCore.max_uniforms} uniforms")
  }
  let declared = program.fields.map(f => "\{f.0}: \{wgsl_type(f.1)}").join(", ")
  for i, u in given {
    if given[:i].iter().any(o => o.name == u.name) {
      abort("duplicate uniform \{u.name}")
    }
    guard program.fields.iter().find_first(f => f.0 == u.name) is Some((_, ty)) else {
      abort(
        "shader \{program.name} has no uniform \{u.name} (it declares \{declared})",
      )
    }
    if @MotionCore.UniformType::of(u.init) != Some(ty) {
      abort("uniform \{u.name} of shader \{program.name} is a \{wgsl_type(ty)}")
    }
  }
  program.fields.map(f => {
    match given.iter().find_first(u => u.name == f.0) {
      Some(u) => u
      None => { name: f.0, init: f.1.zero(), }
    }
  })
}

///|
/// A box of `size` centred on `at`, filled by a GPU fragment shader.
/// `program` is a build-time shader (`<name>_shader` generated from
/// `shaders/<name>.wgsl` by `moon run dev.mbtx shaders`; see mbt-platforms/mbt-motion/DESIGN.md);
/// `uniforms` give its fields' initial values by name (missing ones start
/// at zero). `u.time`, `u.size` and every uniform are read each frame
/// from the scene.
pub fn Builder::shader(
  self : Builder,
  size~ : (Double, Double),
  program~ : @MotionCore.ShaderProgram,
  uniforms~ : Array[Uniform] = [],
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
) -> ShaderNode {
  let uniforms = resolve_uniforms(program, uniforms)
  let n = self.create(
    Shader({ program, uniforms, }),
    "shader",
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
  for k, u in uniforms {
    self.nodes[n.id].base[Uniform(k)] = u.init
  }
  { node: n, uniforms, }
}
