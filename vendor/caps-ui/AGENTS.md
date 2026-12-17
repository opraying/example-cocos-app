# caps-ui (`mbt-caps-ui`)

Module `opraying/caps-ui` (`supported_targets = "native+js"`): zero-FFI Effect UI service `Layer` bindings (`CapsUi`) over `opraying/caps/CapSession`. (Native `MountedNativeRoot` and plugin host adapters live in `opraying/ui-native/{UiNativeCaps,UiNativePlugins}`.)

## Layout

| Path      | Role                                                                          |
| --------- | ----------------------------------------------------------------------------- |
| `CapsUi/`     | Pure `@Ui.CmdService` / `@Ui.SubService` / `@Ui.Layer` bindings over `CapSession` |
| `PluginSpec/` | Pure zero-host `FeaturePlugin[Node]` & `NapiAddonDecl` descriptors (`opraying/caps` + `ui-core` + `ui-kit`) |

## Invariants

- **Zero FFI and zero Hermes/WebGPU deps**: Neither package links native system frameworks or JS engines. `CapsUi` must depend only on `opraying/ui`, `opraying/host-value`, and `opraying/caps`; `PluginSpec` adds only pure protocol/kit contracts (`opraying/ui-core`, `opraying/ui-kit`).
- **Instance isolation**: Every layer captures an explicit `@CapSession.CapSession` handle and never reads process-global mutable capability state.
- **No machine-local paths or credentials**: Resolve tools via `PATH` and env vars; never hardcode machine-local paths.

## Forced Recipes

| #  | Situation                | Command (from repo root) | Forbidden substitutes |
| -- | ------------------------ | ------------------------ | --------------------- |
| R3 | Whole-module check       | `moon check --deny-warn --target native CapsUi PluginSpec` and `--target js CapsUi PluginSpec` | skipping `--deny-warn` |
| R4 | Unit tests               | `moon test --target native CapsUi PluginSpec` and `--target js CapsUi PluginSpec` | skipping js target |

## Guardrails

- Keep `opraying/caps-ui` strictly free of `ui-host`, `ui-native`, Hermes, and OS FFI imports.

## Workspace & Temporary Files

- **Shared workspace**: Build/test via `source "$HOME/.cache/mbt/workspaces/core/env.sh"`. Never leave in-repo `_build/` or `.mooncakes/`.
- **Temp files (`scratchpad/`)**: Put temporary scripts or logs inside `scratchpad/` (gitignored & `.moonignore`d) — never `/tmp`, `$TMPDIR`, or `$HOME`.

## Development & Release Workflow

- **Daily loop**: Edit -> `moon fmt` -> `moon info CapsUi` -> `moon check --deny-warn` -> `moon test` (`native` + `js`) -> commit with Conventional Commits.
- **No manual versioning**: Never bump `moon.mod` `version`, tag `v*`, or run `moon publish` manually; milestones are automated in `mbt-workspace`.
