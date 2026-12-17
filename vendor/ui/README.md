# opraying/ui

Pure-MoonBit UI framework (`native+js` zero-FFI core + `js` Web DOM host over `opraying/js`). Components follow signal-backed Fractal TEA powered by `opraying/reactive`, with async commands, SWR queries, typed routing, HTML SSR, headless testing, and time-travel debugging.

- **Supported targets**: `native+js` (`UiDom` is `js`-only)

## Packages

| Package | Target | Role |
| --- | --- | --- |
| `opraying/ui/Ui` | `native+js` | Core zero-FFI kernel: `UiComp`, `UiEmitComp`, `ViewNode`, `ViewBuilder`, `CmdDef`, `BoundQuery`, `TypedRoutes`, `FormFieldDef`, `Virtualizer`, reactive re-exports |
| `opraying/ui/UiHtml` | `native+js` | HTML5/SVG builders, `component`, CommonMark renderer (`markdown_to_view`), streaming/sync SSR (`render_to_html`, `render_to_html_sync`) |
| `opraying/ui/UiTesting` | `native+js` | Headless test drivers (`mount_test_root`, `play_open`, `story_open`, `Locator`) |
| `opraying/ui/UiDevTools` | `native+js` | Time-travel `Inspector` and JSON diffing (`diff_json`) |
| `opraying/ui/UiDom` | `js` | Browser DOM host (`mount_by_id`, `hydrate_by_id`, `hydrate_or_mount_by_id`, `mount_in_element`) over `opraying/js` |
| `opraying/ui/UiKit` | `native+js` | **Deprecated / frozen** HTML `kit_*` helpers; migrate new components to `opraying/ui-kit/UiKitComponents` |

## Usage

Add to `moon.mod`:

```json
"import": {
  "opraying/ui": "0.6.1"
}
```

Render a component without a browser (`Ui` + `UiHtml`):

```moonbit
struct Counter {
  count : Int32
}

fn hello() -> @Ui.UiComp[Unit, Counter, Unit, @Ui.NoEnv] {
  @UiHtml.component(
    "Counter",
    init=fn(ctx) { ctx.set({ count: 0 }) },
    update=fn(ctx, _) { ctx.set({ count: ctx.model().count + 1 }) },
    view=fn(h, m) { @UiHtml.button(h).on_click(()).text_child("\{m.count}") },
  )
}

let html = @UiHtml.render_to_html_sync(hello(), ()).html()
```

Mount or hydrate in a browser (`UiDom`, `js` target):

```moonbit
let root = @UiDom.hydrate_or_mount_by_id(doc, "app", hello(), ())
```

## Runtime Caveats

- Core packages (`Ui`, `UiHtml`, `UiTesting`, `UiDevTools`) contain zero FFI and must stay decoupled from browser globals.
- `UiDom` only compiles for `--target js`.
- `opraying/ui/UiKit` is frozen for maintenance only; use `opraying/ui-kit` (`UiKitComponents` / `UiKitAuthoring`) for new components.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) and [LICENSE](LICENSE) (Apache-2.0).
