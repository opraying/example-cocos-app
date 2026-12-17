///|
test "DocumentManager dirty/clean transitions, undo-to-clean, and chrome callbacks" {
  let chrome_events : Array[@desktop_io.DocumentChromeUpdate] = []
  let mgr = @desktop_io.DocumentManager::new(
    on_chrome_update=Some(fn(ev) { chrome_events.push(ev) }),
  )
  let opened = mgr.open_document(
    "doc-1",
    path=Some("/tmp/notes.md"),
    title="notes.md",
    content="hello world",
    timestamp_ms=1000L,
  )
  assert_eq(opened.dirty, false)
  assert_eq(opened.path, Some("/tmp/notes.md"))
  assert_eq(mgr.has_dirty_documents(), false)
  assert_eq(chrome_events.length(), 1)
  assert_eq(chrome_events[0].edited, false)
  assert_eq(chrome_events[0].represented_path, Some("/tmp/notes.md"))
  // Modify content -> dirty becomes true, chrome callback fires
  let mod1 = match
    mgr.mark_modified("doc-1", "hello world!", timestamp_ms=1100L) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(mod1.dirty, true)
  assert_eq(mgr.has_dirty_documents(), true)
  assert_eq(mgr.dirty_document_ids(), ["doc-1"])
  assert_eq(chrome_events.length(), 2)
  assert_eq(chrome_events[1].edited, true)
  // Second modification while already dirty does not spam chrome callback
  ignore(mgr.mark_modified("doc-1", "hello world!!", timestamp_ms=1200L))
  assert_eq(chrome_events.length(), 2)
  // Undo back to exact saved content flips dirty back to false and notifies chrome
  let reverted = match
    mgr.mark_modified("doc-1", "hello world", timestamp_ms=1300L) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(reverted.dirty, false)
  assert_eq(mgr.has_dirty_documents(), false)
  assert_eq(chrome_events.length(), 3)
  assert_eq(chrome_events[2].edited, false)
  // Modify again and save to a new path -> proxy icon updates & dirty clears
  ignore(mgr.mark_modified("doc-1", "updated body", timestamp_ms=1400L))
  let saved = match
    mgr.mark_saved(
      "doc-1",
      "updated body",
      path=Some("/tmp/notes-v2.md"),
      title=Some("notes-v2.md"),
      timestamp_ms=1500L,
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(saved.dirty, false)
  assert_eq(saved.path, Some("/tmp/notes-v2.md"))
  assert_eq(
    saved.last_saved_hash,
    @desktop_io.document_content_hash("updated body"),
  )
  assert_eq(chrome_events.length(), 5)
  assert_eq(chrome_events[4].represented_path, Some("/tmp/notes-v2.md"))
  assert_eq(chrome_events[4].edited, false)
}

///|
test "DocumentManager external modification conflict detection and resolution" {
  let mgr = @desktop_io.DocumentManager::new()
  ignore(
    mgr.open_document(
      "doc-2",
      path=Some("/tmp/spec.md"),
      title="spec.md",
      content="v1",
      timestamp_ms=10L,
    ),
  )
  // Same content on disk -> no conflict
  assert_eq(mgr.detect_external_conflict("doc-2", "v1"), Ok(None))
  // Local edit + external change -> conflict flagged with local_dirty=true
  ignore(mgr.mark_modified("doc-2", "v1-local", timestamp_ms=20L))
  let conflict = match mgr.detect_external_conflict("doc-2", "v2-external") {
    Ok(Some(c)) => c
    _ => fail("expected conflict")
  }
  assert_eq(conflict.doc_id, "doc-2")
  assert_eq(conflict.path, "/tmp/spec.md")
  assert_eq(conflict.local_dirty, true)
  assert_eq(conflict.expected_hash, @desktop_io.document_content_hash("v1"))
  assert_eq(
    conflict.external_hash,
    @desktop_io.document_content_hash("v2-external"),
  )
  // Resolve by reloading external content
  let reloaded = match
    mgr.resolve_conflict(
      "doc-2",
      @desktop_io.ConflictResolution::ReloadExternal,
      external_content="v2-external",
      timestamp_ms=30L,
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(reloaded.dirty, false)
  assert_eq(
    reloaded.last_saved_hash,
    @desktop_io.document_content_hash("v2-external"),
  )
  assert_eq(mgr.detect_external_conflict("doc-2", "v2-external"), Ok(None))
  // Resolve via SaveAs switches path and stays dirty until saved
  let saved_as = match
    mgr.resolve_conflict(
      "doc-2",
      @desktop_io.ConflictResolution::SaveAs("/tmp/spec-copy.md"),
      timestamp_ms=40L,
    ) {
    Ok(s) => s
    Err(e) => fail(e)
  }
  assert_eq(saved_as.path, Some("/tmp/spec-copy.md"))
  assert_eq(saved_as.dirty, true)
}

///|
test "DocumentManager crash-recovery draft save, recover, and auto-clear on save" {
  let draft_store : Map[String, String] = Map([])
  let cleared_paths : Array[String] = []
  let mgr = @desktop_io.DocumentManager::new(
    draft_dir="/tmp/drafts",
    on_save_draft=Some(fn(path, body) {
      draft_store.set(path, body)
      Ok(())
    }),
    on_load_draft=Some(fn(path) { Ok(draft_store.get(path)) }),
    on_clear_draft=Some(fn(path) {
      ignore(draft_store.remove(path))
      cleared_paths.push(path)
      Ok(())
    }),
  )
  ignore(
    mgr.open_document(
      "draft-doc",
      path=Some("/tmp/report.txt"),
      content="saved baseline",
    ),
  )
  let dp = match mgr.save_recovery_draft("draft-doc", "unsaved crash buffer") {
    Ok(p) => p
    Err(e) => fail(e)
  }
  assert_true(dp.has_prefix("/tmp/drafts/draft-doc-"))
  assert_eq(draft_store.get(dp), Some("unsaved crash buffer"))
  // Simulate relaunch with a fresh DocumentManager backed by the same draft store
  let mgr2 = @desktop_io.DocumentManager::new(
    draft_dir="/tmp/drafts",
    on_save_draft=Some(fn(path, body) {
      draft_store.set(path, body)
      Ok(())
    }),
    on_load_draft=Some(fn(path) { Ok(draft_store.get(path)) }),
    on_clear_draft=Some(fn(path) {
      ignore(draft_store.remove(path))
      cleared_paths.push(path)
      Ok(())
    }),
  )
  ignore(
    mgr2.open_document(
      "draft-doc",
      path=Some("/tmp/report.txt"),
      content="saved baseline",
    ),
  )
  let recovered = match mgr2.recover_draft("draft-doc", timestamp_ms=500L) {
    Ok(v) => v
    Err(e) => fail(e)
  }
  assert_eq(recovered, Some("unsaved crash buffer"))
  let st = mgr2.get_state("draft-doc").unwrap()
  assert_eq(st.dirty, true)
  assert_eq(st.has_recovery_draft, true)
  // Saving the document automatically clears the recovery draft
  ignore(
    mgr2.mark_saved("draft-doc", "unsaved crash buffer", timestamp_ms=600L),
  )
  assert_eq(draft_store.get(dp), None)
  assert_eq(cleared_paths, [dp])
  assert_eq(mgr2.get_state("draft-doc").unwrap().has_recovery_draft, false)
  assert_eq(mgr2.close_document("draft-doc"), true)
  assert_eq(mgr2.close_document("draft-doc"), false)
}

///|
test "LauncherHost lists, searches, launches, and queries frontmost app" {
  let safari = @desktop_io.InstalledApp::new(
    "com.apple.Safari",
    "Safari",
    "/Applications/Safari.app",
    version="18.0",
    icon_path=Some("/Applications/Safari.app/Contents/Resources/AppIcon.icns"),
  )
  let term = @desktop_io.InstalledApp::new(
    "com.apple.Terminal",
    "Terminal",
    "/System/Applications/Utilities/Terminal.app",
    version="2.14",
  )
  let drv = @desktop_io.MemoryLauncherDriver::new(
    apps=[safari],
    frontmost=Some(
      @desktop_io.FrontmostApp::new(
        "com.apple.Safari",
        "Safari",
        4242,
        window_title="App Docs",
      ),
    ),
  )
  drv.register_app(term)
  let host = @desktop_io.LauncherHost::new(drv)
  assert_eq(host.is_supported(), true)
  assert_eq(host.list_installed_apps().length(), 2)
  assert_eq(host.find_apps("term").length(), 1)
  assert_eq(host.find_apps("term")[0].id, "com.apple.Terminal")
  assert_eq(host.find_apps("").length(), 2)
  assert_eq(host.launch_app("com.apple.Safari"), Ok(()))
  assert_eq(
    host.launch_app("/System/Applications/Utilities/Terminal.app"),
    Ok(()),
  )
  assert_true(host.launch_app("com.unknown.App") is Err(_))
  assert_true(host.launch_app("") is Err(_))
  assert_true(host.launch_app("bad\u0000id") is Err(_))
  assert_eq(drv.launched_targets(), [
    "com.apple.Safari", "/System/Applications/Utilities/Terminal.app",
  ])
  let fm = host.frontmost_app().unwrap()
  assert_eq(fm.id, "com.apple.Safari")
  assert_eq(fm.pid, 4242)
  assert_eq(fm.window_title, "App Docs")
}

///|
test "NoopLauncherDriver reports unsupported cleanly" {
  let host = @desktop_io.LauncherHost::new(
    @desktop_io.NoopLauncherDriver::new(),
  )
  assert_eq(host.is_supported(), false)
  assert_eq(host.list_installed_apps(), [])
  assert_eq(host.frontmost_app(), None)
  assert_true(host.launch_app("com.apple.Safari") is Err(_))
}
