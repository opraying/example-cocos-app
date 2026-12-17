///|
priv struct CounterHost {
  mut value : Int32
  pending : Array[(String, Json)]
}

///|
test "dual CapSessions isolate shared TrayDriver and HotkeyDriver on close" {
  let td = @Tray.MemoryTrayDriver::new()
  let hd = @Hotkeys.MemoryHotkeyDriver::new()
  let s1 = @CapSession.CapSession::memory(mount_defaults=false)
  let s2 = @CapSession.CapSession::memory(mount_defaults=false)
  s1.mount(
    @CapSession.tray_slot,
    @Tray.tray_cap_mount(driver=Some(td), prefix=s1.scope().prefix()),
  )
  s1.mount(
    @CapSession.hotkeys_slot,
    @Hotkeys.hotkeys_cap_mount(driver=Some(hd), prefix=s1.scope().prefix()),
  )
  s2.mount(
    @CapSession.tray_slot,
    @Tray.tray_cap_mount(driver=Some(td), prefix=s2.scope().prefix()),
  )
  s2.mount(
    @CapSession.hotkeys_slot,
    @Hotkeys.hotkeys_cap_mount(driver=Some(hd), prefix=s2.scope().prefix()),
  )
  assert_not_eq(s1.scope().session_id, s2.scope().session_id)
  assert_true(s1.dispatch("tray", "create", [Str("main")]) is Ok(Bool(true)))
  assert_true(s2.dispatch("tray", "create", [Str("main")]) is Ok(Bool(true)))
  assert_eq(td.active_count(), 2)
  assert_true(
    s1.dispatch("hotkeys", "register", [Str("k1"), Str("cmdorctrl+k")])
    is Ok(Str(_)),
  )
  assert_true(
    s2.dispatch("hotkeys", "register", [Str("k1"), Str("alt+f4")]) is Ok(Str(_)),
  )
  assert_eq(hd.registered_count(), 2)
  s1.close()
  assert_eq(td.active_count(), 1)
  assert_eq(hd.registered_count(), 1)
  // s2's tray and hotkey remain intact; s1 rejects further dispatches.
  assert_true(
    s1.dispatch("tray", "isSupported", []) is Err({ code: Closed, .. }),
  )
  assert_true(
    s2.dispatch("tray", "setTitle", [Str("main"), Str("Still Alive")])
    is Ok(Bool(true)),
  )
  s2.close()
  assert_eq(td.active_count(), 0)
  assert_eq(hd.registered_count(), 0)
}

///|
test "CapSession::mount/host/dispatch share one instance plus events, reload, step_frame, and reverse close" {
  let session = @CapSession.CapSession::memory(app_id="acme.app")
  let slot : @CapMount.CapSlot[CounterHost] = @CapMount.CapSlot::new(
    "com.acme.counter",
  )
  let close_log : Array[String] = []
  let active_step = Ref(true)
  let table : @CapTable.CapTable[CounterHost] = @CapTable.CapTable::new(
    "com.acme.counter",
    [
      @CapTable.OpSpec::new("inc", ret=Int, fn(h, _args) {
        h.value += 1
        h.pending.push(("state_ch", Json::number(h.value.to_double())))
        h.pending.push(("stream_ch", Json::number(h.value.to_double())))
        h.pending.push(("reload_ch", Json::number(h.value.to_double())))
        Ok(Int(h.value))
      }),
      @CapTable.OpSpec::new("pollStream", ret=Json, hidden=true, fn(h, _args) {
        let out : Array[Json] = []
        for item in h.pending {
          if item.0 == "stream_ch" {
            out.push(item.1)
          }
        }
        Ok(Str(Json::array(out).stringify()))
      }),
    ],
    events=[
      @CapTable.EventSpec::new("state_ch", Num, kind=State),
      @CapTable.EventSpec::new(
        "stream_ch",
        Num,
        kind=Stream,
        buffer=2,
        poll_op=Some("pollStream"),
      ),
      @CapTable.EventSpec::new(
        "reload_ch",
        Num,
        kind=Stream,
        survives_reload=true,
      ),
    ],
  )
  let mount = @CapMount.CapMount::new(
    table,
    make_host=fn() { { value: 0, pending: [], } },
    take_events=fn(h) {
      let out = h.pending.map(fn(p) -> @CapMount.CapEvent {
        { channel: p.0, payload: p.1, }
      })
      h.pending.clear()
      out
    },
    has_pending=fn(h) { !h.pending.is_empty() },
    step_frame=Some(fn(_h) { active_step.val }),
    on_reload=Keep,
    destroy=fn(_h) { close_log.push("first") },
  )
  session.mount(slot, mount)
  let tail_slot : @CapMount.CapSlot[CounterHost] = @CapMount.CapSlot::new(
    "com.acme.tail",
  )
  session.mount(
    tail_slot,
    @CapMount.CapMount::new(
      @CapTable.CapTable::new("com.acme.tail", []),
      make_host=fn() { { value: 0, pending: [], } },
      destroy=fn(_h) { close_log.push("second") },
      eager=true,
    ),
  )

  // Typed host and dynamic dispatch share the same live CounterHost.
  assert_true(session.dispatch("com.acme.counter", "inc", []) is Ok(Int(1)))
  assert_true(session.dispatch("com.acme.counter", "inc", []) is Ok(Int(2)))
  assert_true(session.dispatch("com.acme.counter", "inc", []) is Ok(Int(3)))
  let host = session.host(slot).unwrap()
  assert_eq(host.value, 3)

  // Step frame returns true while active.
  assert_true(session.step_frame())
  active_step.val = false
  assert_false(session.step_frame())

  // Pump buffers: State channel keeps latest (3), Stream(buffer=2) keeps [2, 3].
  assert_true(session.has_pending())
  let emitted = session.pump()
  assert_eq(emitted.length(), 9)
  assert_eq(session.take_channel("state_ch"), [Json::number(3.0)])
  // Pull op drains buffered stream events + pumps without duplicating.
  assert_true(
    session.dispatch("com.acme.counter", "pollStream", []) is Ok(Str("[2,3]")),
  )
  assert_eq(session.take_channel("stream_ch"), [])

  // reload_ch has survives_reload=true, so reload() stashes its backlog until next pump/subscribe.
  // com.acme.tail has on_reload=Destroy, so reload() invokes its destroy once.
  session.reload()
  assert_eq(close_log, ["second"])
  let received : Array[Json] = []
  let unsub = session.subscribe("reload_ch", fn(p) { received.push(p) })
  ignore(session.pump())
  assert_eq(received, [Json::number(1.0), Json::number(2.0), Json::number(3.0)])
  unsub()
  unsub()

  // Close runs destroy in reverse mount order and is idempotent.
  session.close()
  session.close()
  assert_true(session.is_closed())
  assert_eq(close_log, ["second", "second", "first"])
}

///|
test "CapSession reload rescues live survives_reload events, pump handles reentrancy, mount replaces cleanly, set_wake works" {
  let wakes = Ref(0)
  let links = @AppLinks.DeepLinkHost::new()
  let session = @CapSession.CapSession::memory()
  session.mount(
    @CapSession.app_links_slot,
    @AppLinks.app_links_cap_mount(links),
  )
  session.set_wake(fn() { wakes.val += 1 })
  session.wake()
  assert_eq(wakes.val, 1)

  // Prefix from SessionScope aligns tray and hotkeys hosts.
  let scope_prefix = session.scope().prefix()
  let tray_sess = session.host(@CapSession.tray_slot).unwrap()
  assert_eq(tray_sess.native_id("x"), "\{scope_prefix}x")
  let hk_host = session.host(@CapSession.hotkeys_slot).unwrap()
  assert_eq(hk_host.native_id("k"), "\{scope_prefix}k")

  // Replacing eager app_links_slot must close the previous AppLinksSession listener cleanly.
  let links2 = @AppLinks.DeepLinkHost::new()
  session.mount(
    @CapSession.app_links_slot,
    @AppLinks.app_links_cap_mount(links2),
  )
  links.push_url("myapp://old")
  assert_eq(links.unheard_count(), 1)
  links2.push_url("myapp://pre-reload")
  // Note: NOT pumped before reload() — CapSession::reload rescues it from live take_events!
  session.reload()
  assert_true(session.has_pending())

  // Reentrant pump(), reload(), and self-unsub inside subscribe must neither recurse nor clobber.
  let seen : Array[Json] = []
  let unsub_ref : Ref[() -> Unit] = { val: fn() { () }, }
  let reentered = Ref(false)
  unsub_ref.val = session.subscribe("deep_link", fn(payload) {
    seen.push(payload)
    if !reentered.val {
      reentered.val = true
      ignore(session.pump())
      links2.push_url("myapp://nested-stashed")
      session.reload()
      (unsub_ref.val)()
    }
  })
  ignore(session.pump())
  assert_eq(seen.length(), 1)
  // After nested reload + unsub, "myapp://nested-stashed" remains stashed cleanly for next consumer!
  let after_reload : Array[Json] = []
  ignore(session.subscribe("deep_link", fn(p) { after_reload.push(p) }))
  ignore(session.pump())
  assert_eq(after_reload.length(), 1)
  assert_true(after_reload[0].stringify().contains("myapp://nested-stashed"))
  session.close()
}

///|
test "CapSession namespaces backlogs per mount and respects stash_reload_event delivery flag" {
  let session = @CapSession.CapSession::memory()
  let slot_a : @CapMount.CapSlot[CounterHost] = @CapMount.CapSlot::new(
    "com.acme.alpha",
  )
  let slot_b : @CapMount.CapSlot[CounterHost] = @CapMount.CapSlot::new(
    "com.acme.beta",
  )
  let mk = fn(ns : String, tag : Int32) -> @CapMount.CapMount[CounterHost] {
    let table : @CapTable.CapTable[CounterHost] = @CapTable.CapTable::new(
      ns,
      [
        @CapTable.OpSpec::new("push", ret=Int, fn(h, _args) {
          h.value += 1
          h.pending.push(("state", Json::number((tag + h.value).to_double())))
          Ok(Int(tag + h.value))
        }),
      ],
      events=[
        @CapTable.EventSpec::new(
          "state",
          Num,
          kind=Stream,
          survives_reload=true,
        ),
      ],
    )
    @CapMount.CapMount::new(
      table,
      make_host=fn() { { value: 0, pending: [], } },
      take_events=fn(h) {
        let out = h.pending.map(fn(p) -> @CapMount.CapEvent {
          { channel: p.0, payload: p.1, }
        })
        h.pending.clear()
        out
      },
      on_reload=Keep,
    )
  }
  session.mount(slot_a, mk("com.acme.alpha", 100))
  session.mount(slot_b, mk("com.acme.beta", 200))
  assert_true(session.dispatch("com.acme.alpha", "push", []) is Ok(_))
  assert_true(session.dispatch("com.acme.beta", "push", []) is Ok(_))
  ignore(session.pump())
  assert_eq(session.take_ns_channel("com.acme.alpha", "state"), [
    Json::number(101.0),
  ])
  // Draining alpha must leave beta's same-named "state" backlog intact.
  assert_eq(session.take_ns_channel("com.acme.beta", "state"), [
    Json::number(201.0),
  ])

  // Stash with deliver_to_subscribers=false emits in pump() return without re-invoking live subscriber.
  let sub_seen : Array[Json] = []
  let unsub = session.subscribe("state", fn(p) { sub_seen.push(p) })
  session.stash_reload_event(
    "com.acme.alpha",
    "state",
    Json::number(102.0),
    deliver_to_subscribers=false,
  )
  let pumped = session.pump()
  assert_eq(pumped.length(), 1)
  assert_eq(pumped[0].ns, "com.acme.alpha")
  assert_eq(sub_seen, [])

  session.stash_reload_event(
    "com.acme.alpha",
    "state",
    Json::number(103.0),
    deliver_to_subscribers=true,
  )
  ignore(session.pump())
  assert_eq(sub_seen, [Json::number(103.0)])
  unsub()
  session.close()
}

///|
test "CapSession::try_mount validates namespaces, enforces fail-fast duplicates, and exports dts/facades" {
  let session = @CapSession.CapSession::memory()
  let bad_slot : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new("bad-ns")
  let bad_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new("bad-ns", [])
  assert_true(
    session.try_mount(
      bad_slot,
      @CapMount.CapMount::new(bad_table, make_host=fn() { () }),
    )
    is Err(_),
  )

  let ok_slot : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new(
    "com.acme.probe",
  )
  let ok_table : @CapTable.CapTable[Unit] = @CapTable.CapTable::new(
    "com.acme.probe",
    [@CapTable.OpSpec::new("version", ret=Str, fn(_, _) { Ok(Str("v1")) })],
  )
  let ok_mount = @CapMount.CapMount::new(ok_table, make_host=fn() { () })
  assert_true(session.try_mount(ok_slot, ok_mount) is Ok(_))
  // Second non-replace mount fails fast.
  assert_true(session.try_mount(ok_slot, ok_mount) is Err(_))
  // Replace=true succeeds.
  assert_true(session.try_mount(ok_slot, ok_mount, replace=true) is Ok(_))

  let dts = session.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace tray {"))
  assert_true(
    dts.contains("\"com.acme.probe\"?: typeof com__acme__probe | undefined;"),
  )
  let facades = session.to_mbt_js_facades()
  assert_true(
    facades
    .iter()
    .any(fn(pair) {
      pair.0 == "com.acme.probe" &&
      pair.1.contains("com__acme__probe_version() -> String")
    }),
  )

  // Multi-listener wake does not clobber primary wake, and unsubscribe stops listener.
  let w1 = Ref(0)
  let w2 = Ref(0)
  let unsub_w1 = session.add_wake_listener(fn() { w1.val += 1 })
  let _unsub_w2 = session.add_wake_listener(fn() { w2.val += 1 })
  session.wake()
  assert_eq((w1.val, w2.val), (1, 1))
  unsub_w1()
  session.wake()
  assert_eq((w1.val, w2.val), (1, 2))

  // subscribe_ns isolates same-named channels across different namespaces.
  let slot_ns1 : @CapMount.CapSlot[Array[@CapMount.CapEvent]] = @CapMount.CapSlot::new(
    "com.acme.one",
  )
  let slot_ns2 : @CapMount.CapSlot[Array[@CapMount.CapEvent]] = @CapMount.CapSlot::new(
    "com.acme.two",
  )
  let mk_evt_mount = fn(ns : String) {
    @CapMount.CapMount::new(
      @CapTable.CapTable::new(ns, [], events=[
        @CapTable.EventSpec::new("status", Str),
      ]),
      make_host=fn() { [] },
      take_events=fn(q) {
        let out = q.copy()
        q.clear()
        out
      },
      has_pending=fn(q) { !q.is_empty() },
    )
  }
  assert_true(
    session.try_mount(slot_ns1, mk_evt_mount("com.acme.one")) is Ok(_),
  )
  assert_true(
    session.try_mount(slot_ns2, mk_evt_mount("com.acme.two")) is Ok(_),
  )
  let s1_seen : Array[Json] = []
  let unsub_ns1 = session.subscribe_ns("com.acme.one", "status", fn(p) {
    s1_seen.push(p)
  })
  session
  .host(slot_ns1)
  .unwrap()
  .push({ channel: "status", payload: Json::string("one-ok"), })
  session
  .host(slot_ns2)
  .unwrap()
  .push({ channel: "status", payload: Json::string("two-ok"), })
  ignore(session.pump())
  assert_eq(s1_seen, [Json::string("one-ok")])
  assert_eq(session.take_ns_channel("com.acme.two", "status"), [
    Json::string("two-ok"),
  ])
  unsub_ns1()

  // Replacing slot_ns2 with a renamed namespace purges stale channel_backlogs.
  session
  .host(slot_ns2)
  .unwrap()
  .push({ channel: "status", payload: Json::string("stale"), })
  ignore(session.pump())
  session.mount(slot_ns2, mk_evt_mount("com.acme.two_renamed"))
  assert_eq(session.take_ns_channel("com.acme.two", "status"), [])

  // Passive unsubscribed channel_backlogs do not keep has_pending() true (no busy-spin),
  // while still replaying to a late-mounted subscriber.
  session
  .host(slot_ns1)
  .unwrap()
  .push({ channel: "status", payload: Json::string("late-backlog"), })
  assert_true(session.has_pending())
  ignore(session.pump())
  assert_false(session.has_pending())
  let late_seen : Array[Json] = []
  let unsub_late = session.subscribe_ns("com.acme.one", "status", fn(p) {
    late_seen.push(p)
  })
  assert_eq(late_seen, [Json::string("late-backlog")])
  unsub_late()
  session.close()
}

///|
test "CapSession mount_defaults=false creates an empty session without privilege for tray/hotkeys/appLinks and supports dispatch_ordinal" {
  let clean = @CapSession.CapSession::memory(mount_defaults=false)
  assert_eq(clean.mounts().length(), 0)
  assert_eq(clean.has_bare_event_channel("tray"), None)
  let custom_slot : @CapMount.CapSlot[Ref[Int32]] = @CapMount.CapSlot::new(
    "tray",
  )
  let custom_table : @CapTable.CapTable[Ref[Int32]] = @CapTable.CapTable::new(
    "tray",
    [
      @CapTable.OpSpec::new("ping", ret=Str, fn(_, _) { Ok(Str("custom-tray")) }),
    ],
    events=[@CapTable.EventSpec::new("tray", Str)],
  )
  assert_true(
    clean.try_mount(
      custom_slot,
      @CapMount.CapMount::new(custom_table, make_host=fn() { { val: 0, } }),
    )
    is Ok(_),
  )
  assert_eq(clean.has_bare_event_channel("tray"), Some("tray"))
  assert_eq(clean.dispatch_ordinal("tray", 0, []), Ok(Str("custom-tray")))
  assert_true(
    clean.dispatch_ordinal("tray", 99, []) is Err({ code: UnsupportedOp, .. }),
  )
  clean.close()
}

///|
test "CapSession mounts default clipboard and intl via CapSlot and includes them in to_host_caps_dts" {
  let s = @CapSession.CapSession::memory()
  let clip = s.host(@CapSession.clipboard_slot).unwrap()
  clip.write_text("from-slot")
  assert_eq(s.dispatch("clipboard", "read", []), Ok(Str("from-slot")))
  assert_eq(
    s.dispatch("intl", "canonicalLocale", [Str("zh_cn")]),
    Ok(Str("zh-CN")),
  )
  let _ = s.host(@CapSession.intl_slot).unwrap()
  let dts = s.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace clipboard {"))
  assert_true(dts.contains("export declare namespace intl {"))
  assert_true(dts.contains("export declare namespace dialog {"))
  assert_true(dts.contains("export declare namespace notifications {"))
  assert_true(dts.contains("export declare namespace dnd {"))
  let _ = s.host(@CapSession.dialog_slot).unwrap()
  let _ = s.host(@CapSession.notifications_slot).unwrap()
  let dnd = s.host(@CapSession.dnd_slot).unwrap()
  assert_true(dnd.is_attached())
  let titles : Array[String] = []
  assert_true(s.primary_window() is None)
  s.set_primary_window(
    Some({
      ..@CapSession.PrimaryWindowHooks::noop(),
      set_title: fn(t) { titles.push(t) },
    }),
  )
  match s.primary_window() {
    Some(pw) => (pw.set_title)("LateBound")
    None => abort("expected attached primary_window")
  }
  assert_eq(titles, ["LateBound"])
  let seen_subs : Array[String] = []
  let custom_slot : @CapMount.CapSlot[Array[String]] = @CapMount.CapSlot::new(
    "com.acme.pump",
  )
  let custom_table : @CapTable.CapTable[Array[String]] = @CapTable.CapTable::new(
    "com.acme.pump",
    [],
    events=[@CapTable.EventSpec::new("tick", Str)],
  )
  s.mount(
    custom_slot,
    @CapMount.CapMount::new(
      custom_table,
      make_host=fn() { ["m1"] },
      eager=true,
      take_events=fn(arr) {
        let out : Array[@CapMount.CapEvent] = arr.map(fn(v) {
          { channel: "tick", payload: Json::string(v), }
        })
        arr.clear()
        out
      },
    ),
  )
  let unsub = s.subscribe_ns("com.acme.pump", "tick", fn(pl) {
    seen_subs.push(pl.stringify())
  })
  assert_eq(s.pump_subscribers(), 1)
  assert_eq(seen_subs, ["\"m1\""])
  unsub()
  s.close()
  assert_false(dnd.is_attached())
}

///|
test "CapSession mounts crypto, window, and db slots with fallback dimensions and reload policies" {
  let s = @CapSession.CapSession::memory()
  let dts = s.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace crypto {"))
  assert_true(dts.contains("export declare namespace window {"))
  assert_true(dts.contains("export declare namespace db {"))

  // Crypto dispatch + reload key clearing.
  let c_host = s.host(@CapSession.crypto_slot).unwrap()
  assert_eq(
    s.dispatch("crypto", "sha256Hex", [Str("abc")]),
    Ok(Str("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")),
  )
  assert_true(
    s.dispatch("crypto", "dispatch", [
      Str(
        "{\"op\":\"generateKey\",\"algorithm\":\"AES-GCM\",\"length\":256,\"extractable\":false,\"usages\":[\"encrypt\",\"decrypt\"]}",
      ),
    ])
    is Ok(Bytes(_)),
  )
  assert_eq(c_host.session().key_count(), 1)

  // Window late-bound primary hooks + fallback dimensions + secondary windows.
  let titles : Array[String] = []
  s.set_fallback_dimensions(Some(fn() { (640.0, 480.0, 2.0) }))
  s.set_primary_window(
    Some({
      ..@CapSession.PrimaryWindowHooks::noop(),
      title: "EarlyTitle",
      chrome: @Window.WindowChromeState::default(
        titlebar_style="hidden",
        window_chrome=Some("macos"),
        transparent=true,
      ),
      set_title: fn(t) { titles.push(t) },
      dimensions: fn() { (0.0, 0.0, 0.0) },
    }),
  )
  assert_eq(s.dispatch("window", "title", []), Ok(Str("EarlyTitle")))
  assert_eq(s.dispatch("window", "setTitle", [Str("LateTitle")]), Ok(Int(0)))
  assert_eq(titles, ["LateTitle"])
  match s.dispatch("window", "info", []) {
    Ok(Str(info)) =>
      assert_true(
        info.contains("\"width\":640") && info.contains("\"scale\":2"),
      )
    _ => fail("expected window info json")
  }
  match s.dispatch("window", "chromeState", []) {
    Ok(Str(st)) =>
      assert_true(
        st.contains("\"windowChrome\":\"macos\"") &&
        st.contains("\"transparent\":true"),
      )
    _ => fail("expected chromeState json")
  }
  assert_eq(
    s.dispatch("window", "openWindow", [
      Str("{\"id\":\"sec1\",\"title\":\"Sec\",\"width\":200,\"height\":100}"),
    ]),
    Ok(Str("sec1")),
  )
  let _ = s.host(@CapSession.window_slot).unwrap()

  // Db handle survives reload (`on_reload=Keep`).
  let dh = match s.dispatch("db", "open", [Str(":memory:")]) {
    Ok(Int(id)) => id
    _ => fail("expected db handle")
  }
  assert_eq(
    s.dispatch("db", "exec", [
      Number(dh.to_double()),
      Str("CREATE TABLE t (v TEXT); INSERT INTO t VALUES ('ok');"),
    ]),
    Ok(Int(0)),
  )
  let _ = s.host(@CapSession.db_slot).unwrap()

  s.reload()
  assert_eq(c_host.session().key_count(), 0)
  assert_eq(s.dispatch("window", "listWindows", []), Ok(Str("[]")))
  match
    s.dispatch("db", "query", [Number(dh.to_double()), Str("SELECT v FROM t")]) {
    Ok(Str(json)) => assert_true(json.contains("\"ok\""))
    _ => fail("expected db query after reload")
  }
  s.close()
}

///|
test "CapSession mounts fs, sys, locale, device, and audio slots with runtime_app_id and audio step_frame" {
  let s = @CapSession.CapSession::memory(app_id="init-app", platform="test-os")
  let dts = s.to_host_caps_dts()
  assert_true(dts.contains("export declare namespace fs {"))
  assert_true(dts.contains("export declare namespace sys {"))
  assert_true(dts.contains("export declare namespace locale {"))
  assert_true(dts.contains("export declare namespace device {"))
  assert_true(dts.contains("export declare namespace audio {"))

  // Fs slot + async poll
  assert_eq(s.dispatch("fs", "mkdir", [Str("dir")]), Ok(Int(0)))
  assert_eq(
    s.dispatch("fs", "write", [Str("dir/a.txt"), Str("hi"), Number(0.0)]),
    Ok(Int(0)),
  )
  assert_true(s.dispatch("fs", "statAsync", [Str("dir/a.txt")]) is Ok(Int(1)))
  assert_true(s.has_pending())
  assert_true(s.dispatch("fs", "poll", []) is Ok(ExternalBytes(_)))
  let _ = s.host(@CapSession.fs_slot).unwrap()

  // Sys / locale / device + set_runtime_app_id
  assert_eq(s.dispatch("sys", "platform", []), Ok(Str("test-os")))
  match s.dispatch("locale", "get", []) {
    Ok(Str(loc)) => assert_true(loc.contains("\"language\""))
    _ => fail("expected locale json")
  }
  let id1 = match s.dispatch("device", "identity", []) {
    Ok(Str(j)) => j
    _ => fail("expected device identity json")
  }
  s.set_runtime_app_id(Some("runtime-override"))
  let id2 = match s.dispatch("device", "identity", []) {
    Ok(Str(j)) => j
    _ => fail("expected updated device identity json")
  }
  assert_not_eq(id1, id2)
  let _ = s.host(@CapSession.sys_slot).unwrap()
  let _ = s.host(@CapSession.locale_slot).unwrap()
  let _ = s.host(@CapSession.device_slot).unwrap()

  // Audio live step_frame + reload cleanup
  let live = match
    s.dispatch("audio", "createContext", [
      Number(48000.0),
      Number(2.0),
      Number(0.0),
    ]) {
    Ok(Int(id)) => id
    _ => fail("expected live audio ctx")
  }
  let a_host = s.host(@CapSession.audio_slot).unwrap()
  assert_eq(a_host.host().get_state(live), 1)
  assert_true(s.step_frame())
  s.reload()
  assert_eq(
    s.dispatch("audio", "getState", [Number(live.to_double())]),
    Ok(Int(-1)),
  )
  s.close()
}

///|
priv struct SessionMockTransport {
  kv : Map[String, String]
  secrets : Map[String, String]
  net_polled : Ref[Bool]
  io_polled : Ref[Bool]
  panel_done : Ref[String?]
}

///|
impl @CapSession.KvStorageDriver for SessionMockTransport with fn kv_get(
  self,
  k,
) {
  self.kv.get(k)
}

///|
impl @CapSession.KvStorageDriver for SessionMockTransport with fn kv_set(
  self,
  k,
  v,
) {
  self.kv.set(k, v)
}

///|
impl @CapSession.KvStorageDriver for SessionMockTransport with fn kv_remove(
  self,
  k,
) {
  self.kv.remove(k)
}

///|
impl @CapSession.KvStorageDriver for SessionMockTransport with fn kv_clear(self) {
  self.kv.clear()
}

///|
impl @CapSession.KvStorageDriver for SessionMockTransport with fn kv_keys(self) {
  let out : Array[String] = []
  self.kv.each(fn(k, _) { out.push(k) })
  out
}

///|
impl @CapSession.SecretStoreDriver for SessionMockTransport with fn secret_get(
  self,
  k,
) {
  Ok(self.secrets.get(k))
}

///|
impl @CapSession.SecretStoreDriver for SessionMockTransport with fn secret_set(
  self,
  k,
  v,
) {
  self.secrets.set(k, v)
  Ok(())
}

///|
impl @CapSession.SecretStoreDriver for SessionMockTransport with fn secret_delete(
  self,
  k,
) {
  let had = self.secrets.contains(k)
  self.secrets.remove(k)
  Ok(had)
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn net_start(
  _self,
  _m,
  _b,
) {
  7
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn net_poll(self) {
  if self.net_polled.val {
    None
  } else {
    self.net_polled.val = true
    Some("[{\"id\":7,\"status\":200}]")
  }
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn net_take_buffer(
  _self,
  id,
) {
  if id == 7 {
    Some(b"NET-OK")
  } else {
    None
  }
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn net_last_error(
  _self,
) {
  ""
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn has_pending_io(
  self,
) {
  self.io_polled.val
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn io_open(
  _self,
  _k,
  _u,
  _m,
) {
  3
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn io_send_text(
  _self,
  _h,
  _t,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn io_send_bytes(
  _self,
  _h,
  _b,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn io_close(
  _self,
  _h,
  _c,
  _r,
) {
  ()
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn io_poll(self) {
  if self.io_polled.val {
    None
  } else {
    self.io_polled.val = true
    Some("[{\"h\":3,\"bytesId\":9}]")
  }
}

///|
impl @CapSession.NetIoDriver for SessionMockTransport with fn io_bytes(
  _self,
  id,
) {
  if id == 9 {
    Some(b"IO-OK")
  } else {
    None
  }
}

///|
impl @CapSession.FilePanelDriver for SessionMockTransport with fn file_panel_open(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for SessionMockTransport with fn file_panel_save(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for SessionMockTransport with fn file_panel_info(
  _self,
) {
  "ready"
}

///|
impl @CapSession.FilePanelDriver for SessionMockTransport with fn file_panel_read_bytes(
  _self,
  _i,
  _o,
  _l,
) {
  b"FILE"
}

///|
impl @CapSession.FilePanelDriver for SessionMockTransport with fn file_panel_write(
  _self,
  _i,
  _o,
  _s,
) {
  4
}

///|
impl @CapSession.FilePanelDriver for SessionMockTransport with fn file_panel_poll_done(
  self,
) {
  let out = self.panel_done.val
  self.panel_done.val = None
  out
}

///|
test "CapSession mounts fine-grained driver caps directly via CapSession::empty" {
  let transport : SessionMockTransport = {
    kv: Map([]),
    secrets: Map([]),
    net_polled: { val: false, },
    io_polled: { val: false, },
    panel_done: { val: Some("ready"), },
  }
  let s = @CapSession.CapSession::empty()
  let origin_host = @CapSession.OriginCapHost::new(
    kv_driver=Some(transport),
    get_app_id=fn() { s.effective_app_id() },
    get_cpu_count=fn() { s.effective_cpu_count(1) },
  )
  s.mount(
    @CapSession.origin_slot,
    @CapSession.origin_cap_mount(host=origin_host),
  )
  s.mount(
    @CapSession.defaults_slot,
    @CapSession.defaults_cap_mount(host=origin_host),
  )
  s.mount(
    @CapSession.secrets_slot,
    @CapSession.secrets_cap_mount(driver=Some(transport)),
  )
  s.mount(
    @CapSession.net_slot,
    @CapSession.net_cap_mount(driver=Some(transport)),
  )
  s.mount(@CapSession.io_slot, @CapSession.io_cap_mount(driver=Some(transport)))
  s.mount(
    @CapSession.files_slot,
    @CapSession.files_cap_mount(driver=Some(transport)),
  )
  let e1 = s.attach_runtime_hooks(
    app_id=Some("app.transport"),
    cpu_count=Some(fn() { 8 }),
    fallback_dimensions=None,
  )
  let e2 = s.attach_runtime_hooks(
    app_id=Some("app.newer"),
    cpu_count=Some(fn() { 16 }),
    fallback_dimensions=None,
  )
  assert_false(s.detach_runtime_hooks(e1))
  match s.dispatch("origin", "info", []) {
    Ok(Str(j)) =>
      assert_true(j.contains("app.newer") && j.contains("\"cores\":16"))
    _ => fail("expected origin info json")
  }
  assert_true(s.detach_runtime_hooks(e2))
  assert_eq(s.dispatch("origin", "set", [Str("k"), Str("v")]), Ok(Void))
  assert_eq(s.dispatch("origin", "get", [Str("k")]), Ok(Str("v")))
  assert_eq(
    s.dispatch("secrets", "set", [Str("tok"), Str("s3cr3t")]),
    Ok(Bool(true)),
  )
  assert_eq(s.dispatch("secrets", "get", [Str("tok")]), Ok(Str("s3cr3t")))
  assert_true(s.dispatch("net", "pollPacket", []) is Ok(ExternalBytes(_)))
  assert_true(s.dispatch("io", "pollPacket", []) is Ok(ExternalBytes(_)))
  assert_true(s.has_pending())
  let panel_events : Array[String] = []
  let unsub = s.subscribe("filePanel", fn(pl) {
    panel_events.push(pl.stringify())
  })
  ignore(s.pump_subscribers())
  assert_eq(panel_events, ["\"ready\""])
  unsub()
  s.close()
}

///|
test "CapSession::dispatch_ordinal_with_output and EcosystemCapHost::services_json honor fallback guard" {
  let s = @CapSession.CapSession::memory()
  assert_eq(
    s.dispatch("fs", "write", [Str("ord.txt"), Str("hello-ord")]),
    Ok(Int(0)),
  )
  let fs_cap = s.mount_by_ns("fs").unwrap()
  let ord = fs_cap.ops.search_by(fn(op) { op.name == "readInto" }).unwrap()
  let dest = FixedArray::make(5, b'\x00')
  let out_buf : @CapTable.OutputBuffer = {
    byte_length: fn() { Ok(dest.length()) },
    write: fn(data) {
      if data.length() > dest.length() {
        return Err("overflow")
      }
      for i = 0; i < data.length(); i = i + 1 {
        dest[i] = data[i]
      }
      Ok(data.length())
    },
  }
  assert_eq(
    s.dispatch_ordinal_with_output(
      "fs",
      ord,
      [Str("ord.txt"), Number(0.0), Undef],
      Some(out_buf),
    ),
    Ok(Str("{\"n\":5,\"size\":9,\"eof\":false}")),
  )
  assert_eq(Bytes::from_array(dest), b"hello")
  s.close()
  assert_true(
    s.dispatch_ordinal_with_output(
      "fs",
      ord,
      [Str("ord.txt"), Number(0.0), Undef],
      None,
    )
    is Err({ code: Closed, .. }),
  )

  let eco_no_fb = @CapSession.EcosystemCapHost::new(fallback=None, fallback_names=[
    "phantom",
  ])
  assert_eq(eco_no_fb.services_json(), "[]")
  eco_no_fb.registry.register("real", fn(_, _) { "{\"ok\":true}" })
  assert_eq(eco_no_fb.services_json(), "[\"real\"]")
}

///|
priv struct CustomCapSource {
  mounted : Ref[Bool]
  polled : Ref[Int32]
  pending : Ref[Bool]
  slot : @CapMount.CapSlot[Ref[Int32]]
}

///|
impl @CapSession.CapSessionSource for CustomCapSource with fn mount_into(
  self,
  sess,
) {
  self.mounted.val = true
  sess.mount(
    self.slot,
    @CapMount.CapMount::new(
      @CapTable.CapTable::new("src.cap", [
        @CapTable.OpSpec::new("bump", ret=Int, fn(h, _args) {
          h.val += 1
          Ok(Int(h.val))
        }),
      ]),
      make_host=fn() { Ref(10) },
    ),
  )
}

///|
impl @CapSession.CapSessionSource for CustomCapSource with fn poll_tasks(self) {
  self.polled.val += 1
}

///|
impl @CapSession.CapSessionSource for CustomCapSource with fn has_pending(self) {
  self.pending.val
}

///|
test "CapSession::empty, CapSessionSource, and fine-grained KvStorageDriver/SecretStoreDriver decouple CapSession from NativeCapBundle" {
  let empty = @CapSession.CapSession::empty()
  assert_eq(empty.mounts().length(), 0)
  empty.close()

  let src : CustomCapSource = {
    mounted: Ref(false),
    polled: Ref(0),
    pending: Ref(true),
    slot: @CapMount.CapSlot::new("src.cap"),
  }
  let from_src = @CapSession.CapSession::from_source(src)
  assert_true(src.mounted.val)
  assert_eq(from_src.mounts().length(), 1)
  assert_eq(from_src.dispatch("src.cap", "bump", []), Ok(Int(11)))
  assert_true(from_src.has_pending())
  from_src.poll_tasks()
  assert_eq(src.polled.val, 1)
  src.pending.val = false
  assert_false(from_src.has_pending())
  from_src.close()
}

///|

///|
priv struct PendingDialogDriver {
  cb : Ref[
    ((Result[@DesktopIo.DialogResult, @DesktopIo.DesktopIoError]) -> Unit)?,
  ]
}

///|
impl @DesktopIo.DialogDriver for PendingDialogDriver with fn show_dialog(
  _self,
  _spec,
) {
  @DesktopIo.DialogResult::Cancelled
}

///|
impl @DesktopIo.DialogDriver for PendingDialogDriver with fn show_dialog_async(
  self,
  _spec,
  on_complete,
) {
  self.cb.val = Some(on_complete)
}

///|
test "DialogBackedFilePanel bridges DialogDriver::show_dialog_async and PickedFile into files capability" {
  let dlg = @DesktopIo.MemoryDialogDriver::new()
  dlg.push_response(Paths(["/sandbox/sample.txt"]))
  dlg.push_response(SavedPath(Some("/sandbox/out.txt")))
  dlg.push_response(Cancelled)
  let wakes = Ref(0)
  let files : Map[String, @DesktopIo.PickedFile] = Map([])
  files["/sandbox/sample.txt"] = @DesktopIo.PickedFile::from_bytes(
    name="sample.txt",
    path="/sandbox/sample.txt",
    b"hello-panel",
  )
  files["/sandbox/dir"] = @DesktopIo.PickedFile::from_bytes(
    name="dir",
    path="/sandbox/dir",
    is_dir=true,
    b"",
  )
  files["/sandbox/out.txt"] = @DesktopIo.PickedFile::from_bytes(
    name="out.txt",
    path="/sandbox/out.txt",
    b"",
  )
  let panel = @CapSession.DialogBackedFilePanel::new(
    dlg,
    open_picked=fn(path, _save) {
      match files.get(path) {
        Some(pf) => Ok(pf)
        None => Err("missing file: \{path}")
      }
    },
    wake=fn() { wakes.val += 1 },
  )
  let s = @CapSession.CapSession::empty()
  s.mount(
    @CapSession.files_slot,
    @CapSession.files_cap_mount(driver=Some(panel)),
  )
  let events : Array[String] = []
  let unsub = s.subscribe("filePanel", fn(pl) { events.push(pl.stringify()) })
  assert_eq(
    s.dispatch("files", "open", [Str("{\"multiple\":false}")]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq(wakes.val, 1)
  assert_true(s.has_pending())
  ignore(s.pump_subscribers())
  assert_false(s.has_pending())
  // A truly pending async dialog does not mark has_pending=true before callback settles.
  let cb_slot : Ref[
    ((Result[@DesktopIo.DialogResult, @DesktopIo.DesktopIoError]) -> Unit)?,
  ] = { val: None, }
  let wait_dlg = PendingDialogDriver::{ cb: cb_slot, }
  let wait_panel = @CapSession.DialogBackedFilePanel::new(wait_dlg)
  assert_eq(
    @CapSession.FilePanelDriver::file_panel_open(wait_panel, ""),
    "{\"opened\":true}",
  )
  assert_false(@CapSession.FilePanelDriver::file_panel_has_pending(wait_panel))
  match cb_slot.val {
    Some(cb) => cb(Ok(@DesktopIo.DialogResult::Cancelled))
    None => fail("expected deferred callback")
  }
  assert_true(@CapSession.FilePanelDriver::file_panel_has_pending(wait_panel))
  @CapSession.FilePanelDriver::file_panel_release(wait_panel)
  assert_false(@CapSession.FilePanelDriver::file_panel_has_pending(wait_panel))
  match cb_slot.val {
    Some(cb) => cb(Ok(@DesktopIo.DialogResult::Cancelled))
    None => fail("expected deferred callback")
  }
  assert_true(@CapSession.FilePanelDriver::file_panel_has_pending(wait_panel))
  assert_eq(
    @CapSession.FilePanelDriver::file_panel_poll_done(wait_panel),
    Some("cancelled"),
  )
  assert_false(@CapSession.FilePanelDriver::file_panel_has_pending(wait_panel))
  assert_eq(events, ["\"ready\""])
  match s.dispatch("files", "info", []) {
    Ok(Str(info)) =>
      assert_true(
        info.contains("\"name\":\"sample.txt\"") &&
        info.contains("\"path\":\"/sandbox/sample.txt\"") &&
        info.contains("\"size\":11") &&
        info.contains("\"directory\":false"),
      )
    _ => fail("expected files.info json")
  }
  assert_eq(
    s.dispatch("files", "readBytes", [Number(0.0), Number(6.0), Number(5.0)]),
    Ok(ExternalBytes(b"panel")),
  )
  assert_eq(s.dispatch("files", "release", []), Ok(Void))
  assert_eq(s.dispatch("files", "info", []), Ok(Str("empty")))
  assert_eq(
    s.dispatch("files", "save", [Str("{\"defaultName\":\"out.txt\"}")]),
    Ok(Str("{\"opened\":true}")),
  )
  assert_eq(
    s.dispatch("files", "write", [Number(0.0), Number(0.0), Str("saved!")]),
    Ok(Int(6)),
  )
  assert_eq(
    (files.get("/sandbox/out.txt").unwrap().read_bytes)(0L, 16),
    Ok(b"saved!"),
  )
  assert_eq(s.dispatch("files", "open", [Undef]), Ok(Str("{\"opened\":true}")))
  assert_eq(s.dispatch("files", "info", []), Ok(Str("cancelled")))
  ignore(s.pump_subscribers())
  assert_eq(events, ["\"ready\"", "\"ready\"", "\"cancelled\""])
  unsub()
  s.close()
}

///|
test "CapSession runtime hooks survive set_fallback_dimensions and defaults does not eat origin quota" {
  let s = @CapSession.CapSession::memory()
  let epoch = s.attach_runtime_hooks(
    app_id=Some("guest.id"),
    cpu_count=Some(fn() { 8 }),
    fallback_dimensions=Some(fn() { (800.0, 600.0, 2.0) }),
  )
  s.set_fallback_dimensions(Some(fn() { (1024.0, 768.0, 2.0) }))
  assert_true(s.detach_runtime_hooks(epoch))
  assert_eq(s.effective_app_id(), "test.app")

  let huge = String::make(3 * 1024 * 1024, 'a')
  assert_true(s.dispatch("defaults", "set", [Str("big"), Str(huge)]) is Ok(_))
  let big2 = String::make(3 * 1024 * 1024, 'b')
  assert_true(s.dispatch("origin", "set", [Str("k"), Str(big2)]) is Ok(_))
  // origin namespace isolates "defaults:" keys from get/set/keys/clear.
  assert_eq(s.dispatch("origin", "get", [Str("defaults:big")]), Ok(Null))
  assert_true(
    s.dispatch("origin", "set", [Str("defaults:hack"), Str("x")])
    is Err({ code: BadArgs, .. }),
  )
  match s.dispatch("origin", "keys", []) {
    Ok(Str(keys_json)) => assert_false(keys_json.contains("defaults:"))
    _ => fail("expected origin.keys json")
  }
  assert_eq(s.dispatch("origin", "clear", []), Ok(Void))
  match s.dispatch("defaults", "get", [Str("big")]) {
    Ok(Str(v)) => assert_eq(v.length(), 3 * 1024 * 1024)
    _ => fail("expected defaults:big preserved after origin.clear()")
  }
  // MemoryCapSource default DialogBackedFilePanel honors late-bound session.set_wake.
  let late_wakes = Ref(0)
  s.set_wake(fn() { late_wakes.val += 1 })
  assert_eq(s.dispatch("files", "open", [Undef]), Ok(Str("{\"opened\":true}")))
  assert_eq(late_wakes.val, 1)
  s.close()
}

///|
priv struct LargeOffsetFilePanel {
  last_read_offset : Ref[Int64]
  last_write_offset : Ref[Int64]
  payload : Bytes
}

///|
impl @CapSession.FilePanelDriver for LargeOffsetFilePanel with fn file_panel_open(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for LargeOffsetFilePanel with fn file_panel_save(
  _self,
  _m,
) {
  "{\"opened\":true}"
}

///|
impl @CapSession.FilePanelDriver for LargeOffsetFilePanel with fn file_panel_info(
  _self,
) {
  "ready"
}

///|
impl @CapSession.FilePanelDriver for LargeOffsetFilePanel with fn file_panel_read_bytes(
  self,
  _idx,
  offset,
  length,
) {
  self.last_read_offset.val = offset
  let take = if length < self.payload.length() {
    length
  } else {
    self.payload.length()
  }
  self.payload[:take].to_owned()
}

///|
impl @CapSession.FilePanelDriver for LargeOffsetFilePanel with fn file_panel_write(
  self,
  _idx,
  offset,
  data,
) {
  self.last_write_offset.val = offset
  data.length()
}

///|
impl @CapSession.FilePanelDriver for LargeOffsetFilePanel with fn file_panel_poll_done(
  _self,
) {
  None
}

///|
test "files capability supports Int64 Int53 offsets and zero-copy files.readBytesInto" {
  let panel : LargeOffsetFilePanel = {
    last_read_offset: Ref(0L),
    last_write_offset: Ref(0L),
    payload: b"LARGE-OFFSET-DATA",
  }
  let s = @CapSession.CapSession::empty()
  s.mount(
    @CapSession.files_slot,
    @CapSession.files_cap_mount(driver=Some(panel)),
  )
  let large_off = 5_000_000_000L
  assert_eq(
    s.dispatch("files", "readBytes", [
      Number(0.0),
      Number(large_off.to_double()),
      Number(5.0),
    ]),
    Ok(ExternalBytes(b"LARGE")),
  )
  assert_eq(panel.last_read_offset.val, large_off)
  assert_eq(
    s.dispatch("files", "write", [
      Number(0.0),
      Number(large_off.to_double()),
      Str("ok"),
    ]),
    Ok(Int(2)),
  )
  assert_eq(panel.last_write_offset.val, large_off)

  let files_cap = s.mount_by_ns("files").unwrap()
  let ord = files_cap.ops
    .search_by(fn(op) { op.name == "readBytesInto" })
    .unwrap()
  let dest = FixedArray::make(6, b'\x00')
  let out_buf : @CapTable.OutputBuffer = {
    byte_length: fn() { Ok(dest.length()) },
    write: fn(data) {
      if data.length() > dest.length() {
        return Err("overflow")
      }
      for i = 0; i < data.length(); i = i + 1 {
        dest[i] = data[i]
      }
      Ok(data.length())
    },
  }
  assert_eq(
    s.dispatch_ordinal_with_output(
      "files",
      ord,
      [Number(0.0), Number(large_off.to_double()), Undef],
      Some(out_buf),
    ),
    Ok(Int(6)),
  )
  assert_eq(Bytes::from_array(dest), b"LARGE-")
  assert_eq(panel.last_read_offset.val, large_off)
  s.close()
}

///|
priv struct CountingKvDriver {
  entries : Map[String, String]
  keys_calls : Ref[Int32]
}

///|
impl @CapSession.KvStorageDriver for CountingKvDriver with fn kv_get(self, k) {
  self.entries.get(k)
}

///|
impl @CapSession.KvStorageDriver for CountingKvDriver with fn kv_set(self, k, v) {
  self.entries[k] = v
}

///|
impl @CapSession.KvStorageDriver for CountingKvDriver with fn kv_remove(self, k) {
  self.entries.remove(k)
}

///|
impl @CapSession.KvStorageDriver for CountingKvDriver with fn kv_clear(self) {
  self.entries.clear()
}

///|
impl @CapSession.KvStorageDriver for CountingKvDriver with fn kv_keys(self) {
  self.keys_calls.val += 1
  let out : Array[String] = []
  self.entries.each(fn(k, _) { out.push(k) })
  out
}

///|
test "OriginCapHost tracks O(1) incremental quota across set, overwrite, remove, clear, and defaults isolation" {
  let kv : CountingKvDriver = { entries: Map([]), keys_calls: Ref(0), }
  kv.entries["defaults:pre"] = String::make(4 * 1024 * 1024, 'd')
  kv.entries["pre"] = String::make(1024 * 1024, 'p')
  let host = @CapSession.OriginCapHost::new(kv_driver=Some(kv))
  let s = @CapSession.CapSession::empty()
  s.mount(@CapSession.origin_slot, @CapSession.origin_cap_mount(host~))
  s.mount(@CapSession.defaults_slot, @CapSession.defaults_cap_mount(host~))

  // First set lazily initializes used_bytes via 1 kv_keys() call, skipping defaults:.
  assert_eq(kv.keys_calls.val, 0)
  let two_mb = String::make(2 * 1024 * 1024, 'a')
  assert_eq(s.dispatch("origin", "set", [Str("k1"), Str(two_mb)]), Ok(Void))
  assert_eq(kv.keys_calls.val, 1)

  // Overwriting k1 with 3.5 MiB fits because old 2 MiB is subtracted (total = 1 MiB + 3.5 MiB < 5 MiB),
  // and does not re-scan kv_keys().
  let three_half_mb = String::make(3 * 1024 * 1024 + 512 * 1024, 'b')
  assert_eq(
    s.dispatch("origin", "set", [Str("k1"), Str(three_half_mb)]),
    Ok(Void),
  )
  assert_eq(kv.keys_calls.val, 1)

  // Adding another 1 MiB exceeds 5 MiB quota; ground-truth is verified once
  // via kv_keys() before rejecting, leaving cached used_bytes at 4.5 MiB.
  let one_mb = String::make(1024 * 1024, 'c')
  assert_true(
    s.dispatch("origin", "set", [Str("k2"), Str(one_mb)])
    is Err({ code: Internal, .. }),
  )
  assert_eq(kv.keys_calls.val, 2)

  // Removing k1 frees 3.5 MiB in O(1), so 1 MiB now succeeds without re-scanning.
  assert_eq(s.dispatch("origin", "remove", [Str("k1")]), Ok(Void))
  assert_eq(s.dispatch("origin", "set", [Str("k2"), Str(one_mb)]), Ok(Void))
  assert_eq(kv.keys_calls.val, 2)

  // Clear resets quota to 0 while preserving defaults:pre.
  assert_eq(s.dispatch("origin", "clear", []), Ok(Void))
  let calls_after_clear = kv.keys_calls.val
  let four_half_mb = String::make(4 * 1024 * 1024 + 512 * 1024, 'e')
  assert_eq(
    s.dispatch("origin", "set", [Str("big"), Str(four_half_mb)]),
    Ok(Void),
  )
  assert_eq(kv.keys_calls.val, calls_after_clear)
  match s.dispatch("defaults", "get", [Str("pre")]) {
    Ok(Str(v)) => assert_eq(v.length(), 4 * 1024 * 1024)
    _ => fail("expected defaults:pre preserved after origin.clear()")
  }
  s.close()
}

///|
test "SessionScope::allowed_caps filters default, plugin, and ecosystem mounts" {
  let scope = @CapSession.SessionScope::new(
    app_id="scoped.app",
    allowed_caps=Some(["origin", "clipboard"]),
  )
  let s = @CapSession.CapSession::new(
    @CapSession.MemoryCapSource::new(),
    scope~,
  )
  assert_eq(s.mounts().map(fn(m) { m.ns }), ["clipboard", "origin"])
  assert_true(s.dispatch("origin", "set", [Str("k"), Str("v")]) is Ok(_))
  assert_true(
    s.dispatch("fs", "read", [Str("a.txt")]) is Err({ code: Denied, .. }),
  )
  assert_true(
    s.dispatch("ecosystem", "services", []) is Err({ code: Denied, .. }),
  )
  let plugin_slot : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new(
    "com.acme.blocked",
  )
  let plugin_mount = @CapMount.CapMount::new(
    @CapTable.CapTable::new("com.acme.blocked", [
      @CapTable.OpSpec::new("ping", ret=Str, fn(_, _) { Ok(Str("pong")) }),
    ]),
    make_host=fn() { () },
  )
  assert_true(s.try_mount(plugin_slot, plugin_mount) is Err(_))
  s.mount(plugin_slot, plugin_mount)
  assert_true(s.mount_by_ns("com.acme.blocked") is None)
  s.close()
}

///|
fn generated_native_origin_set(
  session : @CapSession.CapSession,
  key : String,
  value : String,
) -> Result[Unit, @HostValue.HostError] {
  let __args : Array[@HostValue.HostArg] = [
    @HostValue.HostArg::Str(key),
    @HostValue.HostArg::Str(value),
  ]
  match session.dispatch("origin", "set", __args) {
    Err(__e) => Err(__e)
    Ok(__ret) =>
      match __ret {
        _ => Ok(())
      }
  }
}

///|
fn generated_native_origin_get(
  session : @CapSession.CapSession,
  key : String,
) -> Result[String?, @HostValue.HostError] {
  let __args : Array[@HostValue.HostArg] = [@HostValue.HostArg::Str(key)]
  match session.dispatch("origin", "get", __args) {
    Err(__e) => Err(__e)
    Ok(__ret) =>
      match __ret {
        Undef | Null => Ok(None)
        Str(__s) => Ok(Some(__s))
        _ =>
          Err(
            @HostValue.HostError::internal(
              "unexpected return type for origin.get",
            ),
          )
      }
  }
}

///|
fn generated_native_files_read_bytes_into(
  session : @CapSession.CapSession,
  index : Int32,
  offset : Int64,
  dest : FixedArray[Byte],
) -> Result[Int32, @HostValue.HostError] {
  let __args : Array[@HostValue.HostArg] = [
    @HostValue.HostArg::Number(index.to_double()),
    @HostValue.HostArg::Number(offset.to_double()),
    @HostValue.HostArg::Undef,
  ]
  let __out_buf : @CapTable.OutputBuffer = {
    byte_length: fn() { Ok(dest.length()) },
    write: fn(__data) {
      if __data.length() > dest.length() {
        return Err("output buffer overflow")
      }
      for __i = 0; __i < __data.length(); __i = __i + 1 {
        dest[__i] = __data[__i]
      }
      Ok(__data.length())
    },
  }
  match
    session.dispatch_with_output(
      "files",
      "readBytesInto",
      __args,
      Some(__out_buf),
    ) {
    Err(__e) => Err(__e)
    Ok(__ret) =>
      match __ret {
        Int(__n) => Ok(__n)
        Number(__n) => Ok(__n.to_int())
        _ =>
          Err(
            @HostValue.HostError::internal(
              "unexpected return type for files.readBytesInto",
            ),
          )
      }
  }
}

///|
fn generated_native_files_write(
  session : @CapSession.CapSession,
  index : Int32,
  offset : Int64,
  data : Bytes,
) -> Result[Int32, @HostValue.HostError] {
  let __args : Array[@HostValue.HostArg] = [
    @HostValue.HostArg::Number(index.to_double()),
    @HostValue.HostArg::Number(offset.to_double()),
    @HostValue.HostArg::Bytes(data),
  ]
  match session.dispatch("files", "write", __args) {
    Err(__e) => Err(__e)
    Ok(__ret) =>
      match __ret {
        Int(__n) => Ok(__n)
        Number(__n) => Ok(__n.to_int())
        _ =>
          Err(
            @HostValue.HostError::internal(
              "unexpected return type for files.write",
            ),
          )
      }
  }
}

///|
fn generated_native_custom_seek64(
  session : @CapSession.CapSession,
  offset : Int64,
  opt_offset : Int64?,
) -> Result[Int64, @HostValue.HostError] {
  let __args : Array[@HostValue.HostArg] = [
    @HostValue.HostArg::Number(offset.to_double()),
    match opt_offset {
      Some(__v) => @HostValue.HostArg::Number(__v.to_double())
      None => @HostValue.HostArg::Undef
    },
  ]
  match session.dispatch("custom.seek", "seek64", __args) {
    Err(__e) => Err(__e)
    Ok(__ret) =>
      match __ret {
        Number(__n) => Ok(__n.to_int64())
        Int(__n) => Ok(__n.to_int64())
        _ =>
          Err(
            @HostValue.HostError::internal(
              "unexpected return type for custom.seek.seek64",
            ),
          )
      }
  }
}

///|
test "CapSession::to_mbt_native_facades emits pure-MoonBit CapSession wrappers" {
  let s = @CapSession.CapSession::memory()
  let facades = s.to_mbt_native_facades()
  assert_eq(facades.length(), 23)
  let origin_entry = facades.search_by(fn(p) { p.0 == "origin" }).unwrap()
  let origin_src = facades[origin_entry].1
  assert_false(origin_src.contains("extern \"js\""))
  assert_true(
    origin_src.contains(
      "pub fn origin_set(session : @CapSession.CapSession, key : String, value : String) -> Result[Unit, @HostValue.HostError]",
    ),
  )
  assert_true(
    origin_src.contains("session.dispatch(\"origin\", \"set\", __args)"),
  )
  let files_entry = facades.search_by(fn(p) { p.0 == "files" }).unwrap()
  let files_src = facades[files_entry].1
  assert_true(
    files_src.contains(
      "pub fn files_read_bytes_into(session : @CapSession.CapSession, index : Int32, offset : Int64, dest : FixedArray[Byte]) -> Result[Int32, @HostValue.HostError]",
    ),
  )
  assert_true(
    files_src.contains(
      "pub fn files_write(session : @CapSession.CapSession, index : Int32, offset : Int64, data : Bytes) -> Result[Int32, @HostValue.HostError]",
    ),
  )
  assert_true(
    files_src.contains("@HostValue.HostArg::Number(offset.to_double())"),
  )
  assert_true(
    files_src.contains(
      "pub fn files_on_file_panel_event(\n  session : @CapSession.CapSession,\n  cb : (String) -> Unit,\n  replay_backlog~ : Bool = true,\n) -> () -> Unit",
    ),
  )
  // Verify the emitted pure-MoonBit native facade shapes compile and execute against CapSession.
  assert_eq(generated_native_origin_set(s, "k", "v"), Ok(()))
  assert_eq(generated_native_origin_get(s, "k"), Ok(Some("v")))
  assert_eq(generated_native_origin_get(s, "missing"), Ok(None))
  s.close()

  // Verify Int64 Int53 native facade round-trip at > 2^32 offsets on files and custom Int53 ops.
  let panel : LargeOffsetFilePanel = {
    last_read_offset: Ref(0L),
    last_write_offset: Ref(0L),
    payload: b"NATIVE-64BIT",
  }
  let s_files = @CapSession.CapSession::empty()
  s_files.mount(
    @CapSession.files_slot,
    @CapSession.files_cap_mount(driver=Some(panel)),
  )
  let custom_slot : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new(
    "custom.seek",
  )
  s_files.mount(
    custom_slot,
    @CapMount.CapMount::new(
      @CapTable.CapTable::new("custom.seek", [
        @CapTable.OpSpec::new(
          "seek64",
          args=[("offset", Int53), ("optOffset", Opt(Int53))],
          ret=Int53,
          fn(_, args) {
            let base = @CapTable.arg_int64(args, 0)
            let delta = match args.get(1) {
              Some(Number(n)) => n.to_int64()
              _ => 0L
            }
            Ok(Number((base + delta).to_double()))
          },
        ),
      ]),
      make_host=fn() { () },
    ),
  )
  let custom_facades = s_files.to_mbt_native_facades()
  let custom_idx = custom_facades
    .search_by(fn(p) { p.0 == "custom.seek" })
    .unwrap()
  assert_true(
    custom_facades[custom_idx].1.contains(
      "pub fn custom__seek_seek64(session : @CapSession.CapSession, offset : Int64, opt_offset : Int64?) -> Result[Int64, @HostValue.HostError]",
    ),
  )
  let large_off = 5_000_000_000L
  let dest = FixedArray::make(6, b'\x00')
  assert_eq(
    generated_native_files_read_bytes_into(s_files, 0, large_off, dest),
    Ok(6),
  )
  assert_eq(Bytes::from_array(dest), b"NATIVE")
  assert_eq(panel.last_read_offset.val, large_off)
  assert_eq(generated_native_files_write(s_files, 0, large_off, b"ok"), Ok(2))
  assert_eq(panel.last_write_offset.val, large_off)
  assert_eq(
    generated_native_custom_seek64(s_files, large_off, Some(42L)),
    Ok(5_000_000_042L),
  )
  assert_eq(
    generated_native_custom_seek64(s_files, large_off, None),
    Ok(large_off),
  )
  s_files.close()
}

///|
test "CapSession allowed_caps tamper-proofing, SessionScope::child, and dispatch_with_output" {
  let raw_allowed = ["origin", "clipboard", "files", "fs"]
  let parent = @CapSession.SessionScope::new(
    app_id="parent.app",
    allowed_caps=Some(raw_allowed),
  )
  // Mutating the caller's original allowlist after SessionScope::new must not escalate.
  raw_allowed.push("tray")
  let s = @CapSession.CapSession::new(
    @CapSession.MemoryCapSource::new(),
    scope=parent,
  )
  // Mutating scope().allowed_caps must not escalate runtime checks.
  match s.scope().allowed_caps {
    Some(xs) => xs.push("tray")
    None => fail("expected Some(allowed_caps)")
  }
  assert_false(s.is_cap_allowed("tray"))
  assert_true(
    s.dispatch("tray", "create", [Str("t")]) is Err({ code: Denied, .. }),
  )
  assert_true(s.dispatch_ordinal("tray", 0, []) is Err({ code: Denied, .. }))
  assert_true(
    s.dispatch_ordinal_with_output("tray", 0, [], None)
    is Err({ code: Denied, .. }),
  )
  assert_true(
    s.dispatch_with_output("tray", "create", [], None)
    is Err({ code: Denied, .. }),
  )

  // SessionScope::child never escalates permissions.
  let inherited = parent.child()
  assert_eq(
    inherited.allowed_caps,
    Some(["origin", "clipboard", "files", "fs"]),
  )
  let narrowed = parent.child(allowed_caps=Some(["clipboard", "tray", "fs"]))
  assert_eq(narrowed.allowed_caps, Some(["clipboard", "fs"]))
  let open_parent = @CapSession.SessionScope::new(app_id="open.app")
  assert_eq(open_parent.child().allowed_caps, None)
  assert_eq(
    open_parent.child(allowed_caps=Some(["origin"])).allowed_caps,
    Some(["origin"]),
  )
  let eco_parent = @CapSession.SessionScope::new(
    app_id="eco.parent",
    allowed_caps=Some(["ecosystem", "ecosystem.*"]),
  )
  let eco_child = eco_parent.child(
    allowed_caps=Some(["ecosystem", "ecosystem.location"]),
  )
  assert_eq(eco_child.allowed_caps, Some(["ecosystem", "ecosystem.location"]))
  let eco_child_filtered = eco_parent.child(
    allowed_caps=Some(["ecosystem", "ecosystem.location", "tray"]),
  )
  assert_eq(
    eco_child_filtered.allowed_caps,
    Some(["ecosystem", "ecosystem.location"]),
  )

  // files.readBytesInto rejects negative index or negative offset with BadArgs.
  let dest = FixedArray::make(4, b'\x00')
  let out_buf : @CapTable.OutputBuffer = {
    byte_length: fn() { Ok(dest.length()) },
    write: fn(data) {
      for i = 0; i < data.length(); i = i + 1 {
        dest[i] = data[i]
      }
      Ok(data.length())
    },
  }
  assert_true(
    s.dispatch_with_output(
      "files",
      "readBytesInto",
      [Number(-1.0), Number(0.0), Undef],
      Some(out_buf),
    )
    is Err({ code: BadArgs, .. }),
  )
  assert_true(
    s.dispatch_with_output(
      "files",
      "readBytesInto",
      [Number(0.0), Number(-1.0), Undef],
      Some(out_buf),
    )
    is Err({ code: BadArgs, .. }),
  )

  // dispatch_with_output resolves op dynamically by name and honors OutputBuffer.
  assert_eq(
    s.dispatch("fs", "write", [Str("dyn.txt"), Str("hello-dyn")]),
    Ok(Int(0)),
  )
  assert_eq(
    s.dispatch_with_output(
      "fs",
      "readInto",
      [Str("dyn.txt"), Number(6.0), Undef],
      Some(out_buf),
    ),
    Ok(Str("{\"n\":3,\"size\":9,\"eof\":true}")),
  )
  assert_eq(Bytes::from_array(dest[:3]), b"dyn")
  assert_true(
    s.dispatch_with_output("fs", "noSuchOp", [], None)
    is Err({ code: UnsupportedOp, .. }),
  )
  s.close()
  assert_true(
    s.dispatch_with_output("fs", "readInto", [], None)
    is Err({ code: Closed, .. }),
  )
}

///|
test "CapSession::to_mbt_native_facades disambiguates case-variant namespace prefixes" {
  let s = @CapSession.CapSession::empty()
  let slot_a : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new("appLinks")
  let slot_b : @CapMount.CapSlot[Unit] = @CapMount.CapSlot::new("app_links")
  s.mount(
    slot_a,
    @CapMount.CapMount::new(
      @CapTable.CapTable::new("appLinks", [
        @CapTable.OpSpec::new("open", ret=Bool, fn(_, _) { Ok(Bool(true)) }),
      ]),
      make_host=fn() { () },
    ),
  )
  s.mount(
    slot_b,
    @CapMount.CapMount::new(
      @CapTable.CapTable::new("app_links", [
        @CapTable.OpSpec::new("open", ret=Bool, fn(_, _) { Ok(Bool(true)) }),
      ]),
      make_host=fn() { () },
    ),
  )
  let facades = s.to_mbt_native_facades()
  assert_eq(facades.length(), 2)
  assert_true(facades[0].1.contains("pub fn app_links_open("))
  assert_true(facades[1].1.contains("pub fn app_links_2_open("))
  s.close()
}
