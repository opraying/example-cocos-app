///|
struct LegacyCompanionDriver {}

///|
impl @companion.CompanionDriver for LegacyCompanionDriver

///|
test "UnsupportedCompanionDriver and default trait methods return honest unsupported results" {
  let host = @companion.CompanionHost::new(
    @companion.UnsupportedCompanionDriver::new(),
  )
  let legacy_host = @companion.CompanionHost::new_dyn(LegacyCompanionDriver::{ })

  for h in [host, legacy_host] {
    assert_eq(
      h.status(),
      @companion.CompanionStatus::new(
        supported=false,
        paired=false,
        companion_app_installed=false,
        reachable=false,
      ),
    )
    assert_eq(
      h.send_message("hello", wants_reply=true),
      Err("companion sync unsupported on this platform"),
    )
    assert_eq(
      h.reply_to_message("msg-1", "hi"),
      Err("companion sync unsupported on this platform"),
    )
    assert_eq(
      h.queue_user_info("{\"step\":1}"),
      Err("companion sync unsupported on this platform"),
    )
    assert_eq(h.drain_user_info(), [])
    assert_eq(
      h.set_application_context("{\"theme\":\"dark\"}"),
      Err("companion sync unsupported on this platform"),
    )
    assert_eq(h.get_application_context(), "")
    assert_eq(
      h.transfer_file("/tmp/run.gpx"),
      Err("companion sync unsupported on this platform"),
    )
    assert_eq(h.drain_messages(), [])
    assert_eq(h.drain_files(), [])
    assert_eq(h.on_message(fn(_m) { () }), -1)
    assert_eq(h.on_reply(fn(_id, _r) { () }), -1)
    assert_eq(h.on_application_context(fn(_c) { () }), -1)
    assert_eq(h.on_file_received(fn(_f) { () }), -1)
    assert_eq(h.on_reachability_change(fn(_s) { () }), -1)
    h.off_message(1)
    h.off_reply(1)
    h.off_application_context(1)
    h.off_file_received(1)
    h.off_reachability_change(1)
  }
}

///|
test "Paired phone <-> watch messaging, replies, and listener unsubscribe" {
  let (phone_drv, watch_drv) = @companion.MemoryCompanionDriver::new_paired()
  let phone = @companion.CompanionHost::new(phone_drv)
  let watch = @companion.CompanionHost::new(watch_drv)

  let watch_seen : Array[@companion.CompanionMessage] = []
  let watch_sub = watch.on_message(fn(m) { watch_seen.push(m) })
  assert_true(watch_sub > 0)

  let phone_replies : Array[(String, String)] = []
  let reply_sub = phone.on_reply(fn(id, text) { phone_replies.push((id, text)) })
  assert_true(reply_sub > 0)

  // Phone sends interactive message wanting a reply
  let msg_id = match phone.send_message("start_workout", wants_reply=true) {
    Ok(id) => id
    Err(e) => fail("expected Ok message_id, got Err(\{e})")
  }
  assert_eq(watch_seen.length(), 1)
  assert_eq(watch_seen[0].id, msg_id)
  assert_eq(watch_seen[0].text, "start_workout")
  assert_eq(watch_seen[0].wants_reply, true)

  // Draining watch inbox returns the message once and clears the queue
  let drained = watch.drain_messages()
  assert_eq(drained.length(), 1)
  assert_eq(drained[0].id, msg_id)
  assert_eq(watch.drain_messages(), [])

  // Watch replies to phone
  assert_eq(watch.reply_to_message(msg_id, "workout_started"), Ok(()))
  assert_eq(phone_replies, [(msg_id, "workout_started")])
  assert_eq(phone_drv.received_replies(), [(msg_id, "workout_started")])
  assert_eq(watch_drv.sent_replies(), [(msg_id, "workout_started")])

  // Duplicate reply to the same message is rejected
  assert_true(watch.reply_to_message(msg_id, "again") is Err(_))

  // Unsubscribing stops further notifications
  watch.off_message(watch_sub)
  phone.off_reply(reply_sub)
  let msg2 = match phone.send_message("pause", wants_reply=false) {
    Ok(id) => id
    Err(e) => fail("unexpected error: \{e}")
  }
  assert_eq(watch_seen.length(), 1)
  let drained2 = watch.drain_messages()
  assert_eq(drained2.length(), 1)
  assert_eq(drained2[0].id, msg2)
  // Message with wants_reply=false cannot be replied to
  assert_true(watch.reply_to_message(msg2, "nope") is Err(_))
}

///|
test "Application context sync, FIFO userInfo queue, file transfer, and offline reachability" {
  let (phone_drv, watch_drv) = @companion.MemoryCompanionDriver::new_paired()
  let phone = @companion.CompanionHost::new(phone_drv)
  let watch = @companion.CompanionHost::new(watch_drv)

  let ctx_updates : Array[String] = []
  let ctx_sub = watch.on_application_context(fn(c) { ctx_updates.push(c) })
  let files_seen : Array[@companion.CompanionTransferredFile] = []
  let file_sub = watch.on_file_received(fn(f) { files_seen.push(f) })
  let status_seen : Array[@companion.CompanionStatus] = []
  let status_sub = phone.on_reachability_change(fn(s) { status_seen.push(s) })

  // Mark phone unreachable (watch screen off / out of immediate range)
  let offline = @companion.CompanionStatus::new(
    supported=true,
    paired=true,
    companion_app_installed=true,
    reachable=false,
  )
  phone_drv.set_status(offline)
  assert_eq(status_seen, [offline])
  assert_eq(phone.status(), offline)

  // Live send_message fails when unreachable, while background channels still work
  assert_true(phone.send_message("ping") is Err(_))

  // Latest-wins applicationContext syncs even when unreachable
  assert_eq(
    phone.set_application_context("{\"unit\":\"metric\",\"v\":1}"),
    Ok(()),
  )
  assert_eq(
    phone.set_application_context("{\"unit\":\"imperial\",\"v\":2}"),
    Ok(()),
  )
  assert_eq(watch.get_application_context(), "{\"unit\":\"imperial\",\"v\":2}")
  assert_eq(
    phone_drv.sent_application_context(),
    "{\"unit\":\"imperial\",\"v\":2}",
  )
  assert_eq(ctx_updates, [
    "{\"unit\":\"metric\",\"v\":1}", "{\"unit\":\"imperial\",\"v\":2}",
  ])

  // FIFO userInfo queue preserves order
  assert_eq(phone.queue_user_info("{\"seq\":1}"), Ok(()))
  assert_eq(phone.queue_user_info("{\"seq\":2}"), Ok(()))
  assert_eq(phone_drv.sent_user_info(), ["{\"seq\":1}", "{\"seq\":2}"])
  assert_eq(watch.drain_user_info(), ["{\"seq\":1}", "{\"seq\":2}"])
  assert_eq(watch.drain_user_info(), [])

  // Background file transfer succeeds while unreachable and validates empty path
  assert_true(phone.transfer_file("   ") is Err(_))
  assert_eq(
    phone.transfer_file(
      "/var/mobile/workouts/run42.gpx",
      metadata_json="{\"distance_m\":5000}",
    ),
    Ok(()),
  )
  assert_eq(files_seen.length(), 1)
  assert_eq(files_seen[0].path, "/var/mobile/workouts/run42.gpx")
  assert_eq(files_seen[0].metadata_json, "{\"distance_m\":5000}")
  assert_eq(phone_drv.sent_files().length(), 1)
  let drained_files = watch.drain_files()
  assert_eq(drained_files.length(), 1)
  assert_eq(drained_files[0].path, "/var/mobile/workouts/run42.gpx")
  assert_eq(watch.drain_files(), [])

  watch.off_application_context(ctx_sub)
  watch.off_file_received(file_sub)
  phone.off_reachability_change(status_sub)
}

///|
test "CompanionHost::dispatch_op full wire contract roundtrip" {
  let (phone_drv, watch_drv) = @companion.MemoryCompanionDriver::new_paired()
  let phone = @companion.CompanionHost::new(phone_drv)
  let watch = @companion.CompanionHost::new(watch_drv)

  let r_status = phone.dispatch_op("status", "{}")
  assert_true(r_status.contains("\"ok\":true"))
  assert_true(r_status.contains("\"supported\":true"))
  assert_true(r_status.contains("\"reachable\":true"))

  let r_send = phone.dispatch_op(
    "send_message", "{\"text\":\"hello watch\",\"wants_reply\":true}",
  )
  assert_true(r_send.contains("\"ok\":true"))
  assert_true(r_send.contains("\"message_id\":\"msg-1\""))

  let r_drain_msgs = watch.dispatch_op("drain_messages", "{}")
  assert_true(r_drain_msgs.contains("\"ok\":true"))
  assert_true(r_drain_msgs.contains("\"text\":\"hello watch\""))
  assert_true(r_drain_msgs.contains("\"wants_reply\":true"))

  let r_reply = watch.dispatch_op(
    "reply_to_message", "{\"message_id\":\"msg-1\",\"reply\":\"hello phone\"}",
  )
  assert_true(r_reply.contains("\"ok\":true"))
  assert_eq(phone_drv.received_replies(), [("msg-1", "hello phone")])

  let r_ui = phone.dispatch_op(
    "queue_user_info", "{\"payload_json\":\"{\\\"k\\\":\\\"v\\\"}\"}",
  )
  assert_true(r_ui.contains("\"ok\":true"))
  let r_drain_ui = watch.dispatch_op("drain_user_info", "{}")
  assert_true(r_drain_ui.contains("\"ok\":true"))
  assert_true(r_drain_ui.contains("user_info"))

  let r_set_ctx = phone.dispatch_op(
    "set_application_context", "{\"context_json\":\"{\\\"mode\\\":\\\"pace\\\"}\"}",
  )
  assert_true(r_set_ctx.contains("\"ok\":true"))
  let r_get_ctx = watch.dispatch_op("get_application_context", "{}")
  assert_true(r_get_ctx.contains("\"ok\":true"))
  assert_true(r_get_ctx.contains("pace"))

  let r_xfer = phone.dispatch_op(
    "transfer_file", "{\"path\":\"/data/track.bin\",\"metadata_json\":\"{\\\"size\\\":128}\"}",
  )
  assert_true(r_xfer.contains("\"ok\":true"))
  let r_drain_files = watch.dispatch_op("drain_files", "{}")
  assert_true(r_drain_files.contains("\"ok\":true"))
  assert_true(r_drain_files.contains("/data/track.bin"))

  // Error cases
  let r_unknown = phone.dispatch_op("bogus_op", "{}")
  assert_true(r_unknown.contains("\"ok\":false"))
  let r_bad_json = phone.dispatch_op("status", "{bad")
  assert_true(r_bad_json.contains("\"ok\":false"))
  let r_missing = phone.dispatch_op("send_message", "{}")
  assert_true(r_missing.contains("\"ok\":false"))
}
