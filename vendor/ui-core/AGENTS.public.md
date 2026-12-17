# `opraying/ui-core` — Agent Consumer Guide

## Architecture

`opraying/ui-core` is the zero-FFI UI protocol contract (`native+js`). Plugin authors, component kits (`opraying/ui-kit`), JS host adapters (`opraying/ui-hermes`), and native host engines (`opraying/ui-host`) depend on `opraying/ui-core` instead of pulling in Taffy/Tailwind/Fabric/platform FFI.

## Packages

- `UiHostCore`: `NativeKind`, `HostProp`, `HostPropValue`, `HostEvent`, `HostCustomViewSpec`, `ViewSessionContext`, `AnimValue`, `Easing`, `input`, `gestures`, `zoom`, `rich_text`, `system_views`.
- `UiCanvas` & `UiCanvas2D`: HDB1 binary draw-batch encoder/decoder and web Canvas 2D API.
- `UiGpu` & `UiGpuView`: `ui:custom:gpu` custom-view protocol & `GpuViews::install`.
- `UiVideo` & `UiWebView`: custom-view command/prop protocols.
- `HostClock`: deterministic timer & completion queue.
- `UiGuest`: `GuestUi`, `ComponentHost`, `GuestEvent`, `parse_kind`, `lower_event`.

## Common Usage Patterns

- Author a plugin view factory taking `&@UiHostCore.ViewSessionContext[Node]` so it installs onto `UiHostSession[Node]` or any test mock without depending on `opraying/ui-host`.
- Build declarative 2D canvases by encoding `@UiCanvas.DrawBatch` commands via `@UiCanvas2D` or `@UiCanvas` and listening for `Custom("resize", [Num(w), Num(h)])` when `resize_enabled=true`.

## Consumer Invariants & Pitfalls

- `opraying/ui-core` intentionally excludes layout (`taffy`), styling (`tailwind`/`fabric`), and native view sessions (`UiHost`). Concrete runtime apps obtain `UiHostSession` via `opraying/ui-native` or `opraying/ui-host`.
