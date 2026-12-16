// Test shader: column k of the box shows uniform slot k in red, so a test
// can read back where the GPU found every field. The fields mix f32, vec2f
// and vec4f so that every alignment rule and padding gap is crossed.

struct Uniforms {
  time: f32,
  size: vec2f,
  a: f32,
  b: vec2f,
  c: vec4f,
  d: f32,
  e: vec2f,
  f: f32,
  g: vec4f,
}

fn shade(uv: vec2f, u: Uniforms) -> vec4f {
  var v = array<f32, 18>(
    u.time, u.size.x / 64.0, u.size.y * 0.5, u.a, u.b.x, u.b.y,
    u.c.x, u.c.y, u.c.z, u.c.w, u.d, u.e.x, u.e.y, u.f,
    u.g.x, u.g.y, u.g.z, u.g.w);
  let k = min(u32(uv.x * 18.0), 17u);
  return vec4f(v[k], 0.0, 0.0, 1.0);
}
