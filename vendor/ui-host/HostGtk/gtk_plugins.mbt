///|
/// Bind GTK4's `ui:custom:canvas` plugin (`GtkSurface::make_gtk_canvas_spec`)
/// onto `surface` and `session`.
pub fn register_canvas_view(
  surface : GtkSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  // Canvas 2D measureText and canvas text alignment measure with Pango.
  @UiCanvas.install_text_measurer(Some(gtk_canvas_text_advance))
  let spec = match surface.custom_views.get(@UiCanvas.CANVAS_VIEW_NAME) {
    Some(existing) => existing
    None => surface.make_gtk_canvas_spec()
  }
  @UiHost.define_native_component(
    surface,
    Some(session),
    @UiCanvas.CANVAS_VIEW_NAME,
    spec,
  )
}

///|
/// Default GTK4 horizontal plugin bundle: installs the 2D Canvas
/// (`ui:custom:canvas`) and GPU Surface (`ui:custom:gpu`) plugins on `surface` +
/// `session`. GTK4 has no default `webview` or `video` custom-view plugins yet,
/// so those remain unregistered (falling back to the host fallback label).
pub fn register_default_plugins(
  surface : GtkSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  register_canvas_view(surface, session)
  ignore(register_gpu_view(surface, session))
}
