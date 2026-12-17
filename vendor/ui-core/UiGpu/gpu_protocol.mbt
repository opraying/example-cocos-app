///|
/// Shared UIHost GPU Surface extensibility protocol (`ui:custom:gpu`) & helpers.

///|
pub const GPU_VIEW_NAME : String = "gpu"

///|
pub const GPU_OP_PREFIX : String = "gpu:"

///|
#derive(Eq, Debug)
pub(all) enum GpuPixelFormat {
  Bgra8Unorm
  Bgra8UnormSrgb
  Rgba8Unorm
  Rgba8UnormSrgb
}

///|
pub fn parse_gpu_pixel_format(s : String) -> GpuPixelFormat {
  match s.to_lower() {
    "bgra8unorm" => Bgra8Unorm
    "bgra8unorm-srgb" => Bgra8UnormSrgb
    "rgba8unorm" => Rgba8Unorm
    "rgba8unorm-srgb" => Rgba8UnormSrgb
    _ => Bgra8Unorm
  }
}

///|
pub fn gpu_pixel_format_name(fmt : GpuPixelFormat) -> String {
  match fmt {
    Bgra8Unorm => "bgra8unorm"
    Bgra8UnormSrgb => "bgra8unorm-srgb"
    Rgba8Unorm => "rgba8unorm"
    Rgba8UnormSrgb => "rgba8unorm-srgb"
  }
}

///|
pub fn gpu_effective_size(
  layout_w : Double,
  layout_h : Double,
  prop_w : Double,
  prop_h : Double,
) -> (Double, Double) {
  let w = if layout_w > 0.0 { layout_w } else { prop_w }
  let h = if layout_h > 0.0 { layout_h } else { prop_h }
  (if w > 0.0 { w } else { 0.0 }, if h > 0.0 { h } else { 0.0 })
}

///|
pub fn gpu_pixel_size(w : Double, h : Double, scale : Double) -> (Int32, Int32) {
  if w <= 0.0 || h <= 0.0 {
    return (0, 0)
  }
  let s = if scale > 0.0 { scale } else { 1.0 }
  ((w * s).round().to_int().max(1), (h * s).round().to_int().max(1))
}

///|
pub fn gpu_surface_info_json(
  backend : String,
  node_id : Int32,
  width : Double,
  height : Double,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  format : GpuPixelFormat,
  has_device : Bool,
  handle : Int32,
  resizes : Int32,
  renderer? : String,
) -> String {
  let fmt = gpu_pixel_format_name(format)
  let extra = match renderer {
    Some(r) => ",\{gpu_renderer_json_field(r)}"
    None => ""
  }
  "{\"backend\":\"\{backend}\",\"nodeId\":\{node_id},\"width\":\{width},\"height\":\{height},\"pixelWidth\":\{px_w},\"pixelHeight\":\{px_h},\"scale\":\{scale},\"format\":\"\{fmt}\",\"hasDevice\":\{has_device},\"handle\":\{handle},\"resizes\":\{resizes}\{extra}}"
}

///|
pub fn gpu_plugin_info_json(
  backend : String,
  nodes : Int32,
  has_device : Bool,
) -> String {
  "{\"backend\":\"\{backend}\",\"view\":\"\{GPU_VIEW_NAME}\",\"nodes\":\{nodes},\"hasDevice\":\{has_device}}"
}
