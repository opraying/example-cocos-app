# ui-runtime (`mbt-ui-runtime`)

Module `opraying/ui-runtime` (`supported_targets = "native+js"`): portable, zero-OS-FFI retained UI host & runtime layer shared by `opraying/ui-host`, `opraying/ui-native`, `opraying/devtools`, `opraying/ui-hermes`, `opraying/caps-hermes`, and target-neutral application packages.

## Layout

| Path | Role |
| --- | --- |
| `HostDriverCore/`, `UiHost/`, `HostGuestUi/`, `HostTesting/`, `HostSsr/` | Target-neutral retained host session, driver traits, guest bridge, testing mock, and SSR |
| `UiNative/`, `UiNativeReconciler/` | Declarative view DSL (`UiNative`) and LIS keyed reconciler (`UiNativeReconciler`) |
| `UiKitHost/`, `UiKitGuest/`, `UiNativePlugins/` | Component registry, guest adapter, and multi-window plugin installer (`PluginBundle`) |
| `UiNativeTesting/`, `UiNativeSsr/`, `UiNativeCaps/` | Headless craft verification, SSR adapter, and capability session wiring |
| `scripts/` | `ci.sh` check and test gate for `native` and `js` |

## Invariants

- **Zero OS FFI & zero platform backends**: `moon.mod` must never import `objc2`, `jni`, `win32`, `linux`, `js`, `webgpu`, `webaudio`, `hermes`, `motion`, `ui-host`, or `ui-native`.
- **Both `native` and `js` targets**: Every package declares `supported_targets = "native+js"` and must pass `moon check --deny-warn` and `moon test` on both `native` and `js`.
- **Single-process checking & loop bans**: Run `moon check --deny-warn --target native` / `--target js` across packages in one command; never loop per-package `moon check` or delete caches blindly.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and env vars.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R3 | Whole-module check | `moon check --deny-warn --target native && moon check --deny-warn --target js` | per-package loop |
| R4 | Unit tests | `moon test --target native && moon test --target js` | skipping `js` target |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |

## Guardrails

- Keep `UiNative` decoupled from `UiHost` (use `HostDriverCore::DesignHub` / `UiHostCore` contracts).
- Keep `moon info` and `moon fmt` idempotent (`write-if-changed`).

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"`. Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`).
- **Temp files (`scratchpad/`)**: Put all agent temp files/logs in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`.

## Development & Release Workflow

- **Daily loop**: Load workspace env -> edit -> `moon info` -> `moon check --deny-warn --target native && --target js` -> `moon test` (`native` + `js`) -> commit with Conventional Commits.
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually.
