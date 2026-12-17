# caps (`mbt-caps`)

Portable OS capability contracts (`opraying/caps`, `supported_targets = "native+js"`): one package per capability (driver trait + host + memory driver), the binary packet codec, and the `CapBundle` that holds one driver per capability. No UI framework, no JS engine; platform drivers live in `opraying/caps-native`.

## Layout

| Path | Role |
| --- | --- |
| `<Capability>/` (one directory per capability) | Driver trait + host + memory driver for that capability |
| `CapTable/` | Declarative op/event descriptors, typed dispatch, and `to_dts()` output (moved here from `opraying/host-value` in 0.4.0) |
| `CapMount/` | Leaf mount helper publishing a capability's table + host session |
| `CapBundle/` | aggregate holding one driver per capability; the only package that imports the others |
| `CapPacket/` | Binary packet codec for capability payloads |
| `scripts/` | `ci.sh`, `check-fmt.sh`, `setup-env.sh`, `pack-sdk.sh` |
| `README.md`, `CHANGELOG.md` | Human introduction and release notes |

## Invariants

- **One package per capability**: driver trait + host + memory driver. Keep packages free of platform FFI except the small C stubs in `Fs`, `Terminal` and `Updater` (POSIX/Win32 helpers that every native target can build).
- **No UI / engine coupling**: no UI framework or JS engine imports. Views go to ui-host plugins; mixed features use integer handles.
- **No product names**: no app or product names in identifiers, keys, env vars or fixtures.
- **`CapBundle` boundary**: `CapBundle` is the only package that imports the others. `CapMount` is a leaf (`opraying/caps/CapTable` + `opraying/host-value/HostValue` only); a capability package may import it to publish its `CapTable` / `CapMount`.
- **Single-process checking & loop bans**: run one `moon check --deny-warn --target native` / `--target js` invocation; never loop `for p in ...; moon check "$p"`, never `rm -rf _build` as a first move, and never run `ci.sh` per save.
- **No machine-local paths or credentials**: resolve tools via `PATH` and `MOON_HOME`.
- **Publish target**: published to the local registry only via `mbt-workspace milestone` (never publish manually per repo or to `mooncakes.io`).

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Format & check after a small edit | `./scripts/check-fmt.sh` then `moon check --deny-warn --target native && moon check --deny-warn --target js` | skipping either target |
| R2 | Refresh `.mbti` interface | `moon info --target native` then `moon check --deny-warn --target native` | hand-editing `pkg.generated.mbti` |
| R3 | Whole-module 0-warning check (`native` + `js`) | `moon check --deny-warn --target native && moon check --deny-warn --target js` | per-package loops |
| R4 | Unit tests (`native` + `js`) | `moon test --target native && moon test --target js` | testing only one target |
| R5 | Formatting check | `./scripts/check-fmt.sh` | skipping the format check |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R7 | Consumer SDK tarball | `./scripts/pack-sdk.sh --check` | packing without `--check` |
| R14 | Clean rebuild if needed | `moon clean && ./scripts/ci.sh` | deleting `_build/` mid-loop |

## Guardrails

- **Write-if-changed**: hand-written source tree (no codegen emitter); keep `moon info` and `moonfmt` idempotent so warm `moon check` stays incremental.
- **Regression check**: after modifying build or packaging scripts, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
