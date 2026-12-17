///|
/// Legacy driver implementing only the original 5 `PushDriver` methods to verify
/// that defaulted scheduling methods compile without breaking old drivers.
struct LegacyOnlyPushDriver {
  ready : Bool
}

///|
impl @push.PushDriver for LegacyOnlyPushDriver with fn is_supported(self) {
  self.ready
}

///|
impl @push.PushDriver for LegacyOnlyPushDriver with fn register_channel(
  _self,
  _spec,
) {
  true
}

///|
impl @push.PushDriver for LegacyOnlyPushDriver with fn request_token(
  _self,
  on_token,
) {
  on_token(Ok("legacy"))
}

///|
impl @push.PushDriver for LegacyOnlyPushDriver with fn on_message(_self, _cb) {

}

///|
impl @push.PushDriver for LegacyOnlyPushDriver with fn deliver_local(
  _self,
  _msg,
) {
  true
}

///|
fn after(
  id : String,
  secs : Int64,
  repeats : Bool,
) -> @push.ScheduledNotificationSpec {
  @push.ScheduledNotificationSpec::new(
    id,
    "Reminder",
    "Stand up",
    @push.LocalNotifyTrigger::AfterSeconds(secs, repeats),
  )
}

///|
test "PushHost schedule, replace, list, cancel" {
  let drv = @push.MemoryPushDriver::new()
  let host = @push.PushHost::new(drv)
  assert_eq(host.schedule_local(after("a", 30L, false)), Ok(()))
  assert_eq(host.schedule_local(after("b", 3600L, true)), Ok(()))
  assert_eq(drv.scheduled_count(), 2)

  // Same id replaces in place.
  let replaced = @push.ScheduledNotificationSpec::new(
    "a",
    "New title",
    "New body",
    @push.LocalNotifyTrigger::AfterSeconds(90L, false),
    sound_name=Some("ping.caf"),
    badge=Some(3),
    persist_across_reboot=false,
  )
  assert_eq(host.schedule_local(replaced), Ok(()))
  let pending = host.list_pending_scheduled()
  assert_eq(pending.length(), 2)
  assert_eq(pending[0], replaced)
  assert_eq(pending[1].id, "b")

  assert_true(host.cancel_scheduled("a"))
  assert_false(host.cancel_scheduled("a"))
  assert_eq(host.schedule_local(after("c", 10L, false)), Ok(()))
  assert_eq(host.cancel_all_scheduled(), 2)
  assert_eq(host.cancel_all_scheduled(), 0)
  assert_eq(host.list_pending_scheduled().length(), 0)
}

///|
test "Scheduled trigger validation" {
  let drv = @push.MemoryPushDriver::new()
  let host = @push.PushHost::new(drv)
  assert_true(host.schedule_local(after("", 30L, false)) is Err(_))
  assert_true(host.schedule_local(after("x", 0L, false)) is Err(_))
  assert_true(host.schedule_local(after("x", -5L, false)) is Err(_))
  assert_true(host.schedule_local(after("x", 59L, true)) is Err(_))
  assert_eq(host.schedule_local(after("x", 60L, true)), Ok(()))

  let cal = fn(
    year : Int32?,
    month : Int32?,
    day : Int32?,
    hour : Int32?,
    minute : Int32?,
    weekday : Int32?,
  ) {
    @push.ScheduledNotificationSpec::new(
      "cal",
      "t",
      "b",
      @push.LocalNotifyTrigger::CalendarMatch(
        year, month, day, hour, minute, weekday, true,
      ),
    )
  }
  assert_true(
    host.schedule_local(cal(None, None, None, None, None, None)) is Err(_),
  )
  assert_true(
    host.schedule_local(cal(None, Some(13), None, None, None, None)) is Err(_),
  )
  assert_true(
    host.schedule_local(cal(None, None, Some(0), None, None, None)) is Err(_),
  )
  assert_true(
    host.schedule_local(cal(None, None, None, Some(24), None, None)) is Err(_),
  )
  assert_true(
    host.schedule_local(cal(None, None, None, None, Some(60), None)) is Err(_),
  )
  assert_true(
    host.schedule_local(cal(None, None, None, None, None, Some(8))) is Err(_),
  )
  assert_true(
    host.schedule_local(cal(Some(1900), None, None, None, None, None)) is Err(_),
  )
  // Daily at 08:30.
  assert_eq(
    host.schedule_local(cal(None, None, None, Some(8), Some(30), None)),
    Ok(()),
  )
  // Empty title and body is rejected.
  let blank = @push.ScheduledNotificationSpec::new(
    "blank",
    " ",
    "",
    @push.LocalNotifyTrigger::AfterSeconds(5L, false),
  )
  assert_true(host.schedule_local(blank) is Err(_))
  assert_true(
    @push.LocalNotifyTrigger::CalendarMatch(
      None,
      None,
      None,
      Some(8),
      None,
      Some(2),
      true,
    ).repeats(),
  )
}

///|
test "Scheduled fire, repeat semantics, and reboot persistence" {
  let drv = @push.MemoryPushDriver::new()
  let host = @push.PushHost::new(drv)
  let mut got = ""
  host.on_message(fn(m) { got = m.id })
  let once = @push.ScheduledNotificationSpec::new(
    "once",
    "One",
    "Shot",
    @push.LocalNotifyTrigger::AfterSeconds(5L, false),
    persist_across_reboot=false,
    payload_json="{\"k\":1}",
  )
  assert_eq(host.schedule_local(once), Ok(()))
  assert_eq(host.schedule_local(after("daily", 86400L, true)), Ok(()))

  match drv.simulate_scheduled_fire("once") {
    Some(m) => {
      assert_eq(m.payload_json, "{\"k\":1}")
      assert_eq(m.title, "One")
    }
    None => fail("expected fire")
  }
  assert_eq(got, "once")
  assert_eq(drv.scheduled_count(), 1)
  assert_true(drv.simulate_scheduled_fire("once") is None)

  // Repeating notification stays pending after firing.
  assert_true(drv.simulate_scheduled_fire("daily") is Some(_))
  assert_eq(drv.scheduled_count(), 1)
  assert_eq(drv.delivered_count(), 2)

  assert_eq(host.schedule_local(once), Ok(()))
  assert_eq(drv.simulate_reboot(), 1)
  assert_eq(host.list_pending_scheduled().map(fn(s) { s.id }), ["daily"])
}

///|
test "Unsupported memory push driver and legacy drivers keep compiling" {
  let off = @push.PushHost::new(@push.MemoryPushDriver::new(supported=false))
  assert_true(off.schedule_local(after("a", 30L, false)) is Err(_))

  let legacy : LegacyOnlyPushDriver = { ready: true, }
  let host = @push.PushHost::new_dyn(legacy)
  assert_true(host.is_supported())
  assert_true(host.schedule_local(after("a", 30L, false)) is Err(_))
  assert_false(host.cancel_scheduled("a"))
  assert_eq(host.cancel_all_scheduled(), 0)
  assert_eq(host.list_pending_scheduled().length(), 0)
}
