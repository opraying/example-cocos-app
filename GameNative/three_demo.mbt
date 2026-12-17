// three.mbt integration demo: a port of the official-style "Golden
// hour" ocean example (examples/ocean in the three.mbt repo, after
// upstream webgpu_ocean): SkyMesh atmospheric scattering over a
// reflective WaterMesh, a chrome torus knot mirroring the sky, and
// PMREM environment baking that follows the drifting sun — rendered
// by three's WebGPURenderer into a render target on the shared @gpu
// device and blitted fullscreen by the cocos2d host. The GLTF duck
// flotilla and OrbitControls/sliders of the web example are replaced
// by a slow automatic camera drift (no DOM input on native); the
// water normal map is procedural (tileable sine heightfield) instead
// of the upstream JPG asset.

///|
pub let three_design : @math.Size = { width: 960, height: 640, }

///|
fn three_deg(d : Double) -> Double {
  d * @libm.PI / 180.0
}

///|
/// Tileable procedural water normals: derivative of a sum of integer-
/// cycle sine waves, encoded as an RGBA8 normal map.
fn three_water_normals() -> @three.Texture {
  let size = 256
  let pixel : (Int32, Int32) -> (Double, Double, Double, Double) = (x, y) => {
    let u = x.to_double() / size.to_double() * @libm.PI * 2.0
    let v = y.to_double() / size.to_double() * @libm.PI * 2.0
    let dhx = @libm.cos(u * 3.0) * 0.45 +
      @libm.cos(u * 5.0 + v * 2.0) * 0.3 +
      @libm.cos(u * 2.0 - v * 3.0) * 0.35
    let dhy = @libm.sin(v * 4.0 + u) * 0.4 +
      @libm.sin(v * 6.0 - u * 2.0) * 0.3 +
      @libm.sin(v * 3.0 + u * 3.0) * 0.3
    let inv_len = 1.0 / (dhx * dhx + dhy * dhy + 1.0).sqrt()
    (
      (-dhx * inv_len * 0.5 + 0.5) * 255.0,
      (dhy * inv_len * 0.5 + 0.5) * 255.0,
      (inv_len * 0.5 + 0.5) * 255.0,
      255.0,
    )
  }
  let data : Array[Double] = []
  for y in 0..<size {
    for x in 0..<size {
      let (r, g, b, a) = pixel(x, y)
      data.push(r)
      data.push(g)
      data.push(b)
      data.push(a)
    }
  }
  let texture = @three.DataTexture::new(
    data=@three.TypedArray::uint8(data),
    width=size,
    height=size,
  )
  texture.wrap_s = @three.RepeatWrapping
  texture.wrap_t = @three.RepeatWrapping
  texture.set_needs_update(true)
  texture
}

///|
/// Advance three.mbt's per-frame state once per host frame, mirroring the
/// browser `Animation` rAF `update()`. Native has no requestAnimationFrame
/// (the native `request_animation_frame` drops its callback), so without
/// this `NodeFrame.frame_id` stays at 1 after the first render: every
/// once-per-frame node (the `pass()` scene pass, its WaterMesh reflector,
/// bloom, `time`) runs only on the first frame and the pipeline keeps
/// showing that frame (no reflection, frozen knot/water). Not folded into
/// `render()`: reflector/PMREM renders call it several times per frame.
fn three_tick_frame(parts : ThreeDemoParts) -> Unit {
  let renderer = parts.renderer
  if renderer.info.auto_reset {
    renderer.info.reset()
  }
  let frame = renderer._nodes().node_frame
  frame.update()
  renderer.info.frame = frame.frame_id
}

///|
/// Shared ocean scene setup for both finish modes. `context` present
/// (direct present): the renderer draws straight into the surface
/// canvas. Absent (RT blit): the pipeline renders into a fixed render
/// target that the host samples as an external texture.
priv struct ThreeDemoParts {
  renderer : @nodes.Renderer
  pipeline : @nodes.RenderPipeline
  camera : @three.Object3D
  knot : @three.Object3D
  env_target : Ref[@three.RenderTarget?]
  elevation : Ref[Double]
  update_sun : () -> Unit
  /// Pointer-drag orbit offsets (host input via Director, see
  /// `three_install_controls`): yaw/pitch offsets added to the drift.
  yaw_off : Ref[Double]
  pitch_off : Ref[Double]
  radius_scale : Ref[Double]
  /// Platform-neutral orbit control (direct-present page): when
  /// present it owns the camera and the legacy offsets above stay
  /// unused. `None` in RT mode and orbit-less direct mode.
  orbit : @orbit.OrbitControls?
}

///|
#cfg(target="native")
fn three_demo_setup(
  gpu : &@core.GameGpu,
  context : @wgpu.GpuCanvasContext?,
  width : Double,
  height : Double,
  pixel_ratio : Double,
  orbit : @orbit.OrbitControls?,
) -> ThreeDemoParts {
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
  // With the pipeline applying ACES (the direct-to-RT path skipped tone
  // mapping), 0.12 reads too dark; 0.6 keeps the sunset mood.
  renderer.tone_mapping_exposure = 0.6
  // The pipeline's scene pass sizes itself from the renderer's drawing
  // buffer (a 300x150 stub for device-only renderers); pin it to the
  // finish size so the pass renders at full resolution. Direct mode
  // also needs the surface pixel ratio: depth attachments size from
  // the drawing buffer while the canvas texture is device pixels.
  renderer.set_pixel_ratio(pixel_ratio)
  renderer.set_size(width, height, update_style=false)
  let scene = @three.Scene::new()
  let camera = @three.PerspectiveCamera::new(
    fov=55.0,
    aspect=width / height,
    near=1.0,
    far=20000.0,
  )
  ignore(camera.position.set(70.0, 24.0, 130.0))

  // Water: a huge plane whose normal map scrolls; it reflects the sky.
  let water = @objects.WaterMesh::new(
    Some(@three.PlaneGeometry::new(width=10000.0, height=10000.0)),
    water_normals=three_water_normals(),
    sun_direction=@three.Vector3::new(0.0, 1.0, 0.0),
    sun_color=0xffffff,
    water_color=0x001e0f,
    distortion_scale=3.7,
  )
  ignore(water.rotation.set(-@libm.PI / 2.0, 0.0, 0.0))
  ignore(scene.add(water))
  let water_data = @objects.WaterMesh::of(water).unwrap()

  // Sky: Preetham-style scattering with procedural clouds.
  let sky = @objects.SkyMesh::new()
  ignore(sky.scale.set(10000.0, 10000.0, 10000.0))
  ignore(scene.add(sky))
  let sky_data = @objects.SkyMesh::of(sky).unwrap()
  @three.InputNode::set_value(sky_data.turbidity, @three.TslValue::Number(10.0))
  @three.InputNode::set_value(sky_data.rayleigh, @three.TslValue::Number(2.0))
  @three.InputNode::set_value(
    sky_data.mie_coefficient,
    @three.TslValue::Number(0.005),
  )
  @three.InputNode::set_value(
    sky_data.mie_directional_g,
    @three.TslValue::Number(0.8),
  )
  @three.InputNode::set_value(
    sky_data.cloud_coverage,
    @three.TslValue::Number(0.4),
  )
  @three.InputNode::set_value(
    sky_data.cloud_density,
    @three.TslValue::Number(0.5),
  )
  @three.InputNode::set_value(
    sky_data.cloud_elevation,
    @three.TslValue::Number(0.5),
  )

  // A chrome torus knot: a mirror for the baked sky.
  let chrome = @three.MeshStandardMaterial::new()
  chrome.roughness = Some(0.05)
  chrome.metalness = Some(1.0)
  chrome.env_map_intensity = Some(0.75)
  match chrome.color {
    Some(color) => ignore(color.set(0.16, 0.16, 0.18))
    None => abort("three demo: chrome material has no color")
  }
  let knot = @three.Mesh::new(
    geometry=@three.TorusKnotGeometry::new(
      radius=11.0,
      tube=3.2,
      tubular_segments=200.0,
      radial_segments=32.0,
    ),
    material=@three.MaterialSlot::Single(chrome),
  )
  ignore(scene.add(knot))

  // Scene pass + bloom for the glare on the water and the knot
  // (upstream finish; the earlier scene-scale black output was the
  // tone-mapping exposure reference reading Undefined on native —
  // fixed in three.mbt phase 23).
  @tsl.load_display_bloom_node()
  let pipeline = @nodes.RenderPipeline::new(renderer)
  let scene_pass = @nodes.pass(scene, camera)
  let scene_color = scene_pass.get_texture_node()
  pipeline.output_node = scene_color.add(
    @tsl.bloom(scene_color, strength=0.18, radius=0.2, threshold=0.0),
  )

  // Re-bakes the sky into PMREM for the environment whenever the sun moved.
  let pmrem = @three.PMREMGenerator::new(renderer)
  let env_scene = @three.Scene::new()
  let env_target : Ref[@three.RenderTarget?] = { val: None, }
  let sun = @three.Vector3::new(0.0, 0.0, 0.0)
  let elevation : Ref[Double] = { val: 4.0, }
  let update_sun = fn() {
    ignore(
      sun.set_from_spherical_coords(
        1.0,
        three_deg(90.0 - elevation.val),
        three_deg(150.0),
      ),
    )
    @three.InputNode::set_value(
      sky_data.sun_position,
      @three.TslValue::Vector3(sun.clone()),
    )
    @three.InputNode::set_value(
      water_data.sun_direction,
      @three.TslValue::Vector3(sun.clone().normalize()),
    )
    // Bake into the same render target every time (see upstream note):
    // a fresh target per bake recompiles every lit material.
    ignore(env_scene.add(sky))
    let target = pmrem.from_scene(env_scene, render_target?=env_target.val)
    ignore(scene.add(sky))
    scene.as_scene().environment = Some(target.texture())
    env_target.val = Some(target)
  }

  let init_error : Ref[String?] = Ref(Some("pending"))
  renderer.init(on_done=e => init_error.val = e)
  match init_error.val {
    None => ()
    Some(err) => abort("three demo: renderer init failed: " + err)
  }
  update_sun()
  {
    renderer,
    pipeline,
    camera,
    knot,
    env_target,
    elevation,
    update_sun,
    yaw_off: { val: 0.0, },
    pitch_off: { val: 0.0, },
    radius_scale: { val: 1.0, },
    orbit,
  }
}

///|
/// Orbit-style controls for the demo, driven by host input through
/// the Director (the UIKit-mechanism path: UiHost pointer/wheel
/// events → foreground post → Director input → here). Drag orbits,
/// wheel dollies; the slow automatic drift keeps running underneath.
fn three_install_controls(
  d : @director.Director[Unit],
  parts : ThreeDemoParts,
) -> Unit {
  let dragging : Ref[Bool] = { val: false, }
  let last_x : Ref[Double] = { val: 0.0, }
  let last_y : Ref[Double] = { val: 0.0, }
  let _controls = d.input.on(Late(0), ev => {
    match ev {
      PointerDown(pos~, ..) => {
        dragging.val = true
        last_x.val = pos.x
        last_y.val = pos.y
        Consume
      }
      PointerMove(pos~, ..) =>
        if dragging.val {
          parts.yaw_off.val += (pos.x - last_x.val) * 0.005
          let p = parts.pitch_off.val + (pos.y - last_y.val) * 0.002
          parts.pitch_off.val = p.min(1.5).max(-1.5)
          last_x.val = pos.x
          last_y.val = pos.y
          Consume
        } else {
          Pass
        }
      PointerUp(..) | PointerCancel(_) => {
        dragging.val = false
        Consume
      }
      Wheel(delta~, ..) => {
        let s = parts.radius_scale.val * @libm.exp(-delta.y * 0.001)
        parts.radius_scale.val = s.min(2.2).max(0.45)
        Consume
      }
      _ => Pass
    }
  })
  ignore(_controls)
}

///|
/// One animation step shared by both finish modes: sun drift (sky
/// re-bake throttled to 2 Hz), knot bob/rotate, camera drift.
fn three_anim_step(
  parts : ThreeDemoParts,
  time : Double,
  dt : Double,
  last_bake : Ref[Double],
) -> Unit {
  // Slow sunset drift; the sky re-bakes at most twice a second.
  parts.elevation.val = 2.8 + 2.6 * @libm.sin(time * 0.09)
  if time - last_bake.val > 0.5 {
    (parts.update_sun)()
    last_bake.val = time
  }
  ignore(parts.knot.position.set(0.0, 26.0 + 4.0 * @libm.sin(time * 0.7), 0.0))
  ignore(parts.knot.rotation.set(time * 0.3, time * 0.37, 0.0))
  // Camera: a page-owned OrbitControls (direct-present three page)
  // drives it when present; otherwise the legacy slow drift plus
  // Director-drag offsets, kept above the water (RT mode unchanged).
  match parts.orbit {
    Some(controls) => {
      let (x, y, z) = controls.update(dt)
      let (tx, ty, tz) = controls.target()
      ignore(parts.camera.position.set(x, y, z))
      parts.camera.look_at(@three.Vector3::new(tx, ty, tz))
    }
    None => {
      let yaw = 0.49 + time * 0.02 + parts.yaw_off.val
      let radius = 62.0 * parts.radius_scale.val
      let height = (20.0 +
        @libm.sin(time * 0.05) * 5.0 +
        parts.pitch_off.val * 18.0)
        .min(95.0)
        .max(7.0)
      ignore(
        parts.camera.position.set(
          @libm.sin(yaw) * radius,
          height,
          @libm.cos(yaw) * radius,
        ),
      )
      parts.camera.look_at(@three.Vector3::new(0.0, 22.0, 0.0))
    }
  }
}

///|
/// RT-blit finish: render into a fixed render target and sample it as
/// a fullscreen sprite through the cocos host (standalone window path).
#cfg(target="native")
pub fn build_three_demo(gpu : &@core.GameGpu) -> @director.Director[Unit] {
  let rt_width = 960
  let rt_height = 640
  let parts = three_demo_setup(gpu, None, 960.0, 640.0, 1.0, None)
  let target = @three.RenderTarget::new(width=rt_width, height=rt_height)
  let rt_texture = target.textures[0]
  rt_texture.color_space = @three.SRGBColorSpace
  target.textures[0] = rt_texture
  parts.renderer.set_render_target(Some(target))
  // First frame populates the render target's backend texture data.
  parts.pipeline.render()

  // The RT's GPU texture, registered with the cocos host for sampling.
  let rt_texture_data = parts.renderer.backend.get(
    @three.JsValue::of(target.textures[0]),
  )
  let rt_gpu_texture : @gpu.GPUTexture = rt_texture_data.get("texture").cast()
  let rt_gpu = match rt_gpu_texture.inner {
    @gpu.GPUTextureInner::Tex(texture) => texture
    @gpu.GPUTextureInner::CanvasView(_) =>
      abort("three demo: render target texture is a canvas view")
  }
  let rt_handle = gpu.register_external_texture(rt_gpu, rt_width, rt_height)

  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(three_design),
  )
  three_install_controls(d, parts)
  let s = d.scene
  let _screen = s.spawn(
    visual=Sprite(@scene.Image(rt_handle, @math.Size(960, 640))),
    pos=wv(480, 320),
    anchor=wv(0.5, 0.5),
    size=three_design,
  )
  let _script = d.script(() => {
    let mut time = 0.0
    let last_bake : Ref[Double] = { val: -1.0, }
    while true {
      let dt = d.delta()
      time = time + dt
      three_anim_step(parts, time, dt, last_bake)
      three_tick_frame(parts)
      parts.pipeline.render()
      d.next_frame()
    }
  })
  d
}

///|
/// Direct-present finish: the pipeline renders straight into the
/// surface canvas (`gpu.canvas_context()`); the host presents with
/// `gpu.present_frame()` instead of submitting a plan. Returns the
/// director plus a resize hook (renderer size + camera aspect).
/// With `orbit` present the control owns the camera (the page feeds
/// it Pan/Scroll input) and the legacy Director-drag controls are
/// not installed; without it, the legacy drift/drag runs as before.
#cfg(target="native")
pub fn build_three_demo_direct(
  gpu : &@core.GameGpu,
  width : Double,
  height : Double,
  scale : Double,
  orbit? : @orbit.OrbitControls,
) -> (@director.Director[Unit], (Double, Double, Double) -> Unit, () -> Unit) {
  let parts = three_demo_setup(
    gpu,
    Some(gpu.canvas_context()),
    width,
    height,
    scale,
    orbit,
  )
  // Align the first frame with the orbit state when present (the
  // setup camera starts at a fixed pose).
  match parts.orbit {
    Some(controls) => {
      let (x, y, z) = controls.position()
      let (tx, ty, tz) = controls.target()
      ignore(parts.camera.position.set(x, y, z))
      parts.camera.look_at(@three.Vector3::new(tx, ty, tz))
    }
    None => ()
  }
  // First frame populates the canvas backend texture data.
  parts.pipeline.render()
  gpu.present_frame()
  let disposed : Ref[Bool] = { val: false, }
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(@math.Size(width, height)),
  )
  match orbit {
    Some(_) => ()
    None => three_install_controls(d, parts)
  }
  let _script = d.script(() => {
    let mut time = 0.0
    let last_bake : Ref[Double] = { val: -1.0, }
    while true {
      let dt = d.delta()
      if !disposed.val {
        time = time + dt
        three_anim_step(parts, time, dt, last_bake)
        three_tick_frame(parts)
        parts.pipeline.render()
      }
      d.next_frame()
    }
  })
  let on_resize = fn(nw : Double, nh : Double, nscale : Double) {
    if disposed.val {
      return
    }
    parts.renderer.set_pixel_ratio(nscale)
    parts.renderer.set_size(nw, nh, update_style=false)
    parts.camera.as_perspective_camera().aspect = nw / nh
  }
  let on_dispose = fn() {
    if disposed.val {
      return
    }
    disposed.val = true
    match parts.env_target.val {
      Some(rt) => {
        rt.dispose()
        parts.env_target.val = None
      }
      None => ()
    }
    parts.renderer.dispose()
  }
  (d, on_resize, on_dispose)
}
