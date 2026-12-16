# Building & Verifying `mbt-motion`

## Prerequisites

- MoonBit toolchain (`moon` in `PATH` or `~/.moon/bin`)
- macOS with Xcode Command Line Tools (for `MotionCa` and Apple tools)
- Workspace mounts configured in `moon.work` (`vendor/mbt-objc2`, `vendor/mbt-js`)

Optionally source the environment helper before running commands manually:

```bash
source scripts/setup-env.sh
```

## Quick Commands

| Command                                                                                                                                                            | What it runs                                                                                                                                                                                                                                                                                                                                        |
| ------------------------------------------------------------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `./scripts/check-tree.sh`                                                                                                                                          | Verifies package `@Pkg.` imports vs `moon.pkg`, zero FFI in root `opraying/motion`, and clean PascalCase Git index                                                                                                                                                                                                                                  |
| `./scripts/motion-build.sh check`                                                                                                                                  | Single-process `moon check --deny-warn` on `native` and `js` for unified `opraying/motion`, plus `moon info` interface generation                                                                                                                                                                                                                   |
| `./scripts/motion-build.sh test`                                                                                                                                   | Runs unit tests on pure packages (`native` + `js`), `MotionCa` (including frozen-clock `< 0.01` CA parity tests), `cmd/MotionPreview`, and `MotionWaapi`                                                                                                                                                                                      |
| `./scripts/motion-build.sh verify`                                                                                                                                 | Runs `cmd/MotionVerify --verify` Core Animation `presentation_layer` frame-by-frame parity verifier                                                                                                                                                                                                                                           |
| `./scripts/ci.sh`                                                                                                                                                  | Runs the complete 4-gate CI pipeline end to end                                                                                                                                                                                                                                                                                                     |
| `moon -C ../../mbt-platforms/spikes/motion build --target native --release MotionSpike` then run `MotionSpike.exe [spring\|view\|completion]` | Re-runs the headless Core Animation spikes (off-screen window, presentation layers read with a frozen layer clock): overdamped `CASpringAnimation`, additive geometry on layer-backed `NSView`s, completion timing. Results and rules: `mbt-platforms/mbt-motion/DESIGN.md`, "Core Animation behaviour measured by the spikes" |

## Target Matrix (Unified `opraying/motion` Module)

- **Core zero-FFI packages (`native+js`)**: `MotionCore`, `MotionCurve`, `Motion`, `MotionSvg`, `MotionLower`, `MotionUi`, `MotionWidget`, `examples/MotionExamples`, `cmd/MotionCli` (`MotionBench` lives in `mbt-platforms/benchmarks/MotionBench/`).
- **Apple backend (`native`, `opraying/objc2`)**: `MotionCa` (+ dev tools `cmd/MotionVerify`, `cmd/MotionPreview`; `MotionCaBench` & `MotionSpike` live in `mbt-platforms/{benchmarks,spikes}/`).
- **Web backend (`js`, `opraying/js`)**: `MotionWaapi`.
- **UI-Native host bridges**: Live in `opraying/ui-native` (`UiMotionAppKit`, `UiMotionUIKit`, `UiMotionSampler`, `UiMotionDom`) to keep the dependency DAG acyclic.
