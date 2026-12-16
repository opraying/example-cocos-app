// Value noise and fbm shared by the built-in effects; included with
// `// #include _noise.wgsl`.
fn fx_hash(p_in: vec2f) -> f32 {
  var p = fract(p_in * vec2f(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

fn fx_noise(p: vec2f) -> f32 {
  let i = floor(p);
  let f = fract(p);
  let w = f * f * (3.0 - 2.0 * f);
  let a = fx_hash(i);
  let b = fx_hash(i + vec2f(1.0, 0.0));
  let c = fx_hash(i + vec2f(0.0, 1.0));
  let d = fx_hash(i + vec2f(1.0, 1.0));
  return mix(mix(a, b, w.x), mix(c, d, w.x), w.y);
}

fn fx_fbm(p_in: vec2f) -> f32 {
  var p = p_in;
  var s = 0.0;
  var a = 0.5;
  for (var i = 0; i < 5; i++) {
    s += a * fx_noise(p);
    p = p * 2.03 + vec2f(17.1, 9.2);
    a *= 0.5;
  }
  return s;
}
