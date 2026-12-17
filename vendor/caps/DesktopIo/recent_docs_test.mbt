///|
test "NoopRecentDocsDriver reports honest unsupported responses" {
  let host = @desktop_io.RecentDocsHost::new(
    @desktop_io.NoopRecentDocsDriver::new(),
  )
  assert_eq(host.is_supported(), false)
  let entry = @desktop_io.RecentDocumentEntry::new(
    "/Users/alice/report.pdf",
    display_name="report.pdf",
    mime_type=Some("application/pdf"),
    last_opened_ms=1700000000000L,
  )
  assert_eq(host.add_recent(entry), false)
  assert_eq(host.list_recent(10), [])
  assert_eq(host.clear_recent(), false)
}

///|
test "MemoryRecentDocsDriver deduplicates by path, preserves MRU order, and caps capacity" {
  let drv = @desktop_io.MemoryRecentDocsDriver::new(max_entries=3)
  let host = @desktop_io.RecentDocsHost::new(drv)

  assert_eq(host.is_supported(), true)
  assert_eq(drv.max_entries(), 3)

  let a = @desktop_io.RecentDocumentEntry::new(
    "/docs/a.md",
    mime_type=Some("text/markdown"),
    last_opened_ms=100L,
  )
  let b = @desktop_io.RecentDocumentEntry::new(
    "/docs/b.md",
    last_opened_ms=200L,
  )
  let c = @desktop_io.RecentDocumentEntry::new(
    "/docs/c.md",
    last_opened_ms=300L,
  )
  let d = @desktop_io.RecentDocumentEntry::new(
    "/docs/d.md",
    last_opened_ms=400L,
  )

  // Basename auto-derived when display_name omitted
  assert_eq(a.display_name, "a.md")

  assert_eq(host.add_recent(a), true)
  assert_eq(host.add_recent(b), true)
  assert_eq(host.add_recent(c), true)
  assert_eq(host.list_recent(10), [c, b, a])

  // Re-adding "/docs/a.md" with updated metadata moves it to front without duplicating
  let a2 = @desktop_io.RecentDocumentEntry::new(
    "/docs/a.md",
    display_name="A Updated",
    mime_type=Some("text/markdown"),
    last_opened_ms=350L,
  )
  assert_eq(host.add_recent(a2), true)
  assert_eq(drv.len(), 3)
  assert_eq(host.list_recent(10), [a2, c, b])

  // Adding a 4th distinct path evicts oldest ("/docs/b.md")
  assert_eq(host.add_recent(d), true)
  assert_eq(drv.len(), 3)
  assert_eq(host.list_recent(10), [d, a2, c])

  // Limit truncation and non-positive limit handling
  assert_eq(host.list_recent(2), [d, a2])
  assert_eq(host.list_recent(0), [])
  assert_eq(host.list_recent(-5), [])

  // Reject invalid paths
  assert_eq(host.add_recent(@desktop_io.RecentDocumentEntry::new("   ")), false)
  assert_eq(
    host.add_recent(@desktop_io.RecentDocumentEntry::new("/bad\u0000path")),
    false,
  )

  // Clear empties list
  assert_eq(host.clear_recent(), true)
  assert_eq(host.list_recent(10), [])
  assert_eq(drv.len(), 0)
}

///|
test "RecentDocsHost::dispatch_op JSON roundtrip" {
  let host = @desktop_io.RecentDocsHost::new(
    @desktop_io.MemoryRecentDocsDriver::new(max_entries=5),
  )

  let r_sup = host.dispatch_op("is_supported", "{}")
  assert_true(r_sup.contains("\"ok\":true"))
  assert_true(r_sup.contains("\"supported\":true"))

  let r_add1 = host.dispatch_op(
    "add_recent", "{\"path\":\"/work/spec.md\",\"display_name\":\"Spec\",\"mime_type\":\"text/markdown\",\"last_opened_ms\":1000}",
  )
  assert_true(r_add1.contains("\"ok\":true"))
  assert_true(r_add1.contains("\"added\":true"))

  let r_add2 = host.dispatch_op(
    "addRecent", "{\"path\":\"/work/design.fig\",\"last_opened_ms\":2000}",
  )
  assert_true(r_add2.contains("\"added\":true"))

  let r_list = host.dispatch_op("list_recent", "{\"limit\":1}")
  assert_true(r_list.contains("\"ok\":true"))
  assert_true(r_list.contains("\"/work/design.fig\""))
  assert_true(!r_list.contains("\"/work/spec.md\""))

  let r_clear = host.dispatch_op("clear_recent", "{}")
  assert_true(r_clear.contains("\"cleared\":true"))

  let r_empty = host.dispatch_op("list_recent", "{}")
  assert_true(r_empty.contains("\"entries\":[]"))

  // Short aliases matching guest/core ecosystem.recent_docs (`add`, `list`, `clear`)
  let r_short_add = host.dispatch_op(
    "add", "{\"path\":\"/work/notes.txt\",\"display_name\":\"Notes\",\"last_opened_ms\":3000}",
  )
  assert_true(r_short_add.contains("\"ok\":true"))
  assert_true(r_short_add.contains("\"added\":true"))

  let r_short_list = host.dispatch_op("list", "{\"limit\":5}")
  assert_true(r_short_list.contains("\"ok\":true"))
  assert_true(r_short_list.contains("\"/work/notes.txt\""))

  let r_short_clear = host.dispatch_op("clear", "{}")
  assert_true(r_short_clear.contains("\"ok\":true"))
  assert_true(r_short_clear.contains("\"cleared\":true"))

  let r_short_empty = host.dispatch_op("list", "{}")
  assert_true(r_short_empty.contains("\"entries\":[]"))

  let r_bad = host.dispatch_op("add_recent", "{}")
  assert_true(r_bad.contains("\"ok\":false"))

  let r_unk = host.dispatch_op("unknown_op", "{}")
  assert_true(r_unk.contains("\"ok\":false"))
}
