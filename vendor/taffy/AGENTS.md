# taffy (`mbt-taffy`)

Pure-MoonBit CSS layout engine & headless virtual geometry library (`opraying/taffy`, `native+js`, zero FFI).

## Layout

| Path | Role |
| --- | --- |
| `Taffy/` | CSS layout engine: slab `LayoutTree`, `LayoutStyle`, Flexbox, Grid, Block, Table, Out-of-Flow, Sticky, device-pixel rounding (`native+js`, zero FFI) |
| `TaffyVirtual/` | O(log N) Fenwick tree prefix sums, virtualized list windowing (`ListState`), and viewport-clamped overlay placement (`OverlayBook`) |
| `examples/` | `examples/hello` (benchmarks live in `mbt-platforms/benchmarks/TaffyBench/`) |
| `scripts/` | `taffy-build.sh`, `ci.sh`, `check-tree.sh`, `check-fmt.sh`, `check-mbt-idioms.mjs`, `pack-sdk.sh`, `test-sdk-consumer.sh`, `new-app.sh`, `api-snapshot.sh` |
| `BUILD.md`, `README.md` | Build cookbook and human introduction |

## Invariants

- **Strict target isolation**: Every package declares `supported_targets = "native+js"` with zero `extern` FFI declarations and zero external module dependencies, compiling and passing tests on both `--target native` and `--target js`.
- **Zero warning suppressions**: No `warnings = "-..."` overrides in any `moon.pkg`.
- **Consumer neutrality & tree hygiene**: Zero consumer-specific names; zero tracked `.ts`/`.js`/`.mts`/`.cjs` (`check-tree.sh`).
- **Single-process checking & loop bans**: `./scripts/taffy-build.sh check` runs ONE `moon check --deny-warn` per target (`native`, `js`). Never loop `for p in ...; moon check`, never `rm -rf _build` first, and never run `ci.sh` per save.
- **No machine-local paths or credentials**: Resolve tools via `PATH`, `MOON_HOME`, and `API_BASELINE_DIR`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Regenerate / stamp one package | `./scripts/taffy-build.sh generate <Pkg> --with-deps` then `check` | per-pkg loops; `ci.sh` |
| R2 | Regenerate / stamp all packages | `./scripts/taffy-build.sh generate` then `check` | manual `_build` deletes |
| R3 | Whole-module 0-warning check (`native` + `js`) | `./scripts/taffy-build.sh check` | `for p in ...; moon check` |
| R4 | Package unit tests (debug and release) | `./scripts/taffy-build.sh test` / `test --release` | skipping either target |
| R5 | Tree, formatting, and packaging checks | `./scripts/check-tree.sh`, `./scripts/taffy-build.sh fmt-check`, `./scripts/taffy-build.sh publish-check` | skipping `--check` |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R7 | Consumer SDK tarball & standalone smoke | `./scripts/taffy-build.sh pack --check` and `./scripts/test-sdk-consumer.sh` | packing without `--check` |
| R14 | Force generate hook | `./scripts/taffy-build.sh generate --force` | `rm -rf _build` |
| R15 | Targeted generate hook | `./scripts/taffy-build.sh generate <Pkg>` | ad-hoc scripts |

## Guardrails

- **Write-if-changed**: Pure-MoonBit source tree (no codegen emitter); keep `moon info` and `moonfmt` idempotent so warm `moon check` stays incremental.
- **Regression check**: After modifying build or packaging scripts, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
