// Pure-MoonBit headless behaviors, primitive specs, agent bridge, design-system part recipes,
// and portable UI kit (`native + js`, zero platform FFI).
// Shared by `holt`, `opraying/ui-native`, and Design System Studio.

name = "opraying/ui-kit"

version = "0.7.33"

repository = "https://github.com/opraying/mbt-ui-kit"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "ui",
  "ui-kit",
  "ui-sdk",
  "headless",
  "components",
  "design-system",
  "tailwind",
  "agent",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Zero-FFI cross-platform headless UI behaviors, ui-sdk.dev-inspired Primitive Spec & Agent Bridge, 236-key DesignSystemSpec part recipes, and portable component kit for MoonBit (native + js)"

import {
  "opraying/colors@0.4.3",
  "opraying/tailwind@0.5.13",
  "opraying/fabric@0.5.26",
  "opraying/reactive@0.1.8",
  "opraying/ui@0.6.1",
  "opraying/ui-core@0.1.0",
}
