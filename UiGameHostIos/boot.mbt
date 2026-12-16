///|
/// iOS shell for the embedded playground: builds a `UIKitSurface` +
/// session on the scene window, registers the `ui:custom:gpu` surface
/// plugin, shows the menu, and drives engine ticks from the window's
/// `CADisplayLink`. All page/engine state lives in `@core.UiPlayground`
/// (shared with the macOS shell).

///|
pub fn boot(
  win : @UIKit.UIWindow,
  seconds~ : Double = 0.0,
) -> @core.UiPlayground {
  let surface = @HostUIKit.UIKitSurface::new(win)
  let session = @UiHost.UiHostSession::new(surface.host_ops())
  let playground = @core.UiPlayground::new(session, seconds~)
  ignore(
    @HostUIKit.register_gpu_view(
      surface,
      session,
      on_surface_ready=fn(ev) {
        playground.on_surface_ready(
          ev.metal_layer,
          ev.pixel_width,
          ev.pixel_height,
          ev.scale,
        )
      },
      on_surface_resize=fn(ev) {
        playground.on_resize_dims(ev.pixel_width, ev.pixel_height, ev.scale)
      },
      on_surface_destroy=fn(_id, _handle) { playground.on_destroy_surface() },
    ),
  )
  ignore(
    session.add_global_event_sink(fn(id, ev) { playground.on_event(id, ev) }),
  )
  playground.build_menu()
  let sub = win
    .as_uiview()
    .on_display_frame(
      fn(ts_ms) { playground.tick_at(ts_ms) },
      preferred_frame_rate_range=@QuartzCore.CAFrameRateRange::new(
        60.0, 120.0, 120.0,
      ),
    )
  playground.set_display_sub(sub)
  playground
}
