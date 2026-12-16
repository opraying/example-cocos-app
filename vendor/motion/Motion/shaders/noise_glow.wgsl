// A living orb of light: a soft disc whose rim wobbles with animated noise,
// glowing past its edge.
// #include _noise.wgsl

struct Uniforms {
  time: f32,
  size: vec2f,
  color: vec4f,
  intensity: f32,
  speed: f32,
  scale: f32,
}

fn shade(uv: vec2f, u: Uniforms) -> vec4f {
  let p = uv * 2.0 - 1.0;
  let r = length(p);
  let t = u.time * u.speed;
  let dir = select(vec2f(1.0, 0.0), p / r, r > 0.0001);
  let wobble = fx_fbm(dir * u.scale + vec2f(t * 0.7, -t * 0.5)) - 0.5;
  let edge = 0.42 + 0.16 * u.intensity + 0.14 * wobble * (0.4 + u.intensity);
  let body = smoothstep(edge, edge - 0.22, r);
  var glow = exp(-max(r - edge, 0.0) * (9.0 - 5.0 * u.intensity));
  glow *= smoothstep(1.0, 0.75, r);
  let swirl = fx_fbm(p * u.scale * 1.3 + vec2f(t * 0.4, t * 0.3));
  let hot = pow(smoothstep(edge, 0.0, r), 3.0) * (0.15 + 0.4 * u.intensity);
  let col = u.color.rgb * (0.5 + 0.7 * swirl) + vec3f(hot);
  let a = max(body * (0.7 + 0.3 * swirl), glow * (0.25 + 0.45 * u.intensity));
  return vec4f(min(col, vec3f(1.0)), a * u.color.a);
}
