///|
/// One process-wide WebGPU device for every gpu / canvas view of a host:
/// each view is a surface region of a shared `WgpuRuntime` created on its
/// native layer, and frames are drawn by the shared `CanvasWebGpuRenderer`
/// (pipelines, buffers and the glyph atlas are reused across views and
/// frames). The runtime is the hub's own, or the guest's (`WebGpuSharedDevice`)
/// so a process opens one device for `navigator.gpu` and HDB1 views alike.

///|
/// Surface ids of hub views on a shared device: `WEBGPU_HUB_SURFACE_BASE` +
/// host node id, clear of the small guest handles of `ui:custom:gpu` nodes.
pub const WEBGPU_HUB_SURFACE_BASE : Int32 = 0x40000000

///|
/// Another owner's WebGPU device for the hub (holt's `WgpuService`): its
/// runtime, opened on first use, and its surface host, where the hub binds
/// each view's native surface under `WEBGPU_HUB_SURFACE_BASE` + node.
/// `bind` takes `(id, source, pixel_width, pixel_height, on_readback)`;
/// `on_readback(width, height, rgba)` receives `Readback` frames.
pub(all) struct WebGpuSharedDevice {
  runtime : () -> Result[@native.WgpuRuntime, String]
  bind : (
    Int32,
    @gpu.GpuSurfaceSource,
    Int32,
    Int32,
    (Int32, Int32, Bytes) -> Unit,
  ) -> Unit
  unbind : (Int32) -> Unit
}

///|
priv struct HubSurfaces {
  sources : Map[Int32, @gpu.GpuSurfaceSource]
  sizes : Map[Int32, (Int32, Int32)]
}

///|
impl @gpu.GpuSurfaceHost for HubSurfaces with fn gpu_surface_source(self, id) {
  self.sources.get(id)
}

///|
impl @gpu.GpuSurfaceHost for HubSurfaces with fn gpu_surface_size(self, id) {
  match self.sizes.get(id) {
    Some(s) => s
    None => (0, 0)
  }
}

///|
impl @gpu.GpuSurfaceHost for HubSurfaces with fn present_readback(
  _self,
  id,
  w,
  h,
  rgba,
) {
  // `Readback` views (GTK 4: no native child surface) paint the frame
  // themselves; the host registered a sink for the view.
  ignore(@UiGpu.deliver_gpu_readback(id, w, h, rgba))
}

///|
fn surface_source(s : @UiGpu.GpuNativeSurface) -> @gpu.GpuSurfaceSource {
  match s {
    MetalLayer(p) => MetalLayer(p)
    SwapChainPanel(p) => WindowsSwapChainPanel(p)
    WindowsHwnd(inst, hwnd) => WindowsHwnd(inst, hwnd)
    AndroidNativeWindow(w) => AndroidNativeWindow(w)
    Readback | DomCanvas(_) => Readback
  }
}

///|
/// HDB1 colours are sRGB-encoded already and blended in that space (as
/// CoreGraphics / Direct2D do), so an `*-srgb` preferred surface format
/// (Metal) is swapped for its UNORM twin; an sRGB target would encode the
/// colours a second time and wash every frame out.
fn hub_surface_format(preferred : @gpu.TextureFormat) -> @gpu.TextureFormat {
  match preferred {
    BGRA8UnormSrgb => BGRA8Unorm
    RGBA8UnormSrgb => RGBA8Unorm
    f => f
  }
}

///|
priv struct HubSlot {
  surface : @UiGpu.GpuNativeSurface
  mut canvas : @gpu.GpuCanvasContext?
  mut px_w : Int32
  mut px_h : Int32
}

///|
/// Human name of a wgpu backend string.
pub fn webgpu_backend_label(backend : String) -> String {
  let api = match backend.to_lower() {
    "metal" => "Metal"
    "dx12" | "d3d12" => "D3D12"
    "vulkan" => "Vulkan"
    "gl" | "opengl" | "gles" => "OpenGL"
    "browser" | "webgpu" => "Browser"
    "" => "?"
    other => other
  }
  "WebGPU (\{api})"
}

///|
/// Shared WebGPU device + HDB1 renderer for a host's views.
pub struct WebGpuCanvasHub {
  priv surfaces : HubSurfaces
  priv slots : Map[Int32, HubSlot]
  priv text : &@UiCanvas.CanvasTextRasterizer
  priv now_ms : () -> Double
  priv backend : String?
  priv shared : WebGpuSharedDevice?
  priv mut runtime : @native.WgpuRuntime?
  priv mut device : @gpu.GpuDevice?
  priv mut renderer : @UiCanvasWebGPU.CanvasWebGpuRenderer?
  priv mut init_failed : Bool
  /// Last error (`""` when the last present succeeded)
  mut last_error : String
  /// Frames presented
  mut frames : Int32
  /// CPU time of the last present (decode + plan + encode + submit +
  /// present), ms
  mut last_ms : Double
  /// Stats of the last frame
  mut last_stats : @UiCanvasWebGPU.CanvasRenderStats?
  priv mut clear : @gpu.Color
}

///|
/// `text` shapes / rasterizes `DrawText` glyphs (CoreText, DirectWrite,
/// ...); `now_ms` is a monotonic clock for frame timing; `backend` pins a
/// wgpu backend (`"metal"`, `"dx12"`, `"vulkan"`).
pub fn WebGpuCanvasHub::new(
  text~ : &@UiCanvas.CanvasTextRasterizer = @UiCanvas.NoCanvasText::new(),
  now_ms~ : () -> Double = fn() { 0.0 },
  backend? : String,
) -> WebGpuCanvasHub {
  WebGpuCanvasHub::make(text, now_ms, backend, None)
}

///|
/// A hub drawing with `device`'s runtime instead of opening its own (the
/// owner picks the wgpu backend and closes the device).
pub fn WebGpuCanvasHub::on_shared_device(
  device : WebGpuSharedDevice,
  text~ : &@UiCanvas.CanvasTextRasterizer = @UiCanvas.NoCanvasText::new(),
  now_ms~ : () -> Double = fn() { 0.0 },
) -> WebGpuCanvasHub {
  WebGpuCanvasHub::make(text, now_ms, None, Some(device))
}

///|
fn WebGpuCanvasHub::make(
  text : &@UiCanvas.CanvasTextRasterizer,
  now_ms : () -> Double,
  backend : String?,
  shared : WebGpuSharedDevice?,
) -> WebGpuCanvasHub {
  {
    surfaces: { sources: Map([]), sizes: Map([]), },
    slots: Map([]),
    text,
    now_ms,
    backend,
    shared,
    runtime: None,
    device: None,
    renderer: None,
    init_failed: false,
    last_error: "",
    frames: 0,
    last_ms: 0.0,
    last_stats: None,
    clear: { r: 0.0, g: 0.0, b: 0.0, a: 0.0, },
  }
}

///|
fn WebGpuCanvasHub::ensure(
  self : WebGpuCanvasHub,
) -> Result[
  (@native.WgpuRuntime, @gpu.GpuDevice, @UiCanvasWebGPU.CanvasWebGpuRenderer),
  String,
] {
  match (self.runtime, self.device, self.renderer) {
    (Some(rt), Some(dev), Some(r)) => return Ok((rt, dev, r))
    _ => ()
  }
  if self.init_failed {
    return Err("WebGPU unavailable: \{self.last_error}")
  }
  let rt = match self.shared {
    Some(shared) =>
      match (shared.runtime)() {
        Ok(rt) => rt
        Err(e) => {
          self.init_failed = true
          self.last_error = e
          return Err(e)
        }
      }
    None =>
      @native.WgpuRuntime::new(self.surfaces, backend?=self.backend) catch {
        e => {
          self.init_failed = true
          self.last_error = "WgpuRuntime::new failed: \{e}"
          return Err(self.last_error)
        }
      }
  }
  let device = rt.context().device()
  let r = @UiCanvasWebGPU.CanvasWebGpuRenderer::new(device, text=self.text) catch {
    e => {
      self.init_failed = true
      self.last_error = "renderer init failed: \{e.message()}"
      return Err(self.last_error)
    }
  }
  self.runtime = Some(rt)
  self.device = Some(device)
  self.renderer = Some(r)
  Ok((rt, device, r))
}

///|
/// Clear colour of every frame (transparent by default).
pub fn WebGpuCanvasHub::set_clear_color(
  self : WebGpuCanvasHub,
  r : Double,
  g : Double,
  b : Double,
  a : Double,
) -> Unit {
  self.clear = { r, g, b, a, }
}

///|
/// `true` once a device exists (after the first present), or when one can
/// be created now.
pub fn WebGpuCanvasHub::has_device(self : WebGpuCanvasHub) -> Bool {
  self.ensure() is Ok(_)
}

///|
/// wgpu backend of the device (`"metal"`, `"dx12"`, ...), `""` before
/// the device exists.
pub fn WebGpuCanvasHub::backend_name(self : WebGpuCanvasHub) -> String {
  match self.device {
    Some(d) => d.backend()
    None => ""
  }
}

///|
/// `"WebGPU (Metal)"`, `"WebGPU (D3D12)"`, ...
pub fn WebGpuCanvasHub::label(self : WebGpuCanvasHub) -> String {
  match self.device {
    Some(d) => webgpu_backend_label(d.backend())
    None => "WebGPU"
  }
}

///|
/// GPU adapter description of the device.
pub fn WebGpuCanvasHub::adapter(self : WebGpuCanvasHub) -> String {
  match self.device {
    Some(d) => {
      let info = d.adapter_info()
      if info.description != "" {
        info.description
      } else {
        info.device
      }
    }
    None => ""
  }
}

///|
/// Render `hdb1` (DIPs) into `node`'s `surface` at `px_w` x `px_h`
/// device pixels (`scale` px per DIP) and present it.
pub fn WebGpuCanvasHub::present(
  self : WebGpuCanvasHub,
  node : Int32,
  surface : @UiGpu.GpuNativeSurface,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  hdb1 : Bytes,
) -> Result[@UiGpu.GpuBatchFrame, String] {
  let t0 = (self.now_ms)()
  if px_w <= 0 || px_h <= 0 {
    return Err("webgpu present: zero-size surface")
  }
  guard @UiCanvas.draw_batch_decode(hdb1) is Some(cmds) else {
    return Err("webgpu present: not an HDB1 draw batch")
  }
  let (rt, device, renderer) = match self.ensure() {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let slot = match self.slots.get(node) {
    Some(s) if s.surface == surface => s
    old => {
      match old {
        Some(s) =>
          match s.canvas {
            Some(c) => c.unconfigure()
            None => ()
          }
        None => ()
      }
      let s : HubSlot = { surface, canvas: None, px_w: 0, px_h: 0, }
      self.slots[node] = s
      s
    }
  }
  let id = self.surface_id(node)
  match self.shared {
    Some(shared) =>
      (shared.bind)(id, surface_source(surface), px_w, px_h, fn(w, h, rgba) {
        ignore(@UiGpu.deliver_gpu_readback(node, w, h, rgba))
      })
    None => {
      self.surfaces.sources[node] = surface_source(surface)
      self.surfaces.sizes[node] = (px_w, px_h)
    }
  }
  // A Readback view's frame is copied out of the region texture.
  let usage = if surface is Readback {
    @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC
  } else {
    @gpu.TEXTURE_USAGE_RENDER_ATTACHMENT
  }
  let result = try {
    let canvas = match slot.canvas {
      Some(c) => {
        if slot.px_w != px_w || slot.px_h != px_h {
          c.configure(
            width=px_w.reinterpret_as_uint(),
            height=px_h.reinterpret_as_uint(),
            format=c.format(),
            usage~,
          )
          slot.px_w = px_w
          slot.px_h = px_h
        }
        c
      }
      None => {
        let format = hub_surface_format(device.preferred_surface_format(id))
        let c = device.get_canvas_context(
          id,
          width=px_w.reinterpret_as_uint(),
          height=px_h.reinterpret_as_uint(),
          format~,
          usage~,
        )
        c.set_preserve_drawing_buffer(false)
        c.set_alpha_opaque(false)
        c.configure(
          width=px_w.reinterpret_as_uint(),
          height=px_h.reinterpret_as_uint(),
          format~,
          usage~,
        )
        slot.canvas = Some(c)
        slot.px_w = px_w
        slot.px_h = px_h
        c
      }
    }
    let view = canvas.get_current_texture_view()
    let encoder = device.create_command_encoder(label="hdb1-present")
    let stats = renderer.encode(
      encoder,
      view,
      canvas.format(),
      px_w,
      px_h,
      scale,
      cmds,
      clear=Some(self.clear),
    )
    ignore(device.submit([encoder.finish()]))
    // A shared device presents only this view: the guest may be halfway
    // through its own frame.
    if self.shared is Some(_) {
      rt.present_region(canvas.region_handle())
    } else {
      rt.end_frame()
    }
    Ok(stats)
  } catch {
    e => Err("webgpu present failed: \{e.message()}")
  }
  let errors = device.take_uncaptured_errors()
  match result {
    Ok(stats) => {
      let ms = (self.now_ms)() - t0
      self.frames += 1
      self.last_ms = ms
      self.last_stats = Some(stats)
      if errors.is_empty() {
        self.last_error = ""
      } else {
        self.last_error = errors[0].message
      }
      Ok({ ops: stats.ops, draw_calls: stats.draw_calls, cpu_ms: ms, })
    }
    Err(e) => {
      self.last_error = e
      Err(e)
    }
  }
}

///|
/// How each live view region reaches its surface
/// (`WgpuRuntime::region_paths`: `<handle>:node=<id>:<w>x<h>:<path>`).
pub fn WebGpuCanvasHub::region_paths(self : WebGpuCanvasHub) -> Array[String] {
  match self.runtime {
    Some(rt) => rt.region_paths()
    None => []
  }
}

///|
/// Drop `node`'s surface region (the view is going away).
pub fn WebGpuCanvasHub::release(self : WebGpuCanvasHub, node : Int32) -> Unit {
  match self.slots.get(node) {
    Some(s) => {
      match s.canvas {
        Some(c) => c.unconfigure()
        None => ()
      }
      self.slots.remove(node)
    }
    None => ()
  }
  match self.shared {
    Some(shared) => (shared.unbind)(self.surface_id(node))
    None => {
      self.surfaces.sources.remove(node)
      self.surfaces.sizes.remove(node)
    }
  }
}

///|
/// Surface id of `node`'s region: the node id on the hub's own device,
/// `WEBGPU_HUB_SURFACE_BASE` + node on a shared one.
fn WebGpuCanvasHub::surface_id(self : WebGpuCanvasHub, node : Int32) -> Int32 {
  if self.shared is Some(_) {
    WEBGPU_HUB_SURFACE_BASE + node
  } else {
    node
  }
}

///|
/// This hub as the `"webgpu"` batch renderer hosts install on their gpu /
/// canvas views.
pub fn WebGpuCanvasHub::batch_renderer(
  self : WebGpuCanvasHub,
) -> @UiGpu.GpuBatchRenderer {
  {
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { self.label() },
    present: fn(node, surface, px_w, px_h, scale, hdb1) {
      self.present(node, surface, px_w, px_h, scale, hdb1)
    },
    release: fn(node) { self.release(node) },
  }
}

///|
/// Tear down every surface and the device.
pub fn WebGpuCanvasHub::destroy(self : WebGpuCanvasHub) -> Unit {
  for node in self.slots.keys().collect() {
    self.release(node)
  }
  match (self.runtime, self.shared) {
    (Some(rt), None) => rt.destroy()
    _ => ()
  }
  self.runtime = None
  self.device = None
  self.renderer = None
}

///|
/// Offscreen WebGPU HDB1 renderer (headless device): reference renders,
/// pixel tests and benchmarks.
pub struct WebGpuOffscreen {
  priv runtime : @native.WgpuRuntime
  priv device : @gpu.GpuDevice
  /// The renderer (stats in `last`)
  renderer : @UiCanvasWebGPU.CanvasWebGpuRenderer
}

///|
pub fn WebGpuOffscreen::new(
  text~ : &@UiCanvas.CanvasTextRasterizer = @UiCanvas.NoCanvasText::new(),
  backend? : String,
) -> WebGpuOffscreen raise {
  let runtime = @native.WgpuRuntime::headless(backend?)
  let device = runtime.context().device()
  let renderer = @UiCanvasWebGPU.CanvasWebGpuRenderer::new(device, text~)
  { runtime, device, renderer, }
}

///|
pub fn WebGpuOffscreen::label(self : WebGpuOffscreen) -> String {
  webgpu_backend_label(self.device.backend())
}

///|
pub fn WebGpuOffscreen::adapter(self : WebGpuOffscreen) -> String {
  let info = self.device.adapter_info()
  if info.description != "" {
    info.description
  } else {
    info.device
  }
}

///|
/// Render `hdb1` at `width` x `height` DIPs x `scale` and read back
/// premultiplied RGBA8.
pub fn WebGpuOffscreen::render_rgba(
  self : WebGpuOffscreen,
  width : Int32,
  height : Int32,
  hdb1 : Bytes,
  scale~ : Double = 1.0,
) -> Bytes raise {
  self.renderer.render_to_rgba(width, height, hdb1, scale~)
}

///|
pub fn WebGpuOffscreen::destroy(self : WebGpuOffscreen) -> Unit {
  self.runtime.destroy()
}
