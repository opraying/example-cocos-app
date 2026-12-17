///|
fn encode_string_array_json(items : Array[String]) -> String {
  let arr : Array[Json] = []
  for item in items {
    arr.push(Json::string(item))
  }
  Json::array(arr).stringify()
}

///|
/// Capability contract of `dialog` (open/save file pickers and message boxes).
pub fn dialog_cap_table() -> @cap_table.CapTable[DialogHost] {
  @cap_table.CapTable::new(
    "dialog",
    doc="Native file open/save dialogs and modal message boxes.",
    [
      @cap_table.OpSpec::new("openFile", args=[("specJson", Str)], ret=Str, fn(
        h,
        args,
      ) {
        let spec = parse_open_file_dialog_json(@HostValue.arg_str(args, 0)) catch {
          e => return Err(@HostValue.HostError::bad_args("\{e}"))
        }
        let res = h.show(OpenFile(spec)) catch {
          e => return Err(@HostValue.HostError::internal("\{e}"))
        }
        Ok(Str(dialog_result_json(res).stringify()))
      }),
      @cap_table.OpSpec::new("saveFile", args=[("specJson", Str)], ret=Str, fn(
        h,
        args,
      ) {
        let spec = parse_save_file_dialog_json(@HostValue.arg_str(args, 0)) catch {
          e => return Err(@HostValue.HostError::bad_args("\{e}"))
        }
        let res = h.show(SaveFile(spec)) catch {
          e => return Err(@HostValue.HostError::internal("\{e}"))
        }
        Ok(Str(dialog_result_json(res).stringify()))
      }),
      @cap_table.OpSpec::new("messageBox", args=[("specJson", Str)], ret=Str, fn(
        h,
        args,
      ) {
        let spec = parse_message_box_json(@HostValue.arg_str(args, 0)) catch {
          e => return Err(@HostValue.HostError::bad_args("\{e}"))
        }
        let res = h.show(MessageBox(spec)) catch {
          e => return Err(@HostValue.HostError::internal("\{e}"))
        }
        Ok(Str(dialog_result_json(res).stringify()))
      }),
    ],
  )
}

///|
/// Package the `dialog` capability for `CapSession::mount` or Hermes
/// `extension_of`. Defaults to `MemoryDialogDriver` when `driver` is `None`.
pub fn dialog_cap_mount(
  driver~ : &DialogDriver? = None,
) -> @cap_mount.CapMount[DialogHost] {
  @cap_mount.CapMount::new(dialog_cap_table(), make_host=fn() {
    let drv : &DialogDriver = match driver {
      Some(d) => d
      None => MemoryDialogDriver::new()
    }
    DialogHost::new_dyn(drv)
  })
}

///|
/// Capability contract of `notifications`.
pub fn notifications_cap_table() -> @cap_table.CapTable[NotificationHost] {
  @cap_table.CapTable::new(
    "notifications",
    doc="Session-scoped OS user notifications and action events.",
    [
      @cap_table.OpSpec::new("show", args=[("specJson", Str)], ret=Bool, fn(
        h,
        args,
      ) {
        let spec = parse_notification_json(@HostValue.arg_str(args, 0)) catch {
          e => return Err(@HostValue.HostError::bad_args("\{e}"))
        }
        h.show(spec) catch {
          e => return Err(@HostValue.HostError::internal("\{e}"))
        }
        Ok(Bool(true))
      }),
      @cap_table.OpSpec::new("close", args=[("id", Str)], ret=Void, fn(
        h,
        args,
      ) {
        h.close(@HostValue.arg_str(args, 0))
        Ok(Void)
      }),
      @cap_table.OpSpec::new("closeAll", ret=Void, fn(h, _args) {
        h.close_all()
        Ok(Void)
      }),
      @cap_table.OpSpec::new("drainEvents", ret=Str, fn(h, _args) {
        Ok(Str(encode_notification_events_json(h.drain_events())))
      }),
      @cap_table.OpSpec::new("activeIds", ret=Str, fn(h, _args) {
        Ok(Str(encode_string_array_json(h.active_ids())))
      }),
    ],
  )
}

///|
/// Package the `notifications` capability for `CapSession::mount` or Hermes
/// `extension_of`.
pub fn notifications_cap_mount(
  driver~ : &NotificationDriver? = None,
  prefix~ : String = "",
) -> @cap_mount.CapMount[NotificationHost] {
  @cap_mount.CapMount::new(
    notifications_cap_table(),
    make_host=fn() {
      let drv : &NotificationDriver = match driver {
        Some(d) => d
        None => MemoryNotificationDriver::new()
      }
      NotificationHost::new_dyn(drv, prefix~)
    },
    destroy=fn(h) { h.close_all() },
  )
}

///|
/// Capability contract of `dnd` (session-scoped window file drop stream).
pub fn dnd_cap_table() -> @cap_table.CapTable[DndSession] {
  @cap_table.CapTable::new(
    "dnd",
    doc="Session-scoped OS file drag-and-drop event stream.",
    [
      @cap_table.OpSpec::new("drainEvents", ret=Str, fn(s, _args) {
        Ok(Str(encode_file_drop_events_json(s.drain_events())))
      }),
      @cap_table.OpSpec::new("pendingLen", ret=Int, fn(s, _args) {
        Ok(Int(s.pending_len()))
      }),
      @cap_table.OpSpec::new("resetForReload", ret=Void, fn(s, _args) {
        s.clear_queue()
        Ok(Void)
      }),
    ],
  )
}

///|
/// Package the `dnd` capability over `host` for `CapSession::mount` or Hermes
/// `extension_of`. Eagerly attaches its `DndSession` so drops queued before
/// first guest access are retained, clears only the session queue on guest
/// reload, and detaches cleanly on session close.
pub fn dnd_cap_mount(host : DndHost) -> @cap_mount.CapMount[DndSession] {
  @cap_mount.CapMount::new(
    dnd_cap_table(),
    make_host=fn() { DndSession::new(host) },
    reload_host=Some(fn(s) { s.clear_queue() }),
    destroy=fn(s) { s.reset_for_reload() },
    eager=true,
  )
}
