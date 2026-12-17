# opraying/caps — Consumer Guide

## Architecture

`opraying/caps` defines OS capability contracts (`native+js`) free of UI frameworks and JS engines. Each capability package provides a `*Driver` trait, a stateful `*Host`, and a deterministic `Memory*Driver`. `CapTable[H]` and `CapMount[H]` provide a declarative op/event seam (`to_dts()`, `MountedCap`), `CapPacket` provides binary payload framing, and `CapBundle` aggregates one driver per capability into `NativeCapBundle`.

## Packages

- Plumbing: `CapBundle`, `CapTable`, `CapMount`, `CapPacket`.
- Capabilities (one per directory): `Analytics`, `AppLinks`, `Audio`, `Auth`, `Background`, `Biometrics`, `Bluetooth`, `Camera`, `Clipboard`, `CloudSync`, `Companion`, `Compliance`, `Crypto`, `Db`, `DesktopIo`, `Device`, `Diagnostics`, `Discovery`, `Extensions`, `Fs`, `GameServices`, `Gamepad`, `Haptics`, `Health`, `Hotkeys`, `Iap`, `ImageEdit`, `Intl`, `Location`, `Maps`, `Menu`, `NetProxy`, `Nfc`, `NowPlaying`, `Permissions`, `Photos`, `Pim`, `Power`, `PrintPdf`, `Process`, `Push`, `Recorder`, `Sensors`, `Share`, `Speech`, `Terminal`, `Tray`, `Updater`, `Vision`, `WebRtc`, `Window`, `WindowChrome`, `WindowSafeArea`.

## Common Usage Patterns

```moonbit
// 1. Mount a declarative capability directly in MoonBit
let mounted = @Tray.tray_cap_mount().instance()
let host = mounted.host().host()
ignore(host.create("main", title="App"))
mounted.close()

// 2. Activate a bundle for app-wide helpers
@CapBundle.set_cap_bundle(@CapBundle.NativeCapBundle::memory())
let _uuid = @CapBundle.crypto_random_uuid()
@CapBundle.reset_cap_bundle()
```

- Implement third-party capabilities using the same pattern: a `*Driver` trait, a `*Host`, a `Memory*Driver`, and a `CapTable[H]` + `CapMount[H]` under a dotted reverse-domain `CapTable.ns`.
- Generate TypeScript declarations for Hermes/bridge consumers via `table.to_dts()`, and pack/unpack binary capability results with `@CapPacket.capability_result_pack` / `capability_result_metadata` / `capability_result_blob`.

## Consumer Invariants & Pitfalls

- **`CapBundle` is the sole aggregator**: import individual capability packages directly unless your app mounts the full `NativeCapBundle`.
- **Default bundle uses memory/noop drivers**: `NativeCapBundle::default()` and `NativeCapBundle::memory()` are for headless runs/tests; wire a platform bundle from `opraying/caps-native` in production apps.
- **Session scoping for process-wide resources**: use `*Session` wrappers (e.g., `TraySession`) or `CapMount::instance()` so multi-session apps clean up per-session IDs via `close()` / `destroy_all()`.
- **No direct view embedding**: UI surfaces are owned by `opraying/ui-host`; capability packages only exchange integer handles.
