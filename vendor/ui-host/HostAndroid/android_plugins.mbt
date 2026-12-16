///|
/// Default Android horizontal plugin entrypoint. Android does not bundle
/// native `ui:custom:canvas` / `gpu` / `webview` / `video` plugins yet, so this
/// stays an honest no-op (`session.has_native_view(...)` remains truthful and
/// callers fall back cleanly via `UiHostSession`).
pub fn register_default_plugins(
  _surface : AndroidSurface,
  _session : @UiHost.UiHostSession[Int32],
) -> Unit {
  ()
}
