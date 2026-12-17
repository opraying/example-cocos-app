# cocos-app

`opraying/cocos-app` (`native`) is a small integration app: the
`opraying/cocos2d` engine core (direct workspace member, see below) running
on `opraying/webgpu` + `opraying/objc2` backends, packaged with `mx`
(`opraying/xtool`). It mirrors `opraying/design-studio`'s layout on a
game-engine workload. Engine/host changes land in their own repos under
version control — this repo only integrates (`BackendWebGpu/`, `Game/`,
`UiCore/`).

## Layout

| Path | Role |
| --- | --- |
| `../../github/cocos2d.mbt` (workspace member) | `opraying/cocos2d` engine core (MIT), our fork of `bobzhang/cocos2d.mbt`; core changes land there under version control |
| `../../github/mbt-ui-host/`, `mbt-ui-runtime/`, `mbt-ui-core/`, `mbt-caps*/`, `mbt-ui*/`, `mbt-fabric/`, `mbt-taffy/`, `mbt-reactive/`, `mbt-host-value/`, `mbt-motion/`, `mbt-tailwind/`, `mbt-colors/`, `mbt-reconciler/` (workspace members) | UI stack deps referenced directly from sibling checkouts — no vendored copies, no version bumps; edit in those repos |
| `BackendWebGpu/` | WebGPU backend (`CocosGpu::submit` over `RenderPlan`), `AppleMetalHost` CAMetalLayer surface, AppKit `run_game` host |
| `Game/` | Fireworks game adapted from upstream `examples/fireworks` (pixel-font hint; no audio yet) |
| `UiCore/` | Platform-neutral embedded core (`UiPlayground` state machine; shared by macOS/iOS shells) |
| `UiGameHost/` | macOS shell: AppKit window/surface/session, keyboard monitor, display link |
| `UiGameHostIos/` | iOS shell: `UIKitSurface` session + `ui:custom:gpu` + display link |
| `BackendMacos/` | Standalone macOS host (split out of `BackendWebGpu` so iOS stays AppKit-free) |
| `AudioWebAudio/` | `opraying/webaudio` driver behind the cocos audio surface |
| `cmd/Macos/` | Thin macOS runner: `--seconds` / `--smoke` flags, host+game wiring |
| `cmd/UiMacos/` | Embedded-mode runner + its own `mx.jsonc` manifest (macOS + iOS entries) |
| `cmd/Ios/` | iOS runner (`run_scene_app`); `--autostart` for sim smoke runs |
| `mx.jsonc` | Unified `mx` app manifest (macOS entry, adhoc signing) |
| `scripts/` | `ci.sh` (one-shot gate), `check-fmt.sh` (scoped to our packages) |

## Invariants

- **Core changes land in the core repo**: engine-core fixes go to
  `../../github/cocos2d.mbt` (our fork) and host-layer fixes to the
  respective `mbt-*` checkout first, under their version control; this
  repo only integrates. Recovery/diagnosis notes go in this repo or in
  `../scratchpad/`.
- **Runner stays thin**: `cmd/Macos/` only wires host + backend + game;
  game logic lives in `Game/`, backend logic in `BackendWebGpu/`.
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

## Guardrails

- **Write-if-changed**: keep `moon fmt` idempotent on `BackendWebGpu/`,
  `Game/`, `UiGameHost/`, `cmd/` only; never reformat sibling checkouts
  wholesale from here (format in those repos instead).
- **Regression check**: after editing scripts or this file, run
  `../verify-script-ux.sh` from `mbt-platforms`.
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
  `env.sh` or `../local-registry/moon-home`). Never commit `_build/`,
  `.mooncakes/`, or `dist/`.
- **Temp files (`scratchpad/`)**: put logs, screenshots, and probes in
  `../scratchpad/` (gitignored) — never `/tmp`, `$TMPDIR`, or `$HOME`.
  Never commit `scratchpad/`.

## Development & Release Workflow

- **Daily loop**: load env (`MOON_WORK`/`MOON_HOME`) → edit
  `BackendWebGpu/` or `Game/` → `./scripts/check-fmt.sh write` →
  `mx run -t macos-arm64 --release -- --seconds 6` → `mx pack` → commit.
- **Releases**: standalone app snapshot (not published to the MoonBit
  registry); never bump upstream `opraying/*` or vendored `opraying/cocos2d`
  versions by hand — re-vendor upstream deliberately and re-run `./scripts/ci.sh`.
