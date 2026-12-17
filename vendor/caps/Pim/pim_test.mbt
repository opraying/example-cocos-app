///|
struct MinimalPimDriver {
  tag : Int32
}

///|
impl @pim.PimDriver for MinimalPimDriver

///|
test "PimHost calendar CRUD, read-only guard, recurrence, and change callbacks" {
  let drv = @pim.MemoryPimDriver::new()
  let host = @pim.PimHost::new(drv)

  let mut change_count = 0
  host.on_calendar_changed(fn() { change_count += 1 })

  // Add a read-only holiday calendar alongside seeded primary calendar
  drv.add_calendar(
    @pim.CalendarInfo::new(
      "holidays",
      "US Holidays",
      color_hex=Some("#FF9F0A"),
      read_only=true,
      is_primary=false,
    ),
  )
  assert_eq(change_count, 1)

  match host.list_calendars() {
    Ok(cals) => {
      assert_eq(cals.length(), 2)
      assert_eq(cals[0].id, "primary")
      assert_true(cals[0].is_primary)
      assert_eq(cals[1].id, "holidays")
      assert_true(cals[1].read_only)
    }
    Err(e) => fail("unexpected list_calendars error: \{e}")
  }

  // Upserting into read-only calendar fails without firing change callback
  let ro_ev = @pim.CalendarEvent::new(
    calendar_id="holidays",
    "Blocked",
    1000L,
    2000L,
  )
  assert_true(host.upsert_event(ro_ev) is Err(_))
  assert_eq(change_count, 1)

  // Validation errors: empty title, end < start, invalid recurrence
  assert_true(
    host.upsert_event(@pim.CalendarEvent::new("   ", 1000L, 2000L)) is Err(_),
  )
  assert_true(
    host.upsert_event(@pim.CalendarEvent::new("Backwards", 3000L, 2000L))
    is Err(_),
  )
  assert_true(
    host.upsert_event(
      @pim.CalendarEvent::new(
        "BadRec",
        1000L,
        2000L,
        recurrence=Some(@pim.RecurrenceRule::new(@pim.Weekly, interval=0)),
      ),
    )
    is Err(_),
  )
  assert_true(
    host.upsert_event(
      @pim.CalendarEvent::new(
        "BadCount",
        1000L,
        2000L,
        recurrence=Some(@pim.RecurrenceRule::new(@pim.Daily, count=Some(0))),
      ),
    )
    is Err(_),
  )

  // Insert two events into default primary calendar (auto-generated IDs)
  let rec = @pim.RecurrenceRule::new(
    @pim.Weekly,
    interval=2,
    count=Some(10),
    until_ms=Some(1750000000000L),
  )
  let ev1 = match
    host.upsert_event(
      @pim.CalendarEvent::new(
        "Team Standup",
        notes=Some("Sync agenda"),
        location=Some("Room 4B"),
        2000L,
        3000L,
        recurrence=Some(rec),
      ),
    ) {
    Ok(e) => e
    Err(err) => fail("unexpected upsert_event error: \{err}")
  }
  assert_eq(ev1.calendar_id, "primary")
  assert_true(ev1.id != "")
  assert_eq(ev1.recurrence, Some(rec))
  assert_eq(change_count, 2)

  let ev2 = match
    host.upsert_event(
      @pim.CalendarEvent::new(
        id="evt-custom",
        "All-Day Offsite",
        1000L,
        5000L,
        all_day=true,
      ),
    ) {
    Ok(e) => e
    Err(err) => fail("unexpected upsert_event error: \{err}")
  }
  assert_eq(ev2.id, "evt-custom")
  assert_eq(drv.event_count(), 2)
  assert_eq(change_count, 3)

  // Query range overlap and deterministic start_ms ordering
  assert_true(host.query_events(5000L, 1000L) is Err(_))
  match host.query_events(1500L, 2500L) {
    Ok(events) => {
      assert_eq(events.length(), 2)
      assert_eq(events[0].id, "evt-custom")
      assert_eq(events[1].id, ev1.id)
    }
    Err(err) => fail("unexpected query_events error: \{err}")
  }
  match host.query_events(3500L, 4500L) {
    Ok(events) => {
      assert_eq(events.length(), 1)
      assert_eq(events[0].id, "evt-custom")
    }
    Err(err) => fail("unexpected query_events error: \{err}")
  }

  // Update existing event in-place
  let updated = match
    host.upsert_event({ ..ev1, title: "Updated Standup", end_ms: 3500L, }) {
    Ok(e) => e
    Err(err) => fail("unexpected update error: \{err}")
  }
  assert_eq(updated.id, ev1.id)
  assert_eq(updated.title, "Updated Standup")
  assert_eq(drv.event_count(), 2)
  assert_eq(change_count, 4)

  // Delete event fires change callback; deleting again returns Ok(false)
  assert_eq(host.delete_event(ev1.id), Ok(true))
  assert_eq(change_count, 5)
  assert_eq(host.delete_event(ev1.id), Ok(false))
  assert_eq(change_count, 5)
  assert_true(host.delete_event("") is Err(_))

  // Explicit simulated external change notification
  drv.emit_calendar_changed()
  assert_eq(change_count, 6)
}

///|
test "PimHost contacts search, lookup, update, and deletion" {
  let drv = @pim.MemoryPimDriver::new()
  let host = @pim.PimHost::new(drv)

  // Blank identity is rejected
  assert_true(host.upsert_contact(@pim.ContactRecord::new()) is Err(_))

  let ada = match
    host.upsert_contact(
      @pim.ContactRecord::new(
        given_name="Ada",
        family_name="Lovelace",
        organization=Some("Analytical Engines Ltd"),
        phones=[@pim.LabeledValue::new("work", "+44-20-5550101")],
        emails=[@pim.LabeledValue::new("work", "ada@engines.example")],
        addresses=[
          @pim.PostalAddress::new(
            label="office",
            street="12 St James Sq",
            city="London",
            region="Greater London",
            postal_code="SW1Y",
            country="UK",
          ),
        ],
        birthday_iso=Some("1815-12-10"),
        note=Some("First programmer"),
      ),
    ) {
    Ok(c) => c
    Err(err) => fail("unexpected upsert_contact error: \{err}")
  }
  assert_eq(ada.display_name(), "Ada Lovelace")

  let grace = match
    host.upsert_contact(
      @pim.ContactRecord::new(
        given_name="Grace",
        family_name="Hopper",
        organization=Some("US Navy"),
        emails=[@pim.LabeledValue::new("work", "grace@cobol.example")],
      ),
    ) {
    Ok(c) => c
    Err(err) => fail("unexpected upsert_contact error: \{err}")
  }
  assert_eq(drv.contact_count(), 2)

  // Lookup by id
  assert_eq(host.get_contact(ada.id), Ok(Some(ada)))
  assert_eq(host.get_contact("missing-id"), Ok(None))
  assert_true(host.get_contact(" ") is Err(_))

  // Case-insensitive search across name, email, city, and empty query
  match host.search_contacts("") {
    Ok(all) => assert_eq(all.length(), 2)
    Err(e) => fail("unexpected search error: \{e}")
  }
  match host.search_contacts("LOVELACE") {
    Ok(found) => {
      assert_eq(found.length(), 1)
      assert_eq(found[0].id, ada.id)
    }
    Err(e) => fail("unexpected search error: \{e}")
  }
  match host.search_contacts("london") {
    Ok(found) => {
      assert_eq(found.length(), 1)
      assert_eq(found[0].id, ada.id)
    }
    Err(e) => fail("unexpected search error: \{e}")
  }
  match host.search_contacts("cobol.example") {
    Ok(found) => {
      assert_eq(found.length(), 1)
      assert_eq(found[0].id, grace.id)
    }
    Err(e) => fail("unexpected search error: \{e}")
  }

  // Delete contact
  assert_eq(host.delete_contact(grace.id), Ok(true))
  assert_eq(host.delete_contact(grace.id), Ok(false))
  assert_eq(drv.contact_count(), 1)
}

///|
test "PimHost reminders creation, filtering, and completion transitions" {
  let drv = @pim.MemoryPimDriver::new()
  let host = @pim.PimHost::new(drv)

  assert_true(host.upsert_reminder(@pim.ReminderItem::new("")) is Err(_))

  let r1 = match
    host.upsert_reminder(
      @pim.ReminderItem::new(
        "Renew passport",
        notes=Some("Bring 2 photos"),
        due_ms=Some(1720000000000L),
        priority=1,
      ),
    ) {
    Ok(r) => r
    Err(e) => fail("unexpected upsert_reminder error: \{e}")
  }
  let r2 = match
    host.upsert_reminder(
      @pim.ReminderItem::new("Buy groceries", completed=true, priority=5),
    ) {
    Ok(r) => r
    Err(e) => fail("unexpected upsert_reminder error: \{e}")
  }
  assert_eq(drv.reminder_count(), 2)

  // Exclude completed vs include completed
  match host.list_reminders(false) {
    Ok(active) => {
      assert_eq(active.length(), 1)
      assert_eq(active[0].id, r1.id)
    }
    Err(e) => fail("unexpected list_reminders error: \{e}")
  }
  match host.list_reminders(true) {
    Ok(all) => assert_eq(all.length(), 2)
    Err(e) => fail("unexpected list_reminders error: \{e}")
  }

  // Complete r1 and reopen r2
  match host.complete_reminder(r1.id, true) {
    Ok(updated) => assert_true(updated.completed)
    Err(e) => fail("unexpected complete_reminder error: \{e}")
  }
  match host.complete_reminder(r2.id, false) {
    Ok(updated) => assert_false(updated.completed)
    Err(e) => fail("unexpected complete_reminder error: \{e}")
  }
  match host.list_reminders(false) {
    Ok(active) => {
      assert_eq(active.length(), 1)
      assert_eq(active[0].id, r2.id)
    }
    Err(e) => fail("unexpected list_reminders error: \{e}")
  }

  // Missing reminder and unavailable driver
  assert_true(host.complete_reminder("no-such-id", true) is Err(_))
  drv.set_available(false)
  assert_true(host.list_calendars() is Err(_))
  assert_true(host.search_contacts("") is Err(_))
  assert_true(host.list_reminders(true) is Err(_))
}

///|
test "PimDriver defaults, JSON roundtrip, and PimHost::dispatch_op" {
  let minimal : MinimalPimDriver = { tag: 7, }
  let min_host = @pim.PimHost::new_dyn(minimal)
  assert_eq(minimal.tag, 7)
  assert_true(min_host.list_calendars() is Err(_))
  assert_true(min_host.query_events(0L, 100L) is Err(_))
  assert_true(
    min_host.upsert_event(@pim.CalendarEvent::new("X", 0L, 10L)) is Err(_),
  )
  assert_true(min_host.delete_event("x") is Err(_))
  min_host.on_calendar_changed(fn() { () })
  assert_true(min_host.search_contacts("a") is Err(_))
  assert_true(min_host.get_contact("c1") is Err(_))
  assert_true(
    min_host.upsert_contact(@pim.ContactRecord::new(given_name="A")) is Err(_),
  )
  assert_true(min_host.delete_contact("c1") is Err(_))
  assert_true(min_host.list_reminders(false) is Err(_))
  assert_true(
    min_host.upsert_reminder(@pim.ReminderItem::new("Task")) is Err(_),
  )
  assert_true(min_host.complete_reminder("r1", true) is Err(_))

  // JSON roundtrip for RecurrenceFreq variants and structs
  let freqs = [@pim.Daily, @pim.Weekly, @pim.Monthly, @pim.Yearly]
  for f in freqs {
    assert_eq(@pim.RecurrenceFreq::from_wire_name(f.wire_name()), Some(f))
  }
  let cal = @pim.CalendarInfo::new(
    "c1",
    "Work",
    color_hex=Some("#112233"),
    read_only=false,
    is_primary=true,
  )
  assert_eq(@pim.CalendarInfo::from_json(cal.to_json()), Ok(cal))

  // dispatch_op end-to-end
  let drv = @pim.MemoryPimDriver::new()
  let host = @pim.PimHost::new(drv)

  let cals_res = host.dispatch_op("list_calendars", "")
  assert_true(cals_res.contains("\"ok\":true"))
  assert_true(cals_res.contains("\"primary\""))

  let ev_res = host.dispatch_op(
    "upsert_event", "{\"id\":\"e1\",\"title\":\"Demo\",\"start_ms\":100,\"end_ms\":200,\"recurrence\":{\"freq\":\"monthly\",\"interval\":1}}",
  )
  assert_true(ev_res.contains("\"ok\":true"))
  assert_true(ev_res.contains("\"Demo\""))

  let q_res = host.dispatch_op(
    "queryEvents", "{\"start_ms\":50,\"end_ms\":250}",
  )
  assert_true(q_res.contains("\"ok\":true"))
  assert_true(q_res.contains("\"e1\""))

  let del_ev_res = host.dispatch_op("delete_event", "{\"id\":\"e1\"}")
  assert_true(del_ev_res.contains("\"deleted\":true"))

  let c_res = host.dispatch_op(
    "upsert_contact", "{\"id\":\"c1\",\"given_name\":\"Alan\",\"family_name\":\"Turing\",\"emails\":[{\"label\":\"work\",\"value\":\"alan@bletchley.example\"}]}",
  )
  assert_true(c_res.contains("\"ok\":true"))
  assert_true(c_res.contains("\"Turing\""))

  let sc_res = host.dispatch_op("search_contacts", "{\"query\":\"turing\"}")
  assert_true(sc_res.contains("\"c1\""))

  let gc_res = host.dispatch_op("getContact", "{\"id\":\"c1\"}")
  assert_true(gc_res.contains("\"alan@bletchley.example\""))

  let dc_res = host.dispatch_op("delete_contact", "{\"id\":\"c1\"}")
  assert_true(dc_res.contains("\"deleted\":true"))

  let r_res = host.dispatch_op(
    "upsert_reminder", "{\"id\":\"r1\",\"title\":\"Ship Wave 4\",\"priority\":2}",
  )
  assert_true(r_res.contains("\"ok\":true"))
  assert_true(r_res.contains("\"Ship Wave 4\""))

  let cr_res = host.dispatch_op(
    "complete_reminder", "{\"id\":\"r1\",\"completed\":true}",
  )
  assert_true(cr_res.contains("\"completed\":true"))

  let lr_open = host.dispatch_op(
    "list_reminders", "{\"include_completed\":false}",
  )
  assert_true(lr_open.contains("\"reminders\":[]"))
  let lr_all = host.dispatch_op("listReminders", "{\"include_completed\":true}")
  assert_true(lr_all.contains("\"r1\""))

  // Error handling in dispatch_op
  assert_true(host.dispatch_op("unknown_op", "{}").contains("\"ok\":false"))
  assert_true(
    host.dispatch_op("list_calendars", "{not json").contains("\"ok\":false"),
  )
  assert_true(host.dispatch_op("delete_event", "{}").contains("\"ok\":false"))
}
