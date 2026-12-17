# opraying/caps

Portable OS capability contracts for MoonBit (`native+js`). Each capability package defines a `*Driver` trait, a `*Host` wrapping the driver with shared state and dispatch, and a `Memory*Driver` for tests and headless runs. Platform drivers live in `opraying/caps-native`.

- **Supported targets**: `native+js`

## Packages

- **Core plumbing**: `opraying/caps/CapBundle` (`NativeCapBundle`, `CoreCapHooks`, `active_cap_bundle`, `set_cap_bundle`, `reset_cap_bundle`), `opraying/caps/CapTable` (`CapTable`, `OpSpec`, `EventSpec`, `TypeDesc`), `opraying/caps/CapMount` (`CapMount`, `MountedCap`, `ReloadPolicy`), `opraying/caps/CapPacket` (`capability_result_pack`, `capability_result_metadata`, `capability_result_blob`).
- **Capability contracts**: `Analytics`, `AppLinks`, `Audio`, `Auth`, `Background`, `Biometrics`, `Bluetooth`, `Camera`, `Clipboard`, `CloudSync`, `Companion`, `Compliance`, `Crypto`, `Db`, `DesktopIo`, `Device`, `Diagnostics`, `Discovery`, `Extensions`, `Fs`, `GameServices`, `Gamepad`, `Haptics`, `Health`, `Hotkeys`, `Iap`, `ImageEdit`, `Intl`, `Location`, `Maps`, `Menu`, `NetProxy`, `Nfc`, `NowPlaying`, `Permissions`, `Photos`, `Pim`, `Power`, `PrintPdf`, `Process`, `Push`, `Recorder`, `Sensors`, `Share`, `Speech`, `Terminal`, `Tray`, `Updater`, `Vision`, `WebRtc`, `Window`, `WindowChrome`, `WindowSafeArea` (each under `opraying/caps/<Name>`).

## Usage

Add to `moon.mod`:

```json
"import": {
  "opraying/caps": "0.4.2"
}
```

Use a standalone capability host in tests, or install a `NativeCapBundle`:

```moonbit
// Standalone capability host with a memory driver
let clip = @Clipboard.ClipboardHost::new(@Clipboard.MemoryClipboardDriver::new())
clip.write_text("hello")
assert_eq(clip.read_text(), "hello")

// Bundle-level registration
@CapBundle.set_cap_bundle(@CapBundle.NativeCapBundle::memory())
@CapBundle.clipboard_write_text("world")
assert_eq(@CapBundle.clipboard_read_text(), "world")
@CapBundle.reset_cap_bundle()
```

## Adding a capability (third-party / pluggable)

A capability is a package with a `*Driver` trait with safe defaults, a `*Host` with JSON `dispatch_op`, and a `Memory*Driver` for tests. Platform drivers live in `opraying/caps-native` — or in your own MoonBit package implementing the same trait.

New capabilities should also expose the declarative seam — a `CapTable[H]` + `CapMount[H]` (see `Tray/cap.mbt`, `Hotkeys/cap.mbt`, `AppLinks/cap.mbt`) — so one contract serves native direct calls (`mount.instance().host()`), Hermes guests (`opraying/caps-hermes` `extension_of` → `__host.<ns>`, with `CapTable::to_dts()` generating TypeScript declarations), and optional native bindings. Register third-party namespaces using dotted reverse-domain names so they do not collide with reserved short names.

## Runtime Caveats

- `opraying/caps` has zero UI framework or JS engine dependencies; capabilities that pair with a view (canvas, GPU, webview, video) exchange integer handles with the UI host.
- `Fs`, `Terminal`, and `Updater` include small portable C native stubs (`native-stub`) for POSIX/Win32 operations; all other packages are pure MoonBit across `native+js`.

## Changelog & License

See [CHANGELOG.md](CHANGELOG.md) and [LICENSE](LICENSE) (Apache-2.0).
