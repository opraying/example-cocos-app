///|
/// Default AppKit horizontal plugin bundle: installs the 2D Canvas
/// (`ui:custom:canvas`), `CAMetalLayer` GPU Surface (`ui:custom:gpu`),
/// `WKWebView` (`ui:custom:webview`), and `AVPlayerLayer` Video
/// (`ui:custom:video`) plugins on the given `AppKitSurface` + `UiHostSession`.
pub fn register_default_plugins(
  surface : AppKitSurface,
  session : @UiHost.UiHostSession[Int32],
) -> Unit {
  register_canvas_view(surface, session)
  ignore(register_gpu_view(surface, session))
  ignore(register_webview_view(surface, session))
  ignore(register_video_view(surface, session))
}
