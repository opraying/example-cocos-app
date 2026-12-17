///|
/// Scheduled & repeating local notifications (`UNUserNotificationCenter` triggers on
/// Apple, `AlarmManager` / `WorkManager` on Android, Notification Triggers on Web),
/// built on defaulted methods of `PushDriver`, implemented in `MemoryPushDriver`,
/// and exposed on `PushHost`.

///|
/// When a scheduled local notification should fire.
///
/// - `AfterSeconds(delay_seconds, repeats)`
/// - `CalendarMatch(year, month, day, hour, minute, weekday, repeats)` where `None`
///   components are wildcards; `month` is `1..=12`, `day` `1..=31`, `hour` `0..=23`,
///   `minute` `0..=59`, `weekday` `1..=7` (Sunday = 1).
#derive(Eq, Debug)
pub(all) enum LocalNotifyTrigger {
  AfterSeconds(Int64, Bool)
  CalendarMatch(Int32?, Int32?, Int32?, Int32?, Int32?, Int32?, Bool)
}

///|
/// Descriptor for a scheduled (optionally repeating) local notification.
#derive(Eq, Debug)
pub(all) struct ScheduledNotificationSpec {
  id : String
  title : String
  body : String
  sound_name : String?
  badge : Int32?
  payload_json : String
  persist_across_reboot : Bool
  trigger : LocalNotifyTrigger
}

///|
/// Creates a `ScheduledNotificationSpec` with defaults (`{}` payload, persisted across reboot).
pub fn ScheduledNotificationSpec::new(
  id : String,
  title : String,
  body : String,
  trigger : LocalNotifyTrigger,
  sound_name~ : String? = None,
  badge~ : Int32? = None,
  payload_json~ : String = "{}",
  persist_across_reboot~ : Bool = true,
) -> ScheduledNotificationSpec {
  {
    id,
    title,
    body,
    sound_name,
    badge,
    payload_json,
    persist_across_reboot,
    trigger,
  }
}

///|
/// Returns whether the trigger repeats after firing.
pub fn LocalNotifyTrigger::repeats(self : LocalNotifyTrigger) -> Bool {
  match self {
    AfterSeconds(_, r) => r
    CalendarMatch(_, _, _, _, _, _, r) => r
  }
}

///|
fn in_range(v : Int32?, lo : Int32, hi : Int32) -> Bool {
  match v {
    None => true
    Some(x) => x >= lo && x <= hi
  }
}

///|
/// Validates a trigger, returning an error message for malformed schedules.
///
/// Repeating `AfterSeconds` triggers must be at least 60 seconds (platform minimum).
pub fn LocalNotifyTrigger::validate(
  self : LocalNotifyTrigger,
) -> Result[Unit, String] {
  match self {
    AfterSeconds(secs, repeats) =>
      if secs <= 0L {
        Err("delay seconds must be positive")
      } else if repeats && secs < 60L {
        Err("repeating delay must be at least 60 seconds")
      } else {
        Ok(())
      }
    CalendarMatch(year, month, day, hour, minute, weekday, _) => {
      if year is None &&
        month is None &&
        day is None &&
        hour is None &&
        minute is None &&
        weekday is None {
        return Err("calendar trigger needs at least one component")
      }
      if !in_range(year, 1970, 9999) {
        return Err("year out of range")
      }
      if !in_range(month, 1, 12) {
        return Err("month out of range 1..=12")
      }
      if !in_range(day, 1, 31) {
        return Err("day out of range 1..=31")
      }
      if !in_range(hour, 0, 23) {
        return Err("hour out of range 0..=23")
      }
      if !in_range(minute, 0, 59) {
        return Err("minute out of range 0..=59")
      }
      if !in_range(weekday, 1, 7) {
        return Err("weekday out of range 1..=7")
      }
      Ok(())
    }
  }
}

///|
/// Default `PushDriver` fallback: scheduling is unsupported unless overridden.
impl PushDriver with fn schedule_local(_self, _spec) {
  Err("scheduled local notifications not supported by driver")
}

///|
impl PushDriver with fn cancel_scheduled(_self, _id) {
  false
}

///|
impl PushDriver with fn cancel_all_scheduled(_self) {
  0
}

///|
impl PushDriver with fn list_pending_scheduled(_self) {
  []
}

///|
/// Returns the number of pending scheduled notifications.
pub fn MemoryPushDriver::scheduled_count(self : MemoryPushDriver) -> Int32 {
  self.scheduled.length()
}

///|
/// Simulates the OS firing a pending scheduled notification. One-shot triggers are
/// removed; repeating triggers stay pending. Returns the delivered message.
pub fn MemoryPushDriver::simulate_scheduled_fire(
  self : MemoryPushDriver,
  id : String,
) -> PushMessage? {
  let mut found : ScheduledNotificationSpec? = None
  for s in self.scheduled {
    if s.id == id {
      found = Some(s)
    }
  }
  match found {
    None => None
    Some(spec) => {
      if !spec.trigger.repeats() {
        ignore(self.remove_scheduled(id))
      }
      let msg : PushMessage = {
        id: spec.id,
        channel_id: "local-scheduled",
        title: spec.title,
        body: spec.body,
        payload_json: spec.payload_json,
      }
      self.delivered.push(msg)
      for cb in self.listeners {
        cb(msg)
      }
      Some(msg)
    }
  }
}

///|
/// Simulates a device reboot: only `persist_across_reboot` schedules survive.
/// Returns how many pending notifications were dropped.
pub fn MemoryPushDriver::simulate_reboot(self : MemoryPushDriver) -> Int32 {
  let kept : Array[ScheduledNotificationSpec] = []
  for s in self.scheduled {
    if s.persist_across_reboot {
      kept.push(s)
    }
  }
  let dropped = self.scheduled.length() - kept.length()
  self.scheduled.clear()
  for s in kept {
    self.scheduled.push(s)
  }
  dropped
}

///|
fn MemoryPushDriver::remove_scheduled(
  self : MemoryPushDriver,
  id : String,
) -> Bool {
  let kept : Array[ScheduledNotificationSpec] = []
  for s in self.scheduled {
    if s.id != id {
      kept.push(s)
    }
  }
  let removed = kept.length() != self.scheduled.length()
  if removed {
    self.scheduled.clear()
    for s in kept {
      self.scheduled.push(s)
    }
  }
  removed
}

///|
pub impl PushDriver for MemoryPushDriver with fn schedule_local(self, spec) {
  if !self.supported {
    return Err("push unsupported")
  }
  if spec.id.trim().to_owned() == "" {
    return Err("scheduled notification id must not be empty")
  }
  if spec.title.trim().to_owned() == "" && spec.body.trim().to_owned() == "" {
    return Err("scheduled notification needs a title or body")
  }
  match spec.trigger.validate() {
    Err(msg) => return Err(msg)
    Ok(_) => ()
  }
  // Re-scheduling an id replaces the pending request in place.
  for i = 0; i < self.scheduled.length(); i = i + 1 {
    if self.scheduled[i].id == spec.id {
      self.scheduled[i] = spec
      return Ok(())
    }
  }
  self.scheduled.push(spec)
  Ok(())
}

///|
pub impl PushDriver for MemoryPushDriver with fn cancel_scheduled(self, id) {
  self.remove_scheduled(id)
}

///|
pub impl PushDriver for MemoryPushDriver with fn cancel_all_scheduled(self) {
  let n = self.scheduled.length()
  self.scheduled.clear()
  n
}

///|
pub impl PushDriver for MemoryPushDriver with fn list_pending_scheduled(self) {
  self.scheduled.copy()
}

///|
/// Schedules (or replaces by id) a local notification.
pub fn PushHost::schedule_local(
  self : PushHost,
  spec : ScheduledNotificationSpec,
) -> Result[Unit, String] {
  self.driver.schedule_local(spec)
}

///|
/// Cancels a pending scheduled notification by id.
pub fn PushHost::cancel_scheduled(self : PushHost, id : String) -> Bool {
  self.driver.cancel_scheduled(id)
}

///|
/// Cancels all pending scheduled notifications and returns the number removed.
pub fn PushHost::cancel_all_scheduled(self : PushHost) -> Int32 {
  self.driver.cancel_all_scheduled()
}

///|
/// Lists pending scheduled notifications.
pub fn PushHost::list_pending_scheduled(
  self : PushHost,
) -> Array[ScheduledNotificationSpec] {
  self.driver.list_pending_scheduled()
}
