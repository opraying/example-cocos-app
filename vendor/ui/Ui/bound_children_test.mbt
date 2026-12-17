///|
enum BcParentMsg {
  ToggleShow
  ToggleBranch
  ToggleOpt
  SetKey(String)
  SetTabs(String, Array[String])
  ChildNotified(String)
}

///|
test "BoundChildSlot single child starts unplaced, preserves state across hide/re-parent, and restarts on key change" {
  let inits = Ref(0)
  let counter : @Ui.UiComp[String, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "BcCounter",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) {
      inits.val += 1
      ctx.set(inits.val * 10)
    },
    update=fn(ctx, _msg) { ctx.set(ctx.model() + 1) },
    view=fn(h, m) {
      h.el("button").on_click(()).text_child("\{h.props()}:\{m}")
    },
  )
  // Model: (show, branch_b, child_key)
  let slot : @Ui.BoundChildSlot[
    Unit,
    (Bool, Bool, String),
    BcParentMsg,
    @Ui.NoEnv,
  ] = counter.bind_child("counter", props=fn(st, _p) { "k=" + st.2 }, key=fn(
    st,
    _p,
  ) {
    st.2
  })
  assert_eq(slot.name(), "counter")

  let host : @Ui.UiComp[Unit, (Bool, Bool, String), BcParentMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "BcHost",
    model_codec=@Ui.Codec::json(),
    init=fn(ctx) { ctx.set((false, false, "k1")) },
    update=fn(ctx, msg) {
      let (show, br, k) = ctx.model()
      match msg {
        ToggleShow => ctx.set((!show, br, k))
        ToggleBranch => ctx.set((show, !br, k))
        SetKey(nk) => ctx.set((show, br, nk))
        _ => ctx.set((show, br, k))
      }
    },
    children=[slot.decl()],
    view=fn(h, st) {
      let (show, br, _k) = st
      if !show {
        h.el("div").text_child("hidden")
      } else if !br {
        h.el("section").children([h.text("A|"), slot.place(h)])
      } else {
        h.el("article").children([h.text("B|"), slot.place(h)])
      }
    },
  )

  let tree = @Ui.MountedTree::mount(host, (), @Ui.RuntimeContext::new())
  // Bound child starts immediately with parent even when initially unplaced!
  assert_eq(inits.val, 1)
  assert_eq(extract_text(tree.render()), "hidden")

  // Place in branch A and increment child model (10 -> 11)
  tree.send(ToggleShow)
  let r1 = tree.render()
  assert_eq(extract_text(r1), "A|k=k1:10")
  assert_true(fire_first_button(r1))
  assert_eq(extract_text(tree.render()), "A|k=k1:11")

  // Move to branch B -> state preserved (11), no remount!
  tree.send(ToggleBranch)
  assert_eq(extract_text(tree.render()), "B|k=k1:11")
  assert_eq(inits.val, 1)

  // Hide -> unplaced; export/hydrate preserves unplaced child model (11)!
  tree.send(ToggleShow)
  assert_eq(extract_text(tree.render()), "hidden")
  let snap = tree.export_state_json()
  let tree2 = @Ui.MountedTree::mount(
    host,
    (),
    @Ui.RuntimeContext::new(hydrated_state=snap),
  )
  tree2.send(ToggleShow)
  assert_eq(extract_text(tree2.render()), "B|k=k1:11")
  tree2.dispose()

  // Show again -> still 11
  tree.send(ToggleShow)
  assert_eq(extract_text(tree.render()), "B|k=k1:11")
  assert_eq(inits.val, 1)

  // Change dynamic key -> old child disposed, fresh child mounted (inits=2 -> model=20)!
  tree.send(SetKey("k2"))
  assert_eq(extract_text(tree.render()), "B|k=k2:20")
  assert_eq(inits.val, 2)
  tree.dispose()
}

///|
test "BoundChildSlot bind_child_opt mounts/unmounts/remounts and renders fallback when unbound" {
  let inits = Ref(0)
  let detail : @Ui.UiComp[String, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "OptDetail",
    init=fn(ctx) {
      inits.val += 1
      ctx.set(inits.val)
    },
    update=fn(ctx, _) { ctx.set(ctx.model() + 100) },
    view=fn(h, m) {
      h.el("button").on_click(()).text_child("\{h.props()}:\{m}")
    },
  )
  let opt_slot : @Ui.BoundChildSlot[Unit, (Bool, Bool), BcParentMsg, @Ui.NoEnv] = detail.bind_child_opt(
    "detail",
    props=fn(st, _p) { if st.0 { Some("item") } else { None } },
  )
  let host : @Ui.UiComp[Unit, (Bool, Bool), BcParentMsg, @Ui.NoEnv] = @Ui.UiComp::make(
    "OptHost",
    init=fn(ctx) { ctx.set((false, true)) },
    update=fn(ctx, msg) {
      let (bound, placed) = ctx.model()
      match msg {
        ToggleOpt => ctx.set((!bound, placed))
        ToggleShow => ctx.set((bound, !placed))
        _ => ctx.set((bound, placed))
      }
    },
    children=[opt_slot.decl()],
    view=fn(h, st) {
      if st.1 {
        opt_slot.place(h, fallback=() => h.text("NO_DETAIL"))
      } else {
        h.text("CONCEALED")
      }
    },
  )
  let tree = @Ui.MountedTree::mount(host, (), @Ui.RuntimeContext::new())
  assert_eq(inits.val, 0)
  assert_eq(extract_text(tree.render()), "NO_DETAIL")
  // Bind -> mounts (inits=1)
  tree.send(ToggleOpt)
  let r1 = tree.render()
  assert_eq(inits.val, 1)
  assert_eq(extract_text(r1), "item:1")
  assert_true(fire_first_button(r1))
  assert_eq(extract_text(tree.render()), "item:101")
  // Unplace while still bound -> keeps state (101)
  tree.send(ToggleShow)
  assert_eq(extract_text(tree.render()), "CONCEALED")
  tree.send(ToggleShow)
  assert_eq(extract_text(tree.render()), "item:101")
  assert_eq(inits.val, 1)
  // Unbind (props returns None) -> disposes; fallback renders
  tree.send(ToggleOpt)
  assert_eq(extract_text(tree.render()), "NO_DETAIL")
  // Rebind -> mounts fresh (inits=2)
  tree.send(ToggleOpt)
  assert_eq(extract_text(tree.render()), "item:2")
  assert_eq(inits.val, 2)
  tree.dispose()
}

///|
test "UiEmitComp bind_child and bind_child_many forward events even while unplaced, plus reorder and fallback" {
  let bus : @Ui.PubSub[String] = @Ui.PubSub::unbounded()
  let emitter : @Ui.UiEmitComp[String, Int32, String, String, @Ui.NoEnv] = @Ui.UiEmitComp::make(
    "BoundEmitter",
    init=fn(ctx) { ctx.set(0).emit("init:" + ctx.props()) },
    update=fn(ctx, msg) {
      ctx.set(ctx.model() + 1).emit(ctx.props() + ":" + msg)
    },
    subscriptions=fn(_m, p) {
      [@Ui.SubItem::from_pubsub("bus-" + p, bus, fn(v) { v })]
    },
    view=fn(h, m) {
      h.el("button").on_click("click").text_child("\{h.props()}=\{(m)}")
    },
  )
  let many_slot : @Ui.BoundChildManySlot[
    Unit,
    (String, Array[String], Array[String]),
    BcParentMsg,
    @Ui.NoEnv,
  ] = emitter.bind_child_many(
    "panes",
    keys=fn(st, _p) { st.1 },
    props=fn(_st, _p, k) { k },
    on_emit=fn(ev, key) { Some(ChildNotified(key + "->" + ev)) },
  )
  assert_eq(many_slot.name(), "panes")

  let host : @Ui.UiComp[
    Unit,
    (String, Array[String], Array[String]),
    BcParentMsg,
    @Ui.NoEnv,
  ] = @Ui.UiComp::make(
    "EmitManyHost",
    init=fn(ctx) { ctx.set(("a", ["a", "b"], [])) },
    update=fn(ctx, msg) {
      let (active, keys, log) = ctx.model()
      match msg {
        SetTabs(na, nk) => ctx.set((na, nk, log))
        ChildNotified(ev) => {
          let next_log = log.copy()
          next_log.push(ev)
          ctx.set((active, keys, next_log))
        }
        _ => ctx.set((active, keys, log))
      }
    },
    children=[many_slot.decl()],
    view=fn(h, st) {
      h
      .el("div")
      .children([
        many_slot.place(h, st.0, fallback=() => h.text("MISSING")),
        h.text("|" + st.1.join(",")),
      ])
    },
  )

  let tree = @Ui.MountedTree::mount(host, (), @Ui.RuntimeContext::new())
  // Both a and b ran init and emitted init events immediately at mount!
  assert_eq(tree.model().2, ["a->init:a", "b->init:b"])
  // First render places a (b is unplaced)
  assert_eq(extract_text(tree.render()), "a=0|a,b")
  // Publish on PubSub while b is UNPLACED -> both a and b receive sub and forward events!
  ignore(bus.publish("ping"))
  assert_true(tree.model().2.contains("a->a:ping"))
  assert_true(tree.model().2.contains("b->b:ping"))
  // Reorder keys ["b", "a"] and show b -> b's model is already 1 from the unplaced sub!
  tree.send(SetTabs("b", ["b", "a"]))
  assert_eq(extract_text(tree.render()), "b=1|b,a")
  // Request missing key -> renders fallback!
  tree.send(SetTabs("z", ["b", "a"]))
  assert_eq(extract_text(tree.render()), "MISSING|b,a")
  tree.dispose()
}

///|
test "CompChild::relax, BoundChildSlot::relax, and CompLogic::make children work together" {
  let leaf : @Ui.UiComp[Unit, Int32, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "RelaxLeaf",
    init=fn(ctx) { ctx.set(7) },
    update=fn(ctx, _) { ctx.set(ctx.model()) },
    view=fn(h, m) { h.text("leaf:" + m.to_string()) },
  )
  let slot : @Ui.BoundChildSlot[Unit, Unit, Unit, @Ui.Provided[String]] = leaf
    .bind_child("leaf", props=fn(_, _) { () })
    .relax()
  let logic : @Ui.CompLogic[Unit, Unit, Unit, @Ui.Provided[String]] = @Ui.CompLogic::make(
    "LogicWithBound",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _) { ctx.set(()) },
    children=[slot.decl()],
  )
  let comp = logic
    .with_view(fn(h, _) { slot.place(h) })
    .provide(@Ui.Layer::single(CmdHandler(999, Sync(fn(d) { Ok(d) }))))
  let tree = @Ui.MountedTree::mount(comp, (), @Ui.RuntimeContext::new())
  assert_eq(extract_text(tree.render()), "leaf:7")
  tree.dispose()
}
