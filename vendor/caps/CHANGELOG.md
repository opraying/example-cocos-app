# Changelog

## [0.4.2] - 2026-12-12

_Milestone m1: pin-update._

## [0.4.1] - 2026-12-12

_Milestone m0: pin-update._

## [0.4.0] - 2026-12-12

_Milestone m0: pin-update, unpublished._

## 0.4.0

- New package `CapTable` (moved from `opraying/host-value` 0.2.0, which no
  longer ships it): declarative capability tables — `TypeDesc` descriptors,
  `OpSpec[H]`, `EventSpec`, `CapTable[H]` with `dispatch` / `check_payload` /
  `to_dts()`. Code importing `opraying/host-value/CapTable` must switch to
  `opraying/caps/CapTable`; the `to_dts()` header comment now reads
  `(opraying/caps)` instead of `(opraying/host-value)`.
- Requires `opraying/host-value@0.3.0` (HostValue unchanged).

## 0.3.0

- `CapMount`: new `eager` field (`CapMount::new(..., eager~ : Bool = false)`).
  Engines create an eager mount's host when they install the mount instead of
  on first use, so it collects events before the guest touches the namespace.
  `MountedCap` stays lazy. Code building `CapMount` with a struct literal
  must add the field.
- `AppLinks`: `app_links_cap_table()` / `app_links_cap_mount(DeepLinkHost)`
  over a new `AppLinksSession` (one listener on the shared `DeepLinkHost`,
  `attach` / `detach`, queued URLs). Op `appUrl(): string | null`, hidden
  `pollEvents`, stream channel `deep_link` (`DEEP_LINK_CHANNEL`) with payload
  `DeepLinkEvent { url }` (`deep_link_payload`), `survives_reload`; the
  generated subscription helper is `onDeepLinkEvent(cb)`. The mount is eager:
  the launch URL and URLs opened before the guest listens are delivered to its
  first listener. Reload policy `Destroy` detaches the listener and the next
  pump re-attaches it, replaying the URLs opened during the reload.
- `Hotkeys`: hotkey ids are namespaced per session like tray ids.
  `hotkeys_cap_mount` now builds a `HotkeyHost::session(driver)`, which
  registers `s<n>:<id>` at the driver (`HotkeyHost::native_id`) while
  guests, `list` and trigger events keep their own ids; `unregisterAll` and
  a reload remove only that session's hotkeys. `HotkeyHost::new` keeps the
  ids as they are (and `unregister_all` still clears the whole driver).
  `MemoryHotkeyDriver::ids` is new.

## 0.2.0

- New package `CapMount`: `CapMount[H]` (a `CapTable[H]` from
  `opraying/host-value@0.2.0` plus `make_host`, optional per-frame `pump`,
  `take_events` / `has_pending`, `ReloadPolicy` and `destroy`) and
  `MountedCap[H]` (lazy host, `dispatch`, `pump`, `reload`, `close`), so one
  description serves a native session and an engine extension. It is a leaf
  package (only host-value): capability packages import it, and `CapBundle`
  imports every capability, so it cannot live there.
- `Tray`: `tray_cap_table()` / `tray_cap_mount(driver?)` over a new
  `TraySession`. Ops mirror the former Hermes glue (`isSupported`, `create`,
  `setTitle`, `setTooltip`, `setIconName`, `setIconRgba8`, `setStatus`,
  `setMenu`, `setVisible`, `destroy`, `destroyAll`, hidden `pollEvents`),
  with checked arguments: `setMenu` takes a typed `TrayMenuItem[]` (JSON text on
  the wire, so the old `JSON.stringify(menu)` form still works, as do the `kind` /
  `children` aliases; the `{"items": [...]}` wrapper and upper-case `type`
  values are no longer accepted), `setStatus` a lower-case `TrayStatus`. The `tray`
  event payload descriptor covers every `TrayEvent` variant
  (`tray_event_payload`). Tray ids are namespaced per session (`s<n>:<id>` at
  the driver; guests and events see their own ids) and
  `TraySession::destroy_all` removes only that session's trays. Reload
  policy: `Destroy`. `TrayHost::take_events` and
  `MemoryTrayDriver::tray_ids` are new.
- `Hotkeys`: `hotkeys_cap_table()` / `hotkeys_cap_mount(driver?)` over
  `HotkeyHost` (`isSupported`, `parse`, `register`, `unregister`,
  `unregisterAll`, `list`, hidden `pollEvents`; `hotkeys` channel), reload
  policy `Destroy`. `HotkeyHost::take_events` is new.

## 0.1.1

- `CoreCapHooks::from_transport`: `poll_tasks` consumes the "settled" flag
  (`dirty_ref`), so `has_pending` turns false one poll after the last
  request settles. Before, it stayed true until the host cleared
  `dirty_ref` itself, and a host that did not kept rendering frames.

## 0.1.0

- First release. Capability contracts extracted from an app framework into a
  standalone module with PascalCase packages (`Fs`, `AppLinks`, `CapBundle`,
  `CapPacket`, `WindowChrome`, `WindowSafeArea`, ...).
- WebView and Video are not capabilities: they are ui-host view plugins.
- GPU host wiring is not part of `CapBundle`; the app mounts it.


