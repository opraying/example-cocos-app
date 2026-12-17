// Framework-agnostic retained UI host engine & cross-platform native backends (native + js).
// Consumed by `opraying/ui-native`, `Holt`, and `opraying/ui-kit` runtimes with zero `@Ui` or VM coupling.

name = "opraying/ui-host"

version = "0.1.69"

repository = "https://github.com/opraying/mbt-ui-host"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "ui",
  "ui-host",
  "native",
  "appkit",
  "uikit",
  "android",
  "gtk4",
  "win32",
  "winui3",
  "dom",
  "taffy",
  "fabric",
  "motion",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Framework-agnostic imperative UI host engine (UiHost / FabricStyle / Taffy / motion) and 7 pure-UI platform backends (AppKit, UIKit, Android, GTK4, Win32, WinUI3, DOM) + headless HostTesting + the engine-neutral UiGuest contract, with zero opraying/ui, ui-kit, or VM dependencies."

import {
  "opraying/reactive@0.1.8",
  "opraying/taffy@0.3.17",
  "opraying/tailwind@0.5.13",
  "opraying/fabric@0.5.26",
  "opraying/motion@0.3.10",
  "opraying/objc2@0.9.9",
  "opraying/linux@0.1.14",
  "opraying/jni@0.1.15",
  "opraying/win32@0.1.21",
  "opraying/js@0.2.3",
  "opraying/host-value@0.3.0",
  "opraying/webgpu@0.6.7",
  "opraying/colors@0.4.3",
  "opraying/ui-core@0.1.0",
  "opraying/ui-runtime@0.1.0",
}
