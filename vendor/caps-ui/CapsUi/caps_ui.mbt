///|
/// Map a `@HostValue.HostError` into structured `@CapError.CapError`.
pub fn cap_error_from_host(err : @HostValue.HostError) -> @CapError.CapError {
  match err.code {
    UnsupportedOp => @CapError.CapError::Unsupported(err.message)
    Denied => @CapError.CapError::PermissionDenied(err.message)
    BadArgs => @CapError.CapError::InvalidArgument(err.message)
    NotFound => @CapError.CapError::NotFound(err.message)
    Closed => @CapError.CapError::Cancelled(err.message)
    Io | Internal => @CapError.CapError::Io(err.message)
  }
}

///|
fn require_open(
  session : @CapSession.CapSession,
) -> Unit raise @CapError.CapError {
  if session.is_closed() {
    raise @CapError.CapError::Cancelled("CapSession is closed")
  }
}

///|
fn dispatch_or_raise(
  session : @CapSession.CapSession,
  ns : String,
  op : String,
  args : Array[@HostValue.HostArg],
) -> @HostValue.HostRet raise @CapError.CapError {
  require_open(session)
  match session.dispatch(ns, op, args) {
    Ok(v) => v
    Err(e) => raise cap_error_from_host(e)
  }
}

///|
fn expect_bool(
  ret : @HostValue.HostRet,
  context : String,
) -> Bool raise @CapError.CapError {
  match ret {
    Bool(b) => b
    other =>
      raise @CapError.CapError::Io(
        "\{context}: expected bool return, got \{other}",
      )
  }
}

///|
fn expect_str(
  ret : @HostValue.HostRet,
  context : String,
) -> String raise @CapError.CapError {
  match ret {
    Str(s) => s
    other =>
      raise @CapError.CapError::Io(
        "\{context}: expected string return, got \{other}",
      )
  }
}

///|
fn expect_opt_str(
  ret : @HostValue.HostRet,
  context : String,
) -> String? raise @CapError.CapError {
  match ret {
    Str(s) => Some(s)
    Null | Undef => None
    other =>
      raise @CapError.CapError::Io(
        "\{context}: expected optional string return, got \{other}",
      )
  }
}

// ============================================================================
// Phantom Capability Requirement Tags
// ============================================================================

///|
pub(all) struct CapSessionCap {
  unit : Unit
}

///|
pub(all) struct ClipboardCap {
  unit : Unit
}

///|
pub(all) struct KvCap {
  unit : Unit
}

///|
pub(all) struct TrayCap {
  unit : Unit
}

///|
pub(all) struct HotkeysCap {
  unit : Unit
}

///|
pub(all) struct AppLinksCap {
  unit : Unit
}

// ============================================================================
// Generic CapSession Layer
// ============================================================================

///|
pub let cap_dispatch_cmd : @Ui.CmdService[
  (String, String, Array[@HostValue.HostArg]),
  @HostValue.HostRet,
  @CapError.CapError,
  @Ui.Provided[CapSessionCap],
] = @Ui.CmdService::make("caps/dispatch")

///|
pub let cap_channel_sub : @Ui.SubService[
  String,
  Json,
  @Ui.Provided[CapSessionCap],
] = @Ui.SubService::make("caps/channel")

///|
/// Namespace-scoped channel subscription `(ns, channel)` preventing
/// cross-capability collisions when two capabilities emit on the same channel name.
pub let cap_ns_channel_sub : @Ui.SubService[
  (String, String),
  Json,
  @Ui.Provided[CapSessionCap],
] = @Ui.SubService::make("caps/ns_channel")

///|
pub fn cap_session_layer(
  session : @CapSession.CapSession,
) -> @Ui.Layer[@Ui.Provided[CapSessionCap]] {
  let cmds : @Ui.Layer[@Ui.Provided[CapSessionCap]] = cap_dispatch_cmd.to_layer_sync(req => {
      let (ns, op, args) = req
      dispatch_or_raise(session, ns, op, args)
    },
  )
  let subs : @Ui.Layer[@Ui.Provided[CapSessionCap]] = cap_channel_sub.to_layer(fn(
    channel,
    emit,
  ) {
    session.subscribe(channel, emit)
  })
  let ns_subs : @Ui.Layer[@Ui.Provided[CapSessionCap]] = cap_ns_channel_sub.to_layer(fn(
      req,
      emit,
    ) {
      session.subscribe_ns(req.0, req.1, emit)
    },
  )
  cmds.merge(subs).merge(ns_subs)
}

// ============================================================================
// Clipboard Layer
// ============================================================================

///|
pub let clipboard_read_cmd : @Ui.CmdService[
  Unit,
  String,
  @CapError.CapError,
  @Ui.Provided[ClipboardCap],
] = @Ui.CmdService::make("caps/clipboard_read")

///|
pub let clipboard_write_cmd : @Ui.CmdService[
  String,
  Unit,
  @CapError.CapError,
  @Ui.Provided[ClipboardCap],
] = @Ui.CmdService::make("caps/clipboard_write")

///|
pub fn clipboard_layer(
  session : @CapSession.CapSession,
) -> @Ui.Layer[@Ui.Provided[ClipboardCap]] {
  let l1 : @Ui.Layer[@Ui.Provided[ClipboardCap]] = clipboard_read_cmd.to_layer_sync(_u => {
      expect_str(
        dispatch_or_raise(session, "clipboard", "read", []),
        "clipboard.read",
      )
    },
  )
  let l2 : @Ui.Layer[@Ui.Provided[ClipboardCap]] = clipboard_write_cmd.to_layer_sync(text => {
      ignore(dispatch_or_raise(session, "clipboard", "write", [Str(text)]))
    },
  )
  l1.merge(l2)
}

// ============================================================================
// KV Storage Layer
// ============================================================================

///|
pub let kv_get_cmd : @Ui.CmdService[
  String,
  String?,
  @CapError.CapError,
  @Ui.Provided[KvCap],
] = @Ui.CmdService::make("caps/kv_get")

///|
pub let kv_set_cmd : @Ui.CmdService[
  (String, String),
  Unit,
  @CapError.CapError,
  @Ui.Provided[KvCap],
] = @Ui.CmdService::make("caps/kv_set")

///|
pub let kv_remove_cmd : @Ui.CmdService[
  String,
  Unit,
  @CapError.CapError,
  @Ui.Provided[KvCap],
] = @Ui.CmdService::make("caps/kv_remove")

///|
pub fn kv_layer(
  session : @CapSession.CapSession,
) -> @Ui.Layer[@Ui.Provided[KvCap]] {
  let l1 : @Ui.Layer[@Ui.Provided[KvCap]] = kv_get_cmd.to_layer_sync(key => {
    expect_opt_str(
      dispatch_or_raise(session, "origin", "get", [Str(key)]),
      "origin.get",
    )
  })
  let l2 : @Ui.Layer[@Ui.Provided[KvCap]] = kv_set_cmd.to_layer_sync(pair => {
    ignore(
      dispatch_or_raise(session, "origin", "set", [Str(pair.0), Str(pair.1)]),
    )
  })
  let l3 : @Ui.Layer[@Ui.Provided[KvCap]] = kv_remove_cmd.to_layer_sync(key => {
    ignore(dispatch_or_raise(session, "origin", "remove", [Str(key)]))
  })
  l1.merge(l2).merge(l3)
}

// ============================================================================
// Tray Layer
// ============================================================================

///|
pub let tray_create_cmd : @Ui.CmdService[
  (String, String?),
  Bool,
  @CapError.CapError,
  @Ui.Provided[TrayCap],
] = @Ui.CmdService::make("caps/tray_create")

///|
pub let tray_set_title_cmd : @Ui.CmdService[
  (String, String),
  Bool,
  @CapError.CapError,
  @Ui.Provided[TrayCap],
] = @Ui.CmdService::make("caps/tray_set_title")

///|
pub let tray_destroy_all_cmd : @Ui.CmdService[
  Unit,
  Bool,
  @CapError.CapError,
  @Ui.Provided[TrayCap],
] = @Ui.CmdService::make("caps/tray_destroy_all")

///|
pub let tray_events_sub : @Ui.SubService[Unit, Json, @Ui.Provided[TrayCap]] = @Ui.SubService::make(
  "caps/tray_events",
)

///|
pub fn tray_layer(
  session : @CapSession.CapSession,
) -> @Ui.Layer[@Ui.Provided[TrayCap]] {
  let c1 : @Ui.Layer[@Ui.Provided[TrayCap]] = tray_create_cmd.to_layer_sync(req => {
    let (id, title) = req
    let args : Array[@HostValue.HostArg] = match title {
      Some(t) => [Str(id), Str(t)]
      None => [Str(id)]
    }
    expect_bool(
      dispatch_or_raise(session, "tray", "create", args),
      "tray.create",
    )
  })
  let c2 : @Ui.Layer[@Ui.Provided[TrayCap]] = tray_set_title_cmd.to_layer_sync(req => {
    expect_bool(
      dispatch_or_raise(session, "tray", "setTitle", [Str(req.0), Str(req.1)]),
      "tray.setTitle",
    )
  })
  let c3 : @Ui.Layer[@Ui.Provided[TrayCap]] = tray_destroy_all_cmd.to_layer_sync(_u => {
      expect_bool(
        dispatch_or_raise(session, "tray", "destroyAll", []),
        "tray.destroyAll",
      )
    },
  )
  let s1 : @Ui.Layer[@Ui.Provided[TrayCap]] = tray_events_sub.to_layer(fn(
    _u,
    emit,
  ) {
    session.subscribe_ns("tray", @Tray.TRAY_CHANNEL, emit)
  })
  c1.merge(c2).merge(c3).merge(s1)
}

// ============================================================================
// Hotkeys Layer
// ============================================================================

///|
pub let hotkey_register_cmd : @Ui.CmdService[
  (String, String),
  String,
  @CapError.CapError,
  @Ui.Provided[HotkeysCap],
] = @Ui.CmdService::make("caps/hotkey_register")

///|
pub let hotkey_unregister_all_cmd : @Ui.CmdService[
  Unit,
  Bool,
  @CapError.CapError,
  @Ui.Provided[HotkeysCap],
] = @Ui.CmdService::make("caps/hotkey_unregister_all")

///|
pub let hotkey_events_sub : @Ui.SubService[Unit, Json, @Ui.Provided[HotkeysCap]] = @Ui.SubService::make(
  "caps/hotkey_events",
)

///|
pub fn hotkeys_layer(
  session : @CapSession.CapSession,
) -> @Ui.Layer[@Ui.Provided[HotkeysCap]] {
  let c1 : @Ui.Layer[@Ui.Provided[HotkeysCap]] = hotkey_register_cmd.to_layer_sync(req => {
      expect_str(
        dispatch_or_raise(session, "hotkeys", "register", [
          Str(req.0),
          Str(req.1),
        ]),
        "hotkeys.register",
      )
    },
  )
  let c2 : @Ui.Layer[@Ui.Provided[HotkeysCap]] = hotkey_unregister_all_cmd.to_layer_sync(_u => {
      expect_bool(
        dispatch_or_raise(session, "hotkeys", "unregisterAll", []),
        "hotkeys.unregisterAll",
      )
    },
  )
  let s1 : @Ui.Layer[@Ui.Provided[HotkeysCap]] = hotkey_events_sub.to_layer(fn(
    _u,
    emit,
  ) {
    session.subscribe_ns("hotkeys", @Hotkeys.HOTKEYS_CHANNEL, emit)
  })
  c1.merge(c2).merge(s1)
}

// ============================================================================
// AppLinks Layer
// ============================================================================

///|
pub let app_links_url_cmd : @Ui.CmdService[
  Unit,
  String?,
  @CapError.CapError,
  @Ui.Provided[AppLinksCap],
] = @Ui.CmdService::make("caps/app_links_url")

///|
pub let deep_link_events_sub : @Ui.SubService[
  Unit,
  Json,
  @Ui.Provided[AppLinksCap],
] = @Ui.SubService::make("caps/deep_link_events")

///|
pub fn app_links_layer(
  session : @CapSession.CapSession,
) -> @Ui.Layer[@Ui.Provided[AppLinksCap]] {
  let c1 : @Ui.Layer[@Ui.Provided[AppLinksCap]] = app_links_url_cmd.to_layer_sync(_u => {
      match dispatch_or_raise(session, "appLinks", "appUrl", []) {
        Str(u) => Some(u)
        Null | Undef => None
        other =>
          raise @CapError.CapError::Io(
            "appLinks.appUrl: unexpected return \{other}",
          )
      }
    },
  )
  let s1 : @Ui.Layer[@Ui.Provided[AppLinksCap]] = deep_link_events_sub.to_layer(fn(
      _u,
      emit,
    ) {
      session.subscribe_ns(
        "appLinks",
        @AppLinks.DEEP_LINK_CHANNEL,
        emit,
        replay_backlog=true,
      )
    },
  )
  c1.merge(s1)
}
