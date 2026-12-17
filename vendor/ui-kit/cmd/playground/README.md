# ui-kit playground

Component authoring demo for `opraying/ui-kit` mounted in a native window.
Development-only: its own module (`opraying/ui-kit-playground`), excluded from
the published archive (`.moonignore` → `/cmd/`), so `opraying/ui-kit` never
depends on `ui-native`.

| Package | Target | Role |
| --- | --- | --- |
| `authoring_demo/app` | `native+js` | `define_component` / `KitEnv` demo app |
| `authoring_demo/macos` | `native` | AppKit window via `UiAppKit` |

Pure ui-kit examples that need no host stay in the root module's `examples/`
(`basic`, `custom_kit/acme`).

## Run

Attach once as a workspace member (`mbt-workspace ws init … --extra-member <path-to>/mbt-ui-kit/cmd/playground`), then from this directory:

```bash
moon build --target native authoring_demo/macos
"$HOLT_MOON_TARGET/native/debug/build/opraying/ui-kit-playground/authoring_demo/macos/macos.exe"
```
