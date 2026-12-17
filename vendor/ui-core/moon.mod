// Zero-FFI UI host/guest protocol layer: events, props, animation math,
// HDB1 Canvas & Canvas2D, GPU/Video/WebView contracts, ViewSessionContext,
// deterministic HostClock, and engine-neutral UiGuest traits (native+js).

name = "opraying/ui-core"

version = "0.1.0"

repository = "https://github.com/opraying/mbt-ui-core"

readme = "README.md"

license = "Apache-2.0"

keywords = [ "ui", "ui-core", "canvas", "hdb1", "guest", "protocol", "moonbit" ]

preferred_target = "native"

supported_targets = "native+js"

description = "Pure, zero-FFI UI protocol layer (`UiHostCore`, `ViewSessionContext`, `UiCanvas`, `UiCanvas2D`, `UiGpu`, `UiGpuView`, `UiVideo`, `UiWebView`, `HostClock`, `UiGuest`) shared across native hosts, JS engines, UI kits, and community plugins (`native+js`)."

import {
  "opraying/colors@0.4.3",
  "opraying/reactive@0.1.8",
  "opraying/host-value@0.3.0",
}
