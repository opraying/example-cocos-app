///|
/// Renderer selection for the `ui:custom:gpu` / `ui:custom:canvas` views:
/// apps set the `backend` prop (`"native"` | `"webgpu"`) declaratively and
/// send `"HDB1"` draw batches (`present_batch` / `batch`); the host draws
/// them with its native renderer (CoreGraphics, Direct2D, Cairo, Canvas 2D)
/// or hands them to an installed `GpuBatchRenderer` (the portable WebGPU
/// renderer). Without an installed renderer `"webgpu"` falls back to native.

///|
pub const GPU_BACKEND_NATIVE : String = "native"

///|
pub const GPU_BACKEND_WEBGPU : String = "webgpu"

///|
/// `"webgpu"` for any spelling of it, else `"native"`.
pub fn normalize_gpu_backend(s : String) -> String {
  match s.trim().to_lower().to_owned() {
    "webgpu" | "wgpu" | "web-gpu" => GPU_BACKEND_WEBGPU
    _ => GPU_BACKEND_NATIVE
  }
}

///|
/// Native presentation surface a view hands to a `GpuBatchRenderer`.
#derive(Eq, Debug)
pub(all) enum GpuNativeSurface {
  /// `CAMetalLayer*` (AppKit / UIKit)
  MetalLayer(UInt64)
  /// `ISwapChainPanelNative*` of a WinUI 3 `SwapChainPanel`
  SwapChainPanel(UInt64)
  /// `HINSTANCE`, `HWND`
  WindowsHwnd(UInt64, UInt64)
  /// `ANativeWindow*` of an Android `SurfaceView`
  AndroidNativeWindow(UInt64)
  /// The renderer returns pixels instead of presenting: they reach the
  /// view through `deliver_gpu_readback` (hosts without native GPU child
  /// surfaces, such as GTK 4, paint them themselves)
  Readback
  /// A browser `<canvas>` of a DOM host view, by its HostDom canvas key
  /// (`@HostDom.dom_canvas_element`); the renderer draws into it through
  /// `getContext("webgpu")`
  DomCanvas(Int32)
}

///|
/// One presented frame of a `GpuBatchRenderer`.
#derive(Eq, Debug)
pub(all) struct GpuBatchFrame {
  /// Decoded `"HDB1"` commands
  ops : Int32
  /// GPU draw calls issued
  draw_calls : Int32
  /// CPU time of decode + encode + submit + present, in ms
  cpu_ms : Double
}

///|
/// A pluggable batch renderer installed on a host's gpu / canvas views.
pub(all) struct GpuBatchRenderer {
  /// Backend key matched against the `backend` prop (`"webgpu"`)
  name : String
  /// Human label with the native API, e.g. `"WebGPU (Metal)"`
  label : () -> String
  /// Render an `"HDB1"` batch (DIPs) into `surface` for view `node` at
  /// `px_w` x `px_h` device pixels and `scale` px per DIP, then present.
  present : (Int32, GpuNativeSurface, Int32, Int32, Double, Bytes) -> Result[
    GpuBatchFrame,
    String,
  ]
  /// Drop everything held for view `node` (its surface is going away).
  release : (Int32) -> Unit
}

///|
/// `surface_info` / `stats` JSON fragment naming the active renderer.
pub fn gpu_renderer_json_field(renderer : String) -> String {
  let buf = StringBuilder()
  for ch in renderer {
    match ch {
      '"' => buf.write_string("\\\"")
      '\\' => buf.write_string("\\\\")
      c if c.to_int() < 0x20 => buf.write_char(' ')
      c => buf.write_char(c)
    }
  }
  "\"renderer\":\"\{buf.to_string()}\""
}

///|
let installed_batch_renderers : Map[String, GpuBatchRenderer] = Map([])

///|
let default_backend : Ref[String] = { val: GPU_BACKEND_NATIVE, }

///|
/// Set the `backend` a gpu / canvas view starts with (and returns to when
/// its `backend` prop is unset), normalized. An app selects its renderer
/// once (for example `--gpu-backend webgpu` after installing the WebGPU
/// renderer); a view's own `backend` prop still wins. Views already
/// created keep their backend.
pub fn set_default_gpu_backend(backend : String) -> Unit {
  default_backend.val = normalize_gpu_backend(backend)
}

///|
/// The `backend` new gpu / canvas views start with: `"native"` unless
/// `set_default_gpu_backend` chose another.
pub fn default_gpu_backend() -> String {
  default_backend.val
}

///|
/// Install `renderer` for every gpu / canvas view whose `backend` prop
/// names it (`renderer.name`), replacing an earlier one of that name.
pub fn install_gpu_batch_renderer(renderer : GpuBatchRenderer) -> Unit {
  installed_batch_renderers[renderer.name] = renderer
}

///|
pub fn uninstall_gpu_batch_renderer(name : String) -> Unit {
  installed_batch_renderers.remove(name)
}

///|
/// The installed renderer for a `backend` prop value; `None` for
/// `"native"` or when nothing is installed under that name (the view then
/// uses its native renderer).
pub fn gpu_batch_renderer_for(backend : String) -> GpuBatchRenderer? {
  let b = normalize_gpu_backend(backend)
  if b == GPU_BACKEND_NATIVE {
    None
  } else {
    installed_batch_renderers.get(b)
  }
}

///|
/// Names of the installed batch renderers.
pub fn installed_gpu_batch_renderers() -> Array[String] {
  installed_batch_renderers.keys().collect()
}

///|
/// `present_batch` reply: `{"renderer":...,"backend":...,"ops":N,
/// "draw_calls":N,"cpu_ms":X}`.
pub fn gpu_batch_frame_json(
  renderer : String,
  backend : String,
  frame : GpuBatchFrame,
) -> String {
  "{\{gpu_renderer_json_field(renderer)},\"backend\":\"\{normalize_gpu_backend(backend)}\",\"ops\":\{frame.ops},\"draw_calls\":\{frame.draw_calls},\"cpu_ms\":\{frame.cpu_ms}}"
}

///|
/// gpu / canvas view `stats` reply for batch rendering.
pub fn gpu_batch_stats_json(
  renderer : String,
  backend : String,
  frames : Int32,
  last_ms : Double,
  error : String,
) -> String {
  let err = gpu_renderer_json_field(error).replace(
    old="\"renderer\"",
    new="\"error\"",
  )
  "{\{gpu_renderer_json_field(renderer)},\"backend\":\"\{normalize_gpu_backend(backend)}\",\"frames\":\{frames},\"last_ms\":\{last_ms},\{err}}"
}

///|
let gpu_readback_sinks : Map[Int32, (Int32, Int32, Bytes) -> Unit] = Map([])

///|
/// Register (`Some`) or drop (`None`) the pixel sink of view `node` for
/// `GpuNativeSurface::Readback` presents. A renderer that drew view `node`
/// offscreen calls `deliver_gpu_readback` with the frame, and the host
/// paints it (for example through Cairo). `node` is the id the host passes
/// to `GpuBatchRenderer::present`.
pub fn set_gpu_readback_sink(
  node : Int32,
  sink : ((Int32, Int32, Bytes) -> Unit)?,
) -> Unit {
  match sink {
    Some(f) => gpu_readback_sinks[node] = f
    None => gpu_readback_sinks.remove(node)
  }
}

///|
/// Hand a `Readback` frame of view `node` (`width` x `height`
/// premultiplied RGBA8, rows top to bottom) to its sink. `false` when no
/// sink is registered for `node`.
pub fn deliver_gpu_readback(
  node : Int32,
  width : Int32,
  height : Int32,
  rgba : Bytes,
) -> Bool {
  match gpu_readback_sinks.get(node) {
    Some(f) => {
      f(width, height, rgba)
      true
    }
    None => false
  }
}
