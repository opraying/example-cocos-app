// Pure, zero-OS-FFI portable UI runtime (`native+js`): retained UI host session & SSR
// (`UiHost`, `HostDriverCore`, `UiGuest`, `HostTesting`, `HostSsr`) plus semantic native DSL,
// keyed reconciler, hosted kit registry, plugin bundle, and headless craft audit
// (`UiNative`, `UiNativeReconciler`, `UiKitHost`, `UiKitGuest`, `UiNativePlugins`, `UiNativeTesting`, `UiNativeSsr`, `UiNativeCaps`).

name = "opraying/ui-runtime"

version = "0.1.0"

repository = "https://github.com/opraying/mbt-ui-runtime"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "ui",
  "ui-runtime",
  "reconciler",
  "dsl",
  "plugins",
  "ssr",
  "testing",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Portable zero-OS-FFI UI runtime (`native+js`): retained host engine (`UiHost`, `HostDriverCore`, `UiGuest`, `HostTesting`, `HostSsr`), declarative `UiNative` DSL, LIS keyed `UiNativeReconciler`, `UiKitHost`/`UiKitGuest`, `UiNativePlugins`, and `UiNativeTesting`."

import {
  "opraying/reactive@0.1.8",
  "opraying/host-value@0.3.0",
  "opraying/taffy@0.3.17",
  "opraying/tailwind@0.5.13",
  "opraying/reconciler@0.1.8",
  "opraying/fabric@0.5.26",
  "opraying/ui@0.6.1",
  "opraying/ui-core@0.1.0",
  "opraying/ui-kit@0.7.33",
  "opraying/caps@0.4.2",
  "opraying/caps-ui@0.1.0",
}
