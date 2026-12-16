///|
/// GPU side of the HDB1 canvas renderer: two pipelines per target format
/// (premultiplied source-over and destination-out for `ClearRect`) over one
/// WGSL module, an instance vertex buffer, a clip-table storage buffer and a
/// uniform buffer that are reused (grown by powers of two) across frames, the
/// R8 glyph atlas texture, and a small cache of bitmap textures.

///|
priv struct PipelinePair {
  draw : @gpu.GpuRenderPipeline
  clear : @gpu.GpuRenderPipeline
}

///|
priv struct CachedImage {
  key : String
  texture : @gpu.GpuTexture
  view : @gpu.GpuTextureView
  group : @gpu.GpuBindGroup
  mut last_used : Int32
}

///|
/// What one `render` did.
#derive(Eq, Debug)
pub(all) struct CanvasRenderStats {
  ops : Int32
  instances : Int32
  draw_calls : Int32
  segments : Int32
  clips : Int32
  glyphs : Int32
  glyphs_rasterized : Int32
  images : Int32
  upload_bytes : Int32
}

///|
/// Portable WebGPU renderer for `"HDB1"` draw batches.
pub struct CanvasWebGpuRenderer {
  priv device : @gpu.GpuDevice
  priv text : &@UiCanvas.CanvasTextRasterizer
  priv module_ : @gpu.GpuShaderModule
  priv bgl0 : @gpu.GpuBindGroupLayout
  priv bgl1 : @gpu.GpuBindGroupLayout
  priv layout : @gpu.GpuPipelineLayout
  priv pipelines : Map[String, PipelinePair]
  priv sampler : @gpu.GpuSampler
  priv uniform : @gpu.GpuBuffer
  priv uniform_bytes : @gpu.ByteWriter
  priv mut instance_buf : @gpu.GpuBuffer
  priv mut instance_cap : Int32
  priv mut clip_buf : @gpu.GpuBuffer
  priv mut clip_cap : Int32
  priv atlas : GlyphAtlas
  priv atlas_max : Int32
  priv mut atlas_tex : @gpu.GpuTexture
  priv mut atlas_view : @gpu.GpuTextureView
  priv mut group0 : @gpu.GpuBindGroup?
  priv dummy_group : @gpu.GpuBindGroup
  priv images : Array[CachedImage]
  priv shapes : CanvasShapeCache
  priv plan : CanvasFramePlan
  priv mut frame : Int32
  priv mut offscreen : (@gpu.GpuTexture, @gpu.GpuTextureView)?
  /// Stats of the last `render`
  mut last : CanvasRenderStats
  /// Frames rendered
  mut frames : Int32
  /// Times the glyph atlas was full at its maximum size and evicted
  mut atlas_evictions : Int32
}

///|
fn empty_stats() -> CanvasRenderStats {
  {
    ops: 0,
    instances: 0,
    draw_calls: 0,
    segments: 0,
    clips: 0,
    glyphs: 0,
    glyphs_rasterized: 0,
    images: 0,
    upload_bytes: 0,
  }
}

///|
fn next_pow2(n : Int32, min : Int32) -> Int32 {
  let mut c = min
  while c < n {
    c = c * 2
  }
  c
}

///|
/// Create the renderer on `device`. `text` shapes and rasterizes glyphs
/// for `DrawText` (`NoCanvasText` skips text); `atlas_size` is the initial
/// R8 glyph atlas edge in texels. A full atlas doubles up to
/// `atlas_max_size`; past that it is cleared and refilled with the glyphs
/// of the frame being drawn.
pub fn CanvasWebGpuRenderer::new(
  device : @gpu.GpuDevice,
  text~ : &@UiCanvas.CanvasTextRasterizer = @UiCanvas.NoCanvasText::new(),
  atlas_size~ : Int32 = 1024,
  atlas_max_size~ : Int32 = 4096,
) -> CanvasWebGpuRenderer raise @gpu.GpuError {
  let module_ = device.create_shader_module(canvas_wgsl(), label="hdb1-canvas")
  let bgl0 = device.create_bind_group_layout(
    [
      {
        binding: 0U,
        visibility: @gpu.SHADER_STAGE_VERTEX | @gpu.SHADER_STAGE_FRAGMENT,
        layout: Buffer(Uniform),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 1U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: Buffer(ReadOnlyStorage),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 2U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: Texture(
          sample_type=Float,
          view_dimension=D2,
          multisampled=false,
        ),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
      {
        binding: 3U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: Sampler(Filtering),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
    ],
    label="hdb1-bgl0",
  )
  let bgl1 = device.create_bind_group_layout(
    [
      {
        binding: 0U,
        visibility: @gpu.SHADER_STAGE_FRAGMENT,
        layout: Texture(
          sample_type=Float,
          view_dimension=D2,
          multisampled=false,
        ),
        has_dynamic_offset: false,
        min_binding_size: None,
      },
    ],
    label="hdb1-bgl1",
  )
  let layout = device.create_pipeline_layout([bgl0, bgl1], label="hdb1-layout")
  let sampler = device.create_sampler(
    address_mode_u=ClampToEdge,
    address_mode_v=ClampToEdge,
    mag_filter=Linear,
    min_filter=Linear,
    label="hdb1-sampler",
  )
  let uniform = device.create_buffer(
    size=16UL,
    usage=@gpu.BUFFER_USAGE_UNIFORM | @gpu.BUFFER_USAGE_COPY_DST,
    label="hdb1-globals",
  )
  let instance_cap = 1024
  let instance_buf = device.create_buffer(
    size=(instance_cap * INSTANCE_BYTES).to_uint64(),
    usage=@gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
    label="hdb1-instances",
  )
  let clip_cap = 64
  let clip_buf = device.create_buffer(
    size=(clip_cap * CLIP_FLOATS * 4).to_uint64(),
    usage=@gpu.BUFFER_USAGE_STORAGE | @gpu.BUFFER_USAGE_COPY_DST,
    label="hdb1-clips",
  )
  let atlas = GlyphAtlas::new(size=atlas_size)
  let atlas_tex = create_atlas_texture(device, atlas.size)
  let atlas_view = atlas_tex.create_view()
  let dummy = device.create_texture(
    width=1U,
    height=1U,
    format=RGBA8Unorm,
    usage=@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
    label="hdb1-dummy-image",
  )
  device.write_texture(dummy, b"\x00\x00\x00\x00"[:], bytes_per_row=4U)
  let dummy_view = dummy.create_view()
  let dummy_group = device.create_bind_group(
    bgl1,
    [{ binding: 0U, resource: dummy_view.as_binding(), }],
    label="hdb1-dummy-group",
  )
  {
    device,
    text,
    module_,
    bgl0,
    bgl1,
    layout,
    pipelines: Map([]),
    sampler,
    uniform,
    uniform_bytes: @gpu.ByteWriter::new(capacity=16),
    instance_buf,
    instance_cap,
    clip_buf,
    clip_cap,
    atlas,
    atlas_max: atlas_max_size.max(atlas.size),
    atlas_tex,
    atlas_view,
    group0: None,
    dummy_group,
    images: [],
    shapes: CanvasShapeCache::new(),
    plan: CanvasFramePlan::new(),
    frame: 0,
    offscreen: None,
    last: empty_stats(),
    frames: 0,
    atlas_evictions: 0,
  }
}

///|
fn create_atlas_texture(
  device : @gpu.GpuDevice,
  size : Int32,
) -> @gpu.GpuTexture raise @gpu.GpuError {
  device.create_texture(
    width=size.reinterpret_as_uint(),
    height=size.reinterpret_as_uint(),
    format=R8Unorm,
    usage=@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
    label="hdb1-glyph-atlas",
  )
}

///|
fn blend_premul() -> @gpu.BlendState {
  {
    color: { src_factor: One, dst_factor: OneMinusSrcAlpha, operation: Add, },
    alpha: { src_factor: One, dst_factor: OneMinusSrcAlpha, operation: Add, },
  }
}

///|
fn blend_dst_out() -> @gpu.BlendState {
  {
    color: { src_factor: Zero, dst_factor: OneMinusSrcAlpha, operation: Add, },
    alpha: { src_factor: Zero, dst_factor: OneMinusSrcAlpha, operation: Add, },
  }
}

///|
fn instance_layout() -> @gpu.VertexBufferLayout {
  let attrs : Array[@gpu.VertexAttribute] = []
  for i in 0..<6 {
    attrs.push({
      format: Float32x4,
      offset: (i * 16).to_uint64(),
      shader_location: i.reinterpret_as_uint(),
    })
  }
  {
    array_stride: INSTANCE_BYTES.to_uint64(),
    step_mode: Instance,
    attributes: attrs,
  }
}

///|
fn CanvasWebGpuRenderer::pipelines_for(
  self : CanvasWebGpuRenderer,
  format : @gpu.TextureFormat,
) -> PipelinePair raise @gpu.GpuError {
  let key = format.name()
  match self.pipelines.get(key) {
    Some(p) => return p
    None => ()
  }
  let make = fn(blend : @gpu.BlendState, label : String) raise @gpu.GpuError {
    self.device.create_render_pipeline(
      layout=self.layout,
      self.module_,
      vertex_entry_point="vs_main",
      fragment_module=self.module_,
      fragment_entry_point="fs_main",
      targets=[
        Some({ format, blend: Some(blend), write_mask: @gpu.COLOR_WRITE_ALL, }),
      ],
      vertex_buffers=[instance_layout()],
      topology=TriangleList,
      label~,
    )
  }
  let pair : PipelinePair = {
    draw: make(blend_premul(), "hdb1-draw-\{key}"),
    clear: make(blend_dst_out(), "hdb1-clear-\{key}"),
  }
  self.pipelines[key] = pair
  pair
}

///|
fn CanvasWebGpuRenderer::ensure_buffers(
  self : CanvasWebGpuRenderer,
  instances : Int32,
  clips : Int32,
) -> Bool raise @gpu.GpuError {
  let mut rebind = false
  if instances > self.instance_cap {
    let cap = next_pow2(instances, self.instance_cap)
    self.instance_buf.destroy()
    self.instance_buf = self.device.create_buffer(
      size=(cap * INSTANCE_BYTES).to_uint64(),
      usage=@gpu.BUFFER_USAGE_VERTEX | @gpu.BUFFER_USAGE_COPY_DST,
      label="hdb1-instances",
    )
    self.instance_cap = cap
  }
  if clips > self.clip_cap {
    let cap = next_pow2(clips, self.clip_cap)
    self.clip_buf.destroy()
    self.clip_buf = self.device.create_buffer(
      size=(cap * CLIP_FLOATS * 4).to_uint64(),
      usage=@gpu.BUFFER_USAGE_STORAGE | @gpu.BUFFER_USAGE_COPY_DST,
      label="hdb1-clips",
    )
    self.clip_cap = cap
    rebind = true
  }
  rebind
}

///|
fn CanvasWebGpuRenderer::group0(
  self : CanvasWebGpuRenderer,
  rebind : Bool,
) -> @gpu.GpuBindGroup raise @gpu.GpuError {
  match self.group0 {
    Some(g) if !rebind => g
    _ => {
      match self.group0 {
        Some(old) => old.release()
        None => ()
      }
      let g = self.device.create_bind_group(
        self.bgl0,
        [
          { binding: 0U, resource: self.uniform.as_binding(), },
          { binding: 1U, resource: self.clip_buf.as_binding(), },
          { binding: 2U, resource: self.atlas_view.as_binding(), },
          { binding: 3U, resource: self.sampler.as_binding(), },
        ],
        label="hdb1-group0",
      )
      self.group0 = Some(g)
      g
    }
  }
}

///|
fn image_key(img : CanvasImage) -> String {
  // FNV-1a over a strided sample plus the length: cheap for large images,
  // exact identity is not required (a stale hit only reuses pixels of an
  // image with identical size and sampled bytes).
  let px = img.pixels
  let n = px.length()
  let step = (n / 4096).max(1)
  let mut h = 0xcbf29ce484222325UL
  let mut i = 0
  while i < n {
    h = (h ^ px[i].to_uint64()) * 0x100000001b3UL
    i += step
  }
  "\{img.width}x\{img.height}:\{n}:\{img.premultiplied}:\{h}"
}

///|
fn CanvasWebGpuRenderer::image_group(
  self : CanvasWebGpuRenderer,
  img : CanvasImage,
) -> (@gpu.GpuBindGroup, Int32) raise @gpu.GpuError {
  let key = image_key(img)
  for c in self.images {
    if c.key == key {
      c.last_used = self.frame
      return (c.group, 0)
    }
  }
  if self.images.length() >= 16 {
    // Evict the least recently used texture.
    let mut victim = 0
    for i in 1..<self.images.length() {
      if self.images[i].last_used < self.images[victim].last_used {
        victim = i
      }
    }
    let old = self.images.remove(victim)
    old.group.release()
    old.view.release()
    old.texture.destroy()
  }
  let texture = self.device.create_texture(
    width=img.width.reinterpret_as_uint(),
    height=img.height.reinterpret_as_uint(),
    format=RGBA8Unorm,
    usage=@gpu.TEXTURE_USAGE_TEXTURE_BINDING | @gpu.TEXTURE_USAGE_COPY_DST,
    label="hdb1-bitmap",
  )
  let bytes = img.width * img.height * 4
  self.device.write_texture(
    texture,
    img.pixels[0:bytes],
    bytes_per_row=(img.width * 4).reinterpret_as_uint(),
    width=img.width.reinterpret_as_uint(),
    height=img.height.reinterpret_as_uint(),
  )
  let view = texture.create_view()
  let group = self.device.create_bind_group(
    self.bgl1,
    [{ binding: 0U, resource: view.as_binding(), }],
    label="hdb1-bitmap-group",
  )
  self.images.push({ key, texture, view, group, last_used: self.frame, })
  (group, bytes)
}

///|
/// Glyph atlas (CPU side) of this renderer.
pub fn CanvasWebGpuRenderer::atlas(self : CanvasWebGpuRenderer) -> GlyphAtlas {
  self.atlas
}

///|
/// The plan of the last frame (tests / diagnostics).
pub fn CanvasWebGpuRenderer::last_plan(
  self : CanvasWebGpuRenderer,
) -> CanvasFramePlan {
  self.plan
}

///|
/// Encode `cmds` (DIPs) into `target` (`px_w` x `px_h` device pixels of
/// `format`) on `encoder`. `clear` clears the target first (`None`
/// keeps its contents). Uploads happen on the queue before the pass.
pub fn CanvasWebGpuRenderer::encode(
  self : CanvasWebGpuRenderer,
  encoder : @gpu.GpuCommandEncoder,
  target : @gpu.GpuTextureView,
  format : @gpu.TextureFormat,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  cmds : Array[@UiCanvas.DrawBatchCmd],
  clear~ : @gpu.Color? = Some({ r: 0.0, g: 0.0, b: 0.0, a: 0.0, }),
) -> CanvasRenderStats raise @gpu.GpuError {
  self.frame += 1
  let raster_before = self.atlas.rasterized
  plan_canvas_frame(
    self.plan,
    cmds,
    px_w,
    px_h,
    scale,
    self.text,
    self.atlas,
    self.shapes,
  )
  let mut rebind_atlas = false
  let mut evicted = false
  while self.atlas.overflowed && !evicted {
    // Atlas full: double it (glyphs keep their slots; planning again
    // recomputes the texture coordinates), or at the maximum evict
    // everything and keep only this frame's glyphs.
    if self.atlas.grow(max_size=self.atlas_max) {
      let tex = create_atlas_texture(self.device, self.atlas.size)
      self.atlas_tex.destroy()
      self.atlas_tex = tex
      self.atlas_view = tex.create_view()
      rebind_atlas = true
    } else {
      self.atlas.reset()
      self.atlas_evictions += 1
      evicted = true
    }
    plan_canvas_frame(
      self.plan,
      cmds,
      px_w,
      px_h,
      scale,
      self.text,
      self.atlas,
      self.shapes,
    )
  }
  let plan = self.plan
  let pipes = self.pipelines_for(format)
  let rebind = self.ensure_buffers(plan.instance_count, plan.clip_count) ||
    rebind_atlas
  let mut upload = 0
  // Globals.
  let ub = self.uniform_bytes
  ub.clear()
  ub.put_f32_double(px_w.to_double())
  ub.put_f32_double(px_h.to_double())
  ub.put_f32_double(scale)
  ub.put_f32_double(0.0)
  self.device.write_buffer(self.uniform, ub.bytes_view())
  if plan.instance_count > 0 {
    self.device.write_buffer(self.instance_buf, plan.instances.bytes_view())
    upload += plan.instances.length()
  }
  self.device.write_buffer(self.clip_buf, plan.clips.bytes_view())
  upload += plan.clips.length()
  match self.atlas.take_dirty_rows() {
    Some((y0, h, rows)) => {
      self.device.write_texture(
        self.atlas_tex,
        rows[:],
        bytes_per_row=self.atlas.size.reinterpret_as_uint(),
        width=self.atlas.size.reinterpret_as_uint(),
        height=h.reinterpret_as_uint(),
        y=y0.reinterpret_as_uint(),
      )
      upload += rows.length()
    }
    None => ()
  }
  let g0 = self.group0(rebind)
  let image_groups : Array[@gpu.GpuBindGroup] = []
  for img in plan.images {
    let (grp, bytes) = self.image_group(img)
    image_groups.push(grp)
    upload += bytes
  }
  let (load, clear_color) = match clear {
    Some(c) => (@gpu.LoadOp::Clear, c)
    None => (@gpu.LoadOp::Load, { r: 0.0, g: 0.0, b: 0.0, a: 0.0, })
  }
  let pass = encoder.begin_render_pass(
    [Some(@gpu.color_attachment(target, load~, clear=clear_color))],
    label="hdb1-canvas",
  )
  let mut draws = 0
  if plan.instance_count > 0 {
    pass.set_vertex_buffer(0U, self.instance_buf)
    pass.set_bind_group(0U, g0)
    let mut cur_pipe : CanvasPipe? = None
    let mut cur_image = -2
    for seg in plan.segments {
      if cur_pipe != Some(seg.pipe) {
        pass.set_pipeline(
          match seg.pipe {
            Draw => pipes.draw
            Clear => pipes.clear
          },
        )
        cur_pipe = Some(seg.pipe)
      }
      if cur_image != seg.image {
        pass.set_bind_group(
          1U,
          if seg.image >= 0 {
            image_groups[seg.image]
          } else {
            self.dummy_group
          },
        )
        cur_image = seg.image
      }
      let sx = seg.scissor_x.clamp(min=0, max=px_w)
      let sy = seg.scissor_y.clamp(min=0, max=px_h)
      let sw = (seg.scissor_x + seg.scissor_w).clamp(min=0, max=px_w) - sx
      let sh = (seg.scissor_y + seg.scissor_h).clamp(min=0, max=px_h) - sy
      if sw <= 0 || sh <= 0 {
        continue
      }
      pass.set_scissor_rect(
        sx.reinterpret_as_uint(),
        sy.reinterpret_as_uint(),
        sw.reinterpret_as_uint(),
        sh.reinterpret_as_uint(),
      )
      pass.draw(
        6U,
        instance_count=seg.count.reinterpret_as_uint(),
        first_instance=seg.first.reinterpret_as_uint(),
      )
      draws += 1
    }
  }
  pass.end()
  let stats : CanvasRenderStats = {
    ops: plan.ops,
    instances: plan.instance_count,
    draw_calls: draws,
    segments: plan.segments.length(),
    clips: plan.clip_count - 1,
    glyphs: plan.glyphs,
    glyphs_rasterized: self.atlas.rasterized - raster_before,
    images: plan.images.length(),
    upload_bytes: upload,
  }
  self.last = stats
  self.frames += 1
  stats
}

///|
/// Decode `hdb1`, encode into `target` and submit.
pub fn CanvasWebGpuRenderer::render(
  self : CanvasWebGpuRenderer,
  target : @gpu.GpuTextureView,
  format : @gpu.TextureFormat,
  px_w : Int32,
  px_h : Int32,
  scale : Double,
  hdb1 : Bytes,
  clear~ : @gpu.Color? = Some({ r: 0.0, g: 0.0, b: 0.0, a: 0.0, }),
) -> CanvasRenderStats raise @gpu.GpuError {
  guard @UiCanvas.draw_batch_decode(hdb1) is Some(cmds) else {
    raise @gpu.GpuError("hdb1: not a valid HDB1 draw batch")
  }
  let encoder = self.device.create_command_encoder(label="hdb1-frame")
  let stats = self.encode(
    encoder,
    target,
    format,
    px_w,
    px_h,
    scale,
    cmds,
    clear~,
  )
  ignore(self.device.submit([encoder.finish()]))
  stats
}

///|
/// Render `hdb1` offscreen at `width` x `height` DIPs x `scale` into an
/// RGBA8 texture (reused while the size is unchanged) and read it back as
/// premultiplied RGBA8 (rows top to bottom).
pub fn CanvasWebGpuRenderer::render_to_rgba(
  self : CanvasWebGpuRenderer,
  width : Int32,
  height : Int32,
  hdb1 : Bytes,
  scale~ : Double = 1.0,
) -> Bytes raise @gpu.GpuError {
  let s = if scale > 0.0 { scale } else { 1.0 }
  let pw = (width.to_double() * s).round().to_int().max(1)
  let ph = (height.to_double() * s).round().to_int().max(1)
  let (tex, view) = match self.offscreen {
    Some((t, v)) if t.width() == pw.reinterpret_as_uint() &&
      t.height() == ph.reinterpret_as_uint() => (t, v)
    other => {
      match other {
        Some((t, v)) => {
          v.release()
          t.destroy()
        }
        None => ()
      }
      let t = self.device.create_texture(
        width=pw.reinterpret_as_uint(),
        height=ph.reinterpret_as_uint(),
        format=RGBA8Unorm,
        usage=@gpu.TEXTURE_USAGE_RENDER_ATTACHMENT | @gpu.TEXTURE_USAGE_COPY_SRC,
        label="hdb1-offscreen",
      )
      let v = t.create_view()
      self.offscreen = Some((t, v))
      (t, v)
    }
  }
  ignore(self.render(view, RGBA8Unorm, pw, ph, s, hdb1))
  self.device.read_texture_rgba8(tex)
}
