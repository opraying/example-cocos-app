# opraying/ui-host — Consumer Guide

## Architecture

`opraying/ui-host` provides the imperative retained UI kernel (`UiHostSession[Node]`) backed by `opraying/fabric`, `opraying/taffy`, `opraying/tailwind`, `opraying/reactive`, and `opraying/motion`. Platform backends implement `HostOps[Node]`, while `UiGuest` exposes the tree as a host-neutral `GuestUi` trait for VM or FFI bridges.

## Packages

- Core (`native+js`): `UiHostCore`, `UiHost`, `UiGuest`, `HostTesting`, `HostMotionCommon`, `HostMotionSampler`, `UiCanvas`, `UiCanvasWebGPU`, `UiGpu`, `UiVideo`, `UiWebView`.
- Native backends (`native`): `HostAppKit`, `HostAppleCg`, `HostUIKit`, `HostAndroid`, `HostGtk`, `HostWinUI3`, `HostMotionAppKit`, `HostMotionUIKit`, `HostMotionGtk`, `HostMotionWinUI3`, `HostWebGPU`.
- Web backends (`js`): `HostDom`, `HostMotionDom`, `HostWebGPUDom`.

## Common Usage Patterns

```moonbit
// Retained tree batch + device hub + headless craft audit
let dev = @HostTesting.TestDevice::new()
let mock = @HostTesting.MockNativeHost::new(viewport_w=400.0, viewport_h=300.0)
let session = @UiHost.UiHostSession::new(mock.host_ops(), device=dev.hub())
session.begin_batch()
let btn = session.create_node(Button)
session.set_prop(btn, Title("Run"))
session.set_prop(btn, TestId("run-btn"))
session.set_class(btn, "w-[80px] h-[32px]")
session.insert_before(session.root_id(), btn)
session.end_batch()
let _ = @HostTesting.assert_ui_craft(session)
session.dispose()
```

- Register custom views (`ui:custom:<name>`) via `session.define_view(name, spec)` or `register_canvas_view` / `register_default_plugins` before inserting custom nodes.

## Consumer Invariants & Pitfalls

- **Always batch mutations**: bracket multi-node creation/prop updates in `begin_batch()` / `end_batch()` (or call `flush()`) before querying layout frames (`frame_of_id`).
- **Motion is optional**: backends without `HostMotionOps` jump directly to terminal values; do not assume animated frames run unless a motion bridge is attached.
- **Scroll inside unbounded flex**: placing a `Scroll` with `flex-1` inside an unbounded auto-height `flex-col` collapses its height to `0` under Taffy; constrain ancestors (`w-full h-full` or explicit height) and catch regressions with `HostTesting::assert_ui_craft`.
- **Target isolation**: only import `HostDom` / `HostMotionDom` / `HostWebGPUDom` on `--target js` and OS backends on their matching native target.
