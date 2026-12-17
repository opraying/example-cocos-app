///|
fn fake_views(
  log : Array[String],
) -> (@gv.GpuViews, @UiHostCore.HostCustomViewSpec[Int32]) {
  let next = Ref(10)
  let driver = @gv.GpuViewDriver::new(
    kind="fake",
    native_label="Native",
    create=fn() {
      next.val += 1
      (next.val, true)
    },
    device_scale=fn(_v) { 2.0 },
    resize=fn(_v, w, h, s) { Some(((w * s).to_int(), (h * s).to_int())) },
    present_batch=fn(v, b) {
      log.push("native:\{v.id}:\{b.length()}")
      Ok((1, "Native"))
    },
    present_rgba=fn(_v, _b) { Ok(()) },
    clear=fn(v) { log.push("clear:\{v.id}") },
    surface_changed=fn(v, first, changed) {
      log.push("surface:\{v.px_w}x\{v.px_h}:\{first}:\{changed}")
    },
    destroy=fn(id, _v) { log.push("destroy:\{id}") },
  )
  let views = @gv.GpuViews::new(driver)
  (views, views.spec())
}

///|
test "gpu views: props, ready / resize, commands and stats" {
  let log : Array[String] = []
  let (views, spec) = fake_views(log)
  let id = (spec.create)()
  let events : Array[String] = []
  match spec.attach {
    Some(f) =>
      f(id, fn(ev) {
        match ev {
          Custom(name, args) => events.push("\{name}:\{args.length()}")
          _ => ()
        }
      })
    None => ()
  }
  (spec.set_prop)(id, CustomProp("handle", Num(7.0)))
  (spec.set_prop)(id, CustomProp("batch", Bytes(b"HDB1\x00\x00\x00\x00")))
  (spec.set_frame)(id, 0.0, 0.0, 50.0, 20.0)
  guard views.get(id) is Some(v) else { fail("no view") }
  assert_true(v.dirty)
  views.sync(v)
  // First sync: ready, then resize, then the kept batch is drawn again.
  assert_eq(events, ["ready:3", "resize:5"])
  assert_eq(log, ["native:11:8", "surface:100x40:true:true", "native:11:8"])
  views.sync(v)
  assert_eq(events.length(), 2)
  (spec.set_frame)(id, 0.0, 0.0, 60.0, 20.0)
  views.sync(v)
  assert_eq(events, ["ready:3", "resize:5", "resize:5"])
  assert_eq(v.resizes, 2)
  guard spec.run_command is Some(run) else { fail("no run_command") }
  match run(id, "surface_info", Str("")) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"pixelWidth\":120"))
      assert_true(s.contains("\"handle\":7"))
      assert_true(s.contains("\"renderer\":\"Native\""))
    }
    _ => fail("surface_info")
  }
  match run(id, "stats", Str("")) {
    Ok(Str(s)) => {
      assert_true(s.contains("\"backend\":\"fake\""))
      assert_true(s.contains("\"lastBatchOps\":1"))
    }
    _ => fail("stats")
  }
  assert_eq(run(id, "configure", Str("rgba8unorm")), Ok(Str("rgba8unorm")))
  assert_true(run(id, "nope", Str("")) is Err(_))
  assert_eq(run(id, "clear", Str("")), Ok(Bool(true)))
  assert_eq(v.handle, -1)
  assert_true(v.batch is None)
  (spec.destroy)(id)
  assert_true(views.get(id) is None)
  assert_eq(log[log.length() - 1], "destroy:11")
}

///|
test "gpu views: an installed renderer draws until it fails or is deselected" {
  let log : Array[String] = []
  let (views, spec) = fake_views(log)
  let id = (spec.create)()
  guard views.get(id) is Some(v) else { fail("no view") }
  let fails = Ref(false)
  let released : Array[Int32] = []
  @UiGpu.install_gpu_batch_renderer({
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { "Fake GPU" },
    present: fn(_node, _surface, _w, _h, _s, _b) {
      if fails.val {
        Err("device lost")
      } else {
        Ok({ ops: 3, draw_calls: 1, cpu_ms: 0.0, })
      }
    },
    release: fn(node) { released.push(node) },
  })
  let present = fn(hdb1 : Bytes) {
    v.present_batch_with(
      hdb1,
      surface=fn() { Some(Readback) },
      px_w=10,
      px_h=10,
      scale=1.0,
      native=fn(_b) { Ok(1) },
      native_label="Native",
    )
  }
  views.set_backend(v, @UiGpu.GPU_BACKEND_WEBGPU)
  assert_eq(present(b"x"), Ok((3, "Fake GPU")))
  assert_eq(v.external, @UiGpu.GPU_BACKEND_WEBGPU)
  fails.val = true
  assert_eq(present(b"x"), Ok((1, "Native")))
  assert_eq(v.renderer_error, "device lost")
  assert_eq(released, [id])
  fails.val = false
  ignore(present(b"x"))
  views.set_backend(v, "native")
  assert_eq(released, [id, id])
  assert_eq(v.external, "")
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
}
