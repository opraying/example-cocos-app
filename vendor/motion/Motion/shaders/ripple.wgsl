// A ring spreading from `center` as `progress` goes 0 -> 1.

struct Uniforms {
  time: f32,
  size: vec2f,
  color: vec4f,
  center: vec2f,
  progress: f32,
  width: f32,
}

fn shade(uv: vec2f, u: Uniforms) -> vec4f {
  let m = max(u.size.x, u.size.y);
  let d = (uv - u.center) * u.size / m;
  let r = length(d);
  let front = u.progress * 0.9;
  let x = (r - front) / max(u.width, 0.001);
  let ring = exp(-x * x);
  let wake = smoothstep(front, 0.0, r) * 0.35;
  let fade = (1.0 - u.progress) * step(0.0001, u.progress);
  return vec4f(u.color.rgb, (ring + wake) * fade * u.color.a);
}
