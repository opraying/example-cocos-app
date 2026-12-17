# Cocos MBT Playground

`opraying/cocos-app` — a small integration app that runs the upstream
[opraying/cocos2d.mbt](https://github.com/opraying/cocos2d.mbt) engine core
on **opraying backends**: `opraying/webgpu` (native wgpu executor) hosted in
an AppKit/CAMetalLayer window via `opraying/objc2`, packaged with
`mx` (`opraying/xtool`). Modeled on `opraying/design-studio`'s layout.

## Layout

| Path | Role |
| --- | --- |
| `../../github/cocos2d.mbt` (workspace member) | `opraying/cocos2d` engine core (MIT, our fork), referenced directly via `moon.work` — no vendored copy. Core packages (`math`, `scene`, `director`, `render`, …) are target-independent; its sokol/WebGL backends are unused here |
| `../../github/mbt-ui-host/`, `mbt-ui-runtime/`, `mbt-ui-core/`, `mbt-caps*/`, `mbt-ui*/`, `mbt-fabric/`, `mbt-taffy/`, `mbt-reactive/`, `mbt-host-value/`, `mbt-motion/`, `mbt-tailwind/`, `mbt-colors/`, `mbt-reconciler/` (workspace members) | UI stack dependencies referenced directly from sibling checkouts (no vendored copies, no version bumps). Remaining pins (objc2, jni, linux, win32, js) resolve from the local registry |
| `BackendWebGpu/` | New backend: `CocosGpu` submits a cocos `RenderPlan` to `opraying/webgpu` with one WGSL shader; `AppleMetalHost` provides the `CAMetalLayer` surface; `run_game` hosts it in an AppKit window (timer tick, mouse/key input) |
| `Game/` | Fireworks game adapted from upstream `examples/fireworks` (no audio / system-font text yet; hint uses upstream's 3×5 pixel font) |
| `Game/dissolve_shader.mbt`, `Game/gallery_shaders.mbt`, `Game/life_compute.mbt` (+ generated `.gpu.mbt`, `opraying/typegpu` from `../../github/mbt-typegpu`) | TypeGPU-marked bodies (dissolve + gallery warps/reveals + compute Game-of-Life kernel), lowered to WGSL at startup; fragment effects run as custom engine shaders with `{t, phase}` binding-4 uniforms, the compute kernel dispatches ping-pong storage buffers into a storage texture. Helpers named after WGSL builtins live in the unscanned `shader_gallery.mbt`. Regenerate after editing marked fns (see below) |
| `Game/shader_gallery.mbt` | `--demo shaders` scene: 4x2 grid of the TypeGPU effects over a procedural test texture |
| `UiCore/` | Platform-neutral embedded core: `UiPlayground` page state machine (Menu → Game), engine attach/rebind, input forwarding, display-link ticking |
| `UiGameHost/` | macOS shell: AppKit window + `AppKitSurface` session, `register_gpu_view`, keyboard monitor, display-link subscription |
| `UiGameHostIos/` | iOS shell: `UIKitSurface` session + `ui:custom:gpu` registration + display-link on the scene window |
| `BackendMacos/` | Standalone macOS host (AppKit window + `run_game`), split from the cross-platform `BackendWebGpu` so iOS builds stay AppKit-free |
| `AudioWebAudio/` | Cocos audio surface (`create_pcm`/`play`/`set_master_volume`) over `opraying/webaudio`'s live CoreAudio backend; pumped from a Director fixed system |
| `cmd/Macos/` | Thin macOS runner (like design-studio's): parse `--seconds`/`--smoke`, build host+game, run |
| `cmd/UiMacos/` | Embedded-mode runner + its own `mx.jsonc` (`mx pack -C . -m cmd/UiMacos/mx.jsonc …`, macOS + iOS entries) |
| `cmd/Ios/` | iOS runner (`@UIKit.run_scene_app`); `--autostart` jumps straight to the game page for simulator smoke runs |
| `mx.jsonc` | Unified `mx` manifest (macOS entry, adhoc signing) |
| `scripts/ci.sh` | One-shot gate: fmt check → `moon check --deny-warn` → release build → `mx check`/`mx pack` |

## Build & run

```bash
cd cocos-app
export MOON_WORK="$PWD/moon.work"
export MOON_HOME="/Users/kee/Workspace/mbt-platforms/local-registry/moon-home"

moon check --target native cmd/Macos      # type-check the whole graph
mx check                                   # validate mx.jsonc
mx pack -t macos-arm64 --release           # -> dist/macos-arm64/Cocos MBT Playground.app
mx run -t macos-arm64 --release -- --seconds 6   # 6s smoke run, auto-quits
open -a "dist/macos-arm64/Cocos MBT Playground.app" --args --seconds 10
mx dev                                     # watch-restart dev loop

# Embedded UI-host mode (menu -> Start -> canvas):
moon build --target native --release cmd/UiMacos
_build/native/release/build/opraying/cocos-app/cmd/UiMacos/UiMacos.exe --seconds 30
mx pack -C . -m cmd/UiMacos/mx.jsonc -t macos-arm64 --release
open -a "dist/macos-arm64/Cocos MBT Playground UI.app" --args --seconds 10
```

Interactivity: click/tap anywhere to launch a rocket; `Esc` quits,
`Cmd-Q` quits. The automatic show launches rockets on its own.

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
