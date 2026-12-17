///|
/// Host-event channel of hotkey triggers.
pub const HOTKEYS_CHANNEL : String = "hotkeys"

///|
/// Wire payload of one trigger: `{"id": ..., "accelerator": ...}`.
pub fn hotkey_event_payload(id : String, accelerator : String) -> Json {
  { "id": Json::string(id), "accelerator": Json::string(accelerator) }
}

///|
fn hotkey_error(message : String) -> @HostValue.HostError {
  if message.has_prefix("invalid accelerator") ||
    message.has_prefix("hotkey id must be") {
    @HostValue.HostError::bad_args(message)
  } else if message.contains("unsupported") {
    @HostValue.HostError::new(UnsupportedOp, message)
  } else {
    @HostValue.HostError::io(message)
  }
}

///|
/// `parse` result: canonical form, XDG portal trigger, and the macOS Carbon
/// / Win32 codes when the accelerator maps to them.
fn parsed_accelerator_json(accel : Accelerator) -> Json {
  let obj : Map[String, Json] = {
    "canonical": Json::string(accel.to_canonical_string()),
    "xdg": Json::string(accel.to_xdg_portal_trigger()),
  }
  let mac : (UInt32, UInt32)? = Some(accel.to_macos_carbon(is_macos=true)) catch {
    _ => None
  }
  if mac is Some((kc, mods)) {
    obj["macos"] = {
      "keycode": Json::number(kc.to_double()),
      "modifiers": Json::number(mods.to_double()),
    }
  }
  let win : (UInt32, UInt32)? = Some(
    accel.to_win32_hotkey(is_win=true, no_repeat=true),
  ) catch {
    _ => None
  }
  if win is Some((vk, mods)) {
    obj["win32"] = {
      "vk": Json::number(vk.to_double()),
      "modifiers": Json::number(mods.to_double()),
    }
  }
  Json::object(obj)
}

///|
/// The `hotkeys` capability over a `HotkeyHost`: ops, the `hotkeys` event
/// channel and its payload type. `pollEvents` is the compatibility pull form
/// of the channel (served, left out of the TypeScript declaration).
pub fn hotkeys_cap_table() -> @cap_table.CapTable[HotkeyHost] {
  @cap_table.CapTable::new(
    "hotkeys",
    doc="System-wide keyboard shortcuts (desktop only).",
    types=[
      @cap_table.NamedType::new(
        "HotkeyEvent",
        Record([
          @cap_table.Field::new("id", Str),
          @cap_table.Field::new(
            "accelerator",
            Str,
            doc="Canonical accelerator, e.g. `CmdOrCtrl+Shift+K`.",
          ),
        ]),
        doc="A registered hotkey was pressed.",
      ),
    ],
    [
      @cap_table.OpSpec::new(
        "isSupported",
        ret=Bool,
        doc="Whether the host can register global hotkeys.",
        fn(h, _args) { Ok(Bool(h.is_supported())) },
      ),
      @cap_table.OpSpec::new(
        "parse",
        args=[("accelerator", Str)],
        ret=Json,
        doc="Parse an accelerator; JSON text of `{ canonical, xdg, macos?, win32? }`.",
        fn(_h, args) {
          let accel = parse_accelerator(@HostValue.arg_str(args, 0)) catch {
            err =>
              return Err(
                @HostValue.HostError::bad_args("invalid accelerator: \{err}"),
              )
          }
          Ok(Str(parsed_accelerator_json(accel).stringify()))
        },
      ),
      @cap_table.OpSpec::new(
        "register",
        args=[("id", Str), ("accelerator", Str)],
        ret=Str,
        doc="Register (or replace) hotkey `id`; returns the canonical accelerator.",
        fn(h, args) {
          match
            h.register(@HostValue.arg_str(args, 0), @HostValue.arg_str(args, 1)) {
            Ok(canonical) => Ok(Str(canonical))
            Err(e) => Err(hotkey_error(e))
          }
        },
      ),
      @cap_table.OpSpec::new(
        "unregister",
        args=[("id", Str)],
        ret=Bool,
        doc="Remove hotkey `id`; `false` when it was not registered.",
        fn(h, args) { Ok(Bool(h.unregister(@HostValue.arg_str(args, 0)))) },
      ),
      @cap_table.OpSpec::new(
        "unregisterAll",
        ret=Bool,
        doc="Remove every hotkey of this session.",
        fn(h, _args) {
          h.unregister_all()
          Ok(Bool(true))
        },
      ),
      @cap_table.OpSpec::new(
        "list",
        ret=Json,
        doc="JSON text of the registered `HotkeyEvent`-shaped `{ id, accelerator }` entries.",
        fn(h, _args) { Ok(Str(h.list_json())) },
      ),
      @cap_table.OpSpec::new(
        "pollEvents",
        ret=Json,
        hidden=true,
        doc="Pending triggers as a JSON array (compatibility pull form).",
        fn(h, _args) { Ok(Str(h.poll_events_json())) },
      ),
    ],
    events=[
      @cap_table.EventSpec::new(
        HOTKEYS_CHANNEL,
        Ref("HotkeyEvent"),
        poll_op=Some("pollEvents"),
        doc="Listen for presses of the registered hotkeys.",
      ),
    ],
  )
}

///|
/// The hotkeys mount: one `HotkeyHost::session` per mount over `driver` (no
/// driver: `NoopHotkeyDriver`). Hotkey ids are namespaced per session
/// (`s<n>:<id>` at the driver; guests and events see their own ids), so
/// `unregisterAll` and a reload only remove this session's hotkeys. Reload
/// policy: `Destroy` (the session's hotkeys are unregistered; the reloaded
/// guest registers the ones it wants).
pub fn hotkeys_cap_mount(
  driver~ : &HotkeyDriver? = None,
  prefix? : String,
) -> @cap_mount.CapMount[HotkeyHost] {
  @cap_mount.CapMount::new(
    hotkeys_cap_table(),
    make_host=fn() {
      HotkeyHost::session(
        match driver {
          Some(d) => d
          None => NoopHotkeyDriver::new()
        },
        prefix?,
      )
    },
    take_events=fn(h) {
      h
      .take_events()
      .map(fn(e) {
        { channel: HOTKEYS_CHANNEL, payload: hotkey_event_payload(e.0, e.1), }
      })
    },
    has_pending=fn(h) { h.has_pending_events() },
    on_reload=Destroy,
    destroy=fn(h) { h.unregister_all() },
  )
}
