# ui-host (`mbt-ui-host`)

`opraying/ui-host` (`native+js`) provides the 6-platform UI/WebGPU backends and compositor motion bridges backed by `opraying/ui-runtime` (retained session) and `opraying/ui-core` (pure protocols). It depends on `opraying/ui-core`, `opraying/ui-runtime`, `opraying/fabric`, `taffy`, `tailwind`, `reactive`, and `motion`. It does not depend on `opraying/ui` or `opraying/ui-kit`.

## Layout

| Path | Role |
| --- | --- |
| `HostAppKit/`, `HostAppleCg/`, `HostUIKit/`, `HostAndroid/`, `HostGtk/`, `HostWinUI3/`, `HostDom/` | Platform backends (`HostWinUI3` is the Windows host) |
| `HostSegoeIcons/` | SF Symbol → Segoe Fluent glyph table for `HostWinUI3` (`native+js`) |
| `HostMotionCommon/`, `HostMotionAppKit/`, `HostMotionUIKit/`, `HostMotionDom/`, `HostMotionSampler/`, `HostMotionWinUI3/`, `HostMotionGtk/`, `HostMotionAndroid/` | Compositor bridges over `opraying/motion`; GTK / WinUI 3 / Android share `HostMotionSampler.PresentationMotion` |
| `HostWebGPU/`, `HostWebGPUDom/`, `UiCanvasWebGPU/` | WebGPU canvas & surface backends |
| `HostAppKitTesting/` | AppKit film recorder (real offscreen frames on `HostTesting`) |
| `scripts/` | `ci.sh`, `check-fmt.sh`, `setup-env.sh` |
| `docs/system-views.md` | System extended views (`ui:custom:radio`, …) per-backend support matrix and fallback contract |
| `README.md`, `CHANGELOG.md` | Introduction and release notes. Design notes are in `mbt-platforms/mbt-ui-host/DESIGN.md` |

## Invariants

- **No UI-framework dependency**: Do not import `opraying/ui` or `opraying/ui-kit`, and do not link a JS VM.
- **One Windows host**: `HostWinUI3` is the only Windows backend (the Win32 backend was removed). It runs on Windows 10 1809+ with the Windows App Runtime shipped next to the app (`opraying/win32` `WinAppRuntime::ensure`).
- **Backends do not ship test code**: platform backends import `HostTesting` only `for "test"`; recorders and fixtures that need a real backend go in a `Host<Platform>Testing` package.
- **CI runs every testable package**: a new package goes into `scripts/ci.sh` (`native_pkgs` and, when portable, the js list) in the same change.
- **Core stays portable**: `HostMotionCommon`, `HostMotionSampler`, `HostSegoeIcons`, and `UiCanvasWebGPU` must pass both `--target native` and `--target js`. Pure protocols live in `opraying/ui-core` and portable session/testing packages (`UiHost`, `HostDriverCore`, `UiGuest`, `HostTesting`, `HostSsr`) live in `opraying/ui-runtime`.
- **Motion is optional**: A host that supplies `HostMotionOps` writes the terminal value immediately. Interpolation stays in the backend.
- **Single-process checking & loop bans**: Run `./scripts/ci.sh` once at the end. Do not loop `moon check` per package and do not delete `_build` as a first step.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and `MOON_HOME`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Formatting | `./scripts/check-fmt.sh` | skipping the format gate |
| R2 | Rewrite formatting | `./scripts/check-fmt.sh write` | hand-wrapping tables |
| R3 | Full CI gate (**once** at end) | `./scripts/ci.sh` | bare `moon check` across `.mooncakes` |

## Guardrails

- **Write-if-changed**: Keep `moon fmt` idempotent so a warm `moon check` stays incremental.
- **Regression check**: After editing scripts or this file, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
