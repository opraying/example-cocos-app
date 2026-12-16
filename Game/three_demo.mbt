// three.mbt integration demo: a port of the official-style GPU galaxy
// example (examples/galaxy in the three.mbt repo): 131,072 particles
// simulated entirely on the GPU by TSL compute shaders (seed + step
// kernels), drawn as additive sprites by three's WebGPURenderer into
// a render target on the shared @gpu device and blitted fullscreen
// by the cocos2d host. Camera auto-orbits (no pointer input wiring).

///|
pub let three_design : @math.Size = { width: 960, height: 640, }

///|
const GalaxyCount : Int32 = 131072

///|
const GalaxyMaxSpeed : Double = 3.0

///|
const GalaxyCentral : Double = 1.2

///|
const GalaxyPerturb : Double = 0.12

///|
let galaxy_time_u : @three.Node = @three.uniform(0.0)

///|
let galaxy_delta_u : @three.Node = @three.uniform(0.0)

///|
let galaxy_central_u : @three.Node = @three.uniform(GalaxyCentral)

///|
let galaxy_relax_u : @three.Node = @three.uniform(1.0)

///|
let galaxy_gravity_u : @three.Node = @three.uniform(GalaxyPerturb)

///|
fn galaxy_attractor_at(
  k : Int32,
  t : Double,
) -> (Double, Double, Double) {
  let phase = k.to_double() * 2.0944
  (
    @libm.cos(t * 0.3 + phase) * 2.0,
    @libm.sin(t * 0.7 + phase) * 0.12,
    @libm.sin(t * 0.3 + phase) * 2.0,
  )
}

///|
fn galaxy_attractor_node(k : Int32) -> @three.Node {
  let phase = k.to_double() * 2.0944
  @three.vec3_of([
    galaxy_time_u.mul(0.3).add(phase).cos().mul(2.0),
    galaxy_time_u.mul(0.7).add(phase).sin().mul(0.12),
    galaxy_time_u.mul(0.3).add(phase).sin().mul(2.0),
  ])
}

///|
fn galaxy_rand(salt : Int32) -> @three.Node {
  @three.hash_tsl.call([@three.instance_index.add(salt)])
}

///|
fn galaxy_seed_kernel(
  positions : @three.Node,
  velocities : @three.Node,
) -> @three.Node {
  @three.fn_(fn(_, _) {
    let i = @three.instance_index
    let radius = galaxy_rand(0).pow(1.4).mul(3.6).add(0.3).to_var()
    let arm = galaxy_rand(7919).mul(3).floor().mul(2.0944)
    let angle = arm
      .add(radius.mul(1.3))
      .add(galaxy_rand(104729).sub(0.5).mul(0.8))
      .to_var()
    let height = galaxy_rand(1299709)
      .sub(0.5)
      .mul(0.24)
      .mul(@three.float(1).sub(radius.div(4.5)))
    positions.element(i).assign(
      @three.vec3_of([
        angle.cos().mul(radius), height, angle.sin().mul(radius),
      ]),
    )
    let speed = @three.float(GalaxyCentral).div(radius).sqrt()
    velocities.element(i).assign(
      @three.vec3_of([
        angle.sin().mul(-1).mul(speed), 0, angle.cos().mul(speed),
      ]),
    )
    None
  })
  .call([])
  .compute(GalaxyCount)
}

///|
fn galaxy_step_kernel(
  positions : @three.Node,
  velocities : @three.Node,
) -> @three.Node {
  @three.fn_(fn(_, _) {
    let i = @three.instance_index
    let position = positions.element(i).to_var()
    let velocity = velocities.element(i).to_var()
    let to_centre = position.mul(-1).to_var()
    let centre_dist = to_centre.length().max(0.3).to_var()
    velocity.add_assign(
      to_centre
      .mul(galaxy_central_u)
      .div(centre_dist.mul(centre_dist).mul(centre_dist))
      .mul(galaxy_delta_u),
    )
    for k in 0..<3 {
      let to_attractor = galaxy_attractor_node(k).sub(position).to_var()
      let dist = to_attractor.length().max(0.55).to_var()
      velocity.add_assign(
        to_attractor
        .mul(galaxy_gravity_u)
        .div(dist.mul(dist).mul(dist))
        .mul(galaxy_delta_u),
      )
    }
    velocity.add_assign(
      @three.vec3_of([0, position.y().mul(-1.2), 0]).mul(galaxy_delta_u),
    )
    velocity.add_assign(
      position
      .mul(-0.9)
      .mul(@three.smoothstep(4.0, 8.0, position.length()))
      .mul(galaxy_delta_u),
    )
    let speed = velocity.length().max(0.0001)
    velocity.mul_assign(
      @three.float(1).min(@three.float(GalaxyMaxSpeed).div(speed)),
    )
    let planar = @three.vec3_of([position.x(), 0, position.z()]).to_var()
    let r = planar.length().max(0.3).to_var()
    let radial = planar.div(r).to_var()
    let tangent = @three.vec3_of([radial.z().mul(-1), 0, radial.x()]).to_var()
    velocity.sub_assign(
      radial.mul(velocity.dot(radial)).mul(galaxy_relax_u).mul(
        galaxy_delta_u.mul(0.6),
      ),
    )
    let circular = @three.float(GalaxyCentral).div(r).sqrt()
    velocity.add_assign(
      tangent
      .mul(circular.sub(velocity.dot(tangent)))
      .mul(galaxy_relax_u)
      .mul(galaxy_delta_u.mul(0.25)),
    )
    position.add_assign(velocity.mul(galaxy_delta_u))
    positions.element(i).assign(position)
    velocities.element(i).assign(velocity)
    None
  })
  .call([])
  .compute(GalaxyCount)
}

///|
fn galaxy_particle_material(
  positions : @three.Node,
  velocities : @three.Node,
) -> @three.Material {
  let material = @three.SpriteNodeMaterial::new()
  material.blending = @three.AdditiveBlending
  material.transparent = true
  material.depth_write = false
  let node_material = @three.NodeMaterial::of(material).unwrap()
  node_material.position_node = Some(positions.to_attribute())
  let p = positions.to_attribute()
  let radius = @three.vec2_of([p.x(), p.z()]).length()
  let speed = velocities.to_attribute().length()
  let hue = @three.mix(
    @three.mix(
      @three.color(0xffc98a),
      @three.color(0xff3d8b),
      @three.smoothstep(0.2, 1.6, radius),
    ),
    @three.color(0x3a5bff),
    @three.smoothstep(1.6, 3.4, radius),
  )
  node_material.color_node = Some(
    hue.mul(@three.smoothstep(0.0, GalaxyMaxSpeed, speed).mul(1.1).add(0.45)),
  )
  let disc = @three.uv().sub(0.5).length()
  node_material.opacity_node = Some(
    @three.float(1).sub(@three.smoothstep(0.05, 0.5, disc)).mul(0.42),
  )
  @three.SpriteNodeMaterial::of(material).unwrap().scale_node = Some(
    @three.float(0.016),
  )
  material
}

///|
fn galaxy_glow_sprite(hex : Int32) -> @three.Object3D {
  let material = @three.SpriteNodeMaterial::new()
  material.blending = @three.AdditiveBlending
  material.transparent = true
  material.depth_write = false
  let node_material = @three.NodeMaterial::of(material).unwrap()
  node_material.color_node = Some(@three.color(hex))
  let disc = @three.uv().sub(0.5).length()
  node_material.opacity_node = Some(
    @three.float(1).sub(@three.smoothstep(0.0, 0.5, disc)).pow(3),
  )
  let sprite = @three.Sprite::new(material~)
  ignore(sprite.scale.set(0.9, 0.9, 0.9))
  sprite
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
  renderer.set_clear_color(@three.Color::from_hex(0x030208))
  let scene = @three.Scene::new()
  let camera = @three.PerspectiveCamera::new(
    fov=55.0,
    aspect=rt_width.to_double() / rt_height.to_double(),
    near=0.05,
    far=100.0,
  )
  let positions = @three.instanced_array(GalaxyCount, type_="vec3")
  let velocities = @three.instanced_array(GalaxyCount, type_="vec3")
  let seed = galaxy_seed_kernel(positions, velocities)
  let step = galaxy_step_kernel(positions, velocities)
  let particles = @three.InstancedMesh::new(
    geometry=@three.PlaneGeometry::new(),
    material=@three.MaterialSlot::Single(
      galaxy_particle_material(positions, velocities),
    ),
    GalaxyCount,
  )
  particles.frustum_culled = false
  ignore(scene.add(particles))
  let glows = [
    galaxy_glow_sprite(0x8fa8ff),
    galaxy_glow_sprite(0xff8fc0),
    galaxy_glow_sprite(0xffe2b0),
  ]
  for glow in glows {
    ignore(scene.add(glow))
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
  renderer.compute(seed)

  let target = @three.RenderTarget::new(
    width=rt_width, height=rt_height,
  )
  let rt_texture = target.textures[0]
  rt_texture.color_space = @three.SRGBColorSpace
  target.textures[0] = rt_texture
  renderer.set_render_target(Some(target))
  // First frame populates the render target's backend texture data.
  renderer.render(scene, camera)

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
    let mut yaw = 0.6
    while true {
      let dt = d.delta().min(1.0 / 30.0)
      time = time + dt
      yaw = yaw + dt * 0.06
      @three.InputNode::set_value(galaxy_time_u, @three.TslValue::Number(time))
      @three.InputNode::set_value(galaxy_delta_u, @three.TslValue::Number(dt))
      @three.InputNode::set_value(galaxy_relax_u, @three.TslValue::Number(1.0))
      @three.InputNode::set_value(
        galaxy_central_u,
        @three.TslValue::Number(GalaxyCentral),
      )
      @three.InputNode::set_value(
        galaxy_gravity_u,
        @three.TslValue::Number(GalaxyPerturb),
      )
      let pitch = 0.75 + @libm.sin(time * 0.11) * 0.18
      let dist = 7.0
      ignore(camera.position.set(
        dist * @libm.cos(pitch) * @libm.sin(yaw),
        dist * @libm.sin(pitch),
        dist * @libm.cos(pitch) * @libm.cos(yaw),
      ))
      camera.look_at(@three.Vector3::new(0.0, 0.0, 0.0))
      for k, glow in glows {
        let (x, y, z) = galaxy_attractor_at(k, time)
        ignore(glow.position.set(x, y, z))
      }
      renderer.compute(step)
      renderer.render(scene, camera)
      d.next_frame()
    }
  })
  d
}
