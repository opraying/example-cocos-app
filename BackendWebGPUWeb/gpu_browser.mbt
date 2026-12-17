///|
/// Browser `GpuBrowser` — the Web counterpart of native `CocosGpu`:
/// same `GpuCore` pipelines/submit, driven by the browser WebGPU
/// executor against a DOM `<canvas>`'s `GPUCanvasContext`.
/// Surface registration follows the `HostWebGPUDom` hub pattern
/// (`register_surface_context` + IR `get_canvas_context`).

///|
extern "js" fn bw_canvas_webgpu_context(
  el : @JsRuntime.Any,
  px_w : Int32,
  px_h : Int32,
) -> @JsRuntime.Any =
  #|(el, pw, ph) => {
  #|  if (!el || typeof el.getContext !== "function") return null;
  #|  if (el.width !== pw) el.width = pw;
  #|  if (el.height !== ph) el.height = ph;
  #|  return el.getContext("webgpu") || null;
  #|}

///|
extern "js" fn bw_canvas_resize(
  el : @JsRuntime.Any,
  px_w : Int32,
  px_h : Int32,
) -> Unit =
  #|(el, pw, ph) => {
  #|  if (el && el.width !== pw) el.width = pw;
  #|  if (el && el.height !== ph) el.height = ph;
  #|}

///|
extern "js" fn bw_create_canvas() -> @JsRuntime.Any =
  #|() => {
  #|  const c = document.createElement("canvas");
  #|  c.id = "game";
  #|  c.style.cssText = "position:fixed;inset:0;display:block;width:100vw;height:100vh";
  #|  (document.body || document.documentElement).appendChild(c);
  #|  return c;
  #|}

///|
extern "js" fn bw_window_size(cb : (Double, Double, Double) -> Unit) -> Unit =
  #|(cb) => {
  #|  cb(window.innerWidth, window.innerHeight, window.devicePixelRatio || 1);
  #|}

///|
pub struct GpuBrowser {
  priv ctx : @gpu.GpuContext?
  priv surface_handle : @HostWebGPUDom.DomEngineSurfaceHandle?
  priv dom_el : @Dom.Element?
  priv core : @core.GpuCore
  priv canvas : @gpu.GpuCanvasContext
  priv canvas_el : @JsRuntime.Any
  priv mut viewport_pts : @math.Size
}

///|
/// Create the browser GPU over a DOM canvas element. The executor is
/// obtained asynchronously by the caller
/// (`WebGpuExecutor::request_default_async`).
pub fn GpuBrowser::new(
  executor : @browser.WebGpuExecutor,
  canvas_el : @JsRuntime.Any,
  width_pts : Double,
  height_pts : Double,
  scale~ : Double = 1.0,
) -> GpuBrowser {
  let ctx = @gpu.GpuContext::new(executor)
  let device = ctx.device()
  let format = device.preferred_surface_format(1)
  let safe_scale = if scale > 0.0 { scale } else { 1.0 }
  let px_w = (width_pts * safe_scale + 0.5)
    .to_int()
    .max(1)
    .reinterpret_as_uint()
  let px_h = (height_pts * safe_scale + 0.5)
    .to_int()
    .max(1)
    .reinterpret_as_uint()
  let raw = bw_canvas_webgpu_context(
    canvas_el,
    px_w.reinterpret_as_int(),
    px_h.reinterpret_as_int(),
  )
  let jctx = match @jsgpu.GPUCanvasContext::cast(raw) {
    Some(c) => c
    None => abort("canvas has no WebGPU context (bound to Canvas 2D?)")
  }
  executor.register_surface_context(1, jctx)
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
  canvas.set_alpha_opaque(false) catch {
    @gpu.GpuError(msg) => println("GpuBrowser set_alpha_opaque: \{msg}")
  }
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
    ctx: Some(ctx),
    surface_handle: None,
    dom_el: None,
    core,
    canvas,
    canvas_el,
    viewport_pts: @math.Size(width_pts, height_pts),
  }
}

///|
/// Wrap a shared-device `@HostWebGPUDom.DomEngineSurfaceHandle` as a `GpuBrowser`.
pub fn GpuBrowser::from_surface_handle(
  handle : @HostWebGPUDom.DomEngineSurfaceHandle,
  width_pts : Double,
  height_pts : Double,
  scale~ : Double = 1.0,
) -> GpuBrowser {
  ignore(scale)
  let (px_w, px_h) = handle.pixel_size()
  let el = handle.canvas_element()
  let core = @core.GpuCore::new_core(
    handle.device(),
    handle.format(),
    px_w,
    px_h,
  )
  {
    ctx: None,
    surface_handle: Some(handle),
    dom_el: Some(el),
    core,
    canvas: handle.canvas_context(),
    canvas_el: el.as_any(),
    viewport_pts: @math.Size(width_pts, height_pts),
  }
}

///|
pub fn GpuBrowser::canvas_element(self : GpuBrowser) -> @Dom.Element? {
  self.dom_el
}

///|
pub fn GpuBrowser::viewport(self : GpuBrowser) -> @math.Size {
  self.viewport_pts
}

///|
/// Sync backing size + scale from the window (CSS pixels × DPR).
pub fn GpuBrowser::sync_size(
  self : GpuBrowser,
  width_pts : Double,
  height_pts : Double,
  scale : Double,
) -> Unit {
  let safe_scale = if scale > 0.0 { scale } else { 1.0 }
  let px_w_i = (width_pts * safe_scale + 0.5).to_int().max(1)
  let px_h_i = (height_pts * safe_scale + 0.5).to_int().max(1)
  let px_w = px_w_i.reinterpret_as_uint()
  let px_h = px_h_i.reinterpret_as_uint()
  self.viewport_pts = @math.Size(width_pts, height_pts)
  let (cur_w, cur_h) = self.core.pixel_size()
  let resized = px_w != cur_w || px_h != cur_h
  self.core.sync_depth_size(px_w, px_h)
  if resized {
    match self.surface_handle {
      Some(h) => ignore(h.resize(px_w_i, px_h_i))
      None => {
        bw_canvas_resize(self.canvas_el, px_w_i, px_h_i)
        self.canvas.configure(
          width=px_w,
          height=px_h,
          format=self.core.gpu_device().preferred_surface_format(1),
          usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
        ) catch {
          @gpu.GpuError(msg) =>
            println("GpuBrowser canvas configure failed: \{msg}")
        }
      }
    }
  }
}

///|
pub fn GpuBrowser::create_texture(
  self : GpuBrowser,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> @arena.Handle[@render.Texture] {
  self.core.create_texture(width, height, pixels)
}

///|
pub fn GpuBrowser::upload_texture(
  self : GpuBrowser,
  handle : @arena.Handle[@render.Texture],
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Unit {
  self.core.upload_texture(handle, width, height, pixels)
}

///|
pub fn GpuBrowser::texture(
  self : GpuBrowser,
  handle : @arena.Handle[@render.Texture],
) -> @render.Texture? {
  self.core.texture(handle)
}

///|
pub fn GpuBrowser::destroy_texture(
  self : GpuBrowser,
  handle : @arena.Handle[@render.Texture],
) -> Unit {
  self.core.destroy_texture(handle)
}

///|
pub fn GpuBrowser::system_font(
  self : GpuBrowser,
  family~ : String = "system-ui, sans-serif",
  size~ : Double = 16.0,
  weight~ : String = "normal",
  resolution~ : Double = 3.0,
  chars~ : String = @core.ascii_chars,
) -> @text.FontFace {
  @core.make_font_face(
    @HostWebGPUDom.DomCanvasText::new(),
    fn(w, h, pixels) { self.create_texture(w, h, pixels) },
    family~,
    size~,
    weight~,
    resolution~,
    chars~,
  )
}

///|
pub fn GpuBrowser::present_frame(self : GpuBrowser) -> Unit {
  match self.surface_handle {
    Some(h) => ignore(h.present())
    None =>
      match self.ctx {
        Some(c) => c.present_frame()
        None => ()
      }
  }
}

///|
pub fn GpuBrowser::gpu_device(self : GpuBrowser) -> @gpu.GpuDevice {
  self.core.gpu_device()
}

///|
pub fn GpuBrowser::canvas_context(self : GpuBrowser) -> @gpu.GpuCanvasContext {
  self.canvas
}

///|
pub fn GpuBrowser::register_external_texture(
  self : GpuBrowser,
  tex : @gpu.GpuTexture,
  width : Int32,
  height : Int32,
) -> @arena.Handle[@render.Texture] {
  self.core.register_external_texture(tex, width, height)
}

///|
pub fn GpuBrowser::release(self : GpuBrowser) -> Unit {
  match self.surface_handle {
    Some(h) => h.release()
    None => ()
  }
}

///|
/// Submit a frame. Dynamic texture updates (video frames) are applied
/// by `GpuCore::submit_to` before the plan draws, same as native.
pub fn GpuBrowser::submit(self : GpuBrowser, plan : @render.RenderPlan) -> Unit {
  let (cur_w, cur_h) = self.core.pixel_size()
  if cur_w == 0U || cur_h == 0U {
    return
  }
  try {
    let view = self.canvas.get_current_texture_view()
    self.core.submit_to(view, plan)
    self.present_frame()
  } catch {
    @gpu.GpuError(msg) => println("GpuBrowser frame skipped: \{msg}")
  }
}

///|
pub impl @core.TextureHost for GpuBrowser with fn create_texture(
  self,
  width,
  height,
  pixels,
) {
  GpuBrowser::create_texture(self, width, height, pixels)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn upload_texture(
  self,
  handle,
  width,
  height,
  pixels,
) {
  GpuBrowser::upload_texture(self, handle, width, height, pixels)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn font_face(
  self,
  family,
  size,
  weight,
  resolution,
  chars,
) {
  self.system_font(family~, size~, weight~, resolution~, chars~)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn register_shader(
  self,
  name,
  wgsl,
  uniform_size,
  vertex_entry,
  fragment_entry,
) {
  self.core.register_shader(
    name,
    wgsl,
    uniform_size~,
    vertex_entry~,
    fragment_entry~,
  )
}

///|
pub impl @core.TextureHost for GpuBrowser with fn set_shader_uniforms(
  self,
  handle,
  data,
) {
  self.core.set_shader_uniforms(handle, data)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn storage_buffer(
  self,
  size_bytes,
  initial,
) {
  self.core.storage_buffer(size_bytes, initial)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn uniform_buffer(
  self,
  size_bytes,
  initial,
) {
  self.core.uniform_buffer(size_bytes, initial)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn create_storage_texture(
  self,
  width,
  height,
) {
  self.core.create_storage_texture(width, height)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn dispatch_compute(
  self,
  wgsl,
  entry,
  groups_x,
  groups_y,
  groups_z,
  bindings,
) {
  self.core.dispatch_compute(
    wgsl,
    entry,
    groups_x,
    groups_y~,
    groups_z~,
    bindings,
  )
}

///|
/// Create the fullscreen game `<canvas>` and append it to the page.
pub fn create_canvas() -> @JsRuntime.Any {
  bw_create_canvas()
}

///|
/// Report `(innerWidth, innerHeight, devicePixelRatio)` once.
pub fn window_size(cb : (Double, Double, Double) -> Unit) -> Unit {
  bw_window_size(cb)
}

///|
pub impl @core.TextureHost for GpuBrowser with fn update_uniform_buffer(
  self,
  buf,
  data,
) {
  self.core.update_uniform_buffer(buf, data)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn viewport(self) {
  GpuBrowser::viewport(self)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn sync_size(
  self,
  width_pts,
  height_pts,
  scale,
) {
  GpuBrowser::sync_size(self, width_pts, height_pts, scale)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn submit(self, plan) {
  GpuBrowser::submit(self, plan)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn present_frame(self) {
  GpuBrowser::present_frame(self)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn gpu_device(self) {
  GpuBrowser::gpu_device(self)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn canvas_context(self) {
  GpuBrowser::canvas_context(self)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn register_external_texture(
  self,
  tex,
  width,
  height,
) {
  GpuBrowser::register_external_texture(self, tex, width, height)
}

///|
pub impl @core.GameGpu for GpuBrowser with fn release(self) {
  GpuBrowser::release(self)
}
