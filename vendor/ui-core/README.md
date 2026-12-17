# `opraying/ui-core`

Pure, zero-FFI cross-platform UI protocol layer (`native+js`) shared between host engines (`opraying/ui-host`), JS runtimes (`opraying/ui-hermes`), declarative kits (`opraying/ui-kit`), charts/widgets, and community plugins.

## Packages

- `UiHostCore` — canonical `NativeKind`, `HostProp`, `HostEvent`, `ViewSessionContext`, custom-view specs, input/gesture/focus/zoom/rich-text/system-view helpers, and pure animation math (`AnimValue`, `Easing`).
- `UiCanvas` & `UiCanvas2D` — HDB1 2D draw-batch wire codec and web `CanvasRenderingContext2D` facade.
- `UiGpu` & `UiGpuView` — `ui:custom:gpu` surface protocol and generic `GpuViews::install` over `ViewSessionContext[Int32]`.
- `UiVideo` & `UiWebView` — canonical custom-view protocols (`ui:custom:video`, `ui:custom:webview`).
- `HostClock` — deterministic Ring-0 clock, timers, and I/O completion queue.
- `UiGuest` — engine-neutral `GuestUi`, `ComponentHost`, `GuestEvent`, and pure `UiHostCore` lowering helpers.
