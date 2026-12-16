// Four corner colours blended across the box with a slow animated warp.
// #include _noise.wgsl

struct Uniforms {
  time: f32,
  size: vec2f,
  top_left: vec4f,
  top_right: vec4f,
  bottom_left: vec4f,
  bottom_right: vec4f,
  speed: f32,
}

fn shade(uv: vec2f, u: Uniforms) -> vec4f {
  let t = u.time * u.speed;
  var w = uv + 0.18 * vec2f(
    fx_noise(uv * 2.0 + vec2f(t, 0.0)) - 0.5,
    fx_noise(uv * 2.0 + vec2f(0.0, t) + 7.0) - 0.5);
  w = clamp(w, vec2f(0.0), vec2f(1.0));
  let s = w * w * (3.0 - 2.0 * w);
  let top = mix(u.top_left, u.top_right, s.x);
  let bottom = mix(u.bottom_left, u.bottom_right, s.x);
  return mix(top, bottom, s.y);
}
