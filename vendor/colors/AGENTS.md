# colors (`mbt-colors`)

`opraying/colors` is the Ring-0 color library (`native`, `js`, and `wasm`). It has no FFI and no dependencies beyond `moonbitlang/core`.

## Layout

| Path | Role |
| --- | --- |
| `Colors/` | Packed color, RGBA, CSS Color 4 parse and format, wide-gamut spaces |
| `ColorsBlend/` | Gamut mapping, mixing, Porter-Duff, blend modes, Delta E |
| `ColorsDesign/` | WCAG, APCA, CVD simulation, accessible scales and surface themes |
| `ColorsTerm/` | Terminal quantization and SGR formatting |
| `scripts/` | `ci.sh`, `pack-sdk.sh`, `test-sdk-consumer.sh`, `api-snapshot.sh` |
| `README.md`, `CHANGELOG.md` | Introduction and release notes |

## Invariants

- **Zero FFI and zero external dependencies**: No `extern` and nothing beyond `moonbitlang/core`.
- **All three targets stay green**: `native`, `js`, and `wasm` must pass `moon check --deny-warn`.
- **Single-process checking & loop bans**: `./scripts/ci.sh` checks each target once. Do not loop `moon check` per package and do not delete `_build` first.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and `MOON_HOME`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Formatting | `moon fmt --check` | skipping the format gate |
| R2 | Whole-module check | `moon check --deny-warn --target native` and the same for `js` and `wasm` | per-package loops |
| R3 | Interfaces | `moon info` | hand-editing `pkg.generated.mbti` |
| R4 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R5 | Consumer SDK tarball | `./scripts/pack-sdk.sh --check` | packing without `--check` |

## Guardrails

- **Write-if-changed**: Keep `moon info` and `moon fmt` idempotent so a warm `moon check` stays incremental.
- **Regression check**: After editing scripts or this file, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
