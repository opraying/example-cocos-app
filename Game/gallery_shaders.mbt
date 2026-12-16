///|
/// Shader Gallery effect bodies (TypeGPU-marked; generates
/// `gallery_shaders.gpu.mbt` via the mbt-typegpu prebuild).
///
/// Effect families mirror the Holt shader kit and the
/// example-gpu-workbench fragments:
/// - warp maps (pure uv -> source-uv): ripple, swirl, flag, mirror
/// - reveal coverage coords: radial wipe (cell dissolve lives in
///   `dissolve_shader.mbt`)
/// - stylize: pixelate; procedural: plasma (workbench noise/disco)
///
/// Host-side helpers are named after WGSL builtins: lowering emits
/// bare-name calls for free functions, so the device side resolves
/// to the WGSL builtins while these bodies serve the host.

///|
/// Radial ripple: expanding sine rings warp the source uv.
/// @gpu
pub fn ripple_uv(u : Double, v : Double, t : Double) -> Vec2f {
  let cx = u - 0.5
  let cy = v - 0.5
  let r = sqrt(cx * cx + cy * cy)
  if r < 0.001 {
    vec2f(u, v)
  } else {
    let w = sin(r * 28.0 - t * 6.0) * 0.018
    vec2f(u + cx / r * w, v + cy / r * w)
  }
}

///|
/// Pulsing swirl: rotation angle falls off with radius squared.
/// @gpu
pub fn swirl_uv(u : Double, v : Double, t : Double) -> Vec2f {
  let cx = u - 0.5
  let cy = v - 0.5
  let r2 = cx * cx + cy * cy
  let pulse = 0.5 + 0.5 * sin(t * 0.7)
  let a = pulse * 4.0 * exp(0.0 - r2 * 5.0)
  let ca = cos(a)
  let sa = sin(a)
  vec2f(cx * ca - cy * sa + 0.5, cx * sa + cy * ca + 0.5)
}

///|
/// Flag wave: vertical displacement grows along +u.
/// @gpu
pub fn flag_uv(u : Double, v : Double, t : Double) -> Vec2f {
  let w = sin(v * 14.0 + t * 5.0 + u * 6.0) * 0.035 * u
  vec2f(u, v + w)
}

///|
/// Mirror kaleido: triangle-wave folding on both axes.
/// @gpu
pub fn mirror_uv(u : Double, v : Double, _t : Double) -> Vec2f {
  let fx = abs(fract(u * 3.0) * 2.0 - 1.0)
  let fy = abs(fract(v * 3.0) * 2.0 - 1.0)
  vec2f(fx, fy)
}

///|
/// Pixelate: snap uv to a cell grid whose density follows phase.
/// @gpu
pub fn pixelate_uv(u : Double, v : Double, phase : Double) -> Vec2f {
  let cells = 6.0 + phase * 18.0
  vec2f((floor(u * cells) + 0.5) / cells, (floor(v * cells) + 0.5) / cells)
}

///|
/// Radial wipe coverage: 1 inside the growing circle, 0 outside
/// (aspect-stretched so the wipe reads round on a 4:3 tile).
/// @gpu
pub fn radial_wipe_mask(u : Double, v : Double, phase : Double) -> Double {
  let cx = u - 0.5
  let cy = (v - 0.5) * 1.333
  let r = sqrt(cx * cx + cy * cy) * 1.4142
  clamp((phase - r) * 6.0 + 0.5, 0.0, 1.0)
}

///|
/// Classic sine plasma, remapped to roughly [0, 1].
/// @gpu
pub fn plasma_value(u : Double, v : Double, t : Double) -> Double {
  let s1 = sin(u * 6.0 + t * 1.3)
  let s2 = sin(v * 5.0 - t * 0.9)
  let s3 = sin((u + v) * 4.0 + t * 0.6)
  let cx = u - 0.5
  let cy = v - 0.5
  let r = sqrt(cx * cx + cy * cy)
  let s4 = sin(r * 12.0 - t * 2.0)
  let total = s1 + s2 + s3 + s4
  total * 0.125 + 0.5
}
