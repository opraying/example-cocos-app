///|
/// Aurora Lamp Configurator: a production-shaped three.js product
/// viewer (the three x caps x TypeGPU showcase). The embedded GLB
/// lamp (`configurator_fixture.mbt`) sits on a pedestal in a studio
/// whose reflections come from the embedded equirect PNG
/// (`configurator_env_fixture.mbt`) baked through PMREM; a key
/// directional light casts shadows, a rim point light follows the
/// selected colour temperature, bloom finishes the frame, and a
/// 600-particle halo orbits the bulb — its instance matrices are
/// written every frame by a TypeGPU compute kernel (see
/// `configurator_halo_gpu_fn`) dispatched on the shared `@gpu`
/// device and injected zero-copy into three's `InstancedMesh`
/// (the phase-16 smoke pattern in three.mbt).
///
/// Interaction (Director input, fed by the UiPlayground page and
/// the standalone macOS host alike): keys `1`-`4` switch finishes,
/// `5` cycles light temperature, `Space` toggles auto-rotate, `R`
/// resets the orbit view, `Esc` returns to the menu (host harness).
/// The page overlay status button cycles finishes as well.
/// Finish switches click through the optional caps audio driver.

///|
pub struct ConfiguratorState {
  finish : Ref[Int32]
  temp : Ref[Int32]
  auto_rotate : Ref[Bool]
}

let configurator_finish_names : Array[String] = [
  "Aurora Pearl", "Midnight Graphite", "Ember Copper", "Sage Velvet",
]

let configurator_temp_names : Array[String] = [
  "Warm 2700K", "Neutral 4000K", "Daylight 6500K",
]

///|
/// One-line overlay status for the current configurator state
/// (finish, temperature, auto-rotate) — the clickable status
/// button on the page shows exactly this.
pub fn configurator_status_label(state : ConfiguratorState) -> String {
  let finish = configurator_finish_names[state.finish.val]
  let temp = configurator_temp_names[state.temp.val]
  let spin = if state.auto_rotate.val { "auto-rotate on" } else { "auto-rotate off" }
  finish + " · " + temp + " · " + spin + " · keys 1-4 finishes, 5 temp, Space spin, R reset"
}

///|
/// Finish table: index -> (shade rgb, shade roughness, shade
/// metalness, clearcoat, clearcoat roughness, metal rgb, metal
/// roughness, metal metalness).
fn configurator_finish_params(
  index : Int32,
) -> ((Double, Double, Double), Double, Double, Double, Double, (Double, Double, Double), Double, Double) {
  if index == 1 {
    ((0.08, 0.09, 0.11), 0.42, 0.35, 0.6, 0.18, (0.25, 0.26, 0.28), 0.35, 0.9)
  } else if index == 2 {
    ((0.72, 0.32, 0.14), 0.38, 0.85, 0.4, 0.25, (0.8, 0.45, 0.25), 0.3, 1.0)
  } else if index == 3 {
    ((0.35, 0.52, 0.42), 0.85, 0.0, 0.0, 0.4, (0.85, 0.65, 0.3), 0.35, 1.0)
  } else {
    ((0.85, 0.82, 0.78), 0.35, 0.05, 0.9, 0.12, (0.8, 0.8, 0.82), 0.25, 1.0)
  }
}

///|
/// Temperature table: index -> (rim rgb, bulb emissive rgb,
/// bulb emissive intensity).
fn configurator_temp_params(
  index : Int32,
) -> ((Double, Double, Double), (Double, Double, Double), Double) {
  if index == 1 {
    ((1.0, 0.85, 0.62), (1.0, 0.8, 0.55), 1.8)
  } else if index == 2 {
    ((0.85, 0.9, 1.0), (0.85, 0.92, 1.0), 1.5)
  } else {
    ((1.0, 0.62, 0.3), (1.0, 0.55, 0.22), 2.2)
  }
}

///|
#cfg(target="native")
fn configurator_parse_lamp() -> @three.Object3D {
  let bytes = aurora_lamp_glb()
  let data = @three.JsValue::ArrV(
    bytes.to_array().map(b => @three.JsValue::NumV(b.to_int().to_double())),
  )
  let parsed : Ref[@gltf_loaders.GLTFResult?] = { val: None, }
  let parse_error : Ref[String?] = { val: Some("pending"), }
  ignore(
    @gltf_loaders.GLTFLoader::new().parse(
      data,
      "",
      result => {
        parsed.val = Some(result)
        parse_error.val = None
      },
    ),
  )
  match parse_error.val {
    Some("pending") => abort("configurator: lamp GLB parse did not settle")
    Some(err) => abort("configurator: lamp GLB parse failed: " + err)
    None => ()
  }
  match parsed.val {
    Some(result) =>
      match result.scene {
        Some(scene) => scene
        None => abort("configurator: lamp GLB has no scene")
      }
    None => abort("configurator: lamp GLB parse produced no result")
  }
}

///|
/// Decode the embedded studio equirect PNG through three's
/// `ImageLoader` path (blob URL -> the registered host ImageIO
/// decoder, or the in-engine PNG decoder when none is registered),
/// tagged `EquirectangularReflectionMapping` for PMREM.
#cfg(target="native")
fn configurator_env_texture() -> @three.Texture {
  let bytes = aurora_studio_env_png()
  let blob : Map[String, @three.JsValue] = Map([])
  blob["__bytes"] = @three.JsValue::ArrV(
    bytes.to_array().map(b => @three.JsValue::NumV(b.to_int().to_double())),
  )
  blob["type"] = @three.JsValue::StrV("image/png")
  blob["size"] = @three.JsValue::NumV(bytes.length().to_double())
  let url = @loaders3.js_create_object_url(@three.JsValue::ObjV(blob))
  let loaded : Ref[@three.JsValue?] = { val: None, }
  let load_error : Ref[String?] = { val: Some("pending"), }
  ignore(
    @loaders3.ImageLoader::new().load(
      url,
      on_load=image => {
        loaded.val = Some(image)
        load_error.val = None
      },
      on_error=e => {
        let message = e.get("message")
        if message.is_undefined() {
          load_error.val = Some("unknown error")
        } else {
          let text : String = message.cast()
          load_error.val = Some(text)
        }
      },
    ),
  )
  match load_error.val {
    Some("pending") => abort("configurator: env PNG load did not settle")
    Some(err) => abort("configurator: env PNG load failed: " + err)
    None => ()
  }
  match loaded.val {
    Some(image) => {
      let texture = @three.Texture::new(
        image=@three.TextureImage::from_js(image),
        mapping=@three.EquirectangularReflectionMapping,
      )
      texture.color_space = @three.SRGBColorSpace
      texture.set_needs_update(true)
      texture
    }
    None => abort("configurator: env PNG produced no image")
  }
}

// --- TypeGPU halo kernel ---------------------------------------------
//
// One invocation per particle. Seeds are a flat `array<f32>`
// (angle0, radius, speed, phase per particle); the kernel writes a
// scaled translation `mat4x4` per particle into the storage buffer
// that three samples as the InstancedMesh `instanceMatrix`. The
// `time` uniform (the only non-builtin param, bundled by the
// TypeGPU lowering into a uniform struct) is rewritten per frame.

let configurator_halo_count : Int32 = 600

///|
/// Deterministic per-particle seed: `(angle0, radius, speed, phase)`.
/// Fractions of golden-ratio multiples keep the halo irregular
/// without an RNG (same seeds every run, CPU fallback agrees).
fn configurator_halo_seed(i : Int32) -> (Double, Double, Double, Double) {
  let frac = (x : Double) => x - x.floor()
  let fi = i.to_double()
  let angle = frac(fi * 0.61803398875) * @libm.PI * 2.0
  let radius = 0.62 + frac(fi * 0.75487766625) * 0.85
  let mut speed = 0.25 + frac(fi * 0.31830988618) * 0.75
  if i % 3 == 0 {
    speed = -speed
  }
  let phase = frac(fi * 0.56984029099) * @libm.PI * 2.0
  (angle, radius, speed, phase)
}

///|
/// CPU mirror of the halo kernel math (fallback path only):
/// position + uniform scale for one seed at `time`.
fn configurator_halo_position(
  seed : (Double, Double, Double, Double),
  time : Double,
) -> (Double, Double, Double, Double) {
  let (a0, radius, speed, phase) = seed
  let ang = a0 + time * speed
  let x = @libm.cos(ang) * radius
  let z = @libm.sin(ang) * radius
  let y = 1.32 + @libm.sin(phase) * 0.42 + @libm.sin(time * 0.7 + phase) * 0.12
  let s = 0.55 + 0.3 * @libm.sin(time * 1.7 + phase)
  (x, y, z, s)
}

///|
fn halo_var(name : String) -> @TypeGpu.Expr {
  @TypeGpu.Expr::Var(name)
}

///|
fn halo_num(text : String) -> @TypeGpu.Expr {
  @TypeGpu.Expr::Num(text)
}

///|
fn halo_call(name : String, args : Array[@TypeGpu.Expr]) -> @TypeGpu.Expr {
  @TypeGpu.Expr::Call(name, args)
}

///|
fn halo_seed_at(i : @TypeGpu.Expr, slot : String) -> @TypeGpu.Expr {
  @TypeGpu.Expr::Index(
    halo_var("seeds"),
    @TypeGpu.Expr::Bin(
      @TypeGpu.BinOp::Add,
      @TypeGpu.Expr::Bin(@TypeGpu.BinOp::Mul, halo_num("4"), i),
      halo_num(slot),
    ),
  )
}

///|
/// The halo compute kernel as a TypeGPU `GpuFn` (hand-authored AST,
/// the same form the `.mbtx` prebuild generator emits; lowered to
/// WGSL via `to_wgsl()` and dispatched on the shared `@gpu` device).
fn configurator_halo_gpu_fn() -> @TypeGpu.GpuFn {
  @TypeGpu.GpuFn::new(
    "halo_step",
    params=[
      { name: "gid", ty: @TypeGpu.WgslType::Vec3u, },
      { name: "time", ty: @TypeGpu.WgslType::F32, },
    ],
    ret=None,
    entry=@TypeGpu.EntryKind::Compute(64, 1, 1),
    body=@TypeGpu.Stmt::Block([
      @TypeGpu.Stmt::Let(
        "i",
        false,
        halo_call("i32", [@TypeGpu.Expr::Member(halo_var("gid"), "x")]),
      ),
      @TypeGpu.Stmt::If(
        @TypeGpu.Expr::Bin(
          @TypeGpu.BinOp::Lt,
          halo_var("i"),
          halo_num("600"),
        ),
        @TypeGpu.Stmt::Block([
          @TypeGpu.Stmt::Let("a0", false, halo_seed_at(halo_var("i"), "0")),
          @TypeGpu.Stmt::Let("radius", false, halo_seed_at(halo_var("i"), "1")),
          @TypeGpu.Stmt::Let("speed", false, halo_seed_at(halo_var("i"), "2")),
          @TypeGpu.Stmt::Let("phase", false, halo_seed_at(halo_var("i"), "3")),
          @TypeGpu.Stmt::Let(
            "ang",
            false,
            @TypeGpu.Expr::Bin(
              @TypeGpu.BinOp::Add,
              halo_var("a0"),
              @TypeGpu.Expr::Bin(
                @TypeGpu.BinOp::Mul,
                halo_var("time"),
                halo_var("speed"),
              ),
            ),
          ),
          @TypeGpu.Stmt::Let(
            "x",
            false,
            @TypeGpu.Expr::Bin(
              @TypeGpu.BinOp::Mul,
              halo_call("cos", [halo_var("ang")]),
              halo_var("radius"),
            ),
          ),
          @TypeGpu.Stmt::Let(
            "z",
            false,
            @TypeGpu.Expr::Bin(
              @TypeGpu.BinOp::Mul,
              halo_call("sin", [halo_var("ang")]),
              halo_var("radius"),
            ),
          ),
          @TypeGpu.Stmt::Let(
            "y",
            false,
            @TypeGpu.Expr::Bin(
              @TypeGpu.BinOp::Add,
              @TypeGpu.Expr::Bin(
                @TypeGpu.BinOp::Add,
                halo_num("1.32"),
                @TypeGpu.Expr::Bin(
                  @TypeGpu.BinOp::Mul,
                  halo_call("sin", [halo_var("phase")]),
                  halo_num("0.42"),
                ),
              ),
              @TypeGpu.Expr::Bin(
                @TypeGpu.BinOp::Mul,
                halo_call(
                  "sin",
                  [
                    @TypeGpu.Expr::Bin(
                      @TypeGpu.BinOp::Add,
                      @TypeGpu.Expr::Bin(
                        @TypeGpu.BinOp::Mul,
                        halo_var("time"),
                        halo_num("0.7"),
                      ),
                      halo_var("phase"),
                    ),
                  ],
                ),
                halo_num("0.12"),
              ),
            ),
          ),
          @TypeGpu.Stmt::Let(
            "sc",
            false,
            @TypeGpu.Expr::Bin(
              @TypeGpu.BinOp::Add,
              halo_num("0.55"),
              @TypeGpu.Expr::Bin(
                @TypeGpu.BinOp::Mul,
                halo_call(
                  "sin",
                  [
                    @TypeGpu.Expr::Bin(
                      @TypeGpu.BinOp::Add,
                      @TypeGpu.Expr::Bin(
                        @TypeGpu.BinOp::Mul,
                        halo_var("time"),
                        halo_num("1.7"),
                      ),
                      halo_var("phase"),
                    ),
                  ],
                ),
                halo_num("0.3"),
              ),
            ),
          ),
          @TypeGpu.Stmt::Assign(
            @TypeGpu.Expr::Index(halo_var("mats"), halo_var("i")),
            "=",
            halo_call(
              "mat4x4<f32>",
              [
                halo_call(
                  "vec4<f32>",
                  [halo_var("sc"), halo_num("0.0"), halo_num("0.0"), halo_num("0.0")],
                ),
                halo_call(
                  "vec4<f32>",
                  [
                    halo_num("0.0"),
                    halo_var("sc"),
                    halo_num("0.0"),
                    halo_num("0.0"),
                  ],
                ),
                halo_call(
                  "vec4<f32>",
                  [
                    halo_num("0.0"),
                    halo_num("0.0"),
                    halo_var("sc"),
                    halo_num("0.0"),
                  ],
                ),
                halo_call(
                  "vec4<f32>",
                  [
                    halo_var("x"),
                    halo_var("y"),
                    halo_var("z"),
                    halo_num("1.32"),
                  ],
                ),
              ],
            ),
          ),
        ]),
        None,
      ),
    ]),
    externals={
      "sin": @TypeGpu.External::FnRef("sin"),
      "cos": @TypeGpu.External::FnRef("cos"),
      "i32": @TypeGpu.External::FnRef("i32"),
      "vec4<f32>": @TypeGpu.External::FnRef("vec4<f32>"),
      "mat4x4<f32>": @TypeGpu.External::FnRef("mat4x4<f32>"),
    },
    storage=[
      ("seeds", @TypeGpu.WgslType::F32),
      ("mats", @TypeGpu.WgslType::Mat4f),
    ],
  )
}

///|
priv struct ConfiguratorHalo {
  device : @gpu.GPUDevice
  pipeline : @gpu.GPUComputePipeline
  bind_group : @gpu.GPUBindGroup
  uniform_buf : @gpu.GPUBuffer
  mats_buf : @gpu.GPUBuffer
  instance_attr : @three.BufferAttribute
  seeds : Array[(Double, Double, Double, Double)]
  /// Real compute path is taken whenever this is true (the default);
  /// the CPU fallback (`configurator_halo_cpu_step`) only runs when
  /// a caller explicitly disables it — see that fn's note.
  use_compute : Ref[Bool]
}

///|
#cfg(target="native")
fn configurator_make_halo(
  gpu : @gpu_backend.CocosGpu,
  scene : @three.Object3D,
) -> ConfiguratorHalo {
  let device = @gpu.GPUDevice::from_native(gpu.gpu_device())
  let count = configurator_halo_count
  let seeds : Array[(Double, Double, Double, Double)] = []
  let seed_data : Array[Double] = []
  for i in 0..<count {
    let seed = configurator_halo_seed(i)
    seeds.push(seed)
    let (a0, radius, speed, phase) = seed
    seed_data.push(a0)
    seed_data.push(radius)
    seed_data.push(speed)
    seed_data.push(phase)
  }
  let seeds_buf = device.create_buffer(
    @gpu.GPUBufferDescriptor::new(
      label="aurora-halo-seeds",
      size=count * 16,
      usage=@gpu.GPU_BUFFER_USAGE_STORAGE | @gpu.GPU_BUFFER_USAGE_COPY_DST,
    ),
  )
  device.queue().write_buffer(
    seeds_buf,
    0,
    @three.TypedArray::float32(seed_data),
    data_offset=0,
  )
  let mats_buf = device.create_buffer(
    @gpu.GPUBufferDescriptor::new(
      label="aurora-halo-mats",
      size=count * 64,
      usage=@gpu.GPU_BUFFER_USAGE_STORAGE |
        @gpu.GPU_BUFFER_USAGE_VERTEX |
        @gpu.GPU_BUFFER_USAGE_COPY_SRC |
        @gpu.GPU_BUFFER_USAGE_COPY_DST,
    ),
  )
  let uniform_buf = device.create_buffer(
    @gpu.GPUBufferDescriptor::new(
      label="aurora-halo-uniforms",
      size=16,
      usage=@gpu.GPU_BUFFER_USAGE_UNIFORM | @gpu.GPU_BUFFER_USAGE_COPY_DST,
    ),
  )
  let wgsl = configurator_halo_gpu_fn().to_wgsl()
  let shader = device.create_shader_module(
    @gpu.GPUShaderModuleDescriptor::new(label="aurora-halo", code=wgsl),
  )
  let pipeline = device.create_compute_pipeline(
    @gpu.GPUComputePipelineDescriptor::new(
      label="aurora-halo",
      layout=@gpu.GPUPipelineLayoutOrAuto::Auto,
      compute=@gpu.GPUProgrammableStage::new(
        module_=shader,
        entry_point="halo_step",
      ),
    ),
  )
  let bind_group = device.create_bind_group(
    @gpu.GPUBindGroupDescriptor::new(
      label="aurora-halo",
      layout=pipeline.get_bind_group_layout(0),
      entries=[
        @gpu.GPUBindGroupEntry::new(
          binding=0,
          resource=@gpu.GPUBindingResource::BufferBinding(
            @gpu.GPUBufferBinding::new(buffer=seeds_buf),
          ),
        ),
        @gpu.GPUBindGroupEntry::new(
          binding=1,
          resource=@gpu.GPUBindingResource::BufferBinding(
            @gpu.GPUBufferBinding::new(buffer=mats_buf),
          ),
        ),
        @gpu.GPUBindGroupEntry::new(
          binding=2,
          resource=@gpu.GPUBindingResource::BufferBinding(
            @gpu.GPUBufferBinding::new(buffer=uniform_buf),
          ),
        ),
      ],
    ),
  )

  // InstancedMesh of small emissive spheres; the CPU instance array
  // stays zeroed and the compute-written buffer is injected as the
  // attribute's backend buffer (zero-copy, phase-16 smoke pattern).
  let halo_material = @three.MeshBasicMaterial::new()
  match halo_material.color {
    Some(color) => ignore(color.set(1.35, 0.85, 0.45))
    None => abort("configurator: halo material has no color")
  }
  let mesh = @three.InstancedMesh::new(
    geometry=@three.SphereGeometry::new(
      radius=0.016,
      width_segments=8.0,
      height_segments=6.0,
    ),
    material=@three.MaterialSlot::Single(halo_material),
    count,
  )
  mesh.frustum_culled = false
  let instance_attr = match mesh.kind {
    Mesh(m) =>
      match m.kind {
        InstancedMesh(im) => im.instance_matrix
        _ => abort("configurator: halo mesh is not an InstancedMesh")
      }
    _ => abort("configurator: halo mesh is not a Mesh")
  }
  instance_attr.kind = StorageInstancedAttribute
  instance_attr.array.fill(0.0)
  ignore(scene.add(mesh))
  {
    device,
    pipeline,
    bind_group,
    uniform_buf,
    mats_buf,
    instance_attr,
    seeds,
    use_compute: { val: true, },
  }
}

///|
/// Pre-seed the backend payload `"buffer"` for the halo's
/// instanceMatrix attribute with the compute output buffer (the
/// early-return contract in three's `createAttribute`). Called
/// once, before the first render, with the live renderer.
#cfg(target="native")
fn configurator_halo_inject(
  renderer : @nodes.Renderer,
  halo : ConfiguratorHalo,
  mats_buf : @gpu.GPUBuffer,
) -> Unit {
  let payload = match @three.WebGPUBackend::of(renderer.backend) {
    Some(p) => p
    None => abort("configurator: renderer backend is not a WebGPUBackend")
  }
  let key = @three.JsValue::of(halo.instance_attr)
  payload.get(key).set("buffer", @three.JsValue::of(mats_buf))
}

///|
/// CPU fallback for the halo: writes the same orbit math into the
/// instanceMatrix CPU array and marks the attribute dirty. Only
/// used when `use_compute` is disabled — the live path dispatches
/// the TypeGPU kernel into the injected buffer instead, and the
/// CPU array must stay untouched (all zeros) there.
#cfg(target="native")
fn configurator_halo_cpu_step(halo : ConfiguratorHalo, time : Double) -> Unit {
  halo.instance_attr.kind = InstancedAttribute
  let arr = halo.instance_attr.array
  for i in 0..<halo.seeds.length() {
    let (x, y, z, s) = configurator_halo_position(halo.seeds[i], time)
    let base = i * 16
    let m = [
      s, 0.0, 0.0, 0.0, 0.0, s, 0.0, 0.0, 0.0, 0.0, s, 0.0, x, y, z, 1.0,
    ]
    for k in 0..<16 {
      arr.set(base + k, m[k])
    }
  }
  ignore(halo.instance_attr.set_needs_update(true))
}

///|
/// Per-frame halo advance: rewrite the `time` uniform and dispatch
/// the TypeGPU kernel (10 workgroups of 64) before the render pass
/// reads the injected buffer — or the retained CPU fallback when
/// compute is disabled.
#cfg(target="native")
fn configurator_halo_step(halo : ConfiguratorHalo, time : Double) -> Unit {
  if !halo.use_compute.val {
    configurator_halo_cpu_step(halo, time)
    return
  }
  let device = halo.device
  device.queue().write_buffer(
    halo.uniform_buf,
    0,
    @three.TypedArray::float32([time, 0.0, 0.0, 0.0]),
    data_offset=0,
  )
  let encoder = device.create_command_encoder(
    descriptor=@gpu.GPUCommandEncoderDescriptor::new(label="aurora-halo"),
  )
  let pass = encoder.begin_compute_pass()
  pass.set_pipeline(halo.pipeline)
  pass.set_bind_group(0, halo.bind_group)
  pass.dispatch_workgroups(10)
  pass.end()
  device.queue().submit([encoder.finish()])
}

// --- Audio click ------------------------------------------------------

///|
/// Tiny 50 ms decaying click (44.1 kHz stereo) played on every
/// finish/temperature switch when a driver is present.
#cfg(target="native")
fn configurator_click_pcm() -> @audio.Pcm {
  let rate = 44100
  let frames = 2205
  let samples = FixedArray::makei(frames * 2, i => {
    let n = (i / 2).to_double()
    let t = n / rate.to_double()
    let env = @libm.exp(-t * 90.0)
    Float::from_double(
      @libm.sin(t * @libm.PI * 2.0 * 1900.0) * env * 0.7,
    )
  })
  { samples, rate, channels: 2, }
}

// --- Shared setup -----------------------------------------------------

///|
priv struct ConfiguratorParts {
  renderer : @nodes.Renderer
  pipeline : Ref[@nodes.RenderPipeline?]
  camera : @three.Object3D
  halo : ConfiguratorHalo
  state : ConfiguratorState
  orbit : @orbit.OrbitControls?
  drift_angle : Ref[Double]
  apply_finish : (Int32) -> Unit
  apply_temp : (Int32) -> Unit
}

///|
#cfg(target="native")
fn configurator_setup(
  gpu : @gpu_backend.CocosGpu,
  context : @wgpu.GpuCanvasContext?,
  width : Double,
  height : Double,
  pixel_ratio : Double,
  orbit : @orbit.OrbitControls?,
  audio? : &@game.AudioDriver,
) -> ConfiguratorParts {
  let renderer = match context {
    Some(ctx) =>
      @three.WebGPURenderer::new(
        device=@gpu.GPUDevice::from_native(gpu.gpu_device()),
        context=@gpu.GPUCanvasContext::from_native(ctx),
      )
    None =>
      @three.WebGPURenderer::new(
        device=@gpu.GPUDevice::from_native(gpu.gpu_device()),
      )
  }
  renderer.tone_mapping = @three.ACESFilmicToneMapping
  renderer.tone_mapping_exposure = 1.05
  renderer.set_pixel_ratio(pixel_ratio)
  renderer.set_size(width, height, update_style=false)
  renderer.shadow_map.enabled = true

  let init_error : Ref[String?] = Ref(Some("pending"))
  renderer.init(on_done=e => init_error.val = e)
  match init_error.val {
    None => ()
    Some(err) => abort("configurator: renderer init failed: " + err)
  }

  let scene = @three.Scene::new()
  let camera = @three.PerspectiveCamera::new(
    fov=42.0,
    aspect=width / height,
    near=0.1,
    far=100.0,
  )
  ignore(camera.position.set(3.4, 2.1, 4.4))
  camera.look_at(@three.Vector3::new(0.0, 1.05, 0.0))

  // Studio environment: PMREM bake of the equirect fixture.
  let env_tex = configurator_env_texture()
  let pmrem = @three.PMREMGenerator::new(renderer)
  let env_target = pmrem.from_equirectangular(env_tex)
  scene.as_scene().environment = Some(env_target.texture())
  scene.as_scene().environment_intensity = 0.55
  // Studio backdrop: the equirect texture on a big inverted sphere
  // (UV-natural) instead of `scene.background`, whose equirect
  // CubeUV conversion path currently panics on native when its
  // temporary material is disposed. The PMREM bake above remains
  // the reflection environment either way.
  let backdrop_mat = @three.MeshBasicMaterial::new()
  backdrop_mat.map = Some(env_tex)
  match backdrop_mat.color {
    Some(color) => ignore(color.set(0.55, 0.55, 0.62))
    None => abort("configurator: backdrop material has no color")
  }
  backdrop_mat.side = @three.BackSide
  let backdrop = @three.Mesh::new(
    geometry=@three.SphereGeometry::new(
      radius=30.0,
      width_segments=32.0,
      height_segments=16.0,
    ),
    material=@three.MaterialSlot::Single(backdrop_mat),
  )
  backdrop.frustum_culled = false
  ignore(scene.add(backdrop))

  // Floor + pedestal (the lamp base sits at y=0, the pedestal top).
  let floor_mat = @three.MeshStandardMaterial::new()
  match floor_mat.color {
    Some(color) => ignore(color.set(0.07, 0.08, 0.1))
    None => abort("configurator: floor material has no color")
  }
  floor_mat.roughness = Some(0.95)
  floor_mat.metalness = Some(0.0)
  let floor = @three.Mesh::new(
    geometry=@three.PlaneGeometry::new(width=240.0, height=240.0),
    material=@three.MaterialSlot::Single(floor_mat),
  )
  ignore(floor.rotation.set(-@libm.PI / 2.0, 0.0, 0.0))
  ignore(floor.position.set(0.0, -0.35, 0.0))
  floor.receive_shadow = true
  ignore(scene.add(floor))

  let pedestal_mat = @three.MeshStandardMaterial::new()
  match pedestal_mat.color {
    Some(color) => ignore(color.set(0.16, 0.17, 0.2))
    None => abort("configurator: pedestal material has no color")
  }
  pedestal_mat.roughness = Some(0.55)
  pedestal_mat.metalness = Some(0.15)
  pedestal_mat.env_map_intensity = Some(0.7)
  let pedestal = @three.Mesh::new(
    geometry=@three.CylinderGeometry::new(
      radius_top=1.05,
      radius_bottom=1.2,
      height=0.35,
      radial_segments=48.0,
    ),
    material=@three.MaterialSlot::Single(pedestal_mat),
  )
  ignore(pedestal.position.set(0.0, -0.175, 0.0))
  pedestal.receive_shadow = true
  pedestal.cast_shadow = true
  ignore(scene.add(pedestal))

  // The lamp model: collect materials by name, swap the shade to a
  // physical material so clearcoat finishes are real, enable
  // shadows on every mesh.
  let model = configurator_parse_lamp()
  ignore(scene.add(model))
  let materials : Map[String, @three.Material] = Map([])
  let shade_obj : Ref[@three.Object3D?] = { val: None, }
  let bulb_obj : Ref[@three.Object3D?] = { val: None, }
  let metal_objs : Array[@three.Object3D] = []
  model.traverse(obj => {
    if obj.name == "Shade" {
      shade_obj.val = Some(obj)
    } else if obj.name == "Bulb" {
      bulb_obj.val = Some(obj)
    } else if obj.name == "Stem" || obj.name == "Base" || obj.name == "Collar" {
      metal_objs.push(obj)
    }
    match obj.get_material() {
      Some(@three.MaterialSlot::Single(m)) => {
        // Index by both the material name and the (lower-cased)
        // mesh/object name: loaders vary in which one they fill.
        if !m.name.is_empty() {
          materials[m.name] = m
        }
        materials[obj.name.to_lower()] = m
        materials[obj.name] = m
      }
      Some(@three.MaterialSlot::Multiple(ms)) => {
        for m in ms {
          if !m.name.is_empty() {
            materials[m.name] = m
          }
          materials[obj.name.to_lower()] = m
          materials[obj.name] = m
        }
      }
      None => ()
    }
  })
  let shade_mat = @three.MeshPhysicalMaterial::new()
  shade_mat.side = @three.DoubleSide
  shade_mat.env_map_intensity = Some(0.5)
  model.traverse(obj => {
    if obj.name == "Shade" {
      match obj.kind {
        Mesh(m) => m.material = @three.MaterialSlot::Single(shade_mat)
        _ => ()
      }
    }
    if obj.is_mesh() {
      obj.cast_shadow = true
      obj.receive_shadow = true
    }
  })
  let material_keys = materials.keys().collect().join(",")
  println("configurator: lamp materials indexed by name/machine: " + material_keys)
  // Resolved only to validate the GLB carries both slots (the
  // live materials are fresh instances built per switch).
  let _metal_mat = match materials.get("metal") {
    Some(m) => m
    None =>
      match materials.get("stem") {
        Some(m) => m
        None =>
          match materials.get("base") {
            Some(m) => m
            None =>
              abort(
                "configurator: lamp GLB has no metal material (keys: " +
                material_keys +
                ")",
              )
          }
      }
  }
  let _bulb_mat = match materials.get("bulb") {
    Some(m) => m
    None =>
      abort("configurator: lamp GLB has no 'bulb' material (keys: " + material_keys + ")")
  }

  // Lights: shadow-casting key, temperature rim, bulb glow, fill.
  let key = @three.DirectionalLight::new(intensity=2.6)
  ignore(key.position.set(4.0, 6.0, 3.0))
  key.cast_shadow = true
  let key_shadow = key.as_light().shadow.unwrap()
  ignore(key_shadow.map_size.set(512.0, 512.0))
  key_shadow.bias = -0.0004
  key_shadow.normal_bias = 0.02
  ignore(scene.add(key))

  let rim = @three.PointLight::new(intensity=14.0)
  ignore(rim.position.set(-3.2, 2.4, -2.6))
  ignore(scene.add(rim))

  let bulb_light = @three.PointLight::new(intensity=3.0, distance=6.0)
  ignore(bulb_light.position.set(0.0, 1.22, 0.0))
  ignore(scene.add(bulb_light))

  let fill = @three.HemisphereLight::new(intensity=0.35)
  ignore(scene.add(fill))

  // Halo (compute-fed instanced spheres): seed the backend payload
  // with the kernel's output buffer before the first render creates
  // the attribute's GPU buffer.
  let halo = configurator_make_halo(gpu, scene)
  configurator_halo_inject(renderer, halo, halo.mats_buf)

  let auto0 = match orbit {
    Some(controls) => controls.auto_rotate_speed() > 0.0
    None => true
  }
  let state : ConfiguratorState = {
    finish: { val: 0, },
    temp: { val: 0, },
    auto_rotate: { val: auto0, },
  }
  let click_sound : @audio.Sound? = match audio {
    Some(driver) => Some(driver.create_pcm(configurator_click_pcm()))
    None => None
  }
  let click = fn() {
    match (audio, click_sound) {
      (Some(driver), Some(sound)) => {
        ignore(driver.play(sound, 0.5, 1.0, 0.0))
      }
      _ => ()
    }
  }
  // The pipeline is rebuilt on every finish/temperature switch:
  // a live pass node caches its conversion of the scene, so new
  // material instances in existing slots (and even replacement
  // mesh objects) render with the stale conversion until the pass
  // is recreated (regression test:
  // `configurator_pipeline_wbtest.mbt`). Rebuilding is user-paced
  // and the backend reuses cached programs by shader code.
  let pipeline_ref : Ref[@nodes.RenderPipeline?] = { val: None, }
  let rebuild_pipeline = fn() {
    let pipeline = @nodes.RenderPipeline::new(renderer)
    let scene_pass = @nodes.pass(scene, camera)
    let scene_color = scene_pass.get_texture_node()
    pipeline.output_node = scene_color.add(
      @tsl.bloom(scene_color, strength=0.22, radius=0.35, threshold=0.72),
    )
    pipeline_ref.val = Some(pipeline)
  }
  // Finish application strategy: the WebGPU backend converts a
  // material to its node graph (baking diffuse/emissive uniforms)
  // when its RenderObject is created, and that conversion is keyed
  // by the material instance — mutating an already-rendered
  // material (even with `set_needs_update`, write-back, or a custom
  // program cache key) does not reach the live render object.
  // Each finish/temperature switch therefore builds FRESH material
  // instances with the new parameters and writes them into the
  // mesh slots (the PMREM box-mesh pattern); the new identity
  // forces a fresh conversion on the next frame. Switches are
  // user-paced, so the retired programs are negligible.
  let write_back = (obj : @three.Object3D, mat : @three.Material) => {
    match obj.kind {
      Mesh(m) => m.material = @three.MaterialSlot::Single(mat)
      _ => ()
    }
  }
  let make_shade = (
    rgb : (Double, Double, Double),
    rough : Double,
    metal : Double,
    clearcoat : Double,
    cc_rough : Double,
  ) => {
    let mat = @three.MeshPhysicalMaterial::new()
    mat.side = @three.DoubleSide
    mat.env_map_intensity = Some(0.5)
    let (r, g, b) = rgb
    match mat.color {
      Some(color) => ignore(color.set(r, g, b))
      None => ()
    }
    mat.roughness = Some(rough)
    mat.metalness = Some(metal)
    mat.set_clearcoat(clearcoat)
    mat.clearcoat_roughness = Some(cc_rough)
    mat
  }
  let make_metal = (
    rgb : (Double, Double, Double),
    rough : Double,
    metal : Double,
  ) => {
    let mat = @three.MeshStandardMaterial::new()
    mat.env_map_intensity = Some(0.7)
    let (r, g, b) = rgb
    match mat.color {
      Some(color) => ignore(color.set(r, g, b))
      None => ()
    }
    mat.roughness = Some(rough)
    mat.metalness = Some(metal)
    mat
  }
  let make_bulb = (
    emissive_rgb : (Double, Double, Double),
    emissive_intensity : Double,
  ) => {
    let mat = @three.MeshStandardMaterial::new()
    let (r, g, b) = emissive_rgb
    match mat.color {
      Some(color) => ignore(color.set(r, g, b))
      None => ()
    }
    match mat.emissive {
      Some(color) => ignore(color.set(r, g, b))
      None => ()
    }
    mat.emissive_intensity = Some(emissive_intensity)
    mat.roughness = Some(0.4)
    mat.metalness = Some(0.0)
    mat
  }
  let apply_temp = fn(index : Int32) {
    state.temp.val = ((index % 3) + 3) % 3
    let (rim_rgb, emissive_rgb, emissive_intensity) =
      configurator_temp_params(state.temp.val)
    let (rr, rg, rb) = rim_rgb
    ignore(rim.as_light().color.set(rr, rg, rb))
    let (lr, lg, lb) = emissive_rgb
    ignore(bulb_light.as_light().color.set(lr, lg, lb))
    let fresh_bulb = make_bulb(emissive_rgb, emissive_intensity)
    match bulb_obj.val {
      Some(o) => write_back(o, fresh_bulb)
      None => ()
    }
    rebuild_pipeline()
  }
  let first_apply : Ref[Bool] = { val: true, }
  let apply_finish = fn(index : Int32) {
    state.finish.val = ((index % 4) + 4) % 4
    let (shade_rgb, shade_rough, shade_metal, clearcoat, cc_rough, metal_rgb, metal_rough, metal_metal) =
      configurator_finish_params(state.finish.val)
    let fresh_shade = make_shade(
      shade_rgb,
      shade_rough,
      shade_metal,
      clearcoat,
      cc_rough,
    )
    let fresh_metal = make_metal(metal_rgb, metal_rough, metal_metal)
    match shade_obj.val {
      Some(o) => write_back(o, fresh_shade)
      None => ()
    }
    for o in metal_objs {
      write_back(o, fresh_metal)
    }
    println(
      "configurator apply_finish idx=" + state.finish.val.to_string() +
      " name=" + configurator_finish_names[state.finish.val],
    )
    // The rim follows the temperature selection (re-applied here so
    // a finish switch never leaves a stale rim colour behind).
    apply_temp(state.temp.val)
    if first_apply.val {
      first_apply.val = false
    } else {
      click()
    }
  }
  @tsl.load_display_bloom_node()
  apply_finish(0)
  // `apply_finish(0)` already rebuilt the pipeline (via
  // `apply_temp`); guard against future reordering leaving it unset.
  match pipeline_ref.val {
    Some(_) => ()
    None => rebuild_pipeline()
  }
  {
    renderer,
    pipeline: pipeline_ref,
    camera,
    halo,
    state,
    orbit,
    drift_angle: { val: 0.7, },
    apply_finish,
    apply_temp,
  }
}

///|
/// One animation step shared by both finish modes: halo compute
/// dispatch, then the page-owned OrbitControls (or the slow drift
/// when orbit-less) drives the camera.
fn configurator_anim_step(
  parts : ConfiguratorParts,
  time : Double,
  dt : Double,
) -> Unit {
  configurator_halo_step(parts.halo, time)
  match parts.orbit {
    Some(controls) => {
      let (x, y, z) = controls.update(dt)
      let (tx, ty, tz) = controls.target()
      ignore(parts.camera.position.set(x, y, z))
      parts.camera.look_at(@three.Vector3::new(tx, ty, tz))
    }
    None => {
      if parts.state.auto_rotate.val {
        parts.drift_angle.val = parts.drift_angle.val + dt * 0.12
      }
      let yaw = parts.drift_angle.val
      ignore(
        parts.camera.position.set(
          @libm.sin(yaw) * 5.4,
          2.1 + @libm.sin(time * 0.3) * 0.15,
          @libm.cos(yaw) * 5.4,
        ),
      )
      parts.camera.look_at(@three.Vector3::new(0.0, 1.05, 0.0))
    }
  }
}

///|
/// Keyboard handling via the Director (host key events are posted
/// there by UiPlayground / the standalone macOS host): 1-4 finishes,
/// 5 temperature, Space auto-rotate, R reset view.
#cfg(target="native")
fn configurator_install_keys(
  d : @director.Director[Unit],
  parts : ConfiguratorParts,
) -> Unit {
  let _keys = d.input.on(Late(0), ev => {
    match ev {
      KeyDown(Char('1'), ..) => {
        (parts.apply_finish)(0)
        Consume
      }
      KeyDown(Char('2'), ..) => {
        (parts.apply_finish)(1)
        Consume
      }
      KeyDown(Char('3'), ..) => {
        (parts.apply_finish)(2)
        Consume
      }
      KeyDown(Char('4'), ..) => {
        (parts.apply_finish)(3)
        Consume
      }
      KeyDown(Char('5'), ..) => {
        (parts.apply_temp)(parts.state.temp.val + 1)
        Consume
      }
      KeyDown(Char('r'), ..) => {
        match parts.orbit {
          Some(controls) => controls.reset_to_initial()
          None => parts.drift_angle.val = 0.7
        }
        Consume
      }
      KeyDown(Space, ..) => {
        parts.state.auto_rotate.val = !parts.state.auto_rotate.val
        let speed = if parts.state.auto_rotate.val { 0.35 } else { 0.0 }
        match parts.orbit {
          Some(controls) => controls.set_auto_rotate_speed(speed)
          None => ()
        }
        Consume
      }
      _ => Pass
    }
  })
  ignore(_keys)
}

///|
/// Render one frame through the current pipeline (rebuilt on
/// every finish/temperature switch — see `rebuild_pipeline`).
fn configurator_render(parts : ConfiguratorParts) -> Unit {
  match parts.pipeline.val {
    Some(pipeline) => pipeline.render()
    None => ()
  }
}

///|
/// RT-blit finish: render into a fixed render target and sample it
/// as a fullscreen sprite through the cocos host (standalone
/// `cmd/Macos --demo configurator` path, mirroring `build_three_demo`).
#cfg(target="native")
pub fn build_configurator_demo(
  gpu : @gpu_backend.CocosGpu,
  audio? : &@game.AudioDriver,
) -> @director.Director[Unit] {
  let parts = configurator_setup(gpu, None, 960.0, 640.0, 1.0, None, audio?)
  let target = @three.RenderTarget::new(width=960, height=640)
  let rt_texture = target.textures[0]
  rt_texture.color_space = @three.SRGBColorSpace
  target.textures[0] = rt_texture
  parts.renderer.set_render_target(Some(target))
  configurator_anim_step(parts, 0.0, 0.0)
  configurator_render(parts)

  let rt_texture_data = parts.renderer.backend.get(
    @three.JsValue::of(target.textures[0]),
  )
  let rt_gpu_texture : @gpu.GPUTexture = rt_texture_data.get("texture").cast()
  let rt_gpu = match rt_gpu_texture.inner {
    @gpu.GPUTextureInner::Tex(texture) => texture
    @gpu.GPUTextureInner::CanvasView(_) =>
      abort("configurator: render target texture is a canvas view")
  }
  let rt_handle = gpu.register_external_texture(rt_gpu, 960, 640)

  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(three_design),
  )
  configurator_install_keys(d, parts)
  match audio {
    Some(driver) => {
      let _pump = d.add_fixed_system(_dt => driver.pump(), global=true)
      ignore(_pump)
    }
    None => ()
  }
  let s = d.scene
  let _screen = s.spawn(
    visual=Sprite(@scene.Image(rt_handle, @math.Size(960, 640))),
    pos=wv(480, 320),
    anchor=wv(0.5, 0.5),
    size=three_design,
  )
  let _script = d.script(() => {
    let mut time = 0.0
    while true {
      let dt = d.delta()
      time = time + dt
      configurator_anim_step(parts, time, dt)
      configurator_render(parts)
      d.next_frame()
    }
  })
  ignore(_screen)
  ignore(_script)
  d
}

///|
/// Direct-present finish: the pipeline renders straight into the
/// surface canvas; the host presents with `gpu.present_frame()`.
/// Returns the director, a resize hook, the live configurator
/// state (for the overlay status label), and a cycle-finish action
/// for the clickable overlay status.
#cfg(target="native")
pub fn build_configurator_direct(
  gpu : @gpu_backend.CocosGpu,
  width : Double,
  height : Double,
  scale : Double,
  orbit? : @orbit.OrbitControls,
  audio? : &@game.AudioDriver,
) -> (@director.Director[Unit], (Double, Double, Double) -> Unit, ConfiguratorState, () -> Unit) {
  let parts = configurator_setup(
    gpu,
    Some(gpu.canvas_context()),
    width,
    height,
    scale,
    orbit,
    audio?,
  )
  match parts.orbit {
    Some(controls) => {
      let (x, y, z) = controls.position()
      let (tx, ty, tz) = controls.target()
      ignore(parts.camera.position.set(x, y, z))
      parts.camera.look_at(@three.Vector3::new(tx, ty, tz))
    }
    None => ()
  }
  configurator_anim_step(parts, 0.0, 0.0)
  configurator_render(parts)
  gpu.present_frame()
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(@math.Size(width, height)),
  )
  configurator_install_keys(d, parts)
  match audio {
    Some(driver) => {
      let _pump = d.add_fixed_system(_dt => driver.pump(), global=true)
      ignore(_pump)
    }
    None => ()
  }
  let cycle_finish = fn() {
    (parts.apply_finish)(parts.state.finish.val + 1)
  }
  let _script = d.script(() => {
    let mut time = 0.0
    while true {
      let dt = d.delta()
      time = time + dt
      configurator_anim_step(parts, time, dt)
      configurator_render(parts)
      d.next_frame()
    }
  })
  ignore(_script)
  let on_resize = fn(nw : Double, nh : Double, nscale : Double) {
    parts.renderer.set_pixel_ratio(nscale)
    parts.renderer.set_size(nw, nh, update_style=false)
    parts.camera.as_perspective_camera().aspect = nw / nh
  }
  (d, on_resize, parts.state, cycle_finish)
}
