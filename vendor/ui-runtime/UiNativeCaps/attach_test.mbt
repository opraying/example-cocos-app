///|
priv enum TrayAppMsg {
  Create
  Created(Bool)
  Clicked(Json)
  Failed(@CapError.CapError)
}

///|
test "attach_cap_session pumps, step_frame flushes UI, and close_on_dispose=true closes session" {
  let td = @Tray.MemoryTrayDriver::new()
  let caps = @CapSession.CapSession::new({
    ..@CapBundle.NativeCapBundle::memory(),
    tray: td,
  })
  let comp : @Ui.UiComp[Unit, String, TrayAppMsg, @Ui.Provided[@CapsUi.TrayCap]] = @Ui.UiComp::make(
    "NativeTrayApp",
    init=fn(ctx) { ctx.set("idle") },
    update=fn(ctx, msg) {
      match msg {
        Create =>
          ctx.run_one(
            @CapsUi.tray_create_cmd.issue_match(
              ("dock", Some("Dock")),
              on_success=fn(ok) { Created(ok) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Created(ok) => ctx.set("ready:\{ok}")
        Clicked(ev) => ctx.set("clicked:\{ev.stringify()}")
        Failed(e) => ctx.set("err:\{e}")
      }
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.tray_events_sub.subscribe((), fn(j) { Clicked(j) })]
    },
    view=fn(_h, txt) {
      @Ui.ViewBuilder::make("ui:label")
      .prop_str("testid", "tray-status")
      .prop_str("text", txt)
      .to_node()
    },
  )
  let mock = @HostTesting.MockNativeHost::new(
    viewport_w=480.0,
    viewport_h=320.0,
  )
  let root = @UiNativeReconciler.mount_root_host(
    mock.host_ops(),
    comp.provide(@CapsUi.tray_layer(caps)),
    (),
  )
  let attached = @UiNativeCaps.attach_cap_session(
    root,
    caps,
    close_on_dispose=true,
  )
  root.send(Create)
  root.flush()
  assert_eq(td.active_count(), 1)
  assert_true(
    caps.dispatch("tray", "setMenu", [
      Str("dock"),
      Str("[{\"id\":\"prefs\",\"label\":\"Prefs\"}]"),
    ])
    is Ok(Bool(true)),
  )
  let native_id = caps.host(@CapSession.tray_slot).unwrap().native_id("dock")
  assert_true(td.simulate_item_click(native_id, "prefs"))
  // step_frame pumps AND flushes dirty UI updates automatically!
  ignore(attached.step_frame())
  let lbl = mock.node_by_testid("tray-status").unwrap()
  match mock.prop_of(lbl, "text") {
    Some(Text(s)) => assert_true(s.contains("\"itemId\":\"prefs\""))
    _ => fail("expected text prop on tray-status")
  }
  root.dispose()
  assert_true(caps.is_closed())
  assert_eq(td.active_count(), 0)
}

///|
test "two windows share CapSession safely without clobbering wake or killing sibling on close, plus schedule_main" {
  let primary_wakes = Ref(0)
  let caps = @CapSession.CapSession::new(
    @CapBundle.NativeCapBundle::memory(),
    scope=@CapSession.SessionScope::new(wake=fn() { primary_wakes.val += 1 }),
  )
  let slot : @CapMount.CapSlot[Array[@CapMount.CapEvent]] = @CapMount.CapSlot::new(
    "com.acme.ping",
  )
  let mount = @CapMount.CapMount::new(
    @CapTable.CapTable::new("com.acme.ping", [], events=[
      @CapTable.EventSpec::new("tick", Str),
    ]),
    make_host=fn() { [] },
    take_events=fn(q) {
      let out = q.copy()
      q.clear()
      out
    },
    has_pending=fn(q) { !q.is_empty() },
  )
  assert_true(caps.try_mount(slot, mount) is Ok(_))

  let mk_comp = fn(
    testid : String,
  ) -> @Ui.UiComp[Unit, String, Json, @Ui.Provided[@CapsUi.CapSessionCap]] {
    @Ui.UiComp::make(
      "WinPing",
      init=fn(ctx) { ctx.set("init") },
      update=fn(ctx, ev) { ctx.set(ev.stringify()) },
      subscriptions=fn(_m, _p) {
        [
          @CapsUi.cap_ns_channel_sub.subscribe(("com.acme.ping", "tick"), fn(
            j,
          ) {
            j
          }),
        ]
      },
      view=fn(_h, s) {
        @Ui.ViewBuilder::make("ui:label")
        .prop_str("testid", testid)
        .prop_str("text", s)
        .to_node()
      },
    )
  }

  let m1 = @HostTesting.MockNativeHost::new()
  let m2 = @HostTesting.MockNativeHost::new()
  let r1 = @UiNativeReconciler.mount_root_host(
    m1.host_ops(),
    mk_comp("w1").provide(@CapsUi.cap_session_layer(caps)),
    (),
  )
  let r2 = @UiNativeReconciler.mount_root_host(
    m2.host_ops(),
    mk_comp("w2").provide(@CapsUi.cap_session_layer(caps)),
    (),
  )
  let main_q : Array[() -> Unit] = []
  let _a1 = @UiNativeCaps.attach_cap_session(r1, caps, schedule_main=fn(task) {
    main_q.push(task)
  })
  let _a2 = @UiNativeCaps.attach_cap_session(r2, caps)
  r1.flush()
  r2.flush()

  // Close window 2: SessionScope wake and window 1 remain intact!
  r2.dispose()
  assert_false(caps.is_closed())

  caps
  .host(slot)
  .unwrap()
  .push({ channel: "tick", payload: Json::string("ping-1"), })
  caps.wake()
  assert_eq(primary_wakes.val, 1)
  // Window 1 queued wake onto schedule_main rather than running on background thread.
  assert_eq(main_q.length(), 1)
  main_q[0]()
  match m1.prop_of(m1.node_by_testid("w1").unwrap(), "text") {
    Some(Text(s)) => assert_true(s.contains("ping-1"))
    _ => fail("expected window 1 label update")
  }
  r1.dispose()
  caps.close()
}
