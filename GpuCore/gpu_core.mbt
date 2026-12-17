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

///|
/// Vertex half of the built-in sprite shader: bindings 2 (view uniform)
/// plus the fragment-stage declarations 0/1/3. Custom registered shaders
/// reuse this exact vertex entry so layouts and bindings always match.
pub fn wgsl_vertex_entry() -> String {
  (
    #|struct Uniforms { view: mat4x4<f32>, };
    #|@group(0) @binding(2) var<uniform> u: Uniforms;
    #|@group(0) @binding(0) var tex: texture_2d<f32>;
    #|@group(0) @binding(1) var samp: sampler;
    #|struct AlphaUniforms { alpha_threshold: f32, };
    #|@group(0) @binding(3) var<uniform> u_alpha: AlphaUniforms;
    #|struct VsIn {
    #|  @location(0) pos: vec2<f32>,
    #|  @location(1) uv: vec2<f32>,
    #|  @location(2) color: vec4<f32>,
    #|};
    #|struct VsOut {
    #|  @builtin(position) position: vec4<f32>,
    #|  @location(0) uv: vec2<f32>,
    #|  @location(1) color: vec4<f32>,
    #|};
    #|@vertex
    #|fn vs_main(in: VsIn) -> VsOut {
    #|  var o: VsOut;
    #|  let p = u.view * vec4<f32>(in.pos, 0.0, 1.0);
    #|  o.position = vec4<f32>(p.xy, 0.0, 1.0);
    #|  o.uv = in.uv;
    #|  o.color = in.color;
    #|  return o;
    #|}
  )
}

///|
/// Fragment half of the built-in sprite shader.
pub fn wgsl_sprite_fragment() -> String {
  (
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let c = textureSample(tex, samp, in.uv) * in.color;
    #|  if (u_alpha.alpha_threshold > 0.0 && c.a < u_alpha.alpha_threshold) {
    #|    discard;
    #|  }
    #|  return c;
    #|}
  )
}

///|
/// The full built-in sprite shader.
pub fn wgsl_shader() -> String {
  wgsl_vertex_entry() + "\n" + wgsl_sprite_fragment()
}

///|
/// Alpha-threshold uniform slot stride: WebGPU's default
/// `minUniformBufferOffsetAlignment` (256) for dynamic offsets.
let alpha_slot_bytes : Int32 = 256

///|
/// Distinct alpha thresholds per frame (slot 0 is the "off" value).
let alpha_slots : Int32 = 16

///|
/// Platform-neutral WebGPU core: pipelines, textures, bind groups, and
/// `RenderPlan` submission against any `GpuDevice` + target view.
/// Native (`CocosGpu`, CAMetalLayer) and browser (`GpuBrowser`, DOM
/// canvas) hosts wrap this with their own surface management.
pub struct GpuCore {
  priv device : @gpu.GpuDevice
  priv pipelines : Array[@gpu.GpuRenderPipeline]
  priv bind_group_layout : @gpu.GpuBindGroupLayout
  priv uniform_buf : @gpu.GpuBuffer
  priv samplers : Array[@gpu.GpuSampler]
  priv textures : @arena.Arena[@render.Texture]
  priv gpu_textures : Map[Int32, @gpu.GpuTexture]
  priv bind_groups : Map[String, @gpu.GpuBindGroup]
  priv dummy_view : @gpu.GpuTextureView
  priv mut px_w : UInt32
  priv mut px_h : UInt32
  priv shader : @gpu.GpuShaderModule
  priv pipeline_layout : @gpu.GpuPipelineLayout
  priv vertex_layout : @gpu.VertexBufferLayout
  priv format : @gpu.TextureFormat
  priv alpha_buf : @gpu.GpuBuffer
  priv mut depth_view : @gpu.GpuTextureView?
  priv stencil_pipes : Map[String, @gpu.GpuRenderPipeline]
  priv mut vertex_buf : @gpu.GpuBuffer?
  priv mut vertex_cap : Int32
  priv mut index_buf : @gpu.GpuBuffer?
  priv mut index_cap : Int32
  priv shaders : @arena.Arena[@render.ShaderDef]
  priv shader_entries : Map[Int32, ShaderEntry]
  priv shader_pipes : Map[String, @gpu.GpuRenderPipeline]
  priv shader_bgl : @gpu.GpuBindGroupLayout
  priv shader_layout : @gpu.GpuPipelineLayout
  priv compute_pipes : Map[
    String,
    (@gpu.GpuComputePipeline, @gpu.GpuBindGroupLayout),
  ]
}

///|
/// A registered custom shader program: its WGSL module, entry points,
/// and the custom uniform buffer bound at group 0 binding 4.
priv struct ShaderEntry {
  shader_module : @gpu.GpuShaderModule
  uniform_buf : @gpu.GpuBuffer
  uniform_size : Int32
  vertex_entry : String
  fragment_entry : String
}

///|
/// Depth-stencil state for a pipeline. `mode`: 0=Off, 1=Write
/// (IncrementClamp), 2=Erase (DecrementClamp), 3=Test (Equal/Keep).
/// The stencil compare reference is supplied per-pass via
/// `set_stencil_reference(level)`.
pub fn depth_stencil_state(
  format : @gpu.TextureFormat,
  mode : Int32,
  _level : Int32,
) -> @gpu.DepthStencilState {
  let (compare, pass_op, read_mask, write_mask) = match mode {
    1 =>
      (
        @gpu.CompareFunction::Equal,
        @gpu.StencilOperation::IncrementClamp,
        0xFFU,
        0xFFU,
      )
    2 =>
      (
        @gpu.CompareFunction::Equal,
        @gpu.StencilOperation::DecrementClamp,
        0xFFU,
        0xFFU,
      )
    3 => (@gpu.CompareFunction::Equal, @gpu.StencilOperation::Keep, 0xFFU, 0U)
    _ => (@gpu.CompareFunction::Always, @gpu.StencilOperation::Keep, 0U, 0U)
  }
  let face : @gpu.StencilFaceState = {
    compare,
    fail_op: @gpu.StencilOperation::Keep,
    depth_fail_op: @gpu.StencilOperation::Keep,
    pass_op,
  }
  {
    format,
    depth_write_enabled: false,
    depth_compare: @gpu.CompareFunction::Always,
    stencil_front: face,
    stencil_back: face,
    stencil_read_mask: read_mask,
    stencil_write_mask: write_mask,
    depth_bias: 0,
    depth_bias_slope_scale: 0.0,
    depth_bias_clamp: 0.0,
  }
}

///|
fn make_depth_attachment(
  device : @gpu.GpuDevice,
  w : UInt32,
  h : UInt32,
) -> (@gpu.GpuTexture, @gpu.GpuTextureView) {
  let tex = device.create_texture(
    width=w.max(1U),
    height=h.max(1U),
    format=@gpu.TextureFormat::Depth24PlusStencil8,
    usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT,
    label="cocos2d-depth",
  ) catch {
    @gpu.GpuError(msg) => abort("create depth texture failed: \{msg}")
  }
  let view = tex.create_view() catch {
    @gpu.GpuError(msg) => abort("create depth view failed: \{msg}")
  }
  (tex, view)
}

///|
pub fn blend_index(blend : @render.Blend) -> Int32 {
  match blend {
    Normal => 0
    Additive => 1
    Multiply => 2
    Opaque => 3
  }
}

///|
pub fn filter_index(filter : @render.Filter) -> Int32 {
  match filter {
    Linear => 0
    Nearest => 1
  }
}

///|
fn blend_comp(
  src : @gpu.BlendFactor,
  dst : @gpu.BlendFactor,
) -> @gpu.BlendComponent {
  { src_factor: src, dst_factor: dst, operation: @gpu.BlendOperation::Add, }
}

///|
pub fn blend_state_for(index : Int32) -> @gpu.BlendState? {
  let one_minus_src = @gpu.BlendFactor::OneMinusSrcAlpha
  match index {
    1 =>
      Some({
        color: blend_comp(@gpu.BlendFactor::One, @gpu.BlendFactor::One),
        alpha: blend_comp(@gpu.BlendFactor::One, @gpu.BlendFactor::One),
      })
    2 =>
      Some({
        color: blend_comp(@gpu.BlendFactor::Dst, one_minus_src),
        alpha: blend_comp(@gpu.BlendFactor::DstAlpha, one_minus_src),
      })
    3 => None
    _ =>
      Some({
        color: blend_comp(@gpu.BlendFactor::One, one_minus_src),
        alpha: blend_comp(@gpu.BlendFactor::One, one_minus_src),
      })
  }
}

///|
pub fn GpuCore::new_core(
  device : @gpu.GpuDevice,
  format : @gpu.TextureFormat,
  px_w : UInt32,
  px_h : UInt32,
) -> GpuCore {
  let shader = device.create_shader_module(
    wgsl_shader(),
    label="cocos2d-sprite",
  ) catch {
    @gpu.GpuError(msg) => abort("create_shader_module failed: \{msg}")
  }
  let bind_group_layout = device.create_bind_group_layout(
    [
      {
        binding: 0U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Texture(
          sample_type=@gpu.TextureSampleType::Float,
          view_dimension=@gpu.TextureViewDimension::D2,
          multisampled=false,
        ),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 1U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Sampler(@gpu.SamplerBindingType::Filtering),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 2U,
        visibility: @gpu.SHADER_STAGE_VERTEX,
        layout: @gpu.BindingLayout::Buffer(@gpu.BufferBindingType::Uniform),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 3U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Buffer(@gpu.BufferBindingType::Uniform),
        // Per-draw alpha-threshold slot (see `alpha_slot_bytes`).
        has_dynamic_offset: true,
        min_binding_size: None,
      },
    ],
    label="cocos2d-bgl",
  ) catch {
    @gpu.GpuError(msg) => abort("create_bind_group_layout failed: \{msg}")
  }
  let pipeline_layout = device.create_pipeline_layout(
    [bind_group_layout],
    label="cocos2d-pl",
  ) catch {
    @gpu.GpuError(msg) => abort("create_pipeline_layout failed: \{msg}")
  }
  let shader_bgl = device.create_bind_group_layout(
    [
      {
        binding: 0U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Texture(
          sample_type=@gpu.TextureSampleType::Float,
          view_dimension=@gpu.TextureViewDimension::D2,
          multisampled=false,
        ),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 1U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Sampler(@gpu.SamplerBindingType::Filtering),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 2U,
        visibility: @gpu.SHADER_STAGE_VERTEX,
        layout: @gpu.BindingLayout::Buffer(@gpu.BufferBindingType::Uniform),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 3U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Buffer(@gpu.BufferBindingType::Uniform),
        // Per-draw alpha-threshold slot (see `alpha_slot_bytes`).
        has_dynamic_offset: true,
        min_binding_size: None,
      },
      {
        binding: 4U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: @gpu.BindingLayout::Buffer(@gpu.BufferBindingType::Uniform),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
    ],
    label="cocos2d-bgl-custom",
  ) catch {
    @gpu.GpuError(msg) => abort("create_bind_group_layout failed: \{msg}")
  }
  let shader_layout = device.create_pipeline_layout(
    [shader_bgl],
    label="cocos2d-pl-custom",
  ) catch {
    @gpu.GpuError(msg) => abort("create_pipeline_layout failed: \{msg}")
  }
  let alpha_buf = device.create_buffer(
    size=(alpha_slot_bytes * alpha_slots).to_uint64(),
    usage=@gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
    label="cocos2d-alpha",
  ) catch {
    @gpu.GpuError(msg) => abort("create alpha buffer failed: \{msg}")
  }
  let uniform_buf = device.create_buffer(
    size=64UL,
    usage=@gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
    label="cocos2d-uniforms",
  ) catch {
    @gpu.GpuError(msg) => abort("create uniform buffer failed: \{msg}")
  }
  let vertex_layout : @gpu.VertexBufferLayout = {
    array_stride: 32UL,
    step_mode: @gpu.VertexStepMode::Vertex,
    attributes: [
      {
        format: @gpu.VertexFormat::Float32x2,
        offset: 0UL,
        shader_location: 0U,
      },
      {
        format: @gpu.VertexFormat::Float32x2,
        offset: 8UL,
        shader_location: 1U,
      },
      {
        format: @gpu.VertexFormat::Float32x4,
        offset: 16UL,
        shader_location: 2U,
      },
    ],
  }
  let pipelines : Array[@gpu.GpuRenderPipeline] = []
  for i = 0; i < 4; i = i + 1 {
    let target : @gpu.ColorTargetState = {
      format,
      blend: blend_state_for(i),
      write_mask: @gpu.COLOR_WRITE_ALL,
    }
    let pipe = device.create_render_pipeline(
      layout=pipeline_layout,
      shader,
      vertex_entry_point="vs_main",
      fragment_module=shader,
      fragment_entry_point="fs_main",
      targets=[Some(target)],
      vertex_buffers=[vertex_layout],
      depth_stencil=depth_stencil_state(
        @gpu.TextureFormat::Depth24PlusStencil8,
        0,
        0,
      ),
      label="cocos2d-pipe-\{i}",
    ) catch {
      @gpu.GpuError(msg) => abort("create_render_pipeline \{i} failed: \{msg}")
    }
    pipelines.push(pipe)
  }

  let linear_sampler = device.create_sampler(
    mag_filter=@gpu.FilterMode::Linear,
    min_filter=@gpu.FilterMode::Linear,
    label="cocos2d-linear",
  ) catch {
    @gpu.GpuError(msg) => abort("create_sampler failed: \{msg}")
  }
  let nearest_sampler = device.create_sampler(
    mag_filter=@gpu.FilterMode::Nearest,
    min_filter=@gpu.FilterMode::Nearest,
    label="cocos2d-nearest",
  ) catch {
    @gpu.GpuError(msg) => abort("create_sampler failed: \{msg}")
  }

  // 1x1 white dummy texture for vertex-color-only draws (Material.texture=None).
  let dummy = device.create_texture(
    width=1U,
    height=1U,
    format=@gpu.TextureFormat::RGBA8Unorm,
    usage=@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
    label="cocos2d-dummy",
  ) catch {
    @gpu.GpuError(msg) => abort("create dummy texture failed: \{msg}")
  }
  device.write_texture(dummy, b"\xff\xff\xff\xff"[:], bytes_per_row=4U) catch {
    @gpu.GpuError(msg) => abort("write dummy texture failed: \{msg}")
  }
  let (_, depth_view0) = make_depth_attachment(device, px_w, px_h)
  let dummy_view = dummy.create_view() catch {
    @gpu.GpuError(msg) => abort("dummy create_view failed: \{msg}")
  }

  {
    device,
    pipelines,
    bind_group_layout,
    uniform_buf,
    samplers: [linear_sampler, nearest_sampler],
    textures: @arena.Arena::new(),
    gpu_textures: {},
    bind_groups: {},
    dummy_view,
    px_w,
    px_h,
    shader,
    pipeline_layout,
    vertex_layout,
    format,
    alpha_buf,
    depth_view: Some(depth_view0),
    stencil_pipes: {},
    vertex_buf: None,
    vertex_cap: 0,
    index_buf: None,
    index_cap: 0,
    shaders: @arena.Arena::new(),
    shader_entries: {},
    shader_pipes: {},
    shader_bgl,
    shader_layout,
    compute_pipes: {},
  }
}

///|
fn GpuCore::vertex_buffer_for(
  self : GpuCore,
  needed : Int32,
  bytes : BytesView,
) -> @gpu.GpuBuffer {
  match self.vertex_buf {
    Some(buf) if needed <= self.vertex_cap => {
      buf.write(bytes) catch {
        @gpu.GpuError(msg) => abort("vertex buffer write failed: \{msg}")
      }
      buf
    }
    _ => {
      let cap = needed.max(self.vertex_cap * 2).max(1024)
      let buf = self.device.create_buffer(
        size=(cap * 32).to_uint64(),
        usage=@gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
        label="cocos2d-verts",
      ) catch {
        @gpu.GpuError(msg) => abort("create vertex buffer failed: \{msg}")
      }
      buf.write(bytes) catch {
        @gpu.GpuError(msg) => abort("vertex buffer write failed: \{msg}")
      }
      self.vertex_buf = Some(buf)
      self.vertex_cap = cap
      buf
    }
  }
}

///|
fn GpuCore::index_buffer_for(
  self : GpuCore,
  needed : Int32,
  bytes : BytesView,
) -> @gpu.GpuBuffer {
  match self.index_buf {
    Some(buf) if needed <= self.index_cap => {
      buf.write(bytes) catch {
        @gpu.GpuError(msg) => abort("index buffer write failed: \{msg}")
      }
      buf
    }
    _ => {
      let cap = needed.max(self.index_cap * 2).max(1024)
      let buf = self.device.create_buffer(
        size=(cap * 4).to_uint64(),
        usage=@gpu.BUFFER_USAGE_INDEX | @gpu.BUFFER_USAGE_COPY_DST,
        label="cocos2d-indices",
      ) catch {
        @gpu.GpuError(msg) => abort("create index buffer failed: \{msg}")
      }
      buf.write(bytes) catch {
        @gpu.GpuError(msg) => abort("index buffer write failed: \{msg}")
      }
      self.index_buf = Some(buf)
      self.index_cap = cap
      buf
    }
  }
}

///|
pub fn GpuCore::sync_depth_size(
  self : GpuCore,
  px_w : UInt32,
  px_h : UInt32,
) -> Unit {
  if px_w == self.px_w && px_h == self.px_h {
    return
  }
  match self.depth_view {
    Some(v) => v.release()
    None => ()
  }
  let (_, view) = make_depth_attachment(self.device, px_w, px_h)
  self.depth_view = Some(view)
  self.px_w = px_w
  self.px_h = px_h
}

///|
/// Create a texture from straight-alpha RGBA8 pixels (rows top to bottom),
/// premultiplying on upload — the same contract as upstream's WebGL2
/// backend (`UNPACK_PREMULTIPLY_ALPHA_WEBGL = true`).

///|
/// Insert a 0x0 placeholder texture handle (for async loads whose
/// pixels arrive later via `upload_texture`).
pub fn GpuCore::placeholder_texture(
  self : GpuCore,
) -> @arena.Handle[@render.Texture] {
  self.textures.insert({ width: 0, height: 0, })
}

///|
pub fn GpuCore::create_texture(
  self : GpuCore,
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> @arena.Handle[@render.Texture] {
  let handle = self.textures.insert({ width, height, })
  self.upload_texture(handle, width, height, pixels)
  handle
}

///|
fn premultiply_rgba(pixels : Bytes) -> Bytes {
  Bytes::makei(pixels.length(), i => {
    let a = pixels[i + 3 - i % 4].to_int()
    let v = match i % 4 {
      3 => a
      _ => pixels[i].to_int() * a / 255
    }
    v.to_byte()
  })
}

///|
/// Upload pixels into an existing texture handle (e.g. a placeholder
/// from `placeholder_texture` whose async load just completed).
/// Invalidates cached bind groups for the handle.
pub fn GpuCore::upload_texture(
  self : GpuCore,
  handle : @arena.Handle[@render.Texture],
  width : Int32,
  height : Int32,
  pixels : Bytes,
) -> Unit {
  if self.textures.replace(handle, { width, height, }) {
    let w = width.max(1).reinterpret_as_uint()
    let h = height.max(1).reinterpret_as_uint()
    let tex = self.device.create_texture(
      width=w,
      height=h,
      format=@gpu.TextureFormat::RGBA8Unorm,
      usage=@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
      label="cocos2d-tex-\{handle.index()}",
    ) catch {
      @gpu.GpuError(msg) => abort("create_texture failed: \{msg}")
    }
    let premultiplied = premultiply_rgba(pixels)
    self.device.write_texture(tex, premultiplied[:], bytes_per_row=w * 4U) catch {
      @gpu.GpuError(msg) => abort("write_texture failed: \{msg}")
    }
    self.gpu_textures[handle.index()] = tex
    self.bind_groups.remove("\{handle.index()}|0")
    self.bind_groups.remove("\{handle.index()}|1")
  }
}

///|
pub fn GpuCore::texture(
  self : GpuCore,
  handle : @arena.Handle[@render.Texture],
) -> @render.Texture? {
  self.textures.get(handle)
}

///|

///|
/// Register an externally-owned GPU texture (e.g. a three.mbt render
/// target rendered by another renderer on the same device) for sampling
/// by `@render` plans. The texture must outlive the handle.
pub fn GpuCore::register_external_texture(
  self : GpuCore,
  tex : @gpu.GpuTexture,
  width : Int32,
  height : Int32,
) -> @arena.Handle[@render.Texture] {
  let handle = self.textures.insert({ width, height, })
  self.gpu_textures[handle.index()] = tex
  handle
}

///|
pub fn GpuCore::destroy_texture(
  self : GpuCore,
  handle : @arena.Handle[@render.Texture],
) -> Unit {
  if self.textures.remove(handle) is Some(_) {
    self.gpu_textures.remove(handle.index())
  }
}

///|
fn GpuCore::bind_group_for(
  self : GpuCore,
  texture : @arena.Handle[@render.Texture]?,
  filter : @render.Filter,
) -> @gpu.GpuBindGroup {
  let key = match texture {
    Some(handle) => "\{handle.index()}|\{filter_index(filter)}"
    None => "dummy|\{filter_index(filter)}"
  }
  match self.bind_groups.get(key) {
    Some(bg) => bg
    None => {
      let view = match texture {
        Some(handle) =>
          match self.gpu_textures.get(handle.index()) {
            Some(tex) =>
              tex.create_view() catch {
                @gpu.GpuError(msg) => abort("create_view failed: \{msg}")
              }
            // Stale handle (e.g. mid-rebind): draw with the dummy texture
            // for this frame instead of crashing.
            None => self.dummy_view
          }
        None => self.dummy_view
      }
      let bg = self.device.create_bind_group(
        self.bind_group_layout,
        [
          { binding: 0U, resource: view.as_binding(), },
          {
            binding: 1U,
            resource: self.samplers[filter_index(filter)].as_binding(),
          },
          { binding: 2U, resource: self.uniform_buf.as_binding(), },
          { binding: 3U, resource: self.alpha_buf.as_binding(size=16UL), },
        ],
        label="cocos2d-bg-\{key}",
      ) catch {
        @gpu.GpuError(msg) => abort("create_bind_group failed: \{msg}")
      }
      self.bind_groups[key] = bg
      bg
    }
  }
}

///|
fn GpuCore::stencil_pipeline(
  self : GpuCore,
  mode : Int32,
  level : Int32,
  blend_idx : Int32,
) -> @gpu.GpuRenderPipeline {
  let key = "\{mode}|\{level}|\{blend_idx}"
  match self.stencil_pipes.get(key) {
    Some(p) => p
    None => {
      let target : @gpu.ColorTargetState = {
        format: self.format,
        blend: if mode == 3 {
          blend_state_for(blend_idx)
        } else {
          None
        },
        write_mask: if mode == 3 {
          @gpu.COLOR_WRITE_ALL
        } else {
          0
        },
      }
      let pipe = self.device.create_render_pipeline(
        layout=self.pipeline_layout,
        self.shader,
        vertex_entry_point="vs_main",
        fragment_module=self.shader,
        fragment_entry_point="fs_main",
        targets=[Some(target)],
        vertex_buffers=[self.vertex_layout],
        depth_stencil=depth_stencil_state(
          @gpu.TextureFormat::Depth24PlusStencil8,
          mode,
          level,
        ),
        label="cocos2d-stencil-\{key}",
      ) catch {
        @gpu.GpuError(msg) => abort("create stencil pipeline failed: \{msg}")
      }
      self.stencil_pipes[key] = pipe
      pipe
    }
  }
}

///|
/// Upload one alpha-threshold slot per distinct threshold the plan uses
/// and return the byte offset of each `SetStencil` op's slot (by
/// threshold). Slot 0 is always 0.0 (no alpha test).
///
/// The threshold is per draw section, so it cannot be a single uniform
/// rewritten between draws: `queue.writeBuffer` calls all land before the
/// command buffer executes, so every draw in the frame would see the last
/// value written (0.0 after `SetStencil(Off)`) and stencil writes would
/// cover whole sprite quads instead of their alpha shape. Draws pick their
/// slot with a dynamic offset on binding 3 instead.
fn GpuCore::upload_alpha_slots(
  self : GpuCore,
  ops : Array[@render.GpuOp],
) -> Map[Double, UInt32] {
  let slots : Map[Double, UInt32] = { 0.0: 0U }
  let values : Array[Double] = [0.0]
  for op in ops {
    let t = match op {
      SetStencil(Write(alpha_threshold~, ..)) => alpha_threshold
      SetStencil(Erase(alpha_threshold~, ..)) => alpha_threshold
      _ => continue
    }
    if !slots.contains(t) && values.length() < alpha_slots {
      slots[t] = (values.length() * alpha_slot_bytes).reinterpret_as_uint()
      values.push(t)
    }
  }
  let bw = @gpu.ByteWriter::new(capacity=values.length() * alpha_slot_bytes)
  for v in values {
    bw.put_f32_double(v)
    for _ in 1..<(alpha_slot_bytes / 4) {
      bw.put_f32_double(0.0)
    }
  }
  self.alpha_buf.write(bw.bytes_view()) catch {
    @gpu.GpuError(msg) => println("CocosGpu alpha uniform write failed: \{msg}")
  }
  slots
}

///|
/// Byte offset of the alpha slot for `t` (slot 0 when the plan had more
/// distinct thresholds than `alpha_slots`).
fn alpha_offset_for(slots : Map[Double, UInt32], t : Double) -> UInt32 {
  slots.get(t).unwrap_or(0U)
}

///|
/// Draw a frame: upload the plan's buffers, then replay its ops.

///|

///|
/// Current backing-pixel size.
pub fn GpuCore::pixel_size(self : GpuCore) -> (UInt32, UInt32) {
  (self.px_w, self.px_h)
}

///|
pub fn GpuCore::gpu_device(self : GpuCore) -> @gpu.GpuDevice {
  self.device
}

///|
pub fn GpuCore::submit_to(
  self : GpuCore,
  view : @gpu.GpuTextureView,
  plan : @render.RenderPlan,
) -> Unit {
  if self.px_w == 0U || self.px_h == 0U {
    return
  }
  // Dynamic texture updates (video frames) land before the frame draws.
  // Plans without video visuals carry an empty list: a cheap no-op that
  // pulls no frames (pulling happens engine-side, at draw evaluation).
  for update in plan.texture_updates {
    self.upload_texture(
      update.texture,
      update.width,
      update.height,
      update.pixels,
    )
  }
  try {
    // View matrix uniform (column-major mat4x4).
    let v = plan.view
    let uw = @gpu.ByteWriter::new(capacity=64)
    for
      f in [
        v.a,
        v.b,
        0.0,
        0.0,
        v.c,
        v.d,
        0.0,
        0.0,
        0.0,
        0.0,
        1.0,
        0.0,
        v.tx,
        v.ty,
        0.0,
        1.0,
      ] {
      uw.put_f32_double(f)
    }
    self.uniform_buf.write(uw.bytes_view())

    // Vertex buffer: pos2, uv2, color4 (premultiplied RGBA8 0xAABBGGRR).
    let vw = @gpu.ByteWriter::new(capacity=plan.vertices.length() * 32)
    for vert in plan.vertices {
      vw.put_f32_double(vert.x)
      vw.put_f32_double(vert.y)
      vw.put_f32_double(vert.u)
      vw.put_f32_double(vert.v)
      let c = vert.color
      vw.put_f32_double((c & 0xFFU).to_double() / 255.0)
      vw.put_f32_double(((c >> 8) & 0xFFU).to_double() / 255.0)
      vw.put_f32_double(((c >> 16) & 0xFFU).to_double() / 255.0)
      vw.put_f32_double(((c >> 24) & 0xFFU).to_double() / 255.0)
    }
    let vertex_buf = self.vertex_buffer_for(
      plan.vertices.length(),
      vw.bytes_view(),
    )

    let iw = @gpu.ByteWriter::new(capacity=plan.indices.length() * 4)
    for idx in plan.indices {
      iw.put_u32(idx.reinterpret_as_uint())
    }
    let index_buf = self.index_buffer_for(
      plan.indices.length(),
      iw.bytes_view(),
    )

    let alpha_slots_map = self.upload_alpha_slots(plan.ops)
    let enc = self.device.create_command_encoder()
    let color_attachments = [
      Some(
        @gpu.color_attachment(view, clear={
          r: plan.clear.r,
          g: plan.clear.g,
          b: plan.clear.b,
          a: plan.clear.a,
        }),
      ),
    ]
    let rpass = match self.depth_view {
      Some(dv) =>
        enc.begin_render_pass(
          color_attachments,
          depth_stencil_attachment=@gpu.depth_stencil_attachment(
            dv,
            depth={
              load: @gpu.LoadOp::Clear,
              store: @gpu.StoreOp::Store,
              clear_value: 1.0,
            },
            stencil={
              load: @gpu.LoadOp::Clear,
              store: @gpu.StoreOp::Store,
              clear_value: 0U,
            },
          ),
        )
      None => enc.begin_render_pass(color_attachments)
    }
    rpass.set_vertex_buffer(0U, vertex_buf)
    rpass.set_index_buffer(index_buf, @gpu.IndexFormat::Uint32)
    let mut stencil_mode = 0
    let mut stencil_level = 0
    let mut alpha_offset = 0U
    for op in plan.ops {
      match op {
        Draw(material~, first~, count~) => {
          let pipe = match material.shader {
            Some(sh) =>
              self.custom_pipeline(
                sh,
                blend_index(material.blend),
                stencil_mode,
                stencil_level,
              )
            None =>
              match stencil_mode {
                1 => self.stencil_pipeline(1, stencil_level, 0)
                2 => self.stencil_pipeline(2, stencil_level, 0)
                3 =>
                  self.stencil_pipeline(
                    3,
                    stencil_level,
                    blend_index(material.blend),
                  )
                _ => self.pipelines[blend_index(material.blend)]
              }
          }
          rpass.set_pipeline(pipe)
          rpass.set_bind_group(
            0U,
            match material.shader {
              Some(sh) =>
                self.bind_group_for_shader(
                  material.texture,
                  material.filter,
                  sh,
                )
              None => self.bind_group_for(material.texture, material.filter)
            },
            dynamic_offsets=[alpha_offset],
          )
          rpass.draw_indexed(
            count.max(0).reinterpret_as_uint(),
            first_index=first.max(0).reinterpret_as_uint(),
          )
        }
        SetClip(None) => rpass.set_scissor_rect(0U, 0U, self.px_w, self.px_h)
        SetClip(Some(rect)) => {
          let buffer_size : @math.Size = {
            width: self.px_w.to_double(),
            height: self.px_h.to_double(),
          }
          let (sx, sy, sw, sh) = @render.scissor_pixels(
            plan.view,
            rect,
            buffer_size,
          )
          rpass.set_scissor_rect(
            sx.max(0).reinterpret_as_uint(),
            sy.max(0).reinterpret_as_uint(),
            sw.max(0).reinterpret_as_uint(),
            sh.max(0).reinterpret_as_uint(),
          )
        }
        SetStencil(Off) => {
          stencil_mode = 0
          alpha_offset = 0U
        }
        SetStencil(Write(level~, alpha_threshold~)) => {
          stencil_mode = 1
          stencil_level = level
          alpha_offset = alpha_offset_for(alpha_slots_map, alpha_threshold)
          rpass.set_stencil_reference(level.max(0).reinterpret_as_uint())
        }
        SetStencil(Erase(level~, alpha_threshold~)) => {
          stencil_mode = 2
          stencil_level = level
          alpha_offset = alpha_offset_for(alpha_slots_map, alpha_threshold)
          rpass.set_stencil_reference(level.max(0).reinterpret_as_uint())
        }
        SetStencil(Test(level~)) => {
          stencil_mode = 3
          stencil_level = level
          alpha_offset = 0U
          rpass.set_stencil_reference(level.max(0).reinterpret_as_uint())
        }
      }
    }
    rpass.end()
    ignore(self.device.submit([enc.finish()]))
  } catch {
    @gpu.GpuError(msg) => println("CocosGpu frame skipped: \{msg}")
  }
}

///|
/// Compile and register a custom WGSL shader program. The program must
/// follow the built-in binding convention (0 texture, 1 sampler,
/// 2 view uniform, 3 alpha-threshold uniform) and may declare its own
/// uniforms at binding 4 (`uniform_size` bytes). Entry points default
/// to the built-in names. Returns the engine-side shader handle that
/// goes into `Material.shader` / `Image.shader`.
pub fn GpuCore::register_shader(
  self : GpuCore,
  name : String,
  wgsl : String,
  uniform_size~ : Int32 = 64,
  vertex_entry~ : String = "vs_main",
  fragment_entry~ : String = "fs_main",
) -> @arena.Handle[@render.ShaderDef] {
  let size = uniform_size.max(16)
  let shader_mod = self.device.create_shader_module(wgsl, label=name) catch {
    @gpu.GpuError(msg) => abort("register_shader \{name} failed: \{msg}")
  }
  let buf = self.device.create_buffer(
    size=size.to_uint64(),
    usage=@gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
    label="cocos2d-shader-uniform-\{name}",
  ) catch {
    @gpu.GpuError(msg) => abort("create shader uniform buffer failed: \{msg}")
  }
  let handle = self.shaders.insert({ name, })
  self.shader_entries[handle.index()] = {
    shader_module: shader_mod,
    uniform_buf: buf,
    uniform_size: size,
    vertex_entry,
    fragment_entry,
  }
  handle
}

///|
/// Upload the custom uniform bytes (binding 4) for a registered shader.
pub fn GpuCore::set_shader_uniforms(
  self : GpuCore,
  handle : @arena.Handle[@render.ShaderDef],
  data : BytesView,
) -> Unit {
  match self.shader_entries.get(handle.index()) {
    Some(entry) => {
      let n = data.length().min(entry.uniform_size)
      entry.uniform_buf.write(data[:n]) catch {
        @gpu.GpuError(msg) => println("set_shader_uniforms failed: \{msg}")
      }
    }
    None => ()
  }
}

///|
/// Lazily create (and cache) the pipeline for a registered shader under
/// the given blend/stencil mode. Mirrors the built-in pipeline logic:
/// stencil Write/Erase modes disable color writes; Test keeps blending.
fn GpuCore::custom_pipeline(
  self : GpuCore,
  handle : @arena.Handle[@render.ShaderDef],
  blend_idx : Int32,
  mode : Int32,
  level : Int32,
) -> @gpu.GpuRenderPipeline {
  let key = "\{handle.index()}|\{blend_idx}|\{mode}|\{level}"
  match self.shader_pipes.get(key) {
    Some(p) => p
    None => {
      let entry = match self.shader_entries.get(handle.index()) {
        Some(e) => e
        None => return self.pipelines[blend_idx.max(0).min(3)]
      }
      let stencil_only = mode == 1 || mode == 2
      let target : @gpu.ColorTargetState = {
        format: self.format,
        blend: if stencil_only {
          None
        } else {
          blend_state_for(blend_idx)
        },
        write_mask: if stencil_only {
          0
        } else {
          @gpu.COLOR_WRITE_ALL
        },
      }
      let pipe = self.device.create_render_pipeline(
        layout=self.shader_layout,
        entry.shader_module,
        vertex_entry_point=entry.vertex_entry,
        fragment_module=entry.shader_module,
        fragment_entry_point=entry.fragment_entry,
        targets=[Some(target)],
        vertex_buffers=[self.vertex_layout],
        depth_stencil=depth_stencil_state(
          @gpu.TextureFormat::Depth24PlusStencil8,
          mode,
          level,
        ),
        label="cocos2d-custom-\{key}",
      ) catch {
        @gpu.GpuError(msg) => abort("create custom pipeline failed: \{msg}")
      }
      self.shader_pipes[key] = pipe
      pipe
    }
  }
}

///|
/// Bind group for a custom shader draw: bindings 0-3 as usual, plus the
/// shader's own uniform buffer at binding 4.
fn GpuCore::bind_group_for_shader(
  self : GpuCore,
  texture : @arena.Handle[@render.Texture]?,
  filter : @render.Filter,
  handle : @arena.Handle[@render.ShaderDef],
) -> @gpu.GpuBindGroup {
  match self.shader_entries.get(handle.index()) {
    Some(entry) => {
      let key = match texture {
        Some(h) => "\{h.index()}|\{filter_index(filter)}|s\{handle.index()}"
        None => "dummy|\{filter_index(filter)}|s\{handle.index()}"
      }
      match self.bind_groups.get(key) {
        Some(bg) => bg
        None => {
          let view = match texture {
            Some(h) =>
              match self.gpu_textures.get(h.index()) {
                Some(tex) =>
                  tex.create_view() catch {
                    @gpu.GpuError(msg) => abort("create_view failed: \{msg}")
                  }
                None => self.dummy_view
              }
            None => self.dummy_view
          }
          let bg = self.device.create_bind_group(
            self.shader_bgl,
            [
              { binding: 0U, resource: view.as_binding(), },
              {
                binding: 1U,
                resource: self.samplers[filter_index(filter)].as_binding(),
              },
              { binding: 2U, resource: self.uniform_buf.as_binding(), },
              { binding: 3U, resource: self.alpha_buf.as_binding(size=16UL), },
              { binding: 4U, resource: entry.uniform_buf.as_binding(), },
            ],
            label="cocos2d-bg-\{key}",
          ) catch {
            @gpu.GpuError(msg) => abort("create_bind_group failed: \{msg}")
          }
          self.bind_groups[key] = bg
          bg
        }
      }
    }
    None => self.bind_group_for(texture, filter)
  }
}

///|
/// Pack doubles as little-endian f32s — the usual custom-uniform payload
/// for shaders registered via `register_shader`.
pub fn pack_f32s(values : Array[Double]) -> BytesView {
  let bw = @gpu.ByteWriter::new(capacity=values.length() * 4)
  for v in values {
    bw.put_f32_double(v)
  }
  bw.bytes_view()
}

///|
/// A resource bound at a sequential binding index (0, 1, 2, ...) in a
/// compute dispatch. Reflection via the auto bind-group layout of the
/// compute pipeline must match this order.
pub(all) enum ComputeBinding {
  Storage(@gpu.GpuBuffer)
  Uniform(@gpu.GpuBuffer)
  StorageTexture(@gpu.GpuTextureView)
}

///|
/// Pack `UInt32` values as little-endian bytes (storage-buffer initial
/// data, e.g. Game-of-Life cell grids).
pub fn pack_u32s(values : Array[UInt32]) -> BytesView {
  let bw = @gpu.ByteWriter::new(capacity=values.length() * 4)
  for v in values {
    bw.put_u32(v)
  }
  bw.bytes_view()
}

///|
/// Allocate a storage buffer (`STORAGE | COPY_DST`), pre-filled with
/// as much of `initial` as fits.
pub fn GpuCore::storage_buffer(
  self : GpuCore,
  size_bytes : Int32,
  initial : BytesView,
) -> @gpu.GpuBuffer {
  let buf = self.device.create_buffer(
    size=size_bytes.to_uint64(),
    usage=@gpu.BUFFER_USAGE_STORAGE | @gpu.BUFFER_USAGE_COPY_DST,
    label="cocos2d-storage",
  ) catch {
    @gpu.GpuError(msg) => abort("create storage buffer failed: \{msg}")
  }
  let n = initial.length().min(size_bytes)
  if n > 0 {
    buf.write(initial[:n]) catch {
      @gpu.GpuError(msg) => println("storage buffer init write failed: \{msg}")
    }
  }
  buf
}

///|
/// Allocate a uniform buffer (`UNIFORM | COPY_DST`) for compute
/// params (e.g. the `{width, height}` struct TypeGPU lowering bundles).

///|
/// Rewrite a uniform buffer's contents (e.g. per-dispatch compute params).
pub fn GpuCore::update_uniform_buffer(
  _self : GpuCore,
  buf : @gpu.GpuBuffer,
  data : BytesView,
) -> Unit {
  buf.write(data) catch {
    @gpu.GpuError(msg) => println("uniform buffer update failed: \{msg}")
  }
}

///|
pub fn GpuCore::uniform_buffer(
  self : GpuCore,
  size_bytes : Int32,
  initial : BytesView,
) -> @gpu.GpuBuffer {
  let buf = self.device.create_buffer(
    size=size_bytes.to_uint64(),
    usage=@gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
    label="cocos2d-compute-uniform",
  ) catch {
    @gpu.GpuError(msg) => abort("create uniform buffer failed: \{msg}")
  }
  let n = initial.length().min(size_bytes)
  if n > 0 {
    buf.write(initial[:n]) catch {
      @gpu.GpuError(msg) => println("uniform buffer init write failed: \{msg}")
    }
  }
  buf
}

///|
/// Create an RGBA8 texture usable both as a compute storage target
/// and as a sampled sprite texture. Returns the engine texture handle
/// (for `Image`) and a storage-bindable view. Do not `upload_texture`
/// into it afterwards (that would replace the GPU texture).
pub fn GpuCore::create_storage_texture(
  self : GpuCore,
  width : Int32,
  height : Int32,
) -> (@arena.Handle[@render.Texture], @gpu.GpuTextureView) {
  let tex = self.device.create_texture(
    width=width.max(1).reinterpret_as_uint(),
    height=height.max(1).reinterpret_as_uint(),
    format=@gpu.TextureFormat::RGBA8Unorm,
    usage=@gpu.TEXTURE_USAGE_STORAGE_BINDING |
      @gpu.TEXTURE_USAGE_TEXTURE_BINDING,
    label="cocos2d-storage-tex",
  ) catch {
    @gpu.GpuError(msg) => abort("create storage texture failed: \{msg}")
  }
  let handle = self.textures.insert({ width, height, })
  self.gpu_textures[handle.index()] = tex
  let view = tex.create_view() catch {
    @gpu.GpuError(msg) => abort("create storage view failed: \{msg}")
  }
  (handle, view)
}

///|
/// Dispatch a compute entry point. The pipeline (with auto bind-group
/// layout) is created lazily and cached per (WGSL, entry, binding
/// signature); `bindings` are bound at indices 0, 1, 2, ... in order
/// and must match the shader's `@group(0)` layout.
///
/// WARNING (auto-layout pruning): because the pipeline uses the
/// backend auto layout, bindings the WGSL does not statically
/// reference may be pruned from the reflected layout, while the bind
/// group built here always carries every entry in `bindings`. Keep
/// every declared resource statically reachable from the entry point
/// (or pin the layout with an explicit bind group layout) — a pruned
/// binding surfaces only as a backend validation error at encode
/// time. `opraying/typegpu`'s `create_compute_pipeline2` derives an
/// explicit layout from the fn's storage declarations for callers
/// that need deterministic binding.
pub fn GpuCore::dispatch_compute(
  self : GpuCore,
  wgsl : String,
  entry : String,
  groups_x : UInt32,
  groups_y~ : UInt32 = 1U,
  groups_z~ : UInt32 = 1U,
  bindings : Array[ComputeBinding],
) -> Unit {
  let sig = bindings
    .map(b => {
      match b {
        Storage(_) => "S"
        Uniform(_) => "U"
        StorageTexture(_) => "T"
      }
    })
    .join("")
  let key = entry + "|" + sig + "|" + wgsl
  let (pipe, bgl) = match self.compute_pipes.get(key) {
    Some(v) => v
    None => {
      let shader_mod = self.device.create_shader_module(
        wgsl,
        label="cocos2d-compute-\{entry}",
      ) catch {
        @gpu.GpuError(msg) => abort("compute module \{entry} failed: \{msg}")
      }
      let p = self.device.create_compute_pipeline(
        shader_mod,
        entry_point=entry,
        label="cocos2d-compute-\{entry}",
      ) catch {
        @gpu.GpuError(msg) => abort("compute pipeline \{entry} failed: \{msg}")
      }
      let l = p.get_bind_group_layout(0U) catch {
        @gpu.GpuError(msg) => abort("compute layout \{entry} failed: \{msg}")
      }
      self.compute_pipes[key] = (p, l)
      (p, l)
    }
  }
  try {
    let entries : Array[@gpu.BindGroupEntry] = []
    for i in 0..<bindings.length() {
      let resource = match bindings[i] {
        Storage(b) => b.as_binding()
        Uniform(b) => b.as_binding()
        StorageTexture(v) => v.as_storage_binding()
      }
      entries.push({ binding: i.reinterpret_as_uint(), resource, })
    }
    let bg = self.device.create_bind_group(
      bgl,
      entries,
      label="cocos2d-compute-bg",
    )
    let enc = self.device.create_command_encoder()
    let pass = enc.begin_compute_pass()
    pass.set_pipeline(pipe)
    pass.set_bind_group(0U, bg)
    pass.dispatch_workgroups(groups_x, y=groups_y, z=groups_z)
    pass.end()
    ignore(self.device.submit([enc.finish()]))
  } catch {
    @gpu.GpuError(msg) => println("compute dispatch skipped: \{msg}")
  }
}

///|
/// One word of a mixed scalar uniform payload (compute params).
pub(all) enum ScalarWord {
  I(Int32)
  U(UInt32)
  F(Double)
}

///|
/// Pack mixed scalar words little-endian (`I`/`U` as u32/i32 bits,
/// `F` as f32) — e.g. a compute kernel's bundled uniform params.
pub fn pack_scalar_words(words : Array[ScalarWord]) -> BytesView {
  let bw = @gpu.ByteWriter::new(capacity=words.length() * 4)
  for w in words {
    match w {
      I(v) => bw.put_i32(v)
      U(v) => bw.put_u32(v)
      F(v) => bw.put_f32_double(v)
    }
  }
  bw.bytes_view()
}
