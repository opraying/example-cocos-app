# tailwind (`mbt-tailwind`)

Pure-MoonBit Tailwind v4 compiler, token tables, class merge, design systems, and CSS sheet emitter (`opraying/tailwind`, `native+js`, zero FFI).

## Layout

| Path | Role |
| --- | --- |
| `TailwindMerge/` | Conflict-group class merger (`cn_merge`, `cn_merge_all`, `native+js`, zero FFI) |
| `TailwindTokens/` | Static Tailwind v3/v4 token tables, value IR types, and `DesignSystemSpec` presets & JSON codec (`native+js`, zero FFI) |
| `Tailwind/` | Tailwind v4 parser, `VariantRank` cascade engine, bounded-LRU `TailwindCompiler`, `ResolvedStyle`, and `TailwindSheet` CSS emitter |
| `TailwindKernel/` | Ring-0 formally verified kernels (`moon prove`, 0 axioms): color/alpha clamping & RGBA32 packing, breakpoint/cascade rank total order, variant-mask & merge laws (`native+js`, zero FFI) |
| `examples/` | `examples/hello` (benchmarks live in `mbt-platforms/benchmarks/TailwindBench/`) |
| `scripts/` | `tailwind-build.sh`, `ci.sh`, `check-tree.sh`, `check-fmt.sh`, `check-mbt-idioms.mjs`, `idiom-ratchet.json`, `verify-prove.sh`, `pack-sdk.sh`, `test-sdk-consumer.sh`, `new-app.sh`, `api-snapshot.sh` |
| `BUILD.md`, `README.md` | Build cookbook and human introduction |

## Invariants

- **Strict target isolation**: Every package declares `supported_targets = "native+js"` with zero `extern` FFI declarations and zero external module dependencies, compiling and passing tests on both `--target native` and `--target js`.
- **Consumer neutrality & tree hygiene**: Zero consumer-specific names; zero tracked `.ts`/`.js`/`.mts`/`.cjs` (`check-tree.sh`).
- **Single-process checking & loop bans**: `./scripts/tailwind-build.sh check` runs ONE `moon check --deny-warn` per target (`native`, `js`). Never loop `for p in ...; moon check`, never `rm -rf _build` first, and never run `ci.sh` per save.
- **No machine-local paths or credentials**: Resolve tools via `PATH`, `MOON_HOME`, and `API_BASELINE_DIR`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Regenerate / stamp one package | `./scripts/tailwind-build.sh generate <Pkg> --with-deps` then `check` | per-pkg loops; `ci.sh` |
| R2 | Regenerate / stamp all packages | `./scripts/tailwind-build.sh generate` then `check` | manual `_build` deletes |
| R3 | Whole-module 0-warning check (`native` + `js`) | `./scripts/tailwind-build.sh check` | `for p in ...; moon check` |
| R4 | Package unit tests (debug and release) | `./scripts/tailwind-build.sh test` / `test --release` | skipping either target |
| R5 | Tree, formatting, and packaging checks | `./scripts/check-tree.sh`, `./scripts/tailwind-build.sh fmt-check`, `./scripts/tailwind-build.sh publish-check` | skipping `--check` |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R7 | Consumer SDK tarball & standalone smoke | `./scripts/tailwind-build.sh pack --check` and `./scripts/test-sdk-consumer.sh` | packing without `--check` |
| R14 | Force generate hook | `./scripts/tailwind-build.sh generate --force` | `rm -rf _build` |
| R15 | Targeted generate hook | `./scripts/tailwind-build.sh generate <Pkg>` | ad-hoc scripts |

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
