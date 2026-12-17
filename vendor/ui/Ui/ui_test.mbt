///|
#derive(Eq, Debug)
enum TestRoute {
  Home
  Item(String)
}

///|
#derive(Eq, Debug)
suberror TestApiErr {
  Boom(String)
}

///|
test "opraying/ui scaffold version" {
  assert_eq(@Ui.version(), "0.6.1")
}

///|
test "SlotKey pack and unpack is zero-FFI type safe" {
  let k_int : @Ui.SlotKey[Int32] = @Ui.SlotKey::new()
  let k_str : @Ui.SlotKey[String] = @Ui.SlotKey::new()
  let d = k_int.pack(42)
  assert_eq(k_int.unpack(d), Some(42))
  assert_eq(k_str.unpack(d), None)
}

///|
test "Signal graph batch, memo, and Signal::select prune redundant wakes" {
  let g = @Ui.Graph::new()
  let s = g.signal((1, "a"))
  let m = g.memo(fn() { s.get().0 * 10 })
  let wakes = Ref(0)
  let _eff = g.with_owner(fn(_) {
    g.effect(fn() {
      let _ = s.select(fn(pair) { pair.0 })
      wakes.val += 1
    })
  })
  assert_eq(m.get(), 10)
  assert_eq(wakes.val, 1)
  // Changing only the second tuple element must NOT wake the `.0` projection.
  ignore(s.set((1, "b")))
  assert_eq(wakes.val, 1)
  // Changing the first element wakes both memo and select observer.
  g.batch(fn() {
    ignore(s.set((2, "b")))
    ignore(s.set((3, "c")))
  })
  assert_eq(m.get(), 30)
  assert_eq(wakes.val, 2)
}

///|
test "TypedRoutes round-trips and parses params, query, and hash" {
  let routes = @Ui.TypedRoutes::make(
    [
      ("Home", @Ui.UiRoute::make("/")),
      ("Item", @Ui.UiRoute::make("/items/:id", param_names=["id"])),
    ],
    decode=fn(m) {
      match m.tag() {
        "Home" => Some(Home)
        "Item" =>
          match m.param("id") {
            Some(id) => Some(Item(id))
            None => None
          }
        _ => None
      }
    },
    encode=fn(r) {
      match r {
        Home => @Ui.MatchedRoute::make("Home")
        Item(id) => @Ui.MatchedRoute::make("Item", params=[("id", id)])
      }
    },
  )
  assert_eq(routes.parse("/"), Some(Home))
  assert_eq(routes.parse("/items/42?tab=info#top"), Some(Item("42")))
  assert_eq(routes.parse("/unknown"), None)
  assert_eq(routes.print(Item("42")), "/items/42")
}

///|
test "FormValidator validates OnBlur and OnSubmit and derives JSON" {
  let v = @Ui.FormValidator::make_strings(
    [
      @Ui.form_field("title", required="Required", rules=[
        @Ui.FormRule::min_length(3, message="Min 3"),
      ]),
    ],
    mode=@Ui.ValidationMode::OnBlur,
  )
  let s0 = v.init()
  assert_eq(v.field_view(s0, "title"), @Ui.NotValidated(""))
  let s1 = v.change(s0, "title", "ab")
  assert_eq(v.field_view(s1, "title"), @Ui.NotValidated("ab"))
  let s2 = v.blur(s1, "title")
  assert_eq(v.field_view(s2, "title"), @Ui.Invalid("ab", ["Min 3"]))
  let s3 = v.change(s2, "title", "Ship UI")
  let (_, ok) = v.submit(s3)
  assert_true(ok)
  let codec : @Ui.Codec[@Ui.FormState] = @Ui.Codec::json()
  let roundtrip = codec.decode(codec.encode(s3)) catch { _ => abort("json") }
  assert_eq(roundtrip, s3)
}

///|
async test "MountedTree runs async CmdService, invalidates BoundQuery, and receives PubSub" {
  let fetches = Ref(0)
  let items = Ref(["one"])
  let hub : @Ui.PubSub[Int32] = @Ui.PubSub::unbounded()
  let list_q : @Ui.BoundQuery[Unit, Array[String], TestApiErr] = @Ui.BoundQuery::make(
    "items/list",
    _ => {
      @async.pause()
      fetches.val += 1
      items.val.copy()
    },
    value_codec=@Ui.Codec::json(),
  )
  let add_svc : @Ui.CmdService[String, String, TestApiErr, @Ui.Provided[Unit]] = @Ui.CmdService::make(
    "items/add",
    invalidates=fn(_) { [list_q.target()] },
  )
  let list_slot = list_q.slot("list", fn(_, _) { Some(()) })
  let comp : @Ui.UiComp[Unit, Int32, String, @Ui.Provided[Unit]] = @Ui.UiComp::make(
    "Items",
    queries=[list_slot.decl()],
    subscriptions=fn(_, _) {
      [
        @Ui.SubItem::from_pubsub("pushes", hub, fn(n) {
          "push:" + n.to_string()
        }),
      ]
    },
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, msg) {
      if msg.has_prefix("add:") {
        let name = msg[4:].to_owned()
        ctx.run_one(
          add_svc.issue_match(name, on_success=fn(s) { "added:" + s }, on_failure=fn(
            _,
          ) {
            "err"
          }),
        )
      } else {
        ctx.set(ctx.model() + 1)
      }
    },
    view=fn(h, count) {
      let body = match list_slot.read(h).view() {
        @Ui.Success(xs) => xs.join(",")
        _ => "loading"
      }
      h.el("div").text_child("\{count}:\{body}")
    },
  )
  let provided = comp
    .provide(
      add_svc.to_layer(name => {
        @async.pause()
        if name == "bad" {
          raise Boom("bad")
        }
        items.val.push(name)
        ignore(hub.publish(1))
        name
      }),
    )
    .provide_query(list_q)
  let rt = @Ui.RuntimeContext::new()
  let tree = @Ui.MountedTree::mount(provided, (), rt)
  tree.settle()
  assert_eq(fetches.val, 1)
  tree.send("add:two")
  tree.settle()
  assert_eq(fetches.val, 2)
  assert_eq(tree.model(), 2)
  tree.dispose()
}

///|
fn extract_text(node : @Ui.RenderedNode) -> String {
  match node {
    REmpty => ""
    RText(s) => s
    RDynText(compute) => compute()
    RFragment(xs) => xs.map(extract_text).join("")
    RElement(children~, ..) => children.map(extract_text).join("")
  }
}

///|
fn fire_first_button(node : @Ui.RenderedNode) -> Bool {
  match node {
    RElement(tag="button", events~, ..) => {
      for ev in events {
        if ev.0 == "click" {
          (ev.2)(@Ui.DomEventPayload::make())
          return true
        }
      }
      false
    }
    RElement(children~, ..) => {
      for c in children {
        if fire_first_button(c) {
          return true
        }
      }
      false
    }
    RFragment(xs) => {
      for c in xs {
        if fire_first_button(c) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
test "SharedSlot propagates state down and sends messages up" {
  let theme_slot : @Ui.SharedSlot[(String, Int32), String] = @Ui.SharedSlot::make(
    "theme",
    default=("default", 0),
  )
  let child : @Ui.UiComp[Unit, Unit, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "ThemeReader",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, msg) {
      ctx.set(()).run_one(@Ui.send_shared(theme_slot, msg))
    },
    view=fn(h, _) {
      let name = h.read_shared_select(theme_slot, fn(p) { p.0 })
      let rev = h.read_shared(theme_slot).1
      h.el("button").on_click("switch-dark").text_child("\{name}:\{rev}")
    },
  )
  // Unprovided reader falls back to default.
  let standalone = @Ui.MountedTree::mount(child, (), @Ui.RuntimeContext::new())
  assert_eq(extract_text(standalone.render()), "default:0")
  standalone.dispose()
  // Ancestor provider shares (theme, count) and handles upward InMsg.
  let parent : @Ui.UiComp[Unit, (String, Int32), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "ThemeProvider",
    init=fn(ctx) { ctx.set(("light", 1)) },
    update=fn(ctx, msg) {
      let (t, n) = ctx.model()
      if msg == "switch-dark" {
        ctx.set(("dark", n + 1))
      } else {
        ctx.set((t, n + 1))
      }
    },
    shares=[
      theme_slot.bind(project=fn(m) { m }, on_message=fn(in_msg) {
        Some(in_msg)
      }),
    ],
    view=fn(h, _) { h.el("div").children([h.child(child, (), key="r1")]) },
  )
  let rt = @Ui.RuntimeContext::new()
  let tree = @Ui.MountedTree::mount(parent, (), rt)
  let rendered1 = tree.render()
  assert_eq(extract_text(rendered1), "light:1")
  assert_true(fire_first_button(rendered1))
  assert_eq(tree.model(), ("dark", 2))
  assert_eq(extract_text(tree.render()), "dark:2")
  assert_true(rt.log_entries().length() >= 2)
  tree.dispose()
}

///|
test "bind_child_many preserves open keys while unplaced and evicts closed keys" {
  let tab_child : @Ui.UiComp[String, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "TabCounter",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, _) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) {
      h.el("button").on_click(()).text_child("\{h.props()}:\{count}")
    },
  )
  let tabs_slot : @Ui.BoundChildManySlot[
    Unit,
    (String, Array[String]),
    String,
    @Ui.NoEnv,
  ] = tab_child.bind_child_many("tabs", keys=fn(st, _p) { st.1 }, props=fn(
    _st,
    _p,
    k,
  ) {
    k
  })
  let parent : @Ui.UiComp[Unit, (String, Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "TabsHost",
    init=fn(ctx) { ctx.set(("a", ["a", "b"])) },
    update=fn(ctx, msg) {
      let (_, open) = ctx.model()
      if msg == "close-a" {
        ctx.set(("b", ["b"]))
      } else if msg == "reopen-a" {
        ctx.set(("a", ["a", "b"]))
      } else {
        ctx.set((msg, open))
      }
    },
    children=[tabs_slot.decl()],
    view=fn(h, st) {
      let (cur, _open) = st
      tabs_slot.place(h, cur)
    },
  )
  let tree = @Ui.MountedTree::mount(parent, (), @Ui.RuntimeContext::new())
  let r1 = tree.render()
  assert_eq(extract_text(r1), "a:0")
  assert_true(fire_first_button(r1))
  assert_eq(extract_text(tree.render()), "a:1")
  // Switch to tab b while a remains bound -> switching back preserves count 1.
  tree.send("b")
  assert_eq(extract_text(tree.render()), "b:0")
  tree.send("a")
  assert_eq(extract_text(tree.render()), "a:1")
  // Close tab a -> a is removed from keys and disposed; reopening starts fresh at 0.
  tree.send("close-a")
  assert_eq(extract_text(tree.render()), "b:0")
  tree.send("reopen-a")
  assert_eq(extract_text(tree.render()), "a:0")
  tree.dispose()
}

///|
test "props_eq memoizes child render and nested models dehydrate/hydrate" {
  let renders = Ref(0)
  let leaf : @Ui.UiComp[String, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "MemoLeaf",
    init=fn(ctx) { ctx.set(10) },
    update=fn(ctx, _) { ctx.set(ctx.model() + 1) },
    props_eq=(a, b) => a == b,
    model_codec=@Ui.Codec::json(),
    view=fn(h, count) {
      renders.val += 1
      h.el("button").on_click(()).text_child("\{h.props()}:\{count}")
    },
  )
  let root : @Ui.UiComp[Unit, (Int32, String), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "MemoRoot",
    init=fn(ctx) { ctx.set((0, "same")) },
    update=fn(ctx, msg) {
      let (n, label) = ctx.model()
      if msg == "bump" {
        ctx.set((n + 1, label))
      } else {
        ctx.set((n, msg))
      }
    },
    model_codec=@Ui.Codec::json(),
    view=fn(h, st) {
      h.el("div").children([h.text("\{st.0}|"), h.child(leaf, st.1, key="k1")])
    },
  )
  let tree1 = @Ui.MountedTree::mount(root, (), @Ui.RuntimeContext::new())
  let r1 = tree1.render()
  assert_eq(extract_text(r1), "0|same:10")
  assert_eq(renders.val, 1)
  // Parent state changes, child props unchanged -> MemoLeaf skips re-render!
  tree1.send("bump")
  assert_eq(extract_text(tree1.render()), "1|same:10")
  assert_eq(renders.val, 1)
  // Child updates its own model -> re-renders & increments to 11.
  assert_true(fire_first_button(r1))
  assert_eq(extract_text(tree1.render()), "1|same:11")
  assert_eq(renders.val, 2)
  // Export full-tree dehydrated state and hydrate into a fresh MountedTree!
  let exported = tree1.export_state_json()
  tree1.dispose()
  let tree2 = @Ui.MountedTree::mount(
    root,
    (),
    @Ui.RuntimeContext::new(hydrated_state=exported),
  )
  assert_eq(extract_text(tree2.render()), "1|same:11")
  tree2.dispose()
}

///|
test "opraying/reactive LazyMemo, PathStore, dyn_text, and dyn_attr integrate cleanly" {
  let rt = @Ui.RuntimeContext::new()
  let g = rt.graph()
  let sig = g.signal("60fps")
  let lazy_label = g.lazy_memo(fn() { "hud:" + sig.get() })
  let store = @Ui.PathStore::new(g)
  let path : Array[@Ui.PathStep] = [@Ui.PathStep::Field("theme")]
  let theme_val = Ref("light")
  let comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "ReactiveHud",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    view=fn(h, _) {
      let current = h.read(lazy_label.as_read())
      h
      .el("div")
      .dyn_attr("data-theme", fn() {
        store.read_at(path, fn() { theme_val.val })
      })
      .children([h.text(current + "|"), h.dyn_text(fn() { sig.get() })])
    },
  )
  let tree = @Ui.MountedTree::mount(comp, (), rt)
  let rendered = tree.render()
  assert_eq(extract_text(rendered), "hud:60fps|60fps")
  match rendered {
    RElement(dyn_attrs~, children~, ..) => {
      assert_eq(dyn_attrs.length(), 1)
      assert_eq((dyn_attrs[0].1)(), "light")
      // Update signal and PathStore without re-running component view: RDynText & dyn_attr see live values
      ignore(sig.set("120fps"))
      theme_val.val = "dark"
      store.notify(path)
      assert_eq((dyn_attrs[0].1)(), "dark")
      match children[1] {
        RDynText(compute) => assert_eq(compute(), "120fps")
        _ => abort("expected RDynText child")
      }
    }
    _ => abort("expected RElement root")
  }
  tree.dispose()
  store.dispose()
}

///|
test "bound children park/unpark unplaced child owner and dispose evicted owner slots" {
  let rt = @Ui.RuntimeContext::new()
  let g = rt.graph()
  let tick = g.signal(0)
  let base_slots = g.topology().slots().0
  let hits = Ref(0)
  let tab_child : @Ui.UiComp[String, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "ParkedTab",
    init=fn(ctx) {
      // Effect owned by this child's reactive Owner!
      ignore(
        g.effect(fn() {
          ignore(tick.get())
          hits.val += 1
        }),
      )
      ctx.set(0)
    },
    update=fn(ctx, _) { ctx.set(ctx.model() + 1) },
    view=fn(h, count) { h.text("\{h.props()}:\{count}") },
  )
  let tabs_slot : @Ui.BoundChildManySlot[
    Unit,
    (String, Array[String]),
    String,
    @Ui.NoEnv,
  ] = tab_child.bind_child_many("parked-tabs", keys=fn(st, _p) { st.1 }, props=fn(
    _st,
    _p,
    k,
  ) {
    k
  })
  let host : @Ui.UiComp[Unit, (String, Array[String]), String, @Ui.NoEnv] = @Ui.UiComp::make(
    "ParkedTabsHost",
    init=fn(ctx) { ctx.set(("a", ["a", "b"])) },
    update=fn(ctx, msg) {
      let (_, open) = ctx.model()
      if msg == "close-a" {
        ctx.set(("b", ["b"]))
      } else {
        ctx.set((msg, open))
      }
    },
    children=[tabs_slot.decl()],
    view=fn(h, st) { tabs_slot.place(h, st.0) },
  )
  let tree = @Ui.MountedTree::mount(host, (), rt)
  // Both a and b start with parent (2 init hits); first render places a and parks b!
  assert_eq(extract_text(tree.render()), "a:0")
  assert_eq(hits.val, 2)
  // While a is placed and b is parked, tick only wakes a (+1 -> 3).
  ignore(tick.set(1))
  assert_eq(hits.val, 3)
  // Switch to tab b -> b unparks & flushes dirty effect (+1 -> 4), a parks!
  tree.send("b")
  assert_eq(extract_text(tree.render()), "b:0")
  assert_eq(hits.val, 4)
  // While tab a is parked, tick only wakes active tab b (+1 -> 5), NOT parked tab a!
  ignore(tick.set(2))
  assert_eq(hits.val, 5)
  // Revive tab a -> tab a unparks and flushes dirty effect (+1 -> 6); tab b parks.
  tree.send("a")
  assert_eq(extract_text(tree.render()), "a:0")
  assert_eq(hits.val, 6)
  // Evict tab a from keys -> tab a disposed, tree disposed -> zero leaked slots!
  tree.send("close-a")
  ignore(tree.render())
  tree.dispose()
  assert_eq(g.topology().slots().0, base_slots)
}

///|
test "RouterStack, router_settled_sub, and router_blocked_on_sub work on native + js" {
  let s0 = @Ui.RouterStack::make("home")
  assert_eq(s0.depth(), 1)
  assert_false(s0.can_go_back())
  let s1 = s0.push("settings").push("profile")
  assert_eq(s1.depth(), 3)
  assert_true(s1.can_go_back())
  assert_eq(s1.current().route, "profile")
  let s2 = s1.replace("account")
  assert_eq(s2.depth(), 3)
  assert_eq(s2.current().route, "account")
  let s3 = s2.pop()
  assert_eq(s3.depth(), 2)
  assert_eq(s3.current().route, "settings")
  assert_eq(s3.reset("login").depth(), 1)

  let comp : @Ui.UiComp[
    Unit,
    (Bool, Array[String], Array[String]),
    String,
    @Ui.NoEnv,
  ] = @Ui.UiComp::make(
    "NavGuard",
    init=fn(ctx) { ctx.set((true, [], [])) },
    update=fn(ctx, msg) {
      let (guard_on, settled, blocked) = ctx.model()
      if msg == "try-push" {
        ctx
        .set((guard_on, settled, blocked))
        .run_one(@Ui.router_push_cmd("/next"))
      } else if msg == "unlock" {
        ctx.set((false, settled, blocked))
      } else if msg.has_prefix("S:") {
        let next = settled.copy()
        next.push(msg)
        ctx.set((guard_on, next, blocked))
      } else if msg.has_prefix("B:") {
        let next = blocked.copy()
        next.push(msg)
        ctx.set((guard_on, settled, next))
      } else {
        ctx.set((guard_on, settled, blocked))
      }
    },
    subscriptions=fn(st, _props) {
      let subs : Array[@Ui.SubItem[String, @Ui.NoEnv]] = [
        @Ui.router_settled_sub(fn(nav) { "S:\{nav.from}->\{nav.url}" }),
      ]
      if st.0 {
        subs.push(
          @Ui.router_blocked_on_sub("dirty", fn(att) {
            "B:\{att.kind}:\{att.url}"
          }),
        )
      }
      subs
    },
    view=fn(h, st) { h.text("\{st.1.length()}/\{st.2.length()}") },
  )
  let rt = @Ui.RuntimeContext::new(initial_url="/start")
  let tree = @Ui.MountedTree::mount(comp, (), rt)
  ignore(tree.render())
  // Initial settled event replayed immediately on subscribe
  assert_eq(tree.model().1, ["S:->/start"])
  // Push while guarded -> blocked & reported!
  tree.send("try-push")
  assert_eq(rt.current_url(), "/start")
  assert_eq(tree.model().2, ["B:push:/next"])
  // Unlock guard, push again -> navigates & settles!
  tree.send("unlock")
  tree.send("try-push")
  assert_eq(rt.current_url(), "/next")
  assert_eq(tree.model().1, ["S:->/start", "S:/start->/next"])
  tree.dispose()
}

///|
test "CompLogic shares init/update across views and IssuedCmd::skip_on_restore preserves marker" {
  let c : @Ui.IssuedCmd[Int32, @Ui.NoEnv] = @Ui.cmd_succeed(1).skip_on_restore()
  assert_true(c.is_skip_on_restore())
  assert_true(c.map(fn(x) { x + 1 }).is_skip_on_restore())
  let logic : @Ui.CompLogic[Int32, Int32, Int32, @Ui.NoEnv] = @Ui.CompLogic::make(
    "SharedCounter",
    init=fn(ctx) { ctx.set(ctx.props()) },
    update=fn(ctx, delta) { ctx.set(ctx.model() + delta) },
  )
  let web_comp = logic.with_view(fn(h, m) { h.text("web:\{m}") })
  let tui_comp = logic.with_view(fn(h, m) { h.text("tui:\{m}") })
  let t1 = @Ui.MountedTree::mount(web_comp, 10, @Ui.RuntimeContext::new())
  t1.send(5)
  assert_eq(extract_text(t1.render()), "web:15")
  t1.dispose()
  let t2 = @Ui.MountedTree::mount(tui_comp, 20, @Ui.RuntimeContext::new())
  t2.send(-3)
  assert_eq(extract_text(t2.render()), "tui:17")
  t2.dispose()
}
