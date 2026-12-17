# ui (`mbt-ui`)

Pure-MoonBit UI framework (`opraying/ui`): zero-FFI `native+js` core kernel powered by `opraying/reactive`, plus `UiDom/` Web DOM host (`js` over `opraying/js`).

## Layout

| Path | Role |
| --- | --- |
| `Ui/` | Core zero-FFI `native+js` kernel: reactive graph re-exports, `Feature`, `Layer`, `ViewNode`, `CmdDef`, `QueryStore`, `MountedTree`, `TypedRoutes`, `FormValidator`, `Virtualizer` |
| `UiHtml/`, `UiKit/` | Prefix-free HTML5/SVG builders, CommonMark renderer, streaming SSR, and 33+ headless ARIA state machines (`native+js`) |
| `UiTesting/`, `UiDevTools/` | `StoryCursor`/`PlaySteps`/`TestRoot`/`Locator` and time-travel `Inspector` (`native+js`) |
| `UiDom/` | Browser DOM host (`mount_in_element`, `hydrate_by_id`, keyed reconciliation, `BrowserRouter`, `supported_targets = "js"` over `opraying/js`) |
| `examples/` | `examples/hello`, `examples/tasks/{app,main,ssr,client}` |
| `scripts/` | `ui-build.sh`, `ci.sh`, `check-tree.sh`, `check-fmt.sh`, `pack-sdk.sh`, `test-sdk-consumer.sh`, `test-browser-e2e.sh`, `new-app.sh`, `api-snapshot.sh` |
| `BUILD.md`, `README.md` | Build cookbook and human introduction |

## Invariants

- **Strict target isolation**: Core packages (`Ui/`, `UiHtml/`, `UiKit/`, `UiTesting/`, `UiDevTools/`) declare `supported_targets = "native+js"` with zero `extern` FFI declarations and zero `opraying/js` imports. Browser host `UiDom/` declares `supported_targets = "js"` and uses typed `opraying/js` APIs only.
- **Tree hygiene**: Zero tracked `.ts`/`.js`/`.mts`/`.cjs` (`check-tree.sh`).
- **Single-process checking & loop bans**: `./scripts/ui-build.sh check` runs ONE `moon check --deny-warn` per target (`native`, `js`). Never loop `for p in ...; moon check`, never `rm -rf _build` first, and never run `ci.sh` per save.
- **No machine-local paths or credentials**: Resolve tools via `PATH`, `MOON_HOME`, and `API_BASELINE_DIR`.

## Forced Recipes

| # | Situation | Command (from repo root) | Forbidden substitutes |
| --- | --- | --- | --- |
| R1 | Regenerate / stamp one package | `./scripts/ui-build.sh generate <Pkg> --with-deps` then `check` | per-pkg loops; `ci.sh` |
| R2 | Regenerate / stamp all packages | `./scripts/ui-build.sh generate` then `check` | manual `_build` deletes |
| R3 | Whole-module 0-warning check (`native` + `js`) | `./scripts/ui-build.sh check` | `for p in ...; moon check` |
| R4 | Package unit tests (debug and release) | `./scripts/ui-build.sh test` / `test --release` | skipping either target |
| R5 | Tree, formatting, and packaging checks | `./scripts/check-tree.sh`, `./scripts/ui-build.sh fmt-check`, `./scripts/ui-build.sh publish-check` | skipping `--check` |
| R6 | Full CI gate (**once** at end) | `./scripts/ci.sh` | running `ci.sh` per save |
| R7 | Consumer SDK tarball & standalone smoke | `./scripts/ui-build.sh pack --check` and `./scripts/test-sdk-consumer.sh` | packing without `--check` |
| R8 | Real Headless Chromium E2E | `./scripts/ui-build.sh browser-e2e` | skipping browser verification after `UiDom`/`UiKit` edits |
| R14 | Force generate hook | `./scripts/ui-build.sh generate --force` | `rm -rf _build` |
| R15 | Targeted generate hook | `./scripts/ui-build.sh generate <Pkg>` | ad-hoc scripts |

## Guardrails

- **Write-if-changed**: Pure-MoonBit source tree (no codegen emitter); keep `moon info` and `moonfmt` idempotent so warm `moon check` stays incremental.
- **Regression check**: After modifying build or packaging scripts, run `../../mbt-platforms/verify-script-ux.sh` and `../../mbt-platforms/bench-platforms.py --help`.

## Frozen packages

- `UiKit` is frozen (Component Authoring Spec §8 P3): maintenance only, no new public functions. New components go to `opraying/ui-kit` (`define_component`, `UiKitComponents` facade).

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"` (one shared `_build/` + `ccache`). Never leave in-repo `_build/`, `.mooncakes/`, or `moon.work` (`mbt-workspace ws hygiene --clean`), and keep registry pins only in `moon.mod`.
- **Temp files (`scratchpad/`)**: Put all agent temp files, logs, screenshots, and probes in `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`. Never commit or import it.
- **Recovery**: Missing/moved repo → re-run `mbt-workspace ws init ...`; isolated branch build → `mbt-workspace ws init --workspace-dir "$HOME/.cache/mbt/workspaces/<branch>" --override <mod>=<dir>`.

## Development & Release Workflow

- **Daily loop**: Load workspace env → edit across repos → run checks/tests → sync `pkg.generated.mbti` (`moon info`) → commit with Conventional Commits (`feat:`, `fix:`, `feat!:`/`BREAKING CHANGE:` for public API changes, `docs:`/`test:`/`chore:` for non-release changes).
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; keep `.moonignore` / `.mbtx` prebuilds clean (`mbt-workspace ci package-audit`).
- **Milestones**: Versioning, `CHANGELOG.md`, `moon work sync` pins, `MOON_WORK=off` gating, consumer acceptance, and publishing are automated in `mbt-workspace` (`milestone plan` → `run` → `remote`; see `mbt-workspace/RELEASE_FLOW.md`).
