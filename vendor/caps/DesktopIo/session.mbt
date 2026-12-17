///|
let notif_session_seq : Ref[Int32] = { val: 0, }

///|
/// Per-session notification controller over a shared `&NotificationDriver`:
/// prefixes notification IDs with a session namespace (`"s<n>:"`) so
/// `close_all()` clears only this session's notifications.
pub struct NotificationSession {
  priv driver : &NotificationDriver
  priv prefix : String
  priv active_ids : Map[String, Bool]
}

///|
pub fn NotificationSession::new(
  driver : &NotificationDriver,
  prefix? : String,
) -> NotificationSession {
  let p = match prefix {
    Some(v) => v
    None => {
      notif_session_seq.val += 1
      "s\{notif_session_seq.val}:"
    }
  }
  { driver, prefix: p, active_ids: Map([]), }
}

///|
pub fn NotificationSession::prefix(self : NotificationSession) -> String {
  self.prefix
}

///|
pub fn NotificationSession::native_id(
  self : NotificationSession,
  id : String,
) -> String {
  self.prefix + id
}

///|
pub fn NotificationSession::guest_id(
  self : NotificationSession,
  native_id : String,
) -> String {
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
pub fn NotificationSession::show(
  self : NotificationSession,
  spec : NotificationSpec,
) -> Unit raise DesktopIoError {
  validate_notification_spec(spec)
  self.driver.show({ ..spec, id: self.native_id(spec.id), })
  self.active_ids[spec.id] = true
}

///|
pub fn NotificationSession::close(
  self : NotificationSession,
  id : String,
) -> Unit {
  if self.active_ids.contains(id) {
    self.active_ids.remove(id)
    self.driver.close(self.native_id(id))
  }
}

///|
/// Close only notifications created by this session.
pub fn NotificationSession::close_all(self : NotificationSession) -> Unit {
  let ids = self.active_ids.keys().collect()
  self.active_ids.clear()
  for id in ids {
    self.driver.close(self.native_id(id))
  }
}

///|
pub fn NotificationSession::ids(self : NotificationSession) -> Array[String] {
  let out = self.active_ids.keys().collect()
  out.sort_by(String::lexical_compare)
  out
}

///|
/// Per-session drag-and-drop listener wrapper over a shared `DndHost`:
/// `detach` / `reset_for_reload` removes only this session's listener and queue.
pub struct DndSession {
  priv host : DndHost
  priv mut listener : Int32?
  priv pending : Array[FileDropEvent]
}

///|
pub fn DndSession::new(host : DndHost) -> DndSession {
  let s : DndSession = { host, listener: None, pending: [], }
  s.attach()
  s
}

///|
pub fn DndSession::attach(self : DndSession) -> Unit {
  if self.listener is None {
    let pending = self.pending
    self.listener = Some(self.host.on_event(fn(ev) { pending.push(ev) }))
  }
}

///|
pub fn DndSession::detach(self : DndSession) -> Unit {
  if self.listener is Some(id) {
    ignore(self.host.off_event(id))
    self.listener = None
  }
}

///|
pub fn DndSession::is_attached(self : DndSession) -> Bool {
  self.listener is Some(_)
}

///|
pub fn DndSession::drain_events(self : DndSession) -> Array[FileDropEvent] {
  let out = self.pending.copy()
  self.pending.clear()
  out
}

///|
pub fn DndSession::pending_len(self : DndSession) -> Int32 {
  self.pending.length()
}

///|
/// Clear only this session's buffered events without detaching its listener.
pub fn DndSession::clear_queue(self : DndSession) -> Unit {
  self.pending.clear()
}

///|
/// Clear this session's buffered events without detaching its active listener
/// (safe for live-session reloads).
pub fn DndSession::clear_for_reload(self : DndSession) -> Unit {
  self.pending.clear()
}

///|
pub fn DndSession::reset_for_reload(self : DndSession) -> Unit {
  self.detach()
  self.pending.clear()
}
