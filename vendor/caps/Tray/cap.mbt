///|
/// Host-event channel of tray events.
pub const TRAY_CHANNEL : String = "tray"

///|
let tray_session_seq : Ref[Int32] = { val: 0, }

///|
/// The trays of one guest session.
///
/// A tray is a process-wide OS resource and every session talks to the same
/// `TrayDriver`, so a session prefixes the ids its guest picks with a
/// process-unique `s<n>:` namespace: two sessions creating `"main"` get two
/// trays, events come back with the guest's own id, and `destroy_all`
/// removes only this session's trays (`TrayHost::destroy_all` would remove
/// every tray of the driver).
pub struct TraySession {
  priv host : TrayHost
  priv prefix : String
}

///|
pub fn TraySession::new(driver : &TrayDriver, prefix? : String) -> TraySession {
  let p = match prefix {
    Some(v) => v
    None => {
      tray_session_seq.val += 1
      "s\{tray_session_seq.val}:"
    }
  }
  { host: TrayHost::new(driver), prefix: p, }
}

///|
/// The driver-level id of the guest's tray `id`.
pub fn TraySession::native_id(self : TraySession, id : String) -> String {
  self.prefix + id
}

///|
fn TraySession::guest_id(self : TraySession, native_id : String) -> String {
  if native_id.has_prefix(self.prefix) {
    native_id.unsafe_substring(
      start=self.prefix.length(),
      end=native_id.length(),
    )
  } else {
    native_id
  }
}

///|
/// The underlying host (driver-level ids).
pub fn TraySession::host(self : TraySession) -> TrayHost {
  self.host
}

///|
/// The guest ids of this session's trays.
pub fn TraySession::ids(self : TraySession) -> Array[String] {
  self.host.list_ids().map(fn(id) { self.guest_id(id) })
}

///|
pub fn TraySession::has_pending_events(self : TraySession) -> Bool {
  self.host.has_pending_events()
}

///|
/// Remove and return the pending events as `TrayEvent` payloads (see
/// `tray_event_payload`) carrying the guest's tray ids.
pub fn TraySession::take_events(self : TraySession) -> Array[Json] {
  self.host
  .take_events()
  .map(fn(e) { tray_event_payload(self.guest_id(e.0), e.1) })
}

///|
/// Destroy this session's trays and drop their pending events.
pub fn TraySession::destroy_all(self : TraySession) -> Unit {
  for id in self.host.list_ids() {
    ignore(self.host.destroy(id))
  }
  ignore(self.host.take_events())
}

///|
/// Wire payload of one tray event: `{"trayId": ..., "type": ..., ...}`,
/// the shape of `TrayEvent` in the tray CapTable.
pub fn tray_event_payload(tray_id : String, event : TrayEvent) -> Json {
  let obj : Map[String, Json] = { "trayId": Json::string(tray_id) }
  match event {
    Click(item_id~, checked~) => {
      obj["type"] = Json::string("click")
      obj["itemId"] = Json::string(item_id)
      if checked is Some(b) {
        obj["checked"] = Json::boolean(b)
      }
    }
    TrayActivate(x~, y~) => {
      obj["type"] = Json::string("activate")
      obj["x"] = Json::number(x)
      obj["y"] = Json::number(y)
    }
    TraySecondaryActivate(x~, y~) => {
      obj["type"] = Json::string("secondaryActivate")
      obj["x"] = Json::number(x)
      obj["y"] = Json::number(y)
    }
    ContextMenu(x~, y~) => {
      obj["type"] = Json::string("contextMenu")
      obj["x"] = Json::number(x)
      obj["y"] = Json::number(y)
    }
  }
  Json::object(obj)
}

///|
fn tray_error(message : String) -> @HostValue.HostError {
  if message.has_prefix("tray not found") {
    @HostValue.HostError::not_found(message)
  } else if message.has_prefix("invalid tray menu") ||
    message.has_prefix("tray id must be") ||
    message.has_prefix("invalid RGBA8") {
    @HostValue.HostError::bad_args(message)
  } else if message.has_prefix("system tray unsupported") {
    @HostValue.HostError::new(UnsupportedOp, message)
  } else {
    @HostValue.HostError::io(message)
  }
}

///|
/// `Bool(true)`, or the error with driver-level ids shown as guest ids.
fn TraySession::done(
  self : TraySession,
  r : Result[Unit, String],
) -> Result[@HostValue.HostRet, @HostValue.HostError] {
  match r {
    Ok(_) => Ok(Bool(true))
    Err(e) => Err(tray_error(e.replace_all(old=self.prefix, new="")))
  }
}

///|
/// `""` and absent both mean "no icon name".
fn icon_name_arg(args : Array[@HostValue.HostArg], index : Int32) -> String? {
  match @cap_table.arg_opt_str(args, index) {
    Some("") | None => None
    Some(s) => Some(s)
  }
}

///|
fn tray_types() -> Array[@cap_table.NamedType] {
  let xy = fn(doc : String) -> Array[@cap_table.Field] {
    [
      @cap_table.Field::new("trayId", Str),
      @cap_table.Field::new("x", Num, doc="Screen x of the \{doc}."),
      @cap_table.Field::new("y", Num, doc="Screen y of the \{doc}."),
    ]
  }
  [
    @cap_table.NamedType::new(
      "TrayStatus",
      Enum(["active", "attention", "passive"]),
      doc="Indicator state of a tray icon.",
    ),
    @cap_table.NamedType::new(
      "TrayMenuItem",
      Record([
        @cap_table.Field::new(
          "id",
          Opt(Str),
          doc="Item id, unique across the whole menu; required except for separators.",
        ),
        @cap_table.Field::new(
          "type",
          Opt(Enum(["normal", "checkbox", "radio", "separator", "submenu"])),
          doc="Item kind (default `normal`).",
        ),
        @cap_table.Field::new("label", Opt(Str)),
        @cap_table.Field::new("enabled", Opt(Bool), doc="Default `true`."),
        @cap_table.Field::new(
          "accelerator",
          Opt(Str),
          doc="Shortcut such as `CmdOrCtrl+Q`.",
        ),
        @cap_table.Field::new(
          "checked",
          Opt(Bool),
          doc="State of a `checkbox` or `radio` item.",
        ),
        @cap_table.Field::new(
          "group",
          Opt(Int),
          doc="Radio group of a `radio` item (default 0).",
        ),
        @cap_table.Field::new(
          "submenu",
          Opt(List(Ref("TrayMenuItem"))),
          doc="Children of a `submenu` item.",
        ),
      ]),
      doc="One entry of a tray menu.",
    ),
    @cap_table.NamedType::new(
      "TrayEvent",
      Tagged("type", [
        @cap_table.Variant::new(
          "click",
          [
            @cap_table.Field::new("trayId", Str),
            @cap_table.Field::new("itemId", Str),
            @cap_table.Field::new(
              "checked",
              Opt(Bool),
              doc="New state of a checkbox or radio item.",
            ),
          ],
          doc="A menu item was chosen.",
        ),
        @cap_table.Variant::new(
          "activate",
          xy("click"),
          doc="The icon was clicked.",
        ),
        @cap_table.Variant::new(
          "secondaryActivate",
          xy("click"),
          doc="The icon was clicked with the secondary button.",
        ),
        @cap_table.Variant::new(
          "contextMenu",
          xy("request"),
          doc="The icon's context menu was requested.",
        ),
      ]),
      doc="An event of one of the session's trays.",
    ),
  ]
}

///|
/// The `tray` capability: ops on a `TraySession`, the `tray` event
/// channel and the types its TypeScript declaration uses.
///
/// `pollEvents` is the compatibility pull form of the `tray` channel; it
/// is served but left out of the declaration (`onTrayEvent` replaces it).
/// Errors surface to the guest as exceptions (`code: message`).
pub fn tray_cap_table() -> @cap_table.CapTable[TraySession] {
  @cap_table.CapTable::new(
    "tray",
    doc="System tray icons of this session (desktop only).",
    types=tray_types(),
    [
      @cap_table.OpSpec::new(
        "isSupported",
        ret=Bool,
        doc="Whether the host can show tray icons.",
        fn(s, _args) { Ok(Bool(s.host.is_supported())) },
      ),
      @cap_table.OpSpec::new(
        "create",
        args=[
          ("id", Str),
          ("title", Opt(Str)),
          ("tooltip", Opt(Str)),
          ("iconName", Opt(Str)),
        ],
        ret=Bool,
        doc="Create (or replace) the tray `id`.",
        fn(s, args) {
          let id = trim_ascii(@HostValue.arg_str(args, 0))
          if id == "" {
            return Err(
              @HostValue.HostError::bad_args("tray id must be non-empty"),
            )
          }
          s.done(
            s.host.create(
              s.native_id(id),
              title=@cap_table.arg_opt_str(args, 1).unwrap_or(""),
              tooltip=@cap_table.arg_opt_str(args, 2).unwrap_or(""),
              icon_name=icon_name_arg(args, 3),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setTitle",
        args=[("id", Str), ("title", Str)],
        ret=Bool,
        fn(s, args) {
          s.done(
            s.host.set_title(
              s.native_id(@HostValue.arg_str(args, 0)),
              @HostValue.arg_str(args, 1),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setTooltip",
        args=[("id", Str), ("tooltip", Str)],
        ret=Bool,
        fn(s, args) {
          s.done(
            s.host.set_tooltip(
              s.native_id(@HostValue.arg_str(args, 0)),
              @HostValue.arg_str(args, 1),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setIconName",
        args=[("id", Str), ("iconName", Opt(Str))],
        ret=Bool,
        doc="Use a named system icon; empty or absent clears it.",
        fn(s, args) {
          s.done(
            s.host.set_icon_name(
              s.native_id(@HostValue.arg_str(args, 0)),
              icon_name_arg(args, 1),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setIconRgba8",
        args=[("id", Str), ("width", Int), ("height", Int), ("rgba", Bytes)],
        ret=Bool,
        doc="Use an RGBA8 bitmap (`width * height * 4` bytes) as the icon.",
        fn(s, args) {
          s.done(
            s.host.set_icon_rgba8(
              s.native_id(@HostValue.arg_str(args, 0)),
              @cap_table.arg_int(args, 1),
              @cap_table.arg_int(args, 2),
              @HostValue.arg_bytes(args, 3).unwrap_or(b""),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setStatus",
        args=[("id", Str), ("status", Ref("TrayStatus"))],
        ret=Bool,
        fn(s, args) {
          let status = TrayStatus::from_wire_string(@HostValue.arg_str(args, 1)) catch {
            err => return Err(@HostValue.HostError::bad_args("\{err}"))
          }
          s.done(
            s.host.set_status(s.native_id(@HostValue.arg_str(args, 0)), status),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setMenu",
        args=[("id", Str), ("items", List(Ref("TrayMenuItem")))],
        ret=Bool,
        doc="Replace the tray's menu (validated: unique ids, valid accelerators, one checked radio per group).",
        fn(s, args) {
          // Checked against the descriptor already; decode to the model.
          s.done(
            s.host.set_menu_json(
              s.native_id(@HostValue.arg_str(args, 0)),
              @HostValue.arg_str(args, 1),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "setVisible",
        args=[("id", Str), ("visible", Opt(Bool))],
        ret=Bool,
        doc="Show or hide the tray (default: show).",
        fn(s, args) {
          s.done(
            s.host.set_visible(
              s.native_id(@HostValue.arg_str(args, 0)),
              @HostValue.arg_bool(args, 1).unwrap_or(true),
            ),
          )
        },
      ),
      @cap_table.OpSpec::new(
        "destroy",
        args=[("id", Str)],
        ret=Bool,
        doc="Remove the tray `id`; `false` when it did not exist.",
        fn(s, args) {
          Ok(Bool(s.host.destroy(s.native_id(@HostValue.arg_str(args, 0)))))
        },
      ),
      @cap_table.OpSpec::new(
        "destroyAll",
        ret=Bool,
        doc="Remove every tray of this session.",
        fn(s, _args) {
          s.destroy_all()
          Ok(Bool(true))
        },
      ),
      @cap_table.OpSpec::new(
        "pollEvents",
        ret=Json,
        hidden=true,
        doc="Pending events as a JSON array of `TrayEvent` (compatibility pull form).",
        fn(s, _args) { Ok(Str(Json::array(s.take_events()).stringify())) },
      ),
    ],
    events=[
      @cap_table.EventSpec::new(
        TRAY_CHANNEL,
        Ref("TrayEvent"),
        buffer=256,
        survives_reload=false,
        poll_op=Some("pollEvents"),
        doc="Listen for clicks on the session's trays and their menus.",
      ),
    ],
  )
}

///|
/// The tray mount: one `TraySession` per mount over `driver` (no driver:
/// `NoopTrayDriver`).
///
/// Reload policy: `Destroy`. A reload removes every tray the guest created
/// (and drops its undelivered events); the reloaded guest recreates the
/// trays it wants, so a dev reload never leaves stale icons in the menu bar.
pub fn tray_cap_mount(
  driver~ : &TrayDriver? = None,
  prefix? : String,
) -> @cap_mount.CapMount[TraySession] {
  @cap_mount.CapMount::new(
    tray_cap_table(),
    make_host=fn() {
      TraySession::new(
        match driver {
          Some(d) => d
          None => NoopTrayDriver::new()
        },
        prefix?,
      )
    },
    take_events=fn(s) {
      s.take_events().map(fn(p) { { channel: TRAY_CHANNEL, payload: p, } })
    },
    has_pending=fn(s) { s.has_pending_events() },
    on_reload=Destroy,
    destroy=fn(s) { s.destroy_all() },
  )
}
