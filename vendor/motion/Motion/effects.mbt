///|
/// A living orb of light: a soft disc whose rim wobbles with animated
/// noise, glowing past its edge. `intensity` (0..1) swells the rim, the
/// glow and the hot core; `speed` scales time; `scale` the noise.
pub fn noise_glow(
  color~ : Color = hex(0x0A84FF),
  intensity~ : Double = 0.5,
  speed~ : Double = 1.0,
  scale~ : Double = 2.5,
) -> Effect {
  {
    program: noise_glow_shader,
    uniforms: [
      rgba("color", color),
      float("intensity", intensity),
      float("speed", speed),
      float("scale", scale),
    ],
  }
}

///|
/// Frosted glass: a rounded pane of `tint` with fine, slowly drifting
/// frost (`frost` 0..1), a soft top sheen and a bright rim
/// (`highlight` 0..1). Shaders do not see what is behind them, so the
/// "blur" is suggested by the frost texture, not sampled.
pub fn frost(
  tint~ : Color = Color::rgba(1.0, 1.0, 1.0, a=0.22),
  frost~ : Double = 0.5,
  highlight~ : Double = 0.6,
  radius~ : Double = 24.0,
) -> Effect {
  {
    program: frost_shader,
    uniforms: [
      rgba("tint", tint),
      float("frost", frost),
      float("highlight", highlight),
      float("radius", radius),
    ],
  }
}

///|
/// A ring spreading from `center` (unit box point) as `progress` goes
/// 0 -> 1, fading out as it goes; `width` is the ring's softness.
pub fn ripple(
  color~ : Color = @MotionCore.white,
  center~ : (Double, Double) = (0.5, 0.5),
  width~ : Double = 0.06,
) -> Effect {
  {
    program: ripple_shader,
    uniforms: [
      rgba("color", color),
      float2("center", center),
      float("progress", 0.0),
      float("width", width),
    ],
  }
}

///|
/// Four colours, one per corner, blended across the box with a slow
/// animated warp, like a mesh gradient.
pub fn gradient_mesh(
  top_left~ : Color = hex(0xFF375F),
  top_right~ : Color = hex(0xFF9F0A),
  bottom_left~ : Color = hex(0x5E5CE6),
  bottom_right~ : Color = hex(0x64D2FF),
  speed~ : Double = 0.3,
) -> Effect {
  {
    program: gradient_mesh_shader,
    uniforms: [
      rgba("top_left", top_left),
      rgba("top_right", top_right),
      rgba("bottom_left", bottom_left),
      rgba("bottom_right", bottom_right),
      float("speed", speed),
    ],
  }
}

///|
/// Film grain: per-point noise re-rolled `fps` times a second, light and
/// dark around `tint`, at `amount` opacity. Lay it over other nodes.
pub fn film_grain(
  amount~ : Double = 0.12,
  tint~ : Color = Color::rgba(0.5, 0.5, 0.5),
  fps~ : Double = 24.0,
) -> Effect {
  {
    program: film_grain_shader,
    uniforms: [rgba("tint", tint), float("amount", amount), float("fps", fps)],
  }
}
