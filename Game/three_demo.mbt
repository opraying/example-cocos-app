// three.mbt integration demo: a three.js scene (rotating cube with
// standard material + lights) rendered by three's WebGPURenderer into
// a render target on the shared @gpu device, blitted fullscreen by
// the cocos2d host as a textured sprite.

///|
pub let three_design : @math.Size = { width: 960, height: 640, }

///|
#cfg(target = "native")
pub fn build_three_demo(
  gpu : @gpu_backend.CocosGpu,
) -> @director.Director[Unit] {
  let rt_width = 960
  let rt_height = 640
  let renderer = @webgpu.WebGPURenderer::new(
    device=@gpu.GPUDevice::from_native(gpu.gpu_device()),
  )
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

  let scene = @three_core.Scene::new()
  let material = @three_core.MeshStandardMaterial::new()
  match material.color {
    Some(color) => ignore(color.set(0.95, 0.45, 0.15))
    None => abort("three demo: material has no color")
  }
  material.roughness = Some(0.35)
  material.metalness = Some(0.1)
  let cube = @three_core.Mesh::new(
    geometry=@three_geo.BoxGeometry::new(),
    material=@three_core.MaterialSlot::Single(material),
  )
  ignore(scene.add(cube))

  let sun = @three_core.DirectionalLight::new(
    color=@three_math.Color::new(1.0, 1.0, 1.0),
    intensity=2.5,
  )
  ignore(sun.position.set(2.5, 3.5, 4.0))
  ignore(scene.add(sun))
  let fill = @three_core.AmbientLight::new(
    color=@three_math.Color::new(0.35, 0.4, 0.55),
    intensity=0.7,
  )
  ignore(scene.add(fill))

  let camera = @three_core.PerspectiveCamera::new(
    fov=55.0,
    aspect=rt_width.to_double() / rt_height.to_double(),
    near=0.1,
    far=100.0,
  )
  ignore(camera.position.set(2.4, 1.7, 3.2))
  camera.look_at(@three_math.Vector3::new(0.0, 0.0, 0.0))

  let target = @three_core.RenderTarget::new(
    width=rt_width, height=rt_height,
  )
  let rt_texture = target.textures[0]
  rt_texture.color_space = @three_core.SRGBColorSpace
  target.textures[0] = rt_texture
  renderer.set_render_target(Some(target))
  // First frame populates the render target's backend texture data.
  renderer.render(scene, camera)

  // The RT's GPU texture, registered with the cocos host for sampling.
  let rt_texture_data = renderer
    .backend
    .get(@three_core.JsValue::of(target.textures[0]))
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
    let mut angle = 0.0
    while true {
      let dt = d.delta()
      angle = angle + dt * 0.9
      ignore(cube.rotation.set(angle * 0.7, angle, 0.0))
      renderer.render(scene, camera)
      d.next_frame()
    }
  })
  d
}
