# opraying/ui-runtime

Portable, zero-OS-FFI UI runtime (`supported_targets = "native+js"`) combining the target-neutral retained host engine (`UiHost`, `HostDriverCore`, `HostGuestUi`, `HostTesting`, `HostSsr`) and the declarative UI runtime (`UiNative`, `UiNativeReconciler`, `UiKitHost`, `UiKitGuest`, `UiNativePlugins`, `UiNativeTesting`, `UiNativeSsr`, `UiNativeCaps`).

- **Supported targets**: `native+js` (zero platform FFI)

## Packages

| Package | Role |
| --- | --- |
| `opraying/ui-runtime/HostDriverCore` | `HostOps`, `HostMotionOps`, `DesignHub`, `PresentationHost` driver contracts |
| `opraying/ui-runtime/UiHost` | Target-neutral retained UI session, Taffy + Fabric layout/style resolution, and canvas/plugin registry |
| `opraying/ui-runtime/HostGuestUi` | `HostGuestUi` implementation over `opraying/ui-core/UiGuest` |
| `opraying/ui-runtime/HostTesting` | Headless `MockNativeHost` driver & testing harness |
| `opraying/ui-runtime/HostSsr` | Pure server-side HTML/CSS snapshot renderer for `UiHostSession` |
| `opraying/ui-runtime/UiNative` | Portable semantic DSL (`vstack`, `hstack`, `zstack`, `label`, `button`, router, animations, gestures, `UiKitComponents` re-exports) |
| `opraying/ui-runtime/UiNativeReconciler` | Keyed LIS tree reconciler (`mount_root`, `mount_into_session`, `MountedNativeRoot`) |
| `opraying/ui-runtime/UiKitHost`, `UiKitGuest` | Zero-VM hosted component registry (`69` specs + custom plugins) and guest `ComponentHost` adapter |
| `opraying/ui-runtime/UiNativePlugins` | Multi-window fail-fast `PluginBundle` & `try_prepare_mount` over `opraying/caps-ui/PluginSpec` |
| `opraying/ui-runtime/UiNativeTesting` | Headless `mount_root`, `TestDevice`, and `assert_ui_craft` |
| `opraying/ui-runtime/UiNativeSsr`, `UiNativeCaps` | Portable SSR adapter and `@CapSession` capability helpers |

## Usage

```json
"import": {
  "opraying/ui-runtime": "0.1.0"
}
```

Write shared components once in `native+js` against `UiNative`, test headlessly with `UiNativeTesting`, and pass `PreparedMount` to any backend shell (`UiAppKit`, `UiUIKit`, `UiGtk`, `UiAndroid`, `UiWinUI3`, `UiNativeDom` in `opraying/ui-native`).

## Runtime Caveats

- Strictly zero OS FFI (`objc2`, `jni`, `win32`, `linux`, `js`, `webgpu`, `hermes`, `motion` are excluded by design).
- Backend window surfaces and concrete platform drivers live in `opraying/ui-host` and `opraying/ui-native`.

## Changelog & License

Apache-2.0. See [LICENSE](LICENSE).
