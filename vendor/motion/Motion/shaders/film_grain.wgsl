// Film grain: per-point noise re-rolled `fps` times a second around `tint`.
// #include _noise.wgsl

struct Uniforms {
  time: f32,
  size: vec2f,
  tint: vec4f,
  amount: f32,
  fps: f32,
}

fn shade(uv: vec2f, u: Uniforms) -> vec4f {
  let frame = floor(u.time * u.fps);
  let px = floor(uv * u.size * 2.0);
  let n = fx_hash(px + vec2f(frame * 17.0, frame * 31.0));
  let col = clamp(u.tint.rgb + (n - 0.5), vec3f(0.0), vec3f(1.0));
  return vec4f(col, u.amount * u.tint.a);
}
