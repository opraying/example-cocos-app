///|
suberror Core040Err {
  Offline(String)
}

///|
test "Feature swaps UiComp and UiEmitComp implementations via Layer and supports fallback" {
  let banner_feat : @Ui.Feature[String, Unit] = @Ui.Feature::make("Banner")
  let picker_feat : @Ui.Feature[String, String] = @Ui.Feature::make("Picker")

  let prod_banner = @Ui.UiComp::make(
    "ProdBanner",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg : Unit) { ctx.set(ctx.model()) },
    view=fn(h, _m) { h.text("PROD:" + h.props()) },
  )
  let fake_banner = @Ui.UiComp::make(
    "FakeBanner",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg : Unit) { ctx.set(ctx.model()) },
    view=fn(h, _m) { h.text("FAKE:" + h.props()) },
  )
  let picker_impl = @Ui.UiEmitComp::make(
    "ProdPicker",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg : Unit) { ctx.emit("picked:" + ctx.props()) },
    view=fn(h, _m) {
      h.el("button").on_click(()).text_child("pick-" + h.props())
    },
  )

  let parent = @Ui.UiComp::make(
    "Parent",
    init=fn(ctx) { ctx.set("none") },
    update=fn(ctx, msg : String) { ctx.set(msg) },
    view=fn(h, m) {
      h
      .el("div")
      .children([
        h.feature(banner_feat, h.props(), fallback=() => h.text("NO_BANNER")),
        h.feature_on(picker_feat, h.props(), on_emit=fn(ev) { Some(ev) }),
        h.text("|" + m),
      ])
    },
  )

  // Without layer -> fallback renders
  let rt0 = @Ui.RuntimeContext::new()
  let t0 = @Ui.MountedTree::mount(parent, "hello", rt0)
  match t0.render() {
    RElement(children~, ..) =>
      match children[0] {
        RText(s) => assert_eq(s, "NO_BANNER")
        _ => abort("expected fallback text")
      }
    _ => abort("expected element")
  }
  t0.dispose()

  // Production layer
  let prod_layer = banner_feat
    .to_layer(prod_banner)
    .merge(picker_feat.to_emit_layer(picker_impl))
  let rt1 = @Ui.RuntimeContext::new()
  let prod_parent = parent.provide(prod_layer)
  let t1 = @Ui.MountedTree::mount(prod_parent, "v1", rt1)
  match t1.render() {
    RElement(children~, ..) => {
      match children[0] {
        RText(s) => assert_eq(s, "PROD:v1")
        _ => abort("expected PROD:v1")
      }
      // Trigger click on picker_impl button -> emits "picked:v1" to parent
      match children[1] {
        RElement(events~, ..) => (events[0].2)(@Ui.DomEventPayload::make())
        _ => abort("expected picker button")
      }
    }
    _ => abort("expected element")
  }
  assert_eq(t1.model(), "picked:v1")
  // Update props in place via MountedTree::set_props -> banner receives "v2" without losing parent model
  t1.set_props(prod_parent, "v2")
  assert_eq(t1.model(), "picked:v1")
  match t1.render() {
    RElement(children~, ..) =>
      match children[0] {
        RText(s) => assert_eq(s, "PROD:v2")
        _ => abort("expected PROD:v2 after set_props")
      }
    _ => abort("expected element")
  }
  t1.dispose()

  // Test fake layer swaps seamlessly
  let rt2 = @Ui.RuntimeContext::new()
  let fake_parent = parent.provide(banner_feat.to_layer(fake_banner))
  let t2 = @Ui.MountedTree::mount(fake_parent, "hi", rt2)
  match t2.render() {
    RElement(children~, ..) =>
      match children[0] {
        RText(s) => assert_eq(s, "FAKE:hi")
        _ => abort("expected FAKE:hi")
      }
    _ => abort("expected element")
  }
  t2.dispose()
}

///|
test "QueryPersistence restores stale Success and preserves previous on offline refetch failure" {
  let store = @Ui.QueryStore::memory()
  let cfg = @Ui.QueryPersistenceConfig::make(
    prefix="notes/u1",
    max_age_ms=60_000L,
    version="v1",
  )
  let online = Ref(true)
  let notes_q : @Ui.BoundQuery[String, Array[String], Core040Err] = @Ui.BoundQuery::make_sync(
    "notes/list",
    fn(_arg) raise Core040Err {
      if online.val {
        ["draft-1", "draft-2"]
      } else {
        raise Offline("no network")
      }
    },
    value_codec=@Ui.Codec::json(),
    persist=true,
  )
  let slot = notes_q.slot("notes", fn(p : String, _m : Unit) { Some(p) })
  let observed : Ref[String] = Ref("")
  let comp = @Ui.UiComp::make(
      "NotesApp",
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, _msg : Unit) { ctx.set(()) },
      queries=[slot.decl()],
      view=fn(h, _m) {
        let res = slot.read(h)
        observed.val = match res.view() {
          Initial => "initial"
          Loading(previous~) =>
            "loading:" +
            previous.map(fn(xs) { xs.length().to_string() }).unwrap_or("none")
          Success(xs) => "ok:" + xs.length().to_string()
          Failure(_, previous~) =>
            "err:" +
            previous.map(fn(xs) { xs.length().to_string() }).unwrap_or("none")
        }
        h.text(observed.val)
      },
    )
    .provide_query(notes_q)
    .provide(@Ui.QueryPersistence::to_layer(store, cfg))

  // Session 1 (online): fetches & persists to store
  let rt1 = @Ui.RuntimeContext::new()
  let t1 = @Ui.MountedTree::mount(comp, "all", rt1)
  ignore(t1.render())
  assert_eq(observed.val, "ok:2")
  assert_eq(store.keys().length(), 1)
  t1.dispose()

  // Session 2 (offline): restores stale persisted entry, refetch fails, preserves previous ["draft-1", "draft-2"]!
  online.val = false
  let rt2 = @Ui.RuntimeContext::new()
  let t2 = @Ui.MountedTree::mount(comp, "all", rt2)
  ignore(t2.render())
  assert_eq(observed.val, "err:2")
  t2.dispose()

  // Session 3 (different version): prunes old entry
  let cfg_v2 = @Ui.QueryPersistenceConfig::make(
    prefix="notes/u1",
    max_age_ms=60_000L,
    version="v2",
  )
  let rt3 = @Ui.RuntimeContext::new()
  rt3.set_persistence(store, cfg_v2)
  assert_eq(store.keys().length(), 0)
}

///|
enum StreamTestMsg {
  Mutate
  Mutated
}

///|
test "Stream query from PubSub and reactivity_keys tag invalidation" {
  let bus : @Ui.PubSub[Int32] = @Ui.PubSub::unbounded()
  let live_q : @Ui.BoundQuery[Unit, Int32, Core040Err] = @Ui.BoundQuery::from_pubsub(
    "live/count",
    bus,
    initial=10,
  )
  let fetch_n = Ref(0)
  let tagged_q : @Ui.BoundQuery[Unit, Int32, Core040Err] = @Ui.BoundQuery::make_sync(
    "tagged/items",
    fn(_) {
      fetch_n.val += 1
      fetch_n.val
    },
    reactivity_keys=["tasks"],
  )
  let mutate_cmd : @Ui.CmdService[Unit, Unit, Core040Err, @Ui.NoEnv] = @Ui.CmdService::make(
    "tasks/mutate",
    reactivity_keys=fn(_) { ["tasks"] },
  )
  let live_slot = live_q.slot("live", fn(_p : Unit, _m : Unit) { Some(()) })
  let tagged_slot = tagged_q.slot("tagged", fn(_p : Unit, _m : Unit) {
    Some(())
  })
  let seen_live = Ref(0)
  let seen_tagged = Ref(0)

  let app = @Ui.UiComp::make(
      "StreamAndTagApp",
      init=fn(ctx) { ctx.set(()) },
      update=fn(ctx, msg : StreamTestMsg) {
        match msg {
          Mutate =>
            ctx.run_one(
              mutate_cmd.issue_match((), on_success=fn(_) { Mutated }, on_failure=fn(
                _,
              ) {
                Mutated
              }),
            )
          Mutated => ctx.set(())
        }
      },
      queries=[live_slot.decl(), tagged_slot.decl()],
      view=fn(h, _m) {
        seen_live.val = live_slot.read(h).value().unwrap_or(-1)
        seen_tagged.val = tagged_slot.read(h).value().unwrap_or(-1)
        h.text(seen_live.val.to_string() + ":" + seen_tagged.val.to_string())
      },
    )
    .provide_query(live_q)
    .provide_query(tagged_q)
    .provide(mutate_cmd.to_layer_sync(fn(_) { () }))

  let rt = @Ui.RuntimeContext::new()
  let tree = @Ui.MountedTree::mount(app, (), rt)
  ignore(tree.render())
  assert_eq(seen_live.val, 10)
  assert_eq(seen_tagged.val, 1)

  ignore(bus.publish(42))
  ignore(tree.render())
  assert_eq(seen_live.val, 42)

  // Invalidate via reactivity_keys on CmdService -> triggers refetch
  tree.send(Mutate)
  ignore(tree.render())
  assert_eq(seen_tagged.val, 2)
  tree.dispose()
}

///|
test "BoundChildSlot isolates sibling optional bindings and RuntimeContext slow-phase profiler fires" {
  let init_count_a = Ref(0)
  let init_count_b = Ref(0)
  let leaf_a = @Ui.UiComp::make(
    "LeafA",
    init=fn(ctx) {
      init_count_a.val += 1
      ctx.set(init_count_a.val)
    },
    update=fn(ctx, _msg : Unit) { ctx.set(ctx.model()) },
    view=fn(h, m) { h.text("A:" + m.to_string()) },
  )
  let leaf_b = @Ui.UiComp::make(
    "LeafB",
    init=fn(ctx) {
      init_count_b.val += 1
      ctx.set(init_count_b.val)
    },
    update=fn(ctx, _msg : Unit) { ctx.set(ctx.model()) },
    view=fn(h, m) { h.text("B:" + m.to_string()) },
  )
  // (show, bind_a)
  let slot_a : @Ui.BoundChildSlot[Unit, (Bool, Bool), (Bool, Bool), @Ui.NoEnv] = leaf_a.bind_child_opt(
    "leaf-a",
    props=fn(st, _p) { if st.1 { Some(()) } else { None } },
  )
  let slot_b : @Ui.BoundChildSlot[Unit, (Bool, Bool), (Bool, Bool), @Ui.NoEnv] = leaf_b.bind_child(
    "leaf-b",
    props=fn(_st, _p) { () },
  )
  let host = @Ui.UiComp::make(
    "ScopeHost",
    init=fn(ctx) { ctx.set((true, true)) },
    update=fn(ctx, next : (Bool, Bool)) { ctx.set(next) },
    children=[slot_a.decl(), slot_b.decl()],
    view=fn(h, st) {
      h
      .el("div")
      .children([
        if st.0 {
          slot_a.place(h)
        } else {
          @Ui.ViewNode::empty()
        },
        if st.0 {
          slot_b.place(h)
        } else {
          @Ui.ViewNode::empty()
        },
      ])
    },
  )

  let timings : Array[@Ui.PhaseTiming] = []
  let rt = @Ui.RuntimeContext::new()
  rt.set_on_slow_phase(threshold_ms=0L, fn(t) { timings.push(t) })
  let tree = @Ui.MountedTree::mount(host, (), rt)
  ignore(tree.render())
  assert_eq(init_count_a.val, 1)
  assert_eq(init_count_b.val, 1)
  assert_true(timings.length() >= 2)

  // Hide both and unbind leaf_a only -> leaf_a disposed, leaf_b stays parked!
  tree.send((false, false))
  ignore(tree.render())
  // Show both & rebind leaf_a -> leaf_a re-mounts (init_count=2), leaf_b revives (init_count=1)!
  tree.send((true, true))
  ignore(tree.render())
  assert_eq(init_count_a.val, 2)
  assert_eq(init_count_b.val, 1)
  tree.dispose()
}
