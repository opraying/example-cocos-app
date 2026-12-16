# opraying/ui-host

Framework-agnostic retained UI host engine (`UiHostSession`) and platform backends for AppKit, UIKit, Android, GTK4, Win32, WinUI 3, and Web DOM, plus headless `HostTesting`, compositor motion bridges (`HostMotion*`), and the engine-neutral `UiGuest` contract.

- **Supported targets**: `native+js` (portable core + headless host; platform backends target their OS or `js`)

## Packages

| Package | Target | Role |
| --- | --- | --- |
| `opraying/ui-host/UiHostCore` | `native+js` | `HostOps`, `HostMotionOps`, `HostDeviceHub`, gestures, `AnimTransition`, `AnimValue`, frame pacing |
| `opraying/ui-host/UiHost` | `native+js` | `UiHostSession[Node]`: retained tree, `@FabricStyle.StyleEngine`, `@Taffy.LayoutTree`, input, `FrameProfiler` |
| `opraying/ui-host/UiGuest` | `native+js` | Engine-neutral guest UI contract (`GuestUi`, `HostGuestUi`, `ComponentHost`) over `opraying/host-value` |
| `opraying/ui-host/HostTesting` | `native+js` | `MockNativeHost`, `TestDevice`, `InputTape`, `FilmRecorder`, UI craft & contrast audits |
| `opraying/ui-host/HostAppKit`, `HostAppleCg`, `HostUIKit`, `HostAndroid`, `HostGtk`, `HostWinUI3` | `native` | Native OS backends (`HostWinUI3` is the Windows host) |
| `opraying/ui-host/HostSegoeIcons` | `native+js` | SF Symbol → Segoe Fluent glyphs for `HostWinUI3` |
| `opraying/ui-host/HostDom` | `js` | Browser DOM backend |
| `opraying/ui-host/HostMotionCommon`, `HostMotionSampler` | `native+js` | Shared motion types and frame sampler over `opraying/motion` |
| `opraying/ui-host/HostMotionAppKit`, `HostMotionUIKit`, `HostMotionGtk`, `HostMotionWinUI3`, `HostMotionAndroid`, `HostMotionDom` | platform | Compositor motion bridges (`HostMotionDom` is `js`-only) |
| `opraying/ui-host/UiCanvas`, `UiCanvasWebGPU`, `UiGpu`, `UiVideo`, `UiWebView` | `native+js` | HDB1 2D canvas batch protocol and extended view contracts |
| `opraying/ui-host/UiGpuView` | `native+js` | Host-neutral `ui:custom:gpu` view (`GpuViews` + a per-host `GpuViewDriver`): props, sizing, `ready` / `resize`, renderer selection and fallback, `stats` and the command protocol every host shares |
| `opraying/ui-host/UiCanvas2D` | `native+js` | Web Canvas 2D API (`Context2D`: CSS colors/fonts, transforms, paths, arcs, gradients, dashes, `measureText` from the host fonts) recording HDB1 |
| `opraying/ui-host/HostWebGPU`, `HostWebGPUDom` | `native` / `js` | WebGPU surface backends |

## Usage

Add to `moon.mod`:

```json
"import": {
  "opraying/ui-host": "0.1.69"
}
```

Drive a headless retained session and run UI craft audits:

```moonbit
let mock = @HostTesting.MockNativeHost::new(viewport_w=360.0, viewport_h=280.0)
let session = @UiHost.UiHostSession::new(mock.host_ops())
session.begin_batch()
let col = session.create_node(VStack)
session.set_class(col, "flex flex-col w-full h-full p-2 gap-2")
let btn = session.create_node(Button)
session.set_prop(btn, Title("Save"))
session.set_prop(btn, TestId("save-btn"))
session.insert_before(session.root_id(), col)
session.insert_before(col, btn)
session.end_batch()
let _ = @HostTesting.assert_ui_craft(session)
session.dispose()
```

## Runtime Caveats

- `opraying/ui-host` has zero dependency on `opraying/ui`, `opraying/ui-kit`, or any JS VM.
- `HostMotionOps` is optional: when omitted, animated updates apply their terminal value immediately.
- Browser-only packages (`HostDom`, `HostMotionDom`, `HostWebGPUDom`) only compile on `--target js`.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) and [LICENSE](LICENSE) (Apache-2.0).