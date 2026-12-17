# cocos-app

`opraying/example-cocos-app` is the integration app for the GPU stack: the
`opraying/cocos2d` engine core and `opraying/three` (both direct workspace
members, see below) composed over `opraying/webgpu` + `opraying/objc2`
backends and caps host capabilities (audio/video/image/gamepad/http),
packaged with `mx` (`opraying/xtool`). It mirrors `opraying/editor`'s
layout (portable cores + views + thin `cmd/` runners) on an engine
workload. Engine/host changes land in their own repos under version
control — this repo only integrates (`BackendWebGpu/`, `GameNative/`,
`UiCore/`).

## Layout

| Path | Role |
| --- | --- |
| `../../github/cocos2d.mbt` (workspace member) | `opraying/cocos2d` engine core (MIT), our fork of `bobzhang/cocos2d.mbt`; core changes land there under version control |
| `../../github/mbt-ui-host/`, `mbt-ui-runtime/`, `mbt-ui-core/`, `mbt-caps*/`, `mbt-ui*/`, `mbt-fabric/`, `mbt-taffy/`, `mbt-reactive/`, `mbt-host-value/`, `mbt-motion/`, `mbt-tailwind/`, `mbt-colors/`, `mbt-reconciler/` (workspace members) | UI stack deps referenced directly from sibling checkouts — no vendored copies, no version bumps; edit in those repos |
| `BackendWebGpu/` | WebGPU backend (`CocosGpu::submit` over `RenderPlan`), `AppleMetalHost` CAMetalLayer surface, AppKit `run_game` host |
| `Game/` | Portable demos only (js-compatible): fireworks logic, widgets, shader gallery, `three_design` constant |
| `GameNative/` | Native-only demos: three ocean (`three_demo.mbt`), caps video sprite (`video_demo.mbt`), Orbit Defender game, Aurora configurator; keeps `Game` js-buildable |
| `UiCore/` | Platform-neutral embedded core (`UiPlayground`: Menu/Game/Three/Video/Gltf/Configurator/Defender pages; shared by macOS/iOS shells) |
| `OrbitControls/` | Platform-neutral orbit camera component (Pan/Scroll input, damping, auto-rotate) |
| `AudioCaps/` | Game `AudioDriver` seam over caps `AudioGraphDriver` (macOS factory) |
| `ImageHost/` | ImageIO-backed host image decoder registered with three loaders |
| `VideoHost/` | caps `VideoDriver`-backed frame provider registered with three core |
| `HttpHost/` | caps URLSession-backed synchronous fetcher for three loaders |
| `UiGameHost/` | macOS shell: AppKit window/surface/session, keyboard monitor, display link |
| `UiGameHostIos/` | iOS shell: `UIKitSurface` session + `ui:custom:gpu` + display link |
| `BackendMacos/` | Standalone macOS host (split out of `BackendWebGpu` so iOS stays AppKit-free) |
| `AudioWebAudio/` | App-local fallback `AudioDriver` over `opraying/webaudio` (used when a shell injects no factory) |
| `BackendWebGPUWeb/` | Browser backend (`GpuBrowser`), registers the JS caps video provider |
| `cmd/Macos/` | Thin macOS runner: `--seconds` / `--smoke` flags, host+game wiring |
| `cmd/UiMacos/` | Embedded-mode runner + its own `mx.jsonc` manifest (macOS + iOS entries) |
| `cmd/Ios/` | iOS runner (`run_scene_app`); `--autostart` for sim smoke runs |
| `cmd/Web/` | Browser runner (`?demo=video` for the caps video demo) |
| `mx.jsonc` | Unified `mx` app manifest (macOS entry, adhoc signing) |
| `scripts/` | `setup-env.sh` (toolchain + local-registry env), `ci.sh` (one-shot gate), `check-fmt.sh` (scoped to our packages) |

## Invariants

- **Core changes land in the core repo**: engine-core fixes go to
  `../../github/cocos2d.mbt` (our fork) and host-layer fixes to the
  respective `mbt-*` checkout first, under their version control; this
  repo only integrates. Recovery/diagnosis notes go in this repo or in
  `../../mbt-platforms/scratchpad/`.
- **Runner stays thin**: `cmd/Macos/` only wires host + backend + game;
  portable game logic lives in `Game/`, native-only demos in
  `GameNative/`, backend logic in `BackendWebGpu/`.
- **Game stays js-compatible**: anything importing native-only packages
  (`BackendWebGpu`, `VideoHost`, `AudioCaps`, three native bits) belongs
  in `GameNative/`, never in `Game/` — `cmd/Web` must keep building for js.
- **One present mode per surface**: a `ui:custom:gpu` surface is owned by
  exactly one of plan-submit (cocos), direct-canvas (three), or host
  batch present at a time; engine components must not submit twice.
- **One shader**: rendering goes through the single WGSL pipeline in
  `BackendWebGpu/gpu.mbt`; do not reintroduce per-backend shader copies.
- **Embedded lifecycle**: `UiGameHost` never creates its own window
  surface for the game; it renders only into host-provided
  `CAMetalLayer`s from `register_gpu_view` callbacks, and page state
  (`page`, node ids) must be set **before** `end_batch()` flushes —
  surface callbacks fire synchronously during flush.
- **No per-frame UI-model traffic**: game state stays in the `Director`;
  the UI tree only receives low-frequency page/overlay changes.
- **Single-process checking**: run the gate once (`./scripts/ci.sh`); do not
  loop `moon check` per package and do not delete `_build` first.
- **No machine-local paths or credentials** in tracked files: resolve
  `MOON_HOME` from the environment (the workspace `env.sh` or the
  `mbt-platforms/local-registry/moon-home` default in `scripts/ci.sh`).

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Formatting | `./scripts/check-fmt.sh write` | `moon fmt --check` across `.mooncakes`/sibling checkouts |
| R2 | Check / pack / run / dev | `mx check` / `mx pack -t macos-arm64 --release` / `mx run -t macos-arm64 --release` / `mx dev` | manual `.app` / `Info.plist` assembly; upstream's `make_macos_app.mbtx` |
| R3 | Full gate (once) | `./scripts/ci.sh` | skipping `moon check --deny-warn` or `mx check` |
| R4 | Smoke run | `mx run -t macos-arm64 --release -- --seconds 6` | leaving a GUI process running without `--seconds` |
| R5 | Demo matrix | UI host: `cmd/UiMacos --page game\|three\|video\|gltf\|configurator\|defender`; standalone: `cmd/Macos --demo fireworks\|widgets\|shaders\|three\|video\|tile_world\|defender\|configurator` | new demo code outside `Game/`/`GameNative/` demo builders |

## Guardrails

- **Write-if-changed**: keep `moon fmt` idempotent on `BackendWebGpu/`,
  `Game/`, `GameNative/`, `UiCore/`, `UiGameHost/`, `cmd/` only; never
  reformat sibling checkouts wholesale from here (format in those repos).
- **Regression check**: after editing scripts or this file, run
  `../../mbt-platforms/verify-script-ux.sh` from `mbt-platforms`.
- **Backend seam**: new platforms implement the small `CocosGpu` contract
  (`create_texture` / `viewport` / `submit` + host surface + input posting)
  next to `BackendWebGpu/` (e.g. `BackendAndroid/`) instead of editing the
  engine core; upstream `app/` facade is the contribution path.

## Workspace & Temporary Files

- **Shared workspace**: this repo's `moon.work` lists every `opraying/*`
  dependency as a direct member at `../../github/mbt-*` (plus `.`), so
  local builds reuse the live checkouts with no vendored copies and no
  version bumps; remaining pins (objc2, webgpu, …) resolve from the local
  registry. Set `MOON_WORK="$PWD/moon.work"` and `MOON_HOME` (workspace
  `env.sh` or `../../mbt-platforms/local-registry/moon-home`). Never commit `_build/`,
  `.mooncakes/`, or `dist/`.
- **Temp files (`scratchpad/`)**: put logs, screenshots, and probes in
  `../../mbt-platforms/scratchpad/` (gitignored) — never `/tmp`, `$TMPDIR`, or `$HOME`.
  Never commit `scratchpad/`.

## Development & Release Workflow

- **Daily loop**: load env (`MOON_WORK`/`MOON_HOME`) → edit
  `BackendWebGpu/`, `Game/`, or `GameNative/` →
  `./scripts/check-fmt.sh write` →
  `mx run -t macos-arm64 --release -- --seconds 6` → `mx pack` → commit.
- **Releases**: standalone app snapshot (not published to the MoonBit
  registry); never bump upstream `opraying/*` versions by hand — sync the
  sibling checkouts deliberately and re-run `./scripts/ci.sh`.
