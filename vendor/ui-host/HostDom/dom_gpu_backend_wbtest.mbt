///|
fn dom_backend_session() -> (DomNativeSurface, @UiHost.UiHostSession[Int32]) {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let container : @Dom.Element = @JsRuntime.from_any(
    bundle.get_prop("container"),
  )
  let surface = DomNativeSurface::new(doc, container)
  let session = @UiHost.UiHostSession::new(
    surface.host_ops(),
    use_engine_layout=false,
  )
  register_default_plugins(surface, session)
  (surface, session)
}

///|
fn dom_backend_scene() -> Bytes {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 40.0, 20.0, 0.2, 0.6, 0.9, a=1.0)
  b.fill_circle(10.0, 10.0, 4.0, 1.0, 0.0, 0.0, a=1.0)
  b.to_bytes()
}

///|
/// A fake `"webgpu"` renderer recording what it was handed; it claims the
/// canvas the way the browser renderer does (`__uhCtx = "webgpu"`).
fn install_fake_dom_webgpu(
  log : Array[String],
  fail_first~ : Bool = false,
) -> Unit {
  let calls = Ref(0)
  @UiGpu.install_gpu_batch_renderer({
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { "Fake WebGPU" },
    present: fn(node, surface, pw, ph, _scale, _hdb1) {
      calls.val += 1
      if fail_first && calls.val == 1 {
        log.push("fail:\{node}")
        return Err("no adapter")
      }
      match surface {
        DomCanvas(key) =>
          match dom_canvas_element(key) {
            Some(el) => {
              dom_canvas_mark_context(el, "webgpu")
              log.push("present:\{node}:\{pw}x\{ph}")
              Ok({ ops: 2, draw_calls: 1, cpu_ms: 0.25, })
            }
            None => Err("canvas \{key} gone")
          }
        _ => Err("not a DOM canvas")
      }
    },
    release: fn(node) { log.push("release:\{node}") },
  })
}

///|
test "dom gpu view routes present_batch by the backend prop" {
  let log : Array[String] = []
  install_fake_dom_webgpu(log)
  let (surface, session) = dom_backend_session()
  session.begin_batch()
  let root = session.root_node().id
  let gpu = session.create_node(Custom("gpu"))
  session.set_raw_prop(gpu, "width", Num(120.0))
  session.set_raw_prop(gpu, "height", Num(80.0))
  session.set_raw_prop(gpu, "scale", Num(2.0))
  session.set_raw_prop(gpu, "backend", Str("WebGPU"))
  session.insert_before(root, gpu)
  session.end_batch()
  let node = session.get_node(gpu).unwrap().node

  assert_eq(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(dom_backend_scene()),
    ),
    Ok(Num(2.0)),
  )
  assert_eq(log, ["present:\{node}:240x160"])
  guard session.run_op("stats", target_id=gpu) is Ok(Str(stats)) else {
    fail("no stats")
  }
  assert_true(stats.contains("\"renderer\":\"Fake WebGPU\""))
  assert_true(stats.contains("\"gpu_backend\":\"webgpu\""))
  assert_true(stats.contains("\"frames\":1"))
  guard surface.element_of(node) is Some(el) else { fail("no element") }
  assert_eq(dom_canvas_context_kind(el), "webgpu")

  // A WebGPU-bound canvas never falls back to Canvas 2D.
  session.begin_batch()
  session.set_raw_prop(gpu, "backend", Str("native"))
  session.end_batch()
  assert_true(log.contains("release:\{node}"))
  assert_true(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(dom_backend_scene()),
    )
    is Err(_),
  )

  session.dispose()
  surface.close()
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
}

///|
test "dom gpu view draws native batches with Canvas 2D and falls back before WebGPU binds" {
  let log : Array[String] = []
  install_fake_dom_webgpu(log, fail_first=true)
  let (surface, session) = dom_backend_session()
  session.begin_batch()
  let root = session.root_node().id
  let gpu = session.create_node(Custom("gpu"))
  session.set_raw_prop(gpu, "width", Num(60.0))
  session.set_raw_prop(gpu, "height", Num(40.0))
  session.set_raw_prop(gpu, "scale", Num(1.0))
  session.set_raw_prop(gpu, "backend", Str("webgpu"))
  session.insert_before(root, gpu)
  session.end_batch()
  let node = session.get_node(gpu).unwrap().node
  // The renderer fails before it took the canvas: this frame is Canvas 2D,
  // and the canvas is Canvas 2D from now on.
  assert_eq(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(dom_backend_scene()),
    ),
    Ok(Num(2.0)),
  )
  guard session.run_op("stats", target_id=gpu) is Ok(Str(stats)) else {
    fail("no stats")
  }
  assert_true(stats.contains("\"renderer\":\"Canvas 2D\""))
  assert_true(stats.contains("\"error\":\"no adapter\""))
  guard surface.element_of(node) is Some(el) else { fail("no element") }
  assert_eq(dom_canvas_context_kind(el), "2d")
  ignore(
    session.run_op(
      "present_batch",
      target_id=gpu,
      arg=Bytes(dom_backend_scene()),
    ),
  )
  assert_eq(log, ["fail:\{node}"])
  session.dispose()
  surface.close()
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
}

///|
test "dom canvas view honours backend and releases its canvas key" {
  let log : Array[String] = []
  install_fake_dom_webgpu(log)
  let (surface, session) = dom_backend_session()
  session.begin_batch()
  let root = session.root_node().id
  let canvas = session.create_node(Custom("canvas"))
  session.set_raw_prop(canvas, "width", Num(50.0))
  session.set_raw_prop(canvas, "height", Num(30.0))
  session.set_raw_prop(canvas, "scale", Num(2.0))
  session.set_raw_prop(canvas, "backend", Str("webgpu"))
  session.set_raw_prop(canvas, "batch", Bytes(dom_backend_scene()))
  session.insert_before(root, canvas)
  session.end_batch()
  let node = session.get_node(canvas).unwrap().node
  assert_eq(log, ["present:\{node}:100x60"])
  guard session.run_op("stats", target_id=canvas) is Ok(Str(stats)) else {
    fail("no stats")
  }
  assert_true(stats.contains("\"backend\":\"dom-2d\""))
  assert_true(stats.contains("\"gpu_backend\":\"webgpu\""))
  assert_true(stats.contains("\"renderer\":\"Fake WebGPU\""))
  let keys_before = dom_canvas_by_key.length()
  session.begin_batch()
  session.destroy_node(canvas)
  session.end_batch()
  assert_true(log.contains("release:\{node}"))
  assert_eq(dom_canvas_by_key.length(), keys_before - 1)
  session.dispose()
  surface.close()
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
}

///|
test "dom canvas registry hands external canvases to renderers" {
  let bundle = make_mock_canvas_dom_js()
  let doc : @Dom.Document = @JsRuntime.from_any(bundle.get_prop("doc"))
  let el = doc.create_element("canvas") catch { _ => fail("create") }
  let key = dom_canvas_register_element(el)
  assert_true(dom_canvas_element(key) is Some(_))
  match
    dom_canvas_present_hdb1(
      el,
      key,
      -1,
      "native",
      20.0,
      10.0,
      1.0,
      dom_backend_scene(),
    ) {
    Ok((frame, label)) => {
      assert_eq(frame.ops, 2)
      assert_eq(label, "Canvas 2D")
    }
    Err(e) => fail(e)
  }
  dom_canvas_unregister_element(key)
  assert_true(dom_canvas_element(key) is None)
}
