// Pure-MoonBit UI framework (`native + js` zero-FFI core + `opraying/js` Web DOM host).

name = "opraying/ui"

version = "0.6.1"

repository = "https://github.com/opraying/mbt-ui"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "ui",
  "tea",
  "elm-architecture",
  "signals",
  "ssr",
  "html",
  "dom",
  "moonbit",
]

preferred_target = "js"

supported_targets = "native+js"

description = "Pure-MoonBit UI framework: Signal-backed Fractal TEA, async commands & SWR queries, HTML SSR, testing, and Web DOM over opraying/js"

import {
  "opraying/js@0.2.3",
  "opraying/reactive@0.1.8",
}
