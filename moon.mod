// Cocos MBT Playground — opraying/cocos2d core + opraying backends
// (WebGPU + objc2/AppKit on macOS), packaged with mx (opraying/xtool).
//
// The engine core (opraying/cocos2d) and sibling platform repos resolve
// from the registry or via the shared mbt-workspace (`core/env.sh`);
// the backends here replace its sokol/WebGL backends with opraying/webgpu (native Metal executor + browser
// navigator.gpu) hosted in AppKit windows via opraying/objc2.

name = "opraying/example-cocos-app"

version = "0.1.0"

readme = "README.md"

repository = "https://github.com/opraying/example-cocos-app"

license = "Apache-2.0"

keywords = [ "game", "2d", "cocos2d", "webgpu", "moonbit" ]

preferred_target = "native"

supported_targets = "native+js"

description = "Cocos2d.mbt core on opraying WebGPU/objc2 backends, mx-packaged"

import {
  "opraying/cocos2d@0.0.1",
  "opraying/webgpu@0.6.7",
  "opraying/objc2@0.9.10",
  "opraying/jni@0.1.15",
  "opraying/ui-host@0.1.69",
  "opraying/ui-runtime@0.1.0",
  "opraying/ui-core@0.1.0",
  "opraying/caps@0.4.2",
  "opraying/caps-native@0.1.4",
  "opraying/webaudio@0.5.14",
  "opraying/js@0.2.3",
  "opraying/typegpu@0.1.0",
  "opraying/three@0.2.0",
}
