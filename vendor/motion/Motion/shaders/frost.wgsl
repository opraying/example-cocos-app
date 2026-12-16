// Frosted glass: a rounded pane with drifting frost, a top sheen and a
// bright rim.
// #include _noise.wgsl

struct Uniforms {
  time: f32,
  size: vec2f,
  tint: vec4f,
  frost: f32,
  highlight: f32,
  radius: f32,
}

fn shade(uv: vec2f, u: Uniforms) -> vec4f {
  let px = uv * u.size;
  let half_size = u.size * 0.5;
  let rad = min(u.radius, min(half_size.x, half_size.y));
  let q = abs(px - half_size) - (half_size - rad);
  let d = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - rad;
  let inside = clamp(0.5 - d, 0.0, 1.0);
  let grain = fx_fbm(px * 0.35 + vec2f(u.time * 0.05, 0.0)) - 0.5;
  let fine = fx_hash(floor(px * 1.5)) - 0.5;
  let sheen = smoothstep(0.65, 0.0, uv.y) * 0.18;
  let rim = exp(-abs(d) * 0.9) * u.highlight;
  let col = u.tint.rgb + (grain * 0.18 + fine * 0.06) * u.frost + sheen + rim * 0.5;
  let a = u.tint.a + (grain * 0.12 + fine * 0.05) * u.frost + sheen + rim * 0.45;
  return vec4f(clamp(col, vec3f(0.0), vec3f(1.0)), clamp(a, 0.0, 1.0) * inside);
}
