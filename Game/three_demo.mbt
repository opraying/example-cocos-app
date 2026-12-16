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
    let dhx = @libm.cos(u * 3.0) * 0.45 + @libm.cos(u * 5.0 + v * 2.0) * 0.3 +
      @libm.cos(u * 2.0 - v * 3.0) * 0.35
    let dhy = @libm.sin(v * 4.0 + u) * 0.4 +
      @libm.sin(v * 6.0 - u * 2.0) * 0.3 + @libm.sin(v * 3.0 + u * 3.0) * 0.3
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
#cfg(target = "native")
pub fn build_three_demo(
  gpu : @gpu_backend.CocosGpu,
) -> @director.Director[Unit] {
  let rt_width = 960
  let rt_height = 640
  let renderer = @three.WebGPURenderer::new(
    device=@gpu.GPUDevice::from_native(gpu.gpu_device()),
  )
  renderer.tone_mapping = @three.ACESFilmicToneMapping
  // With the pipeline applying ACES (the direct-to-RT path skipped tone
  // mapping), 0.12 reads too dark; 0.6 keeps the sunset mood.
  renderer.tone_mapping_exposure = 0.6
  // The pipeline's scene pass sizes itself from the renderer's drawing
  // buffer (a 300x150 stub for device-only renderers); pin it to the
  // render-target size so the pass renders at full demo resolution.
  renderer.set_size(
    rt_width.to_double(), rt_height.to_double(), update_style=false,
  )
  let scene = @three.Scene::new()
  let camera = @three.PerspectiveCamera::new(
    fov=55.0,
    aspect=rt_width.to_double() / rt_height.to_double(),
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
  @three.InputNode::set_value(sky_data.mie_coefficient, @three.TslValue::Number(0.005))
  @three.InputNode::set_value(sky_data.mie_directional_g, @three.TslValue::Number(0.8))
  @three.InputNode::set_value(sky_data.cloud_coverage, @three.TslValue::Number(0.4))
  @three.InputNode::set_value(sky_data.cloud_density, @three.TslValue::Number(0.5))
  @three.InputNode::set_value(sky_data.cloud_elevation, @three.TslValue::Number(0.5))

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
    ignore(sun.set_from_spherical_coords(
      1.0,
      three_deg(90.0 - elevation.val),
      three_deg(150.0),
    ))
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
  renderer.init(
    on_done=e => {
      init_error.val = e
    },
  )
  match init_error.val {
    None => ()
    Some(err) => abort("three demo: renderer init failed: " + err)
  }
  update_sun()
  let target = @three.RenderTarget::new(
    width=rt_width, height=rt_height,
  )
  let rt_texture = target.textures[0]
  rt_texture.color_space = @three.SRGBColorSpace
  target.textures[0] = rt_texture
  renderer.set_render_target(Some(target))
  // First frame populates the render target's backend texture data.
  pipeline.render()

  // The RT's GPU texture, registered with the cocos host for sampling.
  let rt_texture_data = renderer
    .backend
    .get(@three.JsValue::of(target.textures[0]))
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
  let s = d.scene
  let _screen = s.spawn(
    visual=Sprite(@scene.Image(rt_handle, @math.Size(960, 640))),
    pos=wv(480, 320),
    anchor=wv(0.5, 0.5),
    size=three_design,
  )
  let _script = d.script(() => {
    let mut time = 0.0
    let mut last_bake = -1.0
    while true {
      let dt = d.delta()
      time = time + dt
      // Slow sunset drift; the sky re-bakes at most twice a second.
      elevation.val = 2.8 + 2.6 * @libm.sin(time * 0.09)
      if time - last_bake > 0.5 {
        update_sun()
        last_bake = time
      }
      ignore(knot.position.set(
        0.0, 26.0 + 4.0 * @libm.sin(time * 0.7), 0.0,
      ))
      ignore(knot.rotation.set(time * 0.3, time * 0.37, 0.0))
      // Slow camera drift around the knot, kept above the water.
      let yaw = 0.49 + time * 0.02
      ignore(camera.position.set(
        @libm.sin(yaw) * 62.0,
        20.0 + @libm.sin(time * 0.05) * 5.0,
        @libm.cos(yaw) * 62.0,
      ))
      camera.look_at(@three.Vector3::new(0.0, 22.0, 0.0))
      pipeline.render()
      d.next_frame()
    }
  })
  d
}
