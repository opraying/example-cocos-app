# opraying/caps-ui

Zero-FFI Effect UI (`opraying/ui`) `Layer` / `CmdService` / `SubService` bindings over `opraying/caps/CapSession`.

## Packages

- `CapsUi`: typed `CmdService`, `SubService`, and `Layer` builders (`CapSessionCap`, `ClipboardCap`, `KvCap`, `TrayCap`, `HotkeysCap`, `AppLinksCap`, plus `cap_ns_channel_sub`) backed by `@CapSession.CapSession` with zero global state and zero OS/FFI dependencies.
