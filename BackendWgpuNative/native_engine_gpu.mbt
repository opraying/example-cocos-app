///|
/// Pure-WebGPU native `GameGpu` backend wrapping `@HostWebGPU.EngineSurfaceHandle`
/// with zero OS/AppKit/UIKit/Win32/Android FFI dependencies.
pub struct NativeEngineGpu {
  priv surface : @HostWebGPU.EngineSurfaceHandle
  priv core : @core.GpuCore
  priv text : &@UiCanvas.CanvasTextRasterizer
  priv mut viewport_pts : @math.Size
}

///|
pub fn NativeEngineGpu::new(
  surface : @HostWebGPU.EngineSurfaceHandle,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  text~ : &@UiCanvas.CanvasTextRasterizer = @UiCanvas.NoCanvasText::new(),
) -> NativeEngineGpu {
  let safe_scale = if scale > 0.0 { scale } else { 1.0 }
  let w_u = px_w.max(1).reinterpret_as_uint()
  let h_u = px_h.max(1).reinterpret_as_uint()
  let core = @core.GpuCore::new_core(
    surface.device(),
    surface.format(),
    w_u,
    h_u,
  )
  {
    surface,
    core,
    text,
    viewport_pts: @math.Size(
      w_u.to_double() / safe_scale,
      h_u.to_double() / safe_scale,
    ),
  }
}

///|
pub fn NativeEngineGpu::viewport(self : NativeEngineGpu) -> @math.Size {
  self.viewport_pts
}

///|
pub fn NativeEngineGpu::sync_size(
  self : NativeEngineGpu,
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
    match self.surface.resize(px_w_i, px_h_i) {
      Ok(_) => ()
      Err(msg) => println("NativeEngineGpu resize failed: \{msg}")
    }
  }
}

///|
pub fn NativeEngineGpu::submit(
  self : NativeEngineGpu,
  plan : @render.RenderPlan,
) -> Unit {
  let (cur_w, cur_h) = self.core.pixel_size()
  if cur_w == 0U || cur_h == 0U {
    return
  }
  try {
    let view = self.surface.canvas_context().get_current_texture_view()
    self.core.submit_to(view, plan)
    ignore(self.surface.present())
    view.release()
  } catch {
    @gpu.GpuError(msg) => println("NativeEngineGpu frame skipped: \{msg}")
  }
}

///|
pub fn NativeEngineGpu::present_frame(self : NativeEngineGpu) -> Unit {
  let (cur_w, cur_h) = self.core.pixel_size()
  if cur_w == 0U || cur_h == 0U {
    return
  }
  ignore(self.surface.present())
}

///|
pub fn NativeEngineGpu::release(self : NativeEngineGpu) -> Unit {
  self.surface.release()
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn create_texture(
  self,
  width,
  height,
  pixels,
) {
  self.core.create_texture(width, height, pixels)
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn upload_texture(
  self,
  handle,
  width,
  height,
  pixels,
) {
  self.core.upload_texture(handle, width, height, pixels)
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn font_face(
  self,
  family,
  size,
  weight,
  resolution,
  chars,
) {
  @core.make_font_face(
    self.text,
    fn(w, h, pixels) { self.core.create_texture(w, h, pixels) },
    family~,
    size~,
    weight~,
    resolution~,
    chars~,
  )
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn register_shader(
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
pub impl @core.TextureHost for NativeEngineGpu with fn set_shader_uniforms(
  self,
  handle,
  data,
) {
  self.core.set_shader_uniforms(handle, data)
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn storage_buffer(
  self,
  size_bytes,
  initial,
) {
  self.core.storage_buffer(size_bytes, initial)
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn uniform_buffer(
  self,
  size_bytes,
  initial,
) {
  self.core.uniform_buffer(size_bytes, initial)
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn create_storage_texture(
  self,
  width,
  height,
) {
  self.core.create_storage_texture(width, height)
}

///|
pub impl @core.TextureHost for NativeEngineGpu with fn dispatch_compute(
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
pub impl @core.TextureHost for NativeEngineGpu with fn update_uniform_buffer(
  self,
  buf,
  data,
) {
  self.core.update_uniform_buffer(buf, data)
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn viewport(self) {
  NativeEngineGpu::viewport(self)
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn sync_size(
  self,
  width_pts,
  height_pts,
  scale,
) {
  NativeEngineGpu::sync_size(self, width_pts, height_pts, scale)
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn submit(self, plan) {
  NativeEngineGpu::submit(self, plan)
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn present_frame(self) {
  NativeEngineGpu::present_frame(self)
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn gpu_device(self) {
  self.surface.device()
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn canvas_context(self) {
  self.surface.canvas_context()
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn register_external_texture(
  self,
  tex,
  width,
  height,
) {
  self.core.register_external_texture(tex, width, height)
}

///|
pub impl @core.GameGpu for NativeEngineGpu with fn release(self) {
  NativeEngineGpu::release(self)
}
