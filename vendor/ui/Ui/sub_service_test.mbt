///|
priv struct CounterCap {
  tag : Int32
}

///|
test "SubService injects isolated per-instance stream layers and disposes cleanly" {
  let _witness : CounterCap = { tag: 0, }
  assert_eq(_witness.tag, 0)
  let stream_svc : @Ui.SubService[String, Int32, @Ui.Provided[CounterCap]] = @Ui.SubService::make(
    "cap/counter_stream",
  )
  let log1 : Array[Int32] = []
  let log2 : Array[Int32] = []
  let seen_chs : Array[String] = []
  let teardowns = Ref(0)
  let comp : @Ui.UiComp[Array[Int32], Int32, Int32, @Ui.Provided[CounterCap]] = @Ui.UiComp::make(
    "StreamConsumer",
    init=fn(ctx) { ctx.set(0) },
    update=fn(ctx, ev) {
      ctx.props().push(ev)
      ctx.set(ev)
    },
    subscriptions=fn(_m, _p) { [stream_svc.subscribe("ch:nums", fn(n) { n })] },
    view=fn(h, n) { h.text(n.to_string()) },
  )

  let emit1 : Ref[((Int32) -> Unit)?] = { val: None, }
  let emit2 : Ref[((Int32) -> Unit)?] = { val: None, }
  let app1 = comp.provide(
    stream_svc.to_layer(fn(ch, emit) {
      seen_chs.push(ch)
      emit1.val = Some(emit)
      fn() {
        emit1.val = None
        teardowns.val += 1
      }
    }),
  )
  let app2 = comp.provide(
    stream_svc.to_layer(fn(ch, emit) {
      seen_chs.push(ch)
      emit2.val = Some(emit)
      fn() {
        emit2.val = None
        teardowns.val += 1
      }
    }),
  )

  let t1 = @Ui.MountedTree::mount(app1, log1, @Ui.RuntimeContext::new())
  let t2 = @Ui.MountedTree::mount(app2, log2, @Ui.RuntimeContext::new())
  ignore(t1.render())
  ignore(t2.render())
  assert_eq(seen_chs, ["ch:nums", "ch:nums"])
  emit1.val.unwrap()(10)
  emit1.val.unwrap()(20)
  emit2.val.unwrap()(99)
  assert_eq(log1, [10, 20])
  assert_eq(log2, [99])
  t1.dispose()
  assert_eq(teardowns.val, 1)
  assert_true(emit1.val is None)
  emit2.val.unwrap()(100)
  assert_eq(log2, [99, 100])
  t2.dispose()
  assert_eq(teardowns.val, 2)
  assert_true(emit2.val is None)
}

///|
test "SubService and CmdService layers provided on sibling subtrees inside one RuntimeContext stay isolated" {
  let _witness : CounterCap = { tag: 1, }
  assert_eq(_witness.tag, 1)
  let stream_svc : @Ui.SubService[String, Int32, @Ui.Provided[CounterCap]] = @Ui.SubService::make(
    "cap/sibling_sub",
  )
  let cmd_svc : @Ui.CmdService[String, String, Error, @Ui.Provided[CounterCap]] = @Ui.CmdService::make(
    "cap/sibling_cmd",
  )
  let log_a : Array[String] = []
  let log_b : Array[String] = []
  let subs_a : Map[String, (Int32) -> Unit] = Map([])
  let subs_b : Map[String, (Int32) -> Unit] = Map([])
  let cmds_a : Array[String] = []
  let cmds_b : Array[String] = []

  let pane_comp : @Ui.UiComp[
    Array[String],
    String,
    Result[String, Result[String, Int32]],
    @Ui.Provided[CounterCap],
  ] = @Ui.UiComp::make(
    "SiblingPane",
    init=fn(ctx) { ctx.set("ch1") },
    update=fn(ctx, msg) {
      match msg {
        Ok(next_ch) => {
          ctx.props().push("set:" + next_ch)
          ctx
          .set(next_ch)
          .run_one(
            cmd_svc.issue_match(
              next_ch,
              on_success=fn(s) { Err(Ok("cmd:" + s)) },
              on_failure=fn(_) { Err(Ok("err")) },
            ),
          )
        }
        Err(Ok(done)) => {
          ctx.props().push(done)
          ctx.set(ctx.model())
        }
        Err(Err(n)) => {
          ctx.props().push("ev:\{n}")
          ctx.set(ctx.model())
        }
      }
    },
    subscriptions=fn(ch, _p) {
      [stream_svc.subscribe(ch, fn(n) { Err(Err(n)) }, key=ch)]
    },
    view=fn(h, ch) { h.el("button").on_click(Ok("ch2")).text_child(ch) },
  )

  let pane_a = pane_comp.provide(
    @Ui.Layer::merge(
      stream_svc.to_layer(fn(ch, emit) {
        cmds_a.push("sub:" + ch)
        subs_a[ch] = emit
        fn() { subs_a.remove(ch) }
      }),
      cmd_svc.to_layer_sync(arg => {
        cmds_a.push("cmd:" + arg)
        "A:" + arg
      }),
    ),
  )
  let pane_b = pane_comp.provide(
    @Ui.Layer::merge(
      stream_svc.to_layer(fn(ch, emit) {
        cmds_b.push("sub:" + ch)
        subs_b[ch] = emit
        fn() { subs_b.remove(ch) }
      }),
      cmd_svc.to_layer_sync(arg => {
        cmds_b.push("cmd:" + arg)
        "B:" + arg
      }),
    ),
  )

  let root_comp : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "SiblingRoot",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _msg) { ctx.set(()) },
    view=fn(h, _m) {
      @Ui.ViewNode::fragment([
        h.child(pane_a, log_a, key="a"),
        h.child(pane_b, log_b, key="b"),
      ])
    },
  )

  let rt = @Ui.RuntimeContext::new()
  let tree = @Ui.MountedTree::mount(root_comp, (), rt)
  let rendered = tree.render()
  assert_eq(cmds_a, ["sub:ch1"])
  assert_eq(cmds_b, ["sub:ch1"])
  // Trigger update on pane_a after pane_b has already mounted on the same RuntimeContext!
  // pane_a re-subscribes to "ch2" and runs CmdService on its own layer (A), never B.
  match rendered {
    RFragment([RElement(events=evs_a, ..), _]) =>
      (evs_a[0].2)(@Ui.DomEventPayload::make())
    _ => fail("expected fragment with two pane elements")
  }
  assert_eq(cmds_a, ["sub:ch1", "sub:ch2", "cmd:ch2"])
  assert_eq(cmds_b, ["sub:ch1"])
  assert_true(subs_a.get("ch1") is None)
  subs_a.get("ch2").unwrap()(42)
  subs_b.get("ch1").unwrap()(99)
  assert_eq(log_a, ["set:ch2", "cmd:A:ch2", "ev:42"])
  assert_eq(log_b, ["ev:99"])
  tree.dispose()
}

///|
test "ServiceScope parent chain inherits post-mount register_entries and isolates QueryPersistenceLayer" {
  let cmd_late : @Ui.CmdService[String, String, Failure, @Ui.NoEnv] = @Ui.CmdService::make(
    "lateCmd",
  )
  let q_key : @Ui.QueryKey[String, String, Failure] = @Ui.QueryKey::make(
    "item",
    value_codec=@Ui.Codec::json(),
    persist=true,
  )
  let q_slot = q_key.slot("item", fn(p : String, _m : String) { Some(p) })
  let dummy_cmd : @Ui.CmdService[Unit, Unit, Failure, @Ui.NoEnv] = @Ui.CmdService::make(
    "dummyScope",
  )
  let store_a = @Ui.QueryStore::memory()
  let store_b = @Ui.QueryStore::memory()

  let ran : Array[String] = []
  let child : @Ui.UiComp[String, String, String, @Ui.NoEnv] = @Ui.UiComp::make(
    "ScopedQueryChild",
    init=fn(ctx) { ctx.set("init") },
    update=fn(ctx, msg) {
      if msg == "late" {
        ctx.run_one(
          cmd_late.issue_match("hi", on_success=fn(v) { "late:" + v }, on_failure=fn(
            _e,
          ) {
            "err"
          }),
        )
      } else {
        ctx.set(msg)
      }
    },
    queries=[q_slot.decl()],
    view=fn(h, m) {
      let qres = match q_slot.read(h).view() {
        Success(v) => v
        _ => "?"
      }
      @Ui.ViewBuilder::make("text")
      .prop_str("val", "\{m}:\{qres}")
      .on_click("late")
      .to_node()
    },
  )
  let root : @Ui.UiComp[Unit, Unit, Unit, @Ui.NoEnv] = @Ui.UiComp::make(
    "RootHost",
    init=fn(ctx) { ctx.set(()) },
    update=fn(ctx, _m) { ctx.set(()) },
    view=fn(h, _) {
      @Ui.ViewBuilder::make("box").children([
        h.child(
          child.provide(
            @Ui.QueryPersistence::to_layer(
              store_a,
              @Ui.QueryPersistenceConfig::make(prefix="qa"),
            ).merge(@Ui.Layer::single(ScopedQueryCache)),
          ),
          "ka",
          key="a",
        ),
        h.child(
          child.provide(
            @Ui.QueryPersistence::to_layer(
              store_b,
              @Ui.QueryPersistenceConfig::make(prefix="qb"),
            ).merge(@Ui.Layer::single(ScopedQueryCache)),
          ),
          "kb",
          key="b",
        ),
      ])
    },
  ).provide(dummy_cmd.to_layer_sync(fn(_) { () }))

  let rt = @Ui.RuntimeContext::new()
  // Mount root BEFORE late registration of cmd_late & q_key!
  let tree = @Ui.MountedTree::mount(root, (), rt)
  rt.register_entries(
    cmd_late
    .to_layer_sync(fn(s) {
      ran.push(s)
      s + "!"
    })
    .merge(q_key.to_layer_sync(fn(arg) { "val:" + arg }))
    .entries(),
  )
  let rendered = tree.render()
  match rendered {
    RElement(children=[RElement(events=evs_a, ..), _], ..) =>
      (evs_a[0].2)(@Ui.DomEventPayload::make())
    _ => fail("expected box element with two children")
  }
  assert_eq(ran, ["hi"])
  rt.flush_persisted_queries()
  let dump = fn(s : @Ui.QueryStore) -> String {
    s.keys().map(fn(k) { s.get(k).unwrap_or("") }).join("|")
  }
  assert_true(dump(store_a).contains("val:ka"))
  assert_false(dump(store_a).contains("val:kb"))
  assert_true(dump(store_b).contains("val:kb"))
  assert_false(dump(store_b).contains("val:ka"))
  tree.dispose()
}
