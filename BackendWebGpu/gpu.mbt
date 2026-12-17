///|
/// `CocosGpu` — a WebGPU backend for cocos2d.mbt's `RenderPlan`, built on
/// `opraying/webgpu` (native wgpu executor here; the same IR drives the
/// browser `navigator.gpu` executor). It implements the same small
/// contract as upstream's `WebGpu` (WebGL2) and `NativeGpu` (sokol/Metal):
/// `create_texture` / `viewport` / `submit`.
///
/// One WGSL shader replaces upstream's three shader copies (GLSL in the
/// JS backend, GLSL in `web/host.js`, MSL in the sokol stub).
///
/// Stencil masks are implemented with depth-stencil pipeline variants
/// (created lazily per mode/level/blend) plus a per-section
/// alpha-threshold uniform, mirroring upstream's GL/Metal semantics.

///|
/// WebGPU renderer consuming cocos2d `RenderPlan`s on a `CAMetalLayer`.
pub struct CocosGpu {
  priv core : @core.GpuCore
  priv layer : @QuartzCore.CAMetalLayer
  priv mut scale : Double
  priv runtime : @native.WgpuRuntime
  priv canvas : @gpu.GpuCanvasContext
  priv mut viewport_pts : @math.Size
}

///|

///|
/// Create the renderer over `host`'s CAMetalLayer surface.
pub fn CocosGpu::new(host : AppleMetalHost) -> CocosGpu {
  CocosGpu::create(host, host.layer(), host.width_px(), host.height_px(), 2.0)
}

///|
/// Create the renderer over an externally-provided `CAMetalLayer` — e.g.
/// a `ui:custom:gpu` surface handed over by `opraying/ui-host`'s
/// `register_gpu_view` callbacks, where the UI host owns the layer and
/// its lifecycle (ready/resize/destroy) and the caller drives frames.
pub fn CocosGpu::new_with_layer(
  layer : @QuartzCore.CAMetalLayer,
  width_px : UInt32,
  height_px : UInt32,
  scale~ : Double = 2.0,
) -> CocosGpu {
  let host = ExternalMetalHost::new(layer, width_px, height_px, scale~)
  CocosGpu::create(host, layer, width_px, height_px, scale)
}

///|
fn[H : @gpu.GpuSurfaceHost] CocosGpu::create(
  host : H,
  layer : @QuartzCore.CAMetalLayer,
  px_w : UInt32,
  px_h : UInt32,
  scale : Double,
) -> CocosGpu {
  let runtime = @native.WgpuRuntime::new(host) catch {
    err => abort("WgpuRuntime::new failed: \{err}")
  }
  let ctx = runtime.context()
  let device = ctx.device()
  let format = device.preferred_surface_format(1)
  let canvas = device.get_canvas_context(
    1,
    width=px_w,
    height=px_h,
    format~,
    usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
  ) catch {
    @gpu.GpuError(msg) => abort("get_canvas_context failed: \{msg}")
  }
  canvas.set_preserve_drawing_buffer(false)
  canvas.configure(
    width=px_w,
    height=px_h,
    format~,
    usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
  ) catch {
    @gpu.GpuError(msg) => abort("canvas configure failed: \{msg}")
  }
  let core = @core.GpuCore::new_core(device, format, px_w, px_h)
  {
    core,
    layer,
    scale,
    runtime,
    canvas,
    viewport_pts: @math.Size(
      px_w.to_double() / scale.max(0.1),
      px_h.to_double() / scale.max(0.1),
    ),
  }
}

///|
/// The CAMetalLayer to attach to the window's content view.
pub fn CocosGpu::layer(self : CocosGpu) -> @QuartzCore.CAMetalLayer {
  self.layer
}

///|
/// The viewport size in points (CSS-like pixels) — the camera viewport.
pub fn CocosGpu::viewport(self : CocosGpu) -> @math.Size {
  self.viewport_pts
}

///|
/// Sync backing-pixel size + Retina scale from the containing view.
/// Call once per frame before ticking/drawing.
pub fn CocosGpu::sync_size(
  self : CocosGpu,
  width_pts : Double,
  height_pts : Double,
  scale : Double,
) -> Unit {
  let safe_scale = if scale > 0.0 { scale } else { 1.0 }
  let px_w = (width_pts * safe_scale + 0.5)
    .to_int()
    .max(1)
    .reinterpret_as_uint()
  let px_h = (height_pts * safe_scale + 0.5)
    .to_int()
    .max(1)
    .reinterpret_as_uint()
  self.viewport_pts = @math.Size(width_pts, height_pts)
  let (cur_w, cur_h) = self.core.pixel_size()
  let resized = px_w != cur_w || px_h != cur_h
  if resized {
    self.layer.set_drawable_size(
      @CoreFoundation.CGSize::new(px_w.to_double(), px_h.to_double()),
    )
  }
  if (safe_scale - self.scale).abs() > 0.01 {
    self.scale = safe_scale
    self.layer.as_calayer().set_contents_scale(safe_scale)
  }
  self.core.sync_depth_size(px_w, px_h)
  if resized {
    self.canvas.configure(
      width=px_w,
      height=px_h,
      format=self.core.gpu_device().preferred_surface_format(1),
      usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
    ) catch {
      @gpu.GpuError(msg) => println("CocosGpu canvas configure failed: \{msg}")
    }
  }
}

///|
pub fn CocosGpu::create_texture(
  self : CocosGpu,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> @arena.Handle[@render.Texture] {
  self.core.create_texture(width, height, pixels)
}

///|
pub fn CocosGpu::upload_texture(
  self : CocosGpu,
  handle : @arena.Handle[@render.Texture],
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Unit {
  self.core.upload_texture(handle, width, height, pixels)
}

///|
pub fn CocosGpu::texture(
  self : CocosGpu,
  handle : @arena.Handle[@render.Texture],
) -> @render.Texture? {
  self.core.texture(handle)
}

///|
pub fn CocosGpu::destroy_texture(
  self : CocosGpu,
  handle : @arena.Handle[@render.Texture],
) -> Unit {
  self.core.destroy_texture(handle)
}

///|
///|
/// The shared @gpu device (for co-resident renderers like three.mbt).
pub fn CocosGpu::gpu_device(self : CocosGpu) -> @gpu.GpuDevice {
  self.core.gpu_device()
}

///|
/// The surface canvas context, for engines that present directly to
/// the surface instead of submitting a RenderPlan (e.g. three.js
/// components rendering through their own pipeline).
pub fn CocosGpu::canvas_context(self : CocosGpu) -> @gpu.GpuCanvasContext {
  self.canvas
}

///|
/// Present the current canvas frame without submitting a plan (pair
/// with `canvas_context()` direct rendering).
pub fn CocosGpu::present_frame(self : CocosGpu) -> Unit {
  let (cur_w, cur_h) = self.core.pixel_size()
  if cur_w == 0U || cur_h == 0U {
    return
  }
  try {
    self.runtime.end_frame()
  } catch {
    @gpu.GpuError(msg) => println("CocosGpu present skipped: \{msg}")
    _ => println("CocosGpu present skipped: unknown error")
  }
}

///|
/// Register an externally-rendered texture (three.mbt render target)
/// for sampling by plans.
pub fn CocosGpu::register_external_texture(
  self : CocosGpu,
  tex : @gpu.GpuTexture,
  width : Int32,
  height : Int32,
) -> @arena.Handle[@render.Texture] {
  self.core.register_external_texture(tex, width, height)
}

///|
pub fn CocosGpu::submit(self : CocosGpu, plan : @render.RenderPlan) -> Unit {
  let (cur_w, cur_h) = self.core.pixel_size()
  if cur_w == 0U || cur_h == 0U {
    return
  }
  try {
    let view = self.canvas.get_current_texture_view()
    self.core.submit_to(view, plan)
    self.runtime.end_frame()
    view.release()
  } catch {
    @gpu.GpuError(msg) => println("CocosGpu frame skipped: \{msg}")
  }
}
