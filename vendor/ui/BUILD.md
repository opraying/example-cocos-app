# Build, Test & Packaging Guide (`opraying/ui`)

How to check, test, run examples, and package consumer SDKs for pure-MoonBit `opraying/ui`.
Invariants live in [`AGENTS.md`](AGENTS.md).

## 1. Prerequisites

- MoonBit toolchain (`moon` / `moonc` v0.10.22+).
- Registry dependency `opraying/js@0.2.2` available via `MOON_HOME` (for `--target js` browser DOM packages; `--target native` core packages have zero FFI dependencies).

## 2. Unified CLI and Forced Recipes

| Command | Role |
| --- | --- |
| `./scripts/ui-build.sh generate [Pkg ...] [--with-deps] [-j N] [--force] [--check]` | Pure-MoonBit generate hook (no-op stamp). |
| `./scripts/ui-build.sh check [Pkg ...]` | Run ONE `moon check --deny-warn --target native` and ONE `moon check --deny-warn --target js`. |
| `./scripts/ui-build.sh test [args...]` | Run `moon test` on both `native` and `js`. |
| `./scripts/ui-build.sh build <path>` / `run <path>` | `moon build` / `moon run` (`MOON_TARGET=native\|js`). |
| `./scripts/ui-build.sh browser-e2e` | Run Real Headless Chromium E2E (native SSR binary + zero-bundler JS client). |
| `./scripts/ui-build.sh pack [--generate] [--check]` | Stage consumer tarball `_release/ui-<version>.tar.gz`. |
| `./scripts/ui-build.sh publish-check` | Tree invariants, 0-warning dual-target check, and `.moonignore` archive check. |
| `./scripts/ui-build.sh fmt` / `fmt-check` | Format / check MoonBit sources via `moonfmt`. |

| # | Situation | Command |
| --- | --- | --- |
| **R1** | Stamp one package | `./scripts/ui-build.sh generate <Pkg> --with-deps` then `check` |
| **R2** | Stamp all packages | `./scripts/ui-build.sh generate` then `check` |
| **R3** | 0-warning dual-target check | `./scripts/ui-build.sh check` |
| **R4** | Runtime tests | `./scripts/ui-build.sh test` or `test --release` |
| **R5** | Tree, fmt, publish check | `./scripts/check-tree.sh` and `./scripts/ui-build.sh publish-check` |
| **R6** | Full CI gate, once | `./scripts/ci.sh` |
| **R7** | Consumer tarball & workspace smoke | `./scripts/ui-build.sh pack --check` and `./scripts/test-sdk-consumer.sh` |
| **R8** | Real Headless Chromium E2E | `./scripts/ui-build.sh browser-e2e` |
| **R14** | Force generate hook | `./scripts/ui-build.sh generate --force` |
| **R15** | Targeted generate hook | `./scripts/ui-build.sh generate <Pkg>` |
