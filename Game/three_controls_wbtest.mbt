///|
/// Regression tests for the three page's host-input path:
/// UiHost pointer/wheel events are posted into the Director
/// (`UiPlayground::post_pointer`) and must reach `Late` global
/// listeners through `frame_with` ticks (see three_demo.mbt
/// `three_install_controls`).
#cfg(target = "native")
test "input: Late global handler receives posted drag through frame_with" {
  let d = @director.Director::new(@render.Camera2D(@math.Size(960, 640)))
  let seen = Ref("")
  let yaw = Ref(0.0)
  let _sub = d.input.on(Late(0), ev => {
    match ev {
      PointerDown(pos~, ..) => {
        seen.val = "down"
        yaw.val += pos.x
        Consume
      }
      PointerMove(pos~, ..) => {
        seen.val = "move"
        yaw.val += pos.x
        Consume
      }
      _ => Pass
    }
  })
  ignore(_sub)
  let _script = d.script(() => {
    let mut time = 0.0
    while true {
      time = time + d.delta()
      ignore(time)
      d.next_frame()
    }
  })
  ignore(_script)
  let design = @math.Size(960, 640)
  @core.prepare_with(design, d, design~)
  let frame = fn() {
    @core.frame_with(
      design,
      d,
      design~,
      dt=0.016,
      submit=_plan => (),
    )
  }
  frame()
  d.post(PointerDown(id=0, pos=@math.Vec2(100.0, 540.0)))
  frame()
  assert_eq(seen.val, "down")
  d.post(PointerMove(id=0, pos=@math.Vec2(150.0, 540.0)))
  frame()
  assert_eq(seen.val, "move")
  assert_true(yaw.val != 0.0)
}

///|
/// three's Object3D position mutation semantics on native:
/// `position.set` and direct field assignment must write back
/// (the demo's camera/knot animation depends on both).
#cfg(target = "native")
test "three: camera position.set writes back on native" {
  let camera = @three.PerspectiveCamera::new(fov=55.0, aspect=1.5)
  ignore(camera.position.set(3.0, 4.0, 5.0))
  assert_eq(camera.position.x, 3.0)
  assert_eq(camera.position.y, 4.0)
  assert_eq(camera.position.z, 5.0)
  camera.position.z = 9.0
  assert_eq(camera.position.z, 9.0)
}
