///|
/// A named shader input. It is an ordinary animatable property of the node
/// (`Uniform(k)` for the k-th declared uniform); `init` is its base value
/// and fixes its type: `Num`, `Vec` or `Color`.
#derive(Eq, Debug)
pub(all) struct Uniform {
  name : String
  init : Value
}

///|
/// The WGSL type of a shader uniform: `f32`, `vec2f` or `vec4f`.
#derive(Eq, Debug)
pub(all) enum UniformType {
  F32
  Vec2f
  Vec4f
}

///|
/// The type a uniform's value has on the GPU.
pub fn UniformType::of(v : Value) -> UniformType? {
  match v {
    Num(_) => Some(F32)
    Vec(_, _) => Some(Vec2f)
    Color(_) => Some(Vec4f)
    _ => None
  }
}

///|
/// A uniform's value before anything sets it: zero.
pub fn UniformType::zero(self : UniformType) -> Value {
  match self {
    F32 => Num(0.0)
    Vec2f => Vec(0.0, 0.0)
    Vec4f => Color(clear)
  }
}

///|
/// A shader compiled at build time: `moon run dev.mbtx shaders` translates
/// a package's `shaders/<name>.wgsl` to MSL with naga and generates
/// `pub let <name>_shader : ShaderProgram` in its `shaders_generated.mbt`.
/// `fields` are the WGSL `Uniforms` struct's fields after `time` and
/// `size`, in order; `wgsl` is the complete module (for WebGPU targets),
/// `msl` naga's Metal translation with entry points `vertex` and
/// `fragment`, the uniform block bound at `buffer(0)`.
#derive(Eq, Debug)
pub struct ShaderProgram {
  name : String
  fields : Array[(String, UniformType)]
  wgsl : String
  msl : String
  vertex : String
  fragment : String
}

///|
/// For generated code (`shaders_generated.mbt`) only.
pub fn ShaderProgram::generated(
  name~ : String,
  fields~ : Array[(String, UniformType)],
  wgsl~ : String,
  msl~ : String,
  vertex~ : String,
  fragment~ : String,
) -> ShaderProgram {
  { name, fields, wgsl, msl, vertex, fragment, }
}

///|
/// A fragment shader filling the node's box: a build-time `program` and a
/// value for each of its fields, in the same order; see mbt-platforms/mbt-motion/DESIGN.md.
#derive(Eq, Debug)
pub(all) struct Shader {
  program : ShaderProgram
  uniforms : Array[Uniform]
}

///|
/// Most uniforms one shader may declare (slot space per node).
pub let max_uniforms : Int32 = 32

///|
/// The uniform block a shader node's draw sees at this frame, as 32-bit
/// float slots laid out by WGSL's uniform rules for the generated struct
/// `{ time: f32, size: vec2f, <uniforms...> }`: `f32` aligned to 1 slot,
/// `vec2f` to 2, `vec4f` to 4, zero padding between, and the whole block
/// rounded up to 4 slots (16 bytes). So `(time, 0, width, height)`, then
/// each uniform in order: `Num` as `x`, `Vec` as `(x, y)`, `Color` as
/// straight `(r, g, b, a)`. `time` is the node's clock (scene time, less
/// any replicator delay). Empty for other kinds.
pub fn NodeFrame::uniform_block(self : NodeFrame) -> Array[Double] {
  guard self.kind is Shader(_) else { return [] }
  let out = [self.clock, 0.0, self.size.0, self.size.1]
  let put = (align : Int32, xs : Array[Double]) => {
    while out.length() % align != 0 {
      out.push(0.0)
    }
    out.append(xs)
  }
  for v in self.uniforms {
    match v {
      Num(x) => put(1, [x])
      Vec(x, y) => put(2, [x, y])
      Color(c) | Paint(Solid(c)) => put(4, [c.r, c.g, c.b, c.a])
      _ => put(1, [0.0])
    }
  }
  while out.length() % 4 != 0 {
    out.push(0.0)
  }
  out
}
