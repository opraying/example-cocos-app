// Portable OS capability contracts: one package per capability (driver
// trait + host + memory driver), the binary packet codec, and the
// CapBundle that holds one driver per capability. No UI framework, no JS
// engine; platform drivers live in opraying/caps-native.

name = "opraying/caps"

version = "0.4.2"

repository = "https://github.com/opraying/mbt-caps"

readme = "README.md"

license = "Apache-2.0"

keywords = [
  "capabilities",
  "os",
  "filesystem",
  "clipboard",
  "notifications",
  "crypto",
  "cross-platform",
  "moonbit",
]

preferred_target = "native"

supported_targets = "native+js"

description = "Portable OS capability contracts for MoonBit: driver traits, hosts and memory drivers for fs, clipboard, crypto, db, window, tray, audio, notifications, device, auth, push and more, plus CapBundle and the capability packet codec."

import {
  "opraying/host-value@0.3.0",
  "opraying/reactive@0.1.8",
}
