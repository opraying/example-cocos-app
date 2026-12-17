///|
/// Portable Cloud Sync capability unifying Cloud KVS (`NSUbiquitousKeyValueStore` /
/// Android Backup / Web Storage sync), Cloud Documents (iCloud Drive / Drive),
/// Apple Handoff (`NSUserActivity`), Store Review prompts (`SKStoreReviewController` /
/// Play In-App Review), and Incoming Share Target intake.

///|
#derive(Eq, Debug)
pub(all) struct HandoffActivity {
  activity_type : String
  title : String
  webpage_url : String?
  user_info_json : String
}

///|
#derive(Eq, Debug)
pub(all) enum SharedItemKind {
  Text
  Url
  File
}

///|
#derive(Eq, Debug)
pub(all) struct IncomingSharedItem {
  kind : SharedItemKind
  value : String
  mime_type : String
  bytes : Bytes
}

///|
fn is_safe_doc_path(path : String) -> Bool {
  let trimmed = path.trim().to_owned()
  if trimmed == "" || trimmed.contains("\u0000") {
    return false
  }
  if trimmed.has_prefix("/") || trimmed.has_prefix("\\") {
    return false
  }
  for part in trimmed.split("/") {
    if part == ".." {
      return false
    }
  }
  for part in trimmed.split("\\") {
    if part == ".." {
      return false
    }
  }
  true
}

///|
/// Platform driver contract for Cloud KVS, Cloud Documents, Handoff, Store Review,
/// and Incoming Share Target events.
pub(open) trait CloudSyncDriver {
  fn is_cloud_available(Self) -> Bool
  fn kv_get(Self, String) -> String?
  fn kv_set(Self, String, String) -> Bool
  fn kv_remove(Self, String) -> Bool
  fn kv_keys(Self) -> Array[String]
  fn read_doc(Self, String) -> Result[Bytes, String]
  fn write_doc(Self, String, Bytes) -> Result[Unit, String]
  fn delete_doc(Self, String) -> Bool
  fn list_docs(Self) -> Array[String]
  fn on_external_change(Self, (Array[String]) -> Unit) -> Unit
  fn set_handoff(Self, HandoffActivity) -> Bool
  fn clear_handoff(Self) -> Unit
  fn on_continue_handoff(Self, (HandoffActivity) -> Unit) -> Unit
  fn request_store_review(Self) -> Bool
  fn drain_incoming_shares(Self) -> Array[IncomingSharedItem]
  fn on_incoming_share(Self, (IncomingSharedItem) -> Unit) -> Unit
}

///|
/// Deterministic in-memory `CloudSyncDriver` for tests and headless environments.
pub struct MemoryCloudSyncDriver {
  priv mut available : Bool
  priv kv : Map[String, String]
  priv docs : Map[String, Bytes]
  priv external_change_listeners : Array[(Array[String]) -> Unit]
  priv mut active_handoff : HandoffActivity?
  priv handoff_listeners : Array[(HandoffActivity) -> Unit]
  priv mut review_requests : Int32
  priv incoming_shares : Array[IncomingSharedItem]
  priv share_listeners : Array[(IncomingSharedItem) -> Unit]
}

///|
/// Create a new `MemoryCloudSyncDriver`.
pub fn MemoryCloudSyncDriver::new(
  available~ : Bool = true,
) -> MemoryCloudSyncDriver {
  {
    available,
    kv: Map([]),
    docs: Map([]),
    external_change_listeners: [],
    active_handoff: None,
    handoff_listeners: [],
    review_requests: 0,
    incoming_shares: [],
    share_listeners: [],
  }
}

///|
/// Toggle cloud availability dynamically in tests.
pub fn MemoryCloudSyncDriver::set_available(
  self : MemoryCloudSyncDriver,
  available : Bool,
) -> Unit {
  self.available = available
}

///|
/// Inspect the currently published Handoff activity.
pub fn MemoryCloudSyncDriver::current_handoff(
  self : MemoryCloudSyncDriver,
) -> HandoffActivity? {
  self.active_handoff
}

///|
/// Number of times `request_store_review` has been invoked.
pub fn MemoryCloudSyncDriver::review_request_count(
  self : MemoryCloudSyncDriver,
) -> Int32 {
  self.review_requests
}

///|
/// Apply a batch of remote KVS updates (`Some(v)` sets, `None` deletes) and
/// notify registered `on_external_change` listeners with the sorted changed keys.
pub fn MemoryCloudSyncDriver::simulate_external_kv_change(
  self : MemoryCloudSyncDriver,
  updates : Map[String, String?],
) -> Unit {
  let changed : Array[String] = []
  updates.each(fn(k, opt_val) {
    match opt_val {
      Some(v) => self.kv.set(k, v)
      None => ignore(self.kv.remove(k))
    }
    changed.push(k)
  })
  changed.sort_by(fn(a, b) { a.lexical_compare(b) })
  if changed.length() > 0 {
    for cb in self.external_change_listeners {
      cb(changed.copy())
    }
  }
}

///|
/// Simulate the OS delivering an incoming Handoff continuation activity.
pub fn MemoryCloudSyncDriver::simulate_continue_handoff(
  self : MemoryCloudSyncDriver,
  activity : HandoffActivity,
) -> Unit {
  for cb in self.handoff_listeners {
    cb(activity)
  }
}

///|
/// Queue an incoming shared item (as from an OS Share Extension / Intent) and
/// dispatch it to any registered `on_incoming_share` listeners.
pub fn MemoryCloudSyncDriver::push_incoming_share(
  self : MemoryCloudSyncDriver,
  item : IncomingSharedItem,
) -> Unit {
  self.incoming_shares.push(item)
  for cb in self.share_listeners {
    cb(item)
  }
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn is_cloud_available(
  self,
) {
  self.available
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn kv_get(self, key) {
  if !self.available {
    return None
  }
  self.kv.get(key)
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn kv_set(
  self,
  key,
  value,
) {
  if !self.available || key == "" {
    return false
  }
  self.kv.set(key, value)
  true
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn kv_remove(self, key) {
  if !self.available {
    return false
  }
  let existed = self.kv.contains(key)
  ignore(self.kv.remove(key))
  existed
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn kv_keys(self) {
  if !self.available {
    return []
  }
  let keys : Array[String] = []
  self.kv.each(fn(k, _v) { keys.push(k) })
  keys.sort_by(fn(a, b) { a.lexical_compare(b) })
  keys
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn read_doc(self, path) {
  if !self.available {
    return Err("cloud sync unavailable")
  }
  if !is_safe_doc_path(path) {
    return Err("unsafe cloud document path: \{path}")
  }
  match self.docs.get(path) {
    Some(data) => Ok(data)
    None => Err("cloud document not found: \{path}")
  }
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn write_doc(
  self,
  path,
  data,
) {
  if !self.available {
    return Err("cloud sync unavailable")
  }
  if !is_safe_doc_path(path) {
    return Err("unsafe cloud document path: \{path}")
  }
  self.docs.set(path, data)
  Ok(())
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn delete_doc(
  self,
  path,
) {
  if !self.available || !is_safe_doc_path(path) {
    return false
  }
  let existed = self.docs.contains(path)
  ignore(self.docs.remove(path))
  existed
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn list_docs(self) {
  if !self.available {
    return []
  }
  let names : Array[String] = []
  self.docs.each(fn(k, _v) { names.push(k) })
  names.sort_by(fn(a, b) { a.lexical_compare(b) })
  names
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn on_external_change(
  self,
  cb,
) {
  self.external_change_listeners.push(cb)
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn set_handoff(
  self,
  activity,
) {
  if activity.activity_type == "" {
    return false
  }
  self.active_handoff = Some(activity)
  true
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn clear_handoff(self) {
  self.active_handoff = None
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn on_continue_handoff(
  self,
  cb,
) {
  self.handoff_listeners.push(cb)
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn request_store_review(
  self,
) {
  self.review_requests += 1
  true
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn drain_incoming_shares(
  self,
) {
  let out = self.incoming_shares.copy()
  self.incoming_shares.clear()
  out
}

///|
pub impl CloudSyncDriver for MemoryCloudSyncDriver with fn on_incoming_share(
  self,
  cb,
) {
  self.share_listeners.push(cb)
}

///|
/// Ergonomic capability host wrapping any `CloudSyncDriver`.
pub struct CloudSyncHost {
  priv driver : &CloudSyncDriver
}

///|
/// Construct a `CloudSyncHost` from a concrete driver.
pub fn[D : CloudSyncDriver] CloudSyncHost::new(driver : D) -> CloudSyncHost {
  { driver, }
}

///|
/// Construct a `CloudSyncHost` from a dynamic driver trait object.
pub fn CloudSyncHost::new_dyn(driver : &CloudSyncDriver) -> CloudSyncHost {
  { driver, }
}

///|
/// Report whether cloud storage / sync is currently signed in and available.
pub fn CloudSyncHost::is_cloud_available(self : CloudSyncHost) -> Bool {
  self.driver.is_cloud_available()
}

///|
/// Read a value from Cloud Key-Value storage.
pub fn CloudSyncHost::kv_get(self : CloudSyncHost, key : String) -> String? {
  if key == "" {
    return None
  }
  self.driver.kv_get(key)
}

///|
/// Write a value into Cloud Key-Value storage.
pub fn CloudSyncHost::kv_set(
  self : CloudSyncHost,
  key : String,
  value : String,
) -> Bool {
  if key == "" {
    return false
  }
  self.driver.kv_set(key, value)
}

///|
/// Remove a key from Cloud Key-Value storage.
pub fn CloudSyncHost::kv_remove(self : CloudSyncHost, key : String) -> Bool {
  if key == "" {
    return false
  }
  self.driver.kv_remove(key)
}

///|
/// List all keys in Cloud Key-Value storage.
pub fn CloudSyncHost::kv_keys(self : CloudSyncHost) -> Array[String] {
  self.driver.kv_keys()
}

///|
/// Read a relative document path from the cloud container.
pub fn CloudSyncHost::read_doc(
  self : CloudSyncHost,
  path : String,
) -> Result[Bytes, String] {
  if !is_safe_doc_path(path) {
    return Err("unsafe cloud document path: \{path}")
  }
  self.driver.read_doc(path)
}

///|
/// Write bytes to a relative document path in the cloud container.
pub fn CloudSyncHost::write_doc(
  self : CloudSyncHost,
  path : String,
  data : Bytes,
) -> Result[Unit, String] {
  if !is_safe_doc_path(path) {
    return Err("unsafe cloud document path: \{path}")
  }
  self.driver.write_doc(path, data)
}

///|
/// Delete a document from the cloud container.
pub fn CloudSyncHost::delete_doc(self : CloudSyncHost, path : String) -> Bool {
  if !is_safe_doc_path(path) {
    return false
  }
  self.driver.delete_doc(path)
}

///|
/// List all documents stored in the cloud container.
pub fn CloudSyncHost::list_docs(self : CloudSyncHost) -> Array[String] {
  self.driver.list_docs()
}

///|
/// Subscribe to external cloud key-value change notifications.
pub fn CloudSyncHost::on_external_change(
  self : CloudSyncHost,
  cb : (Array[String]) -> Unit,
) -> Unit {
  self.driver.on_external_change(cb)
}

///|
/// Advertise the current user activity for OS Handoff.
pub fn CloudSyncHost::set_handoff(
  self : CloudSyncHost,
  activity : HandoffActivity,
) -> Bool {
  if activity.activity_type == "" {
    return false
  }
  self.driver.set_handoff(activity)
}

///|
/// Clear the currently advertised Handoff activity.
pub fn CloudSyncHost::clear_handoff(self : CloudSyncHost) -> Unit {
  self.driver.clear_handoff()
}

///|
/// Subscribe to incoming Handoff continuation activities.
pub fn CloudSyncHost::on_continue_handoff(
  self : CloudSyncHost,
  cb : (HandoffActivity) -> Unit,
) -> Unit {
  self.driver.on_continue_handoff(cb)
}

///|
/// Prompt the platform store review sheet (App Store / Google Play).
pub fn CloudSyncHost::request_store_review(self : CloudSyncHost) -> Bool {
  self.driver.request_store_review()
}

///|
/// Drain all pending items shared into the app from other applications.
pub fn CloudSyncHost::drain_incoming_shares(
  self : CloudSyncHost,
) -> Array[IncomingSharedItem] {
  self.driver.drain_incoming_shares()
}

///|
/// Subscribe to live incoming share target deliveries.
pub fn CloudSyncHost::on_incoming_share(
  self : CloudSyncHost,
  cb : (IncomingSharedItem) -> Unit,
) -> Unit {
  self.driver.on_incoming_share(cb)
}
