///|
/// Bind WinUI 3's `ui:custom:canvas` Direct2D `SwapChainPanel` plugin onto
/// `surface` and `session`.
pub fn register_canvas_view(
  surface : WinUI3Surface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  // Canvas 2D measureText and canvas text alignment measure with
  // DirectWrite (Segoe UI, the canvas text face).
  @UiCanvas.install_text_measurer(
    Some(fn(text, size, weight) {
      surface.measure_text(text, size, weight, None, false).0
    }),
  )
  let spec = match surface.custom_views.get(@UiCanvas.CANVAS_VIEW_NAME) {
    Some(existing) => existing
    None => surface.make_winui3_canvas_spec()
  }
  @UiHost.define_native_component(
    surface,
    Some(session),
    @UiCanvas.CANVAS_VIEW_NAME,
    spec,
  )
}

///|
/// Default WinUI 3 horizontal plugin bundle: installs the Direct2D 2D Canvas
/// (`ui:custom:canvas`) and D3D11 GPU Surface (`ui:custom:gpu`) plugins on
/// `surface` + `session`. `webview` and `video` plugins are not yet bundled
/// on WinUI 3 and stay unregistered.
pub fn register_default_plugins(
  surface : WinUI3Surface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  register_canvas_view(surface, session)
  ignore(register_gpu_view(surface, session))
}
