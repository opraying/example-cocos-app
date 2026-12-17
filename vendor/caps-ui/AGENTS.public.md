# opraying/caps-ui Consumer Guide

## Architecture

`opraying/caps-ui` bridges engine-agnostic capability sessions (`@CapSession.CapSession`) into pure zero-FFI `@Ui.UiComp` dependency injection (`@Ui.Layer`) without global singletons or OS/Hermes dependencies. For native `MountedNativeRoot` attachment and multi-layer plugin assembly, use `opraying/ui-native/UiNativeCaps` and `opraying/ui-native/UiNativePlugins`.

## Packages

- `opraying/caps-ui/CapsUi` (`native+js`)
- `opraying/caps-ui/PluginSpec` (`native+js`)

## Common Usage Patterns

Provide per-window capabilities via `@Ui.UiComp::provide(comp, @CapsUi.tray_layer(caps))`, or use `@CapsUi.cap_ns_channel_sub` for namespace-scoped custom capability event streams.
