# fabric (`mbt-fabric`)

Zero-FFI cross-platform native UI scheduler (`FabricCoordinator[D]` + `ToolkitDriver`) and dual-mode Tailwind v4 styling engine (`FabricStyle`, `native+js`).

## Layout

| Path | Role |
| --- | --- |
| `FabricStyle/` | Dual-mode chrome model (`Styled` vs `System`), Tailwind v4 7-stage cascade/cache, first-class `InheritedContext.safe_area` / `TW_DEP_SAFE_AREA`, lossless Taffy lowering, reset-safe `VisualPatch`, and `TransitionTracker` |
| `Fabric/` | Primary host contract: `ToolkitDriver` trait, `FabricCoordinator[D]`, 5 parity controllers (`ScrollAndVirtualList`, `NavAndOverlayController`, `KeymapDispatcher`, `ElementDeliveryRouter`, `AxTreeSynchronizer`), `visual_patch_to_view_props`, `ViewPropsPatch::diff_from`, `HoverTracker`, typography queue, and `LayoutTreeAuditReport` (legacy `FabricTree` files are `#deprecated` for `0.5.0` removal) |
| `scripts/` | `ci.sh`, `pack-sdk.sh`, `test-sdk-consumer.sh` |
| `README.md`, `moon.mod` | Human introduction and module manifest |

## Invariants

- **Strict target isolation**: Zero FFI (`extern "C"` / `extern "js"` forbidden); both `--target native` and `--target js` must pass `moon check --deny-warn` and `moon test`.
- **Single-track primary contract**: New host/driver features target `FabricCoordinator[D]` + `ToolkitDriver` + `FabricStyle`. Do not add new features or primary examples on `#deprecated` `FabricTree`.
- **Idiomatic MoonBit surface**: Public signatures accept `ArrayView[T]` / `StringView` instead of outermost `Array[T]`; keep every `.mbt` file `<= 600` lines and document every active `pub` declaration with `///`.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and `MOON_HOME`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Refresh `.mbti` snapshots after API edit | `moon info` then `moon check --deny-warn --target native && moon check --deny-warn --target js` | hand-editing `pkg.generated.mbti` |
| R2 | Formatting verification | `moon fmt --check` | skipping format gate |
| R3 | Whole-module 0-warning check (`native` + `js`) | `moon check --deny-warn --target native && moon check --deny-warn --target js` | `for p in ...; moon check`; `rm -rf _build` first |
| R4 | Unit tests (debug and release, `native` + `js`) | `moon test --target native && moon test --target js` (and `--release`) | skipping either target |
| R5 | Consumer SDK tarball & standalone check | `./scripts/pack-sdk.sh --check && ./scripts/test-sdk-consumer.sh` | packing without `--check` |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |

## Guardrails

- **Write-if-changed**: Pure-MoonBit source tree (no codegen emitter); keep `moon info` and `moon fmt` idempotent so warm `moon check` stays incremental.
- **Regression check**: After modifying scripts or docs contract files, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
