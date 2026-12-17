///|
/// Cross-platform Push Notifications & Notification Channels capability
/// (`NotificationManager` + FCM/OEM bridge on Android, `UNUserNotificationCenter` on Apple,
/// `MemoryPushDriver` for tests/headless).

///|
#derive(Eq, Debug)
pub(all) enum PushChannelImportance {
  Low
  Default
  High
}

///|
pub extend PushChannelImportance with Eq::{equal, not_equal}

///|
#derive(Eq, Debug)
pub(all) struct PushChannelSpec {
  id : String
  name : String
  description : String
  importance : PushChannelImportance
}

///|
pub extend PushChannelSpec with Eq::{equal, not_equal}

///|
#derive(Eq, Debug)
pub(all) struct PushMessage {
  id : String
  channel_id : String
  title : String
  body : String
  payload_json : String
}

///|
pub extend PushMessage with Eq::{equal, not_equal}

///|
pub(open) trait PushDriver {
  fn is_supported(Self) -> Bool
  fn register_channel(Self, PushChannelSpec) -> Bool
  fn request_token(Self, (Result[String, String]) -> Unit) -> Unit
  fn on_message(Self, (PushMessage) -> Unit) -> Unit
  fn deliver_local(Self, PushMessage) -> Bool
  fn schedule_local(Self, ScheduledNotificationSpec) -> Result[Unit, String] = _
  fn cancel_scheduled(Self, String) -> Bool = _
  fn cancel_all_scheduled(Self) -> Int32 = _
  fn list_pending_scheduled(Self) -> Array[ScheduledNotificationSpec] = _
}

///|
pub struct MemoryPushDriver {
  priv supported : Bool
  priv mut token : String
  priv channels : Array[PushChannelSpec]
  priv delivered : Array[PushMessage]
  priv listeners : Array[(PushMessage) -> Unit]
  priv scheduled : Array[ScheduledNotificationSpec]
}

///|
pub fn MemoryPushDriver::new(
  supported~ : Bool = true,
  token~ : String = "mem-push-token-001",
) -> MemoryPushDriver {
  {
    supported,
    token,
    channels: [],
    delivered: [],
    listeners: [],
    scheduled: [],
  }
}

///|
pub fn MemoryPushDriver::set_token(
  self : MemoryPushDriver,
  token : String,
) -> Unit {
  self.token = token
}

///|
pub fn MemoryPushDriver::channel_count(self : MemoryPushDriver) -> Int32 {
  self.channels.length()
}

///|
pub fn MemoryPushDriver::delivered_count(self : MemoryPushDriver) -> Int32 {
  self.delivered.length()
}

///|
pub fn MemoryPushDriver::simulate_incoming(
  self : MemoryPushDriver,
  msg : PushMessage,
) -> Unit {
  for cb in self.listeners {
    cb(msg)
  }
}

///|
pub impl PushDriver for MemoryPushDriver with fn is_supported(self) {
  self.supported
}

///|
pub impl PushDriver for MemoryPushDriver with fn register_channel(self, spec) {
  if !self.supported {
    return false
  }
  self.channels.push(spec)
  true
}

///|
pub impl PushDriver for MemoryPushDriver with fn request_token(self, on_token) {
  if !self.supported {
    on_token(Err("push unsupported"))
  } else {
    on_token(Ok(self.token))
  }
}

///|
pub impl PushDriver for MemoryPushDriver with fn on_message(self, cb) {
  self.listeners.push(cb)
}

///|
pub impl PushDriver for MemoryPushDriver with fn deliver_local(self, msg) {
  if !self.supported {
    return false
  }
  self.delivered.push(msg)
  true
}

///|
pub struct PushHost {
  priv driver : &PushDriver
}

///|
pub fn[D : PushDriver] PushHost::new(driver : D) -> PushHost {
  { driver, }
}

///|
pub fn PushHost::new_dyn(driver : &PushDriver) -> PushHost {
  { driver, }
}

///|
pub fn PushHost::is_supported(self : PushHost) -> Bool {
  self.driver.is_supported()
}

///|
pub fn PushHost::register_channel(
  self : PushHost,
  spec : PushChannelSpec,
) -> Bool {
  self.driver.register_channel(spec)
}

///|
pub fn PushHost::request_token(
  self : PushHost,
  on_token : (Result[String, String]) -> Unit,
) -> Unit {
  self.driver.request_token(on_token)
}

///|
pub fn PushHost::on_message(
  self : PushHost,
  cb : (PushMessage) -> Unit,
) -> Unit {
  self.driver.on_message(cb)
}

///|
pub fn PushHost::deliver_local(self : PushHost, msg : PushMessage) -> Bool {
  self.driver.deliver_local(msg)
}
