///|
/// TypeGPU demo shader: a cell-hash "dissolve" mask.
///
/// `dissolve_mask` is marked `/// @gpu`: the TypeGPU prebuild
/// (`mbt-typegpu/scripts/prebuild.mbtx`) rewrites it into a
/// `GpuFn` registration (`dissolve_shader.gpu.mbt`, generated —
/// do not edit by hand) which `widgets.mbt` lowers to WGSL at
/// startup and registers as a custom engine shader.
///
/// The helper names `floor`/`fract` deliberately match WGSL
/// builtins: TypeGPU lowering emits bare-name calls for free
/// functions, so the GPU side resolves to the WGSL builtins
/// while these MoonBit bodies serve the host interpreter.

///|
fn floor(x : Double) -> Double {
  x.to_int().to_double()
}

///|
fn fract(x : Double) -> Double {
  x - floor(x)
}

///|
/// Cell-hash dissolve: cells of an 8x8 grid dissolve in hash
/// order as `phase` sweeps 0 -> 1. Returns 1.0 (keep) or 0.0
/// (dissolved).
/// @gpu
pub fn dissolve_mask(u : Double, v : Double, phase : Double) -> Double {
  let cell_x = floor(u * 8.0)
  let cell_y = floor(v * 8.0)
  let n = fract((cell_x + cell_y * 8.0) * 12.9898)
  if n < phase {
    0.0
  } else {
    1.0
  }
}
