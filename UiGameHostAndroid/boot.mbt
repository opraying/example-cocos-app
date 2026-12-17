///|
/// Android shell for the embedded playground: builds an `AndroidSurface` +
/// `UiHostSession` on the activity, registers `ui:custom:gpu` over a shared
/// `WebGpuCanvasHub`, mounts the menu, and drives engine ticks via
/// `AndroidSurface::start_frame_loop`. Zero `objc2`, zero `VideoHost`.
pub fn boot(
  activity : @AndroidApp.Activity,
  seconds~ : Double = 0.0,
) -> (@HostAndroid.AndroidSurface, @uicore.UiPlayground) {
  let surface = @HostAndroid.AndroidSurface::new(activity)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let text_raster = @HostAndroid.AndroidCanvasText::new()
  let gpu_hub = @HostWebGPU.WebGpuCanvasHub::new(text=text_raster)
  let caps = @uicore.GameCaps::new(open_gpu=fn(ev, cb) {
    let res : Result[&@core.GameGpu, String] = match
      gpu_hub.acquire_engine_surface(
        ev.host_node_id,
        ev.surface,
        ev.pixel_width,
        ev.pixel_height,
      ) {
      Ok(handle) =>
        Ok(
          (
            @wgpu_native.NativeEngineGpu::new(
              handle,
              ev.pixel_width,
              ev.pixel_height,
              ev.scale,
              text=text_raster,
            ) : &@core.GameGpu),
        )
      Err(e) => Err(e)
    }
    cb(res)
  })
  let pages = @uicore.PageFactories::new(
    attach_three=fn(gpu, ev, controls) {
      @gamenative.build_three_demo_direct(
        gpu,
        ev.width,
        ev.height,
        ev.scale,
        orbit=controls,
      )
    },
    attach_gltf=fn(gpu, ev, controls) {
      @gamenative.build_gltf_demo_direct(
        gpu,
        ev.width,
        ev.height,
        ev.scale,
        orbit=controls,
      )
    },
    attach_defender=fn(gpu, audio) { @gamenative.build_defender(gpu, audio) },
    attach_configurator=fn(gpu, ev, controls, audio) {
      let (d, on_resize, state, cycle, on_dispose) = @gamenative.build_configurator_direct(
        gpu,
        ev.width,
        ev.height,
        ev.scale,
        orbit=controls,
        audio~,
      )
      (
        d,
        on_resize,
        fn() { @gamenative.configurator_status_label(state) },
        cycle,
        on_dispose,
      )
    },
  )
  let playground = @uicore.UiPlayground::new(session, caps, pages~, seconds~)
  @HostAndroid.register_gpu_view(
    surface,
    session,
    on_gpu_ready=fn(ev) { playground.on_gpu_surface_ready(ev) },
    on_gpu_resize=fn(ev) { playground.on_gpu_surface_resize(ev) },
    on_surface_destroy=fn(_id, _handle) { playground.on_gpu_surface_destroy() },
  )
  ignore(
    session.add_global_event_sink(fn(id, ev) { playground.on_event(id, ev) }),
  )
  playground.build_menu()
  let stop_loop = surface.start_frame_loop(fn(ts_ms) {
    playground.tick_at(ts_ms)
  })
  playground.set_cancel_display(stop_loop)
  (surface, playground)
}
