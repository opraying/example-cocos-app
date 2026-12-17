# ui-core (`mbt-ui-core`)

Module `opraying/ui-core` (`supported_targets = "native+js"`): pure, zero-FFI UI protocol layer (`UiHostCore`, `ViewSessionContext`, `UiCanvas`, `UiCanvas2D`, `UiGpu`, `UiGpuView`, `UiVideo`, `UiWebView`, `HostClock`, `UiGuest`) shared across hosts, kits, guests, and third-party plugins.

## Layout

| Path          | Role                                                                                             |
| ------------- | ------------------------------------------------------------------------------------------------ |
| `UiHostCore/` | Wire protocol types (`NativeKind`, `HostProp`, `HostEvent`, `ViewSessionContext`, `AnimValue`)   |
| `UiCanvas/`   | HDB1 2D canvas draw-batch binary codec and canvas protocol constants                             |
| `UiCanvas2D/` | `CanvasRenderingContext2D` facade lowering into HDB1 batches                                     |
| `UiGpu/`      | `ui:custom:gpu` protocol and backend-selection descriptors                                       |
| `UiGpuView/`  | `ui:custom:gpu` custom-view controller installing onto any `ViewSessionContext[Int32]`          |
| `UiVideo/`    | `ui:custom:video` protocol constants & helpers                                                   |
| `UiWebView/`  | `ui:custom:webview` protocol constants & helpers                                                 |
| `HostClock/`  | Deterministic pure-MoonBit `HostClock`, timers, and FIFO completion queue                        |
| `UiGuest/`    | Engine-neutral `GuestUi` & `ComponentHost` traits, `GuestEvent`, and pure lowering helpers       |
| `scripts/`    | `ci.sh` check and test runner for `native` and `js`                                              |

## Invariants

- **Zero FFI & zero layout/style/motion engines**: `moon.mod` may ONLY import pure value/reactive modules (`colors`, `reactive`, `host-value`). Never import `objc2`, `jni`, `win32`, `linux`, `hermes`, `webgpu`, `webaudio`, `taffy`, `tailwind`, `fabric`, `motion`, `ui-host`, or `ui-native`.
- **Both `native` and `js` targets**: Every package has `supported_targets = "native+js"` and must pass `moon check --deny-warn` and `moon test` on both `native` and `js`.
- **Single-process checking & loop bans**: Run `moon check --deny-warn --target native` / `--target js` as whole-module commands; never loop per-package `moon check` or delete caches as a first move.
- **No machine-local paths or credentials**: Never hardcode `/Users/...` or host credentials.

## Forced Recipes

| #  | Situation                | Command (from repo root)                              | Forbidden substitutes     |
| -- | ------------------------ | ----------------------------------------------------- | ------------------------- |
| R3 | Whole-module check       | `moon check --deny-warn --target native` and `--target js` | per-package loop          |
| R4 | Unit tests               | `moon test --target native` and `--target js`         | skipping `js` target      |
| R6 | Full CI gate             | `./scripts/ci.sh`                                     | running `ci.sh` per save  |

## Guardrails

- Keep `UiHostCore` free of engine internals (`Taffy`, `FabricStyle`, `Tailwind`, `MotionCore`).
- Preserve backwards-compatible wire codecs (`HDB1`, `HostProp`, `HostEvent`) shared with `opraying/ui-host`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"`. Never leave in-repo `_build/` or `.mooncakes/`.
- **Temp files (`scratchpad/`)**: Put all temporary scripts/logs in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`.

## Development & Release Workflow

- **Daily loop**: Edit -> `moon fmt` -> `moon info` -> `moon check --deny-warn --target native && moon check --deny-warn --target js` -> `moon test` (`native` + `js`) -> commit with Conventional Commits.
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually.
