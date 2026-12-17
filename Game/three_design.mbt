///|
/// Design size of the three/video demo pages (960x640). The demo
/// builders that genuinely need native-only packages
/// (`BackendWebGpu`, `VideoHost`, three native bits) live in
/// `../GameNative`; this portable constant stays in `Game` so
/// existing `@game.three_design` call sites (UiCore page framing,
/// cmd/Macos runners) keep working unchanged on every target.
/// `GameNative`'s moved `three_demo.mbt` defines the same value
/// for its own package.

///|
pub let three_design : @math.Size = { width: 960, height: 640, }
