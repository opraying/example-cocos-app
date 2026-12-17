# Cocos MBT Playground

`opraying/example-cocos-app` — the integration app for the GPU stack: the
[opraying/cocos2d.mbt](https://github.com/opraying/cocos2d.mbt) engine core
and [opraying/three.mbt](https://github.com/opraying/three.mbt) composed
over **opraying backends**: `opraying/webgpu` (native wgpu executor) hosted
in an AppKit/CAMetalLayer window via `opraying/objc2`, with caps host
capabilities (audio, video, image decode, gamepad, http) injected by the
shells, packaged with `mx` (`opraying/xtool`). Modeled on
`opraying/editor`'s layout. Architecture: `../../mbt-platforms/GPU_STACK_ARCHITECTURE.md`;
repo/patch ledger: `../../mbt-platforms/GPU_STACK_CONSOLIDATION_PLAN.md`.

## Layout

| Path | Role |
| --- | --- |
| `../../github/cocos2d.mbt` (shared workspace member) | `opraying/cocos2d` engine core (MIT, our fork), attached via the shared workspace — no vendored copy. Core packages (`math`, `scene`, `director`, `render`, …) are target-independent; its sokol/WebGL backends are unused here |
| `../../github/mbt-ui-host/`, `mbt-ui-runtime/`, `mbt-ui-core/`, `mbt-caps*/`, `mbt-ui*/`, `mbt-fabric/`, `mbt-taffy/`, `mbt-reactive/`, `mbt-host-value/`, `mbt-motion/`, `mbt-tailwind/`, `mbt-colors/`, `mbt-reconciler/`, `mbt-objc2/`, `mbt-typegpu/`, `three.mbt` (workspace members) | Platform/UI/caps dependencies referenced directly from sibling checkouts (no vendored copies, no version bumps). Remaining pins (jni, linux, win32, js) resolve from the local registry |
| `BackendWebGpu/` | New backend: `CocosGpu` submits a cocos `RenderPlan` to `opraying/webgpu` with one WGSL shader; `AppleMetalHost` provides the `CAMetalLayer` surface; `run_game` hosts it in an AppKit window (timer tick, mouse/key input) |
| `Game/` | Portable demos only (js-compatible): fireworks logic, widgets, engine video fixture; native-only demos live in `GameNative/` |
| `GameNative/` | Native-only demos: three ocean, caps video sprite, Orbit Defender game, Aurora configurator (GLTF/HDR/TypeGPU-halo showcase) |
| `OrbitControls/` | Platform-neutral orbit camera component (Pan/Scroll input, damping, auto-rotate) |
| `AudioCaps/` | Game `AudioDriver` seam over caps `AudioGraphDriver` (macOS factory; WAV decode helper) |
| `ImageHost/` | ImageIO-backed host image decoder registered with three loaders |
| `VideoHost/` | caps `VideoDriver`-backed frame provider registered with three core |
| `HttpHost/` | caps URLSession-backed synchronous fetcher registered with three loaders |
| `BackendWebGPUWeb/` | Browser backend (`GpuBrowser`); registers the JS caps video provider |
| `Game/dissolve_shader.mbt`, `Game/gallery_shaders.mbt`, `Game/life_compute.mbt` (+ generated `.gpu.mbt`, `opraying/typegpu` from `../../github/mbt-typegpu`) | TypeGPU-marked bodies (dissolve + gallery warps/reveals + compute Game-of-Life kernel), lowered to WGSL at startup; fragment effects run as custom engine shaders with `{t, phase}` binding-4 uniforms, the compute kernel dispatches ping-pong storage buffers into a storage texture. Helpers named after WGSL builtins live in the unscanned `shader_gallery.mbt`. Regenerate after editing marked fns (see below) |
| `Game/shader_gallery.mbt` | `--demo shaders` scene: 4x2 grid of the TypeGPU effects over a procedural test texture |
| `UiCore/` | Platform-neutral embedded core: `UiPlayground` page state machine (Menu → Game/Three/Video/Gltf/Configurator/Defender), engine attach/rebind, Pan/pointer/scroll/gamepad input forwarding, display-link ticking |
| `UiGameHost/` | macOS shell: AppKit window + `AppKitSurface` session, `register_gpu_view`, keyboard monitor, display-link subscription |
| `UiGameHostIos/` | iOS shell: `UIKitSurface` session + `ui:custom:gpu` registration + display-link on the scene window |
| `BackendMacos/` | Standalone macOS host (AppKit window + `run_game`), split from the cross-platform `BackendWebGpu` so iOS builds stay AppKit-free |
| `AudioWebAudio/` | Fallback `AudioDriver` over `opraying/webaudio`'s live CoreAudio backend, used when a shell injects no factory; pumped from a Director fixed system |
| `cmd/Macos/` | Thin macOS runner (like design-studio's): parse `--seconds`/`--smoke`, build host+game, run |
| `cmd/UiMacos/` | Embedded-mode runner + its own `mx.jsonc` (`mx pack -C . -m cmd/UiMacos/mx.jsonc …`, macOS + iOS entries) |
| `cmd/Ios/` | iOS runner (`@UIKit.run_scene_app`); `--autostart` jumps straight to the game page for simulator smoke runs |
| `mx.jsonc` | Unified `mx` manifest (macOS entry, adhoc signing) |
| `cmd/Web/` | Browser runner (fireworks by default; `?demo=video` for the caps video demo) |
| `scripts/` | `setup-env.sh` (toolchain + local-registry env), `ci.sh` (one-shot gate), `check-fmt.sh` (scoped formatting) |

## Demos

| Demo | Embedded UI host (`cmd/UiMacos --page …`) | Standalone (`cmd/Macos --demo …`) |
| --- | --- | --- |
| Fireworks (cocos game + caps audio) | `game` | `fireworks` (default) |
| Orbit Defender (full game loop) | `defender` | `defender` |
| three ocean (direct canvas present) | `three` | `three` (RT blit) |
| GLTF showroom (loader stack) | `gltf` | — |
| Aurora configurator (three + TypeGPU halo) | `configurator` | `configurator` |
| Caps video sprite (AVFoundation frames) | `video` | `video` |
| TypeGPU shader gallery (12 effects) | — | `shaders` |
| Widgets / tile world | — | `widgets` / `tile_world` |

## Build & run

```bash
cd cocos-app
source scripts/setup-env.sh

moon check --target native cmd/Macos      # type-check the whole graph
mx check                                   # validate mx.jsonc
mx pack -t macos-arm64 --release           # -> dist/macos-arm64/Cocos MBT Playground.app
mx run -t macos-arm64 --release -- --seconds 6   # 6s smoke run, auto-quits
open -a "dist/macos-arm64/Cocos MBT Playground.app" --args --seconds 10
mx dev                                     # watch-restart dev loop

# Embedded UI-host mode (menu -> Start -> canvas):
moon build --target native --release cmd/UiMacos
_build/native/release/build/opraying/example-cocos-app/cmd/UiMacos/UiMacos.exe --seconds 30
mx pack -C . -m cmd/UiMacos/mx.jsonc -t macos-arm64 --release
open -a "dist/macos-arm64/Cocos MBT Playground UI.app" --args --seconds 10
```

Interactivity: click/tap anywhere to launch a rocket; `Esc` quits,
`Cmd-Q` quits. The automatic show launches rockets on its own.

## Verified (2026-12-17, macOS arm64)

- Embedded UI host pages all live: Fireworks (caps audio), Orbit Defender
  (full game loop + caps video attract), three ocean (direct canvas
  present + OrbitControls), caps video sprite, GLTF showroom,
  Aurora configurator (TypeGPU compute halo). Standalone `--demo` paths
  (fireworks/widgets/shaders/three/video/tile_world/defender/configurator)
  run clean; `cmd/Web` builds for js with a `?demo=video` path
  (browser-runtime smoke not yet performed).

## Verified (2026-12-16, macOS arm64)

- `moon check --target native cmd/Macos`: clean (0 warnings).
- `mx check`: 0 errors. `mx pack -t macos-arm64 --release`: produces a
  signed (adhoc) 5.3 MB `.app`; `mx inspect` validates the bundle.
- The bundled app runs Fireworks in a real AppKit/Metal window:
  additive glow sprites, vertex-color buildings, gradient sky, pixel-font
  hint, timed auto-show — visually equivalent to the upstream JS demo.
- Shader Gallery (`--demo shaders`): all 12 tiles verified live on
  macOS standalone — 11 TypeGPU fragment effects (dissolve/radial/
  angular reveals, ripple/swirl/flag/bulge warps, mirror kaleido,
  pixelate, UV transform, disco) plus a compute Game of Life
  (TypeGPU `@compute` kernel, ping-pong storage buffers,
  storage-texture display), animated from the fixed step.
- Per-frame CPU: ~1–3 ms director tick + ~3–4 ms batch/submit. Frame
  pacing is `CADisplayLink`-driven in both hosts (60–120 Hz target
  range); measured ~49 fps for the standalone binary in a cluttered
  multi-window session (occlusion pauses display links; CPU cost per
  frame stays ~5 ms).

## Regenerating the TypeGPU shader

```bash
# from the mbt-typegpu checkout; writes *.gpu.mbt next to each source
moonx scripts/prebuild.mbtx <cocos-app>/Game/dissolve_shader.mbt
moonx scripts/prebuild.mbtx <cocos-app>/Game/gallery_shaders.mbt
moonx scripts/prebuild.mbtx <cocos-app>/Game/life_compute.mbt
./scripts/check-fmt.sh write   # the generator's style is not moonfmt-clean
```

## Known limitations / next steps

- 能力缺口与路线图见 [docs/GAP-ROADMAP.md](docs/GAP-ROADMAP.md)。
- **Surface resize (FIXED app-side)**:
  `CocosGpu::sync_size` resized the `CAMetalLayer` drawable directly
  without updating the host's reported size, so the `opraying/webgpu`
  executor kept a stale `gpu_surface_size`, misjudged the surface as
  size-mismatched, and took its staged (offscreen+blit) present path,
  whose blit bind group then failed validation ("BindGroup invalid")
  on the first frame after any resize. `gpu_surface_size` now reads
  the layer's live `drawableSize` (both hosts), so resizes take the
  direct path and work (verified at design 960x640, which resizes on
  tick 1). The executor's staged path itself remains suspect for
  genuinely mismatched hosts — worth a look in `mbt-webgpu`.
- **Compute is minimal**: `GpuCore::dispatch_compute` covers storage
  buffers/uniforms/storage textures with auto layouts, but there are
  no atomics, workgroup-memory/barrier builtins, or indirect dispatch
  in the TypeGPU lowering yet; the Holt/workbench compute examples
  (boids, fluid) need those next.
- **Audio wired** (`AudioWebAudio` over `opraying/webaudio`): launch/burst
  SFX play through the live CoreAudio context in both macOS hosts and
  the iOS build; `M` toggles master mute. Not audible-verified in the
  headless session (graph runs crash-free under sustained play calls).
- **System fonts wired** (`CocosGpu::system_font`): glyphs rasterized by
  the shared ui-host `CoreTextCanvasText` and packed into a cocos atlas;
  the in-game hint now renders in a real font. Limitation: the shared
  rasterizer picks its own family (Helvetica Neue + fallback), so the
  `family` argument is currently ignored; ascent/descent are derived
  from glyph boxes instead of `CTFontGetAscent/Descent`.
- **iOS wired**: `mx pack -C . -m cmd/UiMacos/mx.jsonc -t ios-sim-arm64`
  produces a simulator `.app` (verified install + launch on iPhone 18
  Pro simulator; `--autostart` reaches the game page, safe-area padded
  overlay, letterboxed canvas). Tap-to-launch and Back need input
  injection to exercise in this environment (no Simulator window
  available here); the same `UiCore` code paths are proven on macOS.
- **Embedded mode (verified 2026-12-16)**: the UI build (`cmd/UiMacos`)
  starts on a native menu page (ui-host `Label`/`Button` nodes); Start
  mounts a `ui:custom:gpu` node, the surface-ready callback attaches
  `CocosGpu` to the host-provided `CAMetalLayer`, and Fireworks runs
  inside the UI tree under a Back/Pause overlay. Canvas taps launch
  rockets at the tapped position; Pause freezes via
  `Director::set_paused`; Back unmounts to the menu. Debug lifecycle
  traces go to `$COCOS_APP_DEBUG_LOG` when set. Verified lifecycle:
  surface destroy freezes the retained Director; remount rebinds fresh
  textures (`Game::rebind`) and resumes mid-effect (no restart);
  keyboard is intercepted by the host (`on_local_events` monitor),
  forwarded to the Director, and Esc returns to the menu. Remaining
  simplifications: the destroy callback does not fire on node removal
  (we detach manually in `show_menu`, which is idempotent with it).
- **Web wired**: `mx pack -t web --release` produces the browser build
  (WebGPU executor + DOM canvas); verified in Chrome at 61 fps with
  tap-to-launch input (screenshot in scratchpad evidence). The
  embedded (menu) web variant via HostDom is the next step.
- **Other platforms**: the same backend contract maps to
  - iOS: `opraying/objc2` UIKit + `CAMetalLayer` host (see
    `opraying/webgpu`'s `apple_window/ios` example);
  - Android: `opraying/jni` `SurfaceView → ANativeWindow` host (see
    `opraying/webgpu`'s `android_window` example, Vulkan swapchain);
  - Browser: `opraying/webgpu`'s `WebGPUBrowser` executor over a canvas.
  `mx` already packs `.ipa` / `.apk` / `.aab` / `.deb` / `.msix` targets.
- **Upstream core untouched**: integration is additive (`BackendWebGpu` +
  `Game` + runner). Backend contributions belong upstream behind its
  `app/` facade seam when mature.
