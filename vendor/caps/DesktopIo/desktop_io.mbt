///|
/// Declarative desktop file dialogs, OS notifications, and window drag-and-drop
/// models + testable host/driver abstractions (`supported_targets = "native+js"`, 0 FFI).

///|
#derive(Eq, Debug)
pub(all) suberror DesktopIoError {
  InvalidSpec(String)
  InvalidJson(String)
  NotFound(String)
  DriverError(String)
}

///|
pub impl Show for DesktopIoError with fn output(self, logger) {
  let msg = match self {
    InvalidSpec(s) => "InvalidSpec(\{s})"
    InvalidJson(s) => "InvalidJson(\{s})"
    NotFound(s) => "NotFound(\{s})"
    DriverError(s) => "DriverError(\{s})"
  }
  logger.write_string(msg)
}

// ============================================================================
// Dialogs (`OpenFileDialogSpec`, `SaveFileDialogSpec`, `MessageBoxSpec`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct FileFilter {
  name : String
  extensions : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct OpenFileDialogSpec {
  title : String
  default_path : String?
  button_label : String?
  filters : Array[FileFilter]
  multi_select : Bool
  can_choose_directories : Bool
  can_choose_files : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SaveFileDialogSpec {
  title : String
  default_path : String?
  default_name : String?
  button_label : String?
  filters : Array[FileFilter]
}

///|
#derive(Eq, Debug)
pub(all) enum MessageBoxKind {
  Info
  Warning
  Error
  Question
}

///|
#derive(Eq, Debug)
pub(all) struct MessageBoxSpec {
  kind : MessageBoxKind
  title : String
  message : String
  detail : String?
  buttons : Array[String]
  default_id : Int32
  cancel_id : Int32
}

///|
#derive(Eq, Debug)
pub(all) enum DialogSpec {
  OpenFile(OpenFileDialogSpec)
  SaveFile(SaveFileDialogSpec)
  MessageBox(MessageBoxSpec)
}

///|
#derive(Eq, Debug)
pub(all) enum DialogResult {
  Paths(Array[String])
  SavedPath(String?)
  ButtonIndex(Int32)
  Cancelled
}

///|
pub fn validate_dialog_spec(spec : DialogSpec) -> Unit raise DesktopIoError {
  match spec {
    OpenFile(s) => {
      if !s.can_choose_files && !s.can_choose_directories {
        raise DesktopIoError::InvalidSpec(
          "OpenFileDialogSpec must allow choosing files or directories",
        )
      }
      for f in s.filters {
        if f.name == "" || f.extensions.length() == 0 {
          raise DesktopIoError::InvalidSpec(
            "FileFilter requires non-empty name and extensions",
          )
        }
      }
    }
    SaveFile(s) =>
      for f in s.filters {
        if f.name == "" || f.extensions.length() == 0 {
          raise DesktopIoError::InvalidSpec(
            "FileFilter requires non-empty name and extensions",
          )
        }
      }
    MessageBox(m) => {
      if m.message == "" {
        raise DesktopIoError::InvalidSpec(
          "MessageBoxSpec message must not be empty",
        )
      }
      if m.buttons.length() == 0 {
        raise DesktopIoError::InvalidSpec(
          "MessageBoxSpec requires at least one button",
        )
      }
    }
  }
}

///|
/// Pluggable host dialog presentation backend (`NSOpenPanel` / `GetOpenFileNameW` /
/// `GtkFileDialog` / memory mock / noop).
pub(open) trait DialogDriver {
  fn show_dialog(Self, DialogSpec) -> DialogResult raise DesktopIoError
  fn show_dialog_async(
    Self,
    DialogSpec,
    (Result[DialogResult, DesktopIoError]) -> Unit,
  ) -> Unit = _
}

///|
impl DialogDriver with fn show_dialog_async(self, spec, on_complete) {
  let res : Result[DialogResult, DesktopIoError] = Ok(self.show_dialog(spec)) catch {
    e => Err(e)
  }
  on_complete(res)
}

///|
/// Streaming handle to a user-selected native file (`showOpenPanel` / `showSavePanel`
/// / drag-drop), decoupling byte I/O from raw filesystem paths (sandbox-safe).
pub(all) struct PickedFile {
  name : String
  path : String?
  size : () -> Int64
  mime : String?
  is_dir : Bool
  read_bytes : (Int64, Int32) -> Result[Bytes, DesktopIoError]
  write_bytes : (Int64, Bytes) -> Result[Int32, DesktopIoError]
}

///|
/// Construct an in-memory `PickedFile` backed by an expandable byte buffer.
pub fn PickedFile::from_bytes(
  name~ : String,
  path? : String,
  mime? : String,
  is_dir~ : Bool = false,
  data : Bytes,
) -> PickedFile {
  let max_bytes = 16 * 1024 * 1024
  let buf : Array[Byte] = Array::make(data.length(), b'\x00')
  for i = 0; i < data.length(); i = i + 1 {
    buf[i] = data[i]
  }
  {
    name,
    path,
    size: fn() { buf.length().to_int64() },
    mime,
    is_dir,
    read_bytes: fn(offset, max) {
      if offset < 0L || max < 0 {
        return Err(
          DesktopIoError::InvalidSpec(
            "PickedFile::read_bytes: offset and max must be non-negative",
          ),
        )
      }
      let len = buf.length().to_int64()
      if offset >= len || max == 0 {
        return Ok(b"")
      }
      let start = offset.to_int()
      let avail = buf.length() - start
      let take = if max < avail { max } else { avail }
      Ok(Bytes::from_array(buf[start:start + take]))
    },
    write_bytes: fn(offset, chunk) {
      if offset < 0L || offset > max_bytes.to_int64() {
        return Err(
          DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: invalid write offset",
          ),
        )
      }
      let start = offset.to_int()
      if chunk.length() > max_bytes - start {
        return Err(
          DesktopIoError::InvalidSpec(
            "PickedFile::write_bytes: write exceeds 16 MiB limit",
          ),
        )
      }
      if offset == 0L {
        buf.clear()
      }
      let needed = start + chunk.length()
      while buf.length() < needed {
        buf.push(b'\x00')
      }
      for i = 0; i < chunk.length(); i = i + 1 {
        buf[start + i] = chunk[i]
      }
      Ok(chunk.length())
    },
  }
}

///|
/// Headless / unsupported no-op dialog driver returning `Cancelled`.
pub struct NoopDialogDriver(Unit)

///|
pub fn NoopDialogDriver::new() -> NoopDialogDriver {
  NoopDialogDriver(())
}

///|
pub extend NoopDialogDriver with DialogDriver::{show_dialog}

///|
pub impl DialogDriver for NoopDialogDriver with fn show_dialog(_self, _spec) {
  DialogResult::Cancelled
}

///|
/// Deterministic queued dialog driver for unit tests and headless runs.
pub struct MemoryDialogDriver {
  priv responses : Array[DialogResult]
  priv mut cursor : Int32
  priv history : Array[DialogSpec]
}

///|
pub fn MemoryDialogDriver::new() -> MemoryDialogDriver {
  { responses: [], cursor: 0, history: [], }
}

///|
pub fn MemoryDialogDriver::push_response(
  self : MemoryDialogDriver,
  resp : DialogResult,
) -> Unit {
  self.responses.push(resp)
}

///|
pub fn MemoryDialogDriver::recorded(
  self : MemoryDialogDriver,
) -> Array[DialogSpec] {
  self.history.copy()
}

///|
pub fn MemoryDialogDriver::reset(self : MemoryDialogDriver) -> Unit {
  self.responses.clear()
  self.cursor = 0
  self.history.clear()
}

///|
pub extend MemoryDialogDriver with DialogDriver::{show_dialog}

///|
pub impl DialogDriver for MemoryDialogDriver with fn show_dialog(self, spec) {
  self.history.push(spec)
  if self.cursor < self.responses.length() {
    let r = self.responses[self.cursor]
    self.cursor += 1
    r
  } else {
    DialogResult::Cancelled
  }
}

///|
/// Validating host wrapper around a `DialogDriver`.
pub struct DialogHost {
  priv driver : &DialogDriver
  priv mut calls : Int32
}

///|
pub fn[D : DialogDriver] DialogHost::new(driver : D) -> DialogHost {
  { driver, calls: 0, }
}

///|
pub fn DialogHost::new_dyn(driver : &DialogDriver) -> DialogHost {
  { driver, calls: 0, }
}

///|
pub fn DialogHost::call_count(self : DialogHost) -> Int32 {
  self.calls
}

///|
pub fn DialogHost::show(
  self : DialogHost,
  spec : DialogSpec,
) -> DialogResult raise DesktopIoError {
  validate_dialog_spec(spec)
  self.calls += 1
  self.driver.show_dialog(spec)
}

///|
/// Present `spec` asynchronously without blocking the UI thread. Invalid specs
/// fail validation immediately through `on_complete(Err(...))`.
pub fn DialogHost::show_async(
  self : DialogHost,
  spec : DialogSpec,
  on_complete : (Result[DialogResult, DesktopIoError]) -> Unit,
) -> Unit {
  validate_dialog_spec(spec) catch {
    e => {
      on_complete(Err(e))
      return
    }
  }
  self.calls += 1
  self.driver.show_dialog_async(spec, on_complete)
}

///|
pub fn DialogHost::open_file(
  self : DialogHost,
  spec : OpenFileDialogSpec,
) -> Array[String]? raise DesktopIoError {
  match self.show(DialogSpec::OpenFile(spec)) {
    DialogResult::Paths(ps) => Some(ps)
    DialogResult::Cancelled => None
    _ =>
      raise DesktopIoError::DriverError(
        "Unexpected DialogResult for OpenFileDialog",
      )
  }
}

///|
pub fn DialogHost::save_file(
  self : DialogHost,
  spec : SaveFileDialogSpec,
) -> String? raise DesktopIoError {
  match self.show(DialogSpec::SaveFile(spec)) {
    DialogResult::SavedPath(p) => p
    DialogResult::Cancelled => None
    _ =>
      raise DesktopIoError::DriverError(
        "Unexpected DialogResult for SaveFileDialog",
      )
  }
}

///|
pub fn DialogHost::message_box(
  self : DialogHost,
  spec : MessageBoxSpec,
) -> Int32? raise DesktopIoError {
  match self.show(DialogSpec::MessageBox(spec)) {
    DialogResult::ButtonIndex(idx) => Some(idx)
    DialogResult::Cancelled => None
    _ =>
      raise DesktopIoError::DriverError(
        "Unexpected DialogResult for MessageBox",
      )
  }
}

// ============================================================================
// Notifications
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct NotificationAction {
  id : String
  label : String
}

///|
#derive(Eq, Debug)
pub(all) struct NotificationSpec {
  id : String
  title : String
  body : String
  subtitle : String?
  silent : Bool
  actions : Array[NotificationAction]
}

///|
#derive(Eq, Debug)
pub(all) enum NotificationEvent {
  Clicked(id~ : String)
  Action(id~ : String, action_id~ : String)
  Closed(id~ : String, reason~ : String)
}

///|
pub fn validate_notification_spec(
  spec : NotificationSpec,
) -> Unit raise DesktopIoError {
  if spec.id == "" {
    raise DesktopIoError::InvalidSpec("NotificationSpec.id must not be empty")
  }
  if spec.title == "" {
    raise DesktopIoError::InvalidSpec(
      "NotificationSpec.title must not be empty",
    )
  }
  let seen : Map[String, Bool] = Map([])
  for act in spec.actions {
    if act.id == "" || act.label == "" {
      raise DesktopIoError::InvalidSpec(
        "NotificationAction requires non-empty id and label",
      )
    }
    if seen.contains(act.id) {
      raise DesktopIoError::InvalidSpec(
        "Duplicate NotificationAction id '\{act.id}'",
      )
    }
    seen.set(act.id, true)
  }
}

///|
pub(open) trait NotificationDriver {
  fn show(Self, NotificationSpec) -> Unit raise DesktopIoError
  fn close(Self, String) -> Unit
  fn close_all(Self) -> Unit
}

///|
/// Headless / unsupported no-op notification driver.
pub struct NoopNotificationDriver(Unit)

///|
pub fn NoopNotificationDriver::new() -> NoopNotificationDriver {
  NoopNotificationDriver(())
}

///|
pub extend NoopNotificationDriver with NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl NotificationDriver for NoopNotificationDriver with fn show(
  _self,
  _spec,
) {
  ()
}

///|
pub impl NotificationDriver for NoopNotificationDriver with fn close(_self, _id) {
  ()
}

///|
pub impl NotificationDriver for NoopNotificationDriver with fn close_all(_self) {
  ()
}

///|
pub struct MemoryNotificationDriver {
  priv active : Map[String, NotificationSpec]
  priv shown : Array[NotificationSpec]
}

///|
pub fn MemoryNotificationDriver::new() -> MemoryNotificationDriver {
  { active: Map([]), shown: [], }
}

///|
pub fn MemoryNotificationDriver::active_specs(
  self : MemoryNotificationDriver,
) -> Array[NotificationSpec] {
  let out : Array[NotificationSpec] = []
  for _, spec in self.active {
    out.push(spec)
  }
  out
}

///|
pub fn MemoryNotificationDriver::shown_history(
  self : MemoryNotificationDriver,
) -> Array[NotificationSpec] {
  self.shown.copy()
}

///|
pub fn MemoryNotificationDriver::reset(self : MemoryNotificationDriver) -> Unit {
  self.active.clear()
  self.shown.clear()
}

///|
pub extend MemoryNotificationDriver with NotificationDriver::{
  show,
  close,
  close_all,
}

///|
pub impl NotificationDriver for MemoryNotificationDriver with fn show(
  self,
  spec,
) {
  self.active.set(spec.id, spec)
  self.shown.push(spec)
}

///|
pub impl NotificationDriver for MemoryNotificationDriver with fn close(self, id) {
  self.active.remove(id)
}

///|
pub impl NotificationDriver for MemoryNotificationDriver with fn close_all(self) {
  self.active.clear()
}

///|
/// Host controller tracking active notifications, event queue, and HMR cleanup.
pub struct NotificationHost {
  priv driver : &NotificationDriver
  priv prefix : String
  priv active_map : Map[String, NotificationSpec]
  priv events : Array[NotificationEvent]
}

///|
pub fn[D : NotificationDriver] NotificationHost::new(
  driver : D,
  prefix~ : String = "",
) -> NotificationHost {
  { driver, prefix, active_map: Map([]), events: [], }
}

///|
pub fn NotificationHost::new_dyn(
  driver : &NotificationDriver,
  prefix~ : String = "",
) -> NotificationHost {
  { driver, prefix, active_map: Map([]), events: [], }
}

///|
pub fn NotificationHost::show(
  self : NotificationHost,
  spec : NotificationSpec,
) -> Unit raise DesktopIoError {
  validate_notification_spec(spec)
  self.driver.show({ ..spec, id: self.prefix + spec.id, })
  self.active_map.set(spec.id, spec)
}

///|
pub fn NotificationHost::close(self : NotificationHost, id : String) -> Unit {
  self.driver.close(self.prefix + id)
  self.active_map.remove(id)
}

///|
pub fn NotificationHost::close_all(self : NotificationHost) -> Unit {
  if self.prefix.is_empty() {
    self.driver.close_all()
  } else {
    for id in self.active_map.keys().collect() {
      self.driver.close(self.prefix + id)
    }
  }
  self.active_map.clear()
  self.events.clear()
}

///|
pub fn NotificationHost::push_event(
  self : NotificationHost,
  ev : NotificationEvent,
) -> Unit {
  match ev {
    NotificationEvent::Closed(id~, ..) => {
      let local_id = if !self.prefix.is_empty() && id.has_prefix(self.prefix) {
        id.unsafe_substring(start=self.prefix.length(), end=id.length())
      } else {
        id
      }
      self.driver.close(self.prefix + local_id)
      self.active_map.remove(local_id)
    }
    _ => ()
  }
  self.events.push(ev)
}

///|
pub fn NotificationHost::drain_events(
  self : NotificationHost,
) -> Array[NotificationEvent] {
  let out = self.events.copy()
  self.events.clear()
  out
}

///|
pub fn NotificationHost::active_ids(self : NotificationHost) -> Array[String] {
  let out : Array[String] = []
  for id, _ in self.active_map {
    out.push(id)
  }
  out
}

///|
pub fn NotificationHost::active_count(self : NotificationHost) -> Int32 {
  self.active_map.length()
}

// ============================================================================
// Drag-and-Drop (`FileDropEvent`, `DndHost`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum FileDropEventKind {
  Enter
  Over
  Drop
  Leave
}

///|
#derive(Eq, Debug)
pub(all) struct FileDropEvent {
  kind : FileDropEventKind
  x : Double
  y : Double
  paths : Array[String]
  mime_types : Array[String]
}

///|
priv struct DropListener {
  id : Int32
  cb : (FileDropEvent) -> Unit
}

///|
/// Manages OS file-drop callbacks and queued events across HMR reloads.
pub struct DndHost {
  priv listeners : Array[DropListener]
  priv event_listeners : Array[DropListener]
  priv queue : Array[FileDropEvent]
  priv mut next_listener_id : Int32
}

///|
fn remove_drop_listener(arr : Array[DropListener], listener_id : Int32) -> Bool {
  let mut idx = -1
  for i in 0..<arr.length() {
    if arr[i].id == listener_id {
      idx = i
      break
    }
  }
  if idx >= 0 {
    ignore(arr.remove(idx))
    true
  } else {
    false
  }
}

///|
pub fn DndHost::new() -> DndHost {
  { listeners: [], event_listeners: [], queue: [], next_listener_id: 1, }
}

///|
pub fn DndHost::on_drop(self : DndHost, cb : (FileDropEvent) -> Unit) -> Int32 {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.listeners.push({ id, cb, })
  id
}

///|
pub fn DndHost::off_drop(self : DndHost, listener_id : Int32) -> Bool {
  remove_drop_listener(self.listeners, listener_id)
}

///|
/// Subscribe to every `FileDropEvent` (`Enter`, `Over`, `Drop`, `Leave`).
pub fn DndHost::on_event(self : DndHost, cb : (FileDropEvent) -> Unit) -> Int32 {
  let id = self.next_listener_id
  self.next_listener_id += 1
  self.event_listeners.push({ id, cb, })
  id
}

///|
pub fn DndHost::off_event(self : DndHost, listener_id : Int32) -> Bool {
  remove_drop_listener(self.event_listeners, listener_id)
}

///|
pub fn DndHost::push_event(self : DndHost, ev : FileDropEvent) -> Unit {
  self.queue.push(ev)
  for l in self.event_listeners.copy() {
    (l.cb)(ev)
  }
  if ev.kind == FileDropEventKind::Drop {
    for l in self.listeners.copy() {
      (l.cb)(ev)
    }
  }
}

///|
pub fn DndHost::drain_events(self : DndHost) -> Array[FileDropEvent] {
  let out = self.queue.copy()
  self.queue.clear()
  out
}

///|
pub fn DndHost::pending_len(self : DndHost) -> Int32 {
  self.queue.length()
}

///|
pub fn DndHost::listener_count(self : DndHost) -> Int32 {
  self.listeners.length() + self.event_listeners.length()
}

///|
pub fn DndHost::reset_for_reload(self : DndHost) -> Unit {
  self.listeners.clear()
  self.event_listeners.clear()
  self.queue.clear()
}

// ============================================================================
// Public JSON Codecs & JS ESM Dispatch Session
// ============================================================================

///|
fn dio_parse_obj(s : String) -> Map[String, Json] raise DesktopIoError {
  let j = @json.parse(s) catch {
    err => raise DesktopIoError::InvalidJson("Invalid JSON: \{err}")
  }
  match j {
    Object(m) => m
    _ => raise DesktopIoError::InvalidJson("Expected JSON object")
  }
}

///|
fn dio_req_str(
  m : Map[String, Json],
  key : String,
) -> String raise DesktopIoError {
  match m.get(key) {
    Some(String(s)) => s
    _ => raise DesktopIoError::InvalidJson("Missing string field '\{key}'")
  }
}

///|
fn dio_opt_str(
  m : Map[String, Json],
  key : String,
) -> String? raise DesktopIoError {
  match m.get(key) {
    None | Some(Null) => None
    Some(String(s)) => Some(s)
    _ => raise DesktopIoError::InvalidJson("Expected string for '\{key}'")
  }
}

///|
fn dio_opt_str_default(
  m : Map[String, Json],
  key : String,
  default : String,
) -> String raise DesktopIoError {
  match dio_opt_str(m, key) {
    Some(s) => s
    None => default
  }
}

///|
fn dio_opt_bool(
  m : Map[String, Json],
  key : String,
  default : Bool,
) -> Bool raise DesktopIoError {
  match m.get(key) {
    None | Some(Null) => default
    Some(True) => true
    Some(False) => false
    _ => raise DesktopIoError::InvalidJson("Expected boolean for '\{key}'")
  }
}

///|
fn dio_opt_int(
  m : Map[String, Json],
  key : String,
  default : Int32,
) -> Int32 raise DesktopIoError {
  match m.get(key) {
    None | Some(Null) => default
    Some(Number(n, ..)) => n.to_int()
    _ => raise DesktopIoError::InvalidJson("Expected number for '\{key}'")
  }
}

///|
fn dio_opt_num(
  m : Map[String, Json],
  key : String,
  default : Double,
) -> Double raise DesktopIoError {
  match m.get(key) {
    None | Some(Null) => default
    Some(Number(n, ..)) => n
    _ => raise DesktopIoError::InvalidJson("Expected number for '\{key}'")
  }
}

///|
fn dio_str_array(
  m : Map[String, Json],
  key : String,
) -> Array[String] raise DesktopIoError {
  match m.get(key) {
    None | Some(Null) => []
    Some(Array(xs)) => {
      let out : Array[String] = []
      for x in xs {
        match x {
          String(s) => out.push(s)
          _ =>
            raise DesktopIoError::InvalidJson(
              "Expected string element in '\{key}'",
            )
        }
      }
      out
    }
    _ => raise DesktopIoError::InvalidJson("Expected string array for '\{key}'")
  }
}

///|
fn dio_filters(m : Map[String, Json]) -> Array[FileFilter] raise DesktopIoError {
  match m.get("filters") {
    None | Some(Null) => []
    Some(Array(xs)) => {
      let out : Array[FileFilter] = []
      for x in xs {
        match x {
          Object(fm) =>
            out.push({
              name: dio_req_str(fm, "name"),
              extensions: dio_str_array(fm, "extensions"),
            })
          _ =>
            raise DesktopIoError::InvalidJson("Filter entry must be an object")
        }
      }
      out
    }
    _ => raise DesktopIoError::InvalidJson("Expected array for 'filters'")
  }
}

///|
pub fn parse_open_file_dialog_json(
  s : String,
) -> OpenFileDialogSpec raise DesktopIoError {
  decode_open_file_dialog_spec(dio_parse_obj(s))
}

///|
pub fn parse_save_file_dialog_json(
  s : String,
) -> SaveFileDialogSpec raise DesktopIoError {
  decode_save_file_dialog_spec(dio_parse_obj(s))
}

///|
pub fn parse_message_box_json(
  s : String,
) -> MessageBoxSpec raise DesktopIoError {
  decode_message_box_spec(dio_parse_obj(s))
}

///|
pub fn parse_notification_json(
  s : String,
) -> NotificationSpec raise DesktopIoError {
  decode_notification_spec(dio_parse_obj(s))
}

///|
pub fn decode_open_file_dialog_spec(
  req : Map[String, Json],
) -> OpenFileDialogSpec raise DesktopIoError {
  {
    title: dio_opt_str_default(req, "title", "Open"),
    default_path: dio_opt_str(req, "defaultPath"),
    button_label: dio_opt_str(req, "buttonLabel"),
    filters: dio_filters(req),
    multi_select: dio_opt_bool(req, "multiSelect", false),
    can_choose_directories: dio_opt_bool(req, "canChooseDirectories", false),
    can_choose_files: dio_opt_bool(req, "canChooseFiles", true),
  }
}

///|
pub fn decode_save_file_dialog_spec(
  req : Map[String, Json],
) -> SaveFileDialogSpec raise DesktopIoError {
  {
    title: dio_opt_str_default(req, "title", "Save"),
    default_path: dio_opt_str(req, "defaultPath"),
    default_name: dio_opt_str(req, "defaultName"),
    button_label: dio_opt_str(req, "buttonLabel"),
    filters: dio_filters(req),
  }
}

///|
pub fn decode_message_box_spec(
  req : Map[String, Json],
) -> MessageBoxSpec raise DesktopIoError {
  let kind = match dio_opt_str_default(req, "kind", "info") {
    "info" => MessageBoxKind::Info
    "warning" => MessageBoxKind::Warning
    "error" => MessageBoxKind::Error
    "question" => MessageBoxKind::Question
    other =>
      raise DesktopIoError::InvalidJson("Invalid messageBox kind: \{other}")
  }
  let buttons = match req.get("buttons") {
    Some(Array(_)) => dio_str_array(req, "buttons")
    _ => ["OK"]
  }
  {
    kind,
    title: dio_opt_str_default(req, "title", ""),
    message: dio_req_str(req, "message"),
    detail: dio_opt_str(req, "detail"),
    buttons,
    default_id: dio_opt_int(req, "defaultId", 0),
    cancel_id: dio_opt_int(req, "cancelId", 0),
  }
}

///|
pub fn decode_notification_spec(
  req : Map[String, Json],
) -> NotificationSpec raise DesktopIoError {
  let actions : Array[NotificationAction] = match req.get("actions") {
    None | Some(Null) => []
    Some(Array(xs)) => {
      let out : Array[NotificationAction] = []
      for x in xs {
        match x {
          Object(am) =>
            out.push({
              id: dio_req_str(am, "id"),
              label: dio_req_str(am, "label"),
            })
          _ =>
            raise DesktopIoError::InvalidJson(
              "NotificationAction must be an object",
            )
        }
      }
      out
    }
    _ => raise DesktopIoError::InvalidJson("Expected array for 'actions'")
  }
  {
    id: dio_req_str(req, "id"),
    title: dio_req_str(req, "title"),
    body: dio_opt_str_default(req, "body", ""),
    subtitle: dio_opt_str(req, "subtitle"),
    silent: dio_opt_bool(req, "silent", false),
    actions,
  }
}

///|
pub fn dialog_result_json(res : DialogResult) -> Json {
  let obj : Map[String, Json] = Map([])
  match res {
    DialogResult::Cancelled => {
      obj.set("cancelled", Json::boolean(true))
      obj.set("paths", Json::array([]))
      obj.set("path", Json::null())
      obj.set("buttonIndex", Json::null())
    }
    DialogResult::Paths(ps) => {
      obj.set("cancelled", Json::boolean(false))
      let arr : Array[Json] = []
      for p in ps {
        arr.push(Json::string(p))
      }
      obj.set("paths", Json::array(arr))
    }
    DialogResult::SavedPath(p) =>
      match p {
        Some(path) => {
          obj.set("cancelled", Json::boolean(false))
          obj.set("path", Json::string(path))
        }
        None => {
          obj.set("cancelled", Json::boolean(true))
          obj.set("path", Json::null())
        }
      }
    DialogResult::ButtonIndex(idx) => {
      obj.set("cancelled", Json::boolean(false))
      obj.set("buttonIndex", Json::number(idx.to_double()))
    }
  }
  Json::object(obj)
}

///|
pub fn decode_dialog_result(
  j_str : String,
) -> DialogResult raise DesktopIoError {
  let m = dio_parse_obj(j_str)
  if dio_opt_bool(m, "cancelled", false) {
    return DialogResult::Cancelled
  }
  match m.get("paths") {
    Some(Array(_)) => return DialogResult::Paths(dio_str_array(m, "paths"))
    _ => ()
  }
  match m.get("path") {
    Some(String(p)) => return DialogResult::SavedPath(Some(p))
    Some(Null) => return DialogResult::Cancelled
    _ => ()
  }
  match m.get("buttonIndex") {
    Some(Number(n, ..)) => return DialogResult::ButtonIndex(n.to_int())
    _ => ()
  }
  DialogResult::Cancelled
}

///|
pub fn encode_notification_event(ev : NotificationEvent) -> Json {
  let obj : Map[String, Json] = Map([])
  match ev {
    NotificationEvent::Clicked(id~) => {
      obj.set("type", Json::string("clicked"))
      obj.set("id", Json::string(id))
    }
    NotificationEvent::Action(id~, action_id~) => {
      obj.set("type", Json::string("action"))
      obj.set("id", Json::string(id))
      obj.set("actionId", Json::string(action_id))
    }
    NotificationEvent::Closed(id~, reason~) => {
      obj.set("type", Json::string("closed"))
      obj.set("id", Json::string(id))
      obj.set("reason", Json::string(reason))
    }
  }
  Json::object(obj)
}

///|
pub fn encode_notification_events_json(
  evs : Array[NotificationEvent],
) -> String {
  let arr : Array[Json] = []
  for ev in evs {
    arr.push(encode_notification_event(ev))
  }
  Json::array(arr).stringify()
}

///|
pub fn decode_notification_event(
  j_str : String,
) -> NotificationEvent raise DesktopIoError {
  let m = dio_parse_obj(j_str)
  let id = dio_req_str(m, "id")
  match dio_req_str(m, "type") {
    "clicked" => NotificationEvent::Clicked(id~)
    "action" =>
      NotificationEvent::Action(id~, action_id=dio_req_str(m, "actionId"))
    "closed" =>
      NotificationEvent::Closed(
        id~,
        reason=dio_opt_str_default(m, "reason", "dismissed"),
      )
    other =>
      raise DesktopIoError::InvalidJson(
        "Unknown NotificationEvent type: \{other}",
      )
  }
}

///|
pub fn encode_file_drop_event(ev : FileDropEvent) -> Json {
  let obj : Map[String, Json] = Map([])
  obj.set(
    "kind",
    Json::string(
      match ev.kind {
        FileDropEventKind::Enter => "enter"
        FileDropEventKind::Over => "over"
        FileDropEventKind::Drop => "drop"
        FileDropEventKind::Leave => "leave"
      },
    ),
  )
  obj.set("x", Json::number(ev.x))
  obj.set("y", Json::number(ev.y))
  let ps : Array[Json] = []
  for p in ev.paths {
    ps.push(Json::string(p))
  }
  let ms : Array[Json] = []
  for mt in ev.mime_types {
    ms.push(Json::string(mt))
  }
  obj.set("paths", Json::array(ps))
  obj.set("mimeTypes", Json::array(ms))
  Json::object(obj)
}

///|
pub fn open_file_dialog_spec_json_str(spec : OpenFileDialogSpec) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("title", Json::string(spec.title))
  match spec.default_path {
    Some(p) => obj.set("defaultPath", Json::string(p))
    None => ()
  }
  match spec.button_label {
    Some(b) => obj.set("buttonLabel", Json::string(b))
    None => ()
  }
  let fs : Array[Json] = []
  for f in spec.filters {
    let fm : Map[String, Json] = Map([])
    fm.set("name", Json::string(f.name))
    let es : Array[Json] = []
    for ext in f.extensions {
      es.push(Json::string(ext))
    }
    fm.set("extensions", Json::array(es))
    fs.push(Json::object(fm))
  }
  obj.set("filters", Json::array(fs))
  obj.set("multiSelect", Json::boolean(spec.multi_select))
  obj.set("canChooseDirectories", Json::boolean(spec.can_choose_directories))
  obj.set("canChooseFiles", Json::boolean(spec.can_choose_files))
  Json::object(obj).stringify()
}

///|
pub fn notification_spec_json_str(spec : NotificationSpec) -> String {
  let obj : Map[String, Json] = Map([])
  obj.set("id", Json::string(spec.id))
  obj.set("title", Json::string(spec.title))
  obj.set("body", Json::string(spec.body))
  match spec.subtitle {
    Some(sub) => obj.set("subtitle", Json::string(sub))
    None => ()
  }
  obj.set("silent", Json::boolean(spec.silent))
  let acts : Array[Json] = []
  for a in spec.actions {
    let am : Map[String, Json] = Map([])
    am.set("id", Json::string(a.id))
    am.set("label", Json::string(a.label))
    acts.push(Json::object(am))
  }
  obj.set("actions", Json::array(acts))
  Json::object(obj).stringify()
}

///|
pub fn decode_file_drop_events_json(j_str : String) -> Array[FileDropEvent] {
  try {
    match @json.parse(j_str) {
      Array(xs) => {
        let out : Array[FileDropEvent] = []
        for x in xs {
          out.push(decode_file_drop_event(x.stringify())) catch {
            _ => ()
          }
        }
        out
      }
      _ => []
    }
  } catch {
    _ => []
  }
}

///|
pub fn encode_file_drop_events_json(evs : Array[FileDropEvent]) -> String {
  let arr : Array[Json] = []
  for ev in evs {
    arr.push(encode_file_drop_event(ev))
  }
  Json::array(arr).stringify()
}

///|
pub fn decode_file_drop_event(
  j_str : String,
) -> FileDropEvent raise DesktopIoError {
  let m = dio_parse_obj(j_str)
  let kind = match dio_req_str(m, "kind") {
    "enter" => FileDropEventKind::Enter
    "over" => FileDropEventKind::Over
    "drop" => FileDropEventKind::Drop
    "leave" => FileDropEventKind::Leave
    other =>
      raise DesktopIoError::InvalidJson("Unknown FileDropEventKind: \{other}")
  }
  {
    kind,
    x: dio_opt_num(m, "x", 0.0),
    y: dio_opt_num(m, "y", 0.0),
    paths: dio_str_array(m, "paths"),
    mime_types: dio_str_array(m, "mimeTypes"),
  }
}

///|
priv struct DesktopIoSession {
  dlg_driver : MemoryDialogDriver
  dlg_host : DialogHost
  notif_host : NotificationHost
  dnd_host : DndHost
}

///|
fn DesktopIoSession::new() -> DesktopIoSession {
  let dlg_driver = MemoryDialogDriver::new()
  let notif_driver = MemoryNotificationDriver::new()
  {
    dlg_driver,
    dlg_host: DialogHost::new(dlg_driver),
    notif_host: NotificationHost::new(notif_driver),
    dnd_host: DndHost::new(),
  }
}

///|
let default_dio_session : Ref[DesktopIoSession] = Ref(DesktopIoSession::new())

///|
let last_dio_err_state : Ref[String] = Ref("")

///|
pub fn desktop_io_last_error() -> String {
  last_dio_err_state.val
}

///|
fn DesktopIoSession::dispatch(
  self : DesktopIoSession,
  req_json : String,
) -> String raise DesktopIoError {
  let req = dio_parse_obj(req_json)
  match dio_req_str(req, "op") {
    "openFileDialog" => {
      let spec = decode_open_file_dialog_spec(req)
      dialog_result_json(self.dlg_host.show(DialogSpec::OpenFile(spec))).stringify()
    }
    "saveFileDialog" => {
      let spec = decode_save_file_dialog_spec(req)
      dialog_result_json(self.dlg_host.show(DialogSpec::SaveFile(spec))).stringify()
    }
    "messageBox" => {
      let spec = decode_message_box_spec(req)
      dialog_result_json(self.dlg_host.show(DialogSpec::MessageBox(spec))).stringify()
    }
    "showNotification" => {
      let spec = decode_notification_spec(req)
      self.notif_host.show(spec)
      "{\"ok\":true}"
    }
    "closeNotification" => {
      self.notif_host.close(dio_req_str(req, "id"))
      "{\"ok\":true}"
    }
    "closeAllNotifications" => {
      self.notif_host.close_all()
      "{\"ok\":true}"
    }
    "drainNotificationEvents" =>
      encode_notification_events_json(self.notif_host.drain_events())
    "drainDropEvents" =>
      encode_file_drop_events_json(self.dnd_host.drain_events())
    "resetDndForReload" => {
      self.dnd_host.reset_for_reload()
      "{\"ok\":true}"
    }
    other =>
      raise DesktopIoError::InvalidJson("Unknown desktop_io op: \{other}")
  }
}

///|
pub fn desktop_io_reset() -> Unit {
  default_dio_session.val = DesktopIoSession::new()
  last_dio_err_state.val = ""
}

///|
pub fn desktop_io_dispatch(req_json : String) -> String {
  try {
    let out = default_dio_session.val.dispatch(req_json)
    last_dio_err_state.val = ""
    out
  } catch {
    err => {
      last_dio_err_state.val = "\{err}"
      ""
    }
  }
}

///|
pub fn desktop_io_queue_dialog_response(resp_json : String) -> Int32 {
  try {
    default_dio_session.val.dlg_driver.push_response(
      decode_dialog_result(resp_json),
    )
    last_dio_err_state.val = ""
    0
  } catch {
    err => {
      last_dio_err_state.val = "\{err}"
      -1
    }
  }
}

///|
pub fn desktop_io_push_notification_event(ev_json : String) -> Int32 {
  try {
    default_dio_session.val.notif_host.push_event(
      decode_notification_event(ev_json),
    )
    last_dio_err_state.val = ""
    0
  } catch {
    err => {
      last_dio_err_state.val = "\{err}"
      -1
    }
  }
}

///|
pub fn desktop_io_push_file_drop(ev_json : String) -> Int32 {
  try {
    default_dio_session.val.dnd_host.push_event(decode_file_drop_event(ev_json))
    last_dio_err_state.val = ""
    0
  } catch {
    err => {
      last_dio_err_state.val = "\{err}"
      -1
    }
  }
}
