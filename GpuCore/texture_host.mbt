///|
/// Backend-neutral texture/font host surface used by games: upload a
/// texture from RGBA bytes, and rasterize a system-font atlas.
/// Implemented by the native `CocosGpu` (CoreText) and the browser
/// `GpuBrowser` (DOM Canvas) backends.

///|
pub(open) trait TextureHost {
  /// Upload straight-alpha RGBA8 pixels as a new texture.
  fn create_texture(Self, Int32, Int32, Bytes) -> @arena.Handle[@render.Texture]
  /// Re-upload straight-alpha RGBA8 pixels into an existing texture
  /// handle (e.g. a video frame source refreshing each tick).
  fn upload_texture(Self, @arena.Handle[@render.Texture], Int32, Int32, Bytes) -> Unit
  /// Rasterize a system-font face: `family`, `size` (DIPs), `weight`
  /// (`"normal"`/`"bold"`/numeric string), `resolution` (supersampling
  /// factor), `chars` (charset to include).
  fn font_face(Self, String, Double, String, Double, String) -> @text.FontFace
  /// Compile and register a custom WGSL program (`uniform_size` bytes of
  /// custom uniforms at binding 4; entry points `vertex_entry` /
  /// `fragment_entry`). Returns the engine shader handle.
  fn register_shader(Self, String, String, Int32, String, String) -> @arena.Handle[
    @render.ShaderDef,
  ]
  /// Upload custom uniform bytes (binding 4) for a registered shader.
  fn set_shader_uniforms(Self, @arena.Handle[@render.ShaderDef], BytesView) -> Unit
  /// Allocate a `STORAGE | COPY_DST` buffer of `size_bytes`, pre-filled.
  fn storage_buffer(Self, Int32, BytesView) -> @gpu.GpuBuffer
  /// Allocate a `UNIFORM | COPY_DST` buffer of `size_bytes`, pre-filled.
  fn uniform_buffer(Self, Int32, BytesView) -> @gpu.GpuBuffer
  /// RGBA8 texture usable as compute storage target and sprite sample:
  /// returns the engine handle and a storage-bindable view.
  fn create_storage_texture(Self, Int32, Int32) -> (
    @arena.Handle[@render.Texture],
    @gpu.GpuTextureView,
  )
  /// Dispatch a compute entry: `bindings` bound at indices 0, 1, ...
  fn dispatch_compute(
    Self,
    String,
    String,
    UInt32,
    UInt32,
    UInt32,
    Array[ComputeBinding],
  ) -> Unit
  /// Rewrite a uniform buffer's contents (per-dispatch compute params).
  fn update_uniform_buffer(Self, @gpu.GpuBuffer, BytesView) -> Unit
}

///|
/// Backend-neutral GPU surface contract for embedded & standalone game hosts.
pub(open) trait GameGpu: TextureHost {
  fn viewport(Self) -> @math.Size
  fn sync_size(Self, Double, Double, Double) -> Unit
  fn submit(Self, @render.RenderPlan) -> Unit
  fn present_frame(Self) -> Unit
  fn gpu_device(Self) -> @gpu.GpuDevice
  fn canvas_context(Self) -> @gpu.GpuCanvasContext
  fn register_external_texture(Self, @gpu.GpuTexture, Int32, Int32) -> @arena.Handle[
    @render.Texture,
  ]
  fn release(Self) -> Unit = _
}

///|
impl GameGpu with fn release(_self) {
  ()
}
