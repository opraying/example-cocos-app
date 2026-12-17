///|
/// Pure-native macOS executable entry point for the Authoring demo: mounts
/// `@app.authoring_demo_app()` onto a vibrant `NSWindow` via `UiAppKit` +
/// `UiNativeReconciler` — ZERO JavaScript engine! The System `Switch` spec
/// (`Custom("switch")` backed by a real `NSSwitch`) is registered on the
/// host session during mount (`setup_session`).

///|
fn main {
  let app = @AppKit.ns_app()
  ignore(
    app.set_activation_policy(@AppKit.NSApplicationActivationPolicy::regular()),
  )

  let window = @UiAppKit.make_vibrant_window(
    title="Authoring Demo",
    width=520.0,
    height=440.0,
    min_width=360.0,
    min_height=300.0,
  )
  let (surface, root) = @UiAppKit.mount_window(
    window,
    @app.authoring_demo_app(),
    (),
    setup_session=fn(surface, sess) {
      @UiAppKit.register_switch_system(surface, sess)
    },
  )

  let app_del = @AppKit.app_delegate(
    should_terminate_after_last_window_closed=fn(_) { true },
    on_will_terminate=fn(_) {
      root.dispose()
      surface.close()
    },
  )
  match app_del {
    Some(del) =>
      app.set_delegate(
        Some(@AppKit.NSApplicationDelegate::from_object(del.as_object())),
      )
    None => ()
  }

  window.make_key_and_order_front()
  app.activate()
  app.run()
  ignore(app_del)
}
