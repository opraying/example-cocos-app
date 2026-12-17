///|
/// Portable Companion Device Messaging & Sync capability modeling watchOS
/// `WCSession` (WatchConnectivity) and Wear OS Wearable Data Layer
/// (`MessageClient`, `DataClient`, `ChannelClient`).
///
/// Pure MoonBit (`supported_targets = "native+js"`, 0 C stubs).

///|
/// Reachability and pairing snapshot for the paired companion device.
#derive(Eq, Debug)
pub(all) struct CompanionStatus {
  supported : Bool
  paired : Bool
  companion_app_installed : Bool
  reachable : Bool
}

///|
/// Creates a `CompanionStatus` value (defaults to all `false`).
pub fn CompanionStatus::new(
  supported~ : Bool = false,
  paired~ : Bool = false,
  companion_app_installed~ : Bool = false,
  reachable~ : Bool = false,
) -> CompanionStatus {
  { supported, paired, companion_app_installed, reachable, }
}

///|
/// Returns the honest unsupported `CompanionStatus` (all fields `false`).
pub fn CompanionStatus::unsupported() -> CompanionStatus {
  CompanionStatus::new()
}

///|
/// Serializes a `CompanionStatus` to JSON.
pub fn CompanionStatus::to_json(self : CompanionStatus) -> Json {
  Json::object(
    Map([
      ("supported", Json::boolean(self.supported)),
      ("paired", Json::boolean(self.paired)),
      ("companion_app_installed", Json::boolean(self.companion_app_installed)),
      ("reachable", Json::boolean(self.reachable)),
    ]),
  )
}

///|
/// Interactive message received from the paired companion device.
#derive(Eq, Debug)
pub(all) struct CompanionMessage {
  id : String
  text : String
  wants_reply : Bool
  timestamp_ms : Int64
}

///|
/// Creates a `CompanionMessage`.
pub fn CompanionMessage::new(
  id : String,
  text : String,
  wants_reply~ : Bool = false,
  timestamp_ms~ : Int64 = 0L,
) -> CompanionMessage {
  { id, text, wants_reply, timestamp_ms, }
}

///|
/// Serializes a `CompanionMessage` to JSON.
pub fn CompanionMessage::to_json(self : CompanionMessage) -> Json {
  Json::object(
    Map([
      ("id", Json::string(self.id)),
      ("text", Json::string(self.text)),
      ("wants_reply", Json::boolean(self.wants_reply)),
      ("timestamp_ms", Json::number(self.timestamp_ms.to_double())),
    ]),
  )
}

///|
/// Background file transfer received from the paired companion device.
#derive(Eq, Debug)
pub(all) struct CompanionTransferredFile {
  path : String
  metadata_json : String
  timestamp_ms : Int64
}

///|
/// Creates a `CompanionTransferredFile`.
pub fn CompanionTransferredFile::new(
  path : String,
  metadata_json~ : String = "{}",
  timestamp_ms~ : Int64 = 0L,
) -> CompanionTransferredFile {
  { path, metadata_json, timestamp_ms, }
}

///|
/// Serializes a `CompanionTransferredFile` to JSON.
pub fn CompanionTransferredFile::to_json(
  self : CompanionTransferredFile,
) -> Json {
  Json::object(
    Map([
      ("path", Json::string(self.path)),
      ("metadata_json", Json::string(self.metadata_json)),
      ("timestamp_ms", Json::number(self.timestamp_ms.to_double())),
    ]),
  )
}

// ============================================================================
// CompanionDriver trait & honest unsupported defaults
// ============================================================================

///|
let unsupported_companion_err : String = "companion sync unsupported on this platform"

///|
/// Platform driver contract for phone <-> watch companion messaging and state
/// synchronization. Every method provides an honest unsupported default so OS
/// drivers can selectively override supported operations.
pub(open) trait CompanionDriver {
  fn status(Self) -> CompanionStatus = _
  fn send_message(Self, String, Bool) -> Result[String, String] = _
  fn reply_to_message(Self, String, String) -> Result[Unit, String] = _
  fn queue_user_info(Self, String) -> Result[Unit, String] = _
  fn drain_user_info(Self) -> Array[String] = _
  fn set_application_context(Self, String) -> Result[Unit, String] = _
  fn get_application_context(Self) -> String = _
  fn transfer_file(Self, String, String) -> Result[Unit, String] = _
  fn drain_messages(Self) -> Array[CompanionMessage] = _
  fn drain_files(Self) -> Array[CompanionTransferredFile] = _
  fn on_message(Self, (CompanionMessage) -> Unit) -> Int32 = _
  fn off_message(Self, Int32) -> Unit = _
  fn on_reply(Self, (String, String) -> Unit) -> Int32 = _
  fn off_reply(Self, Int32) -> Unit = _
  fn on_application_context(Self, (String) -> Unit) -> Int32 = _
  fn off_application_context(Self, Int32) -> Unit = _
  fn on_file_received(Self, (CompanionTransferredFile) -> Unit) -> Int32 = _
  fn off_file_received(Self, Int32) -> Unit = _
  fn on_reachability_change(Self, (CompanionStatus) -> Unit) -> Int32 = _
  fn off_reachability_change(Self, Int32) -> Unit = _
}

///|
impl CompanionDriver with fn status(_self) {
  CompanionStatus::unsupported()
}

///|
impl CompanionDriver with fn send_message(_self, _text, _wants_reply) {
  Err(unsupported_companion_err)
}

///|
impl CompanionDriver with fn reply_to_message(_self, _message_id, _reply_text) {
  Err(unsupported_companion_err)
}

///|
impl CompanionDriver with fn queue_user_info(_self, _user_info_json) {
  Err(unsupported_companion_err)
}

///|
impl CompanionDriver with fn drain_user_info(_self) {
  []
}

///|
impl CompanionDriver with fn set_application_context(_self, _context_json) {
  Err(unsupported_companion_err)
}

///|
impl CompanionDriver with fn get_application_context(_self) {
  ""
}

///|
impl CompanionDriver with fn transfer_file(_self, _path, _metadata_json) {
  Err(unsupported_companion_err)
}

///|
impl CompanionDriver with fn drain_messages(_self) {
  []
}

///|
impl CompanionDriver with fn drain_files(_self) {
  []
}

///|
impl CompanionDriver with fn on_message(_self, _cb) {
  -1
}

///|
impl CompanionDriver with fn off_message(_self, _id) {
  ()
}

///|
impl CompanionDriver with fn on_reply(_self, _cb) {
  -1
}

///|
impl CompanionDriver with fn off_reply(_self, _id) {
  ()
}

///|
impl CompanionDriver with fn on_application_context(_self, _cb) {
  -1
}

///|
impl CompanionDriver with fn off_application_context(_self, _id) {
  ()
}

///|
impl CompanionDriver with fn on_file_received(_self, _cb) {
  -1
}

///|
impl CompanionDriver with fn off_file_received(_self, _id) {
  ()
}

///|
impl CompanionDriver with fn on_reachability_change(_self, _cb) {
  -1
}

///|
impl CompanionDriver with fn off_reachability_change(_self, _id) {
  ()
}

// ============================================================================
// UnsupportedCompanionDriver
// ============================================================================

///|
/// Explicit unsupported `CompanionDriver` for platforms without a paired watch
/// or companion link (desktop, TV, web). Inherits all honest trait defaults.
pub struct UnsupportedCompanionDriver {}

///|
/// Creates an `UnsupportedCompanionDriver`.
pub fn UnsupportedCompanionDriver::new() -> UnsupportedCompanionDriver {
  UnsupportedCompanionDriver::{ }
}

///|
pub impl CompanionDriver for UnsupportedCompanionDriver

// ============================================================================
// MemoryCompanionDriver (standalone & bidirectionally paired phone <-> watch)
// ============================================================================

///|
/// Deterministic in-memory `CompanionDriver` for tests and headless simulation.
/// Use `MemoryCompanionDriver::new_paired()` to create a bidirectionally linked
/// `(phone, watch)` pair where messages, replies, userInfo FIFO queues,
/// applicationContext updates, and file transfers flow realistically.
pub struct MemoryCompanionDriver {
  priv mut current_status : CompanionStatus
  priv mut peer : MemoryCompanionDriver?
  priv mut next_msg_seq : Int32
  priv mut clock_ms : Int64
  priv sent_messages_log : Array[CompanionMessage]
  priv inbox_messages : Array[CompanionMessage]
  priv replyable_messages : Map[String, Bool]
  priv sent_replies_log : Array[(String, String)]
  priv received_replies_log : Array[(String, String)]
  priv sent_user_info_log : Array[String]
  priv inbox_user_info : Array[String]
  priv mut sent_context : String
  priv mut received_context : String
  priv sent_files_log : Array[CompanionTransferredFile]
  priv inbox_files : Array[CompanionTransferredFile]
  priv mut next_listener_id : Int32
  priv message_listeners : Array[(Int32, (CompanionMessage) -> Unit)]
  priv reply_listeners : Array[(Int32, (String, String) -> Unit)]
  priv context_listeners : Array[(Int32, (String) -> Unit)]
  priv file_listeners : Array[(Int32, (CompanionTransferredFile) -> Unit)]
  priv reachability_listeners : Array[(Int32, (CompanionStatus) -> Unit)]
}

///|
/// Creates a standalone `MemoryCompanionDriver` (defaults to supported, paired,
/// installed, and reachable).
pub fn MemoryCompanionDriver::new(
  supported~ : Bool = true,
  paired~ : Bool = true,
  companion_app_installed~ : Bool = true,
  reachable~ : Bool = true,
  initial_clock_ms~ : Int64 = 1700000000000L,
) -> MemoryCompanionDriver {
  {
    current_status: CompanionStatus::new(
      supported~,
      paired~,
      companion_app_installed~,
      reachable~,
    ),
    peer: None,
    next_msg_seq: 1,
    clock_ms: initial_clock_ms,
    sent_messages_log: [],
    inbox_messages: [],
    replyable_messages: Map([]),
    sent_replies_log: [],
    received_replies_log: [],
    sent_user_info_log: [],
    inbox_user_info: [],
    sent_context: "",
    received_context: "",
    sent_files_log: [],
    inbox_files: [],
    next_listener_id: 1,
    message_listeners: [],
    reply_listeners: [],
    context_listeners: [],
    file_listeners: [],
    reachability_listeners: [],
  }
}

///|
/// Creates a bidirectionally linked `(phone, watch)` pair of
/// `MemoryCompanionDriver` instances. Operations invoked on one side deliver
/// directly to the peer's queues, context, and listeners.
pub fn MemoryCompanionDriver::new_paired() -> (
  MemoryCompanionDriver,
  MemoryCompanionDriver,
) {
  let phone = MemoryCompanionDriver::new()
  let watch = MemoryCompanionDriver::new()
  phone.peer = Some(watch)
  watch.peer = Some(phone)
  (phone, watch)
}

///|
fn MemoryCompanionDriver::next_timestamp(self : MemoryCompanionDriver) -> Int64 {
  self.clock_ms += 1L
  self.clock_ms
}

///|
fn MemoryCompanionDriver::check_background_ready(
  self : MemoryCompanionDriver,
) -> Result[Unit, String] {
  if !self.current_status.supported {
    return Err(unsupported_companion_err)
  }
  if !self.current_status.paired {
    return Err("companion device is not paired")
  }
  if !self.current_status.companion_app_installed {
    return Err("companion app is not installed")
  }
  Ok(())
}

///|
fn MemoryCompanionDriver::check_live_ready(
  self : MemoryCompanionDriver,
) -> Result[Unit, String] {
  match self.check_background_ready() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if !self.current_status.reachable {
    return Err("companion device is not reachable")
  }
  Ok(())
}

///|
fn MemoryCompanionDriver::deliver_message(
  self : MemoryCompanionDriver,
  msg : CompanionMessage,
) -> Unit {
  self.inbox_messages.push(msg)
  if msg.wants_reply {
    self.replyable_messages.set(msg.id, true)
  }
  let snapshot = self.message_listeners.copy()
  for entry in snapshot {
    (entry.1)(msg)
  }
}

///|
fn MemoryCompanionDriver::deliver_reply(
  self : MemoryCompanionDriver,
  message_id : String,
  reply_text : String,
) -> Unit {
  self.received_replies_log.push((message_id, reply_text))
  let snapshot = self.reply_listeners.copy()
  for entry in snapshot {
    (entry.1)(message_id, reply_text)
  }
}

///|
fn MemoryCompanionDriver::deliver_context(
  self : MemoryCompanionDriver,
  context_json : String,
) -> Unit {
  self.received_context = context_json
  let snapshot = self.context_listeners.copy()
  for entry in snapshot {
    (entry.1)(context_json)
  }
}

///|
fn MemoryCompanionDriver::deliver_file(
  self : MemoryCompanionDriver,
  file : CompanionTransferredFile,
) -> Unit {
  self.inbox_files.push(file)
  let snapshot = self.file_listeners.copy()
  for entry in snapshot {
    (entry.1)(file)
  }
}

///|
/// Updates the simulated `CompanionStatus` and notifies reachability listeners.
pub fn MemoryCompanionDriver::set_status(
  self : MemoryCompanionDriver,
  status : CompanionStatus,
) -> Unit {
  self.current_status = status
  let snapshot = self.reachability_listeners.copy()
  for entry in snapshot {
    (entry.1)(status)
  }
}

///|
/// Sets the deterministic logical clock (milliseconds) used for new messages
/// and file transfers.
pub fn MemoryCompanionDriver::set_clock_ms(
  self : MemoryCompanionDriver,
  timestamp_ms : Int64,
) -> Unit {
  self.clock_ms = timestamp_ms
}

///|
/// Injects an incoming message directly into this driver's inbox and listeners
/// (useful for standalone tests).
pub fn MemoryCompanionDriver::inject_message(
  self : MemoryCompanionDriver,
  msg : CompanionMessage,
) -> Unit {
  self.deliver_message(msg)
}

///|
/// Injects an incoming transferred file directly into this driver's inbox and
/// listeners (useful for standalone tests).
pub fn MemoryCompanionDriver::inject_file(
  self : MemoryCompanionDriver,
  file : CompanionTransferredFile,
) -> Unit {
  self.deliver_file(file)
}

///|
/// Returns a copy of all messages sent from this driver.
pub fn MemoryCompanionDriver::sent_messages(
  self : MemoryCompanionDriver,
) -> Array[CompanionMessage] {
  self.sent_messages_log.copy()
}

///|
/// Returns a copy of all `(message_id, reply_text)` replies sent from this driver.
pub fn MemoryCompanionDriver::sent_replies(
  self : MemoryCompanionDriver,
) -> Array[(String, String)] {
  self.sent_replies_log.copy()
}

///|
/// Returns a copy of all `(message_id, reply_text)` replies received by this driver.
pub fn MemoryCompanionDriver::received_replies(
  self : MemoryCompanionDriver,
) -> Array[(String, String)] {
  self.received_replies_log.copy()
}

///|
/// Returns a copy of all `userInfo` JSON payloads queued by this driver.
pub fn MemoryCompanionDriver::sent_user_info(
  self : MemoryCompanionDriver,
) -> Array[String] {
  self.sent_user_info_log.copy()
}

///|
/// Returns the last application context JSON sent from this driver.
pub fn MemoryCompanionDriver::sent_application_context(
  self : MemoryCompanionDriver,
) -> String {
  self.sent_context
}

///|
/// Returns a copy of all files transferred from this driver.
pub fn MemoryCompanionDriver::sent_files(
  self : MemoryCompanionDriver,
) -> Array[CompanionTransferredFile] {
  self.sent_files_log.copy()
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn status(self) {
  self.current_status
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn send_message(
  self,
  text,
  wants_reply,
) {
  match self.check_live_ready() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let id = "msg-\{self.next_msg_seq}"
  self.next_msg_seq += 1
  let msg = CompanionMessage::new(
    id,
    text,
    wants_reply~,
    timestamp_ms=self.next_timestamp(),
  )
  self.sent_messages_log.push(msg)
  match self.peer {
    Some(p) => p.deliver_message(msg)
    None => ()
  }
  Ok(id)
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn reply_to_message(
  self,
  message_id,
  reply_text,
) {
  match self.check_live_ready() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let trimmed_id = message_id.trim().to_owned()
  if trimmed_id == "" {
    return Err("message_id must not be empty")
  }
  match self.peer {
    Some(p) => {
      if !self.replyable_messages.contains(trimmed_id) {
        return Err("no pending replyable message with id: \{trimmed_id}")
      }
      self.replyable_messages.remove(trimmed_id)
      self.sent_replies_log.push((trimmed_id, reply_text))
      p.deliver_reply(trimmed_id, reply_text)
      Ok(())
    }
    None => {
      self.replyable_messages.remove(trimmed_id)
      self.sent_replies_log.push((trimmed_id, reply_text))
      Ok(())
    }
  }
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn queue_user_info(
  self,
  user_info_json,
) {
  match self.check_background_ready() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.sent_user_info_log.push(user_info_json)
  match self.peer {
    Some(p) => p.inbox_user_info.push(user_info_json)
    None => self.inbox_user_info.push(user_info_json)
  }
  Ok(())
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn drain_user_info(self) {
  let out = self.inbox_user_info.copy()
  self.inbox_user_info.clear()
  out
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn set_application_context(
  self,
  context_json,
) {
  match self.check_background_ready() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.sent_context = context_json
  match self.peer {
    Some(p) => p.deliver_context(context_json)
    None => self.deliver_context(context_json)
  }
  Ok(())
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn get_application_context(
  self,
) {
  self.received_context
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn transfer_file(
  self,
  path,
  metadata_json,
) {
  match self.check_background_ready() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let trimmed = path.trim().to_owned()
  if trimmed == "" {
    return Err("file path must not be empty")
  }
  let file = CompanionTransferredFile::new(
    trimmed,
    metadata_json~,
    timestamp_ms=self.next_timestamp(),
  )
  self.sent_files_log.push(file)
  match self.peer {
    Some(p) => p.deliver_file(file)
    None => self.deliver_file(file)
  }
  Ok(())
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn drain_messages(self) {
  let out = self.inbox_messages.copy()
  self.inbox_messages.clear()
  out
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn drain_files(self) {
  let out = self.inbox_files.copy()
  self.inbox_files.clear()
  out
}

///|
fn[T] remove_listener(list : Array[(Int32, T)], id : Int32) -> Unit {
  let kept : Array[(Int32, T)] = []
  let mut removed = false
  for entry in list {
    if entry.0 == id {
      removed = true
    } else {
      kept.push(entry)
    }
  }
  if removed {
    list.clear()
    for entry in kept {
      list.push(entry)
    }
  }
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn on_message(self, cb) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.message_listeners.push((id, cb))
  id
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn off_message(self, id) {
  remove_listener(self.message_listeners, id)
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn on_reply(self, cb) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.reply_listeners.push((id, cb))
  id
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn off_reply(self, id) {
  remove_listener(self.reply_listeners, id)
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn on_application_context(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.context_listeners.push((id, cb))
  id
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn off_application_context(
  self,
  id,
) {
  remove_listener(self.context_listeners, id)
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn on_file_received(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.file_listeners.push((id, cb))
  id
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn off_file_received(
  self,
  id,
) {
  remove_listener(self.file_listeners, id)
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn on_reachability_change(
  self,
  cb,
) {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.reachability_listeners.push((id, cb))
  id
}

///|
pub impl CompanionDriver for MemoryCompanionDriver with fn off_reachability_change(
  self,
  id,
) {
  remove_listener(self.reachability_listeners, id)
}

// ============================================================================
// CompanionHost facade & JSON RPC dispatcher
// ============================================================================

///|
/// High-level Companion host wrapping any `&CompanionDriver` with input
/// validation and a JSON op dispatcher.
pub struct CompanionHost(&CompanionDriver)

///|
/// Wraps a concrete `CompanionDriver` in a `CompanionHost`.
pub fn[D : CompanionDriver] CompanionHost::new(driver : D) -> CompanionHost {
  CompanionHost(driver)
}

///|
/// Wraps a trait object `&CompanionDriver` in a `CompanionHost`.
pub fn CompanionHost::new_dyn(driver : &CompanionDriver) -> CompanionHost {
  CompanionHost(driver)
}

///|
/// Returns the current companion pairing and reachability status.
pub fn CompanionHost::status(self : CompanionHost) -> CompanionStatus {
  self.0.status()
}

///|
/// Sends a live interactive message to the paired companion device.
/// Returns the assigned message identifier on success.
pub fn CompanionHost::send_message(
  self : CompanionHost,
  text : String,
  wants_reply~ : Bool = false,
) -> Result[String, String] {
  self.0.send_message(text, wants_reply)
}

///|
/// Sends a reply to a previously received message where `wants_reply` was `true`.
pub fn CompanionHost::reply_to_message(
  self : CompanionHost,
  message_id : String,
  reply_text : String,
) -> Result[Unit, String] {
  if message_id.trim().to_owned() == "" {
    return Err("message_id must not be empty")
  }
  self.0.reply_to_message(message_id, reply_text)
}

///|
/// Enqueues a FIFO `userInfo` JSON payload for guaranteed background delivery.
pub fn CompanionHost::queue_user_info(
  self : CompanionHost,
  user_info_json : String,
) -> Result[Unit, String] {
  self.0.queue_user_info(user_info_json)
}

///|
/// Drains all received `userInfo` JSON payloads in FIFO order.
pub fn CompanionHost::drain_user_info(self : CompanionHost) -> Array[String] {
  self.0.drain_user_info()
}

///|
/// Updates the latest-wins application context dictionary JSON synced to the peer.
pub fn CompanionHost::set_application_context(
  self : CompanionHost,
  context_json : String,
) -> Result[Unit, String] {
  self.0.set_application_context(context_json)
}

///|
/// Returns the latest received application context JSON (or `""` if none).
pub fn CompanionHost::get_application_context(self : CompanionHost) -> String {
  self.0.get_application_context()
}

///|
/// Queues a background file transfer with optional metadata JSON.
pub fn CompanionHost::transfer_file(
  self : CompanionHost,
  path : String,
  metadata_json~ : String = "{}",
) -> Result[Unit, String] {
  if path.trim().to_owned() == "" {
    return Err("file path must not be empty")
  }
  self.0.transfer_file(path, metadata_json)
}

///|
/// Drains all queued incoming messages in arrival order.
pub fn CompanionHost::drain_messages(
  self : CompanionHost,
) -> Array[CompanionMessage] {
  self.0.drain_messages()
}

///|
/// Drains all queued incoming transferred files in arrival order.
pub fn CompanionHost::drain_files(
  self : CompanionHost,
) -> Array[CompanionTransferredFile] {
  self.0.drain_files()
}

///|
/// Subscribes to incoming companion messages. Returns a positive listener ID,
/// or `-1` if unsupported.
pub fn CompanionHost::on_message(
  self : CompanionHost,
  cb : (CompanionMessage) -> Unit,
) -> Int32 {
  self.0.on_message(cb)
}

///|
/// Unsubscribes a previously registered message listener.
pub fn CompanionHost::off_message(self : CompanionHost, id : Int32) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_message(id)
}

///|
/// Subscribes to incoming message replies `(message_id, reply_text)`.
pub fn CompanionHost::on_reply(
  self : CompanionHost,
  cb : (String, String) -> Unit,
) -> Int32 {
  self.0.on_reply(cb)
}

///|
/// Unsubscribes a previously registered reply listener.
pub fn CompanionHost::off_reply(self : CompanionHost, id : Int32) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_reply(id)
}

///|
/// Subscribes to incoming application context updates.
pub fn CompanionHost::on_application_context(
  self : CompanionHost,
  cb : (String) -> Unit,
) -> Int32 {
  self.0.on_application_context(cb)
}

///|
/// Unsubscribes a previously registered application context listener.
pub fn CompanionHost::off_application_context(
  self : CompanionHost,
  id : Int32,
) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_application_context(id)
}

///|
/// Subscribes to incoming background file transfers.
pub fn CompanionHost::on_file_received(
  self : CompanionHost,
  cb : (CompanionTransferredFile) -> Unit,
) -> Int32 {
  self.0.on_file_received(cb)
}

///|
/// Unsubscribes a previously registered file transfer listener.
pub fn CompanionHost::off_file_received(
  self : CompanionHost,
  id : Int32,
) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_file_received(id)
}

///|
/// Subscribes to companion pairing/reachability status changes.
pub fn CompanionHost::on_reachability_change(
  self : CompanionHost,
  cb : (CompanionStatus) -> Unit,
) -> Int32 {
  self.0.on_reachability_change(cb)
}

///|
/// Unsubscribes a previously registered reachability listener.
pub fn CompanionHost::off_reachability_change(
  self : CompanionHost,
  id : Int32,
) -> Unit {
  if id <= 0 {
    return
  }
  self.0.off_reachability_change(id)
}

// ============================================================================
// JSON helpers & dispatch_op
// ============================================================================

///|
fn companion_ok_json(fields : Array[(String, Json)]) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(true))
  for pair in fields {
    obj.set(pair.0, pair.1)
  }
  Json::object(obj).stringify()
}

///|
fn companion_err_json(msg : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("ok", Json::boolean(false))
  obj.set("error", Json::string(msg))
  Json::object(obj).stringify()
}

///|
fn parse_companion_payload(
  payload_json : String,
) -> Result[Map[String, Json], String] {
  if payload_json.trim().to_owned() == "" {
    return Ok(Map([]))
  }
  let parsed = @json.parse(payload_json) catch {
    err => return Err("invalid json: \{err}")
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("payload must be a JSON object")
  }
}

///|
fn companion_opt_bool(
  obj : Map[String, Json],
  key : String,
  default : Bool,
) -> Result[Bool, String] {
  match obj.get(key) {
    None | Some(Null) => Ok(default)
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("field '\{key}' must be a boolean")
  }
}

///|
fn companion_json_payload_str(
  obj : Map[String, Json],
  str_key : String,
  obj_key : String,
) -> Result[String, String] {
  match obj.get(str_key) {
    Some(String(s)) => Ok(s)
    Some(_) => Err("field '\{str_key}' must be a string")
    None =>
      match obj.get(obj_key) {
        Some(v) => Ok(v.stringify())
        None => Err("missing string field '\{str_key}'")
      }
  }
}

///|
/// Dispatches a JSON companion RPC operation `(op, payload_json)` and returns
/// a structured JSON response (`{"ok":true,...}` or `{"ok":false,"error":...}`).
///
/// Supported ops: `status`, `send_message`, `reply_to_message`,
/// `queue_user_info`, `set_application_context`, `get_application_context`,
/// `transfer_file`, `drain_messages`, `drain_files`, `drain_user_info`
/// (plus camelCase aliases).
pub fn CompanionHost::dispatch_op(
  self : CompanionHost,
  op : String,
  payload_json : String,
) -> String {
  let obj = match parse_companion_payload(payload_json) {
    Ok(m) => m
    Err(msg) => return companion_err_json(msg)
  }
  match op {
    "status" => companion_ok_json([("status", self.status().to_json())])
    "send_message" | "sendMessage" => {
      let text = match obj.get("text") {
        Some(String(s)) => s
        _ => return companion_err_json("missing string field 'text'")
      }
      let wants_reply = match companion_opt_bool(obj, "wants_reply", false) {
        Ok(b) => b
        Err(msg) => return companion_err_json(msg)
      }
      match self.send_message(text, wants_reply~) {
        Ok(id) => companion_ok_json([("message_id", Json::string(id))])
        Err(msg) => companion_err_json(msg)
      }
    }
    "reply_to_message" | "replyToMessage" => {
      let message_id = match obj.get("message_id") {
        Some(String(s)) => s
        _ => return companion_err_json("missing string field 'message_id'")
      }
      let reply_text = match obj.get("reply") {
        Some(String(s)) => s
        None =>
          match obj.get("text") {
            Some(String(s)) => s
            None =>
              match obj.get("reply_text") {
                Some(String(s)) => s
                _ => return companion_err_json("missing string field 'reply'")
              }
            _ => return companion_err_json("field 'text' must be a string")
          }
        _ => return companion_err_json("field 'reply' must be a string")
      }
      match self.reply_to_message(message_id, reply_text) {
        Ok(_) => companion_ok_json([])
        Err(msg) => companion_err_json(msg)
      }
    }
    "queue_user_info" | "queueUserInfo" => {
      let payload = match obj.get("payload_json") {
        Some(String(s)) => s
        Some(_) =>
          return companion_err_json("field 'payload_json' must be a string")
        None =>
          match companion_json_payload_str(obj, "user_info_json", "user_info") {
            Ok(s) => s
            Err(msg) => return companion_err_json(msg)
          }
      }
      match self.queue_user_info(payload) {
        Ok(_) => companion_ok_json([])
        Err(msg) => companion_err_json(msg)
      }
    }
    "drain_user_info" | "drainUserInfo" => {
      let items = self.drain_user_info().map(fn(s) { Json::string(s) })
      companion_ok_json([("user_info", Json::array(items))])
    }
    "set_application_context" | "setApplicationContext" => {
      let ctx = match
        companion_json_payload_str(obj, "context_json", "context") {
        Ok(s) => s
        Err(msg) => return companion_err_json(msg)
      }
      match self.set_application_context(ctx) {
        Ok(_) => companion_ok_json([])
        Err(msg) => companion_err_json(msg)
      }
    }
    "get_application_context" | "getApplicationContext" =>
      companion_ok_json([
        ("context_json", Json::string(self.get_application_context())),
      ])
    "transfer_file" | "transferFile" => {
      let path = match obj.get("path") {
        Some(String(s)) => s
        _ => return companion_err_json("missing string field 'path'")
      }
      let metadata_json = match obj.get("metadata_json") {
        None | Some(Null) =>
          match obj.get("metadata") {
            Some(v) => v.stringify()
            None => "{}"
          }
        Some(String(s)) => s
        _ => return companion_err_json("field 'metadata_json' must be a string")
      }
      match self.transfer_file(path, metadata_json~) {
        Ok(_) => companion_ok_json([])
        Err(msg) => companion_err_json(msg)
      }
    }
    "drain_messages" | "drainMessages" => {
      let msgs = self.drain_messages().map(fn(m) { m.to_json() })
      companion_ok_json([("messages", Json::array(msgs))])
    }
    "drain_files" | "drainFiles" => {
      let files = self.drain_files().map(fn(f) { f.to_json() })
      companion_ok_json([("files", Json::array(files))])
    }
    other => companion_err_json("unknown companion op: \{other}")
  }
}
