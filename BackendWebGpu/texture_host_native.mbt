///|
/// Native `TextureHost` implementation for `CocosGpu` (CoreText fonts).

///|
pub impl @core.TextureHost for CocosGpu with fn create_texture(
  self,
  width,
  height,
  pixels,
) {
  CocosGpu::create_texture(self, width, height, pixels)
}

///|
pub impl @core.TextureHost for CocosGpu with fn upload_texture(
  self,
  handle,
  width,
  height,
  pixels,
) {
  CocosGpu::upload_texture(self, handle, width, height, pixels)
}

///|
pub impl @core.TextureHost for CocosGpu with fn font_face(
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
pub impl @core.TextureHost for CocosGpu with fn register_shader(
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
pub impl @core.TextureHost for CocosGpu with fn set_shader_uniforms(
  self,
  handle,
  data,
) {
  self.core.set_shader_uniforms(handle, data)
}

///|
pub impl @core.TextureHost for CocosGpu with fn storage_buffer(
  self,
  size_bytes,
  initial,
) {
  self.core.storage_buffer(size_bytes, initial)
}

///|
pub impl @core.TextureHost for CocosGpu with fn uniform_buffer(
  self,
  size_bytes,
  initial,
) {
  self.core.uniform_buffer(size_bytes, initial)
}

///|
pub impl @core.TextureHost for CocosGpu with fn create_storage_texture(
  self,
  width,
  height,
) {
  self.core.create_storage_texture(width, height)
}

///|
pub impl @core.TextureHost for CocosGpu with fn dispatch_compute(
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
pub impl @core.TextureHost for CocosGpu with fn update_uniform_buffer(
  self,
  buf,
  data,
) {
  self.core.update_uniform_buffer(buf, data)
}

///|
pub impl @core.GameGpu for CocosGpu with fn viewport(self) {
  CocosGpu::viewport(self)
}

///|
pub impl @core.GameGpu for CocosGpu with fn sync_size(
  self,
  width_pts,
  height_pts,
  scale,
) {
  CocosGpu::sync_size(self, width_pts, height_pts, scale)
}

///|
pub impl @core.GameGpu for CocosGpu with fn submit(self, plan) {
  CocosGpu::submit(self, plan)
}

///|
pub impl @core.GameGpu for CocosGpu with fn present_frame(self) {
  CocosGpu::present_frame(self)
}

///|
pub impl @core.GameGpu for CocosGpu with fn gpu_device(self) {
  CocosGpu::gpu_device(self)
}

///|
pub impl @core.GameGpu for CocosGpu with fn canvas_context(self) {
  CocosGpu::canvas_context(self)
}

///|
pub impl @core.GameGpu for CocosGpu with fn register_external_texture(
  self,
  tex,
  width,
  height,
) {
  CocosGpu::register_external_texture(self, tex, width, height)
}
