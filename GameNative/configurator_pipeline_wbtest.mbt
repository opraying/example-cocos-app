///|
/// Regression test for the configurator's finish-switch strategy:
/// through a live `RenderPipeline` pass node, neither mutating a
/// material in its slot nor swapping in a fresh material instance
/// (nor even a replacement mesh object) changes the rendered
/// colour — the pass caches its scene conversion. Recreating the
/// pipeline + pass after writing fresh material instances into the
/// slots does reconvert and renders the new values. The
/// configurator rebuilds its pipeline on every finish/temperature
/// switch for exactly this reason (see `configurator_demo.mbt`).

///|
#cfg(target="native")
test "configurator pipeline: fresh material + pipeline rebuild changes rendered color" {
  let exec = try {
    @WebGPUNative.WgpuExecutor::new()
  } catch {
    _ => abort("configurator pipeline: no native GPU executor available")
  }
  defer exec.destroy()
  let api_device = @wgpu.GpuDevice::new(exec)
  let device = @gpu.GPUDevice::from_native(api_device)
  let renderer = @three.WebGPURenderer::new(device=device)
  let init_error : Ref[String?] = Ref(Some("pending"))
  renderer.init(on_done=e => init_error.val = e)
  assert_eq(init_error.val, None)
  let scene = @three.Scene::new()
  let make_mat = (r : Double, g : Double, b : Double) => {
    let m = @three.MeshBasicMaterial::new()
    match m.color {
      Some(c) => ignore(c.set(r, g, b))
      None => abort("configurator pipeline: material has no color")
    }
    m
  }
  let mesh = @three.Mesh::new(
    geometry=@three.SphereGeometry::new(radius=1.0),
    material=@three.MaterialSlot::Single(make_mat(1.0, 0.0, 0.0)),
  )
  ignore(scene.add(mesh))
  let camera = @three.PerspectiveCamera::new(fov=55.0, aspect=1.0, near=0.1, far=100.0)
  ignore(camera.position.set(0.0, 0.0, 3.0))
  camera.look_at(@three.Vector3::new(0.0, 0.0, 0.0))
  let target = @three.RenderTarget::new(width=64, height=64)
  renderer.set_render_target(Some(target))
  let read_center : () -> (Double, Double, Double) = () => {
    let cap : Ref[@three.TypedArray?] = { val: None, }
    renderer.read_render_target_pixels_async(
      target,
      28,
      28,
      8,
      8,
      ta => cap.val = ta,
    )
    match cap.val {
      Some(ta) => {
        let mut r = 0.0
        let mut g = 0.0
        let mut b = 0.0
        for i = 0; i + 2 < ta.length(); i = i + 4 {
          r = r + ta.get(i)
          g = g + ta.get(i + 1)
          b = b + ta.get(i + 2)
        }
        let n = (ta.length() / 4).to_double()
        (r / n, g / n, b / n)
      }
      None => abort("configurator pipeline: no pixel readback")
    }
  }
  @tsl.load_display_bloom_node()
  let pipeline = @nodes.RenderPipeline::new(renderer)
  let scene_pass = @nodes.pass(scene, camera)
  pipeline.output_node = scene_pass.get_texture_node()
  pipeline.render()
  let (r1, g1, _) = read_center()
  println("configurator pipeline render1 r=\{r1} g=\{g1}")
  // fresh material instance in the same mesh slot
  match mesh.kind {
    Mesh(m) => m.material = @three.MaterialSlot::Single(make_mat(0.1, 1.0, 0.1))
    _ => abort("configurator pipeline: mesh expected")
  }
  let pipeline2 = @nodes.RenderPipeline::new(renderer)
  let scene_pass2 = @nodes.pass(scene, camera)
  pipeline2.output_node = scene_pass2.get_texture_node()
  pipeline2.render()
  let (r2, g2, _) = read_center()
  println("configurator pipeline render2 r=\{r2} g=\{g2}")
  assert_true(g2 > g1 + 30.0)
  assert_true(r2 < r1)
}
