name = "opraying/motion"

version = "0.3.10"

repository = "https://github.com/opraying/mbt-motion"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "motion",
  "animation",
  "spring",
  "timeline",
  "state-machine",
  "svg",
  "core-animation",
  "waapi",
  "ui",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Unified MoonBit motion library: zero-FFI declarative vector scene/state-machine engine, closed-form spring & Hermite curve fitter, compositor-first UI transition lowering (MotionCore/Curve/Lower/Ui/Widget), Apple Core Animation & Metal backend (MotionCa), and Web WAAPI backend (MotionWaapi)"

import {
  "opraying/colors@0.4.3",
  "opraying/objc2@0.9.9",
  "opraying/js@0.2.3",
}
