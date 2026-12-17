# `opraying/ui-runtime` — Agent Consumer Guide

## Architecture

`opraying/ui-runtime` provides the portable (`native+js`, zero OS FFI) UI engine and declarative authoring runtime: retained `UiHostSession` layout/style execution (`UiHost`, `HostTesting`, `HostSsr`), the semantic DSL (`UiNative`), keyed reconciler (`UiNativeReconciler`), plugin bundle (`UiNativePlugins`), and hosted component registry (`UiKitHost`, `UiKitGuest`).

## Packages

- `HostDriverCore`, `UiHost`, `HostGuestUi`, `HostTesting`, `HostSsr`: Retained host session, driver contracts, guest host adapter, and headless mock/SSR hosts.
- `UiNative`, `UiNativeReconciler`, `UiKitHost`, `UiKitGuest`, `UiNativePlugins`, `UiNativeTesting`, `UiNativeSsr`, `UiNativeCaps`: Declarative component DSL, LIS reconciler, plugin orchestration, and craft audit testing.

## Common Usage Patterns

- Author portable app packages against `UiNative` and test headlessly with `@UiNativeTesting.mount_root`.
- Package multi-window third-party plugins with `@UiNativePlugins.PluginBundle` + `try_prepare_mount` and hand the resulting `PreparedMount` to platform shells in `opraying/ui-native`.

## Consumer Invariants & Pitfalls

- Do not import platform backends (`opraying/ui-native/UiAppKit`, etc.) into `native+js` shared app modules; pass `PreparedMount` from shared code to a thin OS entrypoint.
