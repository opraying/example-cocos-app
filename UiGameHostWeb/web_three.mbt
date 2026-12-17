///|
extern "js" fn dom_element_as_three_jsvalue(
  el : @JsRuntime.Any,
) -> @three.JsValue =
  #|(el) => el

///|
extern "js" fn jsgpu_device_as_three(
  dev : @jsgpu.GPUDevice,
) -> @three_gpu.GPUDevice =
  #|(d) => d

///|
fn web_three_deg(d : Double) -> Double {
  d * @cmath.PI / 180.0
}

///|
fn web_three_water_normals() -> @three.Texture {
  let size = 256
  let data : Array[Double] = []
  for y in 0..<size {
    for x in 0..<size {
      let u = x.to_double() / size.to_double() * @cmath.PI * 2.0
      let v = y.to_double() / size.to_double() * @cmath.PI * 2.0
      let dhx = @cmath.cos(u * 3.0) * 0.45 +
        @cmath.cos(u * 5.0 + v * 2.0) * 0.3 +
        @cmath.cos(u * 2.0 - v * 3.0) * 0.35
      let dhy = @cmath.sin(v * 4.0 + u) * 0.4 +
        @cmath.sin(v * 6.0 - u * 2.0) * 0.3 +
        @cmath.sin(v * 3.0 + u * 3.0) * 0.3
      let inv_len = 1.0 / (dhx * dhx + dhy * dhy + 1.0).sqrt()
      data.push((-dhx * inv_len * 0.5 + 0.5) * 255.0)
      data.push((dhy * inv_len * 0.5 + 0.5) * 255.0)
      data.push((inv_len * 0.5 + 0.5) * 255.0)
      data.push(255.0)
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
pub fn build_web_three_direct(
  _gpu : &@core.GameGpu,
  ev : @UiGpu.GpuSurfaceEvent,
  orbit : @orbit.OrbitControls,
  raw_device~ : @jsgpu.GPUDevice,
) -> (@director.Director[Unit], (Double, Double, Double) -> Unit, () -> Unit) {
  let canvas_el = match ev.surface {
    DomCanvas(key) =>
      match @HostDom.dom_canvas_element(key) {
        Some(el) => el
        None => abort("UiGameHostWeb: DOM canvas element \{key} missing")
      }
    _ => abort("UiGameHostWeb: expected DomCanvas surface")
  }
  let width = if ev.width > 0.0 {
    ev.width
  } else {
    ev.pixel_width.to_double() / ev.scale.max(1.0)
  }
  let height = if ev.height > 0.0 {
    ev.height
  } else {
    ev.pixel_height.to_double() / ev.scale.max(1.0)
  }
  let scale = if ev.scale > 0.0 { ev.scale } else { 1.0 }
  let renderer = @three.WebGPURenderer::new(
    canvas=dom_element_as_three_jsvalue(canvas_el.as_any()),
    device=jsgpu_device_as_three(raw_device),
  )
  renderer.tone_mapping = @three.ACESFilmicToneMapping
  renderer.tone_mapping_exposure = 0.6
  renderer.set_pixel_ratio(scale)
  renderer.set_size(width, height, update_style=false)
  let scene = @three.Scene::new()
  let camera = @three.PerspectiveCamera::new(
    fov=55.0,
    aspect=width / height.max(1.0),
    near=1.0,
    far=20000.0,
  )
  let (x0, y0, z0) = orbit.position()
  let (tx0, ty0, tz0) = orbit.target()
  ignore(camera.position.set(x0, y0, z0))
  camera.look_at(@three.Vector3::new(tx0, ty0, tz0))
  let water = @objects.WaterMesh::new(
    Some(@three.PlaneGeometry::new(width=10000.0, height=10000.0)),
    water_normals=web_three_water_normals(),
    sun_direction=@three.Vector3::new(0.0, 1.0, 0.0),
    sun_color=0xffffff,
    water_color=0x001e0f,
    distortion_scale=3.7,
  )
  ignore(water.rotation.set(-@cmath.PI / 2.0, 0.0, 0.0))
  ignore(scene.add(water))
  let water_data = @objects.WaterMesh::of(water).unwrap()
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
  let chrome = @three.MeshStandardMaterial::new()
  chrome.roughness = Some(0.05)
  chrome.metalness = Some(1.0)
  chrome.env_map_intensity = Some(0.75)
  match chrome.color {
    Some(color) => ignore(color.set(0.16, 0.16, 0.18))
    None => ()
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
  @tsl.load_display_bloom_node()
  let pipeline = @nodes.RenderPipeline::new(renderer)
  let scene_pass = @nodes.pass(scene, camera)
  let scene_color = scene_pass.get_texture_node()
  pipeline.output_node = scene_color.add(
    @tsl.bloom(scene_color, strength=0.18, radius=0.2, threshold=0.0),
  )
  let pmrem = @three.PMREMGenerator::new(renderer)
  let env_scene = @three.Scene::new()
  let env_target : Ref[@three.RenderTarget?] = { val: None, }
  let sun = @three.Vector3::new(0.0, 0.0, 0.0)
  let elevation : Ref[Double] = { val: 4.0, }
  let update_sun = fn() {
    ignore(
      sun.set_from_spherical_coords(
        1.0,
        web_three_deg(90.0 - elevation.val),
        web_three_deg(150.0),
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
    ignore(env_scene.add(sky))
    let target = pmrem.from_scene(env_scene, render_target?=env_target.val)
    ignore(scene.add(sky))
    scene.as_scene().environment = Some(target.texture())
    env_target.val = Some(target)
  }
  let ready : Ref[Bool] = { val: false, }
  let disposed : Ref[Bool] = { val: false, }
  renderer.init(on_done=fn(err) {
    if disposed.val {
      return
    }
    match err {
      None => {
        update_sun()
        pipeline.render()
        ready.val = true
      }
      Some(msg) => println("UiGameHostWeb: three renderer init failed: \{msg}")
    }
  })
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(@math.Size(width, height)),
  )
  let _script = d.script(() => {
    let mut time = 0.0
    let last_bake : Ref[Double] = { val: -1.0, }
    while true {
      let dt = d.delta()
      if !disposed.val {
        time = time + dt
        let (x, y, z) = orbit.update(dt)
        let (tx, ty, tz) = orbit.target()
        ignore(camera.position.set(x, y, z))
        camera.look_at(@three.Vector3::new(tx, ty, tz))
        if ready.val {
          elevation.val = 2.8 + 2.6 * @cmath.sin(time * 0.09)
          if time - last_bake.val > 0.5 {
            update_sun()
            last_bake.val = time
          }
          ignore(
            knot.position.set(0.0, 26.0 + 4.0 * @cmath.sin(time * 0.7), 0.0),
          )
          ignore(knot.rotation.set(time * 0.3, time * 0.37, 0.0))
          pipeline.render()
        }
      }
      d.next_frame()
    }
  })
  let on_resize = fn(nw : Double, nh : Double, nscale : Double) {
    if disposed.val {
      return
    }
    let rw = nw.max(1.0)
    let rh = nh.max(1.0)
    let rs = if nscale > 0.0 { nscale } else { 1.0 }
    renderer.set_pixel_ratio(rs)
    renderer.set_size(rw, rh, update_style=false)
    camera.as_perspective_camera().aspect = rw / rh
  }
  let on_dispose = fn() {
    if disposed.val {
      return
    }
    disposed.val = true
    ready.val = false
    match env_target.val {
      Some(rt) => {
        rt.dispose()
        env_target.val = None
      }
      None => ()
    }
    renderer.dispose()
  }
  (d, on_resize, on_dispose)
}
