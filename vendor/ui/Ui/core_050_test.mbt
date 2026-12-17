///|
#derive(Eq, Debug)
enum CatchAllRoute {
  CaHome
  CaItem(String)
  CaNotFound(String)
}

///|
test "#11229 query_cache_layer scopes query caches to component subtrees" {
  let fetches = Ref(0)
  let data_q : @Ui.BoundQuery[String, String, Core040Err] = @Ui.BoundQuery::make_sync(
    "scoped/item",
    fn(k) {
      fetches.val += 1
      k + "#" + fetches.val.to_string()
    },
  )
  let qslot = data_q.slot("item", fn(p : String, _m : Unit) { Some(p) })
  let mut_cmd : @Ui.CmdService[Unit, Unit, Core040Err, @Ui.NoEnv] = @Ui.CmdService::make(
    "scoped/bump",
    invalidates=fn(_) { [data_q.target()] },
  )
  let pane = @Ui.UiComp::make(
      "ScopedPane",
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, trigger : Bool) {
        if trigger {
          ctx.run_one(
            mut_cmd.issue_match((), on_success=fn(_) { false }, on_failure=fn(
              _,
            ) {
              false
            }),
          )
        } else {
          ctx.set(())
        }
      },
      queries=[qslot.decl()],
      view=fn(h, _) {
        let txt = qslot.read(h).value().unwrap_or("none")
        h.el("button").on_click(true).text_child(txt)
      },
    )
    .provide_query(data_q)
    .provide(mut_cmd.to_layer_sync(fn(_) { () }))
    .provide(@Ui.query_cache_layer())

  let root : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "TwoPanes",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      h
      .el("div")
      .children([
        h.child(pane, "same", key="left"),
        h.text("|"),
        h.child(pane, "same", key="right"),
      ])
    },
  )
  let tree = @Ui.MountedTree::mount(root, (), @Ui.RuntimeContext::new())
  let r1 = tree.render()
  // Each scoped subtree gets its own fresh cache -> 2 fetches!
  assert_eq(extract_text(r1), "same#1|same#2")
  assert_eq(fetches.val, 2)
  // Clicking left button invalidates ONLY left's scoped cache -> right stays at same#2!
  assert_true(fire_first_button(r1))
  assert_eq(extract_text(tree.render()), "same#3|same#2")
  assert_eq(fetches.val, 3)
  tree.dispose()
}

///|
test "#11259 stream queries persist latest value across sessions and #11212 flushes on hide" {
  let store = @Ui.QueryStore::memory()
  let cfg = @Ui.QueryPersistenceConfig::make(
    prefix="stream/u1",
    max_age_ms=60_000L,
    version="v1",
    batch_writes=true,
  )
  let bus1 : @Ui.PubSub[Int32] = @Ui.PubSub::unbounded()
  let stream_q1 : @Ui.BoundQuery[Unit, Int32, Core040Err] = @Ui.BoundQuery::from_pubsub(
    "live/score",
    bus1,
    value_codec=@Ui.Codec::json(),
    persist=true,
  )
  let slot1 = stream_q1.slot("score", fn(_p : Unit, _m : Unit) { Some(()) })
  let app1 = @Ui.UiComp::make(
      "StreamPersist1",
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _ : Unit) { ctx.set(()) },
      queries=[slot1.decl()],
      view=fn(h, _) {
        let v = slot1
          .read(h)
          .value()
          .map(fn(n) { n.to_string() })
          .unwrap_or("none")
        h.text(v)
      },
    )
    .provide_query(stream_q1)
    .provide(@Ui.QueryPersistence::to_layer(store, cfg))

  let rt1 = @Ui.RuntimeContext::new()
  let t1 = @Ui.MountedTree::mount(app1, (), rt1)
  assert_eq(extract_text(t1.render()), "none")
  ignore(bus1.publish(99))
  assert_eq(extract_text(t1.render()), "99")
  // Batched write has not flushed to store while app is still visible!
  assert_eq(store.keys().length(), 0)
  // App becomes hidden -> flushes persisted writes immediately (#11212)!
  rt1.set_visible(false)
  assert_eq(store.keys().length(), 1)
  // Saving while hidden writes immediately too!
  ignore(bus1.publish(123))
  t1.dispose()

  // Session 2: fresh PubSub with no emissions yet -> restores persisted 123 immediately (#11259)!
  let bus2 : @Ui.PubSub[Int32] = @Ui.PubSub::unbounded()
  let stream_q2 : @Ui.BoundQuery[Unit, Int32, Core040Err] = @Ui.BoundQuery::from_pubsub(
    "live/score",
    bus2,
    value_codec=@Ui.Codec::json(),
    persist=true,
  )
  let slot2 = stream_q2.slot("score", fn(_p : Unit, _m : Unit) { Some(()) })
  let app2 = @Ui.UiComp::make(
      "StreamPersist2",
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _ : Unit) { ctx.set(()) },
      queries=[slot2.decl()],
      view=fn(h, _) {
        let v = slot2
          .read(h)
          .value()
          .map(fn(n) { n.to_string() })
          .unwrap_or("none")
        h.text(v)
      },
    )
    .provide_query(stream_q2)
    .provide(@Ui.QueryPersistence::to_layer(store, cfg))
  let t2 = @Ui.MountedTree::mount(app2, (), @Ui.RuntimeContext::new())
  assert_eq(extract_text(t2.render()), "123")
  ignore(bus2.publish(200))
  assert_eq(extract_text(t2.render()), "200")
  t2.dispose()
}

///|
test "#11288 query args receive SharedReads and refetch when shared state updates" {
  let tenant_slot : @Ui.SharedSlot[String, Unit] = @Ui.SharedSlot::make(
    "tenant",
    default="acme",
  )
  let items_q : @Ui.BoundQuery[String, String, Core040Err] = @Ui.BoundQuery::make_sync(
    "tenant/items",
    fn(tenant) { "items:" + tenant },
  )
  let qslot = items_q.slot_with_reads("items", fn(_p : Unit, _m : Unit, reads) {
    Some(reads.read(tenant_slot))
  })
  let child : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "TenantReader",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    queries=[qslot.decl()],
    view=fn(h, _) { h.text(qslot.read(h).value().unwrap_or("empty")) },
  ).provide_query(items_q)
  let parent : @Ui.UiComp[Unit, String, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "TenantHost",
    init=fn(ctx) { ctx.set("alpha") },
    update=fn(ctx, next) { ctx.set(next) },
    shares=[tenant_slot.bind(project=fn(m) { m })],
    view=fn(h, _) { h.child(child, (), key="r") },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  assert_eq(extract_text(tree.render()), "items:alpha")
  tree.send("beta")
  assert_eq(extract_text(tree.render()), "items:beta")
  tree.dispose()
}

///|
test "#11261 router_unsettled_sub defers settlement, #11209 restore flag, and #11228 same-route replace" {
  // #11209 restore=false skips history snapshots
  let rt_no_restore = @Ui.RuntimeContext::new(initial_url="/a", restore=false)
  assert_false(rt_no_restore.restore_enabled())
  rt_no_restore.save_history_snapshot(Json::string("snap"))
  assert_eq(rt_no_restore.history_snapshot(0), None)

  let rt_restore = @Ui.RuntimeContext::new(initial_url="/a", restore=true)
  assert_true(rt_restore.restore_enabled())
  rt_restore.save_history_snapshot(Json::string("snap"))
  assert_eq(rt_restore.history_snapshot(0), Some(Json::string("snap")))

  // #11261 Router.unsettled + #11228 same-route replace
  let app : @Ui.UiComp[Unit, (Bool, Array[@Ui.SettledNav]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "UnsettledRouterApp",
    init=fn(ctx) { ctx.set((true, [])) },
    update=fn(ctx, msg) {
      let (holding, settled) = ctx.model()
      if msg == "release" {
        ctx.set((false, settled))
      } else if msg == "hold" {
        ctx.set((true, settled))
      } else if msg == "push-1" {
        ctx.run_one(@Ui.router_push_cmd("/page1"))
      } else if msg == "push-2" {
        ctx.run_one(@Ui.router_push_cmd("/page2?utm=1"))
      } else if msg == "replace-same" {
        ctx.run_one(@Ui.router_replace_cmd("/page2"))
      } else if msg.has_prefix("S:") {
        let parts = msg[2:].to_owned()
        let next = settled.copy()
        // Parse compact marker stored via router_settled_sub
        let quiet = parts.has_suffix(":q")
        let url = if quiet {
          parts[:parts.length() - 2].to_owned()
        } else {
          parts
        }
        next.push({ url, from: "", index: 0, quiet, scroll: !quiet, })
        ctx.set((holding, next))
      } else {
        ctx.set((holding, settled))
      }
    },
    subscriptions=fn(st, _p) {
      let subs : Array[@Ui.SubItem[String, @Ui.NoEnv]] = [
        @Ui.router_settled_sub(fn(nav) {
          "S:" + nav.url + (if nav.quiet { ":q" } else { "" })
        }),
      ]
      if st.0 {
        subs.push(@Ui.router_unsettled_sub())
      }
      subs
    },
    view=fn(h, st) { h.text(st.1.length().to_string()) },
  )
  let rt = @Ui.RuntimeContext::new(initial_url="/init")
  let tree = @Ui.MountedTree::mount(app, (), rt)
  // Initial settlement is held while router_unsettled_sub is active!
  assert_eq(tree.model().1.length(), 0)
  // Navigate to /page1 then /page2?utm=1 while held -> /page1 is superseded!
  tree.send("push-1")
  tree.send("push-2")
  assert_eq(rt.current_url(), "/page2?utm=1")
  assert_eq(tree.model().1.length(), 0)
  // Release hold -> ONLY latest navigation (/page2?utm=1) settles!
  tree.send("release")
  assert_eq(tree.model().1.length(), 1)
  assert_eq(tree.model().1[0].url, "/page2?utm=1")
  assert_false(tree.model().1[0].quiet)

  // #11228: same-pathname replace rewrites current entry URL without bumping nav_index and settles quietly!
  let idx_before = rt.nav_index()
  tree.send("replace-same")
  assert_eq(rt.current_url(), "/page2")
  assert_eq(rt.nav_index(), idx_before)
  assert_eq(tree.model().1.length(), 2)
  assert_eq(tree.model().1[1].url, "/page2")
  assert_true(tree.model().1[1].quiet)
  tree.dispose()
}

///|
test "#11215 malformed path escapes route to catch-all and #11422 URL preprocessing is linear" {
  let routes = @Ui.TypedRoutes::make(
    [
      ("Home", @Ui.UiRoute::make("/")),
      ("Item", @Ui.UiRoute::make("/items/:id")),
      ("NotFound", @Ui.UiRoute::make("/*")),
    ],
    decode=fn(m) {
      match m.tag() {
        "Home" => Some(CaHome)
        "Item" =>
          match m.param("id") {
            Some(id) => Some(CaItem(id))
            None => None
          }
        "NotFound" => Some(CaNotFound(m.param("*").unwrap_or("")))
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        CaHome => @Ui.MatchedRoute::make("Home")
        CaItem(id) => @Ui.MatchedRoute::make("Item", params=[("id", id)])
        CaNotFound(rest) =>
          @Ui.MatchedRoute::make("NotFound", params=[("*", rest)])
      }
    },
  )
  // Valid percent escape decodes cleanly
  assert_eq(routes.parse("/items/hello%20world"), Some(CaItem("hello world")))
  // Malformed percent escape routes to catch-all preserving raw segment (#11215)
  assert_eq(routes.parse("/items/%ZZ"), Some(CaNotFound("items/%ZZ")))
  assert_eq(routes.parse("/items/%E0%A4%A"), Some(CaNotFound("items/%E0%A4%A")))
  // Without catch-all, malformed escape returns None
  let strict_routes = @Ui.TypedRoutes::make(
    [("Item", @Ui.UiRoute::make("/items/:id"))],
    decode=fn(m) { m.param("id").map(fn(id) { CaItem(id) }) },
    encode=fn(_) { @Ui.MatchedRoute::make("Item") },
  )
  assert_eq(strict_routes.parse("/items/%ZZ"), None)

  // #11422: Linear time on 30,000 trailing slashes and 10,000 repeated search params
  let slashes = StringBuilder()
  slashes.write_string("/items/ok")
  for _ in 0..<30_000 {
    slashes.write_char('/')
  }
  assert_eq(routes.parse(slashes.to_string()), Some(CaItem("ok")))

  let qbuf = StringBuilder()
  for i in 0..<10_000 {
    if i > 0 {
      qbuf.write_char('&')
    }
    qbuf.write_string("k=1")
  }
  match @Ui.parse_search_params(qbuf.to_string()) {
    Some(map) =>
      match map.get("k") {
        Some(vals) => assert_eq(vals.length(), 10_000)
        None => abort("missing k")
      }
    None => abort("expected valid search params")
  }
}

///|
test "#11390 UiComp::with_providers chains app-wide shared providers and preserves state on snapshot restore" {
  let auth_slot : @Ui.SharedSlot[String, Unit] = @Ui.SharedSlot::make(
    "auth",
    default="anon",
  )
  let theme_slot : @Ui.SharedSlot[String, String] = @Ui.SharedSlot::make(
    "theme",
    default="light",
  )
  let auth_provider : @Ui.UiComp[String, String, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "AuthProvider",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    shares=[auth_slot.bind(project=fn(m) { m })],
    view=fn(_h, _) { @Ui.ViewNode::empty() },
  )
  let theme_provider : @Ui.UiComp[Unit, String, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "ThemeProvider",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) { ctx.set("solarized") },
    update=fn(ctx, next) { ctx.set(next) },
    shares=[theme_slot.bind(project=fn(m) { m }, on_message=fn(s) { Some(s) })],
    view=fn(_h, _) { @Ui.ViewNode::empty() },
  )
  let leaf : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "AppLeaf",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) {
      ctx.set(()).run_one(@Ui.send_shared(theme_slot, "nord"))
    },
    view=fn(h, _) {
      let u = h.read_shared(auth_slot)
      let t = h.read_shared(theme_slot)
      h.el("button").on_click(()).text_child("\{u}@\{t}")
    },
  )
  let shell : @Ui.UiComp[String, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "Shell",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) { h.child(leaf, (), key="l") },
  )
  let app = shell
    .with_providers([@Ui.ProviderEntry::unit(theme_provider)])
    .with_providers([
      @Ui.ProviderEntry::make(auth_provider, props=fn(hp, _hm) { hp }),
    ])
  let tree = @Ui.MountedTree::mount(app, "alice", @Ui.RuntimeContext::new())
  let r1 = tree.render()
  assert_eq(extract_text(r1), "alice@solarized")
  // Child sends upward shared msg to ThemeProvider!
  assert_true(fire_first_button(r1))
  assert_eq(extract_text(tree.render()), "alice@nord")
  // Snapshot export + restore preserves provider models!
  let snap = tree.export_state_json()
  tree.dispose()
  let tree2 = @Ui.MountedTree::mount(
    app,
    "alice",
    @Ui.RuntimeContext::new(hydrated_state=snap),
  )
  assert_eq(extract_text(tree2.render()), "alice@nord")
  tree2.dispose()
}

///|
test "ViewBuilder::prop_bytes stores and overwrites PropValue::Bytes" {
  let b : @Ui.ViewBuilder[Unit, Unit] = @Ui.ViewBuilder::make(
      "ui:custom:canvas",
    )
    .prop_bytes("batch", b"HDB1")
    .prop_bytes("batch", b"HDB1\x01")
  match b.to_node().to_vnode() {
    Element(props~, ..) =>
      assert_eq(props, [("batch", @Ui.PropValue::Bytes(b"HDB1\x01"))])
    _ => fail("expected Element VNode")
  }
}
