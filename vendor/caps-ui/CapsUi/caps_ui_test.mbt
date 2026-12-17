///|
priv enum ClipMsg {
  Write(String)
  Read
  GotRead(String)
  Failed(@CapError.CapError)
}

///|
priv enum TrayMsg {
  Create
  Created(Bool)
  TrayEv(Json)
  Failed(@CapError.CapError)
}

///|
test "CapsUi layers isolate Clipboard and Tray per CapSession instance" {
  let td = @Tray.MemoryTrayDriver::new()
  let s1 = @CapSession.CapSession::new({
    ..@CapBundle.NativeCapBundle::memory(),
    tray: td,
  })
  let s2 = @CapSession.CapSession::new({
    ..@CapBundle.NativeCapBundle::memory(),
    tray: td,
  })

  let clip_comp : @Ui.UiComp[
    Array[String],
    String,
    ClipMsg,
    @Ui.Provided[@CapsUi.ClipboardCap],
  ] = @Ui.UiComp::make(
    "ClipProbe",
    init=fn(ctx) { ctx.set("") },
    update=fn(ctx, msg) {
      match msg {
        Write(s) =>
          ctx.run_one(
            @CapsUi.clipboard_write_cmd.issue_match(
              s,
              on_success=fn(_) { Read },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Read =>
          ctx.run_one(
            @CapsUi.clipboard_read_cmd.issue_match(
              (),
              on_success=fn(v) { GotRead(v) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        GotRead(v) => {
          ctx.props().push(v)
          ctx.set(v)
        }
        Failed(e) => {
          ctx.props().push(e.to_string())
          ctx.set(ctx.model())
        }
      }
    },
    view=fn(h, v) { h.text(v) },
  )

  let log1 : Array[String] = []
  let log2 : Array[String] = []
  let t1 = @Ui.MountedTree::mount(
    clip_comp.provide(@CapsUi.clipboard_layer(s1)),
    log1,
    @Ui.RuntimeContext::new(),
  )
  let t2 = @Ui.MountedTree::mount(
    clip_comp.provide(@CapsUi.clipboard_layer(s2)),
    log2,
    @Ui.RuntimeContext::new(),
  )
  t1.send(Write("from-1"))
  t2.send(Write("from-2"))
  assert_eq(log1, ["from-1"])
  assert_eq(log2, ["from-2"])
  t1.dispose()
  t2.dispose()

  let tray_log1 : Array[String] = []
  let tray_log2 : Array[String] = []
  let tray_comp : @Ui.UiComp[
    Array[String],
    Int32,
    TrayMsg,
    @Ui.Provided[@CapsUi.TrayCap],
  ] = @Ui.UiComp::make(
    "TrayProbe",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) {
      match msg {
        Create =>
          ctx.run_one(
            @CapsUi.tray_create_cmd.issue_match(
              ("main", Some("App")),
              on_success=fn(ok) { Created(ok) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Created(ok) => {
          ctx.props().push("created:\{ok}")
          ctx.set(ctx.model() + 1)
        }
        TrayEv(payload) => {
          ctx.props().push(payload.stringify())
          ctx.set(ctx.model() + 1)
        }
        Failed(e) => {
          ctx.props().push(e.to_string())
          ctx.set(ctx.model())
        }
      }
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.tray_events_sub.subscribe((), fn(j) { TrayEv(j) })]
    },
    view=fn(h, n) { h.text(n.to_string()) },
  )

  let rt1 = @Ui.MountedTree::mount(
    tray_comp.provide(@CapsUi.tray_layer(s1)),
    tray_log1,
    @Ui.RuntimeContext::new(),
  )
  let rt2 = @Ui.MountedTree::mount(
    tray_comp.provide(@CapsUi.tray_layer(s2)),
    tray_log2,
    @Ui.RuntimeContext::new(),
  )
  ignore(rt1.render())
  ignore(rt2.render())
  rt1.send(Create)
  rt2.send(Create)
  assert_true(
    s1.dispatch("tray", "setMenu", [
      Str("main"),
      Str("[{\"id\":\"open\",\"label\":\"Open\"}]"),
    ])
    is Ok(Bool(true)),
  )
  let native_id_1 = s1.host(@CapSession.tray_slot).unwrap().native_id("main")
  assert_true(td.simulate_item_click(native_id_1, "open"))
  ignore(s1.pump())
  ignore(s2.pump())
  assert_eq(tray_log1.length(), 2)
  assert_true(tray_log1[1].contains("\"trayId\":\"main\""))
  assert_eq(tray_log2, ["created:true"])

  // Launch deep-link replay through AppLinksLayer without touching any global state.
  let links = @AppLinks.DeepLinkHost::new()
  links.push_url("myapp://launch/item")
  let bundle_links : @CapBundle.NativeCapBundle = {
    ..@CapBundle.NativeCapBundle::memory(),
    app_links: links,
  }
  let s_links = @CapSession.CapSession::new(bundle_links)
  let seen_urls : Array[String] = []
  let link_comp : @Ui.UiComp[
    Array[String],
    Int32,
    Json,
    @Ui.Provided[@CapsUi.AppLinksCap],
  ] = @Ui.UiComp::make(
    "LinkProbe",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, pl) {
      ctx.props().push(pl.stringify())
      ctx.set(ctx.model() + 1)
    },
    subscriptions=fn(_m, _p) {
      [@CapsUi.deep_link_events_sub.subscribe((), fn(j) { j })]
    },
    view=fn(h, n) { h.text(n.to_string()) },
  )
  let rl = @Ui.MountedTree::mount(
    link_comp.provide(@CapsUi.app_links_layer(s_links)),
    seen_urls,
    @Ui.RuntimeContext::new(),
  )
  ignore(rl.render())
  ignore(s_links.pump())
  assert_true(
    seen_urls.length() == 1 && seen_urls[0].contains("myapp://launch/item"),
  )
  rl.dispose()
  rt1.dispose()
  rt2.dispose()
  s_links.close()
  s1.close()
  s2.close()
}

///|
test "cap_ns_channel_sub isolates same-named channels across namespaces in one CapSession" {
  let sess = @CapSession.CapSession::memory()
  let slot_a : @CapMount.CapSlot[Array[@CapMount.CapEvent]] = @CapMount.CapSlot::new(
    "com.acme.alpha",
  )
  let slot_b : @CapMount.CapSlot[Array[@CapMount.CapEvent]] = @CapMount.CapSlot::new(
    "com.acme.beta",
  )
  let mk = fn(ns : String) {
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
  assert_true(sess.try_mount(slot_a, mk("com.acme.alpha")) is Ok(_))
  assert_true(sess.try_mount(slot_b, mk("com.acme.beta")) is Ok(_))

  let seen_a : Array[String] = []
  let seen_b : Array[String] = []
  let mk_probe = fn(
    ns : String,
  ) -> @Ui.UiComp[
    Array[String],
    Int32,
    Json,
    @Ui.Provided[@CapsUi.CapSessionCap],
  ] {
    @Ui.UiComp::make(
      "NsProbe",
      init=fn(ctx) { ctx.set(0) },
      update=fn(ctx, j) {
        ctx.props().push(j.stringify())
        ctx.set(ctx.model() + 1)
      },
      subscriptions=fn(_m, _p) {
        [@CapsUi.cap_ns_channel_sub.subscribe((ns, "status"), fn(j) { j })]
      },
      view=fn(h, n) { h.text(n.to_string()) },
    )
  }
  let root : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "NsRoot",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _m) { ctx.set(()) },
    view=fn(h, _) {
      @Ui.ViewBuilder::make("box").children([
        h.child(
          mk_probe("com.acme.alpha").provide(@CapsUi.cap_session_layer(sess)),
          seen_a,
          key="a",
        ),
        h.child(
          mk_probe("com.acme.beta").provide(@CapsUi.cap_session_layer(sess)),
          seen_b,
          key="b",
        ),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(root, (), @Ui.RuntimeContext::new())
  ignore(tree.render())
  sess
  .host(slot_a)
  .unwrap()
  .push({ channel: "status", payload: Json::string("from-alpha"), })
  sess
  .host(slot_b)
  .unwrap()
  .push({ channel: "status", payload: Json::string("from-beta"), })
  ignore(sess.pump())
  assert_eq(seen_a, ["\"from-alpha\""])
  assert_eq(seen_b, ["\"from-beta\""])
  tree.dispose()
  sess.close()
}

///|
priv enum KvMsg {
  Set(String, String)
  Get(String)
  Remove(String)
  Got(String?)
  Done(String)
  Failed(@CapError.CapError)
}

///|
test "kv_layer routes through origin dispatch and respects session isolation" {
  let s1 = @CapSession.CapSession::memory()
  let s2 = @CapSession.CapSession::memory()
  let log1 : Array[String] = []
  let log2 : Array[String] = []
  let kv_comp : @Ui.UiComp[
    Array[String],
    Int32,
    KvMsg,
    @Ui.Provided[@CapsUi.KvCap],
  ] = @Ui.UiComp::make(
    "KvProbe",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) {
      match msg {
        Set(k, v) =>
          ctx.run_one(
            @CapsUi.kv_set_cmd.issue_match(
              (k, v),
              on_success=fn(_) { Done("set:" + k) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Get(k) =>
          ctx.run_one(
            @CapsUi.kv_get_cmd.issue_match(k, on_success=fn(v) { Got(v) }, on_failure=fn(
              e,
            ) {
              Failed(e)
            }),
          )
        Remove(k) =>
          ctx.run_one(
            @CapsUi.kv_remove_cmd.issue_match(
              k,
              on_success=fn(_) { Done("rm:" + k) },
              on_failure=fn(e) { Failed(e) },
            ),
          )
        Got(Some(v)) => {
          ctx.props().push("some:" + v)
          ctx.set(ctx.model() + 1)
        }
        Got(None) => {
          ctx.props().push("none")
          ctx.set(ctx.model() + 1)
        }
        Done(tag) => {
          ctx.props().push(tag)
          ctx.set(ctx.model() + 1)
        }
        Failed(e) => {
          ctx.props().push(e.to_string())
          ctx.set(ctx.model())
        }
      }
    },
    view=fn(h, n) { h.text(n.to_string()) },
  )
  let t1 = @Ui.MountedTree::mount(
    kv_comp.provide(@CapsUi.kv_layer(s1)),
    log1,
    @Ui.RuntimeContext::new(),
  )
  let t2 = @Ui.MountedTree::mount(
    kv_comp.provide(@CapsUi.kv_layer(s2)),
    log2,
    @Ui.RuntimeContext::new(),
  )
  t1.send(Set("k", "v1"))
  t1.send(Get("k"))
  t2.send(Get("k"))
  t1.send(Remove("k"))
  t1.send(Get("k"))
  assert_eq(log1, ["set:k", "some:v1", "rm:k", "none"])
  assert_eq(log2, ["none"])
  t1.dispose()
  t2.dispose()
  s1.close()
  s2.close()
}
