///|
test "CloudSyncHost KVS, external change listener, and cloud availability" {
  let drv = @cloud_sync.MemoryCloudSyncDriver::new()
  let host = @cloud_sync.CloudSyncHost::new(drv)
  assert_true(host.is_cloud_available())

  assert_false(host.kv_set("", "bad"))
  assert_true(host.kv_set("theme", "dark"))
  assert_true(host.kv_set("font_size", "14"))
  assert_eq(host.kv_get("theme"), Some("dark"))
  assert_eq(host.kv_keys(), ["font_size", "theme"])

  let mut last_changed : Array[String] = []
  host.on_external_change(fn(keys) { last_changed = keys })
  let updates : Map[String, String?] = Map([
    ("theme", Some("light")),
    ("font_size", None),
  ])
  drv.simulate_external_kv_change(updates)
  assert_eq(last_changed, ["font_size", "theme"])
  assert_eq(host.kv_get("theme"), Some("light"))
  assert_eq(host.kv_get("font_size"), None)
  assert_true(host.kv_remove("theme"))
  assert_false(host.kv_remove("theme"))

  drv.set_available(false)
  assert_false(host.is_cloud_available())
  assert_false(host.kv_set("k", "v"))
  assert_eq(host.kv_get("k"), None)
  assert_eq(host.kv_keys().length(), 0)
}

///|
test "CloudSyncHost documents CRUD and path traversal protection" {
  let drv = @cloud_sync.MemoryCloudSyncDriver::new()
  let host = @cloud_sync.CloudSyncHost::new(drv)

  assert_true(host.write_doc("../escape.txt", b"no") is Err(_))
  assert_true(host.write_doc("/abs/path.txt", b"no") is Err(_))
  assert_true(host.write_doc("", b"no") is Err(_))

  assert_true(host.write_doc("notes/todo.md", b"- ship caps") is Ok(_))
  assert_true(host.write_doc("alpha.json", b"{}") is Ok(_))
  assert_eq(host.list_docs(), ["alpha.json", "notes/todo.md"])

  match host.read_doc("notes/todo.md") {
    Ok(data) => assert_eq(data, b"- ship caps")
    Err(e) => fail("unexpected error: \{e}")
  }
  assert_true(host.delete_doc("alpha.json"))
  assert_false(host.delete_doc("alpha.json"))
  assert_true(host.read_doc("alpha.json") is Err(_))
}

///|
test "CloudSyncHost Handoff, store review, and incoming share target" {
  let drv = @cloud_sync.MemoryCloudSyncDriver::new()
  let host = @cloud_sync.CloudSyncHost::new_dyn(drv)

  assert_false(
    host.set_handoff({
      activity_type: "",
      title: "Invalid",
      webpage_url: None,
      user_info_json: "{}",
    }),
  )
  let act : @cloud_sync.HandoffActivity = {
    activity_type: "dev.example.view-document",
    title: "Roadmap.md",
    webpage_url: Some("https://example.com/docs/roadmap"),
    user_info_json: "{\"docId\":\"42\"}",
  }
  assert_true(host.set_handoff(act))
  assert_eq(drv.current_handoff(), Some(act))

  let mut continued : String = ""
  host.on_continue_handoff(fn(a) { continued = a.title })
  drv.simulate_continue_handoff(act)
  assert_eq(continued, "Roadmap.md")

  host.clear_handoff()
  assert_eq(drv.current_handoff(), None)

  assert_true(host.request_store_review())
  assert_true(host.request_store_review())
  assert_eq(drv.review_request_count(), 2)

  let received : Array[@cloud_sync.IncomingSharedItem] = []
  host.on_incoming_share(fn(item) { received.push(item) })
  let shared_url : @cloud_sync.IncomingSharedItem = {
    kind: @cloud_sync.SharedItemKind::Url,
    value: "https://moonbitlang.com",
    mime_type: "text/uri-list",
    bytes: b"",
  }
  let shared_file : @cloud_sync.IncomingSharedItem = {
    kind: @cloud_sync.SharedItemKind::File,
    value: "clip.png",
    mime_type: "image/png",
    bytes: b"\x89PNG",
  }
  drv.push_incoming_share(shared_url)
  drv.push_incoming_share(shared_file)
  assert_eq(received.length(), 2)
  assert_eq(received[0].kind, @cloud_sync.SharedItemKind::Url)

  let drained = host.drain_incoming_shares()
  assert_eq(drained.length(), 2)
  assert_eq(drained[1].bytes, b"\x89PNG")
  assert_eq(host.drain_incoming_shares().length(), 0)
}
