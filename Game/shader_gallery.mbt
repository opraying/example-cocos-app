///|
/// Shader Gallery: TypeGPU effects on a 4x3 grid — eleven fragment
/// shaders sharing the engine vertex entry and the `{ t, phase }`
/// binding-4 uniform, plus a compute Game-of-Life tile (TypeGPU
/// compute kernel ping-ponging storage buffers into a storage
/// texture). Effect bodies are the marked functions in
/// `gallery_shaders.mbt`, `dissolve_shader.mbt`, and
/// `life_compute.mbt`, lowered to WGSL at startup via
/// `opraying/typegpu` and registered as custom engine shaders
/// (`Material.shader`).

///|
fn sin(x : Double) -> Double {
  @libm.sin(x)
}

///|
fn cos(x : Double) -> Double {
  @libm.cos(x)
}

///|
fn sqrt(x : Double) -> Double {
  if x <= 0.0 {
    0.0
  } else {
    let mut r = x
    for _ in 0..<10 {
      r = 0.5 * (r + x / r)
    }
    r
  }
}

///|
fn exp(x : Double) -> Double {
  @libm.exp(x)
}

///|
fn abs(x : Double) -> Double {
  x.abs()
}

///|
fn clamp(x : Double, lo : Double, hi : Double) -> Double {
  if x < lo {
    lo
  } else if x > hi {
    hi
  } else {
    x
  }
}

///|
pub struct Vec2f {
  x : Double
  y : Double
}

///|
pub fn Vec2f::Vec2f(x : Double, y : Double) -> Vec2f {
  { x, y, }
}

///|
fn vec2f(x : Double, y : Double) -> Vec2f {
  Vec2f(x, y)
}

///|
/// Host stub for the compute kernel's builtin param (the generator
/// maps the name textually; device side is `vec3<u32>`).
pub struct Vec3u {
  x : UInt32
  y : UInt32
  z : UInt32
}

///|
pub fn Vec3u::Vec3u(x : UInt32, y : UInt32, z : UInt32) -> Vec3u {
  { x, y, z, }
}

///|
/// Host scalar-conversion stubs for the kernel body (device side
/// resolves to WGSL `i32(...)`/`u32(...)` constructors).
fn i32(x : UInt32) -> Int32 {
  x.reinterpret_as_int()
}

///|
fn u32(x : Int32) -> UInt32 {
  x.reinterpret_as_uint()
}

///|
/// Host stub for the generator's storage convention (see
/// life_compute.mbt): the prebuild scans `StorageArray[T]`
/// annotations textually; here it is simply an integer array alias.
pub type StorageArray[T] = Array[T]

///|
/// One gallery tile: a label, the sprite image to show
/// (custom-shader or plain), and the shader handle to animate
/// (`None` for the compute tile, whose texture kernels write).
priv struct Tile {
  label : String
  image : @scene.Image
  shader : @arena.Handle[@render.ShaderDef]?
}

///|
pub let gallery_design : @math.Size = { width: 960, height: 900, }

///|
/// Distortion-revealing test pattern: checker / diagonal stripes /
/// concentric rings / hue gradient quadrants in a white frame.
fn gallery_pixels() -> Bytes {
  @common.rgba(256, 256, (u, v) => {
    let frame = u < 0.03 || u > 0.97 || v < 0.04 || v > 0.96
    if frame {
      @math.Color::rgb8(240, 244, 255)
    } else if u < 0.5 && v < 0.5 {
      let c = ((u * 16.0).to_int() + (v * 16.0).to_int()) % 2
      if c == 0 {
        @math.Color::rgb8(20, 24, 40)
      } else {
        @math.Color::rgb8(245, 245, 245)
      }
    } else if u >= 0.5 && v < 0.5 {
      if sin((u + v) * 40.0) > 0.0 {
        @math.Color::rgb8(230, 60, 180)
      } else {
        @math.Color::rgb8(40, 200, 220)
      }
    } else if u < 0.5 {
      let dx = u - 0.25
      let dy = v - 0.75
      let r = sqrt(dx * dx + dy * dy)
      if fract(r * 10.0) < 0.5 {
        @math.Color::rgb8(245, 150, 40)
      } else {
        @math.Color::rgb8(50, 90, 230)
      }
    } else {
      @common.hsv(u, 0.7, 0.9)
    }
  })
}

///|
/// Fragment entry for source-uv warp effects (fn returns the uv to
/// sample at).
fn warp_frag(fn_name : String) -> String {
  "@fragment\nfn fs_main(in: VsOut) -> @location(0) vec4<f32> {\n" +
  "  let src = " +
  fn_name +
  "(in.uv.x, in.uv.y, u_custom.t);\n" +
  "  return textureSample(tex, samp, src) * in.color;\n}\n"
}

///|
pub fn build_shader_gallery(
  gpu : &@core.TextureHost,
) -> @director.Director[Unit] {
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(gallery_design),
  )
  let s = d.scene
  let _vec3u_zero = Vec3u(0U, 0U, 0U)
  let tex = gpu.create_texture(256, 256, gallery_pixels())
  let label_font = gpu.font_face(
    "system-ui, sans-serif", 15.0, "bold", 3.0, @core.ascii_chars,
  )
  let title_font = gpu.font_face(
    "system-ui, sans-serif", 24.0, "bold", 3.0, @core.ascii_chars,
  )
  let _bg = s.spawn(
    visual=Solid,
    pos=wv(480, 450),
    anchor=wv(0.5, 0.5),
    size=gallery_design,
    color=@math.Color::rgb8(14, 18, 34),
  )
  let _title = title_font.spawn(
    s,
    "Shader Gallery - TypeGPU effects in Cocos",
    pos=wv(480, 876),
    anchor=wv(0.5, 0.5),
    color=@math.Color::rgb8(236, 242, 255),
  )

  let uni_decl = "struct GalleryUniforms { t: f32, phase: f32, };\n@group(0) @binding(4) var<uniform> u_custom : GalleryUniforms;\n"
  let dissolve_frag : String =
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let m = dissolve_mask(in.uv.x, in.uv.y, u_custom.phase);
    #|  if (m < 0.5) {
    #|    discard;
    #|  }
    #|  let c = textureSample(tex, samp, in.uv) * in.color;
    #|  return vec4<f32>(c.rgb * 1.05, c.a);
    #|}
  let radial_frag : String =
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let m = radial_wipe_mask(in.uv.x, in.uv.y, u_custom.phase);
    #|  if (m < 0.02) {
    #|    discard;
    #|  }
    #|  let c = textureSample(tex, samp, in.uv) * in.color;
    #|  return vec4<f32>(c.rgb * (0.35 + 0.65 * m), c.a);
    #|}
  let pixelate_frag : String =
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let src = pixelate_uv(in.uv.x, in.uv.y, u_custom.phase);
    #|  return textureSample(tex, samp, src) * in.color;
    #|}

  let uv_frag : String =
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let src = holt_uv_transform(in.uv.x, in.uv.y, 0.0, 0.0, u_custom.t * 45.0, 1.15, 0.5, 0.5, 1.04);
    #|  return textureSample(tex, samp, src) * in.color;
    #|}
  let bulge_frag : String =
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let src = holt_warp_bulge(in.uv.x, in.uv.y, 0.5, 0.5, sin(u_custom.t * 0.9) * 0.8, 0.55, 1.0, 1.04);
    #|  return textureSample(tex, samp, src) * in.color;
    #|}
  let angular_frag : String =
    #|@fragment
    #|fn fs_main(in: VsOut) -> @location(0) vec4<f32> {
    #|  let m = holt_reveal_angular(in.uv.x, in.uv.y, 1.04, 0.5, 0.5, u_custom.phase * 360.0, 0.0);
    #|  if (m < 0.02) {
    #|    discard;
    #|  }
    #|  let c = textureSample(tex, samp, in.uv) * in.color;
    #|  return vec4<f32>(c.rgb * (0.35 + 0.65 * m), c.a);
    #|}
  let gol_w = 64
  let gol_h = 64
  let cells_init : Array[UInt32] = []
  let gol_rng : Ref[UInt32] = Ref(987654321U)
  for _ in 0..<(gol_w * gol_h) {
    gol_rng.val = gol_rng.val * 1664525U + 1013904223U
    let r = (gol_rng.val >> 16) % 100U
    cells_init.push(if r < 14U { 1U } else { 0U })
  }
  let gol_set = (x : Int32, y : Int32) => cells_init[y * gol_w + x] = 1U
  gol_set(11, 10)
  gol_set(12, 11)
  gol_set(10, 12)
  gol_set(11, 12)
  gol_set(12, 12)
  let cells_zero : Array[UInt32] = []
  for _ in 0..<(gol_w * gol_h) {
    cells_zero.push(0U)
  }
  let cells_a = gpu.storage_buffer(
    gol_w * gol_h * 4,
    @core.pack_u32s(cells_init),
  )
  let cells_b = gpu.storage_buffer(
    gol_w * gol_h * 4,
    @core.pack_u32s(cells_zero),
  )
  let (gol_tex, gol_view) = gpu.create_storage_texture(256, 256)
  let gol_params = gpu.uniform_buffer(16, @core.pack_u32s([64U, 64U]))
  let life_wgsl = @TypeGpu.lower_module([life_compute_life_step_gpu_fn])
  let cells_wgsl : String =
    #|@group(0) @binding(0) var<storage, read> cells: array<u32>;
    #|@group(0) @binding(1) var tex: texture_storage_2d<rgba8unorm, write>;
    #|@compute @workgroup_size(8, 8, 1)
    #|fn cells_to_tex(@builtin(global_invocation_id) gid: vec3<u32>) {
    #|  let cx = gid.x / 4u;
    #|  let cy = gid.y / 4u;
    #|  let alive = cells[cy * 64u + cx];
    #|  var col = vec4<f32>(0.05, 0.06, 0.11, 1.0);
    #|  if (alive == 1u) {
    #|    col = vec4<f32>(0.30, 0.95, 0.55, 1.0);
    #|  }
    #|  textureStore(tex, vec2<i32>(i32(gid.x), i32(gid.y)), col);
    #|}

  // --- Wave pond (compute): damped wave-equation step (Holt kit
  // port, examples/holt_wave_step.mbt) ping-ponging three storage
  // buffers; a Lissajous cursor splashes ripples; the height field
  // is blitted to a storage texture by a glue kernel.
  let wave_size = 64 * 64
  let wave_zeros : Array[Double] = []
  for _ in 0..<wave_size {
    wave_zeros.push(0.0)
  }
  let wave_bufs = [
    gpu.storage_buffer(wave_size * 4, @core.pack_f32s(wave_zeros)),
    gpu.storage_buffer(wave_size * 4, @core.pack_f32s(wave_zeros)),
    gpu.storage_buffer(wave_size * 4, @core.pack_f32s(wave_zeros)),
  ]
  let (wave_tex, wave_view) = gpu.create_storage_texture(256, 256)
  let wave_params = gpu.uniform_buffer(
    64,
    @core.pack_scalar_words([
      @core.ScalarWord::I(64),
      @core.ScalarWord::I(64),
      @core.ScalarWord::F(0.05),
      @core.ScalarWord::F(1.5),
      @core.ScalarWord::F(0.5),
      @core.ScalarWord::F(0.5),
      @core.ScalarWord::F(2.0),
      @core.ScalarWord::F(0.07),
      @core.ScalarWord::F(1.0),
    ]),
  )
  let wave_wgsl = @TypeGpu.lower_module([
    @examples.holt_wave_step_holt_wave_step_gpu_fn,
  ])
  let wave_display_wgsl : String =
    #|@group(0) @binding(0) var<storage, read> wave: array<f32>;
    #|@group(0) @binding(1) var tex: texture_storage_2d<rgba8unorm, write>;
    #|@compute @workgroup_size(8, 8, 1)
    #|fn wave_to_tex(@builtin(global_invocation_id) gid: vec3<u32>) {
    #|  let cx = gid.x / 4u;
    #|  let cy = gid.y / 4u;
    #|  let h = wave[cy * 64u + cx];
    #|  let v = clamp(h * 0.8 + 0.5, 0.0, 1.0);
    #|  let deep = vec3<f32>(0.02, 0.05, 0.12);
    #|  let crest = vec3<f32>(0.25, 0.95, 0.95);
    #|  let col = mix(deep, crest, v);
    #|  textureStore(tex, vec2<i32>(i32(gid.x), i32(gid.y)), vec4<f32>(col, 1.0));
    #|}

  let register = (name : String, frag : String, gen : @TypeGpu.GpuFn) => {
    gpu.register_shader(
      name,
      @core.wgsl_vertex_entry() +
      "\n" +
      uni_decl +
      @TypeGpu.lower_module([gen]) +
      "\n" +
      frag,
      16,
      "vs_main",
      "fs_main",
    )
  }
  let h_dissolve = register(
    "gallery-dissolve", dissolve_frag, dissolve_shader_dissolve_mask_gpu_fn,
  )
  let h_radial = register(
    "gallery-radial", radial_frag, gallery_shaders_radial_wipe_mask_gpu_fn,
  )
  let h_ripple = register(
    "gallery-ripple",
    warp_frag("ripple_uv"),
    gallery_shaders_ripple_uv_gpu_fn,
  )
  let h_swirl = register(
    "gallery-swirl",
    warp_frag("swirl_uv"),
    gallery_shaders_swirl_uv_gpu_fn,
  )
  let h_flag = register(
    "gallery-flag",
    warp_frag("flag_uv"),
    gallery_shaders_flag_uv_gpu_fn,
  )
  let h_mirror = register(
    "gallery-mirror",
    warp_frag("mirror_uv"),
    gallery_shaders_mirror_uv_gpu_fn,
  )
  let h_pixelate = register(
    "gallery-pixelate", pixelate_frag, gallery_shaders_pixelate_uv_gpu_fn,
  )
  let h_uv = register(
    "gallery-uv", uv_frag, @examples.holt_uv_transform_holt_uv_transform_gpu_fn,
  )
  let h_bulge = register(
    "gallery-bulge", bulge_frag, @examples.holt_warp_bulge_holt_warp_bulge_gpu_fn,
  )
  let h_angular = register(
    "gallery-angular", angular_frag, @examples.holt_reveal_angular_holt_reveal_angular_gpu_fn,
  )
  let tiles : Array[Tile] = [
    {
      label: "Cell Dissolve",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_dissolve),
      shader: Some(h_dissolve),
    },
    {
      label: "Radial Wipe",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_radial),
      shader: Some(h_radial),
    },
    {
      label: "Ripple Warp",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_ripple),
      shader: Some(h_ripple),
    },
    {
      label: "Swirl Warp",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_swirl),
      shader: Some(h_swirl),
    },
    {
      label: "Flag Wave",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_flag),
      shader: Some(h_flag),
    },
    {
      label: "Mirror Kaleido",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_mirror),
      shader: Some(h_mirror),
    },
    {
      label: "Pixelate",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_pixelate),
      shader: Some(h_pixelate),
    },
    {
      label: "Game of Life",
      image: @scene.Image(gol_tex, @math.Size(256, 256)),
      shader: None,
    },
    {
      label: "UV Transform",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_uv),
      shader: Some(h_uv),
    },
    {
      label: "Bulge Warp",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_bulge),
      shader: Some(h_bulge),
    },
    {
      label: "Angular Reveal",
      image: @scene.Image(tex, @math.Size(256, 256), shader=h_angular),
      shader: Some(h_angular),
    },
    {
      label: "Wave Pond",
      image: @scene.Image(wave_tex, @math.Size(256, 256)),
      shader: None,
    },
  ]

  let tile_w = 220.0
  let tile_h = 260.0
  for i in 0..<tiles.length() {
    let col = (i % 4).to_double()
    let row = (i / 4).to_double()
    let cx = 126.0 + col * 236.0
    let cy = 726.0 - row * 276.0
    let tile = tiles[i]
    let _card = s.spawn(
      visual=Solid,
      pos=wv(cx, cy),
      anchor=wv(0.5, 0.5),
      size=@math.Size(tile_w, tile_h),
      color=@math.Color::rgb8(26, 32, 52),
    )
    let _img = s.spawn(
      visual=Sprite(tile.image),
      pos=wv(cx, cy - 24),
      size=@math.Size(204, 196),
    )
    let _lbl = label_font.spawn(
      s,
      tile.label,
      pos=wv(cx, cy + 108),
      anchor=wv(0.5, 0.5),
      color=@math.Color::rgb8(214, 226, 255),
    )
  }

  let time = Ref(0.0)
  let gol_front = Ref(true)
  let wave_role = Ref(0)
  let gol_ticks = Ref(0)
  let _sys = d.add_fixed_system(
    dt => {
      time.val = time.val + dt
      let cyc = time.val / 4.0
      let frac = cyc - cyc.to_int().to_double()
      let phase = if frac < 0.5 { frac * 2.0 } else { (1.0 - frac) * 2.0 }
      let packed = @core.pack_f32s([time.val, phase])
      for tile in tiles {
        match tile.shader {
          Some(h) => gpu.set_shader_uniforms(h, packed)
          None => ()
        }
      }
      gol_ticks.val = gol_ticks.val + 1
      if gol_ticks.val % 4 == 0 {
        let (src, dst) = if gol_front.val {
          (cells_a, cells_b)
        } else {
          (cells_b, cells_a)
        }
        gpu.dispatch_compute(life_wgsl, "life_step", 8U, 8U, 1U, [
          @core.ComputeBinding::Storage(src),
          @core.ComputeBinding::Storage(dst),
          @core.ComputeBinding::Uniform(gol_params),
        ])
        gpu.dispatch_compute(cells_wgsl, "cells_to_tex", 32U, 32U, 1U, [
          @core.ComputeBinding::Storage(dst),
          @core.ComputeBinding::StorageTexture(gol_view),
        ])
        gol_front.val = !gol_front.val
      }
      if gol_ticks.val % 2 == 0 {
        let wt = time.val
        let wcx = 0.5 + 0.28 * sin(wt * 0.6)
        let wcy = 0.5 + 0.28 * sin(wt * 0.9 + 1.7)
        gpu.update_uniform_buffer(
          wave_params,
          @core.pack_scalar_words([
            @core.ScalarWord::I(64),
            @core.ScalarWord::I(64),
            @core.ScalarWord::F(0.05),
            @core.ScalarWord::F(1.5),
            @core.ScalarWord::F(wcx),
            @core.ScalarWord::F(wcy),
            @core.ScalarWord::F(2.0),
            @core.ScalarWord::F(0.07),
            @core.ScalarWord::F(1.0),
          ]),
        )
        let wrole = wave_role.val
        let wprev = wave_bufs[wrole]
        let wcurr = wave_bufs[(wrole + 1) % 3]
        let wnext = wave_bufs[(wrole + 2) % 3]
        gpu.dispatch_compute(wave_wgsl, "holt_wave_step", 8U, 8U, 1U, [
          @core.ComputeBinding::Storage(wprev),
          @core.ComputeBinding::Storage(wcurr),
          @core.ComputeBinding::Storage(wnext),
          @core.ComputeBinding::Uniform(wave_params),
        ])
        gpu.dispatch_compute(wave_display_wgsl, "wave_to_tex", 32U, 32U, 1U, [
          @core.ComputeBinding::Storage(wnext),
          @core.ComputeBinding::StorageTexture(wave_view),
        ])
        wave_role.val = (wrole + 1) % 3
      }
    },
    global=true,
  )
  d
}
