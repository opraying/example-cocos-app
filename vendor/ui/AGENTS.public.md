# opraying/ui — Consumer Guide

## Architecture

`opraying/ui` separates a zero-FFI `native+js` TEA kernel (`Ui`) from rendering, testing, and DOM hosts. Components (`UiComp[Props, Model, Msg, R]` / `UiEmitComp`) manage local models and commands, while `opraying/reactive` signals patch mounted nodes in place without rebuilding the tree.

## Packages

- `opraying/ui/Ui` (`native+js`): `UiComp`, `UiEmitComp`, `ViewNode`, `ViewBuilder`, `ViewCtx`, `CmdDef`, `BoundQuery`, `Layer`, `TypedRoutes`, `FormFieldDef`, `Virtualizer`.
- `opraying/ui/UiHtml` (`native+js`): HTML/SVG element builders, `component`, `emit_component`, `markdown_to_view`, `render_to_html`, `render_to_html_sync`.
- `opraying/ui/UiTesting` (`native+js`): `mount_test_root`, `play_open`, `story_open`, `Locator`.
- `opraying/ui/UiDevTools` (`native+js`): `Inspector::attach`, `diff_json`.
- `opraying/ui/UiDom` (`js` only): `mount_by_id`, `hydrate_by_id`, `hydrate_or_mount_by_id`, `mount_in_element`, `MountedDomRoot`.
- `opraying/ui/UiKit` (`native+js`, frozen): legacy HTML helpers; do not use for new components.

## Common Usage Patterns

```moonbit
// Component definition and headless HTML test
let comp : @Ui.UiComp[Unit, Int32, Unit, @Ui.NoEnv] = @UiHtml.component(
  "Tick",
  init=fn(ctx) { ctx.set(0) },
  update=fn(ctx, _) { ctx.set(ctx.model() + 1) },
  view=fn(h, count) { @UiHtml.button(h).on_click(()).text_child("\{count}") },
)
let root = @UiTesting.mount_test_root(comp, ())
root.click_text("0")
assert_eq(root.model(), 1)
root.dispose()
```

- Use `provide_context` / `use_context` or `Layer` (`UiComp::provide`) to satisfy environment requirements `R` down to `NoEnv` before mounting.
- Use `TypedRoutes::make` with `subscription` / `push_cmd` for typed navigation across SSR and DOM.

## Consumer Invariants & Pitfalls

- **Target split**: never import `opraying/ui/UiDom` in `native` packages; restrict `UiDom` to `js`-only entrypoints.
- **No `UiKit` expansion**: `opraying/ui/UiKit` is frozen; author reusable components with `opraying/ui-kit`.
- **Dispose mounted roots**: call `root.dispose()` on `MountedDomRoot` and `TestRoot` when tearing down to clean up reactive owners and subscriptions.
- **Synchronous vs async SSR**: `render_to_html_sync` does not await async queries/commands; use `render_to_html` when async data must settle before HTML output.
