///|
fn appkit_backend_scene() -> Bytes {
  let b = @UiCanvas.DrawBatchBuilder::new()
  b.fill_rect(0.0, 0.0, 240.0, 160.0, 0.1, 0.2, 0.3)
  b.fill_round_rect(10.0, 10.0, 120.0, 24.0, 6.0, 6.0, 0.2, 0.3, 0.4)
  b.draw_text("WebGPU", 20.0, 27.0, 10.0, 1.0, 1.0, 1.0)
  b.to_bytes()
}

///|
fn appkit_backend_session() -> (
  @HostAppKit.AppKitSurface,
  @UiHost.UiHostSession[Int32],
  @HostAppKit.AppKitGpuRegistry,
  Int32,
) {
  let surface = @HostAppKit.AppKitSurface::new_headless(
    width=400.0,
    height=300.0,
  )
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let registry = @HostAppKit.register_gpu_view(surface, session)
  session.begin_batch()
  let root = session.root_node().id
  let gpu = session.create_node(Custom("gpu"))
  session.set_class(gpu, "w-[240px] h-[160px]")
  session.insert_before(root, gpu)
  session.end_batch()
  (surface, session, registry, gpu)
}

///|
test "gpu view backend prop routes HDB1 batches to the installed renderer" {
  let calls : Array[String] = []
  @UiGpu.install_gpu_batch_renderer({
    name: @UiGpu.GPU_BACKEND_WEBGPU,
    label: fn() { "Fake (Test)" },
    present: fn(_node, surface, pw, ph, scale, _hdb1) {
      let kind = match surface {
        MetalLayer(p) => if p != 0UL { "metal" } else { "null" }
        _ => "other"
      }
      calls.push("present:\{kind}:\{pw}x\{ph}@\{scale}")
      Ok({ ops: 3, draw_calls: 1, cpu_ms: 0.25, })
    },
    release: fn(_node) { calls.push("release") },
  })
  let (surface, session, registry, gpu) = appkit_backend_session()
  let node = session.get_node(gpu).unwrap().node
  let batch = appkit_backend_scene()
  // Native by default: CoreGraphics.
  assert_true(
    session.run_op("present_batch", target_id=gpu, arg=Bytes(batch))
    is Ok(Num(_)),
  )
  assert_eq(registry.renderer_of(node), Some("CoreGraphics"))
  assert_eq(calls, [])
  // Declarative switch.
  session.begin_batch()
  session.set_raw_prop(gpu, "backend", Str("webgpu"))
  session.end_batch()
  assert_eq(registry.present_batch(node, batch), Ok(3))
  assert_eq(registry.renderer_of(node), Some("Fake (Test)"))
  assert_eq(registry.last_present_ms_of(node), 0.25)
  match session.run_op("surface_info", target_id=gpu) {
    Ok(Str(s)) => assert_true(s.contains("\"renderer\":\"Fake (Test)\""))
    _ => fail("unexpected surface_info")
  }
  // Back to native releases the renderer's surface.
  session.begin_batch()
  session.set_raw_prop(gpu, "backend", Str("native"))
  session.end_batch()
  assert_true(registry.present_batch(node, batch) is Ok(_))
  assert_eq(registry.renderer_of(node), Some("CoreGraphics"))
  assert_eq(calls, ["present:metal:240x160@1", "release"])
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
  session.dispose()
  surface.close()
}

///|
test "gpu view presents through wgpu-native (Metal) on its CAMetalLayer" {
  let hub = @HostWebGPU.WebGpuCanvasHub::new(
    text=@HostAppleCg.CoreTextCanvasText::new(),
  )
  @UiGpu.install_gpu_batch_renderer(hub.batch_renderer())
  let (surface, session, registry, gpu) = appkit_backend_session()
  let node = session.get_node(gpu).unwrap().node
  registry.set_backend(node, "webgpu")
  let batch = appkit_backend_scene()
  for _ in 0..<3 {
    assert_eq(registry.present_batch(node, batch), Ok(3))
  }
  assert_eq(registry.renderer_error_of(node), "")
  assert_eq(registry.renderer_of(node), Some("WebGPU (Metal)"))
  assert_eq(hub.frames, 3)
  assert_eq(hub.last_error, "")
  guard hub.last_stats is Some(stats) else { fail("no frame stats") }
  assert_eq(stats.draw_calls, 1)
  assert_eq(stats.glyphs, 6)
  // Second+ frames reuse the atlas.
  assert_eq(stats.glyphs_rasterized, 0)
  // wgpu presents into a dedicated sublayer: a CAMetalLayer whose contents
  // held CoreGraphics frames never shows presented drawables.
  let sublayers = fn() {
    match registry.metal_layer_of(node) {
      Some(l) =>
        match l.as_calayer().sublayers() {
          Some(a) => a.count()
          None => 0UL
        }
      None => 0UL
    }
  }
  assert_eq(sublayers(), 1UL)
  registry.set_backend(node, "native")
  assert_eq(registry.present_batch(node, batch) is Ok(_), true)
  assert_eq(registry.renderer_of(node), Some("CoreGraphics"))
  assert_eq(sublayers(), 0UL)
  @UiGpu.uninstall_gpu_batch_renderer(@UiGpu.GPU_BACKEND_WEBGPU)
  session.dispose()
  surface.close()
  hub.destroy()
}
