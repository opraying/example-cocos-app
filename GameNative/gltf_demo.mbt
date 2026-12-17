///|
/// GLTF showroom demo: the embedded textured-box fixture
/// (`gltf_fixture.mbt`) parsed through three's `GLTFLoader` and
/// rendered direct-present into the surface canvas, mirroring
/// `build_three_demo_direct`. A slow model rotation plus an
/// optional page-owned `OrbitControls` (Pan/Scroll input from the
/// playground page) drive the view; PMREM RoomEnvironment gives
/// the standard material its reflections.

///|
#cfg(target="native")
fn gltf_parse_fixture() -> @three.Object3D {
  let bytes = gltf_showroom_glb()
  // Native buffer `JsValue`: an `ArrV` of byte numbers — the
  // canonical native ArrayBuffer representation the GLTFLoader
  // native twins accept (see gltf_native_smoke_wbtest in three.mbt).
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
      on_error=e => {
        let message = e.get("message")
        if message.is_undefined() {
          parse_error.val = Some("unknown error")
        } else {
          let text : String = message.cast()
          parse_error.val = Some(text)
        }
      },
    ),
  )
  match parse_error.val {
    Some("pending") => abort("gltf demo: GLTF parse did not settle")
    Some(err) => abort("gltf demo: GLTF parse failed: " + err)
    None => ()
  }
  match parsed.val {
    Some(result) =>
      match result.scene {
        Some(scene) => scene
        None => abort("gltf demo: parsed asset has no scene")
      }
    None => abort("gltf demo: parse produced no result")
  }
}

///|
/// Direct-present GLTF showroom: the pipeline renders the parsed
/// scene straight into the surface canvas (`gpu.canvas_context()`);
/// the host presents with `gpu.present_frame()` instead of
/// submitting a plan. Returns the director plus a resize hook
/// (renderer size + camera aspect). With `orbit` present the
/// control owns the camera (the page feeds it Pan/Scroll input).
#cfg(target="native")
pub fn build_gltf_demo_direct(
  gpu : &@core.GameGpu,
  width : Double,
  height : Double,
  scale : Double,
  orbit? : @orbit.OrbitControls,
) -> (@director.Director[Unit], (Double, Double, Double) -> Unit, () -> Unit) {
  let renderer = @three.WebGPURenderer::new(
    device=@gpu.GPUDevice::from_native(gpu.gpu_device()),
    context=@gpu.GPUCanvasContext::from_native(gpu.canvas_context()),
  )
  renderer.tone_mapping = @three.ACESFilmicToneMapping
  renderer.tone_mapping_exposure = 1.0
  renderer.set_pixel_ratio(scale)
  renderer.set_size(width, height, update_style=false)

  let init_error : Ref[String?] = Ref(Some("pending"))
  renderer.init(on_done=e => init_error.val = e)
  match init_error.val {
    None => ()
    Some(err) => abort("gltf demo: renderer init failed: " + err)
  }

  let model = gltf_parse_fixture()

  let scene = @three.Scene::new()
  ignore(scene.add(model))

  let sun = @three.DirectionalLight::new(intensity=2.0)
  ignore(sun.position.set(5.0, 8.0, 4.0))
  ignore(scene.add(sun))
  let hemi = @three.HemisphereLight::new(intensity=0.6)
  ignore(scene.add(hemi))

  // PMREM RoomEnvironment bake for material reflections.
  let pmrem = @three.PMREMGenerator::new(renderer)
  let room = @environments.RoomEnvironment::new()
  let env_target = pmrem.from_scene(room)
  scene.as_scene().environment = Some(env_target.texture())

  let camera = @three.PerspectiveCamera::new(
    fov=45.0,
    aspect=width / height,
    near=0.1,
    far=100.0,
  )
  match orbit {
    Some(controls) => {
      let (x, y, z) = controls.position()
      let (tx, ty, tz) = controls.target()
      ignore(camera.position.set(x, y, z))
      camera.look_at(@three.Vector3::new(tx, ty, tz))
    }
    None => {
      ignore(camera.position.set(4.0, 3.0, 6.0))
      camera.look_at(@three.Vector3::new(0.0, 0.0, 0.0))
    }
  }

  let pipeline = @nodes.RenderPipeline::new(renderer)
  let scene_pass = @nodes.pass(scene, camera)
  pipeline.output_node = scene_pass.get_texture_node()

  // First frame populates the canvas backend texture data.
  pipeline.render()
  gpu.present_frame()
  let disposed : Ref[Bool] = { val: false, }
  let d : @director.Director[Unit] = @director.Director::new(
    @render.Camera2D(@math.Size(width, height)),
  )
  let _script = d.script(() => {
    let mut time = 0.0
    while true {
      let dt = d.delta()
      if !disposed.val {
        time = time + dt
        ignore(model.rotation.set(0.0, time * 0.4, 0.0))
        match orbit {
          Some(controls) => {
            let (x, y, z) = controls.update(dt)
            let (tx, ty, tz) = controls.target()
            ignore(camera.position.set(x, y, z))
            camera.look_at(@three.Vector3::new(tx, ty, tz))
          }
          None => ()
        }
        pipeline.render()
      }
      d.next_frame()
    }
  })
  let on_resize = fn(nw : Double, nh : Double, nscale : Double) {
    if disposed.val {
      return
    }
    renderer.set_pixel_ratio(nscale)
    renderer.set_size(nw, nh, update_style=false)
    camera.as_perspective_camera().aspect = nw / nh
  }
  let on_dispose = fn() {
    if disposed.val {
      return
    }
    disposed.val = true
    env_target.dispose()
    renderer.dispose()
  }
  (d, on_resize, on_dispose)
}
